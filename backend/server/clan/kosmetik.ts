/**
 *  Kyora · Clan · modul kosmetik (katalog, kepemilikan, pembelian wallet, pasang)
 */
import { keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import { cekRpcOk, enc, wajibLogin, wajibUuid } from "./validation.ts";

export const penanganKosmetik: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, deps } = k;

  try {
    // GET /clan/cosmetics/catalog — daftar semua kosmetik aktif
    if (path === "/clan/cosmetics/catalog" && method === "GET") {
      const catalog = await deps.rows(
        `clan_cosmetics?select=*&is_active=eq.true&order=kind.asc,required_level.asc,price_kyrstal.asc&limit=100`,
      );
      return deps.ok({ items: catalog });
    }

    // GET /clan/:id/cosmetics — katalog + milik clan + sedang dipakai
    const matchGet = path.match(/^\/clan\/([^/]+)\/cosmetics$/);
    if (matchGet && method === "GET") {
      const clanId = wajibUuid(matchGet[1], "ID clan");
      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const [catalog, owned, equipped] = await Promise.all([
        deps.rows(`clan_cosmetics?select=*&is_active=eq.true&order=kind.asc,required_level.asc,price_kyrstal.asc&limit=100`),
        deps.rows(`clan_owned_cosmetics?select=*&clan_id=eq.${enc(clanId)}&limit=100`),
        deps.rows(`clan_equipped_cosmetics?select=*&clan_id=eq.${enc(clanId)}&limit=20`),
      ]);

      // deno-lint-ignore no-explicit-any
      const ownedSet = new Set(owned.map((o: any) => String(o.cosmetic_id)));
      // deno-lint-ignore no-explicit-any
      const equippedMap = new Map(equipped.map((e: any) => [String(e.kind), String(e.cosmetic_id)]));

      return deps.ok({
        // deno-lint-ignore no-explicit-any
        catalog: catalog.map((c: any) => ({
          ...c,
          owned: ownedSet.has(String(c.id)),
          equipped: equippedMap.get(String(c.kind)) === String(c.id),
        })),
        owned,
        equipped,
      });
    }

    // POST /clan/:id/cosmetics/:cosmeticId/buy
    const matchBuy = path.match(/^\/clan\/([^/]+)\/cosmetics\/([^/]+)\/buy$/);
    if (matchBuy && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchBuy[1], "ID clan");
      const cosmeticId = decodeURIComponent(matchBuy[2]).trim();
      if (!cosmeticId) throw tidakValid("ID kosmetik wajib diisi.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_buy_cosmetic", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_cosmetic_id: cosmeticId,
        }),
        "Gagal membeli kosmetik clan.",
      );
      return deps.ok(res);
    }

    // POST /clan/:id/cosmetics/:cosmeticId/equip
    const matchEquip = path.match(/^\/clan\/([^/]+)\/cosmetics\/([^/]+)\/equip$/);
    if (matchEquip && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchEquip[1], "ID clan");
      const cosmeticId = decodeURIComponent(matchEquip[2]).trim();
      if (!cosmeticId) throw tidakValid("ID kosmetik wajib diisi.");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_equip_cosmetic", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_cosmetic_id: cosmeticId,
        }),
        "Gagal memasang kosmetik clan.",
      );
      return deps.ok(res);
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
