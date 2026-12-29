/**
 *  Kyora · Clan · modul chat, moderasi chat, dan pengumuman clan
 */
import { dilarang, keBalasan, terlaluSering, tidakDitemukan, tidakValid } from "./errors.ts";
import { cariKataKasarClan } from "./kataKasar.ts";
import { punyaIzin } from "./permission.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import {
  cekRpcOk,
  decodeCursor,
  mengandungKataTerlarang,
  encodeCursor,
  enc,
  hitungOnline,
  parseLimit,
  petaPengguna,
  wajibLogin,
  wajibUuid,
} from "./validation.ts";

export function sanitasiPesan(raw: unknown): string {
  // Hapus karakter kontrol (kecuali newline/tab) dan tag HTML untuk cegah XSS/injeksi
  const clean = String(raw ?? "")
    // deno-lint-ignore no-control-regex
    .replace(/[\u0000-\u0008\u000B-\u001F\u007F]/g, "")
    .replace(/<[^>]*>/g, "")
    .trim();
  if (!clean || clean.length > 1000) {
    throw tidakValid("Pesan harus berisi 1–1000 karakter.");
  }
  return clean;
}

const MAKS_FOTO_CLAN = 1;
const URL_LAMPIRAN = /^(?:https:\/\/[^\s|<>"']+|https?:\/\/[^\s|<>"']*\/media\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?:\.[a-z0-9]{2,5})?(?:\?[^\s|<>"']*)?|\/media\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?:\.[a-z0-9]{2,5})?)$/i;

/** Ringkasan satu pesan untuk kutipan balasan (foto/stiker tidak menampilkan URL). */
export function cuplikanPesan(body: string): { teks: string; foto: boolean } {
  const t = String(body ?? "").trim();
  if (t.startsWith("#stk ")) return { teks: "Mengirim stiker", foto: false };
  if (t.startsWith("#imgs ") || t.startsWith("#img ")) {
    const caption = t.startsWith("#imgs ") ? t.split("\n").slice(1).join("\n").trim() : "";
    return { teks: caption.slice(0, 120), foto: true };
  }
  return { teks: t.slice(0, 120), foto: false };
}

/**
 * Susun badan pesan dari isian klien.
 *  • `#stk <url>` = stiker (tanpa teks lain).
 *  • `#imgs <url>|<url>` + baris berikutnya = keterangan (maks 1 foto).
 *  • selain itu = teks biasa.
 * Hanya URL https tanpa spasi yang diterima; kata kasar hanya diperiksa pada keterangan/teks.
 */
export function susunBadanPesan(raw: unknown): { body: string; teksUntukFilter: string } {
  const mentah = String(raw ?? "").replace(/\r\n/g, "\n").trim();
  if (mentah.startsWith("#stk ")) {
    const url = mentah.slice(5).trim();
    if (!URL_LAMPIRAN.test(url) || url.length > 600) throw tidakValid("Stiker tidak valid.");
    return { body: `#stk ${url}`, teksUntukFilter: "" };
  }
  if (mentah.startsWith("#imgs ")) {
    const [kepala, ...sisa] = mentah.split("\n");
    const urls = kepala.slice(6).split("|").map((u) => u.trim()).filter(Boolean);
    if (!urls.length || urls.length > MAKS_FOTO_CLAN || !urls.every((u) => URL_LAMPIRAN.test(u))) {
      throw tidakValid(`Foto tidak valid (maks ${MAKS_FOTO_CLAN} foto).`);
    }
    const caption = sisa.join("\n").replace(/<[^>]*>/g, "").trim();
    if (caption.length > 500) throw tidakValid("Keterangan foto maksimal 500 karakter.");
    const body = `#imgs ${urls.join("|")}` + (caption ? `\n${caption}` : "");
    if (body.length > 1000) throw tidakValid("Lampiran terlalu panjang.");
    return { body, teksUntukFilter: caption };
  }
  const text = sanitasiPesan(raw);
  return { body: text, teksUntukFilter: text };
}

/** Chat clan reset harian: pesan berumur lebih dari 24 jam dihapus permanen. */
const UMUR_CHAT_CLAN_MS = 24 * 60 * 60 * 1000;

// Dibatasi sekali per menit per clan supaya polling tidak terus menulis ke database.
const terakhirReset = new Map<string, number>();

async function hapusChatKedaluwarsa(deps: KonteksClan["deps"], clanId: string): Promise<void> {
  if (Date.now() - (terakhirReset.get(clanId) ?? 0) < 60_000) return;
  terakhirReset.set(clanId, Date.now());
  const batas = new Date(Date.now() - UMUR_CHAT_CLAN_MS).toISOString();
  try {
    await deps.rows(`clan_chat_messages?clan_id=eq.${enc(clanId)}&created_at=lt.${enc(batas)}`, { method: "DELETE" });
    if (deps.sapuMediaClan) void deps.sapuMediaClan();
  } catch (err) {
    console.warn("[kyora] reset chat clan gagal:", (err as Error).message);
  }
}

