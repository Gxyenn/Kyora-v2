/**
 * Kyora · Clan · modul gacha emblem/warna, pity, refund duplikat, dan riwayat pull.
 */
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import type { ClanDeps, KonteksClan, PenanganRute } from "./types.ts";
import { cekRpcOk, enc, parseLimit, petaPengguna, wajibLogin, wajibUuid } from "./validation.ts";

async function lengkapiRiwayatGacha(
  deps: ClanDeps,
  clanId: string,
  // deno-lint-ignore no-explicit-any
  history: any[],
  // deno-lint-ignore no-explicit-any
  itemMap: Map<string, any>,
) {
  const actorIds = [...new Set(history.map((h) => String(h.actor_id ?? "")).filter(Boolean))];
  const [usersMap, memberRows] = await Promise.all([
    petaPengguna(deps, actorIds),
    actorIds.length
      ? deps.rows(
        `clan_members?select=user_id,role&clan_id=eq.${enc(clanId)}&user_id=in.(${actorIds.map(enc).join(",")})&limit=${actorIds.length}`,
      )
      : Promise.resolve([]),
  ]);
  // deno-lint-ignore no-explicit-any
  const roleMap = new Map((memberRows as any[]).map((m) => [String(m.user_id), String(m.role ?? "member")]));
  return history.map((h) => {
    const it = itemMap.get(String(h.item_id));
    const u = usersMap.get(String(h.actor_id ?? ""));
    return {
      ...h,
      item_name: String(h.item_name || it?.name || h.item_id),
      kind: String(it?.kind ?? ""),
      icon: String(it?.icon ?? (it?.kind === "warna" ? "warna" : "perisai")),
      color_hex: String(it?.color_hex ?? "#8B5CF6"),
      batch_size: Number(h.batch_size ?? 1),
      actor_name: u ? String(u.name ?? "Pengguna") : "",
      actor_avatar: u ? String(u.avatar_url ?? "") : "",
      actor_public_id: u && u.public_id != null ? String(u.public_id) : "",
      actor_role: roleMap.get(String(h.actor_id ?? "")) ?? "member",
    };
  });
}

