/**
 *  Kyora · Clan · modul wallet bersama, donasi Kyrstal, dan ledger transaksi
 */
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import { MAKS_SLOT_TAMBAHAN } from "./permission.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import {
  cekRpcOk,
  decodeCursor,
  encodeCursor,
  enc,
  parseLimit,
  petaPengguna,
  wajibLogin,
  wajibUuid,
} from "./validation.ts";

export const penanganWallet: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // POST /clan/:id/member-slots — beli slot anggota (5.000 Kyrstal/slot dari kas clan)
    const matchSlot = path.match(/^\/clan\/([^/]+)\/member-slots$/);
    if (matchSlot && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchSlot[1], "ID clan");
      const body = await deps.readBody();
      const qty = body.amount === undefined ? 1 : Number(body.amount);
      if (!Number.isInteger(qty) || qty < 1 || qty > MAKS_SLOT_TAMBAHAN) {
        throw tidakValid(`Jumlah slot harus bilangan bulat 1–${MAKS_SLOT_TAMBAHAN}.`);
      }
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_buy_member_slots", { p_actor: me.sub, p_clan_id: clanId, p_qty: qty }),
        "Gagal membeli slot anggota.",
      );
      return deps.ok(res);
    }

    // POST /clan/:id/donate — donasi Kyrstal pribadi ke wallet clan
    const matchDonate = path.match(/^\/clan\/([^/]+)\/donate$/);
    if (matchDonate && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchDonate[1], "ID clan");
      const body = await deps.readBody();
      const amount = Number(body.amount);
      if (!Number.isInteger(amount) || amount < 1) {
        throw tidakValid("Jumlah donasi minimal 1 Kyrstal.");
      }
      const idempotencyKey = body.idempotency_key ? String(body.idempotency_key).trim().slice(0, 120) : null;
      const note = String(body.note ?? "").trim().slice(0, 200);

      // Developer utama berstatus Kyrstal tak terbatas di aplikasi, tetapi fungsi SQL mengecek
      // saldo asli. Kekurangannya dilengkapi dulu supaya donasi tidak ditolak "saldo tidak cukup".
      if (deps.adalahDevUtama?.(me) && deps.lengkapiSaldoDevUtama) {
        await deps.lengkapiSaldoDevUtama(me.sub, amount);
      }

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_donate", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_amount: amount,
          p_idempotency_key: idempotencyKey,
          p_note: note,
        }),
        "Donasi ke clan gagal.",
      );
      return deps.ok(res);
    }

    // GET /clan/:id/wallet — saldo wallet + riwayat ledger (paginasi cursor)
    const matchWallet = path.match(/^\/clan\/([^/]+)\/wallet$/);
    if (matchWallet && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchWallet[1], "ID clan");

      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang dapat melihat wallet clan.");

      const limit = parseLimit(q, 20, 50);
      const cursor = decodeCursor(q.get("cursor"));

      let filter = `clan_id=eq.${enc(clanId)}`;
      if (cursor) {
        filter += `&or=(created_at.lt.${enc(cursor.t)},and(created_at.eq.${enc(cursor.t)},id.lt.${enc(cursor.id)}))`;
      }

      const [walletRows, ledger] = await Promise.all([
        deps.rows(`clan_wallets?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
        deps.rows(`clan_wallet_ledger?select=*&${filter}&order=created_at.desc,id.desc&limit=${limit + 1}`),
      ]);

      const hasMore = ledger.length > limit;
      const slice = hasMore ? ledger.slice(0, limit) : ledger;
      // deno-lint-ignore no-explicit-any
      const actorIds = slice.map((l: any) => String(l.actor_id ?? "")).filter(Boolean);
      const usersMap = await petaPengguna(deps, actorIds);

      const wallet = walletRows[0] ?? { balance: 0, total_in: 0, total_out: 0 };
      // deno-lint-ignore no-explicit-any
      const items = slice.map((l: any) => {
        const u = l.actor_id ? usersMap.get(String(l.actor_id)) : null;
        return {
          id: String(l.id),
          tx_type: String(l.tx_type),
          amount: Number(l.amount),
          actor_id: l.actor_id ? String(l.actor_id) : null,
          actor_name: u ? String(u.name ?? "") : null,
          balance_before: Number(l.balance_before),
          balance_after: Number(l.balance_after),
          note: String(l.note ?? ""),
          created_at: String(l.created_at),
        };
      });
      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.created_at), String(last.id)) : null;

      return deps.ok({
        wallet: {
          balance: Number(wallet.balance ?? 0),
          total_in: Number(wallet.total_in ?? 0),
          total_out: Number(wallet.total_out ?? 0),
        },
        items,
        next_cursor,
      });
    }

    // POST /clan/:id/wallet/spend — pengeluaran dari wallet clan (khusus role berizin)
    const matchSpend = path.match(/^\/clan\/([^/]+)\/wallet\/spend$/);
    if (matchSpend && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchSpend[1], "ID clan");
      const body = await deps.readBody();
      const amount = Number(body.amount);
      if (!Number.isInteger(amount) || amount < 1 || amount > 1000000) {
        throw tidakValid("Jumlah pengeluaran harus bilangan bulat 1–1.000.000 Kyrstal.");
      }
      const note = String(body.note ?? "").trim();
      if (!note || note.length > 200) {
        throw tidakValid("Catatan pengeluaran wajib diisi (maks 200 karakter).");
      }
      const idempotencyKey = body.idempotency_key ? String(body.idempotency_key).trim().slice(0, 120) : null;

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_wallet_spend", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_amount: amount,
          p_note: note,
          p_idempotency_key: idempotencyKey,
        }),
        "Pengeluaran wallet clan gagal.",
      );
      return deps.ok(res);
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
