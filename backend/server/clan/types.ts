/**
 *  Kyora · Clan · tipe bersama
 *
 *  Modul Clan tidak mengimpor `index.ts` (menghindari impor melingkar). Semua yang dibutuhkan dari
 *  server utama — format balasan, akses data, identitas — diberikan lewat [ClanDeps], memakai
 *  fungsi yang SAMA dengan rute lain (`ok`/`fail`, `rows`, `rpcJson`, `identify`).
 */

/** Identitas pengguna yang sudah terbukti (sama dengan `Identity` di index.ts). */
export interface Identitas {
  sub: string;
  email: string;
  name: string;
  avatar: string;
}

/** Fungsi-fungsi server utama yang boleh dipakai modul Clan. */
export interface ClanDeps {
  /** Data badge clan pengguna, untuk ditempel ke profil. */
  lencana?: (id: string) => Record<string, unknown>;
  /** Balasan sukses: `{ data }`. */
  ok: (data: unknown) => Response;
  /** Balasan gagal: `{ error }` dengan status HTTP. Pesan berbahasa Indonesia. */
  fail: (status: number, message: string) => Response;
  /** Baca baris lewat PostgREST (`tabel?select=...&kolom=eq.nilai`). */
  // deno-lint-ignore no-explicit-any
  rows: <T = any>(path: string, init?: RequestInit) => Promise<T[]>;
  /** Panggil fungsi SQL (transaksi di sisi database) dan terima JSON `{ ok, ... }`. */
  // deno-lint-ignore no-explicit-any
  rpcJson: (name: string, payload: Record<string, unknown>) => Promise<any>;
  /** Identitas pemanggil dari sesi/ID token; `null` bila belum login. */
  identify: (req: Request) => Promise<Identitas | null>;
  /** Isi JSON permintaan (melempar `JSON tidak valid` bila rusak). */
  // deno-lint-ignore no-explicit-any
  readBody: () => Promise<any>;
  /** Kirim push ke satu pengguna (opsional; tidak wajib ada di tes). */
  push?: (userId: string, judul: string, isi: string, data?: Record<string, string>) => Promise<void>;
  /** Kirim notifikasi tag @handle ke orang yang disebut di sebuah pesan (opsional; tidak ada di tes). */
  kirimPushTag?: (opsi: import("../tag.ts").OpsiPushTag) => Promise<void>;
  /** Baris `users` lengkap untuk satu akun (nama, foto, bingkai pengirim di notifikasi tag). */
  petaBarisPengguna?: (sub: string) => Promise<unknown>;
  /** Tulis ulang URL gambar/stiker di badan pesan menjadi tautan proksi (opsional; tidak ada di tes). */
  proksikanGambar?: (body: string) => string;
  /** Normalkan tautan media server sendiri menjadi path relatif `/media/<id>.<ext>`. */
  normalisasiMediaUrl?: (url: string | null | undefined) => string;
  /** Normalkan tautan media server sendiri di dalam badan pesan (`#imgs`/`#img`/`#stk`). */
  normalisasiMediaDalamPesan?: (body: string) => string;
  /** Hapus media lama yang tidak lagi dirujuk (logo/banner clan, foto chat clan). */
  hapusMedia?: (urls: string[], jenis?: string[]) => Promise<void>;
  /** Sapu foto Chat Clan di luar jendela tampil terbaru. */
  sapuMediaClan?: () => Promise<void>;
  /** Apakah identitas ini Developer utama (Kyrstal tak terbatas). Opsional; kosong = bukan. */
  adalahDevUtama?: (u: Identitas) => boolean;
  /**
   * Lengkapi saldo Kyrstal Developer utama sebesar kekurangannya, supaya fungsi SQL yang mengecek
   * saldo asli tidak menolak. Opsional; tidak ada di tes.
   */
  lengkapiSaldoDevUtama?: (userId: string, butuh: number) => Promise<void>;
  /** Cek apakah pengguna sedang di-mute global (admin/Dev Utama). Mengembalikan Response 403 bila aktif. */
  cekMute?: (userId: string) => Promise<Response | null>;
}

/** Konteks satu permintaan yang diserahkan `index.ts` ke modul Clan. */
export interface KonteksClan {
  req: Request;
  /** Path yang sudah dirapikan (tanpa `/functions/v1/kyora`), mis. `/clan/me`. */
  path: string;
  method: string;
  q: URLSearchParams;
  deps: ClanDeps;
}

/** Penangan satu kelompok rute. `null` = bukan rute milik penangan ini. */
export type PenanganRute = (k: KonteksClan) => Promise<Response | null>;
