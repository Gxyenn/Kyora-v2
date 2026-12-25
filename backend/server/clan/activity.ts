/**
 *  Kyora · Clan · modul log aktivitas clan (paginasi cursor + filter action_type)
 */
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import {
  decodeCursor,
  encodeCursor,
  enc,
  parseLimit,
  petaPengguna,
  wajibLogin,
  wajibUuid,
} from "./validation.ts";

const ACTION_TYPE_RE = /^[a-z_]{3,40}$/;

export const penanganActivity: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // GET /clan/:id/activity?action_type=...&limit=20&cursor=...
    const match = path.match(/^\/clan\/([^/]+)\/activity$/);
    if (match && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(match[1], "ID clan");

      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang dapat melihat log aktivitas clan.");

      const limit = parseLimit(q, 20, 50);
      const cursor = decodeCursor(q.get("cursor"));
      const actionType = (q.get("action_type") ?? "").trim();
      const category = (q.get("category") ?? "").trim();
      const search = (q.get("q") ?? "").trim();

      let filter = `clan_id=eq.${enc(clanId)}`;
      if (actionType) {
        if (!ACTION_TYPE_RE.test(actionType)) throw tidakValid("Filter action_type tidak valid.");
        filter += `&action_type=eq.${enc(actionType)}`;
      }
      if (category) {
        if (!["umum", "ekonomi", "member", "pengaturan"].includes(category)) {
          throw tidakValid("Kategori aktivitas tidak valid.");
        }
        filter += `&category=eq.${enc(category)}`;
      }
      if (search) {
        const aman = search.replace(/[(),*]/g, "").slice(0, 60);
        if (aman) {
          const users = await deps.rows(
            `users?select=id&or=(name.ilike.*${enc(aman)}*,username.ilike.*${enc(aman)}*)&limit=50`,
          );
          // deno-lint-ignore no-explicit-any
          const ids = users.map((u: any) => String(u.id)).filter(Boolean);
          if (ids.length) {
            filter += `&or=(summary.ilike.*${enc(aman)}*,actor_id.in.(${ids.map(enc).join(",")}),target_id.in.(${ids.map(enc).join(",")}))`;
          } else {
            filter += `&summary=ilike.*${enc(aman)}*`;
          }
        }
      }
      if (cursor) {
        filter += `&or=(created_at.lt.${enc(cursor.t)},and(created_at.eq.${enc(cursor.t)},id.lt.${enc(cursor.id)}))`;
      }

      const list = await deps.rows(
        `clan_activity?select=*&${filter}&order=created_at.desc,id.desc&limit=${limit + 1}`,
      );
      const hasMore = list.length > limit;
      const slice = hasMore ? list.slice(0, limit) : list;
      // deno-lint-ignore no-explicit-any
      const actorIds = slice.map((a: any) => String(a.actor_id ?? "")).filter(Boolean);
      const usersMap = await petaPengguna(deps, actorIds);

      // deno-lint-ignore no-explicit-any
      const items = slice.map((a: any) => {
        const u = a.actor_id ? usersMap.get(String(a.actor_id)) : null;
        return {
          id: String(a.id),
          action_type: String(a.action_type),
          category: String(a.category ?? "umum"),
          actor_id: a.actor_id ? String(a.actor_id) : null,
          actor_name: u ? String(u.name ?? "") : null,
          actor_avatar: u ? String(u.avatar_url ?? "") : "",
          target_id: a.target_id ? String(a.target_id) : null,
          summary: String(a.summary),
          metadata: a.metadata ?? {},
          created_at: String(a.created_at),
        };
      });

      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.created_at), String(last.id)) : null;
      return deps.ok({ items, next_cursor });
    }

    // GET /clan/notifications — notifikasi clan milik pengguna
    if (path === "/clan/notifications" && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const limit = parseLimit(q, 20, 50);
      const items = await deps.rows(
        `clan_notifications?select=*&user_id=eq.${enc(me.sub)}&order=created_at.desc,id.desc&limit=${limit}`,
      );
      const unread = items.filter((n) => !n.read_at).length;
      return deps.ok({ items, unread });
    }

    // POST /clan/notifications/read — tandai semua notifikasi dibaca
    if (path === "/clan/notifications/read" && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const res = await deps.rpcJson("kyora_clan_mark_notifications_read", { p_actor: me.sub });
      return deps.ok(res);
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
