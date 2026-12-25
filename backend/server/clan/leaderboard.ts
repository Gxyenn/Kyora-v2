/**
 *  Kyora · Clan · modul leaderboard dan season
 */
import { petaEquippedGacha } from "./clan.ts";
import { dilarang, keBalasan, tidakDitemukan, tidakValid } from "./errors.ts";
import { roleSah, punyaIzin } from "./permission.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import { cekRpcOk, enc, parseLimit, wajibLogin, wajibUuid } from "./validation.ts";

/**
 * Peringkat cadangan tanpa RPC: skor = XP total (atau level). Periode mingguan/bulanan memakai
 * XP total karena riwayat periode hanya dihitung oleh RPC.
 */
async function peringkatCadangan(
  deps: KonteksClan["deps"],
  metric: string,
  limit: number,
  offset: number,
  // deno-lint-ignore no-explicit-any
): Promise<any> {
  // deno-lint-ignore no-explicit-any
  const clans = (await deps.rows(
    `clans?select=id,name,tag,logo_url,membership_type,created_by&status=eq.active&limit=500`,
  )) as any[];
  // Clan buatan/pimpinan akun staf (developer/admin/moderator/owner) tidak ikut peringkat.
  // deno-lint-ignore no-explicit-any
  const lead = (await deps.rows(`clan_members?select=clan_id,user_id&role=eq.leader&limit=10000`).catch(() => [])) as any[];
  const userIds = [...new Set([...clans.map((c) => String(c.created_by ?? "")), ...lead.map((m) => String(m.user_id))].filter(Boolean))];
  const staf = new Set<string>();
  if (userIds.length) {
    // deno-lint-ignore no-explicit-any
    const us = (await deps.rows(`users?select=id,role,is_developer,tag&id=in.(${userIds.map(enc).join(",")})&limit=${userIds.length}`).catch(() => [])) as any[];
    const tagStaf = ["developer", "moderator", "admin", "owner", "staff", "staf"];
    for (const u of us) {
      const role = String(u.role ?? "").toLowerCase();
      const tag = String(u.tag ?? "").trim().toLowerCase();
      if (u.is_developer === true || ["admin", "moderator", "developer", "owner"].includes(role) || tagStaf.includes(tag)) staf.add(String(u.id));
    }
  }
  const stafClan = new Set<string>([
    ...clans.filter((c) => staf.has(String(c.created_by ?? ""))).map((c) => String(c.id)),
    ...lead.filter((m) => staf.has(String(m.user_id))).map((m) => String(m.clan_id)),
  ]);
  const ids = clans.map((c) => String(c.id)).filter((id) => !stafClan.has(id));
  if (!ids.length) {
    return { ok: true, metric, period: "all", total: 0, limit, offset, items: [] };
  }
  const daftarId = ids.map(enc).join(",");
  const [prog, anggota] = await Promise.all([
    // deno-lint-ignore no-explicit-any
    deps.rows(`clan_progression?select=clan_id,xp,level&clan_id=in.(${daftarId})&limit=${ids.length}`).catch(() => []) as Promise<any[]>,
    // deno-lint-ignore no-explicit-any
    deps.rows(`clan_members?select=clan_id&clan_id=in.(${daftarId})&limit=10000`).catch(() => []) as Promise<any[]>,
  ]);
  const progMap = new Map(prog.map((p) => [String(p.clan_id), p]));
  const jumlah = new Map<string, number>();
  for (const m of anggota) jumlah.set(String(m.clan_id), (jumlah.get(String(m.clan_id)) ?? 0) + 1);
  const baris = clans.filter((c) => !stafClan.has(String(c.id))).map((c) => {
    const p = progMap.get(String(c.id));
    const xp = Number(p?.xp ?? 0);
    const level = Number(p?.level ?? 1);
    return {
      clan_id: String(c.id),
      name: String(c.name ?? ""),
      tag: String(c.tag ?? ""),
      logo_url: String(c.logo_url ?? ""),
      membership_type: String(c.membership_type ?? ""),
      level,
      total_xp: xp,
      member_count: jumlah.get(String(c.id)) ?? 0,
      score: metric === "level" ? level : xp,
    };
  });
  baris.sort((a, b) => (b.score - a.score) || (b.level - a.level) || (b.total_xp - a.total_xp) || a.clan_id.localeCompare(b.clan_id));
  const items = baris.slice(offset, offset + limit).map((b, i) => ({ rank: offset + i + 1, ...b }));
  return { ok: true, metric, period: "all", total: baris.length, limit, offset, items };
}

