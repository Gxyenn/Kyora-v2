/**
 * Kyora · Clan · modul Clan Hall (nobar): state room, daftar penonton, chat ringkas.
 *
 * Backend Kyora belum menyediakan WebSocket/SSE (realtime memakai polling, sama seperti chat).
 * Klien melakukan polling state + heartbeat; posisi diproyeksikan dari `updated_at` + `server_time`.
 */
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import { cariKataKasarClan } from "./kataKasar.ts";
import { cekRpcOk, enc, petaPengguna, wajibLogin, wajibUuid } from "./validation.ts";

export const penanganHall: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, deps } = k;

  try {
    // GET /clan/:id/hall — state room + penonton aktif + chat ringkas
    const matchHall = path.match(/^\/clan\/([^/]+)\/hall$/);
    if (matchHall && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchHall[1], "ID clan");
      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa masuk Clan Hall.");

      const [rooms, viewers, messages] = await Promise.all([
        deps.rows(`clan_hall_rooms?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
        deps.rows(`clan_hall_viewers?select=user_id,last_seen_at&clan_id=eq.${enc(clanId)}&order=last_seen_at.desc&limit=100`),
        deps.rows(`clan_hall_messages?select=*&clan_id=eq.${enc(clanId)}&order=created_at.desc,id.desc&limit=30`),
      ]);
      const aktif = viewers.filter((v) => {
        const t = Date.parse(String(v.last_seen_at));
        return !Number.isNaN(t) && Date.now() - t <= 30_000;
      });
      // deno-lint-ignore no-explicit-any
      const msgAsc = [...messages].reverse();
      const userIds = [
        // deno-lint-ignore no-explicit-any
        ...aktif.map((v: any) => String(v.user_id)),
        // deno-lint-ignore no-explicit-any
        ...msgAsc.map((m: any) => String(m.user_id)),
      ];
      const usersMap = await petaPengguna(deps, userIds);
      const room = rooms[0] ?? {
        clan_id: clanId, anime_slug: "", anime_title: "", episode_slug: "", episode_title: "",
        position_seconds: 0, is_playing: false, host_id: null, updated_by: null, updated_at: new Date().toISOString(),
      };
      return deps.ok({
        room,
        server_time: new Date().toISOString(),
        // deno-lint-ignore no-explicit-any
        viewers: aktif.map((v: any) => {
          const u = usersMap.get(String(v.user_id));
          return {
            user_id: String(v.user_id),
            name: u ? String(u.name ?? "Pengguna") : "Pengguna",
            avatar_url: u ? String(u.avatar_url ?? "") : "",
            last_seen_at: String(v.last_seen_at),
          };
        }),
        // deno-lint-ignore no-explicit-any
        messages: msgAsc.map((m: any) => {
          const u = usersMap.get(String(m.user_id));
          return {
            id: String(m.id),
            user_id: String(m.user_id),
            name: u ? String(u.name ?? "Pengguna") : "Pengguna",
            avatar_url: u ? String(u.avatar_url ?? "") : "",
            body: String(m.body),
            created_at: String(m.created_at),
          };
        }),
      });
    }

    // POST /clan/:id/hall/update — host (Leader/Vice) mengubah tontonan/posisi/play
    const matchUpdate = path.match(/^\/clan\/([^/]+)\/hall\/update$/);
    if (matchUpdate && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchUpdate[1], "ID clan");
      const body = await deps.readBody();
      const pos = body.position_seconds === undefined ? 0 : Number(body.position_seconds);
      if (!Number.isFinite(pos) || pos < 0 || pos > 86400) throw tidakValid("Posisi pemutaran tidak valid.");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_hall_update", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_anime_slug: String(body.anime_slug ?? "").slice(0, 200),
          p_anime_title: String(body.anime_title ?? "").slice(0, 200),
          p_episode_slug: String(body.episode_slug ?? "").slice(0, 200),
          p_episode_title: String(body.episode_title ?? "").slice(0, 200),
          p_position_seconds: pos,
          p_is_playing: body.is_playing === true,
        }),
        "Gagal memperbarui state Clan Hall.",
      );
      return deps.ok(res);
    }

    // POST /clan/:id/hall/heartbeat — tandai penonton aktif
    const matchBeat = path.match(/^\/clan\/([^/]+)\/hall\/heartbeat$/);
    if (matchBeat && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchBeat[1], "ID clan");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_hall_heartbeat", { p_actor: me.sub, p_clan_id: clanId }),
        "Gagal memperbarui daftar penonton.",
      );
      return deps.ok(res);
    }

    // POST /clan/:id/hall/chat — kirim chat ringkas Hall
    const matchChat = path.match(/^\/clan\/([^/]+)\/hall\/chat$/);
    if (matchChat && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const muteRes = await deps.cekMute?.(me.sub);
      if (muteRes) return muteRes;
      const clanId = wajibUuid(matchChat[1], "ID clan");
      const body = await deps.readBody();
      const text = String(body.body ?? "").replace(/<[^>]*>/g, "").trim();
      if (text.length < 1 || text.length > 300) throw tidakValid("Pesan Hall harus 1–300 karakter.");
      if (cariKataKasarClan(text)) {
        throw tidakValid("Pesan memuat kata yang tidak boleh dipakai. Tolong tulis dengan cara lain.");
      }
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_hall_chat_send", { p_actor: me.sub, p_clan_id: clanId, p_body: text }),
        "Gagal mengirim pesan Hall.",
      );
      return deps.ok(res);
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
