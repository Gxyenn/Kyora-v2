/**
 *  Kyora · Clan · utilitas validasi, paginasi cursor, dan pemetaan balasan RPC
 */
import { GalatClan, tidakValid } from "./errors.ts";
import type { ClanDeps, Identitas } from "./types.ts";
import { cariKataKasarClan } from "./kataKasar.ts";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const TAG_RE = /^[A-Za-z0-9]{2,5}$/;
const NAMA_CLAN_RE = /^[A-Za-z0-9 _.-]+$/;

/**
 * Kata yang tidak boleh dipakai sebagai nama/tag/deskripsi clan.
 * Pencocokan per kata (bukan "mengandung" di tengah kata) supaya nama wajar seperti
 * "Badminton" tidak ikut tertolak hanya karena memuat "admin".
 */
const KATA_TERLARANG = [
  "admin",
  "official",
  "kyora",
  "moderator",
  "staff",
  "developer",
  "porn",
  "bokep",
];

export const TIPE_KEANGGOTAAN = ["public", "approval", "invite_only"] as const;
export type TipeKeanggotaan = (typeof TIPE_KEANGGOTAAN)[number];

export const enc = (v: string) => encodeURIComponent(v);

export function wajibUuid(v: unknown, label = "ID"): string {
  const s = String(v ?? "").trim();
  if (!UUID_RE.test(s)) throw tidakValid(`${label} tidak valid.`);
  return s;
}

export function wajibLogin(me: Identitas | null): asserts me is Identitas {
  if (!me) throw new GalatClan(401, "Login Google diperlukan");
}

export function mengandungKataTerlarang(teks: string): boolean {
  if (cariKataKasarClan(teks)) return true;
  const kata = teks.toLowerCase().split(/[^a-z0-9]+/).filter(Boolean);
  return kata.some((t) =>
    KATA_TERLARANG.some((k) => t === k || t.startsWith(k) || t.endsWith(k))
  );
}

export function validasiNamaClan(raw: unknown): string {
  const s = String(raw ?? "").trim().replace(/\s+/g, " ");
  if (s.length < 3 || s.length > 24) {
    throw tidakValid("Nama clan harus 3–24 karakter.");
  }
  if (!NAMA_CLAN_RE.test(s)) {
    throw tidakValid("Nama clan hanya boleh berisi huruf, angka, spasi, titik, garis bawah, atau strip.");
  }
  if (mengandungKataTerlarang(s)) {
    throw tidakValid("Nama clan mengandung kata yang tidak diperbolehkan.");
  }
  return s;
}

export function validasiTagClan(raw: unknown): string {
  const s = String(raw ?? "").trim().toUpperCase();
  if (!TAG_RE.test(s)) {
    throw tidakValid("Tag clan harus 2–5 karakter huruf atau angka.");
  }
  if (mengandungKataTerlarang(s)) {
    throw tidakValid("Tag clan mengandung kata yang tidak diperbolehkan.");
  }
  return s;
}

export function validasiDeskripsiClan(raw: unknown): string {
  const s = String(raw ?? "").trim();
  if (s.length > 300) {
    throw tidakValid("Deskripsi clan maksimal 300 karakter.");
  }
  if (mengandungKataTerlarang(s)) {
    throw tidakValid("Deskripsi clan mengandung kata yang tidak diperbolehkan.");
  }
  return s;
}

const MEDIA_INTERNAL_RE = /^\/media\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?:\.[a-z0-9]{2,5})?$/i;

export function validasiUrlMedia(raw: unknown, label = "URL media"): string {
  const s = String(raw ?? "").trim();
  if (!s) return "";
  if (s.length > 500) {
    throw tidakValid(`${label} maksimal 500 karakter.`);
  }
  if (MEDIA_INTERNAL_RE.test(s)) return s;
  let url: URL;
  try {
    url = new URL(s);
  } catch {
    throw tidakValid(`${label} tidak valid.`);
  }
  const adalahMediaServer = /\/media\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?:\.[a-z0-9]{2,5})?$/i
    .test(url.pathname);
  if (url.protocol !== "https:" && !(url.protocol === "http:" && adalahMediaServer)) {
    throw tidakValid(`${label} harus menggunakan HTTPS.`);
  }
  return s;
}

export function validasiTipeKeanggotaan(raw: unknown): TipeKeanggotaan {
  const s = String(raw ?? "").trim();
  if (!TIPE_KEANGGOTAAN.includes(s as TipeKeanggotaan)) {
    throw tidakValid("Tipe keanggotaan harus public, approval, atau invite_only.");
  }
  return s as TipeKeanggotaan;
}

export function validasiMaxMembers(raw: unknown): number {
  const n = Number(raw);
  if (!Number.isInteger(n) || n < 1 || n > 500) {
    throw tidakValid("Kapasitas anggota harus bilangan bulat 1–500.");
  }
  return n;
}

export function validasiMinLevel(raw: unknown): number {
  const n = Number(raw);
  if (!Number.isInteger(n) || n < 1 || n > 99999) {
    throw tidakValid("Level minimal harus bilangan bulat 1–99999.");
  }
  return n;
}

export function parseLimit(q: URLSearchParams, def = 20, max = 50): number {
  const raw = q.get("limit");
  if (!raw) return def;
  const n = Number(raw);
  if (!Number.isInteger(n) || n < 1) return def;
  return Math.min(n, max);
}

export interface CursorPair {
  t: string;
  id: string;
}

export function encodeCursor(t: string, id: string): string {
  return btoa(JSON.stringify({ t, id }));
}

export function decodeCursor(raw: string | null): CursorPair | null {
  if (!raw) return null;
  try {
    const parsed = JSON.parse(atob(raw));
    if (typeof parsed?.t === "string" && typeof parsed?.id === "string") {
      return { t: parsed.t, id: parsed.id };
    }
  } catch {
    throw tidakValid("Cursor paginasi tidak valid.");
  }
  throw tidakValid("Cursor paginasi tidak valid.");
}

// deno-lint-ignore no-explicit-any
export function cekRpcOk(res: any, defaultErr = "Operasi gagal."): any {
  if (!res || res.ok !== true) {
    const status = Number(res?.status);
    const code = Number.isInteger(status) && status >= 400 && status < 600 ? status : 409;
    throw new GalatClan(code, String(res?.error ?? defaultErr));
  }
  return res;
}

export async function petaPengguna(
  deps: ClanDeps,
  ids: string[],
  // deno-lint-ignore no-explicit-any
): Promise<Map<string, any>> {
  const unik = [...new Set(ids.filter(Boolean))];
  if (!unik.length) return new Map();
  const found = await deps.rows(
    `users?select=id,public_id,name,username,avatar_url,last_seen_at,is_developer,role,tag,dev_tag_style,admin_tag_style,avatar_frame,premium_until,premium_tag_style,leader_level_rank,leader_donor_rank,leader_giveaway_rank,bio&` +
      `id=in.(${unik.map(enc).join(",")})&limit=${unik.length}`,
  );
  // deno-lint-ignore no-explicit-any
  return new Map((found as any[]).map((u) => [String(u.id), u]));
}

export function hitungOnline(lastSeenAt: unknown): boolean {
  if (!lastSeenAt) return false;
  const ts = Date.parse(String(lastSeenAt));
  if (Number.isNaN(ts)) return false;
  return Date.now() - ts <= 75_000;
}
