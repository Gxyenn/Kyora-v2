/**
 *  Kyora · tag @username (dipakai index.ts dan modul Clan)
 *
 *  `handle` = nama tag unik per akun. Hanya akun yang SUDAH mengatur handle yang bisa di-tag.
 */

/** Bentuk handle: huruf kecil/angka di awal, lalu huruf kecil, angka, titik, garis bawah. 3–20 karakter. */
export const POLA_HANDLE = /^[a-z0-9][a-z0-9_.]{2,19}$/;

/**
 * Bentuk handle BARU saat mengatur/mengganti: hanya huruf ASCII dan angka, 3–20 karakter.
 * Tanpa simbol, titik, garis bawah, atau huruf bergaya (Unicode "font" lain). Dicek pada teks
 * ASLI sebelum diubah ke huruf kecil, supaya karakter seperti tanda Kelvin tidak lolos.
 * Handle lama yang sudah memakai `_` / `.` tetap bisa di-tag (lihat [POLA_HANDLE]).
 */
export const POLA_HANDLE_BARU = /^[A-Za-z0-9]{3,20}$/;

/** Maksimal orang yang bisa di-tag dalam satu pesan (mencegah spam notifikasi). */
export const MAKS_TAG_PER_PESAN = 5;

/** Ambil handle unik (huruf kecil) yang di-tag di teks pesan: `@nama`, bukan bagian email/URL. */
export function ambilTagDariTeks(teks: string): string[] {
  const hasil = new Set<string>();
  const pola = /(?<![a-zA-Z0-9_.@/:])@([a-zA-Z0-9][a-zA-Z0-9_.]{2,19})/g;
  for (const m of String(teks ?? "").matchAll(pola)) {
    const h = m[1].toLowerCase().replace(/\.+$/, "");
    if (POLA_HANDLE.test(h)) hasil.add(h);
    if (hasil.size >= MAKS_TAG_PER_PESAN) break;
  }
  return [...hasil];
}

/** Parameter [kirimPushTag] di index.ts (diteruskan ke modul Clan lewat `deps`). */
export interface OpsiPushTag {
  teks: string;
  pengirim: { sub: string; row: unknown; peran: string };
  lokasi: "global" | "clan";
  /** id room (global) atau id clan. */
  tempatId: string;
  pesanId: string;
  namaTempat: string;
  /** Pemilik pesan yang dibalas; ikut dikabari walau tidak di-tag. */
  balasKe?: string;
  kecuali?: Set<string>;
  bolehMenerima?: (userIds: string[]) => Promise<Set<string>>;
}
