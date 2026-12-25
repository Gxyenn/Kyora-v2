/**
 *  Kyora · Clan · modul XP, level, profil ekonomi, dan kontribusi anggota
 *
 *  Sumber XP ditentukan server (donasi, daily reward, aksi server). Kurva level harus SAMA
 *  dengan `kyora_clan_level_for_xp` di migrasi tahap 3.
 */
import { petaEquippedGacha } from "./clan.ts";
import { keBalasan, tidakDitemukan } from "./errors.ts";
import { SLOT_LEADER_CLAN } from "./permission.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import {
  decodeCursor,
  encodeCursor,
  enc,
  parseLimit,
  petaPengguna,
  wajibUuid,
} from "./validation.ts";

export const LEVEL_MAKS = 1000;

/** Style badge baru terbuka setiap kelipatan 50 level. */
export const LEVEL_PER_STYLE = 50;
/** Di dalam satu style, badge peringkat (I–V) naik setiap 10 level. */
export const LEVEL_PER_PERINGKAT = 10;

/** 20 style badge (satu style per 50 level, Lv 1 – Lv 1000). Kode lama (5 pertama) tetap dipakai. */
export const URUTAN_TIER = [
  "bulat", "perisai", "bintang", "kristal", "mahkota",
  "safir", "zamrud", "rubi", "topaz", "opal",
  "kobalt", "giok", "amber", "obsidian", "aurora",
  "nova", "galaksi", "petir", "fajar", "abadi",
];

function indeksStyle(level: number): number {
  return Math.min(URUTAN_TIER.length - 1, Math.floor(Math.max(1, level) / LEVEL_PER_STYLE));
}

/** Tier bentuk badge clan: style baru tiap 50 level (Lv 1, 50, 100, ... 950). */
export function badgeTier(level: number): string {
  return URUTAN_TIER[indeksStyle(level)];
}

/** Peringkat badge (1–5 = I–V) di dalam style aktif, naik tiap 10 level. */
export function badgePeringkat(level: number): number {
  const lv = Math.max(1, level);
  const awal = indeksStyle(lv) * LEVEL_PER_STYLE;
  return Math.min(5, Math.floor((lv - awal) / LEVEL_PER_PERINGKAT) + 1);
}

/**
 * Level yang dipakai untuk TAMPILAN badge. Clan terbuka-semua (buatan staf) boleh memilih tampilan
 * bebas lewat `badge_display_level`; Level & XP asli tidak berubah. Clan lain selalu pakai level asli.
 */
export function levelTampilBadge(
  level: number,
  clan?: { unlock_all?: unknown; badge_display_level?: unknown } | null,
): number {
  const pilihan = Number(clan?.badge_display_level);
  if (clan?.unlock_all === true && Number.isInteger(pilihan) && pilihan >= 1) {
    return Math.min(LEVEL_MAKS, pilihan);
  }
  return level;
}

/** Level berikutnya yang membuka style baru, atau null bila sudah style tertinggi. */
export function nextBadgeLevel(level: number): number | null {
  const idx = indeksStyle(level);
  if (idx >= URUTAN_TIER.length - 1) return null;
  return (idx + 1) * LEVEL_PER_STYLE;
}

/** Label tier badge clan (sama dengan `kyora_clan_badge_tier` di migrasi). */
export const LABEL_TIER: Record<string, string> = {
  bulat: "Bulat",
  perisai: "Perisai",
  bintang: "Bintang",
  kristal: "Kristal",
  mahkota: "Mahkota",
  safir: "Safir",
  zamrud: "Zamrud",
  rubi: "Rubi",
  topaz: "Topaz",
  opal: "Opal",
  kobalt: "Kobalt",
  giok: "Giok",
  amber: "Amber",
  obsidian: "Obsidian",
  aurora: "Aurora",
  nova: "Nova",
  galaksi: "Galaksi",
  petir: "Petir",
  fajar: "Fajar",
  abadi: "Abadi",
};

