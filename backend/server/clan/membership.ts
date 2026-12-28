/**
 *  Kyora · Clan · modul membership (join, leave, kick, role, transfer, request, invite)
 */
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import { bisaKelolaTarget, punyaIzin, roleSah } from "./permission.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import {
  cekRpcOk,
  decodeCursor,
  encodeCursor,
  enc,
  hitungOnline,
  parseLimit,
  petaPengguna,
  wajibLogin,
  wajibUuid,
} from "./validation.ts";

export const penanganMembership: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // GET /clan/invite-candidates — teman yang belum punya clan untuk diundang
    if (path === "/clan/invite-candidates" && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const rel = await deps.rows(
        `friendships?select=requester_id,addressee_id&status=eq.accepted&or=(requester_id.eq.${enc(me.sub)},addressee_id.eq.${enc(me.sub)})&limit=500`,
      );
      // deno-lint-ignore no-explicit-any
      const temanIds = rel.map((r: any) => String(r.requester_id) === me.sub ? String(r.addressee_id) : String(r.requester_id));
      if (!temanIds.length) return deps.ok({ items: [] });
      const anggota = await deps.rows(
        `clan_members?select=user_id&user_id=in.(${temanIds.map(enc).join(",")})&limit=${temanIds.length}`,
      );
      // deno-lint-ignore no-explicit-any
      const sudahPunyaClan = new Set(anggota.map((a: any) => String(a.user_id)));
      const kandidat = temanIds.filter((id) => !sudahPunyaClan.has(id));
      const usersMap = await petaPengguna(deps, kandidat);
      const items = kandidat.map((id) => {
        const u = usersMap.get(id);
        return {
          user_id: id,
          name: u ? String(u.name ?? "Pengguna") : "Pengguna",
          username: u?.username ? String(u.username) : null,
          avatar_url: u ? String(u.avatar_url ?? "") : "",
          avatar_frame: u ? String(u.avatar_frame ?? "") : "",
        };
      });
      return deps.ok({ items });
    }

    // GET /clan/invites/me — daftar undangan masuk untuk user yang login
    if (path === "/clan/invites/me" && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const limit = parseLimit(q, 20, 50);
      const cursor = decodeCursor(q.get("cursor"));

      let filter = `invitee_id=eq.${enc(me.sub)}&status=eq.pending&expires_at=gt.${enc(new Date().toISOString())}`;
      if (cursor) {
        filter += `&or=(created_at.lt.${enc(cursor.t)},and(created_at.eq.${enc(cursor.t)},id.lt.${enc(cursor.id)}))`;
      }

      const list = await deps.rows(
        `clan_invites?select=*&${filter}&order=created_at.desc,id.desc&limit=${limit + 1}`,
      );
      const hasMore = list.length > limit;
      const slice = hasMore ? list.slice(0, limit) : list;

      // deno-lint-ignore no-explicit-any
      const clanIds = [...new Set(slice.map((i: any) => String(i.clan_id)))];
      // deno-lint-ignore no-explicit-any
      const inviterIds = [...new Set(slice.map((i: any) => String(i.inviter_id)))];

      const [clansRows, usersMap] = await Promise.all([
        clanIds.length
          ? deps.rows(`clans?select=id,name,tag,logo_url,membership_type&id=in.(${clanIds.map(enc).join(",")})&limit=${clanIds.length}`)
          : Promise.resolve([]),
        petaPengguna(deps, inviterIds),
      ]);
      // deno-lint-ignore no-explicit-any
      const clanMap = new Map((clansRows as any[]).map((c) => [String(c.id), c]));

      // deno-lint-ignore no-explicit-any
      const items = slice.map((inv: any) => {
        const c = clanMap.get(String(inv.clan_id));
        const inviter = usersMap.get(String(inv.inviter_id));
        return {
          id: String(inv.id),
          clan_id: String(inv.clan_id),
          clan: c
            ? { id: String(c.id), name: String(c.name), tag: String(c.tag), logo_url: String(c.logo_url ?? "") }
            : null,
          inviter: inviter
            ? { id: String(inviter.id), name: String(inviter.name ?? ""), username: inviter.username ?? null, avatar_url: inviter.avatar_url ?? "" }
            : { id: String(inv.inviter_id), name: "Pengguna", username: null, avatar_url: "" },
          status: String(inv.status),
          created_at: String(inv.created_at),
          expires_at: String(inv.expires_at),
        };
      });

      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.created_at), String(last.id)) : null;
      return deps.ok({ items, next_cursor });
    }

    // POST /clan/invites/:inviteId/respond
    const matchRespInv = path.match(/^\/clan\/invites\/([^/]+)\/respond$/);
    if (matchRespInv && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const inviteId = wajibUuid(matchRespInv[1], "ID undangan");
      const body = await deps.readBody();
      const accept = body.accept === true;

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_respond_invite", {
          p_actor: me.sub,
          p_invite_id: inviteId,
          p_accept: accept,
        }),
        "Gagal memproses undangan.",
      );
      return deps.ok({ status: String(res.status), clan_id: String(res.clan_id) });
    }

    // POST /clan/requests/:requestId/cancel
    const matchCancelReq = path.match(/^\/clan\/requests\/([^/]+)\/cancel$/);
    if (matchCancelReq && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const requestId = wajibUuid(matchCancelReq[1], "ID permintaan");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_cancel_request", {
          p_actor: me.sub,
          p_request_id: requestId,
        }),
        "Gagal membatalkan permintaan.",
      );
      return deps.ok({ status: String(res.status) });
    }

    // GET /clan/:id/members (paginasi cursor: joined_at.asc,user_id.asc)
    const matchMembers = path.match(/^\/clan\/([^/]+)\/members$/);
    if (matchMembers && method === "GET") {
      const clanId = wajibUuid(matchMembers[1], "ID clan");
      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const limit = parseLimit(q, 25, 50);
      const cursor = decodeCursor(q.get("cursor"));

      let filter = `clan_id=eq.${enc(clanId)}`;
      if (cursor) {
        filter += `&or=(joined_at.gt.${enc(cursor.t)},and(joined_at.eq.${enc(cursor.t)},user_id.gt.${enc(cursor.id)}))`;
      }

      const list = await deps.rows(
        `clan_members?select=*&${filter}&order=joined_at.asc,user_id.asc&limit=${limit + 1}`,
      );
      const hasMore = list.length > limit;
      const slice = hasMore ? list.slice(0, limit) : list;
      // deno-lint-ignore no-explicit-any
      const memberIds = slice.map((m: any) => String(m.user_id));
      const usersMap = await petaPengguna(deps, memberIds);
      const xpRows = memberIds.length
        ? await deps.rows(`user_xp?select=user_id,xp&user_id=in.(${memberIds.map(enc).join(",")})&limit=${memberIds.length}`)
        : [];
      // deno-lint-ignore no-explicit-any
      const levelMap = new Map((xpRows as any[]).map((x) => [String(x.user_id), 1 + Math.floor(Number(x.xp ?? 0) / 1000)]));

      // deno-lint-ignore no-explicit-any
      const items = slice.map((m: any) => {
        const u = usersMap.get(String(m.user_id));
        return {
          user_id: String(m.user_id),
          role: String(m.role),
          joined_at: String(m.joined_at),
          name: u ? String(u.name ?? "") : "Pengguna",
          username: u?.username ? String(u.username) : null,
          public_id: u?.public_id ? String(u.public_id) : null,
          avatar_url: u ? String(u.avatar_url ?? "") : "",
          online: u ? hitungOnline(u.last_seen_at) : false,
          level: levelMap.get(String(m.user_id)) ?? 1,
          // Kelengkapan lencana/bingkai anggota, sama seperti payload chat/profil.
          role_global: u ? String(u.role ?? "member") : "member",
          tag: u ? String(u.tag ?? "") : "",
          is_developer: u?.is_developer === true,
          dev_tag_style: u ? String(u.dev_tag_style ?? "") : "",
          admin_tag_style: u ? String(u.admin_tag_style ?? "") : "",
          avatar_frame: u ? String(u.avatar_frame ?? "") : "",
          leader_level_rank: Number(u?.leader_level_rank ?? 0) || 0,
          leader_donor_rank: Number(u?.leader_donor_rank ?? 0) || 0,
          leader_giveaway_rank: Number(u?.leader_giveaway_rank ?? 0) || 0,
          premium_aktif: u?.premium_until ? Date.parse(String(u.premium_until)) > Date.now() : false,
          premium_tag_style: u ? String(u.premium_tag_style ?? "") : "",
          bio: u ? String(u.bio ?? "") : "",
        };
      });
      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.joined_at), String(last.user_id)) : null;
      return deps.ok({ items, next_cursor });
    }

    // POST /clan/:id/join
    const matchJoin = path.match(/^\/clan\/([^/]+)\/join$/);
    if (matchJoin && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchJoin[1], "ID clan");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_join", { p_actor: me.sub, p_clan_id: clanId }),
        "Gagal bergabung ke clan.",
      );
      return deps.ok({ clan_id: String(res.clan_id), role: String(res.role) });
    }

    // POST /clan/:id/leave
    const matchLeave = path.match(/^\/clan\/([^/]+)\/leave$/);
    if (matchLeave && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchLeave[1], "ID clan");
      cekRpcOk(
        await deps.rpcJson("kyora_clan_leave", { p_actor: me.sub, p_clan_id: clanId }),
        "Gagal keluar dari clan.",
      );
      return deps.ok({ ok: true, clan_id: clanId });
    }

    // GET /clan/:id/blacklist/search?q= — cari pengguna (username, nama, atau ID) untuk diblacklist
    const matchBlSearch = path.match(/^\/clan\/([^/]+)\/blacklist\/search$/);
    if (matchBlSearch && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchBlSearch[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      const peranku = mem.length ? mem[0].role : null;
      if (!roleSah(peranku) || !punyaIzin(peranku, "kick_member")) {
        throw dilarang("Kamu tidak punya izin mencari pengguna untuk blacklist.");
      }

      // Karakter yang punya arti di filter PostgREST dibuang agar kata kunci tak bisa menyelipkan filter lain.
      const kata = (q.get("q") ?? "").trim().replace(/^@/, "").replace(/[(),*:"\\%]/g, "").slice(0, 40);
      if (kata.length < 2) return deps.ok({ items: [] });

      const ditemukan = await deps.rows(
        `users?select=id,name,username,avatar_url,avatar_frame&or=(id.eq.${enc(kata)},username.ilike.*${enc(kata)}*,name.ilike.*${enc(kata)}*)&limit=15`,
      );
      const rendah = kata.toLowerCase();
      // deno-lint-ignore no-explicit-any
      const kandidat = ditemukan.filter((u: any) => String(u.id) !== me.sub);
      if (!kandidat.length) return deps.ok({ items: [] });

      // deno-lint-ignore no-explicit-any
      const daftarId = kandidat.map((u: any) => enc(String(u.id))).join(",");
      const [anggota, terblokir] = await Promise.all([
        deps.rows(`clan_members?select=user_id,role&clan_id=eq.${enc(clanId)}&user_id=in.(${daftarId})&limit=20`),
        deps.rows(`clan_blacklist?select=user_id&clan_id=eq.${enc(clanId)}&user_id=in.(${daftarId})&limit=20`),
      ]);
      // deno-lint-ignore no-explicit-any
      const peranDi = new Map<string, string>(anggota.map((a: any) => [String(a.user_id), String(a.role)]));
      // deno-lint-ignore no-explicit-any
      const daftarHitam = new Set<string>(terblokir.map((b: any) => String(b.user_id)));

      // deno-lint-ignore no-explicit-any
      const skor = (u: any) => {
        const uname = String(u.username ?? "").toLowerCase();
        if (String(u.id) === kata || uname === rendah) return 0;
        if (uname.startsWith(rendah)) return 1;
        return 2;
      };
      const items = kandidat
        // deno-lint-ignore no-explicit-any
        .sort((a: any, b: any) => skor(a) - skor(b))
        // deno-lint-ignore no-explicit-any
        .map((u: any) => {
          const id = String(u.id);
          const peran = peranDi.get(id) ?? null;
          const sudah = daftarHitam.has(id);
          const bisa = !sudah && (peran === null || (roleSah(peran) && peran !== "leader" && bisaKelolaTarget(peranku, peran)));
          return {
            user_id: id,
            name: String(u.name ?? "Pengguna"),
            username: u.username ? String(u.username) : null,
            avatar_url: String(u.avatar_url ?? ""),
            avatar_frame: String(u.avatar_frame ?? ""),
            role: peran,
            blacklisted: sudah,
            can_blacklist: bisa,
          };
        });
      return deps.ok({ items });
    }

    // GET /clan/:id/blacklist — daftar user yang diblacklist dari clan (Leader/Officer)
    const matchBlList = path.match(/^\/clan\/([^/]+)\/blacklist$/);
    if (matchBlList && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchBlList[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length || !punyaIzin(mem[0].role, "kick_member")) {
        throw dilarang("Kamu tidak punya izin melihat blacklist clan.");
      }
      const list = await deps.rows(
        `clan_blacklist?select=*&clan_id=eq.${enc(clanId)}&order=created_at.desc&limit=100`,
      );
      // deno-lint-ignore no-explicit-any
      const usersMap = await petaPengguna(deps, list.map((r: any) => String(r.user_id)));
      // deno-lint-ignore no-explicit-any
      const items = list.map((r: any) => {
        const u = usersMap.get(String(r.user_id));
        return {
          user_id: String(r.user_id),
          name: u ? String(u.name ?? "") : "Pengguna",
          username: u?.username ? String(u.username) : null,
          avatar_url: u ? String(u.avatar_url ?? "") : "",
          avatar_frame: u ? String(u.avatar_frame ?? "") : "",
          reason: String(r.reason ?? ""),
          banned_by: String(r.banned_by ?? ""),
          created_at: String(r.created_at),
        };
      });
      return deps.ok({ items });
    }

    // POST /clan/:id/blacklist — blacklist user (dikeluarkan bila anggota, tak bisa join sampai dicabut)
    const matchBlAdd = path.match(/^\/clan\/([^/]+)\/blacklist$/);
    if (matchBlAdd && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchBlAdd[1], "ID clan");
      const body = await deps.readBody();
      const targetId = String(body.user_id ?? "").trim();
      if (!targetId) throw tidakValid("user_id wajib diisi.");
      const reason = String(body.reason ?? "").trim().slice(0, 200);
      cekRpcOk(
        await deps.rpcJson("kyora_clan_blacklist_add", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_target_id: targetId,
          p_reason: reason,
        }),
        "Gagal memblacklist pengguna.",
      );
      return deps.ok({ ok: true, user_id: targetId });
    }

    // POST /clan/:id/blacklist/remove — cabut blacklist
    const matchBlDel = path.match(/^\/clan\/([^/]+)\/blacklist\/remove$/);
    if (matchBlDel && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchBlDel[1], "ID clan");
      const body = await deps.readBody();
      const targetId = String(body.user_id ?? "").trim();
      if (!targetId) throw tidakValid("user_id wajib diisi.");
      cekRpcOk(
        await deps.rpcJson("kyora_clan_blacklist_remove", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_target_id: targetId,
        }),
        "Gagal mencabut blacklist.",
      );
      return deps.ok({ ok: true, user_id: targetId });
    }

    // POST /clan/:id/kick
    const matchKick = path.match(/^\/clan\/([^/]+)\/kick$/);
    if (matchKick && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchKick[1], "ID clan");
      const body = await deps.readBody();
      const targetId = String(body.user_id ?? "").trim();
      if (!targetId) throw tidakValid("user_id wajib diisi.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_kick", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_target_id: targetId,
        }),
        "Gagal mengeluarkan anggota.",
      );
      return deps.ok({
        ok: true,
        pending: res.pending === true,
        request_id: res.request_id ? String(res.request_id) : null,
        kicked_user_id: res.pending === true ? null : targetId,
      });
    }

    // GET /clan/:id/kick-requests — daftar permintaan kick dari Officer yang menunggu tinjauan Leader
    const matchKickReqs = path.match(/^\/clan\/([^/]+)\/kick-requests$/);
    if (matchKickReqs && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchKickReqs[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length || !["leader", "officer"].includes(String(mem[0].role ?? ""))) {
        throw dilarang("Hanya Leader atau Officer yang bisa melihat permintaan kick.");
      }
      const list = await deps.rows(
        `clan_kick_requests?select=*&clan_id=eq.${enc(clanId)}&status=eq.pending&order=created_at.desc&limit=50`,
      );
      // deno-lint-ignore no-explicit-any
      const ids = list.flatMap((r: any) => [String(r.requester_id), String(r.target_id)]);
      const usersMap = await petaPengguna(deps, ids);
      // deno-lint-ignore no-explicit-any
      const items = list.map((r: any) => {
        const reqU = usersMap.get(String(r.requester_id));
        const tgtU = usersMap.get(String(r.target_id));
        return {
          id: String(r.id),
          requester_id: String(r.requester_id),
          requester_name: reqU ? String(reqU.name ?? "Pengguna") : "Pengguna",
          target_id: String(r.target_id),
          target_name: tgtU ? String(tgtU.name ?? "Pengguna") : "Pengguna",
          target_avatar: tgtU ? String(tgtU.avatar_url ?? "") : "",
          target_avatar_frame: tgtU ? String(tgtU.avatar_frame ?? "") : "",
          reason: String(r.reason ?? ""),
          created_at: String(r.created_at),
        };
      });
      return deps.ok({ items });
    }

    // POST /clan/:id/kick-requests/:requestId — Leader menyetujui / menolak permintaan kick dari Officer
    const matchKickReview = path.match(/^\/clan\/([^/]+)\/kick-requests\/([^/]+)$/);
    if (matchKickReview && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchKickReview[1], "ID clan");
      const requestId = wajibUuid(matchKickReview[2], "ID permintaan");
      const body = await deps.readBody();
      const approve = body.approve === true;
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_kick_review", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_request_id: requestId,
          p_approve: approve,
        }),
        "Gagal memproses permintaan kick.",
      );
      return deps.ok({ ok: true, approved: res.approved === true });
    }

    // POST /clan/:id/members/:userId/role
    const matchRole = path.match(/^\/clan\/([^/]+)\/members\/([^/]+)\/role$/);
    if (matchRole && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchRole[1], "ID clan");
      const targetId = decodeURIComponent(matchRole[2]).trim();
      if (!targetId) throw tidakValid("user_id target wajib diisi.");

      const body = await deps.readBody();
      const newRole = String(body.role ?? "").trim();
      if (!roleSah(newRole)) throw tidakValid("Role tidak valid.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_change_role", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_target_id: targetId,
          p_new_role: newRole,
        }),
        "Gagal mengubah role anggota.",
      );
      return deps.ok({ user_id: String(res.user_id), role: String(res.role) });
    }

    // POST /clan/:id/transfer
    const matchTransfer = path.match(/^\/clan\/([^/]+)\/transfer$/);
    if (matchTransfer && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchTransfer[1], "ID clan");
      const body = await deps.readBody();
      const targetId = String(body.user_id ?? "").trim();
      if (!targetId) throw tidakValid("user_id calon Leader wajib diisi.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_transfer_leader", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_target_id: targetId,
        }),
        "Gagal mentransfer kepemimpinan.",
      );
      const newLeaderId = String(res.new_leader_id);
      try {
        const clanRows = await deps.rows(`clans?select=name&id=eq.${enc(clanId)}&limit=1`);
        const namaClan = clanRows.length ? String(clanRows[0].name ?? "clan") : "clan";
        await deps.push?.(newLeaderId, "Kamu menjadi Leader clan", `Kamu sekarang menjadi Leader clan ${namaClan}.`, { type: "clan_leader_transfer", clan_id: clanId, event_id: `clan_leader:${clanId}:${newLeaderId}:${Math.floor(Date.now() / 60000)}` });
      } catch { /* notifikasi tambahan tidak boleh menggagalkan transfer */ }
      return deps.ok({
        new_leader_id: newLeaderId,
        previous_leader_role: String(res.previous_leader_role),
      });
    }

    // POST /clan/:id/request
    const matchReqCreate = path.match(/^\/clan\/([^/]+)\/request$/);
    if (matchReqCreate && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchReqCreate[1], "ID clan");
      const body = await deps.readBody();
      const message = String(body.message ?? "").trim();
      if (message.length > 200) throw tidakValid("Pesan permintaan maksimal 200 karakter.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_request", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_message: message,
        }),
        "Gagal mengirim permintaan bergabung.",
      );
      return deps.ok({ request_id: String(res.request_id), status: "pending" });
    }

    // GET /clan/:id/requests
    const matchReqList = path.match(/^\/clan\/([^/]+)\/requests$/);
    if (matchReqList && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchReqList[1], "ID clan");

      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length || !punyaIzin(mem[0].role, "review_requests")) {
        throw dilarang("Kamu tidak punya izin melihat daftar permintaan bergabung.");
      }

      const limit = parseLimit(q, 20, 50);
      const cursor = decodeCursor(q.get("cursor"));
      const status = (q.get("status") ?? "pending").trim();
      if (!["pending", "approved", "rejected", "cancelled"].includes(status)) {
        throw tidakValid("Status permintaan tidak valid.");
      }

      let filter = `clan_id=eq.${enc(clanId)}&status=eq.${enc(status)}`;
      if (cursor) {
        filter += `&or=(created_at.lt.${enc(cursor.t)},and(created_at.eq.${enc(cursor.t)},id.lt.${enc(cursor.id)}))`;
      }

      const list = await deps.rows(
        `clan_join_requests?select=*&${filter}&order=created_at.desc,id.desc&limit=${limit + 1}`,
      );
      const hasMore = list.length > limit;
      const slice = hasMore ? list.slice(0, limit) : list;
      // deno-lint-ignore no-explicit-any
      const usersMap = await petaPengguna(deps, slice.map((r: any) => String(r.user_id)));

      // deno-lint-ignore no-explicit-any
      const items = slice.map((r: any) => {
        const u = usersMap.get(String(r.user_id));
        return {
          id: String(r.id),
          user_id: String(r.user_id),
          name: u ? String(u.name ?? "") : "Pengguna",
          username: u?.username ? String(u.username) : null,
          avatar_url: u ? String(u.avatar_url ?? "") : "",
          avatar_frame: u ? String(u.avatar_frame ?? "") : "",
          message: String(r.message ?? ""),
          status: String(r.status),
          created_at: String(r.created_at),
        };
      });
      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.created_at), String(last.id)) : null;
      return deps.ok({ items, next_cursor });
    }

    // POST /clan/:id/requests/:requestId/decide
    const matchReqDecide = path.match(/^\/clan\/([^/]+)\/requests\/([^/]+)\/decide$/);
    if (matchReqDecide && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchReqDecide[1], "ID clan");
      const requestId = wajibUuid(matchReqDecide[2], "ID permintaan");
      const body = await deps.readBody();
      const approve = body.approve === true;

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_decide_request", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_request_id: requestId,
          p_approve: approve,
        }),
        "Gagal memproses permintaan bergabung.",
      );
      return deps.ok({ status: String(res.status), user_id: String(res.user_id) });
    }

    // POST /clan/:id/invite
    const matchInvite = path.match(/^\/clan\/([^/]+)\/invite$/);
    if (matchInvite && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchInvite[1], "ID clan");
      const body = await deps.readBody();
      const inviteeId = String(body.user_id ?? "").trim();
      if (!inviteeId) throw tidakValid("user_id tujuan wajib diisi.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_invite", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_invitee_id: inviteeId,
        }),
        "Gagal mengirim undangan.",
      );
      return deps.ok({ invite_id: String(res.invite_id), status: "pending" });
    }

    // GET /clan/:id/invites
    const matchInvitesList = path.match(/^\/clan\/([^/]+)\/invites$/);
    if (matchInvitesList && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchInvitesList[1], "ID clan");

      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length || !punyaIzin(mem[0].role, "invite_member")) {
        throw dilarang("Kamu tidak punya izin melihat daftar undangan clan.");
      }

      const limit = parseLimit(q, 20, 50);
      const cursor = decodeCursor(q.get("cursor"));
      const status = (q.get("status") ?? "pending").trim();
      if (!["pending", "accepted", "declined", "cancelled", "expired"].includes(status)) {
        throw tidakValid("Status undangan tidak valid.");
      }

      let filter = `clan_id=eq.${enc(clanId)}&status=eq.${enc(status)}`;
      if (cursor) {
        filter += `&or=(created_at.lt.${enc(cursor.t)},and(created_at.eq.${enc(cursor.t)},id.lt.${enc(cursor.id)}))`;
      }

      const list = await deps.rows(
        `clan_invites?select=*&${filter}&order=created_at.desc,id.desc&limit=${limit + 1}`,
      );
      const hasMore = list.length > limit;
      const slice = hasMore ? list.slice(0, limit) : list;
      // deno-lint-ignore no-explicit-any
      const ids = slice.flatMap((i: any) => [String(i.inviter_id), String(i.invitee_id)]);
      const usersMap = await petaPengguna(deps, ids);

      // deno-lint-ignore no-explicit-any
      const items = slice.map((i: any) => {
        const inviter = usersMap.get(String(i.inviter_id));
        const invitee = usersMap.get(String(i.invitee_id));
        return {
          id: String(i.id),
          inviter_id: String(i.inviter_id),
          inviter_name: inviter ? String(inviter.name ?? "") : "Pengguna",
          invitee_id: String(i.invitee_id),
          invitee_name: invitee ? String(invitee.name ?? "") : "Pengguna",
          invitee_avatar: invitee ? String(invitee.avatar_url ?? "") : "",
          status: String(i.status),
          created_at: String(i.created_at),
          expires_at: String(i.expires_at),
        };
      });
      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.created_at), String(last.id)) : null;
      return deps.ok({ items, next_cursor });
    }

    // POST /clan/:id/invites/:inviteId/cancel
    const matchCancelInv = path.match(/^\/clan\/([^/]+)\/invites\/([^/]+)\/cancel$/);
    if (matchCancelInv && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchCancelInv[1], "ID clan");
      const inviteId = wajibUuid(matchCancelInv[2], "ID undangan");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_cancel_invite", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_invite_id: inviteId,
        }),
        "Gagal membatalkan undangan.",
      );
      return deps.ok({ status: String(res.status) });
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
