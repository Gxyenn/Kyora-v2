/**
 *  Kyora · Clan · modul daily reward berdasarkan level clan
 */
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import { cekRpcOk, enc, wajibLogin, wajibUuid } from "./validation.ts";

export function hitungDailyReward(level: number) {
  const lvl = Math.max(1, level);
  return {
    reward_kyrstal: 10 + (lvl - 1) * 5,
    reward_xp: 50 + (lvl - 1) * 10,
  };
}

export const penanganReward: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // GET /clan/:id/daily-reward — status klaim & donasi hari ini (Asia/Jakarta)
    const matchStatus = path.match(/^\/clan\/([^/]+)\/daily-reward$/);
    if (matchStatus && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchStatus[1], "ID clan");

      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const mem = await deps.rows(`clan_members?select=role,joined_at&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Kamu bukan anggota clan ini.");

      // Anggota baru harus menunggu 24 jam sejak bergabung sebelum bisa klaim.
      const joinedMs = Date.parse(String(mem[0].joined_at ?? ""));
      const bukaKlaimMs = Number.isFinite(joinedMs) ? joinedMs + 24 * 60 * 60 * 1000 : 0;
      const waitSeconds = Math.max(0, Math.ceil((bukaKlaimMs - Date.now()) / 1000));

      const info = cekRpcOk(
        await deps.rpcJson("kyora_clan_daily_status", { p_actor: me.sub, p_clan_id: clanId }),
        "Gagal memuat status hadiah harian.",
      );
      const todayJakarta = String(info.claim_date);
      const claimRows = await deps.rows(
        `clan_daily_claims?select=*&user_id=eq.${enc(me.sub)}&claim_date=eq.${enc(todayJakarta)}&limit=1`,
      );
      const claimed = claimRows.length > 0;
      return deps.ok({
        ...info,
        timezone: "Asia/Jakarta",
        claim_wait_seconds: waitSeconds,
        claim_available_at: waitSeconds > 0 ? new Date(bukaKlaimMs).toISOString() : null,
        claimed,
        claim: claimed ? claimRows[0] : null,
      });
    }

    // POST /clan/:id/daily-target — Leader mengatur target donasi harian 0–100%
    const matchTarget = path.match(/^\/clan\/([^/]+)\/daily-target$/);
    if (matchTarget && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchTarget[1], "ID clan");
      const body = await deps.readBody();
      const pct = Number(body.pct);
      if (!Number.isInteger(pct) || pct < 0 || pct > 100) {
        throw tidakValid("Target harian harus bilangan bulat 0–100 persen.");
      }
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_set_daily_target", { p_actor: me.sub, p_clan_id: clanId, p_pct: pct }),
        "Gagal menyimpan target harian clan.",
      );
      return deps.ok(res);
    }

    // GET /clan/:id/donations — laporan donasi anggota (hari ini/minggu/total)
    const matchReport = path.match(/^\/clan\/([^/]+)\/donations$/);
    if (matchReport && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchReport[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang dapat melihat laporan donasi.");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_donations_report", { p_clan_id: clanId }),
        "Gagal memuat laporan donasi clan.",
      );
      const filter = (q.get("filter") ?? "").trim();
      // deno-lint-ignore no-explicit-any
      let items = Array.isArray(res.items) ? res.items : [];
      if (filter === "belum_donasi") items = items.filter((i: any) => Number(i.today_donated ?? 0) === 0);
      if (filter === "belum_target") items = items.filter((i: any) => i.target_met !== true);
      return deps.ok({ ...res, items, filter });
    }

    // POST /clan/:id/daily-reward/claim — klaim hadiah harian
    const matchClaim = path.match(/^\/clan\/([^/]+)\/daily-reward\/claim$/);
    if (matchClaim && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchClaim[1], "ID clan");

      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_claim_daily", {
          p_actor: me.sub,
          p_clan_id: clanId,
        }),
        "Gagal mengklaim hadiah harian clan.",
      );
      return deps.ok(res);
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