export const penanganChat: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // --------------------------------------------------------- chat messages ----
    const matchChat = path.match(/^\/clan\/([^/]+)\/chat$/);
    if (matchChat && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const muteRes = await deps.cekMute?.(me.sub);
      if (muteRes) return muteRes;
      const clanId = wajibUuid(matchChat[1], "ID clan");

      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa membaca chat.");

      await hapusChatKedaluwarsa(deps, clanId);

      const limit = parseLimit(q, 30, 50);
      const cursor = decodeCursor(q.get("cursor"));
      const after = (q.get("after") ?? "").trim();

      let filter = `clan_id=eq.${enc(clanId)}&deleted_at=is.null`;
      if (after) {
        filter += `&created_at=gt.${enc(after)}`;
      } else if (cursor) {
        filter += `&or=(created_at.lt.${enc(cursor.t)},and(created_at.eq.${enc(cursor.t)},id.lt.${enc(cursor.id)}))`;
      }

      const [list, allMembers] = await Promise.all([
        deps.rows(
          `clan_chat_messages?select=*&${filter}&order=created_at.desc,id.desc&limit=${limit + 1}`,
        ),
        deps.rows(`clan_members?select=user_id,role&clan_id=eq.${enc(clanId)}&limit=500`),
      ]);

      const hasMore = list.length > limit;
      const slice = hasMore ? list.slice(0, limit) : list;
      // deno-lint-ignore no-explicit-any
      const memberIds = allMembers.map((m: any) => String(m.user_id));
      // deno-lint-ignore no-explicit-any
      const msgUserIds = slice.map((m: any) => String(m.user_id));
      // Pesan yang dibalas ikut diambil (termasuk yang di luar jendela 30 pesan) untuk kutipan.
      // deno-lint-ignore no-explicit-any
      const replyIds = [...new Set(slice.map((m: any) => m.reply_id).filter(Boolean).map(String))] as string[];
      const quotedRows = replyIds.length
        ? await deps.rows(
          `clan_chat_messages?select=id,user_id,body,deleted_at&clan_id=eq.${enc(clanId)}&id=in.(${replyIds.map(enc).join(",")})&limit=${replyIds.length}`,
        ).catch(() => [])
        : [];
      // deno-lint-ignore no-explicit-any
      const quotedMap = new Map((quotedRows as any[]).map((r: any) => [String(r.id), r]));
      // deno-lint-ignore no-explicit-any
      const quotedUserIds = (quotedRows as any[]).map((r: any) => String(r.user_id));
      const usersMap = await petaPengguna(deps, [...memberIds, ...msgUserIds, ...quotedUserIds]);
      // deno-lint-ignore no-explicit-any
      const roleMap = new Map(allMembers.map((m: any) => [String(m.user_id), String(m.role)]));

      // deno-lint-ignore no-explicit-any
      const items = slice.map((m: any) => {
        const u = usersMap.get(String(m.user_id));
        const rq = m.reply_id ? quotedMap.get(String(m.reply_id)) : null;
        const rqUser = rq ? usersMap.get(String(rq.user_id)) : null;
        return {
          id: String(m.id),
          clan_id: String(m.clan_id),
          user_id: String(m.user_id),
          role: roleMap.get(String(m.user_id)) ?? "member",
          name: u ? String(u.name ?? "") : "Pengguna",
          avatar_url: u ? String(u.avatar_url ?? "") : "",
          // Identitas yang sama dengan Chat Global, supaya Chat Clan bisa menampilkan badge,
          // tag, bingkai, dan ID publik pengirim dengan gaya yang sama.
          public_id: u ? String(u.public_id ?? "") : "",
          user_role: u ? String(u.role ?? "member") : "member",
          user_tag: u ? String(u.tag ?? "") : "",
          is_developer: u ? u.is_developer === true : false,
          dev_tag_style: u ? String(u.dev_tag_style ?? "") : "",
          admin_tag_style: u ? String(u.admin_tag_style ?? "") : "",
          avatar_frame: u ? String(u.avatar_frame ?? "") : "",
          online: u ? hitungOnline(u.last_seen_at) : false,
          body: deps.proksikanGambar ? deps.proksikanGambar(String(m.body)) : String(m.body),
          reply_id: m.reply_id ? String(m.reply_id) : null,
          reply_name: rq ? String(rqUser?.name ?? "Pengguna") : "",
          reply_preview: rq ? (rq.deleted_at ? "Pesan dihapus" : cuplikanPesan(String(rq.body ?? "")).teks) : "",
          reply_is_foto: rq && !rq.deleted_at ? cuplikanPesan(String(rq.body ?? "")).foto : false,
          edited: !!m.edited_at,
          created_at: String(m.created_at),
        };
      });

      const online_count = memberIds.filter((uid: string) => {
        const u = usersMap.get(uid);
        return u ? hitungOnline(u.last_seen_at) : false;
      }).length;

      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.created_at), String(last.id)) : null;

      return deps.ok({ items, next_cursor, online_count });
    }

    if (matchChat && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchChat[1], "ID clan");

      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa mengirim pesan.");

      // Cek mute aktif
      const mutes = await deps.rows(
        `clan_chat_mutes?select=muted_until,reason&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&muted_until=gt.${enc(new Date().toISOString())}&limit=1`,
      );
      if (mutes.length) {
        throw dilarang(`Kamu sedang dibisukan di chat clan hingga ${String(mutes[0].muted_until)}.`);
      }

      // Rate limit 2 detik antar pesan
      const recent = await deps.rows(
        `clan_chat_messages?select=created_at&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&order=created_at.desc&limit=1`,
      );
      if (recent.length) {
        const diff = Date.now() - Date.parse(String(recent[0].created_at));
        if (!Number.isNaN(diff) && diff < 2000) {
          throw terlaluSering("Sabar ya — tunggu 2 detik sebelum mengirim pesan lagi.");
        }
      }

      const body = await deps.readBody();
      const { body: text, teksUntukFilter } = susunBadanPesan(body.body);
      if (teksUntukFilter && cariKataKasarClan(teksUntukFilter)) {
        throw tidakValid("Pesan memuat kata yang tidak boleh dipakai. Tolong tulis dengan cara lain.");
      }
      const replyId = body.reply_id ? wajibUuid(body.reply_id, "ID pesan balasan") : null;
      let balasKe = "";
      if (replyId) {
        const target = await deps.rows(
          `clan_chat_messages?select=id,user_id&id=eq.${enc(replyId)}&clan_id=eq.${enc(clanId)}&deleted_at=is.null&limit=1`,
        );
        if (!target.length) throw tidakDitemukan("Pesan yang dibalas tidak ditemukan.");
        balasKe = String(target[0]?.user_id ?? "");
      }
      const nowIso = new Date().toISOString();
      const id = crypto.randomUUID();
      const bodySimpan = deps.normalisasiMediaDalamPesan ? deps.normalisasiMediaDalamPesan(text) : text;

      const inserted = await deps.rows(`clan_chat_messages`, {
        method: "POST",
        body: JSON.stringify({
          id,
          clan_id: clanId,
          user_id: me.sub,
          body: bodySimpan,
          reply_id: replyId,
          created_at: nowIso,
        }),
      });
      if (deps.sapuMediaClan) void deps.sapuMediaClan();

      // Balasan & tag @handle: kabari pemilik pesan yang dibalas dan anggota clan yang disebut (yang sudah mengatur nama tag). Orang di luar
      // clan tidak pernah dikabari. Gagal kirim tidak menggagalkan pesan.
      if (deps.kirimPushTag && deps.petaBarisPengguna && (balasKe || /@[a-zA-Z0-9]/.test(bodySimpan))) {
        try {
          const [barisPengirim, infoClan] = await Promise.all([
            deps.petaBarisPengguna(me.sub),
            deps.rows(`clans?select=name&id=eq.${enc(clanId)}&limit=1`),
          ]);
          await deps.kirimPushTag({
            teks: bodySimpan,
            balasKe,
            pengirim: { sub: me.sub, row: barisPengirim ?? { id: me.sub, name: me.name }, peran: "" },
            lokasi: "clan",
            tempatId: clanId,
            pesanId: id,
            namaTempat: `Clan ${String(infoClan[0]?.name ?? "").trim() || "Kyora"}`,
            bolehMenerima: async (ids) => {
              const anggota = await deps.rows(
                `clan_members?select=user_id&clan_id=eq.${enc(clanId)}&user_id=in.(${ids.map(enc).join(",")})&limit=${ids.length}`,
              );
              return new Set(anggota.map((a: any) => String(a.user_id)));
            },
          });
        } catch (err) {
          console.error("[kyora] push tag clan gagal:", (err as Error).message);
        }
      }

      return deps.ok({
        message: inserted[0] ?? {
          id,
          clan_id: clanId,
          user_id: me.sub,
          body: bodySimpan,
          reply_id: replyId,
          created_at: nowIso,
        },
      });
    }

    // DELETE /clan/:id/chat/:msgId
    const matchDelMsg = path.match(/^\/clan\/([^/]+)\/chat\/([^/]+)$/);

    // PATCH /clan/:id/chat/:msgId — edit pesan sendiri
    if (matchDelMsg && method === "PATCH") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchDelMsg[1], "ID clan");
      const msgId = wajibUuid(matchDelMsg[2], "ID pesan");

      const [mem, msgs] = await Promise.all([
        deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`),
        deps.rows(`clan_chat_messages?select=id,user_id,body,deleted_at&id=eq.${enc(msgId)}&clan_id=eq.${enc(clanId)}&limit=1`),
      ]);
      if (!mem.length) throw dilarang("Kamu bukan anggota clan ini.");
      if (!msgs.length || msgs[0].deleted_at) throw tidakDitemukan("Pesan tidak ditemukan.");
      if (String(msgs[0].body ?? "").trim().startsWith("#stk ")) throw tidakValid("Stiker tidak bisa diedit.");
      if (String(msgs[0].user_id) !== me.sub) throw dilarang("Hanya pengirim yang bisa mengedit pesannya.");

      const mutes = await deps.rows(
        `clan_chat_mutes?select=muted_until&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&muted_until=gt.${enc(new Date().toISOString())}&limit=1`,
      );
      if (mutes.length) throw dilarang(`Kamu sedang dibisukan di chat clan hingga ${String(mutes[0].muted_until)}.`);

      const body = await deps.readBody();
      const teksBaru = sanitasiPesan(body.body);
      if (cariKataKasarClan(teksBaru)) {
        throw tidakValid("Pesan memuat kata yang tidak boleh dipakai. Tolong tulis dengan cara lain.");
      }
      // Pesan bergambar: header foto dipertahankan, hanya keterangannya yang berubah.
      const lama = String(msgs[0].body ?? "").trim();
      const text = lama.startsWith("#imgs ") ? `${lama.split("\n")[0]}\n${teksBaru}` : teksBaru;
      if (text.length > 1000) throw tidakValid("Pesan terlalu panjang.");
      await deps.rows(`clan_chat_messages?id=eq.${enc(msgId)}`, {
        method: "PATCH",
        body: JSON.stringify({ body: text, edited_at: new Date().toISOString() }),
      });
      return deps.ok({ ok: true, id: msgId, body: text, edited: true });
    }

    if (matchDelMsg && method === "DELETE") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchDelMsg[1], "ID clan");
      const msgId = wajibUuid(matchDelMsg[2], "ID pesan");

      const [mem, msgs] = await Promise.all([
        deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`),
        deps.rows(`clan_chat_messages?select=id,user_id,body,deleted_at&id=eq.${enc(msgId)}&clan_id=eq.${enc(clanId)}&limit=1`),
      ]);
      if (!mem.length) throw dilarang("Kamu bukan anggota clan ini.");
      if (!msgs.length || msgs[0].deleted_at) throw tidakDitemukan("Pesan tidak ditemukan.");

      const isOwner = String(msgs[0].user_id) === me.sub;
      if (!isOwner && !punyaIzin(mem[0].role, "moderate_chat")) {
        throw dilarang("Kamu tidak punya izin menghapus pesan ini.");
      }

      await deps.rows(`clan_chat_messages?id=eq.${enc(msgId)}`, {
        method: "PATCH",
        body: JSON.stringify({ deleted_by: me.sub, deleted_at: new Date().toISOString() }),
      });
      if (deps.hapusMedia && String(msgs[0].body ?? "").includes("/media/")) {
        void deps.hapusMedia([String(msgs[0].body)], ["chat_clan", "lain"]);
      }
      return deps.ok({ ok: true, deleted_id: msgId });
    }

    // POST /clan/:id/chat/mute & /unmute
    const matchMute = path.match(/^\/clan\/([^/]+)\/chat\/mute$/);
    if (matchMute && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchMute[1], "ID clan");
      const body = await deps.readBody();
      const targetId = String(body.user_id ?? "").trim();
      if (!targetId) throw tidakValid("user_id target wajib diisi.");
      const minutes = body.minutes !== undefined ? Number(body.minutes) : 30;
      const reason = String(body.reason ?? "").trim().slice(0, 200);

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_mute_member", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_target_id: targetId,
          p_minutes: minutes,
          p_reason: reason,
        }),
        "Gagal membisukan anggota.",
      );
      return deps.ok(res);
    }

    const matchUnmute = path.match(/^\/clan\/([^/]+)\/chat\/unmute$/);
    if (matchUnmute && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchUnmute[1], "ID clan");
      const body = await deps.readBody();
      const targetId = String(body.user_id ?? "").trim();
      if (!targetId) throw tidakValid("user_id target wajib diisi.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_unmute_member", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_target_id: targetId,
        }),
        "Gagal membuka mute anggota.",
      );
      return deps.ok(res);
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