/** Rentang tampilan tingkat di tab Level: satu grup per style (Lv 1-49, 50-99, ... 950-1000). */
export const GRUP_LEVEL: { badge_tier: string; label: string; from: number; to: number }[] =
  URUTAN_TIER.map((tier, i) => {
    const from = i === 0 ? 1 : i * LEVEL_PER_STYLE;
    const to = i === URUTAN_TIER.length - 1 ? LEVEL_MAKS : (i + 1) * LEVEL_PER_STYLE - 1;
    return {
      badge_tier: tier,
      label: `TINGKAT ${(LABEL_TIER[tier] ?? tier).toUpperCase()} · LV ${from}-${to}`,
      from,
      to,
    };
  });

/** Kapasitas maksimal anggota clan mengikuti level (10 di Lv.1–4, +1 tiap 5 level hingga 210 di Lv.1000). */
export function maxMembersUntukLevel(level: number): number {
  const lv = Math.max(1, Math.min(Math.floor(level), LEVEL_MAKS));
  return 10 + Math.floor(lv / 5);
}

/** Kuota officer per level — sama dengan `kyora_clan_role_quota(p_level, 'officer')` = 2 + level/5. */
export function kuotaOfficerLevel(level: number): number {
  const lv = Math.max(1, Math.min(Math.floor(level), LEVEL_MAKS));
  return 2 + Math.floor(lv / 5);
}

/** Kuota Vice Leader per level — sama dengan `kyora_clan_role_quota(p_level, 'vice')` = 1 + level/50. */
export function kuotaViceLevel(level: number): number {
  const lv = Math.max(1, Math.min(Math.floor(level), LEVEL_MAKS));
  return 1 + Math.floor(lv / 50);
}

/** Kuota Admiral per level — sama dengan `kyora_clan_role_quota(p_level, 'admiral')` = 1 + level/10. */
export function kuotaAdmiralLevel(level: number): number {
  const lv = Math.max(1, Math.min(Math.floor(level), LEVEL_MAKS));
  return 1 + Math.floor(lv / 10);
}

/** Daftar tingkat clan turunan dari kurva XP & ambang badge yang sama dengan SQL. */
export function daftarLevelClan(currentLevel: number, _maxMembers: number) {
  const levelAktif = Math.max(1, Math.min(currentLevel, LEVEL_MAKS));
  const groups = GRUP_LEVEL.map((g) => {
    const levels = [];
    for (let l = g.from; l <= g.to; l++) {
      const tier = badgeTier(l);
      const minXp = xpMinimalLevel(l);
      const nextXp = l < LEVEL_MAKS ? xpMinimalLevel(l + 1) : minXp;
      levels.push({
        level: l,
        name: LABEL_TIER[tier] ?? tier,
        badge_tier: tier,
        badge_label: LABEL_TIER[tier] ?? tier,
        badge_peringkat: badgePeringkat(l),
        min_xp: minXp,
        next_xp: nextXp,
        max_members: maxMembersUntukLevel(l),
        max_officer: kuotaOfficerLevel(l),
        max_admiral: kuotaAdmiralLevel(l),
        max_leader: SLOT_LEADER_CLAN,
        max_vice: kuotaViceLevel(l),
        achieved: l <= levelAktif,
      });
    }
    return { ...g, levels };
  });
  return { current_level: levelAktif, groups };
}

export function xpMinimalLevel(level: number): number {
  const l = Math.max(1, Math.min(level, LEVEL_MAKS));
  return 500 * (l - 1) * l;
}

export function levelDariXp(xp: number): number {
  let lvl = 1;
  const x = Math.max(0, Math.floor(xp));
  while (lvl < LEVEL_MAKS && x >= 500 * lvl * (lvl + 1)) {
    lvl += 1;
  }
  return lvl;
}

export function infoProgresXp(xp: number) {
  const level = levelDariXp(xp);
  const currentFloor = xpMinimalLevel(level);
  const nextFloor = level < LEVEL_MAKS ? xpMinimalLevel(level + 1) : currentFloor;
  const span = Math.max(1, nextFloor - currentFloor);
  const progress = level >= LEVEL_MAKS ? 1 : Math.min(1, Math.max(0, (xp - currentFloor) / span));
  return {
    xp,
    level,
    current_level_xp: currentFloor,
    next_level_xp: nextFloor,
    xp_to_next_level: Math.max(0, nextFloor - xp),
    progress,
  };
}