export const penanganGacha: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // GET /clan/gacha/catalog — katalog item gacha aktif
    if (path === "/clan/gacha/catalog" && method === "GET") {
      const items = await deps.rows(
        `clan_gacha_items?select=*&is_active=eq.true&order=rarity.asc,kind.asc,name.asc&limit=1000`,
      );
      return deps.ok({ items });
    }

    // GET /clan/:id/gacha — katalog + inventori + terpasang + pity + riwayat
    const matchInfo = path.match(/^\/clan\/([^/]+)\/gacha$/);
    if (matchInfo && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchInfo[1], "ID clan");
      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa membuka gacha clan.");

      const [catalog, inventory, equipped, pity, history, hargaRows] = await Promise.all([
        deps.rows(`clan_gacha_items?select=*&is_active=eq.true&order=rarity.asc,kind.asc,name.asc&limit=1000`),
        deps.rows(`clan_gacha_inventory?select=*&clan_id=eq.${enc(clanId)}&limit=1000`),
        deps.rows(`clan_gacha_equipped?select=*&clan_id=eq.${enc(clanId)}&limit=10`),
        deps.rows(`clan_gacha_pity?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
        deps.rows(`clan_gacha_history?select=*&clan_id=eq.${enc(clanId)}&order=created_at.desc,id.desc&limit=30`),
        deps.rows(`clan_admin_settings?select=gacha_cost_single,gacha_cost_ten&id=eq.1&limit=1`).catch(() => []),
      ]);
      // deno-lint-ignore no-explicit-any
      const harga = ((hargaRows as any[])[0] ?? {}) as Record<string, unknown>;
      // deno-lint-ignore no-explicit-any
      const ownedSet = new Set(inventory.map((o: any) => String(o.item_id)));
      // deno-lint-ignore no-explicit-any
      const equippedMap = new Map(equipped.map((e: any) => [String(e.kind), String(e.item_id)]));
      // deno-lint-ignore no-explicit-any
      const itemMap = new Map(catalog.map((c: any) => [String(c.id), c]));
      // Hitung peluang per item dari rate rarity dibagi jumlah item aktif pada rarity itu.
      const rates = { C: 90, E: 9, L: 1 } as Record<string, number>;
      const jumlahRarity: Record<string, number> = {};
      // deno-lint-ignore no-explicit-any
      for (const c of catalog as any[]) {
        const r = String(c.rarity);
        jumlahRarity[r] = (jumlahRarity[r] ?? 0) + 1;
      }
      // deno-lint-ignore no-explicit-any
      const items = catalog.map((c: any) => {
        const r = String(c.rarity);
        const chance = (rates[r] ?? 0) / Math.max(1, jumlahRarity[r] ?? 1);
        return {
          ...c,
          weight: Number(c.weight ?? 1),
          icon: String(c.icon ?? (c.kind === "warna" ? "warna" : "perisai")),
          chance_percent: 0, // peluang tidak lagi ditampilkan ke pemain
          owned: ownedSet.has(String(c.id)),
          equipped: equippedMap.get(String(c.kind)) === String(c.id),
        };
      });
      const historyLengkap = await lengkapiRiwayatGacha(deps, clanId, history as unknown[], itemMap);
      return deps.ok({
        items,
        inventory,
        equipped,
        pity: pity[0] ?? { pulls_since_legendary: 0, pulls_since_mythic: 0, total_pulls: 0 },
        history: historyLengkap,
        rates: {},
        costs: { single: Number(harga.gacha_cost_single ?? 500), ten: Number(harga.gacha_cost_ten ?? 5000) },
        refunds: { C: 50, E: 100, L: 300, M: 800 },
      });
    }

    // POST /clan/:id/gacha/pull — tarik 1x atau 10x dari kas clan
    const matchPull = path.match(/^\/clan\/([^/]+)\/gacha\/pull$/);
    if (matchPull && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchPull[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa melakukan gacha clan.");
      const role = String((mem[0] as { role?: string }).role ?? "");
      if (role !== "leader" && role !== "vice") {
        throw dilarang("Hanya Leader atau Vice Leader yang bisa menarik gacha clan.");
      }
      const body = await deps.readBody();
      const count = body.count === undefined ? 1 : Number(body.count);
      if (!Number.isInteger(count) || (count !== 1 && count !== 10)) {
        throw tidakValid("Jumlah pull harus 1 atau 10.");
      }
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_gacha_pull", { p_actor: me.sub, p_clan_id: clanId, p_count: count }),
        "Gagal melakukan gacha clan.",
      );
      return deps.ok(res);
    }

    // POST /clan/:id/gacha/equip — pasang emblem atau warna
    const matchEquip = path.match(/^\/clan\/([^/]+)\/gacha\/equip$/);
    if (matchEquip && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchEquip[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa memasang item gacha clan.");
      const role = String((mem[0] as { role?: string }).role ?? "");
      if (role !== "leader" && role !== "vice") {
        throw dilarang("Hanya Leader atau Vice Leader yang bisa memasang emblem/warna clan.");
      }
      const body = await deps.readBody();
      const itemId = String(body.item_id ?? "").trim();
      if (!itemId) throw tidakValid("item_id wajib diisi.");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_gacha_equip", { p_actor: me.sub, p_clan_id: clanId, p_item_id: itemId }),
        "Gagal memasang item gacha clan.",
      );
      return deps.ok(res);
    }

    // GET /clan/:id/gacha/history — riwayat pull
    const matchHistory = path.match(/^\/clan\/([^/]+)\/gacha\/history$/);
    if (matchHistory && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchHistory[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa melihat riwayat gacha.");
      const limit = parseLimit(q, 30, 50);
      const [items, catalog] = await Promise.all([
        deps.rows(`clan_gacha_history?select=*&clan_id=eq.${enc(clanId)}&order=created_at.desc,id.desc&limit=${limit}`),
        deps.rows(`clan_gacha_items?select=id,name,kind,icon,color_hex&limit=1000`),
      ]);
      // deno-lint-ignore no-explicit-any
      const itemMap = new Map((catalog as any[]).map((c) => [String(c.id), c]));
      const lengkap = await lengkapiRiwayatGacha(deps, clanId, items as unknown[], itemMap);
      return deps.ok({ items: lengkap });
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
