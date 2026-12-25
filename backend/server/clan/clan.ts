/**
 *  Kyora · Clan · modul profil, daftar, pembuatan, pengaturan, dan pembubaran clan
 */
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import {
  HARGA_SLOT_ANGGOTA,
  MAKS_SLOT_TAMBAHAN,
  MATRIKS_IZIN,
  punyaIzin,
  roleSah,
  type RoleClan,
  SLOT_LEADER_CLAN,
} from "./permission.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import {
  cekRpcOk,
  decodeCursor,
  encodeCursor,
  enc,
  parseLimit,
  validasiDeskripsiClan,
  validasiMaxMembers,
  validasiMinLevel,
  validasiNamaClan,
  validasiTagClan,
  validasiTipeKeanggotaan,
  validasiUrlMedia,
  wajibLogin,
  wajibUuid,
} from "./validation.ts";

// deno-lint-ignore no-explicit-any
async function hitungAnggotaMap(deps: KonteksClan["deps"], clanIds: string[]): Promise<Map<string, number>> {
  const m = new Map<string, number>();
  if (!clanIds.length) return m;
  const rows = await deps.rows(
    `clan_members?select=clan_id&clan_id=in.(${clanIds.map(enc).join(",")})&limit=10000`,
  );
  // deno-lint-ignore no-explicit-any
  for (const r of rows as any[]) {
    const cid = String(r.clan_id);
    m.set(cid, (m.get(cid) ?? 0) + 1);
  }
  return m;
}

// deno-lint-ignore no-explicit-any
export async function petaEquippedGacha(
  deps: KonteksClan["deps"],
  clanIds: string[],
): Promise<Map<string, { color_hex: string; emblem_icon: string }>> {
  const m = new Map<string, { color_hex: string; emblem_icon: string }>();
  if (!clanIds.length) return m;
  try {
    const eqRows = await deps.rows(
      `clan_gacha_equipped?select=clan_id,kind,item_id&clan_id=in.(${clanIds.map(enc).join(",")})&limit=500`,
    );
    if (!eqRows.length) return m;
    // deno-lint-ignore no-explicit-any
    const itemIds = [...new Set((eqRows as any[]).map((r) => String(r.item_id)).filter(Boolean))];
    if (!itemIds.length) return m;
    const itemRows = await deps.rows(
      `clan_gacha_items?select=id,kind,icon,symbol,color_hex&id=in.(${itemIds.map(enc).join(",")})&limit=1000`,
    );
    // deno-lint-ignore no-explicit-any
    const itemMap = new Map((itemRows as any[]).map((i) => [String(i.id), i]));
    // deno-lint-ignore no-explicit-any
    for (const r of eqRows as any[]) {
      const cid = String(r.clan_id);
      const it = itemMap.get(String(r.item_id));
      if (!it) continue;
      const cur = m.get(cid) ?? { color_hex: "", emblem_icon: "" };
      if (String(r.kind) === "warna") {
        cur.color_hex = String(it.color_hex ?? "");
      } else if (String(r.kind) === "emblem") {
        cur.emblem_icon = String(it.icon || it.symbol || "");
      }
      m.set(cid, cur);
    }
  } catch {
    // Fallback aman bila tabel gacha belum ada atau mock test kosong
  }
  return m;
}