export const penanganXp: PenanganRute = async (k: KonteksClan) => {
  const { path, method, q, deps } = k;

  try {
    // GET /clan/:id/levels — daftar tingkat clan + status tercapai (dari konstanta backend)
    const matchLevels = path.match(/^\/clan\/([^/]+)\/levels$/);
    if (matchLevels && method === "GET") {
      const clanId = wajibUuid(matchLevels[1], "ID clan");
      const clans = await deps.rows(`clans?select=id,max_members,unlock_all,badge_display_level&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");
      const progRows = await deps.rows(`clan_progression?select=xp,level&clan_id=eq.${enc(clanId)}&limit=1`);
      const prog = progRows[0] ?? { xp: 0, level: 1 };
      const info = infoProgresXp(Number(prog.xp ?? 0));
      const maxMembers = Number(clans[0].max_members ?? 30);
      const daftar = daftarLevelClan(info.level, maxMembers);
      return deps.ok({
        ...daftar,
        xp: info.xp,
        progression: info,
        max_members: maxMembers,
        badge_tier: badgeTier(levelTampilBadge(info.level, clans[0])),
        badge_label: LABEL_TIER[badgeTier(levelTampilBadge(info.level, clans[0]))] ?? badgeTier(levelTampilBadge(info.level, clans[0])),
        next_badge_level: nextBadgeLevel(info.level),
        unlock_all: clans[0].unlock_all === true,
      });
    }

    // GET /clan/:id/profile — profil lengkap + statistik ekonomi clan
    const matchProfile = path.match(/^\/clan\/([^/]+)\/profile$/);
    if (matchProfile && method === "GET") {
      const clanId = wajibUuid(matchProfile[1], "ID clan");
      const clans = await deps.rows(`clans?select=*&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const sejakMinggu = new Date(Date.now() - 7 * 86400_000).toISOString();
      const [progRows, walletRows, membersRows, topContrib, weeklyRows, equippedMap] = await Promise.all([
        deps.rows(`clan_progression?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
        deps.rows(`clan_wallets?select=*&clan_id=eq.${enc(clanId)}&limit=1`),
        deps.rows(`clan_members?select=user_id&clan_id=eq.${enc(clanId)}&limit=500`),
        deps.rows(`clan_member_contributions?select=user_id,total_xp,total_donated&clan_id=eq.${enc(clanId)}&order=total_xp.desc,user_id.asc&limit=5`),
        deps.rows(`clan_wallet_ledger?select=amount&clan_id=eq.${enc(clanId)}&tx_type=eq.donation&created_at=gte.${enc(sejakMinggu)}&limit=5000`),
        petaEquippedGacha(deps, [clanId]),
      ]);

      const prog = progRows[0] ?? { xp: 0, level: 1 };
      const wallet = walletRows[0] ?? { balance: 0, total_in: 0, total_out: 0 };
      // deno-lint-ignore no-explicit-any
      const usersMap = await petaPengguna(deps, topContrib.map((c: any) => String(c.user_id)));

      const infoProg = infoProgresXp(Number(prog.xp ?? 0));
      const weeklyXp = (weeklyRows as any[]).reduce((n, r) => n + Number(r.amount ?? 0) * 10, 0);
      let weeklyRank: number | null = null;
      try {
        const lb = await deps.rpcJson("kyora_clan_leaderboard", {
          p_metric: "xp", p_period: "weekly", p_limit: 50, p_offset: 0,
        });
        const found = Array.isArray(lb?.items)
          ? lb.items.find((it: any) => String(it.clan_id) === clanId)
          : null;
        if (found && Number.isFinite(Number(found.rank))) weeklyRank = Number(found.rank);
      } catch {
        weeklyRank = null;
      }
      const eq = equippedMap.get(clanId);
      const rawClan = clans[0];
      return deps.ok({
        clan: {
          ...rawClan,
          join_policy: String(rawClan.join_policy ?? (rawClan.membership_type === "approval" ? "approval" : rawClan.membership_type === "invite_only" ? "invite" : "open")),
          member_count: membersRows.length,
          level: infoProg.level,
          badge_level: levelTampilBadge(infoProg.level, rawClan),
          total_xp: infoProg.xp,
          equipped_color_hex: String(eq?.color_hex ?? ""),
          equipped_emblem_icon: String(eq?.emblem_icon ?? ""),
        },
        member_count: membersRows.length,
        progression: infoProg,
        badge_tier: badgeTier(levelTampilBadge(infoProg.level, rawClan)),
        badge_level: levelTampilBadge(infoProg.level, rawClan),
        unlock_all: rawClan.unlock_all === true,
        next_badge_level: nextBadgeLevel(infoProg.level),
        weekly_xp: weeklyXp,
        weekly_rank: weeklyRank,
        wallet: {
          balance: Number(wallet.balance ?? 0),
          total_in: Number(wallet.total_in ?? 0),
          total_out: Number(wallet.total_out ?? 0),
        },
        // deno-lint-ignore no-explicit-any
        top_contributors: topContrib.map((c: any) => {
          const u = usersMap.get(String(c.user_id));
          return {
            user_id: String(c.user_id),
            name: u ? String(u.name ?? "") : "Pengguna",
            avatar_url: u ? String(u.avatar_url ?? "") : "",
            total_xp: Number(c.total_xp ?? 0),
            total_donated: Number(c.total_donated ?? 0),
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
          };
        }),
      });
    }

    // GET /clan/:id/contributions — kontribusi anggota dengan paginasi cursor
    const matchContrib = path.match(/^\/clan\/([^/]+)\/contributions$/);
    if (matchContrib && method === "GET") {
      const clanId = wajibUuid(matchContrib[1], "ID clan");
      const clans = await deps.rows(`clans?select=id&id=eq.${enc(clanId)}&status=eq.active&limit=1`);
      if (!clans.length) throw tidakDitemukan("Clan tidak ditemukan.");

      const limit = parseLimit(q, 20, 50);
      const cursor = decodeCursor(q.get("cursor"));

      let filter = `clan_id=eq.${enc(clanId)}`;
      if (cursor) {
        filter += `&or=(total_xp.lt.${enc(cursor.t)},and(total_xp.eq.${enc(cursor.t)},user_id.gt.${enc(cursor.id)}))`;
      }

      const list = await deps.rows(
        `clan_member_contributions?select=*&${filter}&order=total_xp.desc,user_id.asc&limit=${limit + 1}`,
      );
      const hasMore = list.length > limit;
      const slice = hasMore ? list.slice(0, limit) : list;
      // deno-lint-ignore no-explicit-any
      const usersMap = await petaPengguna(deps, slice.map((c: any) => String(c.user_id)));

      const todayJakarta = new Date(Date.now() + 7 * 3600_000).toISOString().slice(0, 10);
      const sejakMinggu = new Date(Date.now() - 7 * 86400_000).toISOString();
      const weeklyRows = await deps.rows(
        `clan_wallet_ledger?select=actor_id,amount&clan_id=eq.${enc(clanId)}&tx_type=eq.donation&created_at=gte.${enc(sejakMinggu)}&limit=5000`,
      );
      const weeklyMap = new Map<string, number>();
      for (const r of weeklyRows as any[]) {
        const uid = String(r.actor_id ?? "");
        if (!uid) continue;
        weeklyMap.set(uid, (weeklyMap.get(uid) ?? 0) + Number(r.amount ?? 0) * 10);
      }
      // deno-lint-ignore no-explicit-any
      const items = slice.map((c: any) => {
        const u = usersMap.get(String(c.user_id));
        const sameDay = String(c.last_daily_date ?? "") === todayJakarta;
        return {
          user_id: String(c.user_id),
          name: u ? String(u.name ?? "") : "Pengguna",
          username: u?.username ? String(u.username) : null,
          avatar_url: u ? String(u.avatar_url ?? "") : "",
          total_xp: Number(c.total_xp ?? 0),
          weekly_xp: weeklyMap.get(String(c.user_id)) ?? 0,
          daily_xp: sameDay ? Number(c.daily_xp ?? 0) : 0,
          total_donated: Number(c.total_donated ?? 0),
          daily_donated: sameDay ? Number(c.daily_donated ?? 0) : 0,
        };
      });
      const last = slice.at(-1);
      const next_cursor = hasMore && last ? encodeCursor(String(last.total_xp), String(last.user_id)) : null;

      return deps.ok({ items, next_cursor });
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