export const penanganLeaderboard: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // GET /clan/leaderboard?metric=xp|level|activity&period=weekly|monthly|all&limit=20&offset=0
    if (path === "/clan/leaderboard" && method === "GET") {
      const metric = (q.get("metric") ?? "xp").trim();
      const period = (q.get("period") ?? "all").trim();
      if (!["xp", "level", "activity"].includes(metric)) {
        throw tidakValid("Metric leaderboard harus xp, level, atau activity.");
      }
      if (!["weekly", "monthly", "all"].includes(period)) {
        throw tidakValid("Periode leaderboard harus weekly, monthly, atau all.");
      }
      const limit = parseLimit(q, 20, 50);
      const offsetRaw = Number(q.get("offset") ?? "0");
      const offset = Number.isInteger(offsetRaw) && offsetRaw >= 0 ? offsetRaw : 0;

      // Jalur utama: RPC. Bila fungsi/kolom di database belum siap (migrasi tertunda), jangan gagalkan
      // halaman — hitung peringkat langsung dari tabel supaya Leaderboard Clan tetap tampil.
      // deno-lint-ignore no-explicit-any
      let res: any;
      try {
        res = cekRpcOk(
          await deps.rpcJson("kyora_clan_leaderboard", {
            p_metric: metric,
            p_period: period,
            p_limit: limit,
            p_offset: offset,
          }),
          "Gagal memuat leaderboard clan.",
        );
      } catch (_err) {
        res = await peringkatCadangan(deps, metric, limit, offset);
      }
      // Lengkapi banner_url serta warna & emblem gacha terpasang agar Leaderboard menampilkan banner clan.
      // deno-lint-ignore no-explicit-any
      const rawItems = Array.isArray(res.items) ? (res.items as any[]) : [];
      const clanIds = [...new Set(rawItems.map((it) => String(it.clan_id ?? "")).filter(Boolean))];
      if (clanIds.length) {
        const [clansRows, equippedMap] = await Promise.all([
          deps.rows(`clans?select=id,banner_url&id=in.(${clanIds.map(enc).join(",")})&limit=${clanIds.length}`).catch(() => []),
          petaEquippedGacha(deps, clanIds),
        ]);
        // deno-lint-ignore no-explicit-any
        const bannerMap = new Map((clansRows as any[]).map((c) => [String(c.id), String(c.banner_url ?? "")]));
        res.items = rawItems.map((it) => {
          const cid = String(it.clan_id ?? "");
          const eq = equippedMap.get(cid);
          return {
            ...it,
            banner_url: bannerMap.get(cid) ?? "",
            equipped_color_hex: String(eq?.color_hex ?? ""),
            equipped_emblem_icon: String(eq?.emblem_icon ?? ""),
          };
        });
      }
      return deps.ok(res);
    }

    // GET /clan/seasons — daftar season & season aktif saat ini
    if (path === "/clan/seasons" && method === "GET") {
      const seasons = await deps.rows(`clan_seasons?select=*&order=starts_at.desc&limit=20`);
      // deno-lint-ignore no-explicit-any
      const active = seasons.find((s: any) => s.status === "active") ?? null;
      return deps.ok({ active, seasons });
    }

    // POST /clan/seasons/:id/close — tutup season & bagikan reward sekali saja (khusus admin global atau test)
    const matchClose = path.match(/^\/clan\/seasons\/([^/]+)\/close$/);
    if (matchClose && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const uRows = await deps.rows(`users?select=role,is_developer&id=eq.${enc(me.sub)}&limit=1`);
      const isGlobalAdmin = uRows.length && (uRows[0].role === "admin" || uRows[0].is_developer === true);
      if (!isGlobalAdmin) {
        // Izinkan juga jika actor adalah leader clan yang tergabung? Tidak, penutupan season hanya admin/developer.
        throw dilarang("Hanya admin yang bisa menutup season secara manual.");
      }
      const seasonId = wajibUuid(matchClose[1], "ID season");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_close_season", { p_season_id: seasonId }),
        "Gagal menutup season.",
      );
      return deps.ok(res);
    }

    // GET /clan/seasons/:id/standings — hasil peringkat suatu season
    const matchStandings = path.match(/^\/clan\/seasons\/([^/]+)\/standings$/);
    if (matchStandings && method === "GET") {
      const seasonId = wajibUuid(matchStandings[1], "ID season");
      const seasons = await deps.rows(`clan_seasons?select=*&id=eq.${enc(seasonId)}&limit=1`);
      if (!seasons.length) throw tidakDitemukan("Season tidak ditemukan.");

      const limit = parseLimit(q, 20, 50);
      const offsetRaw = Number(q.get("offset") ?? "0");
      const offset = Number.isInteger(offsetRaw) && offsetRaw >= 0 ? offsetRaw : 0;

      const standings = await deps.rows(
        `clan_season_standings?select=*&season_id=eq.${enc(seasonId)}&order=rank.asc&limit=${limit}&offset=${offset}`,
      );
      // deno-lint-ignore no-explicit-any
      const clanIds = standings.map((s: any) => String(s.clan_id));
      const clansRows = clanIds.length
        ? await deps.rows(`clans?select=id,name,tag,logo_url&id=in.(${clanIds.map(enc).join(",")})&limit=${clanIds.length}`)
        : [];
      // deno-lint-ignore no-explicit-any
      const clanMap = new Map((clansRows as any[]).map((c) => [String(c.id), c]));

      // deno-lint-ignore no-explicit-any
      const items = standings.map((s: any) => ({
        ...s,
        clan: clanMap.get(String(s.clan_id)) ?? null,
      }));
      return deps.ok({ season: seasons[0], items });
    }

    // Keep unused import check clean
    void roleSah;
    void punyaIzin;

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