// deno-lint-ignore no-explicit-any
function bentukClan(c: any, memberCount: number, prog?: any, equipped?: { color_hex: string; emblem_icon: string }) {
  return {
    id: String(c.id),
    name: String(c.name),
    tag: String(c.tag),
    description: String(c.description ?? ""),
    logo_url: String(c.logo_url ?? ""),
    banner_url: String(c.banner_url ?? ""),
    membership_type: String(c.membership_type),
    join_policy: String(c.join_policy ?? (c.membership_type === "approval" ? "approval" : c.membership_type === "invite_only" ? "invite" : "open")),
    max_members: Number(c.max_members),
    min_level: Number(c.min_level ?? 1),
    daily_target_pct: Number(c.daily_target_pct ?? 0),
    member_count: memberCount,
    status: String(c.status),
    level: Number(prog?.level ?? 1),
    total_xp: Number(prog?.xp ?? 0),
    created_by: c.created_by ? String(c.created_by) : null,
    owner_id: c.owner_id ? String(c.owner_id) : (c.created_by ? String(c.created_by) : null),
    extra_member_slots: Number(c.extra_member_slots ?? 0),
    created_at: String(c.created_at),
    updated_at: String(c.updated_at),
    name_review_status: String(c.name_review_status ?? "none"),
    tag_review_status: String(c.tag_review_status ?? "none"),
    name_changed_at: c.name_changed_at ? String(c.name_changed_at) : null,
    tag_changed_at: c.tag_changed_at ? String(c.tag_changed_at) : null,
    name_cooldown_until: c.name_changed_at ? new Date(Date.parse(String(c.name_changed_at)) + 30 * 86400_000).toISOString() : null,
    tag_cooldown_until: c.tag_changed_at ? new Date(Date.parse(String(c.tag_changed_at)) + 30 * 86400_000).toISOString() : null,
    bulletin_text: String(c.bulletin_text ?? ""),
    bulletin_pinned: c.bulletin_pinned === true,
    bulletin_updated_by: c.bulletin_updated_by ? String(c.bulletin_updated_by) : null,
    bulletin_updated_at: c.bulletin_updated_at ? String(c.bulletin_updated_at) : null,
    equipped_color_hex: String(equipped?.color_hex ?? ""),
    equipped_emblem_icon: String(equipped?.emblem_icon ?? ""),
    // Clan buatan staf: semua badge/kosmetik terbuka, Level asli tetap. Badge bisa dipilih bebas.
    unlock_all: c.unlock_all === true,
    badge_display_level: c.unlock_all === true && Number.isInteger(Number(c.badge_display_level)) && Number(c.badge_display_level) >= 1
      ? Number(c.badge_display_level)
      : null,
    badge_level: c.unlock_all === true && Number.isInteger(Number(c.badge_display_level)) && Number(c.badge_display_level) >= 1
      ? Number(c.badge_display_level)
      : Number(prog?.level ?? 1),
  };
}

