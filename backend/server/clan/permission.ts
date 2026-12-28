/**
 *  Kyora · Clan · role dan izin
 *
 *  Daftar role, peringkat, dan matriks izin harus SAMA dengan tabel `public.clan_roles` dan
 *  `public.clan_role_permissions` di migrasi SQL.
 */
export const ROLE_CLAN = ["leader", "vice", "admiral", "officer", "member"] as const;
export type RoleClan = (typeof ROLE_CLAN)[number];

/** Makin besar = makin berwenang. */
export const PERINGKAT_ROLE: Readonly<Record<RoleClan, number>> = {
  leader: 50,
  vice: 40,
  admiral: 30,
  officer: 20,
  member: 10,
};

export const IZIN_CLAN = [
  "edit_clan",
  "edit_settings",
  "disband_clan",
  "transfer_leader",
  "invite_member",
  "review_requests",
  "kick_member",
  "change_role",
  "post_announcement",
  "pin_announcement",
  "manage_wallet",
  "buy_cosmetic",
  "moderate_chat",
] as const;
export type IzinClan = (typeof IZIN_CLAN)[number];

export const MATRIKS_IZIN: Readonly<Record<RoleClan, readonly IzinClan[]>> = {
  leader: [
    "edit_clan",
    "edit_settings",
    "disband_clan",
    "transfer_leader",
    "invite_member",
    "review_requests",
    "kick_member",
    "change_role",
    "post_announcement",
    "pin_announcement",
    "manage_wallet",
    "buy_cosmetic",
    "moderate_chat",
  ],
  // Jenjang: setiap role punya semua izin role di bawahnya.
  vice: [
    "edit_clan",
    "invite_member",
    "review_requests",
    "kick_member",
    "change_role",
    "post_announcement",
    "pin_announcement",
    "moderate_chat",
  ],
  admiral: [
    "invite_member",
    "review_requests",
    "kick_member",
    "change_role",
    "post_announcement",
    "pin_announcement",
    "moderate_chat",
  ],
  officer: ["invite_member", "review_requests", "kick_member", "post_announcement", "moderate_chat"],
  member: [],
};

/** Slot Leader per clan: hanya 1, yaitu Pemilik (sama dengan `kyora_clan_role_quota`). */
export const SLOT_LEADER_CLAN = 1;

/** Harga satu slot anggota (Kyrstal dari kas clan) dan batas slot tambahan. */
export const HARGA_SLOT_ANGGOTA = 5000;
export const MAKS_SLOT_TAMBAHAN = 1000;

export const roleSah = (v: unknown): v is RoleClan =>
  typeof v === "string" && Object.hasOwn(PERINGKAT_ROLE, v);

export const punyaIzin = (role: unknown, izin: IzinClan): boolean =>
  roleSah(role) && MATRIKS_IZIN[role].includes(izin);

export const bisaKelolaTarget = (actorRole: RoleClan, targetRole: RoleClan): boolean =>
  PERINGKAT_ROLE[actorRole] > PERINGKAT_ROLE[targetRole];

/**
 * Aturan ganti role (sama dengan `kyora_clan_change_role`). Slot Leader hanya 1 (Pemilik), jadi
 * role `leader` tidak pernah diberikan lewat ganti role — berpindah lewat transfer kepemimpinan.
 * Pemilik tetap boleh menurunkan Leader lama yang kelebihan slot; selain itu role baru dan
 * target wajib di bawah pelaku.
 */
export const bisaUbahKeRole = (
  actorRole: RoleClan,
  targetRole: RoleClan,
  newRole: RoleClan,
  pemilik = false,
): boolean => {
  if (pemilik && actorRole === "leader") {
    return newRole !== "leader" && newRole !== targetRole;
  }
  return newRole !== "leader" &&
    PERINGKAT_ROLE[actorRole] > PERINGKAT_ROLE[targetRole] &&
    PERINGKAT_ROLE[actorRole] > PERINGKAT_ROLE[newRole];
};