export const penanganClan: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // GET /clan/list — daftar clan aktif dengan pencarian + paginasi cursor
    if (path === "/clan/list" && method === "GET") {
      const limit = parseLimit(q, 20, 50);
      const cursor = decodeCursor(q.get("cursor"));
      const tipe = (q.get("join_policy") ?? q.get("membership_type") ?? "").trim();
      const section = (q.get("section") ?? "").trim();
      const sort = (q.get("sort") ?? "new").trim();
      const search = (q.get("q") ?? "").trim();

      let filter = `status=eq.active`;
      // Filter memakai join_policy (open/approval/invite) — nilai lama membership_type
      // (public/approval/invite_only) tetap diterima agar klien lama tidak rusak.
      let policy = "";
      if (tipe) {
        policy = tipe === "public" || tipe === "open" ? "open"
          : tipe === "invite_only" || tipe === "invite" ? "invite"
          : tipe === "approval" ? "approval"
          : "";
        if (!policy) validasiTipeKeanggotaan(tipe);
      } else if (section === "open") {
        policy = "open";
      }
      if (policy) filter += `&join_policy=eq.${enc(policy)}`;
      if (section === "new") {
        const since = new Date(Date.now() - 7 * 24 * 3600_000).toISOString();
        filter += `&created_at=gte.${enc(since)}`;
      }
      if (search) {
        const aman = search.replace(/[(),*]/g, "");
        if (aman) {
          filter += `&or=(name.ilike.*${enc(aman)}*,tag.ilike.*${enc(aman)}*)`;
        }
      }
      if (cursor) {
        filter += `&or=(created_at.lt.${enc(cursor.t)},and(created_at.eq.${enc(cursor.t)},id.lt.${enc(cursor.id)}))`;
      }

      const sortCustom = sort === "level" || sort === "members";
      const fetchLimit = sortCustom ? 200 : limit + 1;
      const urutan = sort === "name" ? "name.asc,id.asc" : "created_at.desc,id.desc";
      const list = await deps.rows(
        `clans?select=*&${filter}&order=${urutan}&limit=${fetchLimit}`,
      );
      const hasMore = !sortCustom && list.length > limit;
      const slice = sortCustom ? list : (hasMore ? list.slice(0, limit) : list);
      // deno-lint-ignore no-explicit-any
      const ids = slice.map((c: any) => String(c.id));
      const [counts, progRows, equippedMap] = await Promise.all([
        hitungAnggotaMap(deps, ids),
        ids.length
          ? deps.rows(`clan_progression?select=clan_id,xp,level&clan_id=in.(${ids.map(enc).join(",")})&limit=${ids.length}`)
          : Promise.resolve([]),
        petaEquippedGacha(deps, ids),
      ]);
      // deno-lint-ignore no-explicit-any
      const progMap = new Map((progRows as any[]).map((p) => [String(p.clan_id), p]));
      // deno-lint-ignore no-explicit-any
      let items = slice.map((c: any) => bentukClan(c, counts.get(String(c.id)) ?? 0, progMap.get(String(c.id)), equippedMap.get(String(c.id))));
      if (sort === "level") {
        items = items.sort((a, b) => (b.level - a.level) || (b.total_xp - a.total_xp) || a.name.localeCompare(b.name)).slice(0, limit);
      } else if (sort === "members") {
        items = items.sort((a, b) => (b.member_count - a.member_count) || (b.level - a.level) || a.name.localeCompare(b.name)).slice(0, limit);
      }
      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.created_at), String(last.id)) : null;

      return deps.ok({ items, next_cursor });
    }

    // GET /clan/config — pengaturan publik biaya & syarat buat clan (dari clan_admin_settings)
    if (path === "/clan/config" && method === "GET") {
      const rows = await deps.rows(
        `clan_admin_settings?select=create_cost_kyrstal,create_min_level,gacha_cost_single,gacha_cost_ten,pity_legendary,pity_mythic&id=eq.1&limit=1`,
      );
      const s = rows[0] ?? {};
      return deps.ok({
        create_cost_kyrstal: Number(s.create_cost_kyrstal ?? 1000),
        create_min_level: Number(s.create_min_level ?? 20),
        gacha_cost_single: Number(s.gacha_cost_single ?? 500),
        gacha_cost_ten: Number(s.gacha_cost_ten ?? 5000),
        pity_legendary: Number(s.pity_legendary ?? 50),
        pity_mythic: Number(s.pity_mythic ?? 100),
        member_slot_price: HARGA_SLOT_ANGGOTA,
        member_slot_max_extra: MAKS_SLOT_TAMBAHAN,
        leader_slots: SLOT_LEADER_CLAN,
      });
    }

    // GET /clan/me — clan milik pengguna saat ini
    if (path === "/clan/me" && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);

      const mem = await deps.rows(
        `clan_members?select=clan_id,role,joined_at&user_id=eq.${enc(me.sub)}&limit=1`,
      );
      if (!mem.length) {
        return deps.ok({ clan: null, membership: null, permissions: [], settings: null });
      }
      const m = mem[0];
      const clanId = String(m.clan_id);
      const [clans, counts, settingsRows, progRows, equippedMap] = await Promise.all([
        deps.rows(`clans?select=*&id=eq.${enc(clanId)}&status=eq.active&limit=1`),
        hitungAnggotaMap(deps, [clanId]),
        deps.rows(`clan_settings?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
        deps.rows(`clan_progression?select=clan_id,xp,level&clan_id=eq.${enc(clanId)}&limit=1`),
        petaEquippedGacha(deps, [clanId]),
      ]);
      if (!clans.length) {
        return deps.ok({ clan: null, membership: null, permissions: [], settings: null });
      }
      const role: RoleClan = roleSah(m.role) ? m.role : "member";
      const permissions = MATRIKS_IZIN[role];
      const pendingRequests = permissions.includes("review_requests")
        ? await deps.rows(`clan_join_requests?select=id&clan_id=eq.${enc(clanId)}&status=eq.pending&limit=100`)
        : [];
      return deps.ok({
        clan: bentukClan(clans[0], counts.get(clanId) ?? 0, progRows[0], equippedMap.get(clanId)),
        membership: {
          user_id: me.sub,
          role,
          is_owner: clans[0].owner_id ? String(clans[0].owner_id) === me.sub : false,
          joined_at: String(m.joined_at),
        },
        permissions,
        settings: settingsRows[0] ?? null,
        pending_requests_count: pendingRequests.length,
      });
    }

    // POST /clan — buat clan baru
    if (path === "/clan" && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const body = await deps.readBody();

      const name = validasiNamaClan(body.name);
      const tag = validasiTagClan(body.tag);
      const description = validasiDeskripsiClan(body.description ?? "");
      const logoValid = validasiUrlMedia(body.logo_url ?? "", "URL logo");
      const bannerValid = validasiUrlMedia(body.banner_url ?? "", "URL banner");
      const logo_url = deps.normalisasiMediaUrl ? deps.normalisasiMediaUrl(logoValid) : logoValid;
      const banner_url = deps.normalisasiMediaUrl ? deps.normalisasiMediaUrl(bannerValid) : bannerValid;
      const membership_type = body.membership_type !== undefined
        ? validasiTipeKeanggotaan(body.membership_type)
        : "public";
      const max_members = body.max_members !== undefined
        ? validasiMaxMembers(body.max_members)
        : 30;

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_create", {
          p_actor: me.sub,
          p_name: name,
          p_tag: tag,
          p_description: description,
          p_logo_url: logo_url,
          p_banner_url: banner_url,
          p_membership_type: membership_type,
          p_max_members: max_members,
        }),
        "Gagal membuat clan.",
      );
      const clanId = String(res.clan_id);
      if (body.min_level !== undefined) {
        cekRpcOk(
          await deps.rpcJson("kyora_clan_set_min_level", {
            p_actor: me.sub, p_clan_id: clanId, p_min_level: validasiMinLevel(body.min_level),
          }),
          "Gagal menyimpan syarat masuk clan.",
        );
      }
      const [clans, settingsRows] = await Promise.all([
        deps.rows(`clans?select=*&id=eq.${enc(clanId)}&limit=1`),
        deps.rows(`clan_settings?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
      ]);
      return deps.ok({
        clan: bentukClan(clans[0], 1),
        settings: settingsRows[0] ?? null,
        role: "leader",
      });
    }

    // POST /clan/:id/badge-display — pilih tampilan badge (khusus clan terbuka-semua; Leader/Vice)
    const matchBadgeTampil = path.match(/^\/clan\/([^/]+)\/badge-display$/);
    if (matchBadgeTampil && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchBadgeTampil[1], "ID clan");
      const body = await deps.readBody();
      const mentah = body.level;
      let level: number | null = null;
      if (mentah !== null && mentah !== undefined) {
        level = Number(mentah);
        if (!Number.isInteger(level) || level < 1 || level > 1000) {
          throw tidakValid("Level badge harus bilangan bulat 1–1000.");
        }
      }
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_set_badge_display", { p_actor: me.sub, p_clan_id: clanId, p_level: level }),
        "Gagal mengganti badge clan.",
      );
      return deps.ok(res);
    }

    // Rute dengan /:id
    const matchId = path.match(/^\/clan\/([^/]+)$/);
    if (matchId && method === "GET") {
      const idStr = matchId[1];
      if (idStr === "list" || idStr === "me" || idStr === "config" || idStr === "levels" || idStr === "invites" || idStr === "requests") {
        return null;
      }
      const clanId = wajibUuid(idStr, "ID clan");
      const clans = await deps.rows(`clans?select=*&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const me = await deps.identify(req).catch(() => null);
      const [counts, settingsRows, myMem, myReq, myInv, progRows, equippedMap] = await Promise.all([
        hitungAnggotaMap(deps, [clanId]),
        deps.rows(`clan_settings?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
        me ? deps.rows(`clan_members?select=role,joined_at&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`) : Promise.resolve([]),
        me ? deps.rows(`clan_join_requests?select=id,status&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&status=eq.pending&limit=1`) : Promise.resolve([]),
        me ? deps.rows(`clan_invites?select=id,status,expires_at&clan_id=eq.${enc(clanId)}&invitee_id=eq.${enc(me.sub)}&status=eq.pending&limit=1`) : Promise.resolve([]),
        deps.rows(`clan_progression?select=clan_id,xp,level&clan_id=eq.${enc(clanId)}&limit=1`),
        petaEquippedGacha(deps, [clanId]),
      ]);

      const myRole: RoleClan | null = myMem.length && roleSah(myMem[0].role) ? myMem[0].role : null;
      return deps.ok({
        clan: bentukClan(clans[0], counts.get(clanId) ?? 0, progRows[0], equippedMap.get(clanId)),
        settings: myRole && punyaIzin(myRole, "edit_settings") ? (settingsRows[0] ?? null) : null,
        viewer: {
          is_member: Boolean(myRole),
          role: myRole,
          permissions: myRole ? MATRIKS_IZIN[myRole] : [],
          pending_request_id: myReq[0]?.id ? String(myReq[0].id) : null,
          pending_invite_id: myInv[0]?.id ? String(myInv[0].id) : null,
        },
      });
    }

    if (matchId && method === "PATCH") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchId[1], "ID clan");
      const body = await deps.readBody();

      const p_name = body.name !== undefined ? validasiNamaClan(body.name) : null;
      const p_tag = body.tag !== undefined ? validasiTagClan(body.tag) : null;
      const p_description = body.description !== undefined ? validasiDeskripsiClan(body.description) : null;
      const logoValid = body.logo_url !== undefined ? validasiUrlMedia(body.logo_url, "URL logo") : null;
      const bannerValid = body.banner_url !== undefined ? validasiUrlMedia(body.banner_url, "URL banner") : null;
      const p_logo_url = logoValid !== null
        ? (deps.normalisasiMediaUrl ? deps.normalisasiMediaUrl(logoValid) : logoValid)
        : null;
      const p_banner_url = bannerValid !== null
        ? (deps.normalisasiMediaUrl ? deps.normalisasiMediaUrl(bannerValid) : bannerValid)
        : null;
      const p_membership_type = body.membership_type !== undefined ? validasiTipeKeanggotaan(body.membership_type) : null;
      const p_max_members = body.max_members !== undefined ? validasiMaxMembers(body.max_members) : null;
      const p_min_level = body.min_level !== undefined ? validasiMinLevel(body.min_level) : null;

      if (
        p_name === null && p_tag === null && p_description === null &&
        p_logo_url === null && p_banner_url === null && p_membership_type === null &&
        p_max_members === null && p_min_level === null
      ) {
        throw tidakValid("Tidak ada perubahan yang dikirim.");
      }

      // Simpan URL logo/banner lama untuk dibersihkan di server bila pembaruan berhasil.
      const lamaRows = (p_logo_url !== null || p_banner_url !== null)
        ? await deps.rows(`clans?select=logo_url,banner_url&id=eq.${enc(clanId)}&limit=1`).catch(() => [])
        : [];
      const logoLama = String(lamaRows[0]?.logo_url ?? "");
      const bannerLama = String(lamaRows[0]?.banner_url ?? "");

      if (p_min_level !== null) {
        cekRpcOk(
          await deps.rpcJson("kyora_clan_set_min_level", {
            p_actor: me.sub, p_clan_id: clanId, p_min_level,
          }),
          "Gagal menyimpan syarat masuk clan.",
        );
      }
      const hanyaSyarat = p_name === null && p_tag === null && p_description === null &&
        p_logo_url === null && p_banner_url === null && p_membership_type === null && p_max_members === null;
      if (!hanyaSyarat) cekRpcOk(
        await deps.rpcJson("kyora_clan_update", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_name,
          p_tag,
          p_description,
          p_logo_url,
          p_banner_url,
          p_membership_type,
          p_max_members,
        }),
        "Gagal memperbarui clan.",
      );
      if (deps.hapusMedia) {
        const mediaDiganti: string[] = [];
        if (p_logo_url !== null && logoLama && logoLama !== p_logo_url) mediaDiganti.push(logoLama);
        if (p_banner_url !== null && bannerLama && bannerLama !== p_banner_url) mediaDiganti.push(bannerLama);
        if (mediaDiganti.length) {
          void deps.hapusMedia(mediaDiganti, ["clan", "lain"]);
        }
      }
      const [clans, counts] = await Promise.all([
        deps.rows(`clans?select=*&id=eq.${enc(clanId)}&limit=1`),
        hitungAnggotaMap(deps, [clanId]),
      ]);
      return deps.ok({ clan: bentukClan(clans[0], counts.get(clanId) ?? 0) });
    }

    const matchDisband = path.match(/^\/clan\/([^/]+)\/disband$/);
    if (matchDisband && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchDisband[1], "ID clan");
      const [lamaClan, lamaChat] = deps.hapusMedia
        ? await Promise.all([
          deps.rows(`clans?select=logo_url,banner_url&id=eq.${enc(clanId)}&limit=1`).catch(() => []),
          deps.rows(`clan_chat_messages?select=body&clan_id=eq.${enc(clanId)}&limit=2000`).catch(() => []),
        ])
        : [[], []];
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_disband", { p_actor: me.sub, p_clan_id: clanId }),
        "Gagal menghapus clan.",
      );
      if (deps.hapusMedia) {
        const mediaClan = [
          String(lamaClan[0]?.logo_url ?? ""),
          String(lamaClan[0]?.banner_url ?? ""),
        ].filter(Boolean);
        if (mediaClan.length) void deps.hapusMedia(mediaClan, ["clan", "lain"]);
        // deno-lint-ignore no-explicit-any
        const mediaChat = (lamaChat as any[]).map((r) => String(r?.body ?? "")).filter((b) => b.includes("/media/"));
        if (mediaChat.length) void deps.hapusMedia(mediaChat, ["chat_clan", "lain"]);
      }
      return deps.ok({ clan_id: clanId, status: String(res.status ?? "disbanded") });
    }

    // Jika /clan/me atau /clan/:id dengan method tak dikenal
    if (path === "/clan/me" || matchId || matchDisband) {
      throw dilarang("Metode tidak didukung pada rute ini.");
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
