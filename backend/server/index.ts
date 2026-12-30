/**
 *  Kyora · Server (Deno)
 *
 *  Berjalan di VPS sendiri lewat Docker (lihat vps/docker-compose.yml): Postgres + PostgREST
 *  untuk data utama, sqld (libSQL) untuk chat, komentar, riwayat, bookmark, gift, dan transaksi.
 *
 *  Env: KYORA_PUBLIC_URL, KYORA_SERVICE_KEY, KYORA_DB_URL, KYORA_SQLD_URL, KYORA_SQLD_TOKEN,
 *  KYORA_REST_BASE (opsional).
 */
import postgres from "npm:postgres@3.4.4";
import { buatsqld } from "./sqld.ts";
import { tanganiRuteClan } from "./clan/index.ts";
import { tanganiRuteGame } from "./game/room.ts";
import { tanganiRuteKyroom } from "./kyroom/room.ts";
import { ambilTagDariTeks, MAKS_TAG_PER_PESAN, POLA_HANDLE_BARU } from "./tag.ts";
import type { OpsiPushTag } from "./tag.ts";
import { badgeTier, infoProgresXp, levelTampilBadge } from "./clan/xp.ts";

const KYORA_PUBLIC_URL = Deno.env.get("KYORA_PUBLIC_URL") ?? "";
const SERVICE_KEY = Deno.env.get("KYORA_SERVICE_KEY") ?? "";

/**
 * Basis endpoint REST.
 *
 * Di Postgres selalu `<KYORA_PUBLIC_URL>/rest/v1`. Bisa ditimpa lewat `KYORA_REST_BASE` supaya
 * berkas ini juga bisa diuji di luar Postgres (mis. terhadap PostgREST lokal) tanpa mengubah
 * kodenya.
 */
const REST_BASE = Deno.env.get("KYORA_REST_BASE") ?? `${KYORA_PUBLIC_URL}/rest/v1`;

/** Nama fungsi ini, dipakai untuk membuang prefiks `/functions/v1/<slug>` dari path. */
const FUNCTION_SLUG = Deno.env.get("KYORA_FUNCTION_SLUG") ?? "kyora";

const API_TOKEN = Deno.env.get("KYORA_API_TOKEN") ?? "";

/**
 * OAuth Client ID tipe **Web** dari Google Cloud Console — dipakai memeriksa klaim `aud`
 * sebuah ID token. Nilainya memang publik (ikut tertanam di APK), jadi aman dijadikan
 * nilai bawaan di sini.
 */
const GOOGLE_CLIENT_ID = Deno.env.get("KYORA_GOOGLE_CLIENT_ID") ??
  "836836326925-q767ho4qqb306mnlhj13kshl0nm1p493.apps.googleusercontent.com";

/**
 * `1` (bawaan): identitas wajib dibuktikan dengan ID token Google yang sah.
 * `0`          : mode kompatibilitas darurat untuk APK lama — identitas dipercaya dari isi
 *                permintaan (perilaku lama). Jangan dipakai dalam keadaan normal.
 */
const REQUIRE_GOOGLE = (Deno.env.get("KYORA_REQUIRE_GOOGLE") ?? "1") !== "0";

/**
 * HANYA untuk pengujian lokal (`tools/backend-smoke-test.sh`). Bila menyala, header
 * `x-kyora-test-actor: <sub>|<email>` diterima sebagai identitas tanpa ID token Google.
 * **Jangan pernah** disetel di Postgres.
 */
const TEST_MODE = Deno.env.get("KYORA_TEST_MODE") === "1";

/**
 * Rahasia panel terminal VPS (`vps/panel.sh`). Kosong atau pendek = jalur panel mati. Header
 * `x-kyora-panel` juga dibuang oleh Caddy, jadi hanya bisa dipakai dari jaringan internal Docker.
 */
const PANEL_TOKEN = Deno.env.get("KYORA_PANEL_TOKEN") ?? "";

const ADMIN_EMAILS = new Set(
  (Deno.env.get("KYORA_ADMIN_EMAILS") ?? "gxyenndev@gmail.com")
    .split(",")
    .map((s) => s.trim().toLowerCase())
    .filter(Boolean),
);

/**
 * Email **pemilik**. Hanya email ini yang boleh:
 *   • mengangkat / mencabut admin lain,
 *   • mengubah pengumuman, mode perawatan, tautan sosial, dan info rilis.
 *
 * Admin yang diangkat pemilik memakai centang biru yang sama, tapi **tidak** mendapat wewenang
 * itu — lihat `added_by` di backend/schema.sql.
 */
const OWNER_EMAILS = new Set(
  (Deno.env.get("KYORA_OWNER_EMAILS") ?? "gxyenndev@gmail.com")
    .split(",")
    .map((s) => s.trim().toLowerCase())
    .filter(Boolean),
);

/**
 * Akun staf (developer utama, pemilik, admin/moderator atau sejenisnya) tidak boleh masuk papan
 * peringkat apa pun (Level, Giveaway, top 3). Aturan tunggal supaya semua papan konsisten.
 */
// deno-lint-ignore no-explicit-any
function akunStaf(u: any): boolean {
  if (!u) return false;
  if (u.is_developer === true) return true;
  if (String(u.role ?? "").trim().toLowerCase() === "admin") return true;
  const tag = String(u.tag ?? "").trim().toLowerCase();
  if (["developer", "moderator", "admin", "owner", "staff", "staf"].includes(tag)) return true;
  return OWNER_EMAILS.has(String(u.email ?? "").trim().toLowerCase());
}

/** Repo **publik** tempat APK dirilis — dipakai untuk memeriksa versi terbaru. */
const RELEASE_REPO = Deno.env.get("KYORA_RELEASE_REPO") ?? "Gxyenn/Kyora-app";

/**
 * Token GitHub **opsional** untuk membaca rilis.
 *
 * Tanpa token, kuota GitHub hanya 60 permintaan/jam **per alamat IP** — dan alamat IP Edge
 * Function dipakai bersama banyak project, jadi kuota itu bisa habis kapan saja. Kalau diisi
 * (token publik, tanpa izin tulis), kuotanya 5.000/jam.
 *
 * Karena kuota tetap bisa habis, pembacaan rilis punya jalur cadangan yang **sama sekali tidak
 * memakai API GitHub** — lihat [releaseFromRedirect].
 */
const GITHUB_TOKEN = Deno.env.get("KYORA_GITHUB_TOKEN") ?? "";

/** Kunci pengaturan yang boleh disimpan. Menolak kunci lain mencegah data sampah masuk. */
const SETTING_KEYS = new Set(["maintenance", "broadcast", "social", "update", "avatar_icons", "chat_filter", "donation", "gift_limits", "reward_level"]);

/** Kunci pengaturan yang hanya boleh diubah Developer (sensitif). */
const SETTING_KEYS_DEV = new Set(["maintenance", "avatar_icons", "update"]);

/**
 * Seberapa sering info rilis boleh diambil ulang dari GitHub saat `GET /settings`.
 *
 * Dipakai agar pembaruan terdeteksi **sendiri** setelah APK baru terbit: tanpa ini, satu-satunya
 * pemicu adalah tombol manual di panel pemilik, sehingga pengguna tidak pernah ditawari pembaruan.
 *
 * Batas waktunya juga melindungi kuota GitHub: berapa pun banyaknya permintaan dari aplikasi,
 * GitHub dihubungi paling banyak sekali per [RELEASE_REFRESH_MS].
 */
// 5 menit (dulu 15): begitu APK baru terbit, pengguna ditawari pembaruan jauh lebih cepat.
// Kuota GitHub tetap aman — paling banyak 12 permintaan/jam, sedangkan batasnya 60/jam.
const RELEASE_REFRESH_MS = 5 * 60 * 1000;

const CATALOG_BASE = Deno.env.get("KYORA_CATALOG_BASE") ?? "https://velydocs.ai.studio";
const CATALOG_PATH = Deno.env.get("KYORA_CATALOG_PATH") ?? "/gxyenn/api/anime";
const DONGHUA_PATH = Deno.env.get("KYORA_DONGHUA_PATH") ?? "/gxyenn/api/donghua";
// Katalog komik (manga/manhwa/manhua) berada di akar yang sama dengan donghua.
const KOMIK_PATH = Deno.env.get("KYORA_KOMIK_PATH") ?? "/gxyenn/api";
/**
 * Kunci API penyedia katalog (VelyDocs). **Wajib** — API katalog sekarang privat.
 *
 * Hanya hidup di sini (secret `KYORA_CATALOG_KEY` di project Postgres), tidak pernah dikirim ke
 * klien dan tidak pernah tertanam di APK. Kalau kosong, rute katalog membalas 503 alih-alih
 * memanggil penyedia tanpa kunci (yang pasti 401).
 *
 * Catatan: parameter `source` TIDAK boleh dikirim lagi ke penyedia — sejak API privat, menyertakan
 * `source` (nilai apa pun) membuat endpoint membalas 404.
 */
const CATALOG_KEY = Deno.env.get("KYORA_CATALOG_KEY") ?? "";

const PORT = Number(Deno.env.get("PORT") ?? 8787);

// Peringatan keras saat konfigurasi membuka celah. Tidak menghentikan server (agar pengujian
// lokal tetap jalan), tetapi harus terlihat jelas di log produksi.
if (!API_TOKEN) console.warn("[kyora][KEAMANAN] KYORA_API_TOKEN kosong: lapisan token aplikasi MATI.");
if (TEST_MODE) console.warn("[kyora][KEAMANAN] KYORA_TEST_MODE=1: siapa pun bisa menyamar lewat x-kyora-test-actor. JANGAN dipakai di produksi.");
if (!REQUIRE_GOOGLE) console.warn("[kyora][KEAMANAN] KYORA_REQUIRE_GOOGLE=0: identitas dari body diterima tanpa verifikasi. JANGAN dipakai di produksi.");
if (PANEL_TOKEN && PANEL_TOKEN.length < 32) console.warn("[kyora][KEAMANAN] KYORA_PANEL_TOKEN kurang dari 32 karakter: akses panel dinonaktifkan.");

/* ------------------------------------------------------------------------------- utilitas ---- */

const enc = encodeURIComponent;

/**
 * Header keamanan untuk semua balasan JSON. Balasan API tidak pernah boleh di-cache perantara,
 * ditebak tipenya (nosniff), dibingkai halaman lain, atau membocorkan alamat asal lewat Referer.
 */
const HEADER_AMAN: Record<string, string> = {
  "x-content-type-options": "nosniff",
  "x-frame-options": "DENY",
  "referrer-policy": "no-referrer",
  "cache-control": "no-store",
  "content-security-policy": "default-src 'none'; frame-ancestors 'none'",
  "strict-transport-security": "max-age=31536000; includeSubDomains",
  "permissions-policy": "camera=(), microphone=(), geolocation=()",
};

const json = (body: unknown, status = 200, headerTambahan: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", ...HEADER_AMAN, ...headerTambahan },
  });

const ok = (data: unknown) => json({ data });
const fail = (status: number, message: string) => json({ error: message }, status);

/**
 * Perbandingan rahasia dengan waktu (hampir) tetap, versi sinkron. Panjang yang berbeda tidak
 * langsung menghentikan perulangan, jadi lama pembandingan tidak membocorkan isi rahasia.
 */
function samaRahasiaSync(a: string, b: string): boolean {
  if (!a || !b) return false;
  const ea = new TextEncoder().encode(a);
  const eb = new TextEncoder().encode(b);
  let beda = ea.length ^ eb.length;
  const n = Math.max(ea.length, eb.length);
  for (let i = 0; i < n; i++) beda |= (ea[i] ?? 0) ^ (eb[i] ?? 0);
  return beda === 0;
}

/** Batas ukuran badan JSON. Unggahan gambar 8 MB berbentuk base64 ±11 MB, jadi diberi ruang. */
const MAKS_BODY_JSON = 12 * 1024 * 1024;

/* ------------------------------------------------------------------------- pembatas laju ---- */
/**
 * Pembatas laju per alamat IP (dalam memori, jendela tetap). Melindungi dari banjir permintaan
 * dan tebak-tebakan token. Batasnya sengaja longgar untuk pemakaian normal (banyak pengguna bisa
 * berbagi satu IP operator seluler), tetapi ketat untuk rute login.
 */
const penghitungLaju = new Map<string, { n: number; mulai: number }>();

/** Benar bila permintaan masih boleh; salah bila sudah melewati [maks] dalam [jendelaMs]. */
function bolehLaju(kunci: string, maks: number, jendelaMs: number): boolean {
  const kini = Date.now();
  if (penghitungLaju.size > 50_000) {
    for (const [k, v] of penghitungLaju) if (kini - v.mulai > 5 * 60_000) penghitungLaju.delete(k);
    if (penghitungLaju.size > 50_000) penghitungLaju.clear();
  }
  const c = penghitungLaju.get(kunci);
  if (!c || kini - c.mulai >= jendelaMs) {
    penghitungLaju.set(kunci, { n: 1, mulai: kini });
    return true;
  }
  c.n++;
  return c.n <= maks;
}

/**
 * Alamat IP klien. `X-Forwarded-For` hanya dipercaya bila koneksi langsung datang dari proksi
 * lokal/privat; kalau tidak, header itu bisa dipalsukan penyerang untuk menghindari pembatas.
 */
function ipKlien(req: Request, info?: { remoteAddr?: unknown }): string {
  const langsung = String((info?.remoteAddr as { hostname?: string } | undefined)?.hostname ?? "");
  const proksiPrivat = /^(127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|::1$|f[cd][0-9a-f]{2}:)/i.test(langsung) ||
    langsung === "localhost";
  if (proksiPrivat) {
    const xff = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
    if (xff) return xff.slice(0, 64);
  }
  return langsung || "tidak-diketahui";
}

/**
 * Terjemahkan galat internal menjadi kalimat Indonesia yang aman ditampilkan aplikasi.
 *
 * `rows()` melempar **badan mentah** balasan PostgREST, jadi dulu pengguna bisa melihat
 * `{"code":"42703",...,"message":"column users.avatar_changed_at does not exist"}` di layar.
 * Pesan aslinya tetap dicatat di log server untuk penelusuran.
 */
function pesanGalatRamah(err: unknown): string {
  const teks = String((err as Error)?.message ?? err ?? "");
  if (teks.includes("42703") || teks.includes("42P01") || teks.includes("42883") ||
    teks.includes("PGRST202")) {
    return "Fitur ini belum siap di server. Coba lagi beberapa saat lagi.";
  }
  if (teks.includes("23505") || teks.includes("23514") || teks.includes("23P01")) {
    return "Data ini sudah dipakai. Coba nilai lain.";
  }
  if (teks.includes("23503")) {
    return "Data yang dirujuk tidak ditemukan. Muat ulang lalu coba lagi.";
  }
  if (teks.includes("57014") || teks.includes("53300")) {
    return "Server sedang sibuk. Coba lagi sebentar lagi.";
  }
  // Pesan aplikasi yang memang sudah ramah (ditulis sendiri di rute) boleh diteruskan, selama
  // bentuknya bukan JSON/teknis.
  const bersih = teks.trim();
  const teknis = bersih.startsWith("{") || bersih.startsWith("[") || /\b(column|relation|syntax)\b/i.test(bersih);
  if (bersih && !teknis && bersih.length <= 160) return bersih;
  return "Terjadi kesalahan di server. Coba lagi sebentar lagi.";
}

/** Timestamptz → epoch milidetik. Aplikasi memakai angka, bukan string ISO. */
const ms = (value: string | null | undefined): number => {
  if (!value) return 0;
  const t = Date.parse(value);
  return Number.isFinite(t) ? t : 0;
};

/** Online = terlihat dalam 75 detik terakhir (klien mengirim ping tiap ±30 detik). */
const sedangOnline = (value: string | null | undefined): boolean => {
  const t = ms(value);
  return t > 0 && Date.now() - t < 75_000;
};

/** Cache jumlah online ±10 detik: berapa pun banyaknya peminta, hitungan DB paling sering segini. */
let cacheOnline: { nilai: number; pada: number } | null = null;
let hitungOnlineAktif: Promise<number> | null = null;

/** Jumlah pengguna online (last_seen_at < 75 detik), di-cache server ±10 detik. */
function jumlahOnline(): Promise<number> {
  if (cacheOnline && Date.now() - cacheOnline.pada < 10_000) {
    return Promise.resolve(cacheOnline.nilai);
  }
  hitungOnlineAktif ??= (async () => {
    const sejak = enc(new Date(Date.now() - 75_000).toISOString());
    let nilai: number | null = null;
    try {
      // HEAD + count=exact: PostgREST menghitung tanpa mengirim barisnya.
      const res = await rest(`users?select=id&last_seen_at=gt.${sejak}`, {
        method: "HEAD",
        headers: { Prefer: "count=exact", Range: "0-0" },
      });
      const total = Number((res.headers.get("content-range") ?? "").split("/")[1]);
      if (res.ok && Number.isFinite(total)) nilai = total;
    } catch { /* jatuh ke hitung baris di bawah */ }
    if (nilai === null) {
      const baris = await rows(`users?select=id&last_seen_at=gt.${sejak}&limit=5000`);
      nilai = baris.length;
    }
    cacheOnline = { nilai, pada: Date.now() };
    return nilai;
  })().finally(() => {
    hitungOnlineAktif = null;
  });
  return hitungOnlineAktif;
}

const resolveRole = (email: string | undefined, serverRole: string | undefined): "admin" | "member" =>
  email && ADMIN_EMAILS.has(email.trim().toLowerCase())
    ? "admin"
    : serverRole === "admin"
    ? "admin"
    : "member";

/* --------------------------------------------------------------------------------- avatar ---- */
//
// Foto profil, background, dan bukti bayar **baru** disimpan di tabel `public.media` dan
// dipakai lewat tautan internal `/media/<id>` (lihat blok "media" di bawah).
//
// Warisan: alamat catbox.moe/imgur yang terlanjur tersimpan di database tetap ditampilkan
// lewat proksi `/img?u=…` supaya foto lama tidak hilang. Tidak ada unggahan baru ke layanan
// luar lagi; jalur ini hanya untuk **membaca** URL lama.

const HOST_AVATAR = [
  "catbox.moe",
  "files.catbox.moe",
  "litter.catbox.moe",
  "imgur.com",
  "i.imgur.com",
];

/** Basis fungsi backend, dipakai menyusun tautan proksi/media absolut. */
const BASE_FUNGSI = `${KYORA_PUBLIC_URL.replace(/\/+$/, "")}/functions/v1/${FUNCTION_SLUG}`;

function base64urlEncode(teks: string): string {
  return btoa(unescape(encodeURIComponent(teks)))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

function base64urlDecode(teks: string): string {
  const pad = teks.length % 4 === 0 ? "" : "=".repeat(4 - (teks.length % 4));
  return decodeURIComponent(escape(atob(teks.replace(/-/g, "+").replace(/_/g, "/") + pad)));
}

/** Imgur lama ikut diizinkan **hanya untuk membaca** foto yang sudah tersimpan. */
const HOST_IMGUR = ["i.imgur.com", "imgur.com"];

/**
 * Benar bila alamat gambar berasal dari layanan gambar lama yang kita izinkan.
 *
 * Ini murni daftar baca untuk proksi `/img` — bukan tujuan unggahan baru. Media baru memakai
 * tautan internal `/media/<id>` dan tidak pernah melewati fungsi ini.
 */
function hostGambar(url: string): boolean {
  try {
    const host = new URL(url).host.toLowerCase();
    return [...HOST_AVATAR, ...HOST_IMGUR].some((h) => host === h || host.endsWith(`.${h}`));
  } catch {
    return false;
  }
}

/**
 * Ubah URL avatar tersimpan menjadi tautan yang dipakai aplikasi.
 *
 *  • `/media/<id>` (media baru) dijadikan absolut supaya bisa langsung dimuat Coil;
 *    tidak pernah diproksikan ke layanan luar.
 *  • URL lama catbox/imgur (warisan) diproksikan lewat `/img?u=…`.
 *  • URL lain (mis. foto Google) diteruskan apa adanya.
 */
function proxyAvatar(url: string | null | undefined): string {
  const u = String(url ?? "").trim();
  if (!u) return u;
  // Media milik sendiri: path relatif dijadikan absolut supaya bisa langsung dimuat Coil.
  if (u.startsWith("/media/")) return KYORA_PUBLIC_URL ? `${BASE_FUNGSI}${u}` : u;
  if (urlMediaInternal(u)) return u;
  if (!/^https?:/i.test(u) || !hostGambar(u)) return u;
  // Warisan: foto lama yang masih menunjuk catbox/imgur.
  return `${BASE_FUNGSI}/img?u=${base64urlEncode(u)}`;
}


/**
 * Balasan Clan membawa avatar/logo/banner apa adanya dari database. Media milik sendiri tersimpan
 * sebagai path `/media/<id>` (agar domain bisa berganti) sehingga harus dijadikan absolut seperti
 * rute lain — kalau tidak, pemuat gambar di aplikasi tidak bisa memuatnya (foto kosong).
 */
function absolutkanMediaClan(data: unknown): unknown {
  const kunciAvatar = /(^|_)avatar(_url)?$/;
  const kunciGambar = /(^|_)(logo|banner|cover)(_url)?$/;
  const jalan = (v: unknown, k = ""): unknown => {
    if (typeof v === "string") {
      if (kunciAvatar.test(k)) return proxyAvatar(v);
      if (kunciGambar.test(k) && v.startsWith("/media/")) return proxyAvatar(v);
      return v;
    }
    if (Array.isArray(v)) return v.map((x) => jalan(x, k));
    if (v && typeof v === "object") {
      return Object.fromEntries(Object.entries(v as Record<string, unknown>).map(([kk, vv]) => [kk, jalan(vv, kk)]));
    }
    return v;
  };
  return jalan(data);
}

/** Kebalikan [proxyAvatar]: ambil URL asli bila yang datang adalah tautan proksi. */
function unproxyAvatar(url: string | null | undefined): string {
  const u = String(url ?? "").trim();
  // Media milik sendiri disimpan sebagai path agar domain bisa berganti.
  if (urlMediaInternal(u)) return normalisasiMediaUrl(u);
  const marker = "/img?u=";
  const i = u.indexOf(marker);
  if (i < 0) return u;
  const kode = u.slice(i + marker.length).split("&")[0];
  try {
    return base64urlDecode(kode) || u;
  } catch {
    return u;
  }
}

/** Nilai `avatar_icons` disimpan dengan URL asli, tetapi **dikirim** lewat proksi. */
// deno-lint-ignore no-explicit-any
function nilaiPengaturan(key: string, value: any): any {
  if (!value || typeof value !== "object") return value;
  // Foto pengumuman tersimpan sebagai path `/media/<id>`; aplikasi butuh URL penuh.
  if (key === "broadcast" && value.image_url) return { ...value, image_url: proxyAvatar(String(value.image_url)) };
  if (key !== "avatar_icons") return value;
  // deno-lint-ignore no-explicit-any
  const items = Array.isArray(value.items) ? value.items : [];
  return {
    ...value,
    // deno-lint-ignore no-explicit-any
    items: items.map((it: any) => ({ ...it, url: proxyAvatar(String(it?.url ?? "")) })),
  };
}

/** Kebalikan [nilaiPengaturan]: sebelum disimpan, URL proksi dikembalikan ke URL aslinya. */
// deno-lint-ignore no-explicit-any
function tanpaProksiIkon(value: any): any {
  if (!value || typeof value !== "object") return value;
  // deno-lint-ignore no-explicit-any
  const items = Array.isArray(value.items) ? value.items : [];
  return {
    ...value,
    // deno-lint-ignore no-explicit-any
    items: items.map((it: any) => ({ ...it, url: unproxyAvatar(String(it?.url ?? "")) })),
  };
}

/* -------------------------------------------------------------------------------- media ---- */
//
// **Media 100% di server sendiri** (`public.media`, tautan `/media/<id>.<ext>`):
//   Semua media baru — foto profil, GIF profil, background gambar/GIF/MP4, foto chat global,
//   chat pribadi (PB), chat clan, stiker PNG/GIF/MP4, logo/banner clan, foto masukan, ikon
//   profil, bukti bayar, dan QRIS — disimpan di server Kyora sendiri. Tidak ada lagi unggahan
//   baru ke Imgur atau catbox.moe.
//
// **Pembersihan pintar (otomatis):**
//   • Foto/background profil atau logo/banner clan yang diganti berhasil → media lama dihapus.
//   • Foto di Chat Global yang sudah keluar dari jendela tampil (50 pesan terbaru per room
//     non-pengumuman) atau pesannya dihapus → foto dihapus otomatis dari server.
//   • Foto di Chat PB (pribadi) TIDAK dihapus hanya karena tertimbun pesan baru; ia dihapus
//     saat pengguna membatalkan lampiran sebelum kirim, menghapus pesan/percakapan, atau
//     meninggalkan unggahan draf yang tidak pernah terkirim.
//   • Chat pribadi dan foto chat (global/PB/clan) berumur lebih dari 3 hari dihapus permanen
//     oleh sapuKedaluwarsaChat, begitu pula foto bukti transaksi yang sudah
//     selesai/ditolak > 3 hari (catatan transaksinya tetap, `proof_url` dikosongkan) dan
//     media `lain`/`feedback` tidak penting > 3 hari (foto masukan hanya bila masukannya
//     sudah dibaca/ditangani). Aset penting (profil, clan, stiker koleksi, Pengumuman,
//     komentar episode, ikon, QRIS, bukti pending) tidak ikut kedaluwarsa.
//   • Stiker (`kind = 'stiker'`) disimpan untuk koleksi lintas chat dan tidak ikut terhapus
//     saat pesan Chat Global keluar jendela.
//
// URL lama (catbox/imgur) yang masih tersimpan tetap ditampilkan lewat proksi `/img` — lihat
// [proxyAvatar] dan [hostGambar].

/** Tujuan penyimpanan sebuah jenis media (selalu server sendiri). */
type TujuanMedia = "db";

/** Semua media baru disimpan di server sendiri. */
function tujuanMedia(_kind: string): TujuanMedia {
  return "db";
}

/** Jenis media yang diizinkan masuk `POST /media`. */
const MEDIA_JENIS = new Set([
  "avatar",
  "background",
  "bukti",
  "qris",
  "chat_global",
  "chat_pb",
  "chat_clan",
  "stiker",
  "clan",
  "feedback",
  "ikon",
  "lain",
]);

/** MIME yang diterima beserta ekstensinya (gambar statis, GIF animasi, dan video MP4). */
const MEDIA_MIME: Record<string, string> = {
  "image/jpeg": "jpg",
  "image/png": "png",
  "image/webp": "webp",
  "image/gif": "gif",
  "video/mp4": "mp4",
};

/** Batas ukuran per jenis (byte). */
const MEDIA_BATAS_BYTE: Record<string, number> = {
  avatar: 10 * 1024 * 1024,
  background: 10 * 1024 * 1024,
  bukti: 4 * 1024 * 1024,
  qris: 4 * 1024 * 1024,
  chat_global: 5 * 1024 * 1024,
  chat_pb: 5 * 1024 * 1024,
  chat_clan: 5 * 1024 * 1024,
  stiker: 5 * 1024 * 1024,
  clan: 10 * 1024 * 1024,
  feedback: 5 * 1024 * 1024,
  ikon: 4 * 1024 * 1024,
  lain: 10 * 1024 * 1024,
};

/** Kuota per pengguna untuk media server (mencegah spam/penyalahgunaan). */
const MEDIA_MAKS_JUMLAH = 200;
const MEDIA_MAKS_TOTAL_BYTE = 100 * 1024 * 1024;
/**
 * Kuota koleksi stiker per akun (terpisah dari kuota foto/chat): maks 30 stiker, masing-masing
 * di bawah 5 MB. Daftar URL-nya disimpan di `public.user_stiker` (server), bukan cache perangkat.
 */
const STIKER_MAKS_JUMLAH = angkaEnv("KYORA_STIKER_MAKS", 30, 1, 500);
const STIKER_MAKS_BYTE = 5 * 1024 * 1024;
const STIKER_MAKS_TOTAL_BYTE = STIKER_MAKS_JUMLAH * STIKER_MAKS_BYTE;

/** Jenis media yang dihitung sebagai "foto yang dikirim" pada kuota harian. */
const JENIS_FOTO_CHAT = new Set(["chat_global", "chat_pb", "chat_clan"]);
/** Maks foto yang boleh diunggah per akun per hari (hari WIB, reset 00:00 WIB). */
const FOTO_MAKS_HARIAN = angkaEnv("KYORA_FOTO_HARIAN", 10, 1, 1000);
/** Maks foto dalam satu pesan. */
const FOTO_MAKS_PER_PESAN = 1;

/** Jumlah pesan terbaru yang tampil di layar Chat Global / Chat Clan. */
const JENDELA_CHAT_GLOBAL = 50;
const JENDELA_CHAT_CLAN = 50;
/** Masa tenggang (menit) sebelum unggahan draf yang tidak pernah dipakai dianggap yatim. */
const JEDA_YATIM_MENIT = 30;
/** Masa tenggang (detik) agar draf chat yang baru diunggah tidak terhapus sebelum tombol Kirim ditekan. */
const JEDA_DRAF_CHAT_DETIK = 120;

const REGEX_UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const REGEX_MEDIA_PATH = /\/media\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})(?:\.[a-z0-9]{2,5})?(?=[?#|\s"']|$)/gi;

/** Ekstrak UUID media dari path `/media/<uuid>[.<ext>]`, URL absolut, atau UUID polos. */
function ekstrakMediaId(raw: string | null | undefined): string | null {
  const s = String(raw ?? "").trim();
  if (!s) return null;
  if (REGEX_UUID.test(s)) return s.toLowerCase();
  const tanpaQuery = s.split(/[?#]/)[0];
  const m = tanpaQuery.match(/\/media\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})(?:\.[a-z0-9]{2,5})?$/i);
  if (m) return m[1].toLowerCase();
  const segmen = tanpaQuery.replace(/\.[a-z0-9]{2,5}$/i, "");
  return REGEX_UUID.test(segmen) ? segmen.toLowerCase() : null;
}

/** Ekstrak seluruh UUID media unik yang muncul di dalam sebuah teks/badan pesan. */
function ekstrakSemuaMediaId(teks: string | null | undefined): string[] {
  const s = String(teks ?? "");
  if (!s.includes("/media/")) return [];
  const hasil = new Set<string>();
  for (const m of s.matchAll(REGEX_MEDIA_PATH)) {
    if (m[1]) hasil.add(m[1].toLowerCase());
  }
  return [...hasil];
}

/** Tautan absolut bila backend punya alamat publik, selain itu path relatif. */
function urlMedia(id: string, mime?: string): string {
  const ext = mime ? MEDIA_MIME[String(mime).toLowerCase()] : "";
  const path = ext ? `/media/${id}.${ext}` : `/media/${id}`;
  return KYORA_PUBLIC_URL ? `${BASE_FUNGSI}${path}` : path;
}

/**
 * Kembalikan tautan media milik backend sendiri ke bentuk path `/media/<id>[.<ext>]`.
 *
 * Aplikasi boleh menyimpan tautan absolut (hasil `POST /media`); database lebih tahan lama
 * bila yang tersimpan hanya path, karena domain bisa berganti tanpa memigrasikan data.
 */
function normalisasiMediaUrl(url: string | null | undefined): string {
  const u = String(url ?? "").trim();
  if (!u) return "";
  const awalan = new Set<string>(["/media/"]);
  if (KYORA_PUBLIC_URL) {
    awalan.add(`${BASE_FUNGSI}/media/`);
    awalan.add(`${KYORA_PUBLIC_URL.replace(/\/+$/, "")}/media/`);
  }
  for (const p of awalan) {
    if (u.startsWith(p)) return `/media/${u.slice(p.length).split(/[?#]/)[0]}`;
  }
  // Juga tangkap host lain yang menunjuk path `/media/<uuid>[.<ext>]` milik backend kita.
  const m = u.match(/^https?:\/\/[^/\s]+(?:\/functions\/v1\/[^/\s]+)?(\/media\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?:\.[a-z0-9]{2,5})?)(?:[?#].*)?$/i);
  if (m) return m[1];
  return u;
}

/** Benar bila URL adalah tautan media internal (relatif maupun absolut). */
function urlMediaInternal(url: string | null | undefined): boolean {
  const u = String(url ?? "").trim();
  if (!u) return false;
  if (u.startsWith("/media/")) return ekstrakMediaId(u) !== null;
  if (
    KYORA_PUBLIC_URL &&
    (u.startsWith(`${BASE_FUNGSI}/media/`) || u.startsWith(`${KYORA_PUBLIC_URL.replace(/\/+$/, "")}/media/`))
  ) {
    return ekstrakMediaId(u) !== null;
  }
  return /^https?:\/\/[^/\s]+(?:\/functions\/v1\/[^/\s]+)?\/media\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?:\.[a-z0-9]{2,5})?(?:[?#].*)?$/i
    .test(u);
}

/**
 * Ubah tautan media milik sendiri di dalam badan pesan (`#imgs`, `#img`, `#stk`) menjadi path
 * relatif `/media/<uuid>.<ext>` sebelum disimpan ke database agar tahan pergantian domain.
 */
function normalisasiMediaDalamPesan(body: string): string {
  if (!body || !body.includes("/media/")) return body;
  const rapikan = (u: string): string => {
    const t = u.trim();
    return urlMediaInternal(t) ? normalisasiMediaUrl(t) : t;
  };
  return body
    .split("\n")
    .map((baris) => {
      if (baris.startsWith("#imgs ")) {
        return `#imgs ${baris.slice("#imgs ".length).split("|").map(rapikan).join("|")}`;
      }
      if (baris.startsWith("#stk ")) return `#stk ${rapikan(baris.slice("#stk ".length))}`;
      if (baris.startsWith("#img ")) return `#img ${rapikan(baris.slice("#img ".length))}`;
      return baris;
    })
    .join("\n");
}

/**
 * Pastikan skema `public.media` mendukung GIF/MP4 dan semua jenis media (idempoten).
 *
 * Langkah-langkahnya SENGAJA dipisah dan berdiri sendiri: dulu semuanya satu blok, sehingga bila
 * satu langkah gagal (mis. baris warisan melanggar constraint baru) seluruh perbaikan dibatalkan
 * dan constraint lama (hanya JPEG/PNG/WebP) tetap aktif — setiap unggahan GIF/MP4 lalu ditolak
 * database. Constraint baru dipasang `NOT VALID` agar baris lama tidak bisa menggagalkannya.
 *
 * `paksa = true` mengulang perbaikan walau sebelumnya dianggap selesai (dipakai saat insert
 * ditolak constraint/indeks lama).
 */
let skemaMediaSiap = false;
async function siapkanSkemaMediaMandiri(paksa = false): Promise<void> {
  if (skemaMediaSiap && !paksa) return;
  const langkah: Array<[string, string]> = [
    ["buang constraint lama", `
      DO $buang$
      DECLARE c record;
      BEGIN
        IF to_regclass('public.media') IS NULL THEN RETURN; END IF;
        FOR c IN
          SELECT con.conname
            FROM pg_constraint con
            JOIN pg_class tbl ON tbl.oid = con.conrelid
            JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
           WHERE ns.nspname = 'public' AND tbl.relname = 'media' AND con.contype = 'c'
             AND (pg_get_constraintdef(con.oid) LIKE '%kind%' OR pg_get_constraintdef(con.oid) LIKE '%mime%')
        LOOP
          EXECUTE format('ALTER TABLE public.media DROP CONSTRAINT IF EXISTS %I', c.conname);
        END LOOP;
      END
      $buang$;`],
    ["pasang constraint kind", `
      DO $kind$
      BEGIN
        IF to_regclass('public.media') IS NULL THEN RETURN; END IF;
        ALTER TABLE public.media ADD CONSTRAINT media_kind_check
          CHECK (kind IN ('avatar','background','bukti','qris','chat_global','chat_pb','chat_clan',
                          'stiker','clan','feedback','ikon','lain')) NOT VALID;
      EXCEPTION WHEN duplicate_object THEN NULL;
      END
      $kind$;`],
    ["pasang constraint mime", `
      DO $mime$
      BEGIN
        IF to_regclass('public.media') IS NULL THEN RETURN; END IF;
        ALTER TABLE public.media ADD CONSTRAINT media_mime_check
          CHECK (mime IN ('image/jpeg','image/png','image/webp','image/gif','video/mp4')) NOT VALID;
      EXCEPTION WHEN duplicate_object THEN NULL;
      END
      $mime$;`],
    // Indeks UNIK lama (user_id, sha256) membuat unggahan ulang berkas yang sama (mis. GIF yang
    // sama setelah percobaan simpan sebelumnya gagal) ditolak dengan galat 23505.
    ["buang indeks unik lama", `DROP INDEX IF EXISTS public.media_user_sha_idx;`],
    ["indeks user/kind/sha", `
      DO $idx$
      BEGIN
        IF to_regclass('public.media') IS NULL THEN RETURN; END IF;
        CREATE INDEX IF NOT EXISTS media_user_kind_sha_idx ON public.media (user_id, kind, sha256);
        CREATE INDEX IF NOT EXISTS media_kind_created_idx ON public.media (kind, created_at ASC);
      END
      $idx$;`],
  ];
  let semuaBerhasil = true;
  for (const [nama, sql] of langkah) {
    try {
      await dbMedia(async (db) => {
        await db.unsafe(sql);
      });
    } catch (e) {
      semuaBerhasil = false;
      console.warn(`[kyora] siapkanSkemaMediaMandiri: langkah "${nama}" gagal:`, (e as Error).message);
    }
  }
  // Hanya dianggap siap bila semua langkah lolos; kalau tidak, dicoba lagi pada unggahan berikutnya.
  skemaMediaSiap = semuaBerhasil;
}

/** Galat Postgres yang berarti skema `public.media` masih versi lama (constraint/indeks). */
function galatSkemaMedia(e: unknown): boolean {
  const kode = String((e as { code?: string })?.code ?? "");
  const pesan = String((e as Error)?.message ?? "");
  return kode === "23514" || kode === "23505" || /media_(mime|kind)_check|media_user_sha_idx/.test(pesan);
}

/** SQL tetap (salinan migrations/20270205_kyora_stiker_akun_foto_harian.sql), dijalankan sekali per instance. */
const SKEMA_STIKER_FOTO = `
CREATE TABLE IF NOT EXISTS public.user_stiker (
  id         BIGSERIAL PRIMARY KEY,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  url        TEXT NOT NULL,
  kunci      TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT user_stiker_unik UNIQUE (user_id, kunci)
);
CREATE INDEX IF NOT EXISTS user_stiker_user_idx ON public.user_stiker (user_id, created_at DESC);
CREATE TABLE IF NOT EXISTS public.foto_harian (
  user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  hari    DATE NOT NULL,
  jumlah  INTEGER NOT NULL DEFAULT 0 CHECK (jumlah >= 0),
  PRIMARY KEY (user_id, hari)
);
ALTER TABLE public.user_stiker ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.foto_harian ENABLE ROW LEVEL SECURITY;
`;

let skemaStikerFotoSiap = false;
/** Pastikan tabel koleksi stiker per akun dan kuota foto harian ada (idempoten, sekali jalan). */
async function siapkanSkemaStikerFoto(): Promise<void> {
  if (skemaStikerFotoSiap) return;
  await dbMedia(async (db) => {
    await db.unsafe(SKEMA_STIKER_FOTO);
  });
  skemaStikerFotoSiap = true;
}

/** Hari ini menurut WIB (UTC+7) sebagai teks `YYYY-MM-DD`; kuota foto reset tiap 00:00 WIB. */
const SQL_HARI_WIB = "(now() AT TIME ZONE 'Asia/Jakarta')::date";

/**
 * Ambil satu slot kuota foto harian secara atomik. `false` bila kuota hari ini (WIB) sudah habis.
 * Dipakai sebelum menyimpan unggahan foto chat; bila penyimpanan gagal, panggil [kembalikanKuotaFoto].
 */
async function ambilKuotaFoto(userId: string): Promise<boolean> {
  await siapkanSkemaStikerFoto();
  const hasil = await dbMedia(async (db) =>
    await db.unsafe(
      `INSERT INTO public.foto_harian (user_id, hari, jumlah)
       VALUES ($1, ${SQL_HARI_WIB}, 1)
       ON CONFLICT (user_id, hari)
       DO UPDATE SET jumlah = public.foto_harian.jumlah + 1
        WHERE public.foto_harian.jumlah < ${FOTO_MAKS_HARIAN}
       RETURNING jumlah`,
      [userId],
    ));
  return (hasil as unknown[]).length > 0;
}

/** Kembalikan [n] slot kuota foto hari ini (unggahan gagal atau draf yang belum terkirim dibatalkan). */
async function kembalikanKuotaFoto(userId: string, n = 1): Promise<void> {
  if (n <= 0) return;
  try {
    await dbMedia(async (db) =>
      await db.unsafe(
        `UPDATE public.foto_harian SET jumlah = GREATEST(jumlah - $2, 0)
          WHERE user_id = $1 AND hari = ${SQL_HARI_WIB}`,
        [userId, n],
      ));
  } catch (e) {
    console.warn("kembalikanKuotaFoto gagal (diabaikan):", (e as Error).message);
  }
}

/**
 * Foto chat milik [userId] yang baru diunggah (≤ 30 menit, hari WIB yang sama) dan karena itu
 * masih layak mengembalikan kuota bila dibatalkan sebelum terkirim. Dipanggil SEBELUM menghapus.
 */
async function kandidatKembaliKuota(userId: string, ids: string[]): Promise<string[]> {
  if (!ids.length) return [];
  try {
    const r = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id FROM public.media
         WHERE id = ANY(${ids}::uuid[]) AND user_id = ${userId}
           AND kind IN ('chat_global', 'chat_pb', 'chat_clan')
           AND created_at > now() - interval '30 minutes'
           AND (created_at AT TIME ZONE 'Asia/Jakarta')::date = (now() AT TIME ZONE 'Asia/Jakarta')::date`);
    // deno-lint-ignore no-explicit-any
    return (r as any[]).map((x) => String(x.id));
  } catch {
    return [];
  }
}

/** Setelah penghapusan: kembalikan kuota untuk kandidat yang benar-benar sudah terhapus. */
async function kembalikanKuotaUntukTerhapus(userId: string, kandidat: string[]): Promise<void> {
  if (!kandidat.length) return;
  try {
    const sisa = await dbMedia(async (db) =>
      await db`SELECT id::text AS id FROM public.media WHERE id = ANY(${kandidat}::uuid[])`);
    await kembalikanKuotaFoto(userId, kandidat.length - (sisa as unknown[]).length);
  } catch (e) {
    console.warn("kembalikanKuotaUntukTerhapus gagal (diabaikan):", (e as Error).message);
  }
}

/**
 * Kumpulkan seluruh UUID media yang masih aktif dirujuk di database (Postgres + sqld).
 *
 *  • `users` (avatar_url, background_url), `clans` (logo_url, banner_url), `app_settings`,
 *    `premium_requests` (PG + sqld), `inbox` (SEMUA chat PB & masukan — tidak pernah dipangkas
 *    oleh batas jendela).
 *  • `global_messages`: HANYA jendela 50 pesan terbaru per room biasa, dan seluruh pesan
 *    non-hapus pada channel Pengumuman. Pesan yang sudah keluar jendela atau dihapus tidak
 *    dianggap aktif lagi.
 *  • `clan_chat_messages`: HANYA jendela 50 pesan terbaru non-hapus per clan.
 */
async function kumpulkanRujukanAktif(): Promise<Set<string>> {
  const aktif = new Set<string>();
  const tambahDari = (teks: unknown) => {
    for (const id of ekstrakSemuaMediaId(String(teks ?? ""))) aktif.add(id);
  };

  // 1) Rujukan di Postgres (users, clans, app_settings, premium_requests, dan tabel chat jika belum di sqld).
  await dbMedia(async (db) => {
    const pgRows = await db`
      SELECT avatar_url AS v FROM public.users WHERE avatar_url LIKE '%/media/%'
      UNION ALL
      SELECT background_url FROM public.users WHERE background_url LIKE '%/media/%'
      UNION ALL
      SELECT value::text FROM public.app_settings WHERE value::text LIKE '%/media/%'
      UNION ALL
      SELECT proof_url FROM public.premium_requests
       WHERE proof_url LIKE '%/media/%' AND status IN ('pending', 'otomatis')
    `;
    // deno-lint-ignore no-explicit-any
    for (const r of pgRows as any[]) tambahDari(r.v);
    // Foto komentar episode tidak pernah ikut pembersihan media.
    try {
      const komentar = await db`
        SELECT body AS v FROM public.episode_comments WHERE body LIKE '%/media/%'`;
      // deno-lint-ignore no-explicit-any
      for (const r of komentar as any[]) tambahDari(r.v);
    } catch { /* tabel komentar belum ada di Postgres */ }

    // Tabel clan opsional (bisa belum ada pada instalasi lama).
    try {
      const clanRows = await db`
        SELECT logo_url AS v FROM public.clans WHERE status = 'active' AND logo_url LIKE '%/media/%'
        UNION ALL
        SELECT banner_url FROM public.clans WHERE status = 'active' AND banner_url LIKE '%/media/%'
      `;
      // deno-lint-ignore no-explicit-any
      for (const r of clanRows as any[]) tambahDari(r.v);
    } catch { /* tabel clans belum ada */ }

    // Aset kosmetik clan (badge/banner/logo) juga bisa menunjuk media server.
    try {
      const kosmetikRows = await db`
        SELECT asset_url AS v FROM public.clan_cosmetics WHERE asset_url LIKE '%/media/%'
      `;
      // deno-lint-ignore no-explicit-any
      for (const r of kosmetikRows as any[]) tambahDari(r.v);
    } catch { /* tabel clan_cosmetics belum ada */ }

    // QRIS aktif di app_settings menyimpan `media_id` berupa UUID polos tanpa `/media/`.
    try {
      const qrisRows = await db`
        SELECT value->>'media_id' AS v FROM public.app_settings WHERE key = 'premium_qris'
      `;
      // deno-lint-ignore no-explicit-any
      for (const r of qrisRows as any[]) {
        const id = ekstrakMediaId(String(r.v ?? ""));
        if (id) aktif.add(id);
      }
    } catch { /* abaikan */ }

    if (!sqldKlien) {
      // Semua pesan inbox (chat PB + feedback) selalu dilindungi.
      const inboxRows = await db`SELECT body AS v FROM public.inbox WHERE body LIKE '%/media/%'`;
      // deno-lint-ignore no-explicit-any
      for (const r of inboxRows as any[]) tambahDari(r.v);

      // Chat Global: 50 pesan terbaru per room biasa + semua pesan non-hapus di Pengumuman.
      const globalRows = await db`
        WITH ranked AS (
          SELECT m.body, m.deleted_at, r.kind AS room_kind,
                 row_number() OVER (PARTITION BY m.room_id ORDER BY m.created_at DESC) AS rn
            FROM public.global_messages m
            JOIN public.global_rooms r ON r.id = m.room_id
           WHERE m.deleted_at IS NULL
        )
        SELECT body AS v FROM ranked
         WHERE deleted_at IS NULL
           AND body LIKE '%/media/%'
           AND (room_kind = 'announcement' OR rn <= ${JENDELA_CHAT_GLOBAL})
      `;
      // deno-lint-ignore no-explicit-any
      for (const r of globalRows as any[]) tambahDari(r.v);

      try {
        const clanChatRows = await db`
          WITH ranked AS (
            SELECT body, deleted_at,
                   row_number() OVER (PARTITION BY clan_id ORDER BY created_at DESC) AS rn
              FROM public.clan_chat_messages
             WHERE deleted_at IS NULL
          )
          SELECT body AS v FROM ranked
           WHERE body LIKE '%/media/%' AND rn <= ${JENDELA_CHAT_CLAN}
        `;
        // deno-lint-ignore no-explicit-any
        for (const r of clanChatRows as any[]) tambahDari(r.v);
      } catch { /* tabel clan_chat_messages belum ada */ }
    }
  });

  // 2) Rujukan di sqld bila aktif.
  if (sqldKlien) {
    // Ambil daftar room & jenisnya dari Postgres.
    // deno-lint-ignore no-explicit-any
    const rooms = await rows<any>("global_rooms?select=id,kind&limit=500").catch(() => []);
    const pengumumanIds = new Set<string>(
      rooms.filter((r) => String(r.kind) === "announcement").map((r) => String(r.id)),
    );
    const semuaRoomIds = rooms.map((r) => String(r.id));

    const [inboxRows, buktiRows, komentarRows] = await sqldKlien.sql([
      { sql: "SELECT body AS v FROM inbox WHERE body LIKE '%/media/%'" },
      { sql: "SELECT proof_url AS v FROM premium_requests WHERE proof_url LIKE '%/media/%' AND status IN ('pending', 'otomatis')" },
      { sql: "SELECT body AS v FROM episode_comments WHERE body LIKE '%/media/%'" },
    ]);
    // deno-lint-ignore no-explicit-any
    for (const r of [...(inboxRows as any[]), ...(buktiRows as any[]), ...(komentarRows as any[])]) tambahDari(r.v);

    // Chat Global per room: Pengumuman semua pesan non-hapus; room biasa 50 pesan terbaru.
    for (const rid of semuaRoomIds) {
      const [gRows] = await sqldKlien.sql([
        pengumumanIds.has(rid)
          ? {
            sql: "SELECT body AS v FROM global_messages WHERE room_id = ? AND deleted_at IS NULL AND body LIKE '%/media/%'",
            args: [rid],
          }
          : {
            sql: `SELECT body AS v FROM (
                    SELECT body, deleted_at FROM global_messages
                     WHERE room_id = ? AND deleted_at IS NULL
                     ORDER BY created_at DESC LIMIT ?
                  ) WHERE deleted_at IS NULL AND body LIKE '%/media/%'`,
            args: [rid, JENDELA_CHAT_GLOBAL],
          },
      ]);
      // deno-lint-ignore no-explicit-any
      for (const r of gRows as any[]) tambahDari(r.v);
    }

    // Chat Clan: 50 pesan terbaru non-hapus per clan yang punya media.
    try {
      const [clanIdsRows] = await sqldKlien.sql([
        { sql: "SELECT DISTINCT clan_id FROM clan_chat_messages WHERE deleted_at IS NULL AND body LIKE '%/media/%'" },
      ]);
      // deno-lint-ignore no-explicit-any
      for (const cr of clanIdsRows as any[]) {
        const cid = String(cr.clan_id ?? "");
        if (!cid) continue;
        const [cRows] = await sqldKlien.sql([{
          sql: `SELECT body AS v FROM (
                  SELECT body FROM clan_chat_messages
                   WHERE clan_id = ? AND deleted_at IS NULL
                   ORDER BY created_at DESC LIMIT ?
                ) WHERE body LIKE '%/media/%'`,
          args: [cid, JENDELA_CHAT_CLAN],
        }]);
        // deno-lint-ignore no-explicit-any
        for (const r of cRows as any[]) tambahDari(r.v);
      }
    } catch { /* abaikan bila tabel belum terisi */ }
  }

  return aktif;
}

/**
 * Periksa cepat apakah SATU media UUID masih dirujuk di tempat aktif mana pun.
 * Bila pemeriksaan gagal, mengembalikan `true` (aman — lebih baik tidak menghapus daripada salah hapus).
 */
async function mediaMasihDirujuk(id: string): Promise<boolean> {
  try {
    const pola = `%/media/${id}%`;
    const diPg = await dbMedia(async (db) => {
      const u = await db`
        SELECT 1 FROM public.users
         WHERE avatar_url LIKE ${pola} OR background_url LIKE ${pola} LIMIT 1`;
      if (u.length) return true;
      const s = await db`
        SELECT 1 FROM public.app_settings
         WHERE value::text LIKE ${pola} OR (key = 'premium_qris' AND value->>'media_id' = ${id}) LIMIT 1`;
      if (s.length) return true;
      const p = await db`
        SELECT 1 FROM public.premium_requests
         WHERE proof_url LIKE ${pola} AND status IN ('pending', 'otomatis') LIMIT 1`;
      if (p.length) return true;
      try {
        const cl = await db`
          SELECT 1 FROM public.clans
           WHERE status = 'active' AND (logo_url LIKE ${pola} OR banner_url LIKE ${pola}) LIMIT 1`;
        if (cl.length) return true;
      } catch { /* tabel clans belum ada */ }
      try {
        const ko = await db`SELECT 1 FROM public.clan_cosmetics WHERE asset_url LIKE ${pola} LIMIT 1`;
        if (ko.length) return true;
      } catch { /* tabel clan_cosmetics belum ada */ }
      if (!sqldKlien) {
        const ib = await db`SELECT 1 FROM public.inbox WHERE body LIKE ${pola} LIMIT 1`;
        if (ib.length) return true;
        const gm = await db`
          WITH ranked AS (
            SELECT m.body, m.deleted_at, r.kind AS room_kind,
                   row_number() OVER (PARTITION BY m.room_id ORDER BY m.created_at DESC) AS rn
              FROM public.global_messages m
              JOIN public.global_rooms r ON r.id = m.room_id
             WHERE m.deleted_at IS NULL
          )
          SELECT 1 FROM ranked
           WHERE deleted_at IS NULL AND body LIKE ${pola}
             AND (room_kind = 'announcement' OR rn <= ${JENDELA_CHAT_GLOBAL})
           LIMIT 1`;
        if (gm.length) return true;
        try {
          const cc = await db`
            WITH ranked AS (
              SELECT body, row_number() OVER (PARTITION BY clan_id ORDER BY created_at DESC) AS rn
                FROM public.clan_chat_messages
               WHERE deleted_at IS NULL
            )
            SELECT 1 FROM ranked WHERE body LIKE ${pola} AND rn <= ${JENDELA_CHAT_CLAN} LIMIT 1`;
          if (cc.length) return true;
        } catch { /* abaikan */ }
        try {
          const km = await db`
            SELECT 1 FROM public.episode_comments WHERE body LIKE ${pola} LIMIT 1`;
          if (km.length) return true;
        } catch { /* abaikan */ }
      }
      return false;
    });
    if (diPg) return true;

    if (sqldKlien) {
      const [ib, pr, km, gm, cc] = await sqldKlien.sql([
        { sql: "SELECT 1 AS ada FROM inbox WHERE body LIKE ? LIMIT 1", args: [pola] },
        { sql: "SELECT 1 AS ada FROM premium_requests WHERE proof_url LIKE ? AND status IN ('pending', 'otomatis') LIMIT 1", args: [pola] },
        { sql: "SELECT 1 AS ada FROM episode_comments WHERE body LIKE ? LIMIT 1", args: [pola] },
        { sql: "SELECT room_id, id FROM global_messages WHERE deleted_at IS NULL AND body LIKE ? LIMIT 5", args: [pola] },
        { sql: "SELECT clan_id, id FROM clan_chat_messages WHERE deleted_at IS NULL AND body LIKE ? LIMIT 5", args: [pola] },
      ]);
      if (ib.length || pr.length || km.length) return true;
      // Cek apakah pesan global yang merujuk media ini masih berada dalam jendela 50 terbaru / Pengumuman.
      // deno-lint-ignore no-explicit-any
      for (const m of gm as any[]) {
        const rid = String(m.room_id ?? "");
        const mid = String(m.id ?? "");
        if (!rid || !mid) continue;
        // deno-lint-ignore no-explicit-any
        const rm = (await rows<any>(`global_rooms?select=kind&id=eq.${enc(rid)}&limit=1`).catch(() => []))[0];
        if (String(rm?.kind ?? "") === "announcement") return true;
        const [top] = await sqldKlien.sql([{
          sql: "SELECT id FROM global_messages WHERE room_id = ? AND deleted_at IS NULL ORDER BY created_at DESC LIMIT ?",
          args: [rid, JENDELA_CHAT_GLOBAL],
        }]);
        // deno-lint-ignore no-explicit-any
        if ((top as any[]).some((t) => String(t.id) === mid)) return true;
      }
      // Cek jendela Chat Clan (50 terbaru non-hapus).
      // deno-lint-ignore no-explicit-any
      for (const m of cc as any[]) {
        const cid = String(m.clan_id ?? "");
        const mid = String(m.id ?? "");
        if (!cid || !mid) continue;
        const [top] = await sqldKlien.sql([{
          sql: "SELECT id FROM clan_chat_messages WHERE clan_id = ? AND deleted_at IS NULL ORDER BY created_at DESC LIMIT ?",
          args: [cid, JENDELA_CHAT_CLAN],
        }]);
        // deno-lint-ignore no-explicit-any
        if ((top as any[]).some((t) => String(t.id) === mid)) return true;
      }
    }
    return false;
  } catch (e) {
    console.warn("mediaMasihDirujuk gagal (dianggap masih dipakai):", (e as Error).message);
    return true;
  }
}

interface OpsiHapusMedia {
  hanyaPemilik?: string;
  hanyaJenis?: string[];
  izinkanStiker?: boolean;
  izinkanQris?: boolean;
}

/**
 * Hapus media internal secara aman: hanya menghapus UUID yang sudah TIDAK dirujuk di mana pun.
 * Kegagalan tidak pernah melempar keluar agar alur utama (simpan profil, hapus pesan) tidak gagal.
 */
async function hapusMediaAman(
  idsAtauUrl: Array<string | null | undefined>,
  opsi: OpsiHapusMedia = {},
): Promise<number> {
  try {
    const ids = [...new Set(
      idsAtauUrl.flatMap((v) => {
        const s = String(v ?? "");
        const satu = ekstrakMediaId(s);
        return satu ? [satu] : ekstrakSemuaMediaId(s);
      }),
    )];
    if (!ids.length) return 0;

    let terhapus = 0;
    for (const id of ids) {
      const meta = await dbMedia(async (db) =>
        await db`SELECT user_id, kind FROM public.media WHERE id = ${id} LIMIT 1`);
      if (!meta.length) continue;
      const row = meta[0];
      const kind = String(row.kind ?? "");
      if (kind === "stiker" && !opsi.izinkanStiker) continue;
      if (kind === "qris" && !opsi.izinkanQris) continue;
      if (opsi.hanyaPemilik && String(row.user_id) !== opsi.hanyaPemilik) continue;
      if (opsi.hanyaJenis?.length && !opsi.hanyaJenis.includes(kind)) continue;
      if (await mediaMasihDirujuk(id)) continue;
      await dbMedia(async (db) => await db`DELETE FROM public.media WHERE id = ${id}`);
      terhapus++;
    }
    return terhapus;
  } catch (e) {
    console.warn("hapusMediaAman gagal (diabaikan):", (e as Error).message);
    return 0;
  }
}

/**
 * Hapus foto profil lama (baik statis maupun GIF) di server setelah pengguna berhasil menggantinya.
 */
async function hapusAvatarMediaLama(
  userId: string,
  urlLama: string | null | undefined,
  urlBaru: string | null | undefined,
): Promise<void> {
  const idLama = ekstrakMediaId(urlLama);
  const idBaru = ekstrakMediaId(urlBaru);
  if (!idLama || idLama === idBaru) return;
  await hapusMediaAman([idLama], { hanyaPemilik: userId, hanyaJenis: ["avatar", "lain"] });
}

/**
 * Hapus background profil lama (gambar, GIF, atau MP4) di server setelah diganti atau dihapus.
 */
async function hapusBackgroundMediaLama(
  userId: string,
  urlLama: string | null | undefined,
  urlBaru: string | null | undefined,
): Promise<void> {
  const idLama = ekstrakMediaId(urlLama);
  const idBaru = ekstrakMediaId(urlBaru);
  if (!idLama || idLama === idBaru) return;
  await hapusMediaAman([idLama], { hanyaPemilik: userId, hanyaJenis: ["background", "lain"] });
}

/**
 * Chat Global hanya menyimpan 50 pesan terbaru per room; yang lebih lama dihapus permanen.
 * Pesan yang sudah dihapus pengguna tidak dihitung dalam 50, dan ikut dibuang begitu lebih
 * lama dari pesan ke-50. Gift yang masih bisa diklaim dipertahankan. Kegagalan tidak menggagalkan pengiriman.
 */
async function pangkasChatGlobal(roomId: string): Promise<void> {
  try {
    const lama = await rows(
      `global_messages?select=id,body,deleted_at&room_id=eq.${enc(roomId)}&order=created_at.desc&limit=${JENDELA_CHAT_GLOBAL + 200}`,
    );
    const buang: string[] = [];
    let hidup = 0;
    // deno-lint-ignore no-explicit-any
    for (const m of lama as any[]) {
      if (hidup < JENDELA_CHAT_GLOBAL) {
        if (!m.deleted_at) hidup++;
        continue;
      }
      if (m.deleted_at || !(await giftMasihAktif(m.body))) buang.push(String(m.id));
    }
    if (!buang.length) return;
    await rows(`global_messages?id=in.(${buang.map(enc).join(",")})`, { method: "DELETE" });
  } catch (e) {
    console.warn("pangkasChatGlobal gagal (diabaikan):", (e as Error).message);
  }
}

/**
 * Sapu foto Chat Global (`kind = 'chat_global'`) yang pesannya sudah keluar dari jendela tampil
 * (50 pesan terbaru di room biasa) atau sudah dihapus.
 *
 * • Channel Pengumuman tetap dipertahankan.
 * • Chat PB (`chat_pb`) dan Stiker (`stiker`) TIDAK pernah disentuh oleh fungsi ini.
 * • Unggahan kurang dari 2 menit dilindungi supaya draf yang sedang ditulis tidak ikut hilang.
 */
let sapuGlobalTerakhir = 0;
async function sapuMediaGlobalLuarJendela(paksa = false): Promise<number> {
  const sekarang = Date.now();
  if (!paksa && sekarang - sapuGlobalTerakhir < 15_000) return 0;
  sapuGlobalTerakhir = sekarang;
  try {
    const kandidat = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id FROM public.media
         WHERE kind = 'chat_global'
           AND created_at < now() - (${JEDA_DRAF_CHAT_DETIK} * interval '1 second')
         ORDER BY created_at ASC
         LIMIT 500`);
    if (!kandidat.length) return 0;

    const aktif = await kumpulkanRujukanAktif();
    // deno-lint-ignore no-explicit-any
    const buang = (kandidat as any[]).map((r) => String(r.id)).filter((id) => !aktif.has(id));
    if (!buang.length) return 0;

    await dbMedia(async (db) =>
      await db`DELETE FROM public.media WHERE id = ANY(${buang}::uuid[]) AND kind = 'chat_global'`);
    return buang.length;
  } catch (e) {
    console.warn("sapuMediaGlobalLuarJendela gagal (diabaikan):", (e as Error).message);
    return 0;
  }
}

/**
 * Sapu foto Chat Clan (`kind = 'chat_clan'`) yang pesannya sudah keluar dari 50 pesan terbaru
 * non-hapus atau sudah dihapus.
 */
let sapuClanTerakhir = 0;
async function sapuMediaClanLuarJendela(paksa = false): Promise<number> {
  const sekarang = Date.now();
  if (!paksa && sekarang - sapuClanTerakhir < 15_000) return 0;
  sapuClanTerakhir = sekarang;
  try {
    const kandidat = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id FROM public.media
         WHERE kind = 'chat_clan'
           AND created_at < now() - (${JEDA_DRAF_CHAT_DETIK} * interval '1 second')
         ORDER BY created_at ASC
         LIMIT 500`);
    if (!kandidat.length) return 0;

    const aktif = await kumpulkanRujukanAktif();
    // deno-lint-ignore no-explicit-any
    const buang = (kandidat as any[]).map((r) => String(r.id)).filter((id) => !aktif.has(id));
    if (!buang.length) return 0;

    await dbMedia(async (db) =>
      await db`DELETE FROM public.media WHERE id = ANY(${buang}::uuid[]) AND kind = 'chat_clan'`);
    return buang.length;
  } catch (e) {
    console.warn("sapuMediaClanLuarJendela gagal (diabaikan):", (e as Error).message);
    return 0;
  }
}

/**
 * Sapuan berkala seluruh media yatim (mis. pengguna menutup paksa aplikasi setelah mengunggah
 * foto di Chat PB/Global/Profil sebelum menekan Kirim/Simpan).
 *
 * • Menjalankan sapuan jendela Chat Global & Chat Clan sekaligus.
 * • Media non-stiker dan non-qris yang berusia > 30 menit dan tidak dirujuk di tabel aktif mana pun
 *   otomatis dihapus.
 * • Foto Chat PB yang SUDAH dikirim tetap dirujuk di `inbox` sehingga TIDAK pernah terhapus.
 */
let sapuYatimTerakhir = 0;
async function sapuMediaYatim(paksa = false): Promise<{ global: number; clan: number; yatim: number }> {
  const sekarang = Date.now();
  if (!paksa && sekarang - sapuYatimTerakhir < 5 * 60_000) return { global: 0, clan: 0, yatim: 0 };
  sapuYatimTerakhir = sekarang;
  try {
    const global = await sapuMediaGlobalLuarJendela(true);
    const clan = await sapuMediaClanLuarJendela(true);
    const kandidat = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id FROM public.media
         WHERE kind NOT IN ('stiker', 'qris')
           AND created_at < now() - (${JEDA_YATIM_MENIT} * interval '1 minute')
         ORDER BY created_at ASC
         LIMIT 500`);
    if (!kandidat.length) return { global, clan, yatim: 0 };

    const aktif = await kumpulkanRujukanAktif();
    // deno-lint-ignore no-explicit-any
    const buang = (kandidat as any[]).map((r) => String(r.id)).filter((id) => !aktif.has(id));
    if (!buang.length) return { global, clan, yatim: 0 };

    await dbMedia(async (db) =>
      await db`DELETE FROM public.media WHERE id = ANY(${buang}::uuid[]) AND kind NOT IN ('stiker', 'qris')`);
    return { global, clan, yatim: buang.length };
  } catch (e) {
    console.warn("sapuMediaYatim gagal (diabaikan):", (e as Error).message);
    return { global: 0, clan: 0, yatim: 0 };
  }
}

/** Sapu media yatim milik SATU akun (dipakai bila kuota akun hampir penuh). */
async function sapuMediaYatimAkun(userId: string): Promise<number> {
  try {
    const kandidat = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id, kind FROM public.media
         WHERE user_id = ${userId}
           AND kind NOT IN ('stiker', 'qris')
           AND created_at < now() - interval '2 minutes'
         ORDER BY created_at ASC
         LIMIT 200`);
    if (!kandidat.length) return 0;
    const aktif = await kumpulkanRujukanAktif();
    // deno-lint-ignore no-explicit-any
    const buang = (kandidat as any[]).map((r) => String(r.id)).filter((id) => !aktif.has(id));
    if (!buang.length) return 0;
    await dbMedia(async (db) =>
      await db`DELETE FROM public.media WHERE id = ANY(${buang}::uuid[]) AND user_id = ${userId} AND kind NOT IN ('stiker', 'qris')`);
    return buang.length;
  } catch {
    return 0;
  }
}


/** Umur maksimum chat pribadi dan foto chat: lebih dari 3x24 jam dihapus permanen. */
const KEDALUWARSA_CHAT_MS = 3 * 24 * 60 * 60 * 1000;

/**
 * Rujukan media yang TIDAK boleh ikut kedaluwarsa: foto/background profil, logo/banner dan
 * kosmetik clan, koleksi stiker, pengaturan/QRIS, bukti bayar yang MASIH pending/otomatis
 * (bukti transaksi selesai/ditolak justru boleh kedaluwarsa > 3 hari), masukan (feedback)
 * dan pesan sistem, channel Pengumuman, serta SEMUA komentar episode. Foto chat yang
 * kebetulan dirujuk salah satu tempat penting ini dipertahankan.
 *
 * `abaikanFeedback = true` dipakai sapuan media `lain`/`feedback`: rujukan dari masukan
 * dinilai terpisah (hanya masukan yang sudah dibaca/ditangani dan > 3 hari yang fotonya
 * boleh dihapus), jadi tidak boleh mengunci media itu selamanya lewat himpunan ini.
 */
async function kumpulkanRujukanPenting(abaikanFeedback = false): Promise<Set<string>> {
  const penting = new Set<string>();
  const tambahDari = (teks: unknown) => {
    for (const id of ekstrakSemuaMediaId(String(teks ?? ""))) penting.add(id);
  };
  await dbMedia(async (db) => {
    const pgRows = await db`
      SELECT avatar_url AS v FROM public.users WHERE avatar_url LIKE '%/media/%'
      UNION ALL
      SELECT background_url FROM public.users WHERE background_url LIKE '%/media/%'
      UNION ALL
      SELECT value::text FROM public.app_settings WHERE value::text LIKE '%/media/%'
      UNION ALL
      SELECT proof_url FROM public.premium_requests
       WHERE proof_url LIKE '%/media/%' AND status IN ('pending', 'otomatis')
    `;
    // deno-lint-ignore no-explicit-any
    for (const r of pgRows as any[]) tambahDari(r.v);
    for (const buat of [
      () => db`SELECT logo_url AS v FROM public.clans WHERE logo_url LIKE '%/media/%'
         UNION ALL SELECT banner_url FROM public.clans WHERE banner_url LIKE '%/media/%'`,
      () => db`SELECT asset_url AS v FROM public.clan_cosmetics WHERE asset_url LIKE '%/media/%'`,
      () => db`SELECT url AS v FROM public.user_stiker WHERE url LIKE '%/media/%'`,
    ]) {
      try {
        // deno-lint-ignore no-explicit-any
        for (const r of await buat() as any[]) tambahDari(r.v);
      } catch { /* tabel opsional belum ada */ }
    }
    try {
      const qris = await db`
        SELECT value->>'media_id' AS v FROM public.app_settings WHERE key = 'premium_qris'`;
      // deno-lint-ignore no-explicit-any
      for (const r of qris as any[]) {
        const id = ekstrakMediaId(String(r.v ?? ""));
        if (id) penting.add(id);
      }
    } catch { /* abaikan */ }
  });
  // Bukti pending otoritatif ada di sqld bila aktif (cermin Postgres bisa basi).
  if (sqldKlien) {
    const bukti = await rows(
      "premium_requests?status=in.(pending,otomatis)&select=proof_url&proof_url=like.*%2Fmedia%2F*&limit=5000",
    ).catch(() => []);
    // deno-lint-ignore no-explicit-any
    for (const r of bukti as any[]) tambahDari(r.proof_url);
  }
  // Masukan/sistem, Pengumuman, dan komentar bisa tinggal di sqld: baca lewat rows().
  const bukanChat = await rows(
    "inbox?kind=neq.chat" + (abaikanFeedback ? "&kind=neq.feedback" : "") +
      "&select=body&body=like.*%2Fmedia%2F*&limit=5000",
  ).catch(() => []);
  // deno-lint-ignore no-explicit-any
  for (const r of bukanChat as any[]) tambahDari(r.body);
  const rooms = await rows("global_rooms?select=id,kind&limit=500").catch(() => []);
  // deno-lint-ignore no-explicit-any
  const pengumuman = (rooms as any[])
    .filter((r) => String(r.kind) === "announcement")
    .map((r) => String(r.id));
  if (pengumuman.length) {
    const pesan = await rows(
      `global_messages?room_id=in.(${pengumuman.map(enc).join(",")})` +
        "&select=body&body=like.*%2Fmedia%2F*&limit=1000",
    ).catch(() => []);
    // deno-lint-ignore no-explicit-any
    for (const r of pesan as any[]) tambahDari(r.body);
  }
  // Semua komentar episode dilindungi, bukan hanya yang disematkan.
  const komentar = await rows(
    "episode_comments?select=body&body=like.*%2Fmedia%2F*&limit=5000",
  ).catch(() => []);
  // deno-lint-ignore no-explicit-any
  for (const r of komentar as any[]) tambahDari(r.body);
  return penting;
}

/** Buang penanda foto kedaluwarsa dari badan pesan; teks/keterangan lain dipertahankan. */
function buangMediaKedaluwarsaDariBody(body: string, kedaluwarsa: Set<string>): string {
  const baris = body.split("\n").flatMap((b) => {
    if (b.startsWith("#imgs ")) {
      const urls = b.slice("#imgs ".length).split("|").filter((u) => {
        const id = ekstrakMediaId(u.trim());
        return !id || !kedaluwarsa.has(id);
      });
      return urls.length ? [`#imgs ${urls.join("|")}`] : [];
    }
    if (b.startsWith("#img ")) {
      const id = ekstrakMediaId(b.slice("#img ".length).trim());
      return id && kedaluwarsa.has(id) ? [] : [b];
    }
    const id = ekstrakMediaId(b.trim());
    return id && kedaluwarsa.has(id) && b.trim().includes("/media/") ? [] : [b];
  });
  const hasil = baris.join("\n").trim();
  return hasil || "Foto telah kedaluwarsa";
}

/** Bersihkan rujukan foto kedaluwarsa dari pesan yang masih hidup (global/clan/DM baru; komentar tidak disentuh). */
async function bersihkanRujukanMediaKedaluwarsa(kedaluwarsa: Set<string>): Promise<number> {
  if (!kedaluwarsa.size) return 0;
  const rooms = await rows("global_rooms?select=id,kind&limit=500").catch(() => []);
  const pengumuman = new Set(
    // deno-lint-ignore no-explicit-any
    (rooms as any[]).filter((r) => String(r.kind) === "announcement").map((r) => String(r.id)),
  );
  let diubah = 0;
  // Komentar episode SENGAJA tidak ada di daftar ini: medianya tidak pernah kedaluwarsa.
  const tabel: Array<{ nama: string; saring: string; lewati?: (r: any) => boolean }> = [
    { nama: "inbox", saring: "kind=eq.chat&" },
    // deno-lint-ignore no-explicit-any
    { nama: "global_messages", saring: "", lewati: (r: any) => pengumuman.has(String(r.room_id)) },
    { nama: "clan_chat_messages", saring: "" },
  ];
  for (const t of tabel) {
    const kolom = t.nama === "global_messages" ? "id,body,room_id" : "id,body";
    const ditemukan = await rows(
      `${t.nama}?${t.saring}select=${kolom}&body=like.*%2Fmedia%2F*` +
        "&order=created_at.asc&limit=500",
    ).catch(() => []);
    // deno-lint-ignore no-explicit-any
    for (const r of ditemukan as any[]) {
      if (t.lewati?.(r)) continue;
      const lama = String(r.body ?? "");
      if (!ekstrakSemuaMediaId(lama).some((id) => kedaluwarsa.has(id))) continue;
      const baru = buangMediaKedaluwarsaDariBody(lama, kedaluwarsa);
      if (baru === lama) continue;
      await rows(`${t.nama}?id=eq.${enc(String(r.id))}`, {
        method: "PATCH",
        body: JSON.stringify({ body: baru }),
      }).then(() => diubah++).catch(() => {});
    }
  }
  return diubah;
}

/**
 * Kedaluwarsa 3 hari, permanen dan aman diulang:
 *  • Pesan chat pribadi (`inbox` kind = 'chat') berumur > 3x24 jam dihapus dari database.
 *    Masukan (feedback) dan pesan sistem tidak disentuh.
 *  • Foto/media chat (`chat_global`, `chat_pb`, `chat_clan`) berumur > 3x24 jam dihapus
 *    binernya; rujukan di pesan yang masih hidup dibersihkan. Media yang masih dirujuk
 *    aset penting (profil, clan, stiker koleksi, Pengumuman, komentar episode, dll)
 *    dipertahankan.
 *  • Foto bukti bayar (`kind = 'bukti'`) yang transaksinya SUDAH selesai/terverifikasi/
 *    ditolak (status bukan `pending`/`otomatis`) dan media + keputusan transaksinya
 *    berumur > 3 hari: biner dihapus, `premium_requests.proof_url` dikosongkan, catatan
 *    transaksinya tetap. Bukti transaksi pending/otomatis tidak pernah disentuh.
 *  • Media tidak penting `lain`/`feedback` berumur > 3 hari: dihapus bila tidak dirujuk
 *    aset penting/chat/komentar. Foto masukan hanya dihapus bila SEMUA masukan yang
 *    merujuknya sudah dibaca (`inbox.is_read`, penanda sudah ditangani yang ada) dan
 *    masukannya sendiri > 3 hari; rujukan di badan masukan dibersihkan, teksnya tetap.
 *    Masukan belum dibaca tidak pernah kehilangan fotonya.
 *  • TIDAK PERNAH dihapus di sini: komentar episode dan medianya, avatar, background,
 *    logo/banner/kosmetik clan, stiker koleksi, ikon, dan QRIS.
 * Dipanggil penjadwal cron (pushScan, tiap 5 menit) dengan rem 30 menit, dan sesekali
 * saat percakapan pribadi dibuka. Kegagalan tidak menggagalkan alur utama.
 */
let sapuKedaluwarsaTerakhir = 0;
async function sapuKedaluwarsaChat(
  paksa = false,
): Promise<{ dm: number; media: number; rujukan: number; bukti: number; lain: number; feedback: number }> {
  const kosong = { dm: 0, media: 0, rujukan: 0, bukti: 0, lain: 0, feedback: 0 };
  const sekarang = Date.now();
  if (!paksa && sekarang - sapuKedaluwarsaTerakhir < 30 * 60_000) return kosong;
  sapuKedaluwarsaTerakhir = sekarang;
  try {
    const batas = new Date(sekarang - KEDALUWARSA_CHAT_MS).toISOString();
    let dm = 0;
    for (let putaran = 0; putaran < 20; putaran++) {
      const lama = await rows(
        `inbox?kind=eq.chat&created_at=lt.${enc(batas)}&select=id&order=created_at.asc&limit=500`,
      );
      if (!lama.length) break;
      // deno-lint-ignore no-explicit-any
      const ids = (lama as any[]).map((r) => String(r.id));
      await rows(`inbox?id=in.(${ids.map(enc).join(",")})`, { method: "DELETE" });
      dm += ids.length;
      if (ids.length < 500) break;
    }

    let media = 0;
    let rujukan = 0;
    const kandidatChat = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id FROM public.media
         WHERE kind IN ('chat_global', 'chat_pb', 'chat_clan')
           AND created_at < now() - interval '3 days'
         ORDER BY created_at ASC
         LIMIT 500`);
    if (kandidatChat.length) {
      const penting = await kumpulkanRujukanPenting();
      // deno-lint-ignore no-explicit-any
      const buang = (kandidatChat as any[]).map((r) => String(r.id)).filter((id) => !penting.has(id));
      if (buang.length) {
        rujukan += await bersihkanRujukanMediaKedaluwarsa(new Set(buang));
        await dbMedia(async (db) =>
          await db`DELETE FROM public.media
                    WHERE id = ANY(${buang}::uuid[])
                      AND kind IN ('chat_global', 'chat_pb', 'chat_clan')`);
        media = buang.length;
      }
    }

    // ── Bukti bayar transaksi selesai/ditolak ──────────────────────────────────────────
    let bukti = 0;
    const kandidatBukti = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id FROM public.media
         WHERE kind = 'bukti' AND created_at < now() - interval '3 days'
         ORDER BY created_at ASC
         LIMIT 500`);
    if (kandidatBukti.length) {
      // Status otoritatif: sqld bila aktif, selain itu Postgres.
      // deno-lint-ignore no-explicit-any
      let transaksi: any[] = [];
      if (sqldKlien) {
        const [hasil] = await sqldKlien.sql([{
          sql: "SELECT id, proof_url, status, created_at, decided_at FROM premium_requests " +
            "WHERE proof_url LIKE '%/media/%'",
        }]).catch(() => [[]]);
        transaksi = hasil as any[];
      } else {
        transaksi = await dbMedia(async (db) =>
          await db`
            SELECT id::text AS id, proof_url, status, created_at, decided_at
              FROM public.premium_requests WHERE proof_url LIKE '%/media/%'`)
          .catch(() => []);
      }
      const perMedia = new Map<string, any[]>();
      for (const t of transaksi) {
        const id = ekstrakMediaId(String(t.proof_url ?? ""));
        if (!id) continue;
        const daftar = perMedia.get(id) ?? [];
        daftar.push(t);
        perMedia.set(id, daftar);
      }
      const buangBukti: string[] = [];
      const kosongkan: string[] = [];
      // deno-lint-ignore no-explicit-any
      for (const r of kandidatBukti as any[]) {
        const id = String(r.id);
        const terkait = perMedia.get(id) ?? [];
        // Tanpa transaksi terkait = draf yatim; urusan sapuMediaYatim, bukan di sini.
        if (!terkait.length) continue;
        const semuaSelesaiLama = terkait.every((t) => {
          const status = String(t.status ?? "").trim().toLowerCase();
          if (!status || status === "pending" || status === "otomatis") return false;
          const diputus = Date.parse(String(t.decided_at ?? t.created_at ?? ""));
          return Number.isFinite(diputus) && diputus < sekarang - KEDALUWARSA_CHAT_MS;
        });
        if (!semuaSelesaiLama) continue;
        buangBukti.push(id);
        for (const t of terkait) kosongkan.push(String(t.id));
      }
      if (buangBukti.length) {
        // Kosongkan proof_url dulu (catatan transaksi tetap), baru hapus binernya.
        if (sqldKlien && kosongkan.length) {
          await sqldKlien.sql(kosongkan.map((id) => ({
            sql: "UPDATE premium_requests SET proof_url = '' WHERE id = ?",
            args: [id],
          }))).catch(() => {});
        }
        await dbMedia(async (db) => {
          if (kosongkan.length) {
            await db`UPDATE public.premium_requests SET proof_url = ''
                      WHERE id::text = ANY(${kosongkan}::text[])`.catch(() => {});
          }
          await db`DELETE FROM public.media
                    WHERE id = ANY(${buangBukti}::uuid[]) AND kind = 'bukti'`;
        });
        bukti = buangBukti.length;
      }
    }

    // ── Media tidak penting: lain / feedback ───────────────────────────────────────────
    let lain = 0;
    let feedback = 0;
    const kandidatLain = await dbMedia(async (db) =>
      await db`
        SELECT id::text AS id, kind FROM public.media
         WHERE kind IN ('lain', 'feedback') AND created_at < now() - interval '3 days'
         ORDER BY created_at ASC
         LIMIT 500`);
    if (kandidatLain.length) {
      const penting = await kumpulkanRujukanPenting(true);
      // Rujukan chat yang masih hidup menahan penghapusan (chatnya sendiri akan
      // kedaluwarsa lebih dulu, lalu media ini tersapu pada putaran berikutnya).
      const rujukanChat = new Set<string>();
      for (const path of [
        "inbox?kind=eq.chat&select=body&body=like.*%2Fmedia%2F*&limit=5000",
        "global_messages?select=body&body=like.*%2Fmedia%2F*&limit=5000",
        "clan_chat_messages?select=body&body=like.*%2Fmedia%2F*&limit=5000",
      ]) {
        const pesan = await rows(path).catch(() => []);
        // deno-lint-ignore no-explicit-any
        for (const r of pesan as any[]) {
          for (const id of ekstrakSemuaMediaId(String(r.body ?? ""))) rujukanChat.add(id);
        }
      }
      // Masukan yang merujuk media: id pesan, badan, sudah dibaca?, umur.
      // deno-lint-ignore no-explicit-any
      const masukan = await rows(
        "inbox?kind=eq.feedback&select=id,body,is_read,created_at&body=like.*%2Fmedia%2F*&limit=5000",
      ).catch(() => []) as any[];
      const perMediaFeedback = new Map<string, any[]>();
      for (const m of masukan) {
        for (const id of ekstrakSemuaMediaId(String(m.body ?? ""))) {
          const daftar = perMediaFeedback.get(id) ?? [];
          daftar.push(m);
          perMediaFeedback.set(id, daftar);
        }
      }
      const buangLain: string[] = [];
      const buangFeedback: string[] = [];
      const bersihkanMasukan = new Map<string, string>();
      // deno-lint-ignore no-explicit-any
      for (const r of kandidatLain as any[]) {
        const id = String(r.id);
        if (penting.has(id) || rujukanChat.has(id)) continue;
        const terkait = perMediaFeedback.get(id) ?? [];
        if (terkait.length) {
          // Hati-hati: hanya bila semua masukan terkait sudah dibaca/ditangani dan tua.
          const boleh = terkait.every((m) =>
            (m.is_read === true || m.is_read === 1 || m.is_read === "true") &&
            Date.parse(String(m.created_at ?? "")) < sekarang - KEDALUWARSA_CHAT_MS
          );
          if (!boleh) continue;
          for (const m of terkait) {
            const awal = bersihkanMasukan.get(String(m.id)) ?? String(m.body ?? "");
            bersihkanMasukan.set(
              String(m.id),
              buangMediaKedaluwarsaDariBody(awal, new Set([id])),
            );
          }
        }
        if (String(r.kind) === "feedback") buangFeedback.push(id);
        else buangLain.push(id);
      }
      const buangSemua = [...buangLain, ...buangFeedback];
      if (buangSemua.length) {
        for (const [pesanId, body] of bersihkanMasukan) {
          await rows(`inbox?id=eq.${enc(pesanId)}`, {
            method: "PATCH",
            body: JSON.stringify({ body }),
          }).then(() => rujukan++).catch(() => {});
        }
        await dbMedia(async (db) =>
          await db`DELETE FROM public.media
                    WHERE id = ANY(${buangSemua}::uuid[])
                      AND kind IN ('lain', 'feedback')`);
        lain = buangLain.length;
        feedback = buangFeedback.length;
      }
    }

    return { dm, media, rujukan, bukti, lain, feedback };
  } catch (e) {
    console.warn("sapuKedaluwarsaChat gagal (diabaikan):", (e as Error).message);
    return kosong;
  }
}

/**
 * Baca badan permintaan sebagai biner dengan batas ukuran. Berhenti begitu melewati [batas]
 * (mengembalikan `null`) tanpa menampung seluruh badan dulu — penting saat klien tidak
 * mengirim `Content-Length` (chunked).
 */
async function bacaBodyBerbatas(req: Request, batas: number): Promise<Uint8Array | null> {
  if (!req.body) return new Uint8Array(0);
  const pembaca = req.body.getReader();
  const potongan: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await pembaca.read();
      if (done) break;
      if (!value) continue;
      total += value.length;
      if (total > batas) {
        await pembaca.cancel().catch(() => {});
        return null;
      }
      potongan.push(value);
    }
  } finally {
    pembaca.releaseLock?.();
  }
  const hasil = new Uint8Array(total);
  let posisi = 0;
  for (const p of potongan) {
    hasil.set(p, posisi);
    posisi += p.length;
  }
  return hasil;
}

/** Jenis media menurut magic bytes — bukan menurut header yang bisa dipalsukan. */
function mimeDariMagic(b: Uint8Array): string | null {
  if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return "image/jpeg";
  if (
    b.length >= 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47 &&
    b[4] === 0x0d && b[5] === 0x0a && b[6] === 0x1a && b[7] === 0x0a
  ) return "image/png";
  if (
    b.length >= 12 && b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46 &&
    b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50
  ) return "image/webp";
  if (
    b.length >= 6 &&
    b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x38 &&
    (b[4] === 0x37 || b[4] === 0x39) && b[5] === 0x61
  ) return "image/gif";
  // ISO BMFF / MP4: box pertama berupa `ftyp` di offset 4..7 dengan ukuran box >= 8.
  if (
    b.length >= 12 &&
    b[4] === 0x66 && b[5] === 0x74 && b[6] === 0x79 && b[7] === 0x70
  ) {
    const boxSize = (b[0] << 24) | (b[1] << 16) | (b[2] << 8) | b[3];
    // Brand (offset 8..11) harus keluarga MP4/3GP; HEIC, AVIF, dan QuickTime juga memakai `ftyp`
    // tetapi bukan video MP4 yang bisa diputar pemutar aplikasi.
    const brand = String.fromCharCode(b[8], b[9], b[10], b[11]);
    const brandMp4 = /^(iso|mp4|mmp4|avc1|dash|M4V|3gp|3g2|f4v|msnv|ndsc)/.test(brand);
    if (brandMp4 && (boxSize === 0 || (boxSize >= 8 && boxSize <= b.length))) return "video/mp4";
  }
  return null;
}

/** Batas GIF chat (keputusan owner): bebas semua user, di bawah 5 MB, durasi maks 30 detik. */
const GIF_CHAT_MAKS_BYTE = 5 * 1024 * 1024;
const GIF_CHAT_MAKS_MS = 30_000;
const JENIS_GIF_CHAT = new Set(["chat_global", "chat_pb", "chat_clan", "stiker"]);

/**
 * Durasi total GIF (ms) dari delay Graphic Control Extension tiap frame; `null` bila struktur
 * tidak bisa diurai (berkas rusak — penolakan format tetap urusan magic bytes/pemutar).
 * Delay 0 dihitung 0: GIF satu frame diam tidak dianggap berdurasi.
 */
function durasiGifMs(b: Uint8Array): number | null {
  try {
    if (b.length < 14) return null;
    let i = 13; // header 6 + logical screen descriptor 7
    const packed = b[10];
    if (packed & 0x80) i += 3 * (1 << ((packed & 0x07) + 1)); // global color table
    const lewatiSubBlok = (): boolean => {
      while (i < b.length) {
        const n = b[i++];
        if (n === 0) return true;
        i += n;
      }
      return false;
    };
    let totalMs = 0;
    let blok = 0;
    while (i < b.length && blok++ < 100_000) {
      const penanda = b[i++];
      if (penanda === 0x3b) break; // trailer
      if (penanda === 0x21) { // extension
        const label = b[i++];
        if (label === 0xf9) { // graphic control: ukuran blok 4, delay di byte 2..3 (1/100 dtk)
          const n = b[i];
          if (n >= 4 && i + 1 + n <= b.length) {
            totalMs += (b[i + 2] | (b[i + 3] << 8)) * 10;
          }
        }
        if (!lewatiSubBlok()) return null;
      } else if (penanda === 0x2c) { // image descriptor
        if (i + 9 > b.length) return null;
        const packedImg = b[i + 8];
        i += 9;
        if (packedImg & 0x80) i += 3 * (1 << ((packedImg & 0x07) + 1)); // local color table
        i += 1; // LZW minimum code size
        if (!lewatiSubBlok()) return null;
      } else {
        return null;
      }
      if (totalMs > GIF_CHAT_MAKS_MS) return totalMs; // cukup untuk menolak, tidak perlu urai sisanya
    }
    return totalMs;
  } catch {
    return null;
  }
}

/** Lebar × tinggi dari header gambar; `null` bila tidak bisa dibaca (termasuk MP4). */
function dimensiGambar(b: Uint8Array, mime: string): { lebar: number | null; tinggi: number | null } {
  const kosong = { lebar: null as number | null, tinggi: null as number | null };
  try {
    if (mime === "image/gif" && b.length >= 10) {
      return { lebar: b[6] | (b[7] << 8), tinggi: b[8] | (b[9] << 8) };
    }
    if (mime === "image/png" && b.length >= 24) {
      const d = new DataView(b.buffer, b.byteOffset, b.byteLength);
      return { lebar: d.getUint32(16), tinggi: d.getUint32(20) };
    }
    if (mime === "image/webp" && b.length >= 30) {
      const d = new DataView(b.buffer, b.byteOffset, b.byteLength);
      const jenis = String.fromCharCode(b[12], b[13], b[14], b[15]);
      if (jenis === "VP8X") {
        return {
          lebar: 1 + (b[24] | (b[25] << 8) | (b[26] << 16)),
          tinggi: 1 + (b[27] | (b[28] << 8) | (b[29] << 16)),
        };
      }
      if (jenis === "VP8 ") {
        return { lebar: d.getUint16(26, true) & 0x3fff, tinggi: d.getUint16(28, true) & 0x3fff };
      }
      if (jenis === "VP8L") {
        const w = 1 + (((b[22] & 0x3f) << 8) | b[21]);
        const h = 1 + (((b[24] & 0x0f) << 10) | (b[23] << 2) | ((b[22] & 0xc0) >> 6));
        return { lebar: w, tinggi: h };
      }
      return kosong;
    }
    if (mime === "image/jpeg") {
      let i = 2;
      while (i + 9 < b.length) {
        if (b[i] !== 0xff) {
          i++;
          continue;
        }
        const marker = b[i + 1];
        // SOF0..SOF3, SOF5..SOF7, SOF9..SOF11, SOF13..SOF15 menyimpan dimensi.
        if (
          marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 &&
          marker !== 0xcc
        ) {
          const tinggi = (b[i + 5] << 8) | b[i + 6];
          const lebar = (b[i + 7] << 8) | b[i + 8];
          return { lebar, tinggi };
        }
        const panjang = (b[i + 2] << 8) | b[i + 3];
        if (panjang < 2) break;
        i += 2 + panjang;
      }
    }
  } catch {
    // Header tidak lengkap/rusak — dimensi opsional, jadi biarkan kosong.
  }
  return kosong;
}

/** Koneksi langsung ke Postgres untuk operasi biner (PostgREST tidak cocok untuk bytea). */
// deno-lint-ignore no-explicit-any
async function dbMedia<T>(kerja: (db: any) => Promise<T>): Promise<T> {
  return await kerja(poolMedia()) as T;
}

/**
 * Pool koneksi bersama untuk semua operasi media. Sebelumnya setiap panggilan membuka koneksi
 * Postgres baru lalu menutupnya — satu per gambar yang dimuat — sehingga layar chat berisi puluhan
 * gambar bisa menghabiskan `max_connections`. Sekarang koneksi dipakai ulang.
 */
// deno-lint-ignore no-explicit-any
let poolMediaBersama: any = null;
// deno-lint-ignore no-explicit-any
function poolMedia(): any {
  if (poolMediaBersama) return poolMediaBersama;
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) throw new Error("KYORA_DB_URL belum diisi");
  poolMediaBersama = postgres(dbUrl, { max: 8, prepare: false, idle_timeout: 30, connect_timeout: 10 });
  return poolMediaBersama;
}

/** Baris media yang aman dikirim ke klien (tanpa biner). */
interface MediaBaris {
  id: string;
  mime: string;
  ukuran: number;
  lebar: number | null;
  tinggi: number | null;
}

/** Balasan seragam untuk media. */
function balasanMedia(row: MediaBaris) {
  return {
    id: String(row.id),
    url: urlMedia(String(row.id), String(row.mime)),
    mime: String(row.mime),
    ukuran: Number(row.ukuran),
    lebar: row.lebar === null || row.lebar === undefined ? null : Number(row.lebar),
    tinggi: row.tinggi === null || row.tinggi === undefined ? null : Number(row.tinggi),
  };
}

/** Galat media dengan status HTTP — dilempar helper, ditangkap rute. */
class GalatMedia extends Error {
  status: number;
  constructor(status: number, pesan: string) {
    super(pesan);
    this.status = status;
  }
}

/**
 * Simpan biner media ke `public.media` dengan kuota + dedupe terarah.
 *
 * Dedupe HANYA untuk `qris` dan `stiker` (dalam jenis yang sama). Untuk unggahan chat, avatar,
 * background, dsb., setiap unggahan selalu mendapat UUID baru agar pembatalan draf atau
 * penghapusan satu pesan tidak pernah bertabrakan dengan media aktif lain yang isinya kebetulan sama.
 *
 * Bila kuota akun tercapai, server otomatis menyapu dulu media yatim akun itu sebelum menolak 429.
 */
async function simpanMedia(
  userId: string,
  kind: string,
  bytes: Uint8Array,
  mime: string,
  lebar: number | null,
  tinggi: number | null,
): Promise<{ row: MediaBaris; baru: boolean }> {
  await siapkanSkemaMediaMandiri();
  await siapkanSkemaStikerFoto();
  const sha = keHex(await crypto.subtle.digest("SHA-256", bytes as unknown as BufferSource));
  const simpanSekali = async (sudahDisapu: boolean): Promise<{ row: MediaBaris; baru: boolean } | "penuh"> =>
    await dbMedia(async (db) =>
      // deno-lint-ignore no-explicit-any
      await db.begin(async (tx: any) => {
        // Kunci per pengguna: serialkan pemeriksaan kuota + insert.
        await tx`SELECT pg_advisory_xact_lock(hashtext(${userId}))`;

        if (kind === "qris" || kind === "stiker") {
          const ada = await tx`
            SELECT id::text AS id, mime, ukuran, lebar, tinggi
              FROM public.media WHERE user_id = ${userId} AND kind = ${kind} AND sha256 = ${sha} LIMIT 1`;
          if (ada.length) return { row: ada[0] as MediaBaris, baru: false };
        }

        // Media `qris` adalah aset global, dan akun Developer Utama bebas dari batas kuota.
        const [akunRow] = await tx`
          SELECT lower(trim(coalesce(email, ''))) AS email FROM public.users WHERE id = ${userId} LIMIT 1`;
        const devUtamaMedia = OWNER_EMAILS.has(String(akunRow?.email ?? ""));
        // Stiker punya kuota sendiri (tidak pernah disapu otomatis karena koleksi lintas chat),
        // dan tidak ikut menghabiskan kuota foto/chat. Batasnya ditegakkan ke SEMUA akun:
        // maks 30 stiker di koleksi akun (`user_stiker`), dan total biner stikernya wajar.
        if (kind === "stiker") {
          await tx`
            DELETE FROM public.user_stiker s
             WHERE s.user_id = ${userId}
               AND s.kunci ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
               AND NOT EXISTS (SELECT 1 FROM public.media m WHERE m.id::text = s.kunci)`;
          const [koleksi] = await tx`
            SELECT count(*)::int AS jumlah FROM public.user_stiker WHERE user_id = ${userId}`;
          if (Number(koleksi?.jumlah ?? 0) >= STIKER_MAKS_JUMLAH) {
            throw new GalatMedia(
              429,
              `Koleksi stiker penuh (maks ${STIKER_MAKS_JUMLAH} stiker). Hapus stiker lama dulu.`,
            );
          }
          const [st] = await tx`
            SELECT COALESCE(sum(ukuran), 0)::bigint AS total
              FROM public.media WHERE user_id = ${userId} AND kind = 'stiker'`;
          if (Number(st?.total ?? 0) + bytes.length > STIKER_MAKS_TOTAL_BYTE) {
            throw new GalatMedia(
              429,
              `Penyimpanan stiker penuh. Hapus stiker lama dulu.`,
            );
          }
        }
        if (!devUtamaMedia && kind !== "qris" && kind !== "stiker") {
          const [k] = await tx`
            SELECT count(*)::int AS jumlah, COALESCE(sum(ukuran), 0)::bigint AS total
              FROM public.media WHERE user_id = ${userId} AND kind NOT IN ('qris', 'stiker')`;
          const jumlah = Number(k?.jumlah ?? 0);
          const total = Number(k?.total ?? 0);
          if (jumlah >= MEDIA_MAKS_JUMLAH || total + bytes.length > MEDIA_MAKS_TOTAL_BYTE) {
            if (!sudahDisapu) return "penuh";
            if (jumlah >= MEDIA_MAKS_JUMLAH) {
              throw new GalatMedia(
                429,
                `Kuota media penuh: maksimal ${MEDIA_MAKS_JUMLAH} berkas aktif per akun.`,
              );
            }
            const mb = (MEDIA_MAKS_TOTAL_BYTE / 1024 / 1024).toFixed(0);
            throw new GalatMedia(
              429,
              `Kuota penyimpanan media penuh: maksimal ${mb} MB aktif per akun.`,
            );
          }
        }

        const row = await tx`
          INSERT INTO public.media (user_id, kind, mime, ukuran, sha256, data, lebar, tinggi)
          VALUES (${userId}, ${kind}, ${mime}, ${bytes.length}, ${sha}, ${bytes}, ${lebar}, ${tinggi})
          RETURNING id::text AS id, mime, ukuran, lebar, tinggi`;
        return { row: row[0] as MediaBaris, baru: true };
      })
    );

  // Constraint/indeks versi lama menolak GIF/MP4 atau unggahan ulang: perbaiki skema lalu ulangi SEKALI.
  const simpanAman = async (sudahDisapu: boolean) => {
    try {
      return await simpanSekali(sudahDisapu);
    } catch (e) {
      if (e instanceof GalatMedia || !galatSkemaMedia(e)) throw e;
      console.warn("[kyora] insert media ditolak skema lama, memperbaiki lalu mengulang:", (e as Error).message);
      await siapkanSkemaMediaMandiri(true);
      return await simpanSekali(sudahDisapu);
    }
  };
  const pertama = await simpanAman(false);
  if (pertama !== "penuh") return pertama;
  await sapuMediaYatimAkun(userId);
  const kedua = await simpanAman(true);
  if (kedua === "penuh") {
    throw new GalatMedia(429, "Kuota penyimpanan media penuh. Coba lagi sebentar.");
  }
  return kedua;
}

/* ------------------------------------------------------------------ koleksi stiker akun ---- */

interface KunciStiker {
  /** UUID media server (huruf kecil) atau alamat asli sebuah URL luar. */
  kunci: string;
  mediaId: string | null;
  /** URL yang bersih (tanpa proksi) untuk URL luar; untuk media server diisi ulang dari DB. */
  urlBersih: string;
}

/** Buka tautan proksi `/img?u=<base64url>` ke alamat aslinya; selain itu kembalikan apa adanya. */
function bukaProksiGambar(url: string): string {
  const m = url.match(/\/img\?(?:[^#]*&)?u=([A-Za-z0-9_\-=]+)/);
  if (!m) return url;
  try {
    const b64 = m[1].replace(/-/g, "+").replace(/_/g, "/");
    const biner = atob(b64.padEnd(Math.ceil(b64.length / 4) * 4, "="));
    const bytes = Uint8Array.from(biner, (c) => c.charCodeAt(0));
    return new TextDecoder().decode(bytes);
  } catch {
    return url;
  }
}

/** Normalisasi URL stiker kiriman klien; `null` bila bentuknya tidak diterima. */
function normalisasiUrlStiker(mentah: string): KunciStiker | null {
  const url = bukaProksiGambar(String(mentah ?? "").trim());
  if (!url || url.length > 600 || /[\s|<>"']/.test(url)) return null;
  const id = ekstrakMediaId(url);
  if (id) return { kunci: id, mediaId: id, urlBersih: url };
  if (!/^https:\/\/[^\s|<>"']+$/i.test(url)) return null;
  return { kunci: url, mediaId: null, urlBersih: url };
}

/** Daftar stiker akun, terbaru dulu. Baris yang medianya sudah tidak ada dibuang otomatis. */
async function daftarStikerAkun(userId: string) {
  await siapkanSkemaStikerFoto();
  const baris = await dbMedia(async (db) =>
    await db`
      SELECT s.id::text AS id, s.kunci, s.url, m.mime
        FROM public.user_stiker s
        LEFT JOIN public.media m ON m.id::text = s.kunci
       WHERE s.user_id = ${userId}
       ORDER BY s.created_at DESC, s.id DESC`);
  const stiker: Array<{ id: string; url: string }> = [];
  const mati: string[] = [];
  // deno-lint-ignore no-explicit-any
  for (const r of baris as any[]) {
    const kunci = String(r.kunci);
    if (REGEX_UUID.test(kunci)) {
      if (!r.mime) {
        mati.push(String(r.id));
        continue;
      }
      stiker.push({ id: String(r.id), url: urlMedia(kunci, String(r.mime)) });
    } else {
      stiker.push({ id: String(r.id), url: String(r.url) });
    }
  }
  if (mati.length) {
    await dbMedia(async (db) =>
      await db`DELETE FROM public.user_stiker WHERE user_id = ${userId} AND id = ANY(${mati}::bigint[])`
    ).catch(() => {});
  }
  return { stiker, jumlah: stiker.length, maks: STIKER_MAKS_JUMLAH };
}

/** Tambah satu stiker ke koleksi akun (idempoten). Melempar [GalatMedia] 400/404/429. */
async function tambahStikerAkun(userId: string, urlMentah: string) {
  await siapkanSkemaStikerFoto();
  const n = normalisasiUrlStiker(urlMentah);
  if (!n) throw new GalatMedia(400, "Stiker tidak valid.");
  let urlSimpan = n.urlBersih;
  let kunciSimpan = n.kunci;
  if (n.mediaId) {
    const [m] = await dbMedia(async (db) =>
      await db`SELECT mime, kind, user_id FROM public.media WHERE id = ${n.mediaId} LIMIT 1`);
    if (!m) throw new GalatMedia(404, "Stiker tidak ditemukan di server.");
    if (!["image/png", "image/webp", "image/gif", "video/mp4", "image/jpeg"].includes(String(m.mime))) {
      throw new GalatMedia(400, "Format stiker tidak didukung.");
    }
    // Media dari chat/jenis lain (bisa tersapu otomatis) disalin jadi stiker milik akun ini
    // supaya koleksi aman dan tidak ditolak "bukan stiker".
    if (String(m.kind) !== "stiker") {
      const salinan = await dbMedia(async (db) =>
        // deno-lint-ignore no-explicit-any
        await db.begin(async (tx: any) => {
          const [asli] = await tx`
            SELECT mime, ukuran, sha256, data, lebar, tinggi FROM public.media WHERE id = ${n.mediaId} LIMIT 1`;
          if (!asli) throw new GalatMedia(404, "Stiker tidak ditemukan di server.");
          const [ada] = await tx`
            SELECT id::text AS id, mime FROM public.media
             WHERE user_id = ${userId} AND kind = 'stiker' AND sha256 = ${asli.sha256} LIMIT 1`;
          if (ada) return ada;
          const [baru] = await tx`
            INSERT INTO public.media (user_id, kind, mime, ukuran, sha256, data, lebar, tinggi)
            VALUES (${userId}, 'stiker', ${asli.mime}, ${asli.ukuran}, ${asli.sha256}, ${asli.data}, ${asli.lebar}, ${asli.tinggi})
            RETURNING id::text AS id, mime`;
          return baru;
        }));
      kunciSimpan = String(salinan.id).toLowerCase();
      urlSimpan = urlMedia(kunciSimpan, String(salinan.mime));
    } else {
      urlSimpan = urlMedia(n.mediaId, String(m.mime));
    }
  }
  return await dbMedia(async (db) =>
    // deno-lint-ignore no-explicit-any
    await db.begin(async (tx: any) => {
      await tx`SELECT pg_advisory_xact_lock(hashtext(${"stiker:" + userId}))`;
      // Bersihkan baris stiker yatim (media sudah terhapus) sebelum menghitung kuota.
      await tx`
        DELETE FROM public.user_stiker s
         WHERE s.user_id = ${userId}
           AND s.kunci ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
           AND NOT EXISTS (SELECT 1 FROM public.media m WHERE m.id::text = s.kunci)`;
      const [ada] = await tx`
        SELECT id::text AS id FROM public.user_stiker WHERE user_id = ${userId} AND kunci = ${kunciSimpan} LIMIT 1`;
      const [hitung] = await tx`
        SELECT count(*)::int AS jumlah FROM public.user_stiker WHERE user_id = ${userId}`;
      const jumlah = Number(hitung?.jumlah ?? 0);
      if (ada) return { ok: true, id: String(ada.id), url: urlSimpan, sudahAda: true, jumlah, maks: STIKER_MAKS_JUMLAH };
      if (jumlah >= STIKER_MAKS_JUMLAH) {
        throw new GalatMedia(
          429,
          `Koleksi stiker penuh (maks ${STIKER_MAKS_JUMLAH} stiker). Hapus stiker lama dulu.`,
        );
      }
      const [baru] = await tx`
        INSERT INTO public.user_stiker (user_id, url, kunci)
        VALUES (${userId}, ${urlSimpan}, ${kunciSimpan})
        ON CONFLICT (user_id, kunci) DO UPDATE SET url = EXCLUDED.url
        RETURNING id::text AS id`;
      return { ok: true, id: String(baru.id), url: urlSimpan, sudahAda: false, jumlah: jumlah + 1, maks: STIKER_MAKS_JUMLAH };
    }));
}

/**
 * Hapus satu stiker dari koleksi akun. Binernya ikut dihapus bila milik akun ini, tak ada akun
 * lain yang menyimpannya, dan tak dirujuk pesan aktif (cek ada di [hapusMediaAman]).
 */
async function hapusStikerAkun(userId: string, idMentah: unknown, urlMentah: string) {
  await siapkanSkemaStikerFoto();
  const idBaris = /^\d{1,18}$/.test(String(idMentah ?? "")) ? String(idMentah) : null;
  const n = idBaris ? null : normalisasiUrlStiker(urlMentah);
  if (!idBaris && !n) return { ok: true, deleted: 0 };
  const dihapus = await dbMedia(async (db) =>
    idBaris
      ? await db`DELETE FROM public.user_stiker WHERE user_id = ${userId} AND id = ${idBaris}::bigint RETURNING kunci`
      : await db`DELETE FROM public.user_stiker WHERE user_id = ${userId} AND kunci = ${n!.kunci} RETURNING kunci`);
  // deno-lint-ignore no-explicit-any
  for (const r of dihapus as any[]) {
    const kunci = String(r.kunci);
    if (!REGEX_UUID.test(kunci)) continue;
    const [masihDisimpan] = await dbMedia(async (db) =>
      await db`SELECT 1 FROM public.user_stiker WHERE kunci = ${kunci} LIMIT 1`);
    if (!masihDisimpan) {
      await hapusMediaAman([kunci], { hanyaPemilik: userId, izinkanStiker: true });
    }
  }
  return { ok: true, deleted: (dihapus as unknown[]).length };
}

/* --------------------------------------------------------------------------------- REST ----- */

/* ---------------------------------------------------------------------- skema level & XP ---- */
// SQL tetap (salinan migrations/20261206_kyora_user_xp.sql), dijalankan sekali per instance.
// Tidak ada masukan pengguna yang ikut ke dalamnya.
const SKEMA_XP = `
SELECT pg_advisory_xact_lock(20261206);
-- Kyora: level & XP pengguna. Aman dijalankan berulang.
CREATE TABLE IF NOT EXISTS public.user_xp (
  user_id    text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  xp         bigint NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;

-- Menambah XP dari detik tontonan: 100 XP per menit. Detik yang diakui tidak boleh melebihi
-- waktu nyata sejak klaim terakhir (maks 6 jam), jadi permintaan beruntun tidak menghasilkan XP.
CREATE OR REPLACE FUNCTION public.kyora_add_xp(p_user text, p_seconds integer)
RETURNS TABLE (total bigint, gained integer)
LANGUAGE plpgsql
AS $$
DECLARE
  terakhir timestamptz;
  detik    integer;
  tambah   integer;
BEGIN
  INSERT INTO public.user_xp (user_id, updated_at)
  VALUES (p_user, now() - interval '1 hour')
  ON CONFLICT (user_id) DO NOTHING;

  SELECT x.updated_at INTO terakhir FROM public.user_xp x WHERE x.user_id = p_user FOR UPDATE;

  detik := GREATEST(0, LEAST(p_seconds, floor(extract(epoch FROM now() - terakhir))::integer + 2, 21600));
  tambah := round(detik * 100 / 60.0)::integer;

  RETURN QUERY
    UPDATE public.user_xp x
       SET xp = x.xp + tambah, updated_at = now()
     WHERE x.user_id = p_user
    RETURNING x.xp, tambah;
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_add_xp(text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_add_xp(text, integer) TO service_role;

NOTIFY pgrst, 'reload schema';
`;

let skemaXpSiap: Promise<void> | null = null;

/* ---------------------------------------------------------------------- Kyrstal ---- */
/**
 * **Kyrstal** — mata uang Kyora (bentuk permata) untuk gacha Border (bingkai foto profil).
 * Didapat dari: (1) menonton — 30 Kyrstal (bawaan, bisa diatur di Panel) HANYA saat naik 1 level (tiap 1.000 XP
 * tontonan terlewati; bukan per menit), Premium otomatis 3× karena XP-nya 3×; (2) membeli Premium — bonus tetap
 * per paket ([BONUS_KYRSTAL_PREMIUM]).
 * Giveaway (chat global dan komentar; gift pribadi tidak) menaikkan level PEMBERI (bawaan 1 hari Premium =
 * 2 level, bisa diatur di Panel) dan memberinya Kyrstal per level (bawaan 25, jadi 2 level = 50), lihat `tambahXpGift`.
 */
const SKEMA_KYRSTAL = `
SELECT pg_advisory_xact_lock(20261214);
CREATE TABLE IF NOT EXISTS public.user_kyrstal (
  user_id       text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  saldo         bigint NOT NULL DEFAULT 0,
  total_didapat bigint NOT NULL DEFAULT 0,
  pity          integer NOT NULL DEFAULT 0,
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.user_borders (
  user_id    text NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  border_id  text NOT NULL,
  jumlah     integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, border_id)
);
-- Catatan bonus Kyrstal pembelian Premium: satu transaksi hanya boleh dibayar sekali.
CREATE TABLE IF NOT EXISTS public.kyrstal_bonus_premium (
  request_id text PRIMARY KEY,
  user_id    text NOT NULL,
  jumlah     integer NOT NULL,
  sumber     text NOT NULL DEFAULT 'beli',
  created_at timestamptz NOT NULL DEFAULT now()
);
-- Gacha Warna Nama: koleksi warna + pity terpisah dari gacha Border.
CREATE TABLE IF NOT EXISTS public.user_warna_nama (
  user_id    text NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  warna_id   text NOT NULL,
  jumlah     integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, warna_id)
);
ALTER TABLE public.user_kyrstal ADD COLUMN IF NOT EXISTS pity_warna integer NOT NULL DEFAULT 0;
ALTER TABLE public.user_warna_nama ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_warna_nama FROM anon, authenticated;
ALTER TABLE public.user_kyrstal ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_borders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kyrstal_bonus_premium ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_kyrstal FROM anon, authenticated;
REVOKE ALL ON public.user_borders FROM anon, authenticated;
REVOKE ALL ON public.kyrstal_bonus_premium FROM anon, authenticated;
-- Pulihkan Mythic tema yang sempat ditarik dengan ID mh001–mh010 (sekarang mh011–mh020). Aman diulang.
INSERT INTO public.user_borders (user_id, border_id, jumlah, created_at)
  SELECT user_id, 'mh' || lpad((substr(border_id, 3)::int + 10)::text, 3, '0'), jumlah, created_at
  FROM public.user_borders WHERE border_id ~ '^mh0(0[1-9]|10)$'
  ON CONFLICT (user_id, border_id) DO UPDATE SET jumlah = public.user_borders.jumlah + EXCLUDED.jumlah;
DELETE FROM public.user_borders WHERE border_id ~ '^mh0(0[1-9]|10)$';
UPDATE public.users SET avatar_frame = regexp_replace(avatar_frame, '(^|,)mh00([1-9])(,|$)', '\\1mh01\\2\\3')
  WHERE avatar_frame ~ '(^|,)mh00[1-9](,|$)';
UPDATE public.users SET avatar_frame = regexp_replace(avatar_frame, '(^|,)mh010(,|$)', '\\1mh020\\2')
  WHERE avatar_frame ~ '(^|,)mh010(,|$)';
NOTIFY pgrst, 'reload schema';
`;

let skemaKyrstalSiap: Promise<void> | null = null;
function siapkanSkemaKyrstal(): Promise<void> {
  skemaKyrstalSiap ??= (async () => {
    const db = postgres(Deno.env.get("KYORA_DB_URL")!, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_KYRSTAL);
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaKyrstalSiap = null;
    throw e;
  });
  return skemaKyrstalSiap;
}

const KYRSTAL_PER_1000_XP = 250; // bawaan (Kyrstal tiap naik 1 level tontonan); bisa diubah lewat Panel (app_settings.reward_level)
const KYRSTAL_PER_HARI_PREMIUM = 20; // hanya untuk APK lama; bonus sebenarnya: BONUS_KYRSTAL_PREMIUM
/** Bonus Kyrstal membeli Premium, menurut lama paket (hari). Gift/giveaway tidak dapat. */
const BONUS_KYRSTAL_PREMIUM: Array<[number, number]> = [
  [7, 500],
  [30, 1000],
  [60, 3500],
  [120, 6500],
  [180, 10000],
  [360, 20000],
  [1800, 100000],
  [3600, 200000],
  [7200, 400000],
  [10800, 600000],
];
const bonusKyrstalPremium = (hari: number): number =>
  BONUS_KYRSTAL_PREMIUM.filter(([h]) => hari >= h).pop()?.[1] ?? 0;

/** Daftar harga Premium yang pernah berlaku: [harga, hari]. Dipakai untuk menyusul bonus transaksi lama. */
const HARGA_PREMIUM_LAMA: Array<[number, number]> = [[5000, 30], [10000, 60], [15000, 120]];
const HARGA_PREMIUM_KINI: Array<[number, number]> = [
  [5000, 7], [10000, 30], [15000, 60], [16000, 60], [30000, 120], [45000, 180], [65000, 365],
  [12000, 30], [30000, 90], [55000, 180], [99000, 360],
  [475000, 1800], [900000, 3600], [1700000, 7200], [2600000, 10800],
];
const HARGA_TARIK = 500; // berlaku sama untuk gacha Border dan gacha Warna Nama
const HARGA_TARIK_10 = 2000;
const PITY_EPIC = 50; // tiap 50 tarikan tanpa Epic+ → tarikan berikutnya pasti Epic atau lebih

type RaritasBorder = "basic" | "langka" | "super" | "epik" | "legendaris" | "mythic" | "imortal";
/**
 * Kolam gacha = 50 border (Basic 20, Epik 20, Legendaris 10; gayanya di `KatalogBorderGacha`).
 * ditambah 10 Mythic tema (`mh011`–`mh020`). `gm001`–`gm005` dan
 * Imortal tidak bisa ditarik, tetapi pemiliknya tetap bisa memasangnya.
 */
type RaritasGacha = "basic" | "epik" | "legendaris";
const urut = (awalan: string, n: number): string[] =>
  Array.from({ length: n }, (_, i) => `${awalan}${String(i + 1).padStart(3, "0")}`);
type TingkatBorderGacha = RaritasGacha | "mythic";
const KOLAM_BORDER: Record<TingkatBorderGacha, string[]> = {
  basic: urut("kb", 20),
  epik: urut("ke", 20),
  legendaris: urut("kl", 10),
  mythic: urut("mh", 20).slice(10),
};
/** Di luar gacha: hanya tampil di koleksi bila sudah dimiliki. */
const BORDER_SIMPANAN: Array<[RaritasBorder, string[]]> = [["mythic", urut("gm", 5)], ["imortal", ["gi001"]]];
/** Peluang per tarikan (jumlah = 1). Peluang satu border = peluang tingkat ÷ isi tingkat. */
const PELUANG_BORDER: Array<[TingkatBorderGacha, number]> = [
  ["basic", 0.906],
  ["epik", 0.09],
  ["legendaris", 0.003],
  ["mythic", 0.001],
];
/** Kyrstal pengganti per border kembar, dan batas totalnya dalam sekali tarik x10. */
const KEMBALI_DUPLIKAT_1 = 80;
// Harus jauh di bawah HARGA_TARIK_10, supaya koleksi penuh tidak bisa menghasilkan Kyrstal tanpa akhir.
const KEMBALI_DUPLIKAT_10 = KEMBALI_DUPLIKAT_1 * 10; // tiap kembar dapat penuh
/** Border Imortal (satu-satunya) — satu-satunya yang boleh punya warna kustom. */
const ID_IMORTAL = "gi001";
/** Token warna kustom Imortal di `avatar_frame`: empat warna heksadesimal 6 digit, dipisah "-". */
const TOKEN_WARNA_IMORTAL = /^w=[0-9a-f]{6}(-[0-9a-f]{6}){3}$/;
const SEMUA_BORDER_BISA_DIPASANG = new Set([
  ...Object.values(KOLAM_BORDER).flat(),
  ...BORDER_SIMPANAN.flatMap(([, ids]) => ids),
]);

const acak = (): number => crypto.getRandomValues(new Uint32Array(1))[0] / 4_294_967_296;

/* ------------------------------------------------------------------ Warna Nama ---- */
/**
 * Gacha **Warna Nama**: 50 warna (id `vb`, `ve`, `vl`; gayanya di `KatalogWarnaNama`). Warna terpasang
 * disimpan sebagai token `nc=<id>` di `users.avatar_frame` (ikut ke semua layar bersama bingkai).
 */
const KOLAM_WARNA: Record<RaritasGacha, string[]> = {
  basic: urut("vb", 20),
  epik: urut("ve", 20),
  legendaris: urut("vl", 10),
};
const SEMUA_WARNA_NAMA = new Set(Object.values(KOLAM_WARNA).flat());
const PELUANG_WARNA: Array<[RaritasGacha, number]> = [
  ["basic", 0.907],
  ["epik", 0.09],
  ["legendaris", 0.003],
];
/** Pity gacha warna: tiap 50 tarikan tanpa Epik+ → tarikan berikutnya pasti Epik atau Legendaris. */
const PITY_WARNA = 50;
/** Kyrstal pengganti per warna kembar (jauh di bawah HARGA_TARIK_10; total 10x maksimal 500). */
const KEMBALI_WARNA_1 = 50;
const KEMBALI_WARNA_10 = KEMBALI_WARNA_1 * 10;
const TOKEN_NC = /^nc=[a-z]{2}\d{3}$/;
/** Token warna nama (`nc=nb001`) dari kode bingkai; "" bila tidak ada. */
const ambilNc = (raw: unknown): string =>
  String(raw ?? "").split(",").map((x) => x.trim().toLowerCase()).find((t) => TOKEN_NC.test(t)) ?? "";
const gabungNc = (dasar: string, nc: string): string => [dasar, nc].filter(Boolean).join(",");

function tarikRaritasGacha(minimalEpik: boolean): RaritasGacha {
  const kolam = minimalEpik ? PELUANG_WARNA.filter(([r]) => r === "epik" || r === "legendaris") : PELUANG_WARNA;
  const total = kolam.reduce((a, [, p]) => a + p, 0);
  let x = acak() * total;
  for (const [r, p] of kolam) {
    if ((x -= p) < 0) return r;
  }
  return kolam[kolam.length - 1][0];
}


function tarikRaritas(minimalEpik: boolean): TingkatBorderGacha {
  const kolam = minimalEpik ? PELUANG_BORDER.filter(([r]) => r !== "basic") : PELUANG_BORDER;
  const total = kolam.reduce((a, [, p]) => a + p, 0);
  let x = acak() * total;
  for (const [r, p] of kolam) {
    if ((x -= p) < 0) return r;
  }
  return kolam[kolam.length - 1][0];
}

/** Tambah saldo Kyrstal (upsert). Kegagalan tidak boleh menggagalkan XP/Premium: pemanggil menangkapnya. */
async function tambahKyrstal(userId: string, jumlah: number): Promise<void> {
  if (!userId || !(jumlah > 0)) return;
  await siapkanSkemaKyrstal();
  await dbGift((tx) =>
    tx`
      INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat)
      VALUES (${userId}, ${jumlah}, ${jumlah})
      ON CONFLICT (user_id) DO UPDATE
        SET saldo = public.user_kyrstal.saldo + EXCLUDED.saldo,
            total_didapat = public.user_kyrstal.total_didapat + EXCLUDED.total_didapat,
            updated_at = now()`
  );
}

/**
 * Bonus Kyrstal untuk SATU transaksi Premium, tepat sekali (dicatat di `kyrstal_bonus_premium`).
 * Mengembalikan false bila transaksi itu sudah pernah dibayar.
 */
async function beriBonusPremium(requestId: string, userId: string, jumlah: number, sumber: string): Promise<boolean> {
  if (!requestId || !userId || !(jumlah > 0)) return false;
  await siapkanSkemaKyrstal();
  return await dbGift(async (tx) => {
    const [baru] = await tx`
      INSERT INTO public.kyrstal_bonus_premium (request_id, user_id, jumlah, sumber)
      VALUES (${requestId}, ${userId}, ${jumlah}, ${sumber})
      ON CONFLICT (request_id) DO NOTHING
      RETURNING request_id`;
    if (!baru) return false;
    await tx`
      INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat)
      VALUES (${userId}, ${jumlah}, ${jumlah})
      ON CONFLICT (user_id) DO UPDATE
        SET saldo = public.user_kyrstal.saldo + EXCLUDED.saldo,
            total_didapat = public.user_kyrstal.total_didapat + EXCLUDED.total_didapat,
            updated_at = now()`;
    return true;
  });
}

/** Waktu fitur Kyrstal rilis; transaksi yang disetujui sebelumnya menyusul bonusnya. Bisa diganti lewat env. */
const RILIS_KYRSTAL = Date.parse(Deno.env.get("KYORA_KYRSTAL_RILIS") ?? "2026-12-13T02:04:09Z");
const susulanDicek = new Map<string, number>();

/**
 * Susulan otomatis untuk SATU pengguna: pembelian Premium yang disetujui sebelum Kyrstal rilis
 * (harga lama 5k/10k/15k maupun harga sekarang) mendapat bonusnya sekali, lewat catatan
 * `kyrstal_bonus_premium`. Dipanggil saat pengguna membuka Gacha atau halaman Premium; gagal
 * tidak boleh mengganggu layar itu.
 */
async function susulanPremiumUntuk(userId: string): Promise<void> {
  if (!userId || !Number.isFinite(RILIS_KYRSTAL)) return;
  const terakhir = susulanDicek.get(userId) ?? 0;
  if (Date.now() - terakhir < 60_000) return;
  susulanDicek.set(userId, Date.now());
  try {
    // deno-lint-ignore no-explicit-any
    const disetujui = await rows<any>(
      `premium_requests?select=id,package_name,amount,duration_days,created_at,decided_at&user_id=eq.${enc(userId)}&status=eq.approved&order=created_at.asc&limit=200`,
    );
    for (const r of disetujui) {
      const waktu = ms(r.decided_at ?? r.created_at);
      if (!(waktu < RILIS_KYRSTAL)) continue;
      const harga = Number(r.amount) || 0;
      const hari = Number(r.duration_days) || 0;
      const sah = [...HARGA_PREMIUM_LAMA, ...HARGA_PREMIUM_KINI].some(([a, d]) => a === harga && d === hari);
      if (!sah) continue;
      await beriBonusPremium(String(r.id), userId, bonusKyrstalPremium(hari), "susulan");
    }
  } catch (e) {
    susulanDicek.delete(userId);
    console.error("[kyora] susulan Kyrstal Premium gagal:", (e as Error).message);
  }
}

/* -------------------------------------------------------------------- skema polling ---- */
const SKEMA_POLL = `
SELECT pg_advisory_xact_lock(20261210);
CREATE TABLE IF NOT EXISTS public.global_poll_votes (
  message_id text NOT NULL,
  user_id    text NOT NULL,
  option     smallint NOT NULL CHECK (option BETWEEN 0 AND 5),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (message_id, user_id)
);
ALTER TABLE public.global_poll_votes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.global_poll_votes FROM anon, authenticated;
CREATE TABLE IF NOT EXISTS public.global_reactions (
  message_id text NOT NULL,
  user_id    text NOT NULL,
  reaction   smallint NOT NULL CHECK (reaction BETWEEN 0 AND 5),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (message_id, user_id)
);
ALTER TABLE public.global_reactions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.global_reactions FROM anon, authenticated;
NOTIFY pgrst, 'reload schema';
`;

let skemaPollSiap: Promise<void> | null = null;

function siapkanSkemaPoll(): Promise<void> {
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) return Promise.resolve();
  skemaPollSiap ??= (async () => {
    const db = postgres(dbUrl, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_POLL);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaPollSiap = null;
    throw e;
  });
  return skemaPollSiap;
}

/* ----------------------------------------------------------- skema jeda ganti profil ---- */
/**
 * Kolom jeda ganti profil (nama/foto/background sekali per 24 jam).
 *
 * Dijalankan otomatis sebelum dipakai supaya database yang migrasinya belum diterapkan tidak
 * membalas `column users.avatar_changed_at does not exist` — dulu galat mentah itu sampai ke layar
 * Edit Profil. Semua pernyataan idempotent.
 */
const SKEMA_JEDA_PROFIL = `
SELECT pg_advisory_xact_lock(20261212);
ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS name_changed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS avatar_changed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS background_changed_at TIMESTAMPTZ;
NOTIFY pgrst, 'reload schema';
`;

/** Kolom & indeks nama tag (@username). Idempotent; dipanggil sebelum handle dipakai. */
const SKEMA_HANDLE = `
SELECT pg_advisory_xact_lock(20270208);
ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS handle TEXT,
  ADD COLUMN IF NOT EXISTS handle_changed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS bio TEXT NOT NULL DEFAULT '';
CREATE UNIQUE INDEX IF NOT EXISTS users_handle_lower_idx
  ON public.users (lower(handle)) WHERE handle IS NOT NULL;
NOTIFY pgrst, 'reload schema';
`;

let skemaHandleSiap: Promise<void> | null = null;

function siapkanSkemaHandle(): Promise<void> {
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) return Promise.resolve();
  skemaHandleSiap ??= (async () => {
    const db = postgres(dbUrl, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_HANDLE);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaHandleSiap = null;
    throw e;
  });
  return skemaHandleSiap;
}

let skemaJedaProfilSiap: Promise<void> | null = null;

function siapkanSkemaJedaProfil(): Promise<void> {
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) return Promise.resolve();
  skemaJedaProfilSiap ??= (async () => {
    const db = postgres(dbUrl, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_JEDA_PROFIL);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaJedaProfilSiap = null;
    throw e;
  });
  return skemaJedaProfilSiap;
}

/* ------------------------------------------------------------------ skema suka komentar ---- */
const SKEMA_SUKA = `
SELECT pg_advisory_xact_lock(20261211);
CREATE TABLE IF NOT EXISTS public.comment_likes (
  comment_id   text NOT NULL,
  user_id      text NOT NULL,
  episode_slug text NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (comment_id, user_id)
);
CREATE INDEX IF NOT EXISTS comment_likes_episode_idx ON public.comment_likes (episode_slug);
ALTER TABLE public.comment_likes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.comment_likes FROM anon, authenticated;
CREATE TABLE IF NOT EXISTS public.episode_reactions (
  episode_slug text NOT NULL,
  user_id      text NOT NULL,
  value        text NOT NULL CHECK (value IN ('like', 'dislike')),
  created_at   timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (episode_slug, user_id)
);
ALTER TABLE public.episode_reactions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.episode_reactions FROM anon, authenticated;
NOTIFY pgrst, 'reload schema';
`;

let skemaSukaSiap: Promise<void> | null = null;

function siapkanSkemaSuka(): Promise<void> {
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) return Promise.resolve();
  skemaSukaSiap ??= (async () => {
    const db = postgres(dbUrl, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_SUKA);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaSukaSiap = null;
    throw e;
  });
  return skemaSukaSiap;
}

/* ============================================================== PREMIUM (5k / bulan) ==== */
/**
 * **Premium Kyora** — mulai Rp5.000 (1 minggu) sampai Rp65.000 (1 tahun), dibayar manual lewat QRIS lalu di-approve Developer
 * utama. Pemegang premium diberi tag `PREMIUM` di kolom `tag`, jadi pita & centangnya otomatis
 * terbaca di semua layar (chat, komentar, leaderboard) tanpa mengubah query lain. Gaya pita &
 * warna centang disimpan di `admin_tag_style` seperti moderator, tapi TANPA akses panel admin.
 */
const HARGA_PREMIUM = 5000; // paket termurah (1 Minggu = 7 hari)
const DURASI_PREMIUM_MS = 30 * 24 * 3600 * 1000;
const TAG_PREMIUM = "PREMIUM";
type PaketPremium = {
  id: string;
  name: string;
  price: number;
  duration_days: number;
  duration_label: string;
  /** Diisi `paketPremiumAktif`: harga normal (sebelum diskon), persen diskon, dan bonus Kyrstal yang berlaku. */
  normal_price?: number;
  discount_percent?: number;
  /** Akhir diskon (ms epoch); 0 = tanpa batas waktu atau tidak ada diskon. */
  discount_until?: number;
  bonus_kyrstal?: number;
};
/**
 * Daftar paket Premium diselaraskan dengan halaman Premium Wibuku (premium.wibuku.app):
 * durasi 30/90/180/360/1800/3600/7200/10800 hari dan harga yang tertera di halaman itu.
 * Harga di Kyora tetap dalam Rupiah; pembayaran memakai QRIS dinamis per nominal.
 */
const PREMIUM_PACKAGES: readonly PaketPremium[] = [
  { id: "1w", name: "1 Minggu", price: 5000, duration_days: 7, duration_label: "7 hari" },
  { id: "1m", name: "1 Bulan", price: 10000, duration_days: 30, duration_label: "30 hari" },
  { id: "2m", name: "2 Bulan", price: 16000, duration_days: 60, duration_label: "60 hari" },
  { id: "4m", name: "4 Bulan", price: 30000, duration_days: 120, duration_label: "120 hari" },
  { id: "6m", name: "6 Bulan", price: 45000, duration_days: 180, duration_label: "180 hari" },
  { id: "1y", name: "1 Tahun", price: 65000, duration_days: 365, duration_label: "365 hari" },
];
/** Paket lama (gaya Wibuku) tetap dikenali supaya APK versi sebelumnya tidak langsung gagal saat checkout. */
const PREMIUM_PACKAGES_LAMA: readonly PaketPremium[] = [
  { id: "3m", name: "3 Bulan", price: 30000, duration_days: 90, duration_label: "90 hari" },
  { id: "12m", name: "12 Bulan", price: 99000, duration_days: 360, duration_label: "360 hari" },
  { id: "60m", name: "60 Bulan", price: 475000, duration_days: 1800, duration_label: "1800 hari" },
  { id: "120m", name: "120 Bulan", price: 900000, duration_days: 3600, duration_label: "3600 hari" },
  { id: "240m", name: "240 Bulan", price: 1700000, duration_days: 7200, duration_label: "7200 hari" },
  { id: "360m", name: "360 Bulan", price: 2600000, duration_days: 10800, duration_label: "10800 hari" },
];
/**
 * Harga diskon & bonus Kyrstal per paket yang diatur Developer Utama (Panel Transaksi → Kelola), disimpan di
 * `app_settings.premium_pricing` = `{ packages: { "1m": { base_price, price, until, bonus_kyrstal } } }`. Semua kunci
 * opsional: tanpa `base_price` berlaku harga bawaan, tanpa `price` tidak ada diskon, tanpa `until` diskon tanpa
 * batas waktu, tanpa `bonus_kyrstal` berlaku bonus bawaan ([BONUS_KYRSTAL_PREMIUM]).
 * Diskon hanya boleh MENURUNKAN harga (1.000 sampai di bawah harga normal).
 */
type AturanPaket = {
  /** Harga normal pengganti (tanpa diskon). Kosong = harga bawaan di [PREMIUM_PACKAGES]. */
  base_price?: number;
  /** Harga diskon; berlaku sampai [until]. Selalu di bawah harga normal. */
  price?: number;
  /** Akhir diskon (ms epoch). Kosong = tanpa batas waktu. Diskon yang sudah lewat otomatis tidak berlaku. */
  until?: number;
  bonus_kyrstal?: number;
};
const HARGA_MIN_PAKET = 1000;
const HARGA_MAKS_PAKET = 50_000_000;
const BONUS_MAKS_PAKET = 100_000_000;
const MAKS_PAKET_TAMBAHAN = 12;
let cacheAturanPaket: { at: number; nilai: Record<string, AturanPaket>; custom: PaketPremium[] } | null = null;
/**
 * Baca `app_settings.premium_pricing` (dengan cache 15 detik): paket TAMBAHAN buatan Developer (`custom`,
 * `{ id, name, duration_days, price, bonus_kyrstal? }`) dan aturan harga/diskon/bonus per paket (`packages`).
 */
async function muatPricing(): Promise<{ nilai: Record<string, AturanPaket>; custom: PaketPremium[] }> {
  if (cacheAturanPaket && Date.now() - cacheAturanPaket.at < 15_000) return cacheAturanPaket;
  const nilai: Record<string, AturanPaket> = {};
  const custom: PaketPremium[] = [];
  try {
    const r = await rows("app_settings?select=value&key=eq.premium_pricing&limit=1");
    // deno-lint-ignore no-explicit-any
    const v = (r[0] as any)?.value ?? {};
    if (Array.isArray(v.custom)) {
      for (const c of v.custom.slice(0, MAKS_PAKET_TAMBAHAN)) {
        const id = String(c?.id ?? "").trim().toLowerCase();
        const name = String(c?.name ?? "").trim().slice(0, 30);
        const hari = angkaKisaran(c?.duration_days, -1, 1, 3650);
        const harga = angkaKisaran(c?.price, -1, HARGA_MIN_PAKET, HARGA_MAKS_PAKET);
        if (!/^[a-z0-9]{2,16}$/.test(id) || !name || hari < 0 || harga < 0) continue;
        if (PREMIUM_PACKAGES.some((x) => x.id === id) || PREMIUM_PACKAGES_LAMA.some((x) => x.id === id)) continue;
        if (custom.some((x) => x.id === id)) continue;
        const bonus = angkaKisaran(c?.bonus_kyrstal, -1, 0, BONUS_MAKS_PAKET);
        custom.push({
          id, name, price: harga, duration_days: hari, duration_label: `${hari} hari`,
          ...(bonus >= 0 ? { bonus_kyrstal: bonus } : {}),
        });
      }
    }
    const daftar = v.packages;
    if (daftar && typeof daftar === "object") {
      for (const dasar of [...PREMIUM_PACKAGES, ...custom]) {
        const o = daftar[dasar.id];
        if (!o || typeof o !== "object") continue;
        const a: AturanPaket = {};
        const basis = angkaKisaran(o.base_price, -1, HARGA_MIN_PAKET, HARGA_MAKS_PAKET);
        if (basis > 0 && basis !== dasar.price) a.base_price = basis;
        const hargaNormal = a.base_price ?? dasar.price;
        const diskon = angkaKisaran(o.price, -1, HARGA_MIN_PAKET, hargaNormal - 1);
        if (diskon > 0) {
          a.price = diskon;
          const u = Math.floor(Number(o.until));
          if (Number.isFinite(u) && u > 0) a.until = u;
        }
        const bonus = angkaKisaran(o.bonus_kyrstal, -1, 0, BONUS_MAKS_PAKET);
        if (bonus >= 0) a.bonus_kyrstal = bonus;
        if (Object.keys(a).length) nilai[dasar.id] = a;
      }
    }
  } catch (e) {
    console.warn("[kyora] premium_pricing tidak terbaca, memakai harga normal:", (e as Error).message);
  }
  cacheAturanPaket = { at: Date.now(), nilai, custom };
  return cacheAturanPaket;
}
async function aturanPaket(): Promise<Record<string, AturanPaket>> {
  return (await muatPricing()).nilai;
}
/** Semua paket dasar: bawaan + tambahan buatan Developer (tanpa diskon). */
async function paketDasar(): Promise<PaketPremium[]> {
  return [...PREMIUM_PACKAGES, ...(await muatPricing()).custom];
}
/**
 * Paket yang dijual SEKARANG: harga normal (bisa diubah Developer), diskon yang masih berlaku (dengan batas
 * waktu), persen diskon, akhir diskon, dan bonus Kyrstal. Diskon yang sudah lewat waktunya tidak berlaku lagi.
 * Paket tambahan ikut, diurutkan menurut lama paket.
 */
async function paketPremiumAktif(): Promise<PaketPremium[]> {
  const a = await aturanPaket();
  const sekarang = Date.now();
  const hasil = (await paketDasar()).map((p) => {
    const o = a[p.id];
    const normal = o?.base_price ?? p.price;
    const diskonAktif = o?.price !== undefined && (!o.until || o.until > sekarang);
    const price = diskonAktif ? o!.price! : normal;
    return {
      ...p,
      price,
      normal_price: normal,
      discount_percent: price < normal ? Math.round((1 - price / normal) * 100) : 0,
      discount_until: diskonAktif ? (o!.until ?? 0) : 0,
      bonus_kyrstal: o?.bonus_kyrstal ?? p.bonus_kyrstal ?? bonusKyrstalPremium(p.duration_days),
    };
  });
  return hasil.sort((x, y) => x.duration_days - y.duration_days || x.price - y.price);
}
async function cariPaketPremium(id: string): Promise<PaketPremium | null> {
  const k = id.trim().toLowerCase();
  if (!k) return null;
  return (await paketPremiumAktif()).find((p) => p.id === k) ?? PREMIUM_PACKAGES_LAMA.find((p) => p.id === k) ?? null;
}
/**
 * Bonus Kyrstal pembelian Premium yang berlaku sekarang: untuk paket [idPaket] bila dikenal, kalau tidak untuk
 * paket berdurasi [hari]. Urutan: pengaturan Panel → bonus bawaan paket tambahan → tabel bonus menurut lama.
 */
async function bonusKyrstalPremiumKini(hari: number, idPaket = ""): Promise<number> {
  const semua = await paketDasar().catch(() => [...PREMIUM_PACKAGES]);
  const dasar = (idPaket ? semua.find((p) => p.id === idPaket) : undefined) ?? semua.find((p) => p.duration_days === hari);
  const o = dasar ? (await aturanPaket().catch(() => ({} as Record<string, AturanPaket>)))[dasar.id] : undefined;
  return o?.bonus_kyrstal ?? dasar?.bonus_kyrstal ?? bonusKyrstalPremium(hari);
}
/**
 * QRIS pembayaran. Developer Utama mengisi QRIS-nya sendiri lewat Panel Transaksi (disimpan di
 * `app_settings.premium_qris`). Dari QRIS itu server membuat QRIS DINAMIS per paket: kode
 * statis diubah ke dinamis (tag 01 = 12), nominal paket ditanam di tag 54, lalu CRC dihitung ulang.
 * Bila belum pernah diatur, dipakai QRIS bawaan di bawah.
 */
const QRIS_BAWAAN =
  "00020101021226570011ID.DANA.WWW011893600915002409595702090240959570303UMI51440014ID.CO.QRIS.WWW0215ID10265865494990303UMI520489995303360540450005802ID5906Gxyenn6015Kab. Pandeglang610542279621960150011ID.DANA.WWW63043B86";

/**
 * CRC16-CCITT (0x1021) untuk QRIS. Dihitung atas **byte UTF-8**, bukan karakter JavaScript:
 * QRIS menyatakan panjang tiap tag dalam byte, jadi nama merchant berhuruf non-ASCII (é, ñ, dsb.)
 * akan menghasilkan CRC dan panjang tag yang salah bila dihitung per karakter.
 */
function crc16Qris(teks: string): string {
  const bytes = new TextEncoder().encode(teks);
  let crc = 0xffff;
  for (let i = 0; i < bytes.length; i++) {
    crc ^= bytes[i] << 8;
    for (let b = 0; b < 8; b++) crc = (crc & 0x8000) ? ((crc << 1) ^ 0x1021) & 0xffff : (crc << 1) & 0xffff;
  }
  return crc.toString(16).toUpperCase().padStart(4, "0");
}

/**
 * Pecah string EMV QR menjadi daftar [tag, nilai]; `null` bila formatnya rusak.
 * Panjang tag dibaca sebagai jumlah **byte** (sesuai spec EMV QR), bukan jumlah karakter.
 */
function uraiTlvQris(teks: string): Array<[string, string]> | null {
  const bytes = new TextEncoder().encode(teks);
  const dekoder = new TextDecoder();
  const out: Array<[string, string]> = [];
  let i = 0;
  while (i < bytes.length) {
    if (i + 4 > bytes.length) return null;
    const tag = dekoder.decode(bytes.subarray(i, i + 2));
    const panjangTeks = dekoder.decode(bytes.subarray(i + 2, i + 4));
    if (!/^\d{2}$/.test(tag) || !/^\d{2}$/.test(panjangTeks)) return null;
    const panjang = Number(panjangTeks);
    const mulai = i + 4;
    const akhir = mulai + panjang;
    if (akhir > bytes.length) return null;
    out.push([tag, dekoder.decode(bytes.subarray(mulai, akhir))]);
    i = akhir;
  }
  return out;
}

/** Periksa QRIS dari Developer. Mengembalikan nama merchant bila sah, atau pesan galat. */
function periksaQris(mentah: string): { ok: true; merchant: string; kota: string } | { ok: false; galat: string } {
  const teks = mentah.trim();
  if (!teks.startsWith("000201")) return { ok: false, galat: "Bukan kode QRIS (harus diawali 000201)" };
  const tlv = uraiTlvQris(teks);
  if (!tlv) return { ok: false, galat: "Format QRIS rusak" };
  if (teks.length < 8 || teks.slice(-8, -4) !== "6304") return { ok: false, galat: "QRIS tidak berakhir dengan CRC" };
  if (crc16Qris(teks.slice(0, -4)) !== teks.slice(-4).toUpperCase()) return { ok: false, galat: "CRC QRIS tidak cocok — salin ulang kodenya" };
  const merchant = tlv.find(([t]) => t === "59")?.[1] ?? "";
  if (!merchant) return { ok: false, galat: "QRIS tidak memuat nama merchant" };
  return { ok: true, merchant, kota: tlv.find(([t]) => t === "60")?.[1] ?? "" };
}

/**
 * Ubah QRIS (statis atau dinamis) menjadi QRIS dinamis dengan nominal tertentu.
 *
 * Semua panjang tag dihitung ulang dalam byte, jadi tag 54 (nominal), 55–57 (petunjuk tip),
 * dan 58 (kode negara) tetap sah walau panjang nilainya berubah. Tag nominal lama dibuang lebih
 * dulu supaya tidak ada sisa nominal dari QRIS sebelumnya. Petunjuk tip (55/56/57) juga dibuang:
 * nominal sudah pasti, dan kalau pembeli menambah tip, uang yang masuk tidak lagi sama dengan
 * nominal transaksi sehingga pencocokan otomatis akan menolaknya.
 */
function qrisDenganNominal(dasar: string, nominal: number): string {
  const tlv = uraiTlvQris(dasar.trim());
  if (!tlv) throw new Error("QRIS dasar rusak");
  const jumlah = String(Math.max(1, Math.floor(nominal)));
  const dibuang = new Set(["54", "55", "56", "57", "63"]);
  const bersih = tlv
    .filter(([t]) => !dibuang.has(t))
    .map(([t, v]): [string, string] => (t === "01" ? [t, "12"] : [t, v]));
  const posisi = bersih.findIndex(([t]) => t === "53");
  const sisip = posisi >= 0 ? posisi + 1 : bersih.findIndex(([t]) => Number(t) > 54);
  bersih.splice(sisip < 0 ? bersih.length : sisip, 0, ["54", jumlah]);
  const badan = bersih.map(([t, v]) => {
    const panjang = new TextEncoder().encode(v).length;
    if (panjang > 99) throw new Error(`Nilai tag ${t} QRIS terlalu panjang (${panjang} byte, maksimal 99)`);
    return `${t}${String(panjang).padStart(2, "0")}${v}`;
  }).join("") + "6304";
  return badan + crc16Qris(badan);
}

/** QRIS dasar yang berlaku: setelan Developer, atau bawaan bila belum diatur. */
async function qrisDasarAktif(): Promise<string> {
  try {
    const f = await rows("app_settings?select=value&key=eq.premium_qris&limit=1");
    // deno-lint-ignore no-explicit-any
    const isi = String((f[0] as any)?.value?.payload ?? "").trim();
    if (isi && periksaQris(isi).ok) return isi;
  } catch {
    // Jatuh ke QRIS bawaan.
  }
  return QRIS_BAWAAN;
}
const qrisPaket = async (nominal: number): Promise<string> => qrisDenganNominal(await qrisDasarAktif(), nominal);

/** Mode pembayaran pilihan Developer Utama: "midtrans" (otomatis) atau "manual" (QRIS DANA + bukti). */
async function modeBayar(): Promise<"midtrans" | "manual"> {
  const f = await rows("app_settings?select=value&key=eq.premium_mode&limit=1");
  // deno-lint-ignore no-explicit-any
  return (f[0] as any)?.value?.mode === "manual" ? "manual" : "midtrans";
}

const SKEMA_PREMIUM = `
SELECT pg_advisory_xact_lock(20261211);
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_until TIMESTAMPTZ;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_started_at TIMESTAMPTZ;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_package TEXT NOT NULL DEFAULT '';
-- Sumber perolehan Premium per peristiwa (beli/gift/claim/panel/refund) + status Premium
-- SEBELUM peristiwa itu. Popup Unlock Premium di aplikasi membaca catatan ini (GET /premium
-- -> events) supaya keputusannya benar lintas perangkat: klaim di perangkat lain tidak
-- dirayakan di sini, gift ke yang belum Premium dirayakan, gift ke yang sudah Premium tidak.
CREATE TABLE IF NOT EXISTS public.premium_events (
  id             TEXT PRIMARY KEY,
  user_id        TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  source         TEXT NOT NULL CHECK (source IN ('beli', 'gift', 'claim', 'panel', 'refund')),
  premium_before BOOLEAN NOT NULL DEFAULT false,
  premium_until  TIMESTAMPTZ,
  package_name   TEXT NOT NULL DEFAULT '',
  duration_days  INTEGER NOT NULL DEFAULT 0,
  from_id        TEXT NOT NULL DEFAULT '',
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS premium_events_user_idx
  ON public.premium_events (user_id, created_at DESC);
ALTER TABLE public.premium_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.premium_events;
REVOKE ALL ON public.premium_events FROM anon, authenticated;
NOTIFY pgrst, 'reload schema';
`;

/** Sumber perolehan Premium yang dicatat di `premium_events`. */
type SumberEventPremium = "beli" | "gift" | "claim" | "panel" | "refund";

/**
 * Catatan satu perolehan Premium. `id` deterministik per peristiwa (`beli:<id transaksi>`,
 * `gift:<id gift>`, `claim:<id gift>:<user>`, …) supaya pencatatan ulang tidak menggandakan
 * dan kunci dedup popup di aplikasi sama dengan kunci lama (`beli:…` / `gift:…`).
 */
interface EventPremium {
  id: string;
  sumber: SumberEventPremium;
  dariId?: string;
  paket?: string;
  hari?: number;
}

/** Tulis event Premium di transaksi yang sama dengan penambahan masa aktifnya. */
async function catatEventPremium(
  // deno-lint-ignore no-explicit-any
  tx: any,
  userId: string,
  event: EventPremium,
  premiumSebelum: boolean,
  premiumUntil: string | null,
): Promise<void> {
  await tx`
    INSERT INTO public.premium_events
      (id, user_id, source, premium_before, premium_until, package_name, duration_days, from_id)
    VALUES (${event.id}, ${userId}, ${event.sumber}, ${premiumSebelum},
            ${premiumUntil}::timestamptz, ${event.paket ?? ""},
            ${Math.max(0, Math.floor(event.hari ?? 0))}, ${event.dariId ?? ""})
    ON CONFLICT (id) DO NOTHING`;
}

let skemaPremiumSiap: Promise<void> | null = null;
function siapkanSkemaPremium(): Promise<void> {
  skemaPremiumSiap ??= (async () => {
    await sqldWajib().sql([]); // tabel transaksi Premium ada di sqld
    const db = postgres(Deno.env.get("KYORA_DB_URL")!, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_PREMIUM);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaPremiumSiap = null;
    throw e;
  });
  return skemaPremiumSiap;
}

/**
 * Approve/tolak. Status pengajuan ada di sqld: satu pernyataan bersyarat (`status = 'pending'`)
 * memastikan tiap pengajuan diputuskan satu kali. Approve menambah durasi di atas sisa masa aktif
 * di Postgres; bila itu gagal, pengajuan dikembalikan ke pending.
 */
async function putuskanPremium(
  id: string,
  setuju: boolean,
  alasan: string,
  olehSub: string,
): Promise<"ok" | "sudah" | "tidak-ada"> {
  const t = sqldWajib();
  const [[r]] = await t.sql([{
    sql: `UPDATE premium_requests
             SET status = ?, rejection_reason = ?, decided_by = ?, decided_at = ?
           WHERE id = ? AND status = 'pending'
       RETURNING user_id, duration_days, package_name, package_id`,
    args: [setuju ? "approved" : "rejected", setuju ? "" : alasan, olehSub, new Date().toISOString(), id],
  }]);
  if (!r) {
    const [ada] = await t.sql([{ sql: "SELECT 1 AS ada FROM premium_requests WHERE id = ?", args: [id] }]);
    return ada.length ? "sudah" : "tidak-ada";
  }
  if (!setuju) return "ok";
  await siapkanSkemaPremium();
  const hari = Math.max(1, Number(r.duration_days) || 30);
  try {
    // Tag peran yang sudah ada (mis. MODERATOR) tidak ditimpa.
    const diubah = await dbGift(async (tx) => {
      const [sebelum] = await tx`
        SELECT premium_until FROM public.users WHERE id::text = ${r.user_id} FOR UPDATE`;
      if (!sebelum) return [];
      const hasil = await tx`
        UPDATE public.users
           SET premium_started_at = CASE
                 WHEN premium_until > now() AND premium_started_at IS NOT NULL THEN premium_started_at
                 ELSE now() END,
               premium_until = GREATEST(COALESCE(premium_until, now()), now())
                 + make_interval(hours => ${hari * 24}),
               premium_package = ${r.package_name || "1 Bulan"},
               tag = CASE WHEN COALESCE(role, '') = 'admin' OR COALESCE(is_developer, false) = true
                               OR lower(btrim(COALESCE(tag, ''))) IN ('developer', 'moderator', 'admin')
                          THEN tag ELSE 'PREMIUM' END,
               admin_tag_style = CASE
                 WHEN NOT (COALESCE(role, '') = 'admin' OR COALESCE(is_developer, false) = true
                           OR lower(btrim(COALESCE(tag, ''))) IN ('developer', 'moderator', 'admin'))
                      AND btrim(COALESCE(admin_tag_style, '')) = ''
                 THEN 'amber.kapsul.none' ELSE admin_tag_style END
         WHERE id::text = ${r.user_id}
         RETURNING id, premium_until`;
      // Catat sumbernya (beli) di transaksi yang sama untuk popup Unlock Premium.
      if (hasil.length) {
        await catatEventPremium(
          tx,
          String(r.user_id),
          { id: `beli:${id}`, sumber: "beli", paket: String(r.package_name || "1 Bulan"), hari },
          !!sebelum.premium_until && ms(String(sebelum.premium_until)) > Date.now(),
          hasil[0].premium_until ? new Date(hasil[0].premium_until).toISOString() : null,
        );
      }
      return hasil;
    });
    if (!diubah.length) throw new Error("Akun pembeli tidak ditemukan");
    // Bonus Kyrstal pembelian Premium (gagal tidak membatalkan aktivasi).
    await beriBonusPremium(id, String(r.user_id), await bonusKyrstalPremiumKini(hari, String(r.package_id ?? "")), "beli").catch((e) =>
      console.error("[kyora] Kyrstal Premium gagal:", (e as Error).message)
    );
  } catch (err) {
    await t.sql([{
      sql: `UPDATE premium_requests
               SET status = 'pending', rejection_reason = '', decided_by = '', decided_at = NULL
             WHERE id = ?`,
      args: [id],
    }]).catch(() => {});
    throw err;
  }
  return "ok";
}

/** Lepas tag & gaya PREMIUM yang masa aktifnya sudah habis (paling sering 1× per 5 menit). */
let sapuPremiumTerakhir = 0;
async function sapuPremiumKedaluwarsa(paksa = false): Promise<void> {
  if (!paksa && Date.now() - sapuPremiumTerakhir < 5 * 60 * 1000) return;
  sapuPremiumTerakhir = Date.now();
  await siapkanSkemaPremium();
  const kini = enc(new Date().toISOString());
  await rows(
    `users?tag=eq.${TAG_PREMIUM}&premium_until=lt.${kini}`,
    { method: "PATCH", headers: REPR, body: JSON.stringify({ tag: "", admin_tag_style: "" }) },
  ).catch(() => {});
  // Perbaiki akun yang sudah aktif tapi belum mendapat badge/centang (tag masih kosong).
  await rows(
    `users?premium_until=gt.${kini}&tag=eq.&role=neq.admin&is_developer=not.is.true`,
    { method: "PATCH", headers: REPR, body: JSON.stringify({ tag: TAG_PREMIUM, admin_tag_style: "amber.kapsul.none" }) },
  ).catch(() => {});
  await hapusBackgroundTanpaHak(kini);
}

/**
 * Background profil adalah fitur Premium: hapus (bukan sekadar sembunyikan) background milik
 * akun yang sudah tidak berhak — Premium habis, atau bekas dari sebelum aturan ini berlaku.
 * Penghapusan TIDAK menunggu jeda ganti 24 jam dan tidak memulai jeda baru.
 */
async function hapusBackgroundTanpaHak(kini: string): Promise<void> {
  // deno-lint-ignore no-explicit-any
  const kandidat = await rows<any>(
    `users?select=id,email,role,is_developer,premium_until,background_url&background_url=neq.&` +
      `or=(premium_until.is.null,premium_until.lt.${kini})&limit=500`,
  ).catch(() => []);
  // deno-lint-ignore no-explicit-any
  const tanpaHak = kandidat.filter((r: any) => !bolehTampilBackground(r));
  // deno-lint-ignore no-explicit-any
  const ids = tanpaHak.map((r: any) => String(r.id));
  if (!ids.length) return;
  await rows(`users?id=in.(${ids.map(enc).join(",")})`, {
    method: "PATCH",
    headers: REPR,
    body: JSON.stringify({
      background_url: "",
      background_blur: false,
      background_type: "image",
      background_scale: 1,
      background_shift_x: 0,
      background_shift_y: 0,
    }),
  }).catch(() => {});
  // deno-lint-ignore no-explicit-any
  const urlBgLama = tanpaHak.map((r: any) => String(r.background_url ?? "")).filter(Boolean);
  if (urlBgLama.length) {
    void hapusMediaAman(urlBgLama, { hanyaJenis: ["background", "lain"] });
  }
}

/* ───────────────────────── Gift & giveaway Premium ───────────────────────── */

/**
 * Potongan giveaway/gift: 0,5 hari untuk tiap 1 hari Premium yang dibagikan, dibulatkan ke
 * atas ke hari penuh (tidak ada hitungan jam). Potongan diambil dari sisa Premium pemberi,
 * di luar hari yang dikirim; penerima mendapat hari penuh.
 * Contoh: bagikan 20 hari → potongan 10 hari → saldo pemberi berkurang 30 hari.
 *         bagikan 3 hari  → potongan 1,5 → 2 hari → saldo pemberi berkurang 5 hari.
 */
const POTONGAN_GIFT_PER_HARI = 0.5;
const MENIT_PER_HARI = 1440;
/** Potongan (hari penuh) untuk [totalHari] hari yang dibagikan. */
const potonganGiftHari = (totalHari: number): number => Math.ceil(totalHari * POTONGAN_GIFT_PER_HARI);
const GIFT_MAKS_HARI = 30;
const GIFT_MAKS_ORANG = 100;
/** Gift pribadi tidak dibatasi; angka ini hanya pagar teknis supaya hitungan menit tidak meluap. */
const GIFT_PRIBADI_MAKS_TEKNIS = 36_500;
/** Giveaway yang tidak habis diklaim berakhir setelah ini; sisanya kembali ke pemberi. */
const GIFT_BERLAKU_HARI = 7;
/**
 * Batas KLAIM giveaway: hari Premium yang boleh diklaim satu akun per jendela klaim. Hanya klaim
 * giveaway yang dihitung; gift pribadi tidak ikut.
 */
const GIFT_BATAS_KLAIM_HARI = 30;
/** Jam reset bawaan (WIB) bila `reset_jam` belum diatur di Panel. */
const GIFT_JAM_RESET_BAWAAN = 6;
/** Panjang jendela bawaan (hari) bila kunci jendela kosong. */
const GIFT_JENDELA_BAWAAN = 7;
/** Panjang jendela maksimum yang masuk akal (hari). */
const GIFT_JENDELA_MAKS = 30;
/** Bawaan batas sisa Premium untuk klaim bila Panel dan env kosong (lihat `docs/VPS.md`). */
const PREMIUM_MAKS_HARI_BAWAAN = 30;
/**
 * Baca angka dari env VPS. Kosong / bukan angka / di luar rentang → `bawaan`, jadi env yang
 * salah tulis tidak pernah membuat server gagal jalan.
 */
function angkaEnv(nama: string, bawaan: number, min: number, maks: number): number {
  const teks = (Deno.env.get(nama) ?? "").trim();
  if (!teks) return bawaan;
  const n = Math.floor(Number(teks));
  return Number.isFinite(n) && n >= min && n <= maks ? n : bawaan;
}
/**
 * Nilai env VPS (lapis kedua). Urutan prioritas: `app_settings.gift_limits` (Panel) → env →
 * bawaan di kode. Karena itu env hanya dibaca sekali saat server menyala.
 */
const ENV_GIFT = {
  resetJam: angkaEnv("KYORA_JAM_RESET", GIFT_JAM_RESET_BAWAAN, 0, 23),
  jendelaGiftHari: angkaEnv("KYORA_GIFT_JENDELA_HARI", GIFT_JENDELA_BAWAAN, 1, GIFT_JENDELA_MAKS),
  klaimHari: angkaEnv("KYORA_KLAIM_HARI", GIFT_BATAS_KLAIM_HARI, 1, 365),
  premiumMaksHari: angkaEnv("KYORA_PREMIUM_MAKS_HARI", PREMIUM_MAKS_HARI_BAWAAN, 0, 3650),
};
/**
 * Batas KLAIM yang bisa diatur dari Panel (menu Premium & Gift → Limit & Reset), disimpan di
 * `app_settings.gift_limits`. Semua kunci opsional. Pengiriman tidak punya kuota: gift pribadi bebas
 * hari & jumlah kirim, giveaway maks [GIFT_MAKS_HARI] hari per orang dan bebas jumlah kirim.
 *  • `jendela_gift_hari` — panjang jendela klaim, 1–30 hari. Bawaan 7.
 *  • `klaim_hari`        — maks hari yang boleh diklaim satu akun per jendela. Bawaan 30.
 *  • `premium_maks_hari` — klaim ditutup bila sisa Premium pengklaim ≥ angka ini (HARI).
 *                          0 = nonaktif. Bawaan 30. Klaim hanya mengisi sampai angka ini.
 *  • `reset_jam`         — jam reset jendela klaim, 0–23 WIB (UTC+7). Bawaan 6.
 */
interface BatasGift {
  klaimHari: number;
  premiumMaksHari: number;
  resetJam: number;
  jendelaKlaimHari: number;
}
let cacheBatasGift: { at: number; nilai: BatasGift } | null = null;
/**
 * Angka setelan yang aman: bukan angka / di luar `min`–`maks` jatuh ke `bawaan` (tidak pernah crash).
 * Untuk limit jumlah, 0 TIDAK dianggap "tanpa batas" karena itu akan membuka penyalahgunaan —
 * nilai 0 dianggap tidak sah dan memakai bawaan.
 */
function angkaBatas(v: unknown, bawaan: number, maks: number): number {
  // Hanya angka / teks angka yang diterima; null, boolean, objek, dan teks kosong → bawaan.
  if (typeof v !== "number" && typeof v !== "string") return bawaan;
  if (typeof v === "string" && v.trim() === "") return bawaan;
  const n = Math.floor(Number(v));
  return Number.isFinite(n) && n >= 1 ? Math.min(n, maks) : bawaan;
}
/** Sama seperti `angkaBatas`, tetapi rentangnya tegas: di luar `min`–`maks` → `bawaan`. */
function angkaKisaran(v: unknown, bawaan: number, min: number, maks: number): number {
  if (typeof v !== "number" && typeof v !== "string") return bawaan;
  if (typeof v === "string" && v.trim() === "") return bawaan;
  const n = Math.floor(Number(v));
  return Number.isFinite(n) && n >= min && n <= maks ? n : bawaan;
}
async function batasGift(): Promise<BatasGift> {
  if (cacheBatasGift && Date.now() - cacheBatasGift.at < 15_000) return cacheBatasGift.nilai;
  let v: Record<string, unknown> = {};
  try {
    const r = await rows("app_settings?select=value&key=eq.gift_limits&limit=1");
    v = (r[0]?.value && typeof r[0].value === "object" ? r[0].value : {}) as Record<string, unknown>;
  } catch (e) {
    console.warn("[kyora] gift_limits tidak terbaca, memakai bawaan:", (e as Error).message);
  }
  const nilai: BatasGift = {
    klaimHari: angkaBatas(v.klaim_hari, ENV_GIFT.klaimHari, 365),
    // 0 sah dan berarti "tanpa batas sisa Premium".
    premiumMaksHari: angkaKisaran(v.premium_maks_hari, ENV_GIFT.premiumMaksHari, 0, 3650),
    resetJam: angkaKisaran(v.reset_jam, ENV_GIFT.resetJam, 0, 23),
    jendelaKlaimHari: angkaKisaran(
      v.jendela_gift_hari,
      ENV_GIFT.jendelaGiftHari,
      1,
      GIFT_JENDELA_MAKS,
    ),
  };
  cacheBatasGift = { at: Date.now(), nilai };
  return nilai;
}
const HARI_MS = 86_400_000;
/**
 * Awal blok jendela `jendelaHari` hari yang sedang berjalan, dengan jam reset `resetJam` WIB
 * (UTC+7). Jangkar blok dihitung dari epoch (bukan dari waktu pemanggilan) supaya jendela tidak
 * bergeser tiap kali fungsi dipanggil. Untuk N=1 hasilnya sama persis dengan perilaku lama.
 */
function awalJendelaGift(jendelaHari: number, resetJam: number, sekarang = Date.now()): string {
  const n = angkaKisaran(jendelaHari, GIFT_JENDELA_BAWAAN, 1, GIFT_JENDELA_MAKS);
  const jam = angkaKisaran(resetJam, GIFT_JAM_RESET_BAWAAN, 0, 23);
  const geser = (7 - jam) * 3_600_000;
  const blok = n * HARI_MS;
  return new Date(Math.floor((sekarang + geser) / blok) * blok - geser).toISOString();
}
/** Awal jendela limit klaim yang sedang berjalan (klaim giveaway + gift langsung). */
function awalJendelaKlaim(batas: BatasGift, sekarang = Date.now()): string {
  return awalJendelaGift(batas.jendelaKlaimHari, batas.resetJam, sekarang);
}
function msSampaiReset(jendelaHari: number, resetJam: number, sekarang = Date.now()): number {
  const mulai = Date.parse(awalJendelaGift(jendelaHari, resetJam, sekarang));
  const blok = angkaKisaran(jendelaHari, GIFT_JENDELA_BAWAAN, 1, GIFT_JENDELA_MAKS) * HARI_MS;
  return Math.max(0, mulai + blok - sekarang);
}
/** Teks reset untuk pesan pengguna: "jam 08.00 WIB" atau "setiap 3 hari pada 08.00 WIB". */
function teksResetGift(batas: BatasGift, jendelaHari: number): string {
  const jam = `${String(batas.resetJam).padStart(2, "0")}.00 WIB`;
  return jendelaHari <= 1 ? `jam ${jam}` : `setiap ${jendelaHari} hari pada ${jam}`;
}
const POLA_GIFT = "#gift ";
/** Apakah nilai `premium_until` (ISO/timestamp) masih di masa depan. Dikirim ke aplikasi sebagai `premium_aktif`. */
function premiumAktifDari(v: unknown): boolean {
  const t = Date.parse(String(v ?? ""));
  return Number.isFinite(t) && t > Date.now();
}

/**
 * Bonus untuk PEMBERI giveaway (komentar & Chat Global) tiap ada yang mengklaim: 1 hari Premium = 2 level
 * (1.000 XP per level) = 2.000 XP, plus 25 Kyrstal per level → 2 level = 50 Kyrstal. Gift pribadi tidak dapat.
 */
const XP_GIFT_PER_HARI = 2000;

/**
 * Hadiah naik level yang bisa diatur dari Panel (menu Setelan → Hadiah level), disimpan di
 * `app_settings.reward_level`. Hanya DUA angka:
 *  • `kyrstal_per_level` — Kyrstal tiap naik 1 level TONTONAN (gift/giveaway punya `kyrstal_per_level_gift`). Bawaan 250.
 *  • `level_per_hari_gift` — level yang didapat PEMBERI tiap 1 hari Premium yang diklaim. Bawaan 2.
 *  • `kyrstal_per_level_gift` — Kyrstal PEMBERI untuk tiap level dari gift/giveaway. Bawaan 25
 *    (2 level = 50 Kyrstal).
 */
const KYRSTAL_PER_LEVEL_GIFT = 25;
interface HadiahLevel {
  kyrstalPerLevel: number;
  levelPerHariGift: number;
  kyrstalPerLevelGift: number;
}
let cacheHadiahLevel: { at: number; nilai: HadiahLevel } | null = null;
async function hadiahLevel(): Promise<HadiahLevel> {
  if (cacheHadiahLevel && Date.now() - cacheHadiahLevel.at < 15_000) return cacheHadiahLevel.nilai;
  let v: Record<string, unknown> = {};
  try {
    const r = await rows("app_settings?select=value&key=eq.reward_level&limit=1");
    v = (r[0]?.value && typeof r[0].value === "object" ? r[0].value : {}) as Record<string, unknown>;
  } catch (e) {
    console.warn("[kyora] reward_level tidak terbaca, memakai bawaan:", (e as Error).message);
  }
  const nilai: HadiahLevel = {
    kyrstalPerLevel: angkaKisaran(v.kyrstal_per_level, KYRSTAL_PER_1000_XP, 0, 100_000),
    levelPerHariGift: angkaKisaran(v.level_per_hari_gift, XP_GIFT_PER_HARI / 1000, 0, 100),
    kyrstalPerLevelGift: angkaKisaran(v.kyrstal_per_level_gift, KYRSTAL_PER_LEVEL_GIFT, 0, 100_000),
  };
  cacheHadiahLevel = { at: Date.now(), nilai };
  return nilai;
}

// deno-lint-ignore no-explicit-any
async function dbGift<T>(kerja: (tx: any) => Promise<T>): Promise<T> {
  const db = postgres(Deno.env.get("KYORA_DB_URL")!, { max: 1, prepare: false });
  try {
    return await db.begin(kerja) as T;
  } finally {
    await db.end();
  }
}

let skemaGiftSiap: Promise<void> | null = null;
function siapkanSkemaGift(): Promise<void> {
  skemaGiftSiap ??= (async () => {
    await siapkanSkemaPremium();
    await sqldWajib().sql([]); // membuat tabel gift di sqld bila belum ada
    // Kolom pesan, timer klaim, dan konteks pengiriman ditambahkan ke tabel yang sudah ada.
    for (const kolom of ["message", "claim_at", "context"]) {
      await sqldWajib().sql([{ sql: `ALTER TABLE premium_gifts ADD COLUMN ${kolom} TEXT` }]).catch((e) => {
        if (!/duplicate column/i.test(String((e as Error).message))) throw e;
      });
    }
  })().catch((e) => {
    skemaGiftSiap = null;
    throw e;
  });
  return skemaGiftSiap;
}

/* ------------------------------------------------------------------ mute pengguna (global) ---- */
let skemaMuteSiap: Promise<void> | null = null;
function siapkanSkemaMute(): Promise<void> {
  if (!sqldKlien) return Promise.resolve();
  skemaMuteSiap ??= (async () => {
    await sqldKlien!.sql([{
      sql: `CREATE TABLE IF NOT EXISTS user_mutes (
        user_id    TEXT PRIMARY KEY,
        email      TEXT NOT NULL DEFAULT '',
        name       TEXT NOT NULL DEFAULT '',
        reason     TEXT NOT NULL DEFAULT '',
        until_ms   INTEGER NOT NULL,
        muted_by   TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )`,
    }]);
  })().catch((e) => {
    skemaMuteSiap = null;
    throw e;
  });
  return skemaMuteSiap;
}

function formatSisaMute(sisaMs: number): string {
  const detik = Math.max(1, Math.ceil(sisaMs / 1000));
  if (detik < 60) return `${detik} detik`;
  const menitTotal = Math.ceil(detik / 60);
  if (menitTotal < 60) return `${menitTotal} menit`;
  const jamTotal = Math.floor(menitTotal / 60);
  const sisaMenit = menitTotal % 60;
  if (jamTotal < 24) return sisaMenit > 0 ? `${jamTotal} jam ${sisaMenit} menit` : `${jamTotal} jam`;
  const hari = Math.floor(jamTotal / 24);
  const sisaJam = jamTotal % 24;
  return sisaJam > 0 ? `${hari} hari ${sisaJam} jam` : `${hari} hari`;
}

interface DataMuteAktif {
  user_id: string;
  email: string;
  name: string;
  reason: string;
  until_ms: number;
  muted_by: string;
  created_at: string;
}

async function statusMutePengguna(userId: string): Promise<DataMuteAktif | null> {
  if (!sqldKlien || !userId) return null;
  await siapkanSkemaMute();
  const [[baris]] = await sqldKlien.sql([{
    sql: "SELECT user_id, email, name, reason, until_ms, muted_by, created_at FROM user_mutes WHERE user_id = ? LIMIT 1",
    args: [userId],
  }]);
  if (!baris) return null;
  const untilMs = Number(baris.until_ms ?? 0);
  if (!Number.isFinite(untilMs) || untilMs <= Date.now()) {
    await sqldKlien.sql([{ sql: "DELETE FROM user_mutes WHERE user_id = ?", args: [userId] }]).catch(() => {});
    return null;
  }
  return {
    user_id: String(baris.user_id ?? userId),
    email: String(baris.email ?? ""),
    name: String(baris.name ?? ""),
    reason: String(baris.reason ?? ""),
    until_ms: untilMs,
    muted_by: String(baris.muted_by ?? ""),
    created_at: String(baris.created_at ?? ""),
  };
}

async function cekMutePengguna(userId: string): Promise<Response | null> {
  const m = await statusMutePengguna(userId).catch(() => null);
  if (!m) return null;
  const sisa = formatSisaMute(m.until_ms - Date.now());
  const alasan = m.reason ? ` Alasan: ${m.reason}` : "";
  return fail(403, `Akunmu sedang di-mute (${sisa} lagi). Kamu tidak bisa berkomentar atau mengirim chat.${alasan}`);
}

/**
 * Tambah masa aktif di atas sisa yang ada; tag peran (admin/moderator/developer) tidak ditimpa.
 * Bila [event] diisi, sumber perolehan + status Premium SEBELUM penambahan dicatat atomik di
 * transaksi yang sama (`premium_events`) untuk keputusan popup Unlock Premium lintas perangkat.
 */
// deno-lint-ignore no-explicit-any
async function tambahJamPremium(tx: any, userId: string, menit: number, event?: EventPremium): Promise<void> {
  const [sebelum] = await tx`
    SELECT premium_until FROM public.users WHERE id::text = ${userId} FOR UPDATE`;
  if (!sebelum) throw new Error("Akun penerima tidak ditemukan");
  const diubah = await tx`
    UPDATE public.users
       SET premium_started_at = CASE
             WHEN premium_until > now() AND premium_started_at IS NOT NULL THEN premium_started_at
             ELSE now() END,
           premium_until = GREATEST(COALESCE(premium_until, now()), now()) + make_interval(mins => ${menit}),
           premium_package = CASE WHEN premium_until > now() AND premium_package <> ''
             THEN premium_package ELSE 'Gift' END,
           tag = CASE WHEN COALESCE(role, '') = 'admin' OR COALESCE(is_developer, false) = true
                           OR lower(btrim(COALESCE(tag, ''))) IN ('developer', 'moderator', 'admin')
                      THEN tag ELSE 'PREMIUM' END,
           admin_tag_style = CASE
             WHEN NOT (COALESCE(role, '') = 'admin' OR COALESCE(is_developer, false) = true
                       OR lower(btrim(COALESCE(tag, ''))) IN ('developer', 'moderator', 'admin'))
                  AND btrim(COALESCE(admin_tag_style, '')) = ''
             THEN 'amber.kapsul.none' ELSE admin_tag_style END
     WHERE id::text = ${userId}
     RETURNING id, premium_until`;
  if (!diubah.length) throw new Error("Akun penerima tidak ditemukan");
  if (event) {
    await catatEventPremium(
      tx,
      userId,
      { ...event, hari: event.hari ?? Math.floor(menit / MENIT_PER_HARI) },
      !!sebelum.premium_until && ms(String(sebelum.premium_until)) > Date.now(),
      diubah[0].premium_until ? new Date(diubah[0].premium_until).toISOString() : null,
    );
  }
}

/**
 * Data gift & giveaway disimpan di sqld (tabel `premium_gifts` dan `premium_gift_claims`), bukan
 * Postgres. Saldo Premium tetap kolom `users.premium_until` di Postgres, jadi dua penyimpanan itu
 * tidak bisa satu transaksi: tiap langkah di sqld memakai pernyataan bersyarat (satu baris, satu
 * kali) dan kegagalan di sisi Postgres dibatalkan dengan langkah balik.
 */
/* ───────────── Pembayaran otomatis DANA Bisnis (notifikasi dari MacroDroid) ───────────── */

const DANA_WEBHOOK_SECRET = (Deno.env.get("DANA_WEBHOOK_SECRET") ?? "").trim();
/** Batas waktu pembayaran dicocokkan otomatis. */
const BAYAR_BERLAKU_MS = 15 * 60 * 1000;
/** Nominal yang sama baru boleh dipakai lagi setelah jeda ini (menahan notifikasi telat/ganda). */
const NOMINAL_DIKUNCI_MS = 60 * 60 * 1000;

/** Buat sesi checkout dengan nominal unik (harga + 1..999). Satu pernyataan, jadi tidak bisa bentrok. */
async function buatCheckoutUnik(userId: string, pkg: PaketPremium) {
  const t = sqldWajib();
  const lama = new Date(Date.now() - 5 * 60 * 1000).toISOString();
  const [ada] = await t.sql([{
    sql: `SELECT id, amount, qris_payload, created_at FROM premium_checkouts
           WHERE user_id = ? AND package_id = ? AND status = 'created' AND created_at >= ?
           ORDER BY created_at DESC LIMIT 1`,
    args: [userId, pkg.id, lama],
  }]);
  if (ada[0]) {
    return {
      id: String(ada[0].id), amount: Number(ada[0].amount), qris: String(ada[0].qris_payload),
      expiresAt: Date.parse(String(ada[0].created_at)) + BAYAR_BERLAKU_MS,
    };
  }
  const kunci = new Date(Date.now() - NOMINAL_DIKUNCI_MS).toISOString();
  for (let coba = 0; coba < 25; coba++) {
    const amount = pkg.price + 1 + (crypto.getRandomValues(new Uint32Array(1))[0] % 999);
    const qris = await qrisPaket(amount);
    const id = crypto.randomUUID();
    const [[baru]] = await t.sql([{
      sql: `INSERT INTO premium_checkouts
              (id, user_id, package_id, package_name, duration_days, amount, qris_payload, status, created_at)
            SELECT ?, ?, ?, ?, ?, ?, ?, 'created', ?
             WHERE NOT EXISTS (SELECT 1 FROM premium_checkouts WHERE amount = ? AND created_at >= ?)
         RETURNING id`,
      args: [id, userId, pkg.id, pkg.name, pkg.duration_days, amount, qris, new Date().toISOString(), amount, kunci],
    }]);
    if (baru) return { id, amount, qris, expiresAt: Date.now() + BAYAR_BERLAKU_MS };
  }
  throw new Error("Nominal pembayaran sedang penuh, coba lagi sebentar");
}

/** Kata yang menandakan uang **masuk**. Notifikasi pembayaran keluar tidak boleh memicu Premium. */
const DANA_MASUK = /(menerima|diterima|uang masuk|dana masuk|top\s?up|saldo masuk)/i;
/** Kata yang menandakan uang **keluar** (pembayaran kita sendiri) — notifikasi seperti ini ditolak. */
// "mengirim" sendirian TIDAK dianggap keluar: uang masuk sering berbunyi "… dari X yang mengirim …".
// Hanya kalimat yang subjeknya pemilik akun ("kamu mengirim", "berhasil mengirim") yang keluar.
const DANA_KELUAR = /((kamu|anda)( telah| sudah| baru saja)?( berhasil)? (membayar|mengirim|kirim|transfer)|berhasil (membayar|mengirim)|dibayarkan|pembayaran ke|transfer ke|dikirim ke|dana keluar|berhasil dibayar)/i;

/**
 * Ambil SEMUA nominal Rupiah dari teks notifikasi, urut kemunculan.
 *
 * Notifikasi DANA Bisnis biasanya memuat dua angka: nominal masuk dan sisa saldo. Karena itu
 * fungsi ini mengembalikan daftar (bukan satu angka), lalu pemanggil mencocokkannya satu per satu
 * dengan checkout yang masih terbuka — nominal checkout memang unik, jadi angka saldo tidak akan
 * pernah cocok. Teks yang bukan uang masuk mengembalikan daftar kosong.
 */
function nominalNotifDana(teks: string): number[] {
  const t = teks.trim();
  if (!t || !DANA_MASUK.test(t) || DANA_KELUAR.test(t)) return [];
  const hasil: number[] = [];
  for (const m of t.matchAll(/Rp\.?\s*(\d{1,3}(?:\.\d{3})+|\d+)/gi)) {
    const n = Number(m[1].replaceAll(".", ""));
    if (Number.isFinite(n) && n > 0 && !hasil.includes(n)) hasil.push(n);
  }
  return hasil;
}

/**
 * Ambil teks notifikasi dari body webhook. Body boleh teks biasa (judul + isi notifikasi) atau
 * JSON (mis. `{ title, text }` dari MacroDroid). Body yang tidak bisa dibaca TIDAK melempar galat
 * 500 — teks mentahnya dipakai apa adanya, dan bila kosong pemanggil menjawab 400.
 */
function teksNotifDana(mentah: string): string {
  const isi = mentah.trim();
  if (!isi) return "";
  if (isi.startsWith("{") || isi.startsWith("[")) {
    try {
      const obj = JSON.parse(isi) as Record<string, unknown>;
      const kumpulan: string[] = [];
      const tambah = (v: unknown) => {
        if (typeof v === "string" && v.trim()) kumpulan.push(v.trim());
        else if (v && typeof v === "object") {
          for (const isiObj of Object.values(v as Record<string, unknown>)) tambah(isiObj);
        }
      };
      for (const kunci of ["title", "text", "body", "message", "notification", "data"]) tambah(obj[kunci]);
      if (kumpulan.length) return kumpulan.join(" \n ").slice(0, 1000);
    } catch {
      // Bukan JSON sah: pakai teks mentahnya.
    }
  }
  return isi.slice(0, 1000);
}

type HasilLunasi = "aktif" | "tidak-cocok" | "kedaluwarsa";
type Checkout = { id: string; user_id: string; package_id: string; package_name: string; duration_days: number };

/**
 * Catat notifikasi DANA ke `premium_payment_log` (audit). Kegagalan mencatat tidak boleh
 * menggagalkan pembayaran, jadi semuanya ditangkap.
 */
async function catatNotifDana(
  nominal: number[],
  hasil: HasilLunasi,
  checkoutId: string,
  teks: string,
): Promise<void> {
  try {
    await sqldWajib().sql([{
      sql: `INSERT INTO premium_payment_log (id, nominal, hasil, checkout_id, teks, created_at)
            VALUES (?, ?, ?, ?, ?, ?)`,
      args: [
        crypto.randomUUID(),
        nominal[0] ?? 0,
        hasil,
        checkoutId,
        teks.slice(0, 300),
        new Date().toISOString(),
      ],
    }]);
  } catch (e) {
    console.error("[kyora] gagal mencatat notifikasi DANA:", (e as Error).message);
  }
}

/**
 * Satu-satunya pintu approval transaksi Premium.
 *
 * Webhook DANA dan approve manual (bila nanti dipakai lagi) WAJIB lewat sini supaya keputusan
 * "baru saja di-approve" hanya benar untuk satu pemanggil: `putuskanPremium` memakai satu
 * pernyataan `UPDATE ... WHERE status = 'pending' RETURNING`, jadi pemanggil kedua mendapat
 * `sudah` (bukan menambah masa aktif dua kali).
 */
async function setujuiTransaksi(requestId: string, oleh: string): Promise<"ok" | "sudah" | "tidak-ada"> {
  return await putuskanPremium(requestId, true, "", oleh);
}

/** Buat transaksi dari checkout yang sudah diklaim, lalu setujui lewat [setujuiTransaksi]. */
async function aktifkanDariCheckout(
  co: Checkout,
  amount: number,
  sumber: { catatan: string; oleh: string } = { catatan: "Otomatis DANA", oleh: "auto-dana" },
): Promise<void> {
  const t = sqldWajib();
  const id = crypto.randomUUID();
  try {
    await t.sql([
      {
        // Status 'otomatis' sesaat agar tidak bentrok dengan indeks "satu pending per pengguna".
        // `checkout_id` unik: satu checkout hanya bisa menghasilkan satu transaksi.
        sql: `INSERT INTO premium_requests
                (id, user_id, proof_url, note, package_id, package_name, duration_days, amount,
                 status, rejection_reason, decided_by, checkout_id, created_at)
              VALUES (?, ?, '', ?, ?, ?, ?, ?, 'otomatis', '', '', ?, ?)`,
        args: [
          id, co.user_id, sumber.catatan, co.package_id, co.package_name, co.duration_days, amount, co.id,
          new Date().toISOString(),
        ],
      },
      // Sisa pengajuan manual dari versi lama ditutup.
      {
        sql: `UPDATE premium_requests SET status = 'rejected', rejection_reason = 'Digantikan pembayaran otomatis',
                decided_by = ?, decided_at = ? WHERE user_id = ? AND status = 'pending'`,
        args: [sumber.oleh, new Date().toISOString(), co.user_id],
      },
      { sql: "UPDATE premium_requests SET status = 'pending' WHERE id = ?", args: [id] },
    ]);
    if ((await setujuiTransaksi(id, sumber.oleh)) !== "ok") throw new Error("Gagal memutuskan transaksi");
  } catch (e) {
    // Hanya transaksi yang BELUM disetujui yang dibatalkan. Bila `putuskanPremium` sempat
    // menyetujui (mis. pengguna sudah dapat Premium) lalu langkah berikutnya gagal, riwayat dan
    // Premium-nya jangan dihapus — checkout tetap 'paid' supaya tidak diproses dua kali.
    await t.sql([
      { sql: "DELETE FROM premium_requests WHERE id = ? AND status IN ('otomatis', 'pending')", args: [id] },
      {
        sql: `UPDATE premium_checkouts SET status = 'created'
               WHERE id = ? AND NOT EXISTS (SELECT 1 FROM premium_requests WHERE checkout_id = ?)`,
        args: [co.id, co.id],
      },
    ]).catch(() => {});
    throw e;
  }
}

/**
 * Cocokkan pembayaran dengan checkout, lalu aktifkan Premium.
 *
 * Urutan sengaja: klaim checkout dulu (UPDATE bersyarat `status = 'created'`, satu baris saja)
 * supaya dua notifikasi bersamaan tidak pernah memberi Premium dua kali. Bila proses mati di
 * tengah jalan, checkout tertinggal 'paid' tanpa transaksi; [lunasiOtomatis] menyelesaikannya
 * saat notifikasi yang sama datang lagi (idempoten lewat `checkout_id` unik).
 */
async function lunasiOtomatis(amount: number): Promise<HasilLunasi> {
  const t = sqldWajib();
  const batas = new Date(Date.now() - BAYAR_BERLAKU_MS).toISOString();
  const [[co]] = await t.sql([{
    sql: `UPDATE premium_checkouts SET status = 'paid'
           WHERE amount = ? AND status = 'created' AND created_at >= ?
       RETURNING id, user_id, package_id, package_name, duration_days`,
    args: [amount, batas],
  }]);
  if (co) {
    await aktifkanDariCheckout(co as Checkout, amount);
    return "aktif";
  }
  // Pemulihan: checkout sudah 'paid' tetapi transaksinya belum ada (proses mati di tengah).
  const [tertunda] = await t.sql([{
    sql: `SELECT c.id, c.user_id, c.package_id, c.package_name, c.duration_days
            FROM premium_checkouts c
           WHERE c.amount = ? AND c.status = 'paid' AND c.created_at >= ?
             AND NOT EXISTS (SELECT 1 FROM premium_requests r WHERE r.checkout_id = c.id)
           ORDER BY c.created_at DESC LIMIT 1`,
    args: [amount, batas],
  }]);
  if (tertunda[0]) {
    await aktifkanDariCheckout(tertunda[0] as unknown as Checkout, amount);
    return "aktif";
  }
  // Nominal cocok dengan checkout yang sudah lewat batas waktu: jangan di-approve, cukup dilaporkan.
  const [lewat] = await t.sql([{
    sql: `SELECT id FROM premium_checkouts
           WHERE amount = ? AND status = 'created' AND created_at < ? AND created_at >= ? LIMIT 1`,
    args: [amount, batas, new Date(Date.now() - 24 * 3600 * 1000).toISOString()],
  }]);
  return lewat.length ? "kedaluwarsa" : "tidak-cocok";
}

/* ───────────── Pembayaran Midtrans (QRIS langsung di aplikasi, Core API) ───────────── */

const MIDTRANS_SERVER_KEY = (Deno.env.get("MIDTRANS_SERVER_KEY") ?? "").trim();
const MIDTRANS_PRODUCTION = /^(1|true|ya|yes|on)$/i.test((Deno.env.get("MIDTRANS_PRODUCTION") ?? "").trim());
const MIDTRANS_API_URL = MIDTRANS_PRODUCTION ? "https://api.midtrans.com/v2" : "https://api.sandbox.midtrans.com/v2";
/** Penyedia QRIS di Midtrans (`gopay` atau `airpay shopee`), mengikuti yang aktif di akun Midtrans. */
const MIDTRANS_QRIS_ACQUIRER = (Deno.env.get("MIDTRANS_QRIS_ACQUIRER") ?? "gopay").trim() || "gopay";
/** Masa berlaku QRIS (menit). Aplikasi menampilkan hitung mundur dari batas ini; lewat batas = kedaluwarsa. */
const MIDTRANS_BAYAR_MENIT = 15;

const midtransSiap = (): boolean => MIDTRANS_SERVER_KEY !== "";

/** Status internal pesanan Midtrans. `paid` = sudah dibayar dan Premium sudah/sedang diaktifkan. */
type StatusMidtrans = "pending" | "paid" | "failed" | "expired" | "refunded" | "revoked";

/** Baris `premium_midtrans` (sqld). */
type PesananMidtrans = {
  order_id: string;
  user_id: string;
  package_id: string;
  package_name: string;
  duration_days: number;
  amount: number;
  status: StatusMidtrans;
  midtrans_status: string;
  payment_type: string;
  transaction_id: string;
  fraud_status: string;
  /** Isi QRIS (`qr_string`) untuk pesanan `payment_type = 'qris'`; kolom lama dari era Snap dipakai ulang. */
  snap_token: string;
  /** URL gambar QR dari Midtrans (cadangan bila `qr_string` kosong). */
  redirect_url: string;
  created_at: string;
  updated_at: string;
  expires_at: string;
  paid_at: string | null;
  revoked_at: string | null;
  revoke_note: string;
};

/**
 * Pesan yang dilihat pengguna bila pembayaran tidak bisa dibuat (mis. QRIS Midtrans masih dalam
 * tinjauan/belum disetujui). Galat asli Midtrans hanya masuk log server, tidak pernah ke aplikasi.
 */
const PESAN_PAYMENT_MAINTENANCE = "Payment sedang maintenance!";

/** Panggil API Midtrans dengan Server Key. Galat dari Midtrans dilempar dengan pesannya. */
// deno-lint-ignore no-explicit-any
async function midtransPanggil(url: string, init: { method?: string; body?: unknown } = {}): Promise<any> {
  if (!midtransSiap()) throw new Error("Midtrans belum diaktifkan: isi MIDTRANS_SERVER_KEY");
  const res = await fetch(url, {
    method: init.method ?? "GET",
    headers: {
      "Accept": "application/json",
      "Content-Type": "application/json",
      "Authorization": "Basic " + btoa(MIDTRANS_SERVER_KEY + ":"),
    },
    body: init.body === undefined ? undefined : JSON.stringify(init.body),
    signal: AbortSignal.timeout(15_000),
  });
  const teks = await res.text();
  // deno-lint-ignore no-explicit-any
  let data: any = {};
  try {
    data = teks ? JSON.parse(teks) : {};
  } catch {
    data = { status_message: teks.slice(0, 200) };
  }
  // Pada `/status`, 404 dikirim di body (`status_code: "404"`) dengan HTTP 200 maupun 404.
  if (!res.ok && String(data.status_code ?? "") !== "404") {
    const pesan = Array.isArray(data.error_messages) && data.error_messages.length
      ? data.error_messages.join("; ")
      : String(data.status_message ?? `HTTP ${res.status}`);
    throw new Error(`Midtrans: ${pesan}`.slice(0, 300));
  }
  return data;
}

/** SHA-512 heksadesimal (verifikasi `signature_key` notifikasi Midtrans). */
async function sha512Hex(teks: string): Promise<string> {
  const hash = await crypto.subtle.digest("SHA-512", new TextEncoder().encode(teks));
  return [...new Uint8Array(hash)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const urutPesananMidtrans = (r: Record<string, unknown>): PesananMidtrans => ({
  order_id: String(r.order_id ?? ""),
  user_id: String(r.user_id ?? ""),
  package_id: String(r.package_id ?? ""),
  package_name: String(r.package_name ?? ""),
  duration_days: Number(r.duration_days) || 0,
  amount: Number(r.amount) || 0,
  status: (String(r.status ?? "pending") as StatusMidtrans),
  midtrans_status: String(r.midtrans_status ?? ""),
  payment_type: String(r.payment_type ?? ""),
  transaction_id: String(r.transaction_id ?? ""),
  fraud_status: String(r.fraud_status ?? ""),
  snap_token: String(r.snap_token ?? ""),
  redirect_url: String(r.redirect_url ?? ""),
  created_at: String(r.created_at ?? ""),
  updated_at: String(r.updated_at ?? ""),
  expires_at: String(r.expires_at ?? ""),
  paid_at: r.paid_at ? String(r.paid_at) : null,
  revoked_at: r.revoked_at ? String(r.revoked_at) : null,
  revoke_note: String(r.revoke_note ?? ""),
});

async function ambilPesananMidtrans(orderId: string): Promise<PesananMidtrans | null> {
  const [baris] = await sqldWajib().sql([{ sql: "SELECT * FROM premium_midtrans WHERE order_id = ?", args: [orderId] }]);
  return baris[0] ? urutPesananMidtrans(baris[0]) : null;
}

/**
 * Buat pesanan QRIS Midtrans (Core API `/charge`) untuk satu paket. QR ditampilkan langsung di aplikasi,
 * tanpa membuka halaman web. Bila pengguna masih punya pesanan QRIS menunggu untuk paket yang sama dan
 * belum kedaluwarsa, pesanan itu dipakai lagi (tidak ada QR ganda saat aplikasi dibuka ulang).
 */
async function buatPesananMidtrans(
  userId: string,
  pkg: PaketPremium,
  nama: string,
  email: string,
): Promise<PesananMidtrans> {
  const t = sqldWajib();
  const kini = Date.now();
  const [ada] = await t.sql([{
    sql: `SELECT * FROM premium_midtrans
           WHERE user_id = ? AND package_id = ? AND status = 'pending' AND payment_type = 'qris'
             AND expires_at > ? AND (snap_token <> '' OR redirect_url <> '')
           ORDER BY created_at DESC LIMIT 1`,
    args: [userId, pkg.id, new Date(kini + 60_000).toISOString()],
  }]);
  if (ada[0]) return urutPesananMidtrans(ada[0]);

  // `order_id` Midtrans maksimal 50 karakter.
  const acak = [...crypto.getRandomValues(new Uint8Array(4))].map((b) => b.toString(16).padStart(2, "0")).join("");
  const orderId = `KYORA-${pkg.id.toUpperCase()}-${kini.toString(36).toUpperCase()}-${acak}`.slice(0, 50);
  const hasil = await midtransPanggil(`${MIDTRANS_API_URL}/charge`, {
    method: "POST",
    body: {
      payment_type: "qris",
      transaction_details: { order_id: orderId, gross_amount: pkg.price },
      item_details: [{
        id: pkg.id,
        price: pkg.price,
        quantity: 1,
        name: `Kyora Premium ${pkg.name}`.slice(0, 50),
      }],
      customer_details: {
        first_name: (nama || "Pengguna Kyora").slice(0, 50),
        ...(email ? { email: email.slice(0, 100) } : {}),
      },
      qris: { acquirer: MIDTRANS_QRIS_ACQUIRER },
      custom_expiry: { expiry_duration: MIDTRANS_BAYAR_MENIT, unit: "minute" },
      custom_field1: userId.slice(0, 255),
      custom_field2: pkg.id,
    },
  });
  const kode = String(hasil.status_code ?? "");
  if (kode !== "201" && kode !== "200") {
    throw new Error(`Midtrans: ${String(hasil.status_message ?? "QRIS ditolak")}`.slice(0, 300));
  }
  const qrString = String(hasil.qr_string ?? "");
  // deno-lint-ignore no-explicit-any
  const aksiQr = (Array.isArray(hasil.actions) ? hasil.actions : []).find((a: any) => String(a?.name ?? "") === "generate-qr-code");
  const qrUrl = String(aksiQr?.url ?? "");
  if (!qrString && !qrUrl) throw new Error("Midtrans tidak mengembalikan QRIS");
  // Batas waktu: pakai `expiry_time` dari Midtrans (waktu WIB, "YYYY-MM-DD HH:mm:ss") bila masuk akal,
  // supaya hitung mundur di aplikasi persis sama dengan masa berlaku QR.
  const hitung = kini + MIDTRANS_BAYAR_MENIT * 60_000;
  const dariMidtrans = Date.parse(String(hasil.expiry_time ?? "").replace(" ", "T") + "+07:00");
  const batas = Number.isFinite(dariMidtrans) && dariMidtrans > kini && dariMidtrans <= kini + 60 * 60_000 ? dariMidtrans : hitung;
  const sekarang = new Date(kini).toISOString();
  await t.sql([{
    sql: `INSERT INTO premium_midtrans
            (order_id, user_id, package_id, package_name, duration_days, amount, status, midtrans_status,
             payment_type, transaction_id, fraud_status, snap_token, redirect_url, revoke_note,
             created_at, updated_at, expires_at)
          VALUES (?, ?, ?, ?, ?, ?, 'pending', 'pending', 'qris', ?, '', ?, ?, '', ?, ?, ?)`,
    args: [
      orderId, userId, pkg.id, pkg.name, pkg.duration_days, pkg.price,
      String(hasil.transaction_id ?? ""), qrString, qrUrl, sekarang, sekarang, new Date(batas).toISOString(),
    ],
  }]);
  return (await ambilPesananMidtrans(orderId))!;
}

/** Terjemahkan status transaksi Midtrans ke status internal. */
function statusDariMidtrans(m: { transaction_status?: string; fraud_status?: string }): StatusMidtrans {
  const s = String(m.transaction_status ?? "").toLowerCase();
  const fraud = String(m.fraud_status ?? "").toLowerCase();
  if (s === "settlement") return "paid";
  if (s === "capture") return fraud === "accept" || fraud === "" ? "paid" : "pending"; // challenge: tunggu keputusan
  if (s === "deny" || s === "cancel" || s === "failure") return "failed";
  if (s === "expire") return "expired";
  if (s === "refund" || s === "partial_refund" || s === "chargeback" || s === "partial_chargeback") return "refunded";
  return "pending";
}

const adaTransaksiPremium = async (orderId: string): Promise<boolean> => {
  const [r] = await sqldWajib().sql([{ sql: "SELECT 1 AS ada FROM premium_requests WHERE checkout_id = ?", args: [orderId] }]);
  return r.length > 0;
};

/** Kabari pembeli dan Developer Utama bahwa pembayaran Midtrans berhasil. Tidak pernah melempar galat. */
async function kabarkanMidtransLunas(p: PesananMidtrans): Promise<void> {
  try {
    void pushKeUser(p.user_id, "Premium aktif", `Pembayaran paket ${p.package_name} berhasil. Premium-mu sudah aktif.`, {
      jenis: "premium_trx",
      tahap: "approved",
      event_id: `premium:midtrans:${p.order_id}`,
    }).catch(() => {});
    const pemilik = await idPemilik();
    if (pemilik && pemilik !== p.user_id) {
      const rupiah = "Rp" + p.amount.toLocaleString("id-ID");
      void pushKeUser(pemilik, "Pembayaran Midtrans masuk", `Paket ${p.package_name} (${rupiah}) lunas dan Premium aktif otomatis.`.slice(0, 180), {
        jenis: "premium_trx",
        tahap: "midtrans_paid",
        dari: p.user_id,
        event_id: `premium:midtrans:owner:${p.order_id}`,
      }).catch(() => {});
    }
  } catch (e) {
    console.error("[kyora] notifikasi Midtrans gagal:", (e as Error).message);
  }
}

/**
 * Terapkan status dari Midtrans ke pesanan, lalu aktifkan Premium bila sudah dibayar.
 *
 * Idempoten dan aman dipanggil bersamaan dari webhook maupun polling aplikasi: pesanan
 * diklaim lewat `UPDATE … WHERE status = 'pending'` (satu pemenang), dan `checkout_id` unik di
 * `premium_requests` menjamin satu pesanan hanya menghasilkan satu transaksi Premium.
 */
// deno-lint-ignore no-explicit-any
async function terapkanStatusMidtrans(orderId: string, m: any): Promise<PesananMidtrans | null> {
  const t = sqldWajib();
  const pesanan = await ambilPesananMidtrans(orderId);
  if (!pesanan) return null;
  if (String(m.status_code ?? "") === "404") return pesanan; // belum dibuka/dibayar di sisi Midtrans

  // Nominal harus sama persis dengan pesanan; selisih berarti notifikasi tidak bisa dipercaya.
  const nominal = Math.round(Number(m.gross_amount));
  if (Number.isFinite(nominal) && nominal !== pesanan.amount) {
    console.error(`[kyora] Midtrans ${orderId}: nominal ${nominal} ≠ pesanan ${pesanan.amount}, diabaikan`);
    return pesanan;
  }

  const baru = statusDariMidtrans(m);
  const sekarang = new Date().toISOString();
  // Pesanan yang sudah dicabut tidak dihidupkan kembali oleh notifikasi susulan.
  const status: StatusMidtrans = pesanan.status === "revoked" ? "revoked"
    : (pesanan.status === "paid" && baru === "pending" ? "paid" : baru);

  await t.sql([{
    sql: `UPDATE premium_midtrans
             SET midtrans_status = ?, payment_type = ?, transaction_id = ?, fraud_status = ?, updated_at = ?
           WHERE order_id = ?`,
    args: [
      String(m.transaction_status ?? ""), String(m.payment_type ?? pesanan.payment_type),
      String(m.transaction_id ?? pesanan.transaction_id), String(m.fraud_status ?? ""), sekarang, orderId,
    ],
  }]);

  if (status === "paid") {
    const [[klaim]] = await t.sql([{
      sql: `UPDATE premium_midtrans SET status = 'paid', paid_at = COALESCE(paid_at, ?)
             WHERE order_id = ? AND status = 'pending' RETURNING order_id`,
      args: [sekarang, orderId],
    }]);
    // Pemulihan: pesanan sudah 'paid' tetapi proses sempat mati sebelum transaksinya dibuat.
    const perluAktif = !!klaim || (pesanan.status === "paid" && !(await adaTransaksiPremium(orderId)));
    if (perluAktif) {
      const co: Checkout = {
        id: orderId, user_id: pesanan.user_id, package_id: pesanan.package_id,
        package_name: pesanan.package_name, duration_days: pesanan.duration_days,
      };
      try {
        await aktifkanDariCheckout(co, pesanan.amount, { catatan: "Otomatis Midtrans", oleh: "auto-midtrans" });
        await kabarkanMidtransLunas(pesanan);
      } catch (e) {
        if (await adaTransaksiPremium(orderId)) return await ambilPesananMidtrans(orderId); // pemanggil lain sudah menyelesaikan
        if (klaim) {
          await t.sql([{
            sql: "UPDATE premium_midtrans SET status = 'pending', paid_at = NULL WHERE order_id = ? AND status = 'paid'",
            args: [orderId],
          }]).catch(() => {});
        }
        throw e;
      }
    }
  } else if (pesanan.status === "pending" && status !== "pending") {
    // failed / expired / refunded: hanya dari 'pending' (pesanan yang sudah paid/revoked tidak diturunkan).
    await t.sql([{
      sql: "UPDATE premium_midtrans SET status = ? WHERE order_id = ? AND status = 'pending'",
      args: [status, orderId],
    }]);
  } else if (pesanan.status === "paid" && status === "refunded") {
    // Dana dikembalikan setelah lunas: tandai supaya Developer Utama bisa mencabut Premium di Panel.
    await t.sql([{
      sql: "UPDATE premium_midtrans SET status = 'refunded' WHERE order_id = ? AND status = 'paid'",
      args: [orderId],
    }]);
  }
  return await ambilPesananMidtrans(orderId);
}

/** Tanya Midtrans status terbaru sebuah pesanan, lalu terapkan. Pesanan yang lewat batas ditandai kedaluwarsa. */
async function sinkronkanPesananMidtrans(orderId: string, paksa = false): Promise<PesananMidtrans | null> {
  const pesanan = await ambilPesananMidtrans(orderId);
  if (!pesanan) return null;
  // Pesanan lunas yang transaksinya sudah ada tidak perlu ditanyakan lagi, kecuali dipaksa
  // (tombol sinkron di Panel Transaksi, untuk memantau refund/chargeback).
  const perluTanya = pesanan.status === "pending" ||
    (pesanan.status === "paid" && (paksa || !(await adaTransaksiPremium(orderId)))) ||
    (paksa && pesanan.status === "refunded");
  if (!perluTanya) return pesanan;
  let m;
  try {
    m = await midtransPanggil(`${MIDTRANS_API_URL}/${encodeURIComponent(orderId)}/status`);
  } catch (e) {
    console.error(`[kyora] status Midtrans ${orderId} gagal:`, (e as Error).message);
    return pesanan; // jaringan/Midtrans bermasalah: pakai catatan terakhir, jangan menggagalkan pengguna
  }
  const hasil = await terapkanStatusMidtrans(orderId, m);
  // Belum dibayar dan lewat batas QRIS: tutup supaya tidak tampil "menunggu" selamanya.
  if (hasil && hasil.status === "pending" && Date.parse(hasil.expires_at) + 5 * 60_000 < Date.now()) {
    await sqldWajib().sql([{
      sql: "UPDATE premium_midtrans SET status = 'expired', updated_at = ? WHERE order_id = ? AND status = 'pending'",
      args: [new Date().toISOString(), orderId],
    }]);
    return await ambilPesananMidtrans(orderId);
  }
  return hasil;
}

/** Bentuk JSON pesanan untuk aplikasi pembeli. */
const pesananMidtransKeApp = (p: PesananMidtrans) => ({
  order_id: p.order_id,
  package_id: p.package_id,
  package_name: p.package_name,
  duration_days: p.duration_days,
  amount: p.amount,
  status: p.status,
  midtrans_status: p.midtrans_status,
  payment_type: p.payment_type,
  // QRIS ditampilkan langsung di aplikasi; tidak ada halaman web yang perlu dibuka.
  qr_string: p.status === "pending" && p.payment_type === "qris" ? p.snap_token : "",
  qr_url: p.status === "pending" && p.payment_type === "qris" ? p.redirect_url : "",
  expires_at: Date.parse(p.expires_at) || 0,
  created_at: Date.parse(p.created_at) || 0,
});

/** Riwayat yang dihapus dari Panel Transaksi hanya disembunyikan: data bonus & peringkat tetap utuh. */
const SKEMA_SEMBUNYI = { sql: "CREATE TABLE IF NOT EXISTS premium_hidden (id TEXT PRIMARY KEY)" };

/**
 * Id riwayat Premium yang sudah dihapus dari Panel Transaksi. Transaksi yang belum diputuskan
 * (`pending`/`otomatis`) milik [userId] yang ikut terhapus itu dibuang sungguhan, supaya
 * tidak terus tampil "Diproses" di sisi pengguna dan tidak memblokir pengajuan berikutnya.
 * Riwayat yang sudah disetujui/ditolak hanya disembunyikan (data bonus & peringkat tetap utuh).
 */
async function riwayatTersembunyi(userId = ""): Promise<Set<string>> {
  try {
    const t = sqldWajib();
    const [, sembunyi] = await t.sql([SKEMA_SEMBUNYI, { sql: "SELECT id FROM premium_hidden" }]);
    const ids = new Set<string>(sembunyi.map((r) => String(r.id)));
    if (userId) {
      // Panel menampilkan sesi QRIS (`premium_checkouts`) dengan id checkout-nya, sedangkan sisi
      // pengguna membaca baris `premium_requests` yang punya id sendiri. Jadi baris dianggap
      // terhapus bila id-nya ATAU id checkout-nya ada di daftar sembunyi.
      const [belum] = await t.sql([{
        sql: "SELECT id, checkout_id, status, created_at FROM premium_requests WHERE user_id = ? AND status IN ('pending', 'otomatis')",
        args: [userId],
      }]);
      const kedaluwarsa = Date.now() - 10 * 60_000;
      const basi: string[] = [];
      for (const r of belum) {
        const id = String(r.id);
        const co = String(r.checkout_id ?? "");
        const dihapus = ids.has(id) || (co !== "" && ids.has(co));
        // 'otomatis' = transaksi otomatis yang tak pernah selesai (proses terputus): tidak muncul
        // di Panel sehingga tidak bisa dihapus manual, jadi dibuang sendiri setelah 10 menit.
        const macet = String(r.status) === "otomatis" && Date.parse(String(r.created_at)) < kedaluwarsa;
        if (dihapus || macet) {
          basi.push(id);
          ids.add(id);
        }
      }
      if (basi.length) {
        await t.sql(basi.map((id) => ({
          sql: "DELETE FROM premium_requests WHERE id = ? AND status IN ('pending', 'otomatis')",
          args: [id],
        })));
      }
    }
    return ids;
  } catch (e) {
    console.error("[kyora] baca riwayat tersembunyi gagal:", (e as Error).message);
    return new Set();
  }
}

function sqldWajib() {
  if (!sqldKlien) throw new Error("Gift dan transaksi Premium disimpan di sqld: isi KYORA_SQLD_URL dan KYORA_SQLD_TOKEN");
  return sqldKlien;
}

const sekarangIso = () => new Date().toISOString();

/** Tambah masa Premium sebanyak [menit] menit; [event] mencatat sumber perolehannya. */
async function tambahPremium(userId: string, menit: number, event?: EventPremium): Promise<void> {
  if (event) await siapkanSkemaPremium();
  await dbGift((tx) => tambahJamPremium(tx, userId, menit, event));
}

/**
 * Premium dari klaim/gift: paling banyak [menit], dan sisa Premium penerima tidak boleh
 * melewati [maksHari] hari (0 = tanpa batas). Baris user dikunci supaya dua klaim yang bersamaan
 * tidak sama-sama menghitung ruang yang sama. Mengembalikan menit yang benar-benar ditambahkan.
 */
async function tambahPremiumKlaim(
  userId: string,
  menit: number,
  maksHari: number,
  event?: EventPremium,
): Promise<number> {
  if (event) await siapkanSkemaPremium();
  return await dbGift(async (tx) => {
    let masuk = menit;
    if (maksHari > 0) {
      const [u] = await tx`
        SELECT GREATEST(EXTRACT(EPOCH FROM (COALESCE(premium_until, now()) - now())), 0) AS detik
          FROM public.users WHERE id::text = ${userId} FOR UPDATE`;
      if (!u) throw new Error("Akun penerima tidak ditemukan");
      masuk = Math.min(menit, Math.floor((maksHari * 86400 - Number(u.detik)) / 60));
    }
    if (masuk <= 0) return 0;
    await tambahJamPremium(tx, userId, masuk, event);
    return masuk;
  });
}

/**
 * Beri bonus gift/giveaway ke akun PEMBERI: [hari] × level per hari (bawaan 3, bisa diatur di Panel),
 * 1.000 XP per level, ditambah Kyrstal [level] × `kyrstal_per_level_gift` (bawaan 25 → 2 level = 50).
 * Penambahan atomik (INSERT … ON CONFLICT); `updated_at` sengaja tidak disentuh supaya
 * perhitungan detik tontonan di `kyora_add_xp` tidak terganggu.
 */
async function tambahXpGift(userId: string, hari: number): Promise<number> {
  const hadiah = await hadiahLevel();
  const xp = Math.max(0, Math.floor(hari)) * hadiah.levelPerHariGift * 1000;
  if (xp <= 0) return 0;
  await siapkanSkemaXp();
  await dbGift((tx) =>
    tx`
      INSERT INTO public.user_xp (user_id, xp, updated_at)
      VALUES (${userId}, ${xp}, now() - interval '1 hour')
      ON CONFLICT (user_id) DO UPDATE SET xp = public.user_xp.xp + EXCLUDED.xp`
  );
  // Kyrstal untuk pemberi. Gagal di sini tidak boleh membatalkan XP yang sudah masuk.
  const kyrstal = (xp / 1000) * hadiah.kyrstalPerLevelGift;
  if (kyrstal > 0) {
    await tambahKyrstal(userId, kyrstal).catch((e) => {
      console.error("[kyora] Kyrstal gift gagal:", (e as Error).message);
    });
  }
  return xp;
}

/** Kembalikan slot yang tidak diklaim dari giveaway kedaluwarsa (atau yang dibatalkan). */
async function kembalikanGift(idBatal = ""): Promise<void> {
  // Satu pernyataan menutup gift sekaligus mengembalikan barisnya, jadi tiap gift hanya
  // dikembalikan satu kali walau dua permintaan berjalan bersamaan.
  const [sisa] = await sqldWajib().sql([{
    sql: `UPDATE premium_gifts SET closed = 1
           WHERE closed = 0 AND claimed < slots AND (expires_at < ? OR id = ?)
       RETURNING id, from_id, days, slots, claimed`,
    args: [sekarangIso(), idBatal],
  }]);
  for (const g of sisa) {
    try {
      // Slot yang tidak diklaim dikembalikan bersama potongannya.
      const belum = Number(g.slots) - Number(g.claimed);
      const potonganMenit = potonganGiftHari(Number(g.slots) * Number(g.days)) * MENIT_PER_HARI;
      await tambahPremium(
        String(g.from_id),
        belum * Number(g.days) * MENIT_PER_HARI + Math.floor((potonganMenit * belum) / Number(g.slots)),
        // Pengembalian saldo sendiri bukan perolehan baru: tidak dirayakan popup.
        { id: `refund:${g.id}`, sumber: "refund" },
      );
    } catch (err) {
      // Saldo belum kembali: buka lagi supaya dicoba pada permintaan berikutnya.
      await sqldWajib().sql([{ sql: "UPDATE premium_gifts SET closed = 0 WHERE id = ?", args: [g.id] }]);
      console.error("[kyora] pengembalian saldo giveaway gagal:", (err as Error).message);
    }
  }
}

/** `true` bila isi pesan adalah giveaway yang belum habis diklaim: tidak boleh dihapus. */
async function giftMasihAktif(isi: unknown): Promise<boolean> {
  const teks = String(isi ?? "").trim();
  if (!sqldKlien || !teks.startsWith(POLA_GIFT)) return false;
  await siapkanSkemaGift();
  const [ada] = await sqldKlien.sql([{
    sql: "SELECT 1 AS ada FROM premium_gifts WHERE id = ? AND closed = 0 AND claimed < slots AND expires_at >= ?",
    args: [teks.slice(POLA_GIFT.length).trim(), sekarangIso()],
  }]);
  return ada.length > 0;
}

const GALAT_HAPUS_GIFT = "Gift belum habis diklaim, belum bisa dihapus";

/** Konteks pengiriman gift/giveaway — dikirim aplikasi (`context`) dan menentukan limit mana yang dipakai. */
type KonteksGift = "profil" | "chat_global" | "komentar";
const KONTEKS_GIFT: readonly KonteksGift[] = ["profil", "chat_global", "komentar"];
/**
 * Tentukan konteks dari isian aplikasi. Aplikasi versi lama belum mengirim `context`, jadi
 * konteks ditebak dari tujuan: ke user = profil, room = chat global, sisanya komentar.
 */
function konteksGift(konteks: unknown, ke: string, room: string): KonteksGift {
  const t = String(konteks ?? "").trim().toLowerCase();
  if ((KONTEKS_GIFT as readonly string[]).includes(t)) return t as KonteksGift;
  if (ke) return "profil";
  return room ? "chat_global" : "komentar";
}

/** Sisa Premium satu akun dalam jam (bisa pecahan; 0 bila tidak premium). */
async function jamPremiumTersisa(userId: string): Promise<number> {
  if (!userId) return 0;
  const r = (await rows(`users?select=premium_until&id=eq.${enc(userId)}&limit=1`))[0];
  const until = ms(r?.premium_until);
  return Math.max(0, (until - Date.now()) / 3_600_000);
}

/** Hasil `buatGift`. */
type HasilBuatGift = { galat: string } | { id: string; hari: number; orang: number };

/**
 * Potong saldo Premium pemberi dan catat gift. Gift langsung sekaligus diberikan ke penerima.
 *
 * Tidak ada kuota pengiriman: gift pribadi bebas hari & jumlah kirim (penerima juga tidak dibatasi),
 * giveaway maks [GIFT_MAKS_HARI] hari per orang (divalidasi di route) dan bebas jumlah kirim.
 * Batas klaim hanya berlaku saat giveaway diklaim, lihat `klaimGift`.
 */
async function buatGift(
  dari: string,
  ke: string | null,
  hari: number,
  orang: number,
  pesan = "",
  jedaDetik = 0,
  konteks: KonteksGift = ke ? "profil" : "chat_global",
): Promise<HasilBuatGift> {
  const hariPakai = hari;
  const orangPakai = ke ? 1 : orang;

  // Yang keluar dari saldo pemberi = hari yang dibagikan + potongan (0,5 hari per 1 hari, dibulatkan ke atas).
  const dibagikan = hariPakai * orangPakai;
  const butuhHari = dibagikan + potonganGiftHari(dibagikan);
  const menit = butuhHari * MENIT_PER_HARI;
  // Syarat saldo ada di WHERE: dua kiriman bersamaan tidak bisa memakai saldo yang sama.
  const potong = await dbGift((tx) =>
    tx`
      UPDATE public.users
         SET premium_until = premium_until - make_interval(mins => ${menit})
       WHERE id::text = ${dari} AND premium_until >= now() + make_interval(mins => ${menit})
       RETURNING id`
  );
  if (!potong.length) {
    return { galat: `Sisa Premium tidak cukup. Butuh ${butuhHari} hari (termasuk potongan giveaway).` };
  }

  const id = crypto.randomUUID();
  try {
    await sqldWajib().sql([{
      sql: `INSERT INTO premium_gifts (id, from_id, to_id, days, slots, claimed, closed, created_at, expires_at, message, claim_at, context)
            VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?)`,
      args: [
        id, dari, ke, hariPakai, orangPakai, ke ? 1 : 0, sekarangIso(),
        new Date(Date.now() + GIFT_BERLAKU_HARI * 86_400_000).toISOString(),
        pesan, new Date(Date.now() + jedaDetik * 1000).toISOString(), konteks,
      ],
    }]);
    if (ke) {
      await tambahPremium(ke, hariPakai * MENIT_PER_HARI, {
        id: `gift:${id}`,
        sumber: "gift",
        dariId: dari,
        hari: hariPakai,
      });
    }
  } catch (err) {
    // Gagal di tengah jalan: catatan gift dibuang dan saldo pemberi dikembalikan utuh.
    await sqldWajib().sql([{ sql: "DELETE FROM premium_gifts WHERE id = ?", args: [id] }]).catch(() => {});
    await tambahPremium(dari, menit, { id: `refund:${id}`, sumber: "refund" })
      .catch((e) => console.error("[kyora] refund gift gagal:", (e as Error).message));
    throw err;
  }
  // Gift pribadi tidak memberi level maupun Kyrstal ke pemberi (bonus hanya dari klaim giveaway komentar/Chat Global).
  return { id, hari: hariPakai, orang: orangPakai };
}

/**
 * Total hari Premium yang sudah DIKLAIM akun ini dari giveaway dalam jendela klaim yang berjalan.
 * Gift pribadi yang diterima tidak ikut dihitung.
 */
async function hariDiterimaHariIni(userId: string, batas?: BatasGift): Promise<number> {
  if (!userId) return 0;
  const sejak = awalJendelaKlaim(batas ?? await batasGift());
  const [klaim] = await sqldWajib().sql([{
    sql: `SELECT COALESCE(SUM(g.days), 0) AS n
            FROM premium_gift_claims c JOIN premium_gifts g ON g.id = c.gift_id
           WHERE c.user_id = ? AND c.created_at >= ?`,
    args: [userId, sejak],
  }]);
  return Number(klaim[0]?.n ?? 0);
}

/** Sisa jatah klaim (hari Premium) pada jendela klaim yang berjalan; penuh lagi saat reset. */
async function sisaJatahHariIni(userId: string, batas?: BatasGift): Promise<number> {
  const b = batas ?? await batasGift();
  return Math.max(0, b.klaimHari - await hariDiterimaHariIni(userId, b));
}

/** Klaim satu slot. Kunci utama (gift_id, user_id) menjamin satu akun satu kali per giveaway. */
async function klaimGift(id: string, userId: string): Promise<{ jam: number; hari: number } | { galat: string }> {
  const t = sqldWajib();
  const [[g]] = await t.sql([{
    sql: "SELECT from_id, to_id, days, slots, claimed, closed, expires_at, claim_at FROM premium_gifts WHERE id = ?",
    args: [id],
  }]);
  if (!g || g.to_id) return { galat: "Giveaway tidak ditemukan" };
  if (g.from_id === userId) return { galat: "Tidak bisa klaim giveaway milik sendiri" };
  const [sudah] = await t.sql([{
    sql: "SELECT 1 AS ada FROM premium_gift_claims WHERE gift_id = ? AND user_id = ?",
    args: [id, userId],
  }]);
  if (sudah.length) return { galat: "Kamu sudah klaim giveaway ini" };
  if (Number(g.closed) === 1 || String(g.expires_at) < sekarangIso()) return { galat: "Giveaway sudah berakhir" };
  if (Number(g.claimed) >= Number(g.slots)) return { galat: "Kuota giveaway sudah habis" };
  if (String(g.claim_at ?? "") > sekarangIso()) return { galat: "Gift belum bisa diklaim, tunggu timernya habis" };

  // Semua akun yang sudah login dapat mengklaim hadiah giveaway Premium tanpa syarat pernah membeli Premium.

  // Klaim ditutup bila sisa Premium penerima sudah mencapai batas (bawaan 30 hari, 0 = nonaktif).
  const batas = await batasGift();
  if (batas.premiumMaksHari > 0) {
    const jamSisa = await jamPremiumTersisa(userId);
    if (jamSisa >= batas.premiumMaksHari * 24) {
      return {
        galat: `Premium kamu masih ${Math.floor(jamSisa / 24)} hari, klaim ditutup sampai sisanya di bawah ` +
          `${batas.premiumMaksHari} hari.`,
      };
    }
  }

  // Sisa Premium yang dimiliki tidak berpengaruh pada jatah klaim; yang dihitung hanya jatah
  // pada jendela klaim (kecuali batas `premium_maks_hari` di atas).
  const sisa = await sisaJatahHariIni(userId, batas);
  if (sisa <= 0) {
    return {
      galat: `Sabar ya — batas klaim ${batas.klaimHari} hari Premium sudah tercapai. ` +
        `Jatah penuh lagi ${teksResetGift(batas, batas.jendelaKlaimHari)}.`,
    };
  }
  if (Number(g.days) > sisa) {
    return {
      galat: `Sisa jatah klaimmu ${sisa} hari, gift ini ${Number(g.days)} hari. ` +
        `Jatah penuh lagi ${teksResetGift(batas, batas.jendelaKlaimHari)}.`,
    };
  }

  // 1) Catat klaim (kunci utama menolak klaim ganda), 2) ambil satu slot bila masih ada.
  const [catat] = await t.sql([{
    sql: "INSERT OR IGNORE INTO premium_gift_claims (gift_id, user_id, created_at) VALUES (?, ?, ?) RETURNING gift_id",
    args: [id, userId, sekarangIso()],
  }]);
  if (!catat.length) return { galat: "Kamu sudah klaim giveaway ini" };
  const [slot] = await t.sql([{
    sql: `UPDATE premium_gifts SET claimed = claimed + 1
           WHERE id = ? AND closed = 0 AND claimed < slots AND expires_at >= ? RETURNING claimed`,
    args: [id, sekarangIso()],
  }]);
  if (!slot.length) {
    await t.sql([{ sql: "DELETE FROM premium_gift_claims WHERE gift_id = ? AND user_id = ?", args: [id, userId] }]);
    return { galat: "Kuota giveaway sudah habis atau giveaway sudah berakhir" };
  }

  // Klaim hanya mengisi sampai `premium_maks_hari`: hari di atas batas itu hangus.
  const batalkanKlaim = () =>
    t.sql([
      { sql: "DELETE FROM premium_gift_claims WHERE gift_id = ? AND user_id = ?", args: [id, userId] },
      { sql: "UPDATE premium_gifts SET claimed = claimed - 1 WHERE id = ? AND claimed > 0", args: [id] },
    ]).catch(() => {});
  let menit = 0;
  try {
    menit = await tambahPremiumKlaim(userId, Number(g.days) * MENIT_PER_HARI, batas.premiumMaksHari, {
      id: `claim:${id}:${userId}`,
      sumber: "claim",
      dariId: String(g.from_id),
      hari: Number(g.days),
    });
  } catch (err) {
    // Saldo gagal bertambah: klaim dan slotnya dikembalikan supaya bisa dicoba lagi.
    await batalkanKlaim();
    throw err;
  }
  if (menit <= 0) {
    await batalkanKlaim();
    return { galat: `Premium kamu sudah mencapai batas ${batas.premiumMaksHari} hari.` };
  }
  const jam = Math.max(1, Math.round(menit / 60)); // dilaporkan ke aplikasi (kompatibilitas)
  const hari = Math.max(1, Math.floor(menit / MENIT_PER_HARI));
  // Bonus untuk PEMBERI giveaway, tiap ada yang berhasil klaim: 1 hari = 2 level (2.000 XP) + 50 Kyrstal.
  // Slot yang tidak diklaim (dikembalikan) tidak memberi XP. Kegagalan XP hanya dicatat.
  await tambahXpGift(String(g.from_id), Number(g.days)).catch((e) => {
    console.error("[kyora] bonus XP pemberi giveaway gagal:", (e as Error).message);
  });
  return { jam, hari };
}

/** Hapus Premium penuh dari satu user: masa aktif, paket, serta badge & centang PREMIUM. */
async function hapusPremiumUser(userId: string): Promise<boolean> {
  const db = postgres(Deno.env.get("KYORA_DB_URL")!, { max: 1, prepare: false });
  try {
    const hasil = await db`
      UPDATE public.users
         SET premium_until = NULL,
             premium_started_at = NULL,
             premium_package = '',
             tag = CASE WHEN upper(btrim(COALESCE(tag, ''))) = 'PREMIUM' THEN '' ELSE tag END,
             admin_tag_style = CASE WHEN upper(btrim(COALESCE(tag, ''))) = 'PREMIUM' THEN '' ELSE admin_tag_style END
       WHERE id::text = ${userId}
       RETURNING id`;
    return hasil.length > 0;
  } finally {
    await db.end();
  }
}

/** Apakah akun ini sedang premium (masih dalam masa aktif). */
async function sedangPremium(userId: string): Promise<{ aktif: boolean; until: number }> {
  await siapkanSkemaPremium();
  // deno-lint-ignore no-explicit-any
  const r = (await rows<any>(`users?select=premium_until&id=eq.${enc(userId)}&limit=1`))[0];
  const until = r?.premium_until ? ms(r.premium_until) : 0;
  return { aktif: until > Date.now(), until };
}

// 1.000 XP per level, mulai level 1.
const XP_PEMILIK = (99999 - 1) * 1000;

function siapkanSkemaXp(): Promise<void> {
  skemaXpSiap ??= (async () => {
    const db = postgres(Deno.env.get("KYORA_DB_URL")!, { max: 1, prepare: false });
    try {
      // Satu kiriman multi-pernyataan = satu transaksi.
      await db.unsafe(SKEMA_XP);
      // Beri PostgREST waktu memuat ulang skema.
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaXpSiap = null;
    throw e;
  });
  return skemaXpSiap;
}

/**
 * Skema donasi Saweria — dijalankan sendiri saat rute donasi pertama kali dipakai.
 *
 * Isinya sama dengan tiga migrasi di `backend/migrations/`:
 *   • 20261206_kyora_saweria_donations.sql (tabel + leaderboard versi awal)
 *   • 20261206_kyora_donation_link.sql    (kolom penautan + leaderboard versi baru)
 *   • 20261207_kyora_donation_setting.sql (isi `app_settings.donation.saweria_url`)
 * Semua pernyataan idempotent, jadi aman dijalankan berulang dan tidak menimpa data.
 *
 * Kenapa di sini: kalau hanya mengandalkan migrasi, rute donasi akan 500 (PGRST202)
 * sampai ada yang menjalankan `./migrasi.sh`. Function ini menutup celah itu.
 */
const SKEMA_DONASI = `
SELECT pg_advisory_xact_lock(202612061);
CREATE TABLE IF NOT EXISTS public.saweria_donations (
  id           text        PRIMARY KEY DEFAULT (gen_random_uuid()::text),
  external_id  text        NOT NULL UNIQUE,
  donor_name   text        NOT NULL DEFAULT '',
  donor_email  text        NOT NULL DEFAULT '',
  amount       bigint      NOT NULL DEFAULT 0 CHECK (amount >= 0),
  message      text        NOT NULL DEFAULT '',
  created_at   timestamptz NOT NULL DEFAULT now(),
  verified     boolean     NOT NULL DEFAULT true,
  hidden       boolean     NOT NULL DEFAULT false,
  raw          jsonb       NOT NULL DEFAULT '{}'::jsonb,
  updated_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS saweria_donations_created_idx ON public.saweria_donations (created_at DESC);
CREATE INDEX IF NOT EXISTS saweria_donations_donor_idx   ON public.saweria_donations (lower(donor_name));
CREATE INDEX IF NOT EXISTS saweria_donations_visible_idx ON public.saweria_donations (hidden, created_at DESC);
ALTER TABLE public.saweria_donations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.saweria_donations FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.saweria_donations TO service_role;

ALTER TABLE public.saweria_donations
  ADD COLUMN IF NOT EXISTS user_id     text,
  ADD COLUMN IF NOT EXISTS link_status text NOT NULL DEFAULT 'none',
  ADD COLUMN IF NOT EXISTS link_source text NOT NULL DEFAULT '';
CREATE INDEX IF NOT EXISTS saweria_donations_user_idx ON public.saweria_donations (user_id);

DROP FUNCTION IF EXISTS public.kyora_donation_leaderboard(text);
CREATE FUNCTION public.kyora_donation_leaderboard(p_period text DEFAULT 'all')
RETURNS TABLE (
  rank             bigint,
  donor_key        text,
  donor_name       text,
  total            bigint,
  donation_count   bigint,
  last_donation_at timestamptz,
  last_message     text,
  user_id          text,
  avatar_url       text,
  public_id        integer,
  last_donation_id text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $fungsi$
  WITH dasar AS (
    SELECT d.*
      FROM public.saweria_donations d
     WHERE d.link_status = 'verified'
       AND d.user_id IS NOT NULL
       AND d.hidden = false
       AND d.verified = true
       AND CASE lower(coalesce(p_period, 'all'))
             WHEN 'week'  THEN d.created_at >= date_trunc('week', now())
             WHEN 'month' THEN d.created_at >= date_trunc('month', now())
             ELSE true
           END
  ),
  agregat AS (
    SELECT d.user_id AS uid,
           sum(d.amount)::bigint      AS total,
           count(*)::bigint           AS jumlah,
           max(d.created_at)          AS terakhir,
           (array_agg(d.message ORDER BY d.created_at DESC))[1] AS pesan,
           (array_agg(d.id      ORDER BY d.created_at DESC))[1] AS id_terakhir
      FROM dasar d
     GROUP BY d.user_id
  ),
  berperingkat AS (
    SELECT row_number() OVER (ORDER BY a.total DESC, a.terakhir ASC, a.uid ASC) AS peringkat, a.*
      FROM agregat a
  )
  SELECT b.peringkat,
         b.uid,
         COALESCE(nullif(btrim(u.username), ''), nullif(btrim(u.name), ''), 'Donatur'),
         b.total,
         b.jumlah,
         b.terakhir,
         COALESCE(b.pesan, ''),
         b.uid,
         u.avatar_url,
         u.public_id,
         b.id_terakhir
    FROM berperingkat b
    LEFT JOIN public.users u ON u.id = b.uid
   ORDER BY b.peringkat
   LIMIT 100;
$fungsi$;

REVOKE ALL ON FUNCTION public.kyora_donation_leaderboard(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_donation_leaderboard(text) TO service_role;

INSERT INTO public.app_settings (key, value, updated_at)
VALUES ('donation', '{"saweria_url":"https://saweria.co/Gxyenn"}'::jsonb, now())
ON CONFLICT (key) DO UPDATE
   SET value = COALESCE(public.app_settings.value, '{}'::jsonb)
               || CASE WHEN COALESCE(public.app_settings.value ->> 'saweria_url', '') = ''
                       THEN '{"saweria_url":"https://saweria.co/Gxyenn"}'::jsonb
                       ELSE '{}'::jsonb END,
       updated_at = now();

NOTIFY pgrst, 'reload schema';
`;

let skemaDonasiSiap: Promise<void> | null = null;

/** Pastikan tabel & fungsi leaderboard donasi ada. Dipanggil rute donasi yang mana pun. */
function siapkanSkemaDonasi(): Promise<void> {
  skemaDonasiSiap ??= (async () => {
    const db = postgres(Deno.env.get("KYORA_DB_URL")!, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_DONASI);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaDonasiSiap = null;
    throw e;
  });
  return skemaDonasiSiap;
}

const SKEMA_AFINITAS = "-- Hubungan Afinitas Kyora: permintaan dua arah, batas relasi, dan preferensi profil.\nSELECT pg_advisory_xact_lock(20261208);\n\nALTER TABLE public.users\n  ADD COLUMN IF NOT EXISTS affinity_public BOOLEAN NOT NULL DEFAULT TRUE,\n  ADD COLUMN IF NOT EXISTS affinity_requests_enabled BOOLEAN NOT NULL DEFAULT TRUE;\n\nCREATE TABLE IF NOT EXISTS public.affinity_relationships (\n  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),\n  from_user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,\n  to_user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,\n  kind TEXT NOT NULL CHECK (kind IN ('partner', 'friend', 'sibling', 'trusted')),\n  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'ended')),\n  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),\n  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),\n  closed_at TIMESTAMPTZ,\n  CHECK (from_user_id <> to_user_id)\n);\nCREATE INDEX IF NOT EXISTS affinity_from_idx ON public.affinity_relationships(from_user_id, status, created_at DESC);\nCREATE INDEX IF NOT EXISTS affinity_to_idx ON public.affinity_relationships(to_user_id, status, created_at DESC);\nCREATE UNIQUE INDEX IF NOT EXISTS affinity_open_pair_idx\n  ON public.affinity_relationships (LEAST(from_user_id, to_user_id), GREATEST(from_user_id, to_user_id))\n  WHERE status IN ('pending', 'accepted');\nALTER TABLE public.affinity_relationships ENABLE ROW LEVEL SECURITY;\nREVOKE ALL ON public.affinity_relationships FROM anon, authenticated;\n\nCREATE OR REPLACE FUNCTION public.kyora_affinity_request(p_actor TEXT, p_target TEXT, p_kind TEXT)\nRETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$\nDECLARE\n  v_enabled BOOLEAN;\n  v_last TIMESTAMPTZ;\n  v_id UUID;\n  v_limit INTEGER;\nBEGIN\n  IF p_actor = p_target THEN RETURN jsonb_build_object('ok', false, 'error', 'Kamu tidak bisa mengirim permintaan ke diri sendiri.'); END IF;\n  IF p_kind IS NULL OR p_kind NOT IN ('partner', 'friend', 'sibling', 'trusted') THEN RETURN jsonb_build_object('ok', false, 'error', 'Jenis hubungan tidak dikenal.'); END IF;\n  v_limit := CASE p_kind WHEN 'partner' THEN 1 ELSE 5 END;\n  PERFORM id FROM public.users WHERE id IN (p_actor, p_target) ORDER BY id FOR UPDATE;\n  IF (SELECT count(*) FROM public.users WHERE id IN (p_actor, p_target)) <> 2 THEN\n    RETURN jsonb_build_object('ok', false, 'error', 'Akun tidak ditemukan.');\n  END IF;\n  SELECT affinity_requests_enabled INTO v_enabled FROM public.users WHERE id = p_target;\n  IF NOT COALESCE(v_enabled, TRUE) THEN RETURN jsonb_build_object('ok', false, 'error', 'Pengguna ini sedang tidak menerima permintaan afinitas.'); END IF;\n  IF EXISTS (SELECT 1 FROM public.affinity_relationships WHERE LEAST(from_user_id, to_user_id) = LEAST(p_actor, p_target) AND GREATEST(from_user_id, to_user_id) = GREATEST(p_actor, p_target) AND status IN ('pending', 'accepted')) THEN\n    RETURN jsonb_build_object('ok', false, 'error', 'Sudah ada permintaan atau hubungan aktif dengan pengguna ini.');\n  END IF;\n  SELECT max(closed_at) INTO v_last FROM public.affinity_relationships\n    WHERE LEAST(from_user_id, to_user_id) = LEAST(p_actor, p_target)\n      AND GREATEST(from_user_id, to_user_id) = GREATEST(p_actor, p_target)\n      AND status IN ('declined', 'ended');\n  IF v_last IS NOT NULL AND v_last > now() - interval '24 hours' THEN\n    RETURN jsonb_build_object('ok', false, 'error', 'Tunggu 24 jam setelah penolakan atau hubungan berakhir untuk mengirim permintaan baru.');\n  END IF;\n  IF (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = p_kind AND (from_user_id = p_actor OR to_user_id = p_actor)) >= v_limit\n     OR (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = p_kind AND (from_user_id = p_target OR to_user_id = p_target)) >= v_limit THEN\n    RETURN jsonb_build_object('ok', false, 'error', 'Slot untuk jenis hubungan ini sudah penuh.');\n  END IF;\n  INSERT INTO public.affinity_relationships(from_user_id, to_user_id, kind)\n    VALUES (p_actor, p_target, p_kind) RETURNING id INTO v_id;\n  RETURN jsonb_build_object('ok', true, 'id', v_id);\nEXCEPTION WHEN unique_violation THEN\n  RETURN jsonb_build_object('ok', false, 'error', 'Sudah ada permintaan atau hubungan aktif dengan pengguna ini.');\nEND;\n$$;\n\nCREATE OR REPLACE FUNCTION public.kyora_affinity_decide(p_actor TEXT, p_id UUID, p_accept BOOLEAN)\nRETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$\nDECLARE\n  v_row public.affinity_relationships%ROWTYPE;\n  v_limit INTEGER;\nBEGIN\n  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id;\n  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan tidak ditemukan.'); END IF;\n  PERFORM id FROM public.users WHERE id IN (v_row.from_user_id, v_row.to_user_id) ORDER BY id FOR UPDATE;\n  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id FOR UPDATE;\n  IF v_row.to_user_id <> p_actor OR v_row.status <> 'pending' THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan ini sudah tidak tersedia.'); END IF;\n  IF NOT p_accept THEN\n    UPDATE public.affinity_relationships SET status = 'declined', updated_at = now(), closed_at = now() WHERE id = p_id;\n    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'other_id', v_row.from_user_id);\n  END IF;\n  v_limit := CASE v_row.kind WHEN 'partner' THEN 1 ELSE 5 END;\n  IF (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = v_row.kind AND (from_user_id = v_row.from_user_id OR to_user_id = v_row.from_user_id)) >= v_limit\n     OR (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = v_row.kind AND (from_user_id = v_row.to_user_id OR to_user_id = v_row.to_user_id)) >= v_limit THEN\n    RETURN jsonb_build_object('ok', false, 'error', 'Slot untuk jenis hubungan ini sudah penuh.');\n  END IF;\n  UPDATE public.affinity_relationships SET status = 'accepted', updated_at = now(), closed_at = NULL WHERE id = p_id;\n  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'other_id', v_row.from_user_id);\nEND;\n$$;\n\nCREATE OR REPLACE FUNCTION public.kyora_affinity_cancel(p_actor TEXT, p_id UUID)\nRETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$\nDECLARE v_other TEXT;\nBEGIN\n  UPDATE public.affinity_relationships SET status = 'cancelled', updated_at = now(), closed_at = now()\n    WHERE id = p_id AND from_user_id = p_actor AND status = 'pending' RETURNING to_user_id INTO v_other;\n  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan ini sudah tidak tersedia.'); END IF;\n  RETURN jsonb_build_object('ok', true, 'status', 'cancelled', 'other_id', v_other);\nEND;\n$$;\n\nCREATE OR REPLACE FUNCTION public.kyora_affinity_end(p_actor TEXT, p_id UUID)\nRETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$\nDECLARE v_row public.affinity_relationships%ROWTYPE;\nBEGIN\n  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id;\n  IF NOT FOUND OR v_row.status <> 'accepted' OR p_actor NOT IN (v_row.from_user_id, v_row.to_user_id) THEN\n    RETURN jsonb_build_object('ok', false, 'error', 'Hubungan ini sudah tidak tersedia.');\n  END IF;\n  PERFORM id FROM public.users WHERE id IN (v_row.from_user_id, v_row.to_user_id) ORDER BY id FOR UPDATE;\n  UPDATE public.affinity_relationships SET status = 'ended', updated_at = now(), closed_at = now()\n    WHERE id = p_id AND status = 'accepted';\n  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Hubungan ini sudah tidak tersedia.'); END IF;\n  RETURN jsonb_build_object('ok', true, 'status', 'ended', 'other_id', CASE WHEN p_actor = v_row.from_user_id THEN v_row.to_user_id ELSE v_row.from_user_id END);\nEND;\n$$;\n\nCREATE OR REPLACE FUNCTION public.kyora_affinity_preferences(p_actor TEXT, p_public BOOLEAN, p_requests BOOLEAN)\nRETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$\nBEGIN\n  UPDATE public.users SET affinity_public = p_public, affinity_requests_enabled = p_requests WHERE id = p_actor;\n  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Profil tidak ditemukan.'); END IF;\n  RETURN jsonb_build_object('ok', true, 'public', p_public, 'requests_enabled', p_requests);\nEND;\n$$;\n\nREVOKE ALL ON FUNCTION public.kyora_affinity_request(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;\nREVOKE ALL ON FUNCTION public.kyora_affinity_decide(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;\nREVOKE ALL ON FUNCTION public.kyora_affinity_cancel(TEXT, UUID) FROM PUBLIC, anon, authenticated;\nREVOKE ALL ON FUNCTION public.kyora_affinity_end(TEXT, UUID) FROM PUBLIC, anon, authenticated;\nREVOKE ALL ON FUNCTION public.kyora_affinity_preferences(TEXT, BOOLEAN, BOOLEAN) FROM PUBLIC, anon, authenticated;\nGRANT EXECUTE ON FUNCTION public.kyora_affinity_request(TEXT, TEXT, TEXT) TO service_role;\nGRANT EXECUTE ON FUNCTION public.kyora_affinity_decide(TEXT, UUID, BOOLEAN) TO service_role;\nGRANT EXECUTE ON FUNCTION public.kyora_affinity_cancel(TEXT, UUID) TO service_role;\nGRANT EXECUTE ON FUNCTION public.kyora_affinity_end(TEXT, UUID) TO service_role;\nGRANT EXECUTE ON FUNCTION public.kyora_affinity_preferences(TEXT, BOOLEAN, BOOLEAN) TO service_role;\n\nNOTIFY pgrst, 'reload schema';\n";

const SKEMA_TEMAN = `
SELECT pg_advisory_xact_lock(20261209);
CREATE TABLE IF NOT EXISTS public.friendships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  addressee_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'removed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(), updated_at TIMESTAMPTZ NOT NULL DEFAULT now(), closed_at TIMESTAMPTZ,
  CHECK (requester_id <> addressee_id)
);
CREATE INDEX IF NOT EXISTS friendships_requester_idx ON public.friendships(requester_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS friendships_addressee_idx ON public.friendships(addressee_id, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS friendships_open_pair_idx ON public.friendships
  (LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id)) WHERE status IN ('pending', 'accepted');
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.friendships FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.kyora_friend_request(p_actor TEXT, p_target TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id UUID;
BEGIN
  IF p_actor = p_target THEN RETURN jsonb_build_object('ok', false, 'error', 'Kamu tidak bisa berteman dengan akun sendiri.'); END IF;
  PERFORM id FROM public.users WHERE id IN (p_actor, p_target) ORDER BY id FOR UPDATE;
  IF (SELECT count(*) FROM public.users WHERE id IN (p_actor, p_target)) <> 2 THEN RETURN jsonb_build_object('ok', false, 'error', 'Akun tidak ditemukan.'); END IF;
  IF EXISTS (SELECT 1 FROM public.friendships WHERE LEAST(requester_id, addressee_id) = LEAST(p_actor, p_target)
      AND GREATEST(requester_id, addressee_id) = GREATEST(p_actor, p_target) AND status IN ('pending', 'accepted')) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman atau pertemanan sudah ada.');
  END IF;
  INSERT INTO public.friendships(requester_id, addressee_id) VALUES (p_actor, p_target) RETURNING id INTO v_id;
  RETURN jsonb_build_object('ok', true, 'id', v_id);
EXCEPTION WHEN unique_violation THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman atau pertemanan sudah ada.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_decision(p_actor TEXT, p_id UUID, p_accept BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.friendships%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.'); END IF;
  IF v_row.addressee_id <> p_actor OR v_row.status <> 'pending' THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.'); END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.requester_id, v_row.addressee_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.'); END IF;
  IF v_row.addressee_id <> p_actor OR v_row.status <> 'pending' THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.'); END IF;
  UPDATE public.friendships SET status = CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END,
    updated_at = now(), closed_at = CASE WHEN p_accept THEN NULL ELSE now() END WHERE id = p_id;
  RETURN jsonb_build_object('ok', true, 'status', CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END, 'other_id', v_row.requester_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_cancel(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_other TEXT;
BEGIN
  UPDATE public.friendships SET status = 'cancelled', updated_at = now(), closed_at = now()
    WHERE id = p_id AND requester_id = p_actor AND status = 'pending' RETURNING addressee_id INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'other_id', v_other);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_remove(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.friendships%ROWTYPE; v_other TEXT;
BEGIN
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.'); END IF;
  IF v_row.status <> 'accepted' OR p_actor NOT IN (v_row.requester_id, v_row.addressee_id) THEN RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.'); END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.requester_id, v_row.addressee_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.'); END IF;
  IF v_row.status <> 'accepted' OR p_actor NOT IN (v_row.requester_id, v_row.addressee_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  UPDATE public.friendships SET status = 'removed', updated_at = now(), closed_at = now()
    WHERE id = p_id AND status = 'accepted'
    RETURNING CASE WHEN requester_id = p_actor THEN addressee_id ELSE requester_id END INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'other_id', v_other);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_requires_friend()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM id FROM public.users WHERE id IN (NEW.from_user_id, NEW.to_user_id) ORDER BY id FOR SHARE;
  IF NEW.status IN ('pending', 'accepted') AND NOT EXISTS (
    SELECT 1 FROM public.friendships WHERE status = 'accepted'
      AND LEAST(requester_id, addressee_id) = LEAST(NEW.from_user_id, NEW.to_user_id)
      AND GREATEST(requester_id, addressee_id) = GREATEST(NEW.from_user_id, NEW.to_user_id)
  ) THEN RAISE EXCEPTION 'Berteman dulu sebelum meminta atau menerima Afinitas.'; END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS affinity_requires_friend ON public.affinity_relationships;
CREATE TRIGGER affinity_requires_friend BEFORE INSERT OR UPDATE OF status ON public.affinity_relationships
  FOR EACH ROW EXECUTE FUNCTION public.kyora_affinity_requires_friend();

CREATE OR REPLACE FUNCTION public.kyora_chat_requires_friend()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.kind = 'chat' THEN
    PERFORM id FROM public.users WHERE id IN (NEW.user_id, NEW.from_id) ORDER BY id FOR SHARE;
    IF NOT EXISTS (
      SELECT 1 FROM public.friendships WHERE status = 'accepted'
        AND LEAST(requester_id, addressee_id) = LEAST(NEW.user_id, NEW.from_id)
        AND GREATEST(requester_id, addressee_id) = GREATEST(NEW.user_id, NEW.from_id)
    ) THEN RAISE EXCEPTION 'Tambahkan pengguna ini sebagai teman sebelum mengirim chat pribadi.'; END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS chat_requires_friend ON public.inbox;
CREATE TRIGGER chat_requires_friend BEFORE INSERT OR UPDATE OF body ON public.inbox
  FOR EACH ROW EXECUTE FUNCTION public.kyora_chat_requires_friend();

REVOKE ALL ON FUNCTION public.kyora_friend_request(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_decision(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_cancel(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_remove(TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_friend_request(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_decision(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_cancel(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_remove(TEXT, UUID) TO service_role;
NOTIFY pgrst, 'reload schema';
`;

let skemaTemanSiap: Promise<void> | null = null;

function siapkanSkemaTeman(): Promise<void> {
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) return Promise.resolve();
  skemaTemanSiap ??= (async () => {
    const db = postgres(dbUrl, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_TEMAN);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaTemanSiap = null;
    throw e;
  });
  return skemaTemanSiap;
}

const SKEMA_SYNC = `
SELECT pg_advisory_xact_lock(20261208);
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS dev_tag_style   TEXT NOT NULL DEFAULT '';
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS admin_tag_style TEXT NOT NULL DEFAULT '';
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS avatar_frame    TEXT NOT NULL DEFAULT '';
-- Gaya badge PREMIUM milik Developer/admin yang juga membeli Premium (terpisah dari badge peran).
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_tag_style TEXT NOT NULL DEFAULT '';
-- Peringkat papan skor (Leaderboard). 0 = bukan top 3; 1..3 = posisi di papan.
-- Nilainya DIHITUNG SERVER setiap kali leaderboard dimuat, jadi bila pengguna turun dari
-- top 1 ke top 2, kolomnya otomatis berubah menjadi 2 — dan bingkai/tag yang sedang dipakai
-- ikut berganti menjadi versi peringkat itu (lihat fungsi perbaruiPeringkatPapan).
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_level_rank INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_donor_rank INTEGER NOT NULL DEFAULT 0;
-- Peringkat Leaderboard Giveaway (total hari Premium yang dibagikan). 0 = bukan top 3.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_giveaway_rank INTEGER NOT NULL DEFAULT 0;
-- Aktivitas publik: komentar & riwayat tonton boleh dilihat orang lain di halaman profil.
-- Pemilik akun bisa mematikannya; bawaannya terbuka.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS activity_public BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS public.anime_mal (
  anime_slug TEXT        PRIMARY KEY,
  mal_id     INTEGER,
  durasi     INTEGER,
  judul      TEXT        NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.anime_mal ADD COLUMN IF NOT EXISTS durasi INTEGER;

CREATE TABLE IF NOT EXISTS public.skip_times (
  id             UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
  anime_slug     TEXT             NOT NULL,
  episode_number TEXT             NOT NULL DEFAULT '',
  op_start       DOUBLE PRECISION,
  op_end         DOUBLE PRECISION,
  ed_start       DOUBLE PRECISION,
  ed_end         DOUBLE PRECISION,
  sumber         TEXT             NOT NULL DEFAULT 'aniskip',
  updated_at     TIMESTAMPTZ      NOT NULL DEFAULT now(),
  UNIQUE (anime_slug, episode_number)
);
CREATE INDEX IF NOT EXISTS skip_times_slug_idx ON public.skip_times (anime_slug, episode_number);

CREATE TABLE IF NOT EXISTS public.skip_seek_samples (
  id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  anime_slug     TEXT        NOT NULL,
  episode_number TEXT        NOT NULL DEFAULT '',
  dari           INTEGER     NOT NULL,
  ke             INTEGER     NOT NULL,
  user_id        TEXT        NOT NULL DEFAULT '',
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS skip_seek_samples_ep_idx ON public.skip_seek_samples (anime_slug, episode_number, created_at DESC);

ALTER TABLE public.anime_mal         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.skip_times        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.skip_seek_samples ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.anime_mal         FROM anon, authenticated;
REVOKE ALL ON public.skip_times        FROM anon, authenticated;
REVOKE ALL ON public.skip_seek_samples FROM anon, authenticated;

DO $$
DECLARE c_name text;
BEGIN
  SELECT conname INTO c_name
  FROM pg_constraint
  WHERE conrelid = 'public.global_messages'::regclass
    AND contype = 'c'
    AND pg_get_constraintdef(oid) ILIKE '%body%';
  IF c_name IS NOT NULL THEN
    EXECUTE format('ALTER TABLE public.global_messages DROP CONSTRAINT %I', c_name);
  END IF;
  ALTER TABLE public.global_messages
    ADD CONSTRAINT global_messages_body_check CHECK (char_length(body) BETWEEN 1 AND 2000);
EXCEPTION WHEN undefined_table THEN
  NULL;
END $$;

DO $$
BEGIN
  REVOKE ALL ON public.user_xp FROM anon, authenticated;
EXCEPTION WHEN undefined_table THEN
  NULL;
END $$;

ALTER TABLE IF EXISTS public.inbox           ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
ALTER TABLE IF EXISTS public.global_messages ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;

NOTIFY pgrst, 'reload schema';
`;

let skemaSyncSiap: Promise<void> | null = null;

function siapkanSkemaSync(): Promise<void> {
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) return Promise.resolve();
  skemaSyncSiap ??= (async () => {
    const db = postgres(dbUrl, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_SYNC);
      await db.unsafe(SKEMA_AFINITAS);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaSyncSiap = null;
    throw e;
  });
  return skemaSyncSiap;
}


/**
 * Skema push: kolom `device_id` pada device_tokens dan tabel log idempotensi per-event
 * (`push_event_log`) supaya satu event tidak pernah dikirim dua kali walau cron/endpoint
 * dipanggil ulang atau berjalan bersamaan.
 */
const SKEMA_PUSH = `
SELECT pg_advisory_xact_lock(20270105);
ALTER TABLE IF EXISTS public.device_tokens ADD COLUMN IF NOT EXISTS device_id TEXT NOT NULL DEFAULT '';
CREATE TABLE IF NOT EXISTS public.push_event_log (
  event_key  text PRIMARY KEY,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS push_event_log_created_idx ON public.push_event_log(created_at);
ALTER TABLE public.push_event_log ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.push_event_log;
REVOKE ALL ON public.push_event_log FROM anon, authenticated;
CREATE OR REPLACE FUNCTION public.kyora_claim_push_event(p_key TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.push_event_log(event_key) VALUES (p_key) ON CONFLICT (event_key) DO NOTHING;
  IF FOUND THEN RETURN jsonb_build_object('claimed', true); END IF;
  RETURN jsonb_build_object('claimed', false);
END;
$$;
REVOKE ALL ON FUNCTION public.kyora_claim_push_event(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_claim_push_event(TEXT) TO service_role;
NOTIFY pgrst, 'reload schema';
`;

let skemaPushSiap: Promise<void> | null = null;

function siapkanSkemaPush(): Promise<void> {
  const dbUrl = Deno.env.get("KYORA_DB_URL");
  if (!dbUrl) return Promise.resolve();
  skemaPushSiap ??= (async () => {
    const db = postgres(dbUrl, { max: 1, prepare: false });
    try {
      await db.unsafe(SKEMA_PUSH);
      await new Promise((r) => setTimeout(r, 1500));
    } finally {
      await db.end();
    }
  })().catch((e) => {
    skemaPushSiap = null;
    throw e;
  });
  return skemaPushSiap;
}

/**
 * Panggil PostgREST memakai service role key.
 *
 * Service role melewati Row Level Security, sama seperti role `postgres` yang dipakai backend
 * Node — jadi tabel tetap boleh tertutup rapat dari anon (lihat `backend/schema.sql`).
 */
async function rest(path: string, init: RequestInit = {}): Promise<Response> {
  return await fetch(`${REST_BASE}/${path}`, {
    // Tanpa batas waktu, satu PostgREST yang macet menahan permintaan app selamanya.
    signal: AbortSignal.timeout(15_000),
    ...init,
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
      ...((init.headers as Record<string, string>) ?? {}),
    },
  });
}

const REPR = { "Prefer": "return=representation", "Content-Type": "application/json" };
const MERGE = { Prefer: "resolution=merge-duplicates,return=representation" };

/**
 * Chat, komentar, riwayat, dan bookmark disimpan di sqld bila dua secret ini terisi; kalau
 * kosong, tetap di Postgres. Gangguan sqld sengaja tidak dialihkan ke Postgres supaya data
 * tidak tercecer di dua tempat.
 */
const SQLD_URL = Deno.env.get("KYORA_SQLD_URL") ?? "";
const SQLD_TOKEN = Deno.env.get("KYORA_SQLD_TOKEN") ?? "";
const sqldKlien = SQLD_URL && SQLD_TOKEN
  ? buatsqld({ url: SQLD_URL, token: SQLD_TOKEN, pg: (path) => rowsPostgrest(path) })
  : null;

// deno-lint-ignore no-explicit-any
async function rows<T = any>(path: string, init?: RequestInit): Promise<T[]> {
  if (sqldKlien?.mengurus(path)) return await sqldKlien.rows(path, init) as T[];
  return await rowsPostgrest<T>(path, init);
}

// deno-lint-ignore no-explicit-any
async function rowsPostgrest<T = any>(path: string, init?: RequestInit): Promise<T[]> {
  const res = await rest(path, init);
  const text = await res.text();
  if (!res.ok) throw new Error(text || `HTTP ${res.status}`);
  return text ? (JSON.parse(text) as T[]) : [];
}

// deno-lint-ignore no-explicit-any
async function rpcJson(name: string, payload: Record<string, unknown>): Promise<any> {
  const res = await rest(`rpc/${name}`, { method: "POST", body: JSON.stringify(payload) });
  const text = await res.text();
  if (!res.ok) throw new Error(text || `RPC ${name} gagal`);
  return text ? JSON.parse(text) : {};
}

const batasAfinitas = (kind: string) => kind === "partner" ? 1 : 5;
const namaJenisAfinitas = (kind: string) => ({
  partner: "pasangan",
  friend: "sahabat",
  sibling: "saudara",
  trusted: "orang kepercayaan",
} as Record<string, string>)[kind] ?? "hubungan";

// deno-lint-ignore no-explicit-any
async function penggunaAfinitas(ids: string[]): Promise<Map<string, any>> {
  const unik = [...new Set(ids.filter(Boolean))];
  if (!unik.length) return new Map();
  const found = await rows(
    `users?select=id,public_id,name,username,avatar_url,role,email,tag,is_developer,avatar_frame&` +
      `id=in.(${unik.map(enc).join(",")})&limit=${unik.length}`,
  );
  return new Map((found as any[]).map((u) => [String(u.id), u]));
}

async function idTeman(actor: string): Promise<Set<string>> {
  const relasi = await rows(
    `friendships?select=requester_id,addressee_id&status=eq.accepted&` +
      `or=(requester_id.eq.${enc(actor)},addressee_id.eq.${enc(actor)})&limit=500`,
  );
  // deno-lint-ignore no-explicit-any
  return new Set((relasi as any[]).map((r) =>
    String(r.requester_id) === actor ? String(r.addressee_id) : String(r.requester_id)
  ));
}

// deno-lint-ignore no-explicit-any
function bentukTeman(r: any, actor: string, users: Map<string, any>) {
  const otherId = String(r.requester_id) === actor ? String(r.addressee_id) : String(r.requester_id);
  const u = users.get(otherId) ?? {};
  return {
    id: String(r.id ?? ""),
    user_id: otherId,
    public_id: u.public_id ?? "",
    name: namaTampil(u) || "Pengguna",
    avatar_url: proxyAvatar(u.avatar_url),
    role: resolveRole(u.email, u.role),
    tag: u.tag ?? "",
    is_developer: isDeveloperRow(u),
    avatar_frame: bingkaiSah(u),
    status: String(r.status ?? ""),
    from_me: String(r.requester_id) === actor,
    created_at: ms(r.created_at),
  };
}

// deno-lint-ignore no-explicit-any
function bentukAfinitas(r: any, actor: string, users: Map<string, any>) {
  const otherId = String(r.from_user_id) === actor ? String(r.to_user_id) : String(r.from_user_id);
  const u = users.get(otherId) ?? {};
  return {
    id: String(r.id ?? ""),
    user_id: otherId,
    public_id: u.public_id ?? "",
    name: namaTampil(u) || "Pengguna",
    avatar_url: proxyAvatar(u.avatar_url),
    role: resolveRole(u.email, u.role),
    tag: u.tag ?? "",
    is_developer: isDeveloperRow(u),
    avatar_frame: bingkaiSah(u),
    kind: String(r.kind ?? ""),
    status: String(r.status ?? ""),
    from_me: String(r.from_user_id) === actor,
    created_at: ms(r.created_at),
    updated_at: ms(r.updated_at),
  };
}

// deno-lint-ignore no-explicit-any
async function kirimKabarAfinitas(userId: string, actorId: string, relationId: string, action: string, kind: string) {
  try {
    const actor = (await penggunaAfinitas([actorId])).get(actorId) ?? {};
    const name = namaTampil(actor) || "Pengguna Kyora";
    const label = namaJenisAfinitas(kind);
    const text = action === "request"
      ? `${name} mengajakmu menjalin hubungan sebagai ${label}.`
      : action === "accepted"
      ? `${name} menerima permintaan hubungan sebagai ${label}.`
      : action === "declined"
      ? `${name} menolak permintaan hubungan sebagai ${label}.`
      : `${name} mengakhiri hubungan sebagai ${label}.`;
    const labelBesar = label.charAt(0).toUpperCase() + label.slice(1);
    const judulPush = action === "request"
      ? `Ajakan jadi ${labelBesar}`
      : action === "accepted"
      ? `${labelBesar} diterima`
      : action === "declined"
      ? `Ajakan ${label} ditolak`
      : `Hubungan ${label} berakhir`;
    await pushKeUser(userId, judulPush, text, {
      jenis: "afinitas",
      aksi: action,
      kind,
      relasi: relationId,
      dari: actorId,
      event_id: `afinitas:${relationId}:${action}`,
      nama: name,
      avatar: proxyAvatar(actor.avatar_url),
      peran: resolveRole(actor.email, actor.role),
      bingkai: bingkaiSah(actor),
    });
  } catch (err) {
    console.error("[kyora] kabar afinitas gagal:", (err as Error).message);
  }
}

// deno-lint-ignore no-explicit-any
async function kirimKabarTeman(userId: string, actorId: string, relationId: string, action: string) {
  try {
    const actor = (await penggunaAfinitas([actorId])).get(actorId) ?? {};
    const name = namaTampil(actor) || "Pengguna Kyora";
    const text = action === "request"
      ? `${name} ingin menambahkanmu sebagai teman.`
      : action === "accepted"
      ? `${name} menerima permintaan pertemananmu.`
      : `${name} menolak permintaan pertemananmu.`;
    const judulPush = action === "request"
      ? "Permintaan teman baru"
      : action === "accepted"
      ? "Sekarang kalian berteman"
      : "Permintaan teman ditolak";
    await pushKeUser(userId, judulPush, text, {
      jenis: "friend",
      aksi: action,
      relasi: relationId,
      dari: actorId,
      event_id: `friend:${relationId}:${action}`,
      nama: name,
      avatar: proxyAvatar(actor.avatar_url),
      peran: resolveRole(actor.email, actor.role),
      bingkai: bingkaiSah(actor),
    });
  } catch (err) {
    console.error("[kyora] kabar teman gagal:", (err as Error).message);
  }
}


/* ------------------------------------------------------------------------- push (FCM) ---- */

/**
 * Notifikasi push lewat **Firebase Cloud Messaging HTTP v1**.
 *
 * Kredensial service account disimpan sebagai secret Postgres (tidak pernah ikut ke aplikasi):
 *   FIREBASE_PROJECT_ID · FIREBASE_CLIENT_EMAIL · FIREBASE_PRIVATE_KEY
 *
 * Alur: buat JWT (RS256) → tukar jadi access token OAuth → kirim pesan ke FCM.
 * Access token disimpan di memori selama ±50 menit supaya tidak menukar berulang kali.
 */
const FIREBASE_PROJECT_ID = Deno.env.get("FIREBASE_PROJECT_ID") ?? "";
const FIREBASE_CLIENT_EMAIL = Deno.env.get("FIREBASE_CLIENT_EMAIL") ?? "";
const FIREBASE_PRIVATE_KEY = (Deno.env.get("FIREBASE_PRIVATE_KEY") ?? "").replace(/\\n/g, "\n");
const FCM_SIAP = !!(FIREBASE_PROJECT_ID && FIREBASE_CLIENT_EMAIL && FIREBASE_PRIVATE_KEY);
const CRON_TOKEN = Deno.env.get("KYORA_CRON_TOKEN") ?? "";

let fcmTokenCache: { value: string; expMs: number } | null = null;

const b64url = (data: Uint8Array | string): string => {
  const teks = typeof data === "string"
    ? data
    : Array.from(data).map((b) => String.fromCharCode(b)).join("");
  return btoa(teks).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

function pemKePkcs8(pem: string): ArrayBuffer {
  const isi = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const bin = atob(isi);
  const buf = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);
  return buf.buffer;
}

/** Access token OAuth untuk Firebase (di-cache di memori). */
async function fcmAccessToken(): Promise<string | null> {
  if (!FCM_SIAP) return null;
  const now = Date.now();
  if (fcmTokenCache && fcmTokenCache.expMs > now + 60_000) return fcmTokenCache.value;

  try {
    const detik = Math.floor(now / 1000);
    const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
    const claims = b64url(JSON.stringify({
      iss: FIREBASE_CLIENT_EMAIL,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: detik,
      exp: detik + 3600,
    }));
    const unsigned = `${header}.${claims}`;

    const key = await crypto.subtle.importKey(
      "pkcs8",
      pemKePkcs8(FIREBASE_PRIVATE_KEY),
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const sig = new Uint8Array(
      await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)),
    );
    const jwt = `${unsigned}.${b64url(sig)}`;

    const res = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: jwt,
      }),
    });
    if (!res.ok) {
      console.error("[kyora] fcm token gagal:", res.status);
      return null;
    }
    const data = await res.json();
    if (!data?.access_token) return null;
    fcmTokenCache = {
      value: String(data.access_token),
      expMs: now + (Number(data.expires_in ?? 3600)) * 1000,
    };
    return fcmTokenCache.value;
  } catch (err) {
    console.error("[kyora] fcm token error:", (err as Error).message);
    return null;
  }
}

/**
 * Kirim satu pesan. `stale` = token perangkat sudah tidak berlaku dan perlu dihapus.
 *
 * Dua bentuk pengiriman, dan bedanya penting:
 *
 *  • **Pesan ber-notifikasi** (bawaan) — Android yang menggambar notifikasinya sendiri saat
 *    aplikasi di latar belakang. Dipakai untuk siaran (episode baru & rilis app), termasuk
 *    gambar/poster ([opsi.image]).
 *  • **Data saja** (`opsi.dataOnly`) — tidak ada bagian `notification`, jadi aplikasi yang
 *    menggambar notifikasinya lewat `onMessageReceived`. Dipakai untuk balasan komentar & pesan
 *    pribadi, supaya ikonnya bisa dibedakan dan notifikasi chat bisa punya tombol **Balas**.
 */
async function kirimFcm(
  perangkat: string,
  judul: string,
  isi: string,
  data: Record<string, string> = {},
  opsi: { dataOnly?: boolean; image?: string } = {},
): Promise<"ok" | "stale" | "gagal"> {
  const access = await fcmAccessToken();
  if (!access) return "gagal";
  try {
    // deno-lint-ignore no-explicit-any
    const message: any = { token: perangkat };
    if (opsi.dataOnly) {
      message.android = { priority: "high" };
      // Judul/isi ikut di data karena tidak ada bagian `notification` untuk membawanya.
      message.data = { ...data, title: judul, body: isi };
    } else {
      message.notification = { title: judul, body: isi };
      if (opsi.image) message.notification.image = opsi.image;
      message.data = data;
      message.android = {
        priority: "high",
        notification: { channel_id: "kyora_updates", color: "#8B5CF6" },
      };
    }
    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/messages:send`,
      {
        method: "POST",
        headers: { authorization: `Bearer ${access}`, "content-type": "application/json" },
        body: JSON.stringify({ message }),
      },
    );
    if (res.ok) return "ok";
    const teks = await res.text();
    if (res.status === 404 || /UNREGISTERED|NOT_FOUND|INVALID_ARGUMENT/i.test(teks)) return "stale";
    console.error("[kyora] fcm gagal:", res.status, teks.slice(0, 180));
    return "gagal";
  } catch (err) {
    console.error("[kyora] fcm error:", (err as Error).message);
    return "gagal";
  }
}

/**
 * Klaim idempotensi per-event. Mengembalikan `true` bila event belum pernah dikirim.
 * Bila tabel/DB bermasalah, notifikasi tetap diizinkan (fail-open) supaya tidak mati.
 */
async function klaimEventPush(eventKey: string): Promise<boolean> {
  if (!eventKey) return true;
  try {
    await siapkanSkemaPush();
    const hasil = await rpcJson("kyora_claim_push_event", { p_key: eventKey });
    return hasil?.claimed === true;
  } catch (err) {
    console.error("[kyora] klaim event push gagal:", (err as Error).message);
    return true;
  }
}

/** Lepas klaim event supaya pengiriman yang gagal total bisa dicoba lagi pada scan berikutnya. */
async function lepasEventPush(eventKey: string): Promise<void> {
  if (!eventKey) return;
  try {
    await rows(`push_event_log?event_key=eq.${enc(eventKey)}`, { method: "DELETE" });
  } catch { /* abaikan */ }
}

/**
 * Kirim ke semua perangkat yang mengaktifkan notifikasi. Token mati ikut dibersihkan.
 * Token unik (dideduplikasi) supaya satu perangkat tidak menerima pesan yang sama dua kali.
 * Bila `data.event_id` diisi, event diklaim dulu di `push_event_log` agar idempoten.
 */
async function kirimKeSemua(
  judul: string,
  isi: string,
  data: Record<string, string> = {},
  image = "",
  dataOnly = false,
): Promise<{ perangkat: number; terkirim: number; dibersihkan: number; dilewati?: boolean }> {
  const eventKey = String(data?.event_id ?? "").trim();
  if (eventKey && !(await klaimEventPush(eventKey))) {
    return { perangkat: 0, terkirim: 0, dibersihkan: 0, dilewati: true };
  }
  try {
    const daftar = await rows("device_tokens?select=token&enabled=is.true&limit=2000");
    // Dedup token: baris ganda / token sama tidak boleh menghasilkan dua notifikasi.
    const tokenUnik = new Set<string>();
    for (const r of daftar) {
      const token = String(r?.token ?? "").trim();
      if (token) tokenUnik.add(token);
    }
    let terkirim = 0;
    let dibersihkan = 0;
    for (const token of tokenUnik) {
      const hasil = await kirimFcm(token, judul, isi, data, { image, dataOnly });
      if (hasil === "ok") terkirim++;
      if (hasil === "stale") {
        await rows(`device_tokens?token=eq.${enc(token)}`, { method: "DELETE" });
        dibersihkan++;
      }
    }
    if (eventKey && terkirim === 0 && tokenUnik.size > 0 && dibersihkan < tokenUnik.size) {
      await lepasEventPush(eventKey);
    }
    return { perangkat: tokenUnik.size, terkirim, dibersihkan };
  } catch (err) {
    if (eventKey) await lepasEventPush(eventKey);
    throw err;
  }
}

/**
 * Kirim notifikasi ke **semua perangkat satu pengguna**.
 *
 * Dipakai untuk kabar yang memang ditujukan ke orang tertentu: komentar yang dibalas dan pesan
 * pribadi (**bukan** Chat Global). Token yang sudah tidak berlaku ikut dibersihkan.
 *
 * Sejak notifikasi disatukan, kolom `enabled` adalah **sakelar induk** untuk SEMUA kabar Kyora
 * (episode/rilis DAN balasan). Jadi penyaring di sini memakai `enabled` — bukan `reply_push`
 * yang kini hanya cerminan dari `enabled` (dijaga demi kompatibilitas aplikasi lama).
 *
 * Sengaja tidak pernah melempar: notifikasi bersifat tambahan, tidak boleh menggagalkan aksi
 * utamanya (mengirim komentar atau pesan).
 */
async function pushKeUser(
  userId: string,
  judul: string,
  isi: string,
  data: Record<string, string> = {},
  opsi: { dataOnly?: boolean; image?: string; klaimKey?: string } = {},
): Promise<{ perangkat: number; terkirim: number; dibersihkan: number; dilewati?: boolean }> {
  if (!FCM_SIAP || !userId) return { perangkat: 0, terkirim: 0, dibersihkan: 0 };
  // Klaim idempotensi bisa lebih spesifik dari event_id yang dilihat klien (mis. per user),
  // supaya dedup di perangkat tetap per peristiwa, bukan per penerima.
  const eventKey = String(opsi.klaimKey ?? data?.event_id ?? "").trim();
  if (eventKey && !(await klaimEventPush(eventKey))) {
    return { perangkat: 0, terkirim: 0, dibersihkan: 0, dilewati: true };
  }
  try {
    const daftar = await rows(
      `device_tokens?select=token&enabled=is.true&user_id=eq.${enc(userId)}&limit=50`,
    );
    const tokenUnik = new Set<string>();
    for (const r of daftar) {
      const token = String(r?.token ?? "").trim();
      if (token) tokenUnik.add(token);
    }
    let terkirim = 0;
    let dibersihkan = 0;
    for (const token of tokenUnik) {
      // Bawaan `dataOnly`: aplikasi yang menggambar notifikasi ini, supaya ikonnya sesuai
      // (balasan/chat) dan notifikasi chat bisa memuat tombol Balas. Kabar update judul
      // memakai pesan ber-notifikasi + poster (sistem yang menggambar saat app di latar).
      const hasil = await kirimFcm(token, judul, isi, data, {
        dataOnly: opsi.dataOnly ?? true,
        image: opsi.image ?? "",
      });
      if (hasil === "ok") terkirim++;
      if (hasil === "stale") {
        await rows(`device_tokens?token=eq.${enc(token)}`, { method: "DELETE" });
        dibersihkan++;
      }
    }
    if (eventKey && terkirim === 0 && tokenUnik.size > 0 && dibersihkan < tokenUnik.size) {
      await lepasEventPush(eventKey);
    }
    return { perangkat: tokenUnik.size, terkirim, dibersihkan };
  } catch (err) {
    if (eventKey) await lepasEventPush(eventKey);
    console.error("[kyora] push ke pengguna gagal:", (err as Error).message);
    return { perangkat: 0, terkirim: 0, dibersihkan: 0 };
  }
}

/**
 * ID pemilik aplikasi (Developer utama) dari daftar `OWNER_EMAILS`.
 *
 * Dipakai untuk mengirim notifikasi "ada permintaan baru" ke pemilik, tanpa perlu tahu
 * email mana yang benar-benar sudah pernah masuk.
 */
async function idPemilik(): Promise<string> {
  const daftar = [...OWNER_EMAILS].map((e) => e.trim().toLowerCase()).filter(Boolean);
  if (!daftar.length) return "";
  try {
    const found = await rows(
      `users?select=id,email&email=in.(${daftar.map((e) => enc(e)).join(",")})&limit=5`,
    );
    return String(found[0]?.id ?? "");
  } catch {
    return "";
  }
}

/**
 * Kabari Developer utama bahwa ada pengguna yang mau membeli Premium.
 *
 * Dua tahap:
 *  • `checkout` — pengguna membuka QRIS paket (calon pembeli). Dibatasi 1× per 10 menit per
 *    pengguna supaya tidak membanjiri notifikasi kalau ia gonta-ganti paket.
 *  • `bukti`    — bukti bayar sudah dikirim; transaksi menunggu verifikasi di Panel Transaksi.
 *
 * Sama seperti notifikasi permintaan admin: tidak pernah menggagalkan aksi pembeli.
 */
const kabarCheckoutTerakhir = new Map<string, number>();
async function kabarkanPembelianPremium(
  who: Identity,
  tahap: "checkout" | "bukti",
  namaPaket: string,
  nominal: number,
  idTransaksi = "",
): Promise<void> {
  try {
    const sub = await idPemilik();
    if (!sub || sub === who.sub) return;
    if (tahap === "checkout") {
      const kini = Date.now();
      const terakhir = kabarCheckoutTerakhir.get(who.sub) ?? 0;
      if (kini - terakhir < 10 * 60 * 1000) return;
      kabarCheckoutTerakhir.set(who.sub, kini);
    }
    // deno-lint-ignore no-explicit-any
    const baris = (await rows<any>(
      `users?select=id,name,username,avatar_url,avatar_frame,tag,is_developer&id=eq.${enc(who.sub)}&limit=1`,
    ))[0];
    const nama = baris ? namaTampil(baris) : (who.name || "Pengguna");
    const rupiah = "Rp" + Number(nominal || 0).toLocaleString("id-ID");
    const judul = tahap === "checkout"
      ? "Ada yang mau beli Premium"
      : "Transaksi Premium menunggu verifikasi";
    const isi = tahap === "checkout"
      ? `${nama} sedang membuka pembayaran paket ${namaPaket} (${rupiah}).`
      : `${nama} mengirim bukti bayar paket ${namaPaket} (${rupiah}). Buka Panel Transaksi untuk memverifikasi.`;
    await pushKeUser(sub, judul, isi.slice(0, 180), {
      jenis: "premium_trx",
      tahap,
      dari: who.sub,
      event_id: `premium:${tahap}:${idTransaksi || who.sub}`,
      ...(baris ? dataPengirim(baris, "") : {}),
    });
  } catch (err) {
    console.error("[kyora] notifikasi pembelian premium gagal:", (err as Error).message);
  }
}

/**
 * Kabari Developer utama bahwa ada permintaan admin yang menunggu persetujuan.
 *
 * Notifikasi ini **tidak boleh** menggagalkan permintaan yang sudah tersimpan: kegagalan FCM
 * hanya dicatat di log. Tanpa ini, admin mengira permintaannya gagal padahal sudah masuk antrean.
 */
async function kabarkanPermintaanBaru(
  who: Identity,
  kind: "admin" | "ban" | "unban",
  targetName: string,
  detail = "",
): Promise<void> {
  try {
    const sub = await idPemilik();
    if (!sub || sub === who.sub) return;
    const aksi = kind === "admin"
      ? "mengangkat admin"
      : kind === "ban"
      ? "memblokir akun"
      : "mencabut blokir";
    const judul = kind === "admin"
      ? "Permintaan angkat admin"
      : kind === "ban"
      ? "Permintaan blokir akun"
      : "Permintaan cabut blokir";
    const isi = `${who.name || who.email} ${aksi} ${targetName}${detail ? ` · ${detail}` : ""}`;
    await pushKeUser(sub, judul, isi.slice(0, 180), {
      jenis: "staff_request",
      kind,
      dari: who.sub,
      // Pengajuan yang sama dalam satu menit dihitung satu kabar (ketuk ganda / retry).
      event_id: `staff_request:${kind}:${who.sub}:${targetName}:${Math.floor(Date.now() / 60000)}`,
    });
  } catch (err) {
    console.error("[kyora] notifikasi permintaan admin gagal:", (err as Error).message);
  }
}


/**
 * Nama yang ditampilkan ke orang lain: username kalau ada, kalau tidak nama akun. Satu fungsi
 * untuk semua tempat supaya nama selalu sama di chat, notifikasi, dan daftar — dan tidak pernah
 * jatuh ke alamat email.
 */
// deno-lint-ignore no-explicit-any
const namaTampil = (u: any): string =>
  String(u?.username ?? "").trim() || String(u?.name ?? "").trim() || "Pengguna";

/**
 * Identitas pengirim yang ikut di notifikasi chat, supaya aplikasi bisa menggambar foto dengan
 * bingkai dan lencananya. Semua nilai FCM harus berupa teks.
 */
// deno-lint-ignore no-explicit-any
function dataPengirim(row: any, peran: string): Record<string, string> {
  const developer = row?.is_developer === true ||
    String(row?.tag ?? "").trim().toLowerCase() === "developer";
  return {
    nama: namaTampil(row),
    avatar: String(proxyAvatar(row?.avatar_url) ?? ""),
    bingkai: bingkaiSah(row),
    peran: developer ? "developer" : (peran === "admin" ? "admin" : ""),
    label: String(row?.tag ?? ""),
  };
}

/**
 * Kirim notifikasi ke setiap orang yang di-tag (`@handle`) dalam sebuah pesan.
 *
 * Hanya akun yang SUDAH mengatur handle yang bisa ditemukan. `bolehMenerima` (opsional) menyaring
 * penerima, mis. Chat Clan hanya untuk sesama anggota clan. Pengirim sendiri dan id di
 * `kecuali` dilewati. Tidak pernah melempar — notifikasi tidak boleh menggagalkan kirim pesan.
 */
async function kirimPushTag(opsi: OpsiPushTag): Promise<void> {
  try {
    const handles = ambilTagDariTeks(opsi.teks);
    const balasKe = opsi.balasKe && opsi.balasKe !== opsi.pengirim.sub ? opsi.balasKe : "";
    if (!handles.length && !balasKe) return;
    // deno-lint-ignore no-explicit-any
    const ditemukan: any[] = handles.length
      ? await rows(
        `users?select=id,handle&handle=in.(${handles.map(enc).join(",")})&limit=${MAKS_TAG_PER_PESAN}`,
      )
      : [];
    let tujuan = ditemukan
      .map((u) => String(u.id))
      .filter((id) => id && id !== opsi.pengirim.sub && !opsi.kecuali?.has(id));
    // Pemilik pesan yang dibalas cukup dapat satu kabar, walau juga di-tag.
    if (balasKe && !tujuan.includes(balasKe)) tujuan.push(balasKe);
    if (opsi.bolehMenerima && tujuan.length) {
      const sah = await opsi.bolehMenerima(tujuan);
      tujuan = tujuan.filter((id) => sah.has(id));
    }
    if (!tujuan.length) return;
    const t = opsi.teks.trim();
    const cuplikan = t.startsWith("#stk ") ? "Mengirim stiker"
      : t.startsWith("#img") ? (t.split("\n").slice(1).join(" ").trim().slice(0, 150) || "Mengirim sebuah foto")
      : t.slice(0, 150);
    const nama = namaTampil(opsi.pengirim.row);
    await Promise.all(tujuan.map((uid) =>
      pushKeUser(
        uid,
        uid === balasKe
          ? `${nama} membalas pesanmu di ${opsi.namaTempat}`
          : `${nama} menyebutmu di ${opsi.namaTempat}`,
        cuplikan,
        {
          jenis: "tag_chat",
          aksi: uid === balasKe ? "balas" : "",
          lokasi: opsi.lokasi,
          // `room` dipakai pelacak notifikasi yang sudah ada; untuk clan berisi id clan.
          room: opsi.tempatId,
          dari: opsi.pengirim.sub,
          // Satu tag = satu push per orang, walau permintaan kirim diulang.
          event_id: `tag_${opsi.lokasi}:${opsi.pesanId}:${uid}`,
          pesan: opsi.pesanId,
          ...dataPengirim(opsi.pengirim.row, opsi.pengirim.peran),
        },
      )
    ));
  } catch (err) {
    console.error("[kyora] push tag gagal:", (err as Error).message);
  }
}

/**
 * Mode katalog yang dipindai kabar update-nya, beserta awalan slug bookmark-nya.
 * Slug bookmark non-anime memang disimpan bertanda mode oleh klien (`dh--`, `mg--`,
 * `mw--`, `mh--`), jadi pencocokan bookmark cukup memakai slug bertanda itu.
 */
const MODE_UPDATE: Array<{ mode: string; akar: string; prefix: string; label: string; komik: boolean }> = [
  { mode: "anime", akar: CATALOG_PATH, prefix: "", label: "Anime", komik: false },
  { mode: "donghua", akar: DONGHUA_PATH, prefix: "dh--", label: "Donghua", komik: false },
  { mode: "manga", akar: `${KOMIK_PATH}/manga`, prefix: "mg--", label: "Manga", komik: true },
  { mode: "manhwa", akar: `${KOMIK_PATH}/manhwa`, prefix: "mw--", label: "Manhwa", komik: true },
  { mode: "manhua", akar: `${KOMIK_PATH}/manhua`, prefix: "mh--", label: "Manhua", komik: true },
];

/**
 * Pemindaian berkala: cek episode/chapter baru semua mode katalog, lalu rilis aplikasi baru.
 *
 * Sumber update adalah daftar `ongoing` penyedia katalog per mode. Penanda unik tiap
 * episode/chapter adalah `episode_slug`/`latest_chapter_slug` — atau `<slug>#<label>`
 * bila kosong. Penanda yang belum pernah terlihat dikirim **hanya ke user yang
 * mem-bookmark judul itu** (dulu broadcast anime ke semua perangkat), menghormati sakelar
 * notifikasi per perangkat (`device_tokens.enabled`, lewat `pushKeUser`), dan diklaim
 * per user di `push_event_log` supaya episode/chapter yang sama tidak pernah spam.
 * Payload membawa `mode` + `slug` bertanda mode supaya ketukan membuka detail mode itu
 * dan kabarnya masuk lonceng aplikasi.
 *
 * Baseline per mode disimpan di `push_state.last_updates_by_mode`. Mode yang belum punya
 * baseline (pertama kali setelah fitur ini) hanya dicatat tanpa notifikasi, supaya tidak
 * memunculkan rentetan kabar lama. Anime memakai `last_episodes` lama sebagai baseline
 * awal dan tetap menuliskannya untuk kompatibilitas rollback.
 */
async function pushScan() {
  if (!FCM_SIAP) return { error: "fcm_belum_dikonfigurasi" };
  await siapkanSkemaPush().catch(() => {});

  const stateRows = await rows("app_settings?select=value&key=eq.push_state");
  // deno-lint-ignore no-explicit-any
  const state: any = stateRows[0]?.value ?? {};
  const baselinePerMode: Record<string, string[]> =
    state.last_updates_by_mode && typeof state.last_updates_by_mode === "object"
      ? state.last_updates_by_mode
      : {};
  // `last_episodes` adalah baseline anime warisan; `last_updates` yang lebih lama lagi
  // berisi id update (bukan penanda episode) sehingga tidak bisa dipakai sebagai baseline.
  const baselineAnimeLama: string[] = Array.isArray(state.last_episodes) ? state.last_episodes : [];

  /** Penanda unik satu episode/chapter. */
  // deno-lint-ignore no-explicit-any
  const penanda = (x: any, komik: boolean): string => {
    const eps = String((komik ? x?.latest_chapter_slug : x?.episode_slug) ?? "").trim();
    if (eps) return eps;
    const slug = String(x?.slug ?? "").trim();
    const label = String((komik ? x?.latest_chapter : x?.episode) ?? "").trim();
    return slug ? `${slug}#${label}` : "";
  };

  // 1) Ambil daftar ongoing semua mode sejajar; kegagalan satu mode tidak menjatuhkan mode lain
  //    dan baseline mode itu dipertahankan apa adanya.
  const hasilMode = await Promise.all(MODE_UPDATE.map(async (m) => {
    // deno-lint-ignore no-explicit-any
    let terbaru: any[] | null = null;
    try {
      // Tanpa `source` (penyebab 404 sejak API privat) dan tanpa `key` di query: kunci
      // dikirim lewat header `X-API-Key`, sama seperti proksi katalog.
      const url = new URL(`${CATALOG_BASE}${m.akar}/ongoing`);
      url.searchParams.set("page", "1");
      const res = await fetch(url, {
        signal: AbortSignal.timeout(15_000),
        headers: {
          accept: "application/json",
          "user-agent": "Kyora/1.0 (Android)",
          ...(CATALOG_KEY ? { "X-API-Key": CATALOG_KEY } : {}),
        },
      });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const data = await res.json();
      terbaru = Array.isArray(data?.data) ? data.data : [];
    } catch (err) {
      console.error(`[kyora] scan katalog ${m.mode} gagal:`, (err as Error).message);
    }
    const punyaBaseline = Array.isArray(baselinePerMode[m.mode]) ||
      (m.mode === "anime" && baselineAnimeLama.length > 0);
    const sebelumnya: string[] = Array.isArray(baselinePerMode[m.mode])
      ? baselinePerMode[m.mode]
      : (m.mode === "anime" ? baselineAnimeLama : []);
    const dilihat = new Set(sebelumnya);
    const ids: string[] = [];
    // deno-lint-ignore no-explicit-any
    const baru: any[] = [];
    for (const item of terbaru ?? []) {
      const p = penanda(item, m.komik);
      if (!p || !String(item?.slug ?? "").trim()) continue;
      ids.push(p);
      if (dilihat.has(p)) continue;
      dilihat.add(p);
      baru.push(item);
    }
    return { ...m, terbaru, punyaBaseline, sebelumnya, ids, baru };
  }));

  // 2) Kumpulkan update yang akan dikabarkan (maks 5 per mode per pemindaian) lalu cari
  //    siapa saja yang mem-bookmark judul-judul itu dalam satu query.
  const dikabarkan = hasilMode.flatMap((m) =>
    m.punyaBaseline && m.terbaru !== null
      ? m.baru.slice(0, 5).map((item) => ({ m, item, slugTanda: `${m.prefix}${String(item.slug).trim()}` }))
      : []
  );
  const pengikut = new Map<string, string[]>();
  if (dikabarkan.length) {
    const slugs = [...new Set(dikabarkan.map((d) => d.slugTanda))];
    try {
      const baris = await rows(
        `bookmarks?select=user_id,anime_slug&anime_slug=in.(${slugs.map(enc).join(",")})&limit=10000`,
      );
      for (const r of baris) {
        const slug = String(r?.anime_slug ?? "");
        const uid = String(r?.user_id ?? "");
        if (!slug || !uid) continue;
        const daftar = pengikut.get(slug) ?? [];
        if (!daftar.includes(uid)) daftar.push(uid);
        pengikut.set(slug, daftar);
      }
    } catch (err) {
      // Bookmark tidak terbaca: jangan broadcast sebagai cadangan — kabar dilewati
      // pemindaian ini, baseline tetap maju supaya tidak menumpuk.
      console.error("[kyora] baca bookmark untuk kabar update gagal:", (err as Error).message);
    }
  }

  let updateBaru = 0;
  let penerima = 0;
  for (const { m, item, slugTanda } of dikabarkan) {
    const tujuan = pengikut.get(slugTanda) ?? [];
    if (!tujuan.length) continue;
    const label = String((m.komik ? item?.latest_chapter : item?.episode) ?? "").trim();
    const judulJudul = String(item?.title ?? m.label);
    const judul = m.komik ? `Chapter baru · ${judulJudul}` : `Episode baru · ${judulJudul}`;
    const isi = label
      ? `${label} sudah bisa ${m.komik ? "dibaca" : "ditonton"} di Kyora`
      : `${m.komik ? "Chapter" : "Episode"} terbaru sudah bisa ${m.komik ? "dibaca" : "ditonton"} di Kyora`;
    const poster = String(item?.poster ?? "");
    const p = penanda(item, m.komik);
    let adaTerkirim = false;
    for (const uid of tujuan) {
      const hasil = await pushKeUser(
        uid,
        judul,
        isi,
        {
          jenis: "update",
          mode: m.mode,
          // Slug bertanda mode: klien membuka detail katalog yang benar dari slug ini.
          slug: slugTanda,
          episode: label,
          episode_slug: `${m.prefix}${p}`,
          // Event kanonik per episode/chapter (dedup di perangkat + lonceng);
          // klaim server per user supaya pengiriman ulang tidak spam penerima yang sama.
          event_id: `update:${m.mode}:${p}`,
          image: poster,
        },
        { dataOnly: false, image: poster, klaimKey: `update:${m.mode}:${p}:${uid}` },
      );
      if (!hasil.dilewati && hasil.terkirim > 0) {
        penerima++;
        adaTerkirim = true;
      }
    }
    if (adaTerkirim) updateBaru++;
  }

  // 3) Rilis aplikasi baru (tetap broadcast: berlaku untuk semua perangkat).
  let versiTerbaru = "";
  try {
    await refreshReleaseIfStale();
    const rel = await rows("app_settings?select=value&key=eq.update");
    versiTerbaru = String((rel[0]?.value as any)?.version ?? "");
  } catch { /* abaikan */ }

  let rilisBaru = false;
  const versiLama = String(state.last_version ?? "");
  if (versiTerbaru && versiLama && versiTerbaru !== versiLama) {
    const hasil = await kirimKeSemua(
      `Kyora ${versiTerbaru} sudah tersedia`,
      "Buka Kyora untuk memasang pembaruannya.",
      { jenis: "app", versi: versiTerbaru, event_id: `app:${versiTerbaru}` },
    );
    if (!hasil.dilewati) rilisBaru = true;
  }

  // Simpan baseline per mode (maks 500 penanda terakhir per mode: gabungan lama + halaman
  // sekarang, supaya item yang sempat keluar halaman 1 tidak dianggap baru saat muncul lagi).
  const baselineBaru: Record<string, string[]> = {};
  for (const m of hasilMode) {
    baselineBaru[m.mode] = m.terbaru === null
      ? m.sebelumnya.slice(0, 500)
      : [...new Set([...m.ids, ...m.sebelumnya])].slice(0, 500);
  }
  const stateBaru = {
    last_updates_by_mode: baselineBaru,
    // Cermin baseline anime untuk rollback ke backend lama.
    last_episodes: baselineBaru.anime ?? [],
    last_version: versiTerbaru || versiLama,
    updated_at: new Date().toISOString(),
  };
  await rows("app_settings?on_conflict=key", {
    method: "POST",
    headers: MERGE,
    body: JSON.stringify({ key: "push_state", value: stateBaru, updated_at: new Date().toISOString() }),
  });

  const mediaBersih = await sapuMediaYatim(true).catch(() => ({ global: 0, clan: 0, yatim: 0 }));
  const kedaluwarsaChat = await sapuKedaluwarsaChat().catch(() => ({ dm: 0, media: 0, rujukan: 0, bukti: 0, lain: 0, feedback: 0 }));

  return {
    id_dilihat: hasilMode.reduce((n, m) => n + m.ids.length, 0),
    update_baru: updateBaru,
    penerima,
    // Nama lama dipertahankan untuk pemantau/cron yang membaca balasan ini.
    anime_baru: updateBaru,
    rilis_baru: rilisBaru,
    versi: versiTerbaru,
    media_dibersihkan: mediaBersih,
    kedaluwarsa_chat: kedaluwarsaChat,
  };
}

/** Cegah dua pemindaian berjalan bersamaan di instance yang sama (klaim event tetap menjaga lintas instance). */
let pushScanAktif: Promise<unknown> | null = null;
function pushScanSekali(): Promise<unknown> {
  if (pushScanAktif) return pushScanAktif;
  pushScanAktif = pushScan().finally(() => { pushScanAktif = null; });
  return pushScanAktif;
}

/* ------------------------------------------------------------------------------ pemeran ---- */

/** Ambil baris pengguna dari `sub` (Google subject) yang dikirim aplikasi. */
// deno-lint-ignore no-explicit-any
async function actor(sub: string | null | undefined): Promise<any | null> {
  if (!sub) return null;
  const found = await rows(`users?select=id,email,name,role,added_by&id=eq.${enc(sub)}`);
  return found[0] ?? null;
}

// deno-lint-ignore no-explicit-any
const actorIsAdmin = (a: any) => !!a && resolveRole(a.email, a.role) === "admin";
// deno-lint-ignore no-explicit-any
const actorIsOwner = (a: any) =>
  !!a && OWNER_EMAILS.has(String(a.email ?? "").trim().toLowerCase());

/**
 * Developer utama punya Kyrstal tak terbatas, tetapi fungsi SQL (donasi clan, dll.) mengecek saldo
 * asli di `user_kyrstal`. Baris dipastikan ada, lalu saldo dinaikkan HANYA sebesar kekurangannya
 * (`butuh`), jadi saldo tidak membengkak dan `total_didapat` tidak disentuh.
 */
async function lengkapiSaldoDevUtama(userId: string, butuh: number): Promise<void> {
  if (!userId || !Number.isFinite(butuh) || butuh < 1) return;
  await dbGift(async (tx) => {
    await tx`INSERT INTO public.user_kyrstal (user_id) VALUES (${userId}) ON CONFLICT (user_id) DO NOTHING`;
    await tx`UPDATE public.user_kyrstal SET saldo = ${butuh}, updated_at = now()
              WHERE user_id = ${userId} AND saldo < ${butuh}`;
  });
}

/**
 * Siapa yang boleh membuka panel Developer: pemilik asli, ATAU admin yang diberi akses oleh
 * pemilik (`is_developer`). Pemberian akses itu hanya bisa dilakukan pemilik.
 */
async function bolehPanel(who: Identity): Promise<boolean> {
  if (OWNER_EMAILS.has(who.email.trim().toLowerCase())) return true;
  const found = await rows(`users?select=email,is_developer&id=eq.${enc(who.sub)}&limit=1`);
  return isDeveloperRow(found[0]);
}

/**
 * Siapa yang boleh membuka **Panel Admin**: Developer, ATAU admin biasa.
 *
 * Dipakai untuk endpoint yang memang bagian kerja admin (lihat pengguna, mengangkat admin,
 * memblokir/membuka blokir pengguna). Endpoint sensitif lain tetap memakai `bolehPanel`
 * (Developer saja).
 */
async function bolehPanelAdmin(who: Identity): Promise<boolean> {
  if (await bolehPanel(who)) return true;
  const baris = await rows(`users?select=role&id=eq.${enc(who.sub)}&limit=1`);
  return baris[0]?.role === "admin";
}

/**
 * Aksi yang boleh berlaku **seketika**: pemilik asli atau Developer (akses panel).
 *
 * Selain mereka — yaitu admin biasa — tindakan mengangkat admin, memblokir, dan mencabut
 * blokir dicatat sebagai permintaan dan menunggu persetujuan di Panel Developer.
 */
async function bolehLangsung(who: Identity): Promise<boolean> {
  if (OWNER_EMAILS.has(who.email.trim().toLowerCase())) return true;
  const found = await rows(`users?select=email,is_developer,tag&id=eq.${enc(who.sub)}&limit=1`);
  return isDeveloperRow(found[0]);
}

/** Pemilik (Developer asli) selalu dianggap punya akses panel. */
// deno-lint-ignore no-explicit-any
const isDeveloperRow = (r: any): boolean =>
  OWNER_EMAILS.has(String(r?.email ?? "").trim().toLowerCase()) ||
  r?.is_developer === true ||
  String(r?.tag ?? "").trim().toLowerCase() === "developer";

/**
 * Bingkai foto hanya berlaku selama pemiliknya masih admin/Developer. Baris lama yang masih
 * menyimpan `avatar_frame` setelah adminnya dicabut tidak ikut dikirim.
 */
// deno-lint-ignore no-explicit-any
const bingkaiSah = (u: any): string => {
  if (resolveRole(u?.email, u?.role) === "admin" || isDeveloperRow(u)) return String(u?.avatar_frame ?? "");
  // Pengguna biasa: hanya border hasil gacha Kyrstal (dipasang lewat /kyrstal/equip, yang cek kepemilikan).
  const raw = String(u?.avatar_frame ?? "");
  const nc = ambilNc(raw);
  const ncSah = nc && SEMUA_WARNA_NAMA.has(nc.slice(3)) ? nc : "";
  const [dasar, ...sisa] = raw.trim().toLowerCase().split(",").map((x) => x.trim());
  if (!SEMUA_BORDER_BISA_DIPASANG.has(dasar)) return ncSah;
  // Imortal boleh membawa warna kustom: `gi001,w=RRGGBB-RRGGBB-RRGGBB-RRGGBB`. Token lain dibuang.
  if (dasar === ID_IMORTAL) {
    const w = sisa.find((t) => TOKEN_WARNA_IMORTAL.test(t));
    if (w) return gabungNc(`${dasar},${w}`, ncSah);
  }
  return gabungNc(dasar, ncSah);
};

/** Email yang berhak menjadi admin karena diatur di sisi server (bukan karena klaim klien). */
const isPrivilegedEmail = (email: string | null | undefined): boolean => {
  const e = String(email ?? "").trim().toLowerCase();
  return !!e && (OWNER_EMAILS.has(e) || ADMIN_EMAILS.has(e));
};

/* ---------------------------------------------------------------------- saringan kata ---- */

/**
 * Kata kasar yang tidak diizinkan di komentar.
 *
 * Cara pencocokannya sengaja longgar, karena orang menulis kata kasar dengan berbagai cara:
 *   • huruf besar/kecil diabaikan ("AnJing"),
 *   • pemisah dibuang ("a n j i n g", "anj1ng", "anj!ng"),
 *   • huruf yang diulang dipadatkan ("anjiiing" → "anjing").
 *
 * Untuk kata pendek yang berisiko salah tangkap (mis. "asu", "tai", "cok"), pencocokannya hanya
 * dilakukan pada kata utuh — kalau tidak, kata biasa seperti "kaus" atau "pantai" akan ikut
 * tertolak. Tambahkan kata baru di sini bila perlu; daftar ini dipakai server, jadi klien tidak
 * bisa melewatinya.
 */
const KATA_KASAR: readonly string[] = [
  // Indonesia
  // Catatan saat menambah kata: pencocokan dilakukan PER KATA (sesudah awalan/akhiran wajar
  // dilepas), jadi "babi" tidak ikut menangkap "babinsa". Jangan pula menambahkan kata yang bisa
  // muncul di dalam kata wajar \u2014 mis. "peler" ikut tertangkap di "peleraian", dan "meki" di
  // "mekanisme". Karena itu keduanya sengaja tidak ada di daftar.
  "anjing", "anjg", "anjir", "anjay", "ajg", "anjrot", "bangsat", "bangsad", "bgst", "bajingan",
  "kontol", "kntl", "memek", "mmk", "ngentot", "ngentod", "ngentd", "entot", "pepek",
  "titit", "pukimak", "kimak", "jancok", "jancuk", "jembut", "kampret", "keparat", "goblok",
  "gblk", "tolol", "idiot", "bego", "dungu", "sialan", "keparat", "monyet", "babi", "taik",
  "brengsek", "setan", "lonte", "sundal", "jablay",
  // Inggris
  "fuck", "fck", "fuk", "shit", "bitch", "bastard", "asshole", "dickhead", "motherfucker",
  "pussy", "cunt", "whore", "slut", "nigger",
];

/** Kata pendek: hanya cocok bila berdiri sendiri sebagai kata utuh ("asupan" aman). */
const KATA_KASAR_PENDEK: readonly string[] = ["asu", "tai", "cok", "anj", "telk", "sex", "tolo"];

/** Karakter tak terlihat yang dipakai untuk memecah kata supaya lolos saringan. */
// deno-lint-ignore no-control-regex
const TAK_TERLIHAT = /[\u200B-\u200F\u202A-\u202E\u2060-\u2064\uFEFF]/g;

/**
 * Samakan angka & simbol yang lazim dipakai untuk mengelabui saringan.
 *
 * Inilah celah yang paling sering dipakai: "4njing", "k0nt0l", "b4ngs4t", "anj1ng". Dulu hurufnya
 * tidak pernah disamakan, jadi semua variasi berangka lolos begitu saja.
 */
const samakanGaya = (s: string): string =>
  s
    .toLowerCase()
    .replace(TAK_TERLIHAT, "")
    .replace(/0/g, "o")
    .replace(/[1|!]/g, "i")
    .replace(/3/g, "e")
    .replace(/[4@]/g, "a")
    .replace(/[5$]/g, "s")
    .replace(/6/g, "g")
    .replace(/7/g, "t")
    .replace(/8/g, "b")
    .replace(/9/g, "g");

/** Bentuk pembanding satu kata: pemisah dibuang, huruf ganda dipadatkan ("anjingg" \u2192 "anjing"). */
const padatKata = (s: string): string =>
  s.toLowerCase().replace(/[^a-z0-9]/g, "").replace(/(.)\1+/g, "$1");

/** Daftar dalam bentuk pembanding \u2014 dihitung sekali saja, bukan tiap pesan. */
const KATA_NORMAL: readonly string[] = [...new Set(KATA_KASAR.map(padatKata))];
const KATA_NORMAL_PENDEK: readonly string[] = [...new Set(KATA_KASAR_PENDEK.map(padatKata))];

/* ------------------------------------------------------------ filter Chat Global ---- */

/**
 * Filter kata kasar Chat Global yang bisa diatur **admin dan Developer**.
 *
 * Pengaturannya disimpan di `app_settings` dengan kunci `chat_filter`:
 *     {
 *       "enabled": true,           // nyala/matikan saringan tambahan
 *       "extra_words": ["kata1"],  // kata tambahan di luar daftar bawaan
 *       "disabled_base": ["asu"]   // kata BAWAAN yang dimatikan admin/Developer
 *     }
 *
 * • Daftar bawaan (`KATA_KASAR` + `KATA_KASAR_PENDEK`) **ditampilkan di aplikasi** dan tiap
 *   katanya bisa dimatikan lewat `disabled_base` — selain itu semuanya tetap aktif.
 * • `extra_words` dicocokkan dengan logika yang sama (per kata utuh, imbuhan dilepas, huruf
 *   berulang dipadatkan), jadi "b4b1" atau "babi nyalu" tetap tertangkap tanpa salah
 *   menangkap "babinsa".
 *
 * Cache 30 detik agar perubahan pengaturan terasa cepat tanpa menambah beban database
 * tiap pesan.
 */
let saringanCache: { nilai: { enabled: boolean; normal: string[]; pendek: string[] }; at: number } | null = null;

async function saringanChat(): Promise<{ enabled: boolean; normal: string[]; pendek: string[] }> {
  if (saringanCache && Date.now() - saringanCache.at < 30_000) return saringanCache.nilai;
  let enabled = true;
  const tambahan: string[] = [];
  const tambahanPendek: string[] = [];
  const dimatikan = new Set<string>();
  try {
    const found = await rows("app_settings?select=value&key=eq.chat_filter&limit=1");
    // deno-lint-ignore no-explicit-any
    const nilai = (found[0] as any)?.value;
    if (nilai && typeof nilai === "object") {
      enabled = nilai.enabled !== false;
      // `words` dipakai versi pertama fitur — tetap diterima sebagai alias agar nilai lama
      // tidak hilang maknanya.
      const ekstra = Array.isArray(nilai.extra_words)
        ? nilai.extra_words
        : Array.isArray(nilai.words)
        ? nilai.words
        : [];
      const hilang = Array.isArray(nilai.disabled_base) ? nilai.disabled_base : [];
      for (const k of hilang) {
        const padat = padatKata(String(k ?? ""));
        if (padat) dimatikan.add(padat);
      }
      for (const k of ekstra) {
        const padat = padatKata(String(k ?? ""));
        if (!padat) continue;
        // Kata pendek (≤4 huruf) hanya boleh dicocokkan sebagai kata utuh — sama seperti
        // daftar bawaan, supaya tidak salah menangkap kata wajar.
        if (padat.length <= 4) tambahanPendek.push(padat);
        else tambahan.push(padat);
      }
    }
  } catch {
    // Pengaturan gagal dibaca → pakai perilaku bawaan (aktif, daftar bawaan penuh).
  }
  const nilai = {
    enabled,
    normal: [...KATA_NORMAL.filter((k) => !dimatikan.has(k)), ...tambahan],
    pendek: [...KATA_NORMAL_PENDEK.filter((k) => !dimatikan.has(k)), ...tambahanPendek],
  };
  saringanCache = { nilai, at: Date.now() };
  return nilai;
}

/** Bersihkan cache saringan — dipanggil setelah pengaturan chat_filter disimpan. */
const lupakanCacheSaringan = () => {
  saringanCache = null;
};

/**
 * Nilai `chat_filter` utuh untuk aplikasi: pengaturan tersimpan digabung daftar kata
 * bawaan, supaya Panel bisa menampilkannya dan admin/Developer bisa memilih kata bawaan
 * mana yang dimatikan.
 */
function nilaiChatFilter(tersimpan: unknown): Record<string, unknown> {
  const nilai = tersimpan && typeof tersimpan === "object" && !Array.isArray(tersimpan)
    ? tersimpan as Record<string, unknown>
    : {};
  const ekstra = Array.isArray(nilai.extra_words)
    ? nilai.extra_words
    : Array.isArray(nilai.words)
    ? nilai.words
    : [];
  return {
    enabled: nilai.enabled !== false,
    extra_words: ekstra,
    disabled_base: Array.isArray(nilai.disabled_base) ? nilai.disabled_base : [],
    base_words: KATA_KASAR,
    base_words_short: KATA_KASAR_PENDEK,
  };
}

/** Imbuhan yang dilepas sebelum membandingkan: "menganjing" / "anjingnya" \u2192 "anjing". */
const AWALAN: readonly string[] = [
  "meng", "meny", "menge", "men", "mem", "me", "peng", "pem", "pen", "per", "di", "ter", "ber",
  "ke", "se",
];
const AKHIRAN: readonly string[] = ["nya", "kah", "lah", "ku", "mu", "kan", "an", "in", "i"];

function cariKataKasar(text: string): string | null {
  return cariKataKasarDengan(text, KATA_NORMAL, KATA_NORMAL_PENDEK);
}

/** Versi [cariKataKasar] dengan daftar kata dinamis — dipakai filter Chat Global yang bisa diatur. */
function cariKataKasarDengan(
  text: string,
  normal: readonly string[],
  pendek: readonly string[],
): string | null {
  const kata = samakanGaya(text).split(/[^a-z0-9]+/).filter(Boolean).map(padatKata);
  for (const t of kata) {
    const k = kataTerlarangDengan(t, normal, pendek);
    if (k) return k;
  }
  const semua = [...normal, ...pendek];
  for (let i = 0; i < kata.length; i++) {
    if (kata[i].length > 4) continue;
    let akhir = i;
    while (akhir < kata.length && kata[akhir].length <= 4) akhir++;
    for (let x = i; x < akhir; x++) {
      let gabung = "";
      for (let y = x; y < Math.min(akhir, x + 6); y++) {
        gabung += kata[y];
        if (semua.includes(gabung)) return gabung;
      }
    }
    i = akhir;
  }
  return null;
}

/** Kembalikan kata terlarang yang cocok dengan satu kata, atau `null` bila kata itu wajar. */
function kataTerlarang(kata: string): string | null {
  return kataTerlarangDengan(kata, KATA_NORMAL, KATA_NORMAL_PENDEK);
}

/** Versi [kataTerlarang] dengan daftar kata dinamis. */
function kataTerlarangDengan(
  kata: string,
  normal: readonly string[],
  pendek: readonly string[],
): string | null {
  const kandidat = new Set<string>([kata]);
  for (const a of AWALAN) {
    if (kata.startsWith(a) && kata.length > a.length + 2) kandidat.add(kata.slice(a.length));
  }
  for (const t of [...kandidat]) {
    for (const b of AKHIRAN) {
      if (t.endsWith(b) && t.length > b.length + 2) kandidat.add(t.slice(0, -b.length));
    }
  }
  for (const k of normal) if (kandidat.has(k)) return k;
  for (const k of pendek) if (kandidat.has(k)) return k;
  return null;
}

/**
 * Kembalikan kata kasar yang ditemukan, atau `null` bila teks bersih.
 *
 * Dua tahap, dan urutannya penting:
 *  1. **Per kata** \u2014 inilah yang membuat "babinsa" atau "begonia" tidak ikut tertangkap.
 *  2. **Gabungan pecahan pendek** \u2014 hanya untuk tulisan yang sengaja dipecah ("a n j i n g",
 *     "an-jing", "k.o.n.t.o.l"). Di sini pencocokan persis dipakai, bukan "mengandung", supaya
 *     kalimat wajar tidak ikut kena.
 *
 * Dipakai server sebelum menyimpan \u2014 jadi meskipun klien dilewati (mis. dengan mengubah APK),
 * teks berkata kasar tetap tidak masuk.
 */
function rapikanCuplikan(raw: string | null | undefined): string {
  const t = String(raw ?? "").trim();
  if (!t) return "";
  if (t.startsWith("#stk ")) return "Mengirim stiker";
  if (t.startsWith("#imgs") || t.startsWith("#img ")) return "📷 Foto";
  if (/^https?:\/\/\S+$/i.test(t)) return "📷 Foto";
  return t.slice(0, 160);
}

/** Jeda antar komentar dari satu pengguna (detik). Mencegah spam dan perang komentar. */
const JEDA_KOMENTAR_DETIK = 12;

/**
 * Jeda antar pergantian **nama tampilan, foto profil, dan background**: sekali per 24 jam
 * per kolom. Dihitung server supaya tidak bisa dilewati dengan memanggil API langsung.
 */
const JEDA_GANTI_PROFIL_MS = 24 * 60 * 60 * 1000;

/** Nama lama untuk jeda nama — nilainya kini 24 jam (sama dengan foto & background). */
const JEDA_GANTI_NAMA_MS = JEDA_GANTI_PROFIL_MS;

/* ------------------------------------------------------------------ tag @username ---- */
/** Nama tag (handle) baru boleh diganti lagi setelah 7 hari. Pertama kali mengatur: bebas. */
/** Panjang maksimal bio profil. */
const MAKS_BIO = 160;
const JEDA_GANTI_HANDLE_MS = 7 * 24 * 60 * 60 * 1000;
/** Nama yang dicadangkan supaya tidak menyamar sebagai staf/sistem. */
const HANDLE_TERLARANG = new Set(["admin", "administrator", "developer", "dev", "kyora", "owner", "moderator", "mod", "system", "sistem", "everyone", "here", "all", "semua"]);

/** Sisa jeda ganti handle (ms); 0 = boleh. */
function sisaJedaHandle(nilai: unknown, sekarang = Date.now()): number {
  const at = nilai ? Date.parse(String(nilai)) : 0;
  if (!Number.isFinite(at) || at <= 0) return 0;
  return Math.max(0, at + JEDA_GANTI_HANDLE_MS - sekarang);
}

/** Teks sisa jeda handle: "X hari Y jam" / "Y jam" / "Y menit". */
function teksSisaHandle(ms: number): string {
  const hari = Math.floor(ms / 86_400_000);
  const jam = Math.floor((ms % 86_400_000) / 3_600_000);
  if (hari > 0) return `${hari} hari ${jam} jam`;
  return jam > 0 ? `${jam} jam` : `${Math.max(1, Math.floor(ms / 60_000))} menit`;
}

/** Batas komentar per episode: pengguna biasa 5, Premium/admin/Developer 15. */
const BATAS_KOMENTAR_GRATIS = 5;
const BATAS_KOMENTAR_PREMIUM = 15;

/** Kalimat sisa jeda: "X jam Y menit" (atau "Y menit" bila kurang dari sejam). */
function teksSisaJeda(ms: number): string {
  const jam = Math.floor(ms / 3_600_000);
  const menit = Math.floor((ms % 3_600_000) / 60_000);
  return jam > 0 ? `${jam} jam ${menit} menit` : `${Math.max(1, menit)} menit`;
}

/** Sisa jeda (ms) dari sebuah kolom `*_changed_at`; 0 = boleh diganti sekarang. */
function sisaJedaProfil(nilai: unknown, sekarang = Date.now()): number {
  const at = nilai ? Date.parse(String(nilai)) : 0;
  if (!Number.isFinite(at) || at <= 0) return 0;
  return Math.max(0, at + JEDA_GANTI_PROFIL_MS - sekarang);
}

/** Batas komentar per episode untuk akun ini (Premium/admin/Developer = 15). */
async function batasKomentarUntuk(userId: string, role: string): Promise<number> {
  return (await akunBerhakPremium(userId, role)) ? BATAS_KOMENTAR_PREMIUM : BATAS_KOMENTAR_GRATIS;
}

/**
 * Apakah akun ini berhak atas fitur Premium: masa aktif `premium_until` masih berjalan, ATAU
 * admin, ATAU Developer utama. Dipakai batas komentar dan background profil — sama dengan
 * server Node dan `KyoraRepo.punyaAksesPremium()` di aplikasi.
 */
async function akunBerhakPremium(userId: string, role: string): Promise<boolean> {
  if (role === "admin") return true;
  // deno-lint-ignore no-explicit-any
  const r = (await rows<any>(
    `users?select=email,role,is_developer,premium_until&id=eq.${enc(userId)}&limit=1`,
  ))[0];
  if (!r) return false;
  const premium = r.premium_until ? ms(r.premium_until) > Date.now() : false;
  return premium || resolveRole(r.email, r.role) === "admin" || isDeveloperRow(r);
}

/** Dari baris `users`: apakah background profil boleh ditampilkan (Premium aktif/admin/Developer). */
// deno-lint-ignore no-explicit-any
const bolehTampilBackground = (r: any): boolean =>
  (r.premium_until ? ms(r.premium_until) > Date.now() : false) ||
  resolveRole(r.email, r.role) === "admin" || isDeveloperRow(r);

/** Pesan penolakan bila akun non-Premium mencoba memasang/mengubah background profil. */
const PESAN_BACKGROUND_PREMIUM = "Background profil khusus Premium. Buka Premium untuk memasangnya.";

/** Jeda antar pesan chat pribadi (detik). Berlaku untuk semua orang, termasuk Developer. */
const JEDA_CHAT_DETIK = 5;

/**
 * Jeda khusus **foto**: setelah mengirim 2 foto dalam satu pesan, pengguna menunggu 1 menit
 * sebelum boleh mengirim foto lagi. Teks biasa tidak terpengaruh.
 */
const JEDA_FOTO_DETIK = 60;

/**
 * Jeda antar **masukan (feedback)** dari satu pengguna: 30 detik.
 *
 * Masukan dikirim langsung ke Developer, jadi tanpa jeda satu orang bisa membanjiri kotak
 * masuknya. Ditegakkan di server supaya tidak bisa dilewati dengan mengubah APK.
 */
const JEDA_FEEDBACK_DETIK = 30;

/** Frasa yang wajib diketik Developer untuk mengonfirmasi penghapusan seluruh data. */
const KONFIRMASI_HAPUS = "HAPUS DATA";

/** Jumlah gambar di dalam badan pesan (0 = tidak ada gambar). */
const fotoDalam = (text: string): number => {
  const t = text.trim();
  if (t.startsWith("#imgs ")) {
    return t.split("\n")[0].replace("#imgs ", "")
      .split("|").filter((u) => u.trim().startsWith("http")).length;
  }
  if (t.startsWith("#img ")) return 1;
  return 0;
};

/** Jumlah lampiran foto di badan pesan (semua bentuk URL, termasuk path relatif `/media/...`). */
const jumlahFotoPesan = (text: string): number => {
  const t = text.trim();
  if (t.startsWith("#imgs ")) {
    return t.split("\n")[0].slice("#imgs ".length).split("|").filter((u) => u.trim()).length;
  }
  if (t.startsWith("#img ")) return 1;
  return 0;
};

/**
 * Batas sesi aplikasi.
 *
 * Sejak Kyora v2 sesi **tidak pernah kedaluwarsa sendiri**: satu-satunya cara sesi berakhir adalah
 * pengguna menekan Keluar (atau akunnya diblokir). Nilai di bawah bukan masa berlaku, melainkan
 * batas praktis yang jauh ke depan — sehingga tidak ada lagi pengguna yang tiba-tiba diminta
 * masuk ulang hanya karena waktunya habis.
 */
const SESI_TAK_KEDALUWARSA = "2099-01-01T00:00:00.000Z";

/* -------------------------------------------------------------------------- identitas ---- */

/**
 * Cache token sesi (1 menit) supaya pemeriksaan sesi tidak menambah satu permintaan database pada
 * setiap panggilan aplikasi.
 */
const sesiCache = new Map<string, { id: Identity; expMs: number }>();

/** Identitas dari token sesi Kyora, atau `null` bila tidak ada / sudah kedaluwarsa. */
async function identityFromSession(token: string): Promise<Identity | null> {
  const cached = sesiCache.get(token);
  if (cached && cached.expMs > Date.now()) return cached.id;
  try {
    const found = await rows(
      `sessions?select=token,user_id,email,expires_at&token=eq.${enc(token)}&limit=1`,
    );
    const baris = found[0];
    if (!baris) return null;
    // `expires_at` kosong = sesi permanen (baris lama sebelum v2). Selain itu baru ditolak kalau
    // waktunya benar-benar sudah lewat.
    const adaBatas = baris.expires_at !== null && baris.expires_at !== undefined && baris.expires_at !== "";
    const sampai = adaBatas ? Date.parse(String(baris.expires_at)) : Number.POSITIVE_INFINITY;
    if (adaBatas && (!Number.isFinite(sampai) || sampai <= Date.now())) return null;
    // Nama & avatar diambil dari tabel pengguna supaya tetap segar.
    const profil = await rows(`users?select=name,avatar_url&id=eq.${enc(String(baris.user_id))}&limit=1`);
    const id: Identity = {
      sub: String(baris.user_id),
      email: String(baris.email ?? ""),
      name: String(profil[0]?.name ?? ""),
      avatar: String(profil[0]?.avatar_url ?? ""),
    };
    if (sesiCache.size > 500) sesiCache.clear();
    sesiCache.set(token, { id, expMs: sampai });
    return id;
  } catch (err) {
    // Gangguan sementara (jaringan/DB) BUKAN berarti "sesi tidak ada". Kalau error di sini
    // diubah menjadi null, permintaan akan dijawab 401 dan aplikasi menampilkan "sesi perlu
    // diperbarui" padahal sesinya sehat. Jadi error-nya dibiarkan naik supaya rute menjawab
    // 5xx (bisa dicoba ulang), bukan 401.
    console.error("[kyora] cek sesi gagal:", (err as Error).message);
    throw err;
  }
}

/** Identitas pengguna yang **sudah terbukti** — diambil dari ID token, bukan dari isi permintaan. */
interface Identity {
  sub: string;
  email: string;
  name: string;
  avatar: string;
}

/**
 * Cache hasil verifikasi per ID token. Satu token berlaku ±1 jam, jadi Google hanya dihubungi
 * sekali per token — bukan sekali per permintaan.
 */
const verifiedTokens = new Map<string, Identity & { expMs: number }>();

/**
 * Verifikasi ID token Google.
 *
 * Token diperiksa langsung ke Google (`tokeninfo`), sehingga tanda tangan RS256, masa berlaku,
 * dan penerbitnya (iss) divalidasi oleh Google sendiri. Yang masih harus kita periksa sendiri:
 *
 *   • `aud` harus sama dengan Client ID Web aplikasi ini — mencegah token milik aplikasi lain
 *     dipakai untuk masuk,
 *   • `email_verified` harus benar — email belum tentu terverifikasi,
 *   • `exp` belum lewat.
 *
 * Hasilnya: `sub`, `email`, dan `name` di bawah ini **tidak bisa dipalsukan klien**.
 */
async function verifyGoogleIdToken(idToken: string): Promise<Identity | null> {
  const cached = verifiedTokens.get(idToken);
  if (cached && cached.expMs > Date.now()) return cached;

  try {
    const res = await fetch(`https://oauth2.googleapis.com/tokeninfo?id_token=${enc(idToken)}`);
    if (!res.ok) return null;
    // deno-lint-ignore no-explicit-any
    const d: any = await res.json();

    if (String(d.aud ?? "") !== GOOGLE_CLIENT_ID) return null;
    if (d.email_verified !== true && d.email_verified !== "true") return null;
    const expMs = Number(d.exp) * 1000;
    if (!Number.isFinite(expMs) || expMs <= Date.now()) return null;
    if (!d.sub || !d.email) return null;

    const identity: Identity = {
      sub: String(d.sub),
      email: String(d.email),
      name: String(d.name ?? ""),
      avatar: String(d.picture ?? ""),
    };
    if (verifiedTokens.size > 500) verifiedTokens.clear();
    verifiedTokens.set(idToken, { ...identity, expMs });
    return identity;
  } catch {
    return null;
  }
}

/**
 * Identitas pemanggil, atau `null` bila tidak terbukti.
 *
 * Urutannya:
 *   1. header `x-google-id-token` → diverifikasi (satu-satunya jalur yang sah di produksi),
 *   2. header `x-kyora-test-actor` → **hanya** saat `KYORA_TEST_MODE=1` (pengujian lokal),
 *   3. mode kompatibilitas saat `KYORA_REQUIRE_GOOGLE=0`.
 *
 * Kalau header ID token ada tetapi tidak sah, permintaan **ditolak** — tidak pernah jatuh ke
 * jalur yang lebih lemah.
 */
async function identify(
  req: Request,
  legacySub?: string | null,
  legacyEmail?: string | null,
  legacyName?: string | null,
): Promise<Identity | null> {
  // 0. Panel terminal VPS: bertindak sebagai Developer utama.
  if (dariPanel(req)) return await identitasPanel();

  // 1. Token sesi Kyora — jalur utama, berlaku 30 hari dan tidak butuh Google sama sekali.
  const sesi = req.headers.get("x-kyora-session") ?? "";
  // Kegagalan saat *memeriksa* sesi (bukan "sesi tidak ditemukan") disimpan dulu: jalur Google
  // masih dicoba, dan kalau itu pun tidak ada, kesalahannya dilaporkan sebagai 5xx — bukan 401 —
  // supaya aplikasi tidak menyimpulkan "login perlu diulang" hanya karena gangguan sesaat.
  let errorSesi: unknown = null;
  if (sesi) {
    try {
      const dariSesi = await identityFromSession(sesi);
      if (dariSesi) return dariSesi;
    } catch (err) {
      errorSesi = err;
    }
  }

  // 2. ID token Google — tetap didukung (dipakai saat login dan oleh versi aplikasi lama).
  const idToken = req.headers.get("x-google-id-token") ?? "";
  if (idToken) {
    const dariGoogle = await verifyGoogleIdToken(idToken);
    if (dariGoogle) return dariGoogle;
  }

  // Sesi ada tetapi pemeriksaannya gagal, dan Google pun tidak bisa memastikan: ini bukan
  // "tidak login", melainkan gangguan di sisi server. Lempar supaya dijawab 5xx.
  if (errorSesi) throw errorSesi;

  if (TEST_MODE) {
    const raw = req.headers.get("x-kyora-test-actor") ?? "";
    if (raw) {
      const [sub, email, name] = raw.split("|");
      if (sub && email) return { sub, email, name: name ?? "", avatar: "" };
    }
  }

  if (!REQUIRE_GOOGLE && legacySub) {
    return { sub: String(legacySub), email: String(legacyEmail ?? ""), name: String(legacyName ?? ""), avatar: "" };
  }

  return null;
}

function dariPanel(req: Request): boolean {
  return PANEL_TOKEN.length >= 32 && samaRahasiaSync(req.headers.get("x-kyora-panel") ?? "", PANEL_TOKEN);
}

/** Akun pemilik yang sudah pernah login; `null` bila belum ada. */
async function identitasPanel(): Promise<Identity | null> {
  for (const email of OWNER_EMAILS) {
    const [u] = await rows(`users?select=id,email,name,avatar_url&email=eq.${enc(email)}&limit=1`);
    if (u) return { sub: String(u.id), email: String(u.email), name: String(u.name ?? ""), avatar: String(u.avatar_url ?? "") };
  }
  return null;
}

/** Sama seperti [identify], tetapi sekaligus menyentuh tabel `users` supaya barisnya ada. */
async function identifyAndSave(req: Request, legacy?: { sub?: string | null; email?: string | null; name?: string | null; avatar?: string | null }): Promise<{ id: Identity; row: any } | null> {
  const id = await identify(req, legacy?.sub, legacy?.email, legacy?.name);
  if (!id) return null;

  // Foto profil: jangan ditimpa foto akun Google setiap kali masuk.
  //
  // Dulu `avatar_url` selalu ditulis dari akun Google pada tiap login, sehingga foto yang
  // diunggah pengguna hilang begitu aplikasi dibuka ulang atau data aplikasi dihapus.
  // Sekarang foto yang tersimpan dipertahankan selama berbeda dari foto Google — artinya
  // pengguna pernah memilih fotonya sendiri.
  // Yang dianggap "foto Google" hanya foto dari ID token. `legacy.avatar` bisa berisi foto
  // yang BARU SAJA dipilih pengguna (lewat PUT /profile), jadi tidak boleh dipakai sebagai
  // pembanding — kalau dipakai, foto baru dianggap "bukan foto Google" dan nilai lama
  // dipertahankan, sehingga perubahan foto seolah dibatalkan.
  const bawaanGoogle = String(id.avatar || "").trim();
  let avatar = bawaanGoogle;
  const tersimpan = await rows(
    `users?select=avatar_url&id=eq.${enc(id.sub)}&limit=1`,
  );
  const lama = String(tersimpan[0]?.avatar_url ?? "").trim();
  if (lama && lama !== bawaanGoogle) avatar = lama;

  const saved = await upsertUser({
    id: id.sub,
    email: id.email,
    name: legacy?.name || id.name || id.email.split("@")[0],
    avatar_url: avatar,
  });
  return { id, row: saved };
}

/* ---------------------------------------------------------------------------------- ban ---- */

/** Satu baris pemblokiran. */
interface Ban {
  user_id: string;
  email: string;
  name: string;
  reason: string;
  until_ms: number;
  banned_by: string;
}

/**
 * Cache singkat hasil pemeriksaan ban.
 *
 * Pemeriksaan ini berjalan untuk setiap permintaan beridentitas, jadi hasilnya disimpan sebentar
 * (20 detik) agar tidak menambah satu permintaan database pada setiap panggilan. Jendela sesingkat
 * ini tetap membuat pencabutan ban terasa langsung.
 */
const banCache = new Map<string, { ban: Ban | null; at: number }>();
const BAN_CACHE_MS = 20_000;

/** Ban yang sedang berlaku untuk identitas ini, atau `null`. */
async function activeBan(who: { sub: string; email: string }): Promise<Ban | null> {
  const kunci = who.sub || who.email;
  const tersimpan = banCache.get(kunci);
  if (tersimpan && Date.now() - tersimpan.at < BAN_CACHE_MS) return tersimpan.ban;

  let hasil: Ban | null = null;
  try {
    // Dicari lewat id ATAU email: id Google bisa berubah bila pengguna mengganti akun, sedangkan
    // email adalah penanda yang stabil untuk "akun ini diblokir".
    const lewatId = await rows(`bans?select=*&user_id=eq.${enc(who.sub)}&limit=1`);
    const lewatEmail = lewatId[0]?.user_id
      ? []
      : await rows(`bans?select=*&email=eq.${enc(who.email.toLowerCase())}&limit=1`);
    const baris = lewatId[0] ?? lewatEmail[0] ?? null;
    // Pemilik aplikasi **tidak pernah** dianggap terblokir, walau ada baris lama di database.
    // Ini jaring pengaman terakhir supaya satu kesalahan tidak mengunci pemiliknya sendiri.
    if (baris && OWNER_EMAILS.has(String(baris.email ?? "").trim().toLowerCase())) {
      banCache.set(kunci, { ban: null, at: Date.now() });
      return null;
    }
    if (baris) {
      const sampai = Number(baris.until_ms ?? 0);
      // `until_ms = 0` berarti permanen; selain itu hanya berlaku sampai waktunya lewat.
      if (sampai === 0 || sampai > Date.now()) {
        hasil = {
          user_id: String(baris.user_id ?? ""),
          email: String(baris.email ?? ""),
          name: String(baris.name ?? ""),
          reason: String(baris.reason ?? ""),
          until_ms: sampai,
          banned_by: String(baris.banned_by ?? ""),
        };
      }
    }
  } catch {
    // Kalau pemeriksaan gagal (mis. tabel belum ada), permintaan TIDAK diblokir — lebih baik
    // membiarkan aplikasi jalan daripada mengunci semua orang karena satu kesalahan teknis.
    hasil = null;
  }
  banCache.set(kunci, { ban: hasil, at: Date.now() });
  return hasil;
}

/** Bersihkan cache ban setelah daftar diubah, supaya efeknya langsung terasa. */
const lupakanCacheBan = () => banCache.clear();

/* --------------------------------------------------------------------------------- rilis ---- */

/**
 * Baca rilis terbaru dari repo publik, lalu kembalikan nilainya untuk disimpan di pengaturan.
 *
 * `versionCode` diturunkan dari tag: 1.0 → 10000, 1.2.3 → 10203. Skema ini harus sama dengan
 * `major*10000 + minor*100 + patch` di `app/build.gradle.kts`; kalau berbeda, aplikasi akan
 * mengira ada pembaruan terus-menerus.
 */
/** `1.2.3` → `10203`. Skema ini harus sama dengan `versionCode` di `app/build.gradle.kts`. */
const versionCodeOf = (version: string): number => {
  const parts = version.split(".").map((n) => parseInt(n, 10) || 0);
  return (parts[0] ?? 0) * 10000 + (parts[1] ?? 0) * 100 + (parts[2] ?? 0);
};

/**
 * Jalur utama: API GitHub (paling akurat — termasuk asset dan catatan rilis).
 * Mengembalikan `null` bila ditolak (mis. kuota habis atau GitHub sedang bermasalah), supaya
 * pemanggil bisa memakai jalur cadangan.
 */
// deno-lint-ignore no-explicit-any
async function releaseFromApi(): Promise<any | null> {
  try {
    const res = await fetch(`https://api.github.com/repos/${RELEASE_REPO}/releases/latest`, {
      headers: {
        accept: "application/vnd.github+json",
        "user-agent": "Kyora/1.0",
        ...(GITHUB_TOKEN ? { authorization: `Bearer ${GITHUB_TOKEN}` } : {}),
      },
    });
    if (!res.ok) return null;

    // deno-lint-ignore no-explicit-any
    const rel: any = await res.json();
    const version = String(rel.tag_name ?? "").replace(/^v/i, "");
    // deno-lint-ignore no-explicit-any
    const asset = (rel.assets ?? []).find((a: any) =>
      String(a.name ?? "").toLowerCase().endsWith(".apk")
    );
    if (!version || !asset) return null;

    return {
      version,
      versionCode: versionCodeOf(version),
      url: asset.browser_download_url,
      notes: String(rel.body ?? "").slice(0, 2000),
      publishedAt: Date.parse(rel.published_at) || Date.now(),
      mandatory: true,
    };
  } catch {
    return null;
  }
}

/**
 * Jalur cadangan **tanpa kuota API GitHub**.
 *
 * Halaman `github.com/<repo>/releases/latest` mengalihkan ke alamat tag rilis terbaru
 * (mis. `.../releases/tag/v1.1`), dan alamat berkasnya berbentuk
 * `.../releases/download/v1.1/Kyora-1.1.apk` — keduanya di github.com, bukan api.github.com,
 * jadi tidak terhitung kuota 60/jam.
 *
 * Catatan rilis tidak tersedia di jalur ini, jadi catatan lama dipakai ulang bila versinya sama.
 */
// deno-lint-ignore no-explicit-any
async function releaseFromRedirect(
  previous?: { version: string; notes: string },
): Promise<any | null> {
  try {
    const res = await fetch(`https://github.com/${RELEASE_REPO}/releases/latest`, {
      redirect: "manual",
      headers: { "user-agent": "Kyora/1.0" },
    });
    const location = res.headers.get("location") ?? "";
    const tagRaw = location.split("/tag/")[1] ?? "";
    const tag = tagRaw.split(/[?#]/)[0];
    if (!tag) return null;

    const version = tag.replace(/^v/i, "");
    const url = `https://github.com/${RELEASE_REPO}/releases/download/${tag}/Kyora-${version}.apk`;

    // Pastikan berkasnya benar-benar ada (masih di github.com, tetap tanpa kuota API).
    const head = await fetch(url, {
      method: "HEAD",
      redirect: "manual",
      headers: { "user-agent": "Kyora/1.0" },
    });
    if (head.status >= 400) return null;

    return {
      version,
      versionCode: versionCodeOf(version),
      url,
      // Catatan hanya dipertahankan kalau versinya memang sama; kalau versi baru, catatan lama
      // akan menyesatkan.
      notes: previous && previous.version === version && previous.notes
        ? previous.notes
        : `Rilis ${version} — perbaikan dan peningkatan.`,
      publishedAt: Date.now(),
      mandatory: true,
    };
  } catch {
    return null;
  }
}

/** Rilis terbaru: API dulu, lalu jalur cadangan. */
// deno-lint-ignore no-explicit-any
async function fetchLatestRelease(
  previous?: { version: string; notes: string },
): Promise<any | null> {
  return (await releaseFromApi()) ?? (await releaseFromRedirect(previous));
}

/**
 * Segarkan info rilis kalau nilainya sudah lebih tua dari [RELEASE_REFRESH_MS].
 * Dipanggil dari `GET /settings`, jadi aplikasi selalu melihat rilis terbaru tanpa diminta.
 */
async function refreshReleaseIfStale(): Promise<void> {
  const found = await rows("app_settings?select=value,updated_at&key=eq.update");
  const updatedAt = found[0]?.updated_at ? Date.parse(found[0].updated_at) : 0;
  if (Number.isFinite(updatedAt) && Date.now() - updatedAt < RELEASE_REFRESH_MS) return;

  // Kalau jalur cadangan yang dipakai, catatan rilis lama dipakai ulang hanya bila versinya sama.
  const previous = {
    version: String(found[0]?.value?.version ?? ""),
    notes: String(found[0]?.value?.notes ?? ""),
  };
  const value = await fetchLatestRelease(previous);
  if (!value) return;
  await rows("app_settings?on_conflict=key", {
    method: "POST",
    headers: MERGE,
    body: JSON.stringify({ key: "update", value, updated_at: new Date().toISOString() }),
  });
}

/* ---------------------------------------------------------------------------------- user ---- */

// deno-lint-ignore no-explicit-any
const mapUser = (r: any) => ({
  id: r.id,
  // ID publik berupa angka — dipakai orang lain untuk mencari/menyebut akun ini.
  public_id: r.public_id ?? "",
  email: r.email,
  name: r.name ?? "",
  avatar_url: proxyAvatar(r.avatar_url),
  username: r.username ?? "",
  role: resolveRole(r.email, r.role),
  created_at: ms(r.created_at),
  // Kapan nama boleh diubah lagi (epoch ms). Developer Utama tidak dikenai jeda.
  name_change_available_at: OWNER_EMAILS.has(String(r.email ?? "").trim().toLowerCase())
    ? 0
    : (r.name_changed_at ? ms(r.name_changed_at) : 0) + JEDA_GANTI_NAMA_MS,
  // Label tampilan (mis. "Moderator") dan apakah ia boleh membuka panel Developer.
  // Bio singkat yang tampil di halaman profil.
  bio: r.bio ?? "",
  // Nama tag untuk @mention (kosong = belum diatur → belum bisa di-tag) dan kapan boleh diganti lagi.
  handle: r.handle ?? "",
  handle_change_available_at: OWNER_EMAILS.has(String(r.email ?? "").trim().toLowerCase())
    ? 0
    : (r.handle_changed_at ? ms(r.handle_changed_at) : 0) + JEDA_GANTI_HANDLE_MS,
  tag: r.tag ?? "",
  // Masa aktif Premium (epoch ms, 0 = tidak premium).
  premium_until: r.premium_until ? ms(r.premium_until) : 0,
  is_developer: isDeveloperRow(r),
  // Gaya pita tag DEVELOPER yang dipilih Developer (khusus pemilik asli).
  dev_tag_style: r.dev_tag_style ?? "",
  admin_tag_style: r.admin_tag_style ?? "",
  // Bingkai foto profil (khusus Developer & admin, diatur dari Panel Admin / Pengaturan profil).
  avatar_frame: bingkaiSah(r),
  // Peringkat Leaderboard (0 = bukan top 3). Aplikasi memetakannya menjadi bingkai & tag
  // peringkat — otomatis berganti bila posisi di papan berubah.
  leader_level_rank: Number(r.leader_level_rank) || 0, premium_aktif: premiumAktifDari(r.premium_until), premium_tag_style: r.premium_tag_style ?? "",
  leader_donor_rank: Number(r.leader_donor_rank) || 0, leader_giveaway_rank: Number(r.leader_giveaway_rank) || 0,
  ...badgeClanDari(r.id),
  // Background kartu profil (semua pengguna). Gambar/GIF diproksi supaya alamat penyimpanan
  // tidak bocor; video memakai URL asli karena pemutar butuh akses langsung (range request).
  // Khusus Premium/admin/Developer: bila masa aktif habis, background tidak lagi ditampilkan
  // (datanya tidak dihapus, jadi muncul lagi setelah Premium diperpanjang).
  background_url: !bolehTampilBackground(r)
    ? ""
    : r.background_type === "video"
    ? unproxyAvatar(String(r.background_url ?? ""))
    : proxyAvatar(r.background_url),
  background_blur: r.background_blur === true,
  background_type: r.background_type ?? "image",
  background_scale: Number(r.background_scale ?? 1) || 1,
  background_shift_x: Number(r.background_shift_x ?? 0) || 0,
  background_shift_y: Number(r.background_shift_y ?? 0) || 0,
  // Foto asli dari akun Google — dipakai tombol "hapus foto profil" untuk kembali ke bawaan.
  google_avatar: r.google_avatar ?? "",
});

/* ─────────────────────────────────────────────────── ID publik (1–9 digit) ──────────────── */

/**
 * ID publik Kyora.
 *
 * Aturan yang dipegang:
 *  • **Hanya angka**, tanpa nol di depan.
 *  • **Pemilik asli** selalu `99999` — tidak pernah berubah.
 *  • **Developer** (pemilik atau admin yang diberi akses panel) mendapat nomor pendek di
 *    rentang `9`–`99998` — mudah diingat dan disebut orang lain, juga tidak berubah.
 *  • **Pengguna biasa** mendapat nomor **berurutan sesuai urutan pendaftaran**: pengguna
 *    pertama `1`, kedua `2`, ketiga `3`, dan seterusnya. Bukan acak lagi.
 *  • Tidak boleh bentrok dengan ID yang sudah dipakai siapa pun (nomor milik Developer
 *    dilewati bila kebetulan jatuh pada urutan berikutnya).
 */
async function idPublikDipakai(id: string): Promise<boolean> {
  const found = await rows(`users?select=id&public_id=eq.${enc(id)}&limit=1`);
  return found.length > 0;
}

/**
 * Nomor urut berikutnya untuk pengguna biasa (1, 2, 3, …).
 *
 * Jalur utama memakai fungsi SQL `kyora_next_public_id()` yang berbasis SEQUENCE, sehingga dua
 * pendaftaran yang terjadi bersamaan tidak mungkin mendapat nomor yang sama. Bila migrasi
 * belum dijalankan, dipakai jalur cadangan: cari nomor terkecil yang belum terpakai — hasilnya
 * tetap berurutan.
 */
async function nomorUrutBerikutnya(): Promise<string> {
  try {
    const res = await rest("rpc/kyora_next_public_id", {
      method: "POST",
      body: "{}",
    });
    if (res.ok) {
      const teks = (await res.text()).trim();
      const angka = Number(teks);
      if (Number.isInteger(angka) && angka > 0) return String(angka);
    }
  } catch {
    // Fungsi SQL belum ada — lanjut ke jalur cadangan di bawah.
  }

  const dipakai = new Set<number>();
  for (let mulai = 0;; mulai += 1000) {
    const halaman = await rows<{ public_id: number | null }>(
      "users?select=public_id&public_id=not.is.null&order=public_id.asc&limit=1000&offset=" + mulai,
    );
    for (const r of halaman) {
      const n = Number(r.public_id);
      if (Number.isInteger(n) && n > 0) dipakai.add(n);
    }
    if (halaman.length < 1000) break;
  }

  let nomor = 1;
  while (dipakai.has(nomor)) nomor++;
  return String(nomor);
}

async function buatIdPublik(
  opsi: { email?: string; developer?: boolean },
): Promise<string> {
  const email = String(opsi.email ?? "").trim().toLowerCase();
  const pemilik = OWNER_EMAILS.has(email);

  // ── Pengguna biasa: nomor berurutan sesuai urutan pendaftaran (1, 2, 3, …) ──────────────
  if (!opsi.developer && !pemilik) return await nomorUrutBerikutnya();

  // ── Pemilik & Developer: TETAP memakai nomor pendek seperti sebelumnya ───────────────────
  // Pemilik asli: nomor paling mudah diingat. Kalau sudah dipakai baris lain (mis. sisa data
  // lama), pemilik tetap mendapat nomor pendek lain supaya pendaftaran tidak pernah gagal.
  const kandidat: string[] = [];
  if (pemilik) kandidat.push("99999");

  for (let i = 0; i < 40; i++) {
    // Rentang pendek khusus Developer: 99998 turun sampai 9. `99999` disisakan untuk pemilik.
    const angka = pemilik && i === 0
      ? 99999
      : 9 + Math.floor(Math.random() * (99998 - 9 + 1));
    kandidat.push(String(angka));
  }

  for (const id of kandidat) {
    if (!(await idPublikDipakai(id))) return id;
  }
  // Jaring pengaman terakhir: nomor pendek yang hampir pasti belum dipakai.
  for (let angka = 99998; angka >= 9; angka--) {
    if (!(await idPublikDipakai(String(angka)))) return String(angka);
  }
  return "99998";
}

/**
 * Simpan / segarkan profil, tahan terhadap tiga keadaan:
 *   1. subject sudah ada             → PATCH barisnya (jalur normal).
 *   2. subject baru, email sudah ada → baris lama diadopsi subject baru. `id` ikut berpindah dan
 *      anak-anaknya (bookmark, riwayat, komentar) mengikuti lewat `ON UPDATE CASCADE`.
 *   3. benar-benar baru              → INSERT.
 */
// deno-lint-ignore no-explicit-any
async function upsertUser(u: any) {
  const email = String(u.email ?? "").trim();
  const id = String(u.id ?? "");

  // ── PERAN TIDAK PERNAH DIAMBIL DARI KLIEN ────────────────────────────────────────────────
  // Sebelumnya `role` ikut dibaca dari isi permintaan, sehingga siapa pun bisa mengirim
  // `{"role":"admin"}` lalu menjadi admin. Sekarang hanya dua sumber yang sah:
  //   1. daftar email di KYORA_OWNER_EMAILS / KYORA_ADMIN_EMAILS (diatur di server), dan
  //   2. peran yang **sudah tersimpan di database** (mis. hasil pengangkatan lewat /admins).
  // PENTING: `avatar_url` HARUS ikut di-select.
  //
  // Sebelumnya query ini hanya mengambil `id,role,email`, padahal baris di bawah membaca
  // `avatar_url` dari objek yang sama. Akibatnya `avatarLama` selalu bernilai kosong —
  // padahal di database ada foto profil yang sudah tersimpan. Efeknya: foto Google dianggap
  // "tidak ada fotonya sendiri", lalu menimpa foto profil milik pengguna setiap kali
  // aplikasi dibuka ulang.
  const byId = await rows(
    `users?select=id,role,email,avatar_url,public_id,tag,is_developer,username,name&id=eq.${enc(id)}`,
  );
  const byEmail = byId.length
    ? []
    : await rows(
      `users?select=id,role,email,avatar_url,public_id,tag,is_developer,username,name&email=eq.${enc(email)}`,
    );
  const sebelumnya = (byId[0] ?? byEmail[0]) as
    | {
      role?: string;
      public_id?: string;
      tag?: string;
      is_developer?: boolean;
      username?: string;
      name?: string;
    }
    | undefined;
  const previousRole = String(sebelumnya?.role ?? "");
  const role = isPrivilegedEmail(email) ? "admin" : previousRole === "admin" ? "admin" : "member";

  // ── SATU NAMA TAMPILAN UNTUK SELURUH APLIKASI ─────────────────────────────────────────────
  // Kolom `name` dulu SELALU ditimpa nama akun Google setiap kali pengguna masuk, sedangkan nama
  // pilihan pengguna disimpan di `username`. Akibatnya semua tempat yang membaca `name` — daftar
  // pengguna panel, hasil pencarian, notifikasi, dan salinan nama pada pesan lama — terus
  // menampilkan nama Google walau pengguna sudah mengganti nama tampilannya.
  // Sekarang `name` selalu berisi nama tampilan yang BERLAKU: username bila ada, kalau tidak
  // nama akun Google. Satu sumber nama, dipakai di mana pun.
  const usernameMasuk = String(u.username ?? "").trim();
  const usernameTersimpan = String(sebelumnya?.username ?? "").trim();
  const namaTampilan =
    usernameMasuk ||
    usernameTersimpan ||
    String(u.name ?? "").trim() ||
    String(sebelumnya?.name ?? "").trim() ||
    email.split("@")[0];

  // `username` hanya dikirim kalau tidak kosong, supaya nilai lama tidak tertimpa string kosong.
  // deno-lint-ignore no-explicit-any
  const patch: any = {
    email,
    name: namaTampilan,
    role,
    // Jejak aktivitas terakhir — dipakai kartu profil publik dan pengurutan hasil pencarian orang
    // untuk di-chat. Diperbarui di setiap operasi tulis ber-identitas.
    last_seen_at: new Date().toISOString(),
  };
  // ID publik dibuat SEKALI dan tidak pernah diubah lagi. Pengguna lama yang belum punya ID
  // mendapatkannya otomatis pada penyimpanan profil berikutnya; pengguna baru langsung dapat.
  if (!String(sebelumnya?.public_id ?? "").trim()) {
    patch.public_id = await buatIdPublik({
      email,
      developer: isPrivilegedEmail(email) ||
        sebelumnya?.is_developer === true ||
        String(sebelumnya?.tag ?? "").trim().toLowerCase() === "developer",
    });
  }
  // Foto hanya ditimpa kalau yang dikirim memang berisi. Dengan begitu, permintaan yang TIDAK
  // menyertakan foto (atau mengirim kosong) tidak akan menghapus foto yang sudah dipakai — ini
  // yang dulu membuat foto pengguna bisa kembali ke bawaan tanpa ia mengubahnya.
  const avatarBaru = unproxyAvatar(u.avatar_url);
  const avatarLama = String((byId[0] ?? byEmail[0] as any)?.avatar_url ?? "");
  const dariGoogle = /googleusercontent\.com/i.test(avatarBaru);
  // Foto unggahan sendiri SELALU dipakai. Foto Google hanya dipakai sebagai FALLBACK —
  // dipakai bila pengguna belum punya foto sendiri. Ini yang dulu membuat foto profil
  // kembali ke foto Google setiap kali pengguna login ulang.
  //
  // Pengecualian: `avatar_set` berarti pengguna **memang** memilih foto itu sendiri
  // (tombol Simpan di Pengaturan Profil). Waktu itu pilihan pengguna harus dihormati
  // apa pun fotonya — termasuk saat ia sengaja mengembalikan foto ke akun Google lewat
  // tombol "hapus foto". Tanpa pengecualian ini, tombol hapus foto tidak akan pernah
  // bekerja: server mengira foto Google itu sekadar "login sync" dan menolaknya.
  const dipilihSendiri = u.avatar_set === true;
  if (avatarBaru && (dipilihSendiri || !dariGoogle || !avatarLama)) {
    patch.avatar_url = avatarBaru;
    if (dariGoogle) patch.google_avatar = avatarBaru;
  }
  if (u.username) patch.username = u.username;
  // Background profil hanya ditulis kalau memang dikirim — login biasa tidak boleh menghapusnya.
  if (u.background_url !== undefined) {
    patch.background_url = unproxyAvatar(String(u.background_url ?? ""));
  }
  if (typeof u.background_blur === "boolean") patch.background_blur = u.background_blur;
  if (u.background_type !== undefined) {
    const tipe = String(u.background_type ?? "image").toLowerCase();
    patch.background_type = tipe === "gif" || tipe === "video" ? tipe : "image";
  }
  if (u.background_scale !== undefined) {
    patch.background_scale = Math.min(3, Math.max(1, Number(u.background_scale) || 1));
  }
  if (u.background_shift_x !== undefined) {
    patch.background_shift_x = Math.min(0.5, Math.max(-0.5, Number(u.background_shift_x) || 0));
  }
  if (u.background_shift_y !== undefined) {
    patch.background_shift_y = Math.min(0.5, Math.max(-0.5, Number(u.background_shift_y) || 0));
  }
  // Pemilik aplikasi selalu berlabel "Developer".
  if (OWNER_EMAILS.has(email)) patch.tag = "Developer";

  if (byId.length) {
    // ── EMAIL ADALAH IDENTITAS AKUN ───────────────────────────────────────────────────────
    // Kalau baris ini sudah punya email, JANGAN ditimpa dengan email lain. Email adalah dasar
    // penentuan admin, dan pernah terjadi baris akun berubah menjadi "x" hanya karena sesi yang
    // dipakai saat menguji membawa email yang salah. Kerusakan seperti itu tidak boleh mungkin.
    const tersimpan = String((byId[0] as { email?: string }).email ?? "").trim();
    if (tersimpan && tersimpan.toLowerCase() !== email.toLowerCase()) {
      patch.email = tersimpan;
    }
    await rows(`users?id=eq.${enc(u.id)}`, {
      method: "PATCH",
      headers: REPR,
      body: JSON.stringify(patch),
    });
  } else if (byEmail.length) {
    await rows(`users?email=eq.${enc(email)}`, {
      method: "PATCH",
      headers: REPR,
      body: JSON.stringify({ ...patch, id }),
    });
    const idLama = String((byEmail[0] as { id?: string }).id ?? "");
    if (sqldKlien && idLama && idLama !== id) {
      await sqldKlien.gantiIdAkun(idLama, id)
        .catch((err) => console.error("[kyora] pindah id di sqld gagal:", (err as Error).message));
    }
  } else {
    await rows("users", {
      method: "POST",
      headers: REPR,
      body: JSON.stringify({ ...patch, id }),
    });
  }

  const saved = await rows(`users?select=*&id=eq.${enc(id)}`);
  return saved[0];
}


/**
 * Tulis ulang URL gambar di dalam badan pesan menjadi tautan proksi.
 *
 * Aplikasi menandai lampiran sebagai `#imgs url|url`. Kalau URL asli (mis. alamat lama Imgur) dikirim apa
 * adanya, alamat itu ikut terlihat pengguna. Di sini URL-nya diubah menjadi bentuk
 * `…/img?u=<base64url>` sehingga aplikasi hanya menerima tautan milik kita.
 *
 * Dilakukan di server, bukan di aplikasi, karena encoder base64url sudah ada di sini —
 * tidak ada risiko ketidakcocokan encoding yang bisa membuat semua foto gagal dimuat.
 */
function proksikanGambar(body: string): string {
  if (!body || (!body.includes("#imgs") && !body.includes("#img ") && !body.startsWith("#stk "))) return body;

  const proksi = (u: string): string => {
    const url = u.trim();
    if (!url) return url;
    if (url.startsWith("/media/") || urlMediaInternal(url)) {
      return proxyAvatar(normalisasiMediaUrl(url));
    }
    if (!/^https?:/i.test(url) || !hostGambar(url)) return url;
    if (url.includes("/kyora/img?")) return url;
    return `${KYORA_PUBLIC_URL}/functions/v1/kyora/img?u=${base64urlEncode(url)}`;
  };

  return body
    .split("\n")
    .map((baris) => {
      if (baris.startsWith("#imgs ")) {
        const isi = baris.slice("#imgs ".length);
        const urls = isi.split("|").map(proksi);
        return `#imgs ${urls.join("|")}`;
      }
      if (baris.startsWith("#stk ")) {
        return `#stk ${proksi(baris.slice("#stk ".length))}`;
      }
      if (baris.startsWith("#img ")) {
        return `#img ${proksi(baris.slice("#img ".length))}`;
      }
      return baris;
    })
    .join("\n");
}

/* ------------------------------------------------------------------------------ komentar ---- */

/* ------------------------------------------------------------------------ tag clan ---- */
// Peta user_id -> [TAG] clan, disegarkan paling sering sekali per 60 detik (dua query kecil),
// supaya pembentuk author komentar & chat global tetap sinkron dan tidak perlu join per baris.
let tagClanPeta = new Map<string, string>();
// Gaya badge clan per user: tier bentuk (dari level clan), warna & emblem gacha yang dipasang ketua.
type BadgeClan = { id: string; tag: string; tier: string; color: string; emblem: string };
let badgeClanPeta = new Map<string, BadgeClan>();
let tagClanKadaluarsa = 0;
async function segarkanTagClan(): Promise<void> {
  if (Date.now() < tagClanKadaluarsa) return;
  tagClanKadaluarsa = Date.now() + 60_000;
  try {
    const [anggota, clans, prog, dipasang, itemGacha] = await Promise.all([
      rows("clan_members?select=user_id,clan_id&limit=20000"),
      rows("clans?select=id,tag,unlock_all,badge_display_level&status=eq.active&limit=5000"),
      rows("clan_progression?select=clan_id,xp&limit=5000").catch(() => []),
      rows("clan_gacha_equipped?select=clan_id,kind,item_id&limit=10000").catch(() => []),
      rows("clan_gacha_items?select=id,kind,icon,symbol,color_hex&limit=500").catch(() => []),
    ]);
    const tagClan = new Map<string, string>(clans.map((c: any) => [String(c.id), String(c.tag ?? "")]));
    const infoClan = new Map<string, any>(clans.map((c: any) => [String(c.id), c]));
    const tierClan = new Map<string, string>(
      (prog as any[]).map((p) => [
        String(p.clan_id),
        badgeTier(levelTampilBadge(infoProgresXp(Number(p.xp ?? 0)).level, infoClan.get(String(p.clan_id)))),
      ]),
    );
    const itemMap = new Map<string, any>((itemGacha as any[]).map((i) => [String(i.id), i]));
    const gayaClan = new Map<string, { color: string; emblem: string }>();
    for (const e of dipasang as any[]) {
      const it = itemMap.get(String(e.item_id));
      if (!it) continue;
      const cur = gayaClan.get(String(e.clan_id)) ?? { color: "", emblem: "" };
      if (String(e.kind) === "warna") cur.color = String(it.color_hex ?? "");
      else if (String(e.kind) === "emblem") cur.emblem = String(it.icon || it.symbol || "");
      gayaClan.set(String(e.clan_id), cur);
    }
    const peta = new Map<string, string>();
    const petaBadge = new Map<string, BadgeClan>();
    for (const m of anggota as any[]) {
      const cid = String(m.clan_id);
      const t = tagClan.get(cid);
      if (!t) continue;
      peta.set(String(m.user_id), t);
      const g = gayaClan.get(cid);
      petaBadge.set(String(m.user_id), {
        id: cid,
        tag: t,
        tier: tierClan.get(cid) ?? "bulat",
        color: g?.color ?? "",
        emblem: g?.emblem ?? "",
      });
    }
    tagClanPeta = peta;
    badgeClanPeta = petaBadge;
  } catch {
    tagClanKadaluarsa = Date.now() + 10_000; // gagal: coba lagi sebentar lagi, pakai peta lama
  }
}
const tagClanDari = (userId: unknown): string => tagClanPeta.get(String(userId ?? "")) ?? "";
const badgeClanDari = (userId: unknown) => {
  const b = badgeClanPeta.get(String(userId ?? ""));
  return b ? { clan_id: b.id, clan_tag: b.tag, clan_tier: b.tier, clan_color: b.color, clan_emblem: b.emblem } : {};
};

// deno-lint-ignore no-explicit-any
const mapComment = (r: any) => ({
  id: r.id,
  episode_slug: r.episode_slug,
  anime_slug: r.anime_slug ?? "",
  parent_id: r.parent_id ?? null,
  body: proksikanGambar(r.body ?? ""),
  // Komentar Developer yang disematkan: komentar **nyata** milik pemilik, bukan kartu terpisah.
  pinned: !!r.pinned,
  created_at: ms(r.created_at),
  updated_at: r.updated_at ? ms(r.updated_at) : 0,
  author: {
    id: r.author?.id ?? "",
    name: namaTampil(r.author),
    avatar_url: proxyAvatar(r.author?.avatar_url),
    role: resolveRole(r.author?.email, r.author?.role),
    // Profil asli pengirim: username, label, dan status Developer ikut dikirim supaya komentar
    // bisa menampilkan centang & label yang benar tanpa panggilan tambahan.
    username: r.author?.username ?? "",
    public_id: r.author?.public_id ?? "",
    tag: r.author?.tag ?? "",
    is_developer: isDeveloperRow(r.author),
    dev_tag_style: r.author?.dev_tag_style ?? "",
    admin_tag_style: r.author?.admin_tag_style ?? "",
    avatar_frame: bingkaiSah(r.author),
    leader_level_rank: Number(r.author?.leader_level_rank) || 0, premium_aktif: premiumAktifDari(r.author?.premium_until), premium_tag_style: r.author?.premium_tag_style ?? "",
    leader_donor_rank: Number(r.author?.leader_donor_rank) || 0, leader_giveaway_rank: Number(r.author?.leader_giveaway_rank) || 0,
    is_owner: OWNER_EMAILS.has(String(r.author?.email ?? "").trim().toLowerCase()),
    clan_tag: tagClanDari(r.author?.id),
    ...badgeClanDari(r.author?.id),
  },
  likes: 0,
  liked: false,
  replies: [] as unknown[],
});

/* ------------------------------------------------------------------------------- handler ---- */


/* ----------------------------------------------------------------- lewati intro ---- */

/**
 * Jendela intro/outro sebuah anime.
 *
 * Tidak ada satu sumber pun yang cukup, jadi dipakai berurutan:
 *   1. `manual`  - ditandai Developer dari panel; **selalu menang** atas yang lain.
 *   2. `aniskip` - otomatis dari AniSkip; butuh MAL ID yang dicari lewat AniList.
 *   3. `crowd`   - hasil belajar dari lompatan pengguna.
 *
 * Lapis 2 dan 3 wajib ada karena AniSkip **tidak punya data donghua sama sekali**
 * (diuji: tiga judul donghua berbeda semuanya 404), sedangkan katalog ini banyak donghua.
 */

/** Ubah baris `skip_times` jadi bentuk ringkas yang dipakai aplikasi. */
// deno-lint-ignore no-explicit-any
function rapiJendela(r: any) {
  const op = r?.op_start != null && r?.op_end != null && Number(r.op_end) > Number(r.op_start)
    ? { mulai: Number(r.op_start), selesai: Number(r.op_end) }
    : null;
  const ed = r?.ed_start != null && r?.ed_end != null && Number(r.ed_end) > Number(r.ed_start)
    ? { mulai: Number(r.ed_start), selesai: Number(r.ed_end) }
    : null;
  return { op, ed, sumber: String(r?.sumber ?? "") };
}

/** Jalankan promise dengan batas waktu; `null` bila lewat batas atau gagal. */
async function denganBatas<T>(p: Promise<T>, ms: number): Promise<T | null> {
  let timer: number | undefined;
  try {
    return await Promise.race([
      p,
      new Promise<null>((resolve) => {
        timer = setTimeout(() => resolve(null), ms);
      }),
    ]);
  } catch {
    return null;
  } finally {
    if (timer !== undefined) clearTimeout(timer);
  }
}

/**
 * Judul katalog -> MAL ID, lewat AniList (gratis, tanpa kunci).
 *
 * Hasilnya di-cache termasuk yang gagal, supaya kuota AniList tidak terbuang. AniList membatasi
 * sekitar 30 permintaan/menit dan mudah membalas 429 — kalau itu yang terjadi, hasilnya **tidak**
 * disimpan supaya bisa dicoba lagi nanti.
 */
/** Info AniList yang dipakai lapis AniSkip: MAL ID dan panjang episode (detik). */
interface InfoAniList {
  mal: number | null;
  durasi: number | null;
}

/**
 * Judul katalog -> {MAL ID, panjang episode} lewat AniList (gratis, tanpa kunci).
 *
 * `durasi` (menit -> detik) dipakai sebagai panjang episode cadangan. Ini **wajib**: AniSkip
 * menolak permintaan tanpa `episodeLength`, dan panjang yang salah (mis. selalu 1440 detik untuk
 * anime 12 menit) membuat AniSkip membalas "tidak ada data" — persis keluhan "tidak semua anime
 * bisa". Durasi ini data resmi dari AniList, bukan tebakan.
 *
 * Hasilnya di-cache termasuk yang gagal, supaya kuota AniList tidak terbuang. AniList membatasi
 * sekitar 30 permintaan/menit dan mudah membalas 429 — kalau itu yang terjadi, hasilnya **tidak**
 * disimpan supaya bisa dicoba lagi nanti.
 */
async function infoAniList(slug: string, judul: string): Promise<InfoAniList> {
  const ada = await rows("anime_mal?select=mal_id,durasi&anime_slug=eq." + enc(slug) + "&limit=1");
  if (ada.length) {
    const mal = ada[0].mal_id == null ? null : Number(ada[0].mal_id);
    const dur = ada[0].durasi == null ? null : Number(ada[0].durasi);
    // `mal` null = sudah pasti tidak ada di AniList. `durasi` 0 = sudah pernah dicoba.
    // Baris lama yang `durasi`-nya masih null disegarkan sekali lagi di bawah.
    if (mal === null || dur !== null) {
      return { mal, durasi: dur && dur > 0 ? dur : null };
    }
  }

  const simpan = async (mal: number | null, durasi: number | null) => {
    await rows("anime_mal?on_conflict=anime_slug", {
      method: "POST",
      headers: MERGE,
      body: JSON.stringify({
        anime_slug: slug,
        mal_id: mal,
        // 0 dipakai sebagai penanda "sudah dicek, AniList tidak memberi durasi".
        durasi: durasi ?? 0,
        judul,
        updated_at: new Date().toISOString(),
      }),
    });
  };

  let mal: number | null = null;
  let durasi: number | null = null;
  try {
    const res = await fetch("https://graphql.anilist.co", {
      method: "POST",
      headers: { "content-type": "application/json", "user-agent": "Kyora/1.0" },
      body: JSON.stringify({
        query:
          "query($s:String){Media(search:$s,type:ANIME,format_in:[TV,TV_SHORT,ONA,OVA,SPECIAL]){idMal duration}}",
        variables: { s: judul },
      }),
    });
    if (res.status === 404) {
      // AniList memakai 404 untuk "judul ini tidak ada di sana" (khas donghua). Ini jawaban
      // pasti, jadi disimpan supaya tidak ditanyakan ulang setiap kali episode diputar.
      await simpan(null, null);
      return { mal: null, durasi: null };
    }
    // 429 / 5xx / jaringan = kegagalan sementara; JANGAN disimpan sebagai "tidak ketemu".
    if (!res.ok) return { mal: null, durasi: null };
    const d = await res.json();
    const id = d?.data?.Media?.idMal;
    mal = typeof id === "number" ? id : null;
    const menit = d?.data?.Media?.duration;
    durasi = typeof menit === "number" && menit > 0 ? Math.round(menit * 60) : null;
  } catch {
    return { mal: null, durasi: null };
  }

  await simpan(mal, durasi);
  return { mal, durasi };
}

/**
 * Jendela OP/ED **asli satu episode** dari AniSkip.
 *
 * `mixed-op`/`mixed-ed` ikut diminta: itu data asli AniSkip untuk episode yang OP/ED-nya menyatu
 * dengan isi. Dipakai hanya bila `op`/`ed` biasa tidak ada. Tiap panjang yang dicoba berurutan;
 * yang pertama menghasilkan data dipakai.
 */
// deno-lint-ignore no-explicit-any
async function ambilJendela(
  mal: number,
  episode: string,
  kandidat: number[],
  // deno-lint-ignore no-explicit-any
): Promise<{ op: any; ed: any }> {
  // deno-lint-ignore no-explicit-any
  let op: any = null;
  // deno-lint-ignore no-explicit-any
  let ed: any = null;
  for (const L of kandidat) {
    const url = "https://api.aniskip.com/v2/skip-times/" + mal + "/" + enc(episode) +
      "?types[]=op&types[]=ed&types[]=mixed-op&types[]=mixed-ed&episodeLength=" + L;
    // deno-lint-ignore no-explicit-any
    let hasil: any = null;
    try {
      const res = await fetch(url, { headers: { "user-agent": "Kyora/1.0" } });
      if (res.ok) hasil = await res.json();
    } catch { /* coba panjang berikutnya */ }
    if (!hasil?.found || !Array.isArray(hasil.results)) continue;
    const cari = (jenis: string) =>
      // deno-lint-ignore no-explicit-any
      hasil.results.find((r: any) => r?.skipType === jenis)?.interval ?? null;
    op = cari("op") ?? cari("mixed-op");
    ed = cari("ed") ?? cari("mixed-ed");
    if (op || ed) break;
  }
  return { op, ed };
}

/**
 * OP dari episode **tetangga di seri yang sama**.
 *
 * AniSkip sering tidak mendaftarkan OP di sebagian episode (contoh nyata: Boruto ep 26 punya ED
 * tapi OP-nya kosong, padahal ep 25 punya). Episode sebelumnya dicoba lebih dulu — pergantian OP
 * umumnya terjadi di batas episode, jadi episode sebelum biasanya masih memakai OP yang sama.
 * Jarak dibatasi supaya OP dari arc yang jauh tidak ikut terpakai.
 */
// deno-lint-ignore no-explicit-any
async function opTetangga(
  mal: number,
  episode: string,
  kandidat: number[],
  // deno-lint-ignore no-explicit-any
): Promise<any | null> {
  const n = Number(episode);
  if (!Number.isFinite(n) || n <= 0) return null;
  // Hanya panjang pertama yang dipakai untuk tetangga: episode satu seri panjangnya nyaris sama,
  // dan ini menghemat permintaan ke AniSkip.
  const panjangTetangga = [kandidat[0]];
  const urutan: number[] = [];
  for (let d = 1; d <= 6; d++) urutan.push(n - d); // episode sebelumnya dulu
  for (let d = 1; d <= 3; d++) urutan.push(n + d); // lalu sesudahnya
  for (const tetangga of urutan) {
    if (tetangga < 1) continue;
    const { op } = await ambilJendela(mal, String(tetangga), panjangTetangga);
    if (op) return op;
  }
  return null;
}

/**
 * OP dari episode **terdekat yang sudah tersimpan** di database (seri yang sama).
 *
 * Dipakai saat AniSkip tidak punya OP untuk episode ini DAN episode tetangga di AniSkip juga
 * kosong. Jarak dibatasi 12 episode supaya OP dari arc yang jauh tidak salah dipakai.
 */
// deno-lint-ignore no-explicit-any
async function opTerdekatDb(
  slug: string,
  episode: string,
  maksJarak = 12,
): Promise<any | null> {
  const n = Number(episode);
  if (!Number.isFinite(n) || n <= 0) return null;
  const baris = await rows(
    "skip_times?select=episode_number,op_start,op_end&anime_slug=eq." + enc(slug) +
      "&op_start=not.is.null&limit=500",
  );
  // Episode sebelumnya dipilih lebih dulu bila jaraknya sama; kalau tidak, yang terdekat.
  // deno-lint-ignore no-explicit-any
  let terbaik: any = null;
  let skor = Infinity;
  for (const r of baris as any[]) {
    const e = Number(r.episode_number);
    if (!Number.isFinite(e) || e <= 0) continue;
    const jarak = Math.abs(e - n);
    // `jarak` jadi pembanding utama; geser 0,5 supaya episode sebelumnya menang saat seri.
    const nilai = jarak + (e <= n ? 0 : 0.5);
    if (nilai < skor) {
      skor = nilai;
      terbaik = r;
    }
  }
  if (!terbaik || Math.abs(Number(terbaik.episode_number) - n) > maksJarak) return null;
  return {
    startTime: Number(terbaik.op_start),
    endTime: Number(terbaik.op_end),
  };
}

/**
 * Tanya AniSkip untuk satu episode, lalu simpan hasilnya supaya tidak diulang.
 *
 * Urutannya: (1) jendela asli episode ini, (2) OP episode tetangga di seri yang sama bila episode
 * ini tidak punya OP, (3) OP episode terdekat yang sudah tersimpan. Semua tetap data asli AniSkip
 * dari seri yang sama — bukan karangan. Yang **tidak** dilakukan: mengarang jendela untuk judul
 * yang sama sekali tidak ada di AniSkip (khas donghua) — di situ hasilnya kosong.
 */
// deno-lint-ignore no-explicit-any
async function cariDariAniSkip(
  slug: string,
  episode: string,
  panjang: number,
  judul: string,
): Promise<any | null> {
  if (!judul) return null;
  const { mal, durasi } = await infoAniList(slug, judul);
  if (!mal) return null;

  // Panjang yang dicoba berurutan: panjang video sebenarnya (dari pemutar), lalu durasi resmi
  // AniList. Keduanya data nyata, bukan tebakan.
  const kandidat = Array.from(
    new Set([Math.round(panjang), Math.round(durasi ?? 0)].filter((n) => n > 0)),
  );
  if (!kandidat.length) return null;

  // 1) Jendela asli episode ini. Tidak ada tebakan di sini.
  let { op, ed } = await ambilJendela(mal, episode, kandidat);
  // 2) OP episode ini belum terdaftar di AniSkip (umum pada seri panjang). Ambil OP dari episode
  //    tetangga **seri yang sama** — ini tetap data asli AniSkip, dan episode sebelumnya dipilih
  //    lebih dulu karena pergantian OP biasanya terjadi di batas episode, bukan di tengah.
  if (!op) op = await opTetangga(mal, episode, kandidat);
  // 3) Terakhir, episode terdekat yang sudah tersimpan di database (jarak dibatasi).
  if (!op) op = await opTerdekatDb(slug, episode);
  if (!op && !ed) return null;

  const baris = {
    anime_slug: slug,
    episode_number: episode,
    op_start: op ? op.startTime : null,
    op_end: op ? op.endTime : null,
    ed_start: ed ? ed.startTime : null,
    ed_end: ed ? ed.endTime : null,
    sumber: "aniskip",
    updated_at: new Date().toISOString(),
  };
  const simpan = await rows("skip_times?on_conflict=anime_slug,episode_number", {
    method: "POST",
    headers: MERGE,
    body: JSON.stringify(baris),
  });
  return simpan[0] ?? baris;
}

/**
 * Belajar dari lompatan pengguna.
 *
 * Ini satu-satunya lapis yang bisa menutup donghua tanpa kerja manual. Dipanggil setiap kali
 * pengguna melompat maju di awal episode; begitu beberapa pengguna berbeda sepakat pada waktu
 * yang sama, waktu itu disimpan sebagai jendela intro.
 */
async function pelajariLompatan(slug: string, episode: string) {
  // Jangan pernah menimpa hasil tanda tangan Developer.
  const sudah = await rows(
    "skip_times?select=id,sumber&anime_slug=eq." + enc(slug) + "&limit=5",
  );
  // deno-lint-ignore no-explicit-any
  if ((sudah as any[]).some((r) => r.sumber === "manual")) return false;

  const tepat = await rows(
    "skip_times?select=id&anime_slug=eq." + enc(slug) + "&episode_number=eq." + enc(episode) + "&limit=1",
  );
  if (tepat.length) return false;

  const sampel = await rows(
    "skip_seek_samples?select=dari,ke,user_id&anime_slug=eq." + enc(slug) +
      "&episode_number=eq." + enc(episode) + "&order=dari.asc&limit=300",
  );
  if (sampel.length < 3) return false;

  // Kelompok terbesar yang saling berdekatan (<= 6 detik) menang.
  // deno-lint-ignore no-explicit-any
  const arr = sampel as any[];
  let terbaik: any[] = [];
  for (const s of arr) {
    const kelompok = arr.filter(
      (o) => Math.abs(Number(o.dari) - Number(s.dari)) <= 6 &&
        Math.abs(Number(o.ke) - Number(s.ke)) <= 6,
    );
    if (kelompok.length > terbaik.length) terbaik = kelompok;
  }

  // Pengguna yang sama tidak boleh dihitung berkali-kali.
  const unik = new Set(terbaik.map((o) => String(o.user_id ?? "")).filter(Boolean));
  if (unik.size < 3) return false;

  const rata = (angka: number[]) => angka.reduce((a, b) => a + b, 0) / angka.length;
  await rows("skip_times?on_conflict=anime_slug,episode_number", {
    method: "POST",
    headers: MERGE,
    body: JSON.stringify({
      anime_slug: slug,
      episode_number: episode,
      op_start: Math.round(rata(terbaik.map((o) => Number(o.dari)))),
      op_end: Math.round(rata(terbaik.map((o) => Number(o.ke)))),
      sumber: "crowd",
      updated_at: new Date().toISOString(),
    }),
  });
  return true;
}

/* ---------------------------------------------------------- leaderboard donatur ---- */

/**
 * Bingkai & tag **peringkat Leaderboard**.
 *
 * Pemegang posisi top 1–3 di papan Level maupun papan Donatur otomatis memakai bingkai dan tag
 * milik posisinya — SELAMA ia berada di posisi itu. Semuanya dihitung server (bukan pilihan
 * pengguna), disimpan sebagai ANGKA peringkat di `users.leader_level_rank` /
 * `users.leader_donor_rank`, lalu dipetakan aplikasi menjadi gaya bingkai/tag peringkat:
 *
 *   • top 1  → gaya paling megah (emas + mahkota + sayap),
 *   • top 2  → gaya sedang (perak/es),
 *   • top 3  → gaya sederhana (perunggu).
 *
 * Konsekuensinya otomatis sesuai yang diinginkan:
 *   • turun dari top 1 ke top 2 → bingkai/tag yang sedang dipakai berubah sendiri menjadi
 *     versi top 2 (nilainya memang peringkat, bukan gaya beku),
 *   • keluar dari top 3 → bingkai/tag peringkat hilang dan bingkai pilihan sendiri kembali,
 *   • bingkai peringkat tidak pernah ditulis ke kolom `avatar_frame`, jadi tidak pernah
 *     bertumpuk atau tersangkut permanen (tidak "kepaké") — ia murni ikut posisi.
 */
type PeringkatPapan = { id: string; rank: number };

/**
 * Sinkronkan kolom peringkat dengan papan terbaru.
 *
 * Dipanggil dua leaderboard publik setiap kali cache-nya dihitung ulang (bukan saat jawaban
 * datang dari cache, supaya tidak menguras database untuk permintaan yang datang tiap 30 detik).
 * Hanya baris yang nilainya benar-benar berubah yang ditulis, jadi biayanya hampir nol.
 */
async function perbaruiPeringkatPapan(
  levelTop: PeringkatPapan[] | null,
  donorTop: PeringkatPapan[] | null,
  giveawayTop: PeringkatPapan[] | null = null,
): Promise<void> {
  // `null` = papan itu TIDAK sedang dihitung ulang, jadi kolomnya tidak boleh disentuh.
  // (Dulu papan lain dikirim sebagai `[]`, sehingga membuka papan Level menghapus semua
  // peringkat Donatur dan sebaliknya — itulah sebabnya tag top 1 sering "hilang".)
  const levelBaru = levelTop ? new Map<string, number>(levelTop.map((e) => [e.id, e.rank])) : null;
  const donorBaru = donorTop ? new Map<string, number>(donorTop.map((e) => [e.id, e.rank])) : null;
  const giveawayBaru = giveawayTop ? new Map<string, number>(giveawayTop.map((e) => [e.id, e.rank])) : null;
  // Pemegang lama juga wajib dicek: mereka bisa saja sudah turun dari top 3 dan harus
  // dihapus peringkatnya (0) supaya bingkai/tag peringkatnya lepas otomatis.
  const pemegang = await rows(
    "users?select=id,leader_level_rank,leader_donor_rank,leader_giveaway_rank&or=(leader_level_rank.gt.0,leader_donor_rank.gt.0,leader_giveaway_rank.gt.0)",
  );
  const semuaId = new Set<string>([
    ...(levelBaru?.keys() ?? []),
    ...(donorBaru?.keys() ?? []),
    ...(giveawayBaru?.keys() ?? []),
    // deno-lint-ignore no-explicit-any
    ...(pemegang as any[]).map((p) => String(p.id)),
  ]);
  // deno-lint-ignore no-explicit-any
  const petaLama = new Map<string, any>((pemegang as any[]).map((p) => [String(p.id), p]));
  for (const id of semuaId) {
    if (!id) continue;
    const lama = petaLama.get(id);
    const lvLama = Number(lama?.leader_level_rank ?? 0) || 0;
    const dnLama = Number(lama?.leader_donor_rank ?? 0) || 0;
    const gwLama = Number(lama?.leader_giveaway_rank ?? 0) || 0;
    // Papan yang tidak dihitung ulang mempertahankan nilai lamanya.
    const lv = levelBaru ? (levelBaru.get(id) ?? 0) : lvLama;
    void donorBaru;
    // Leaderboard donatur dihapus: peringkat donatur selalu dibersihkan (0) di database.
    const dn = 0;
    // Papan Giveaway yang tidak dihitung ulang juga mempertahankan nilai lamanya.
    const gw = giveawayBaru ? (giveawayBaru.get(id) ?? 0) : gwLama;
    if (lv === lvLama && dn === dnLama && gw === gwLama) continue;
    // Tulis hanya kolom yang benar-benar berubah.
    const perubahan: Record<string, number> = {};
    if (lv !== lvLama) perubahan.leader_level_rank = lv;
    if (dn !== dnLama) perubahan.leader_donor_rank = dn;
    if (gw !== gwLama) perubahan.leader_giveaway_rank = gw;
    await rows(`users?id=eq.${enc(id)}`, {
      method: "PATCH",
      headers: REPR,
      body: JSON.stringify(perubahan),
    });
  }
}

/** Top-3 dari daftar leaderboard: hanya baris berperingkat 1..3 dan ber-id pengguna. */
function topTiga(entries: { rank: number; userId?: string; user_id?: string }[]): PeringkatPapan[] {
  // deno-lint-ignore no-explicit-any
  return (entries as any[])
    .filter((e) => e.rank >= 1 && e.rank <= 3)
    .map((e) => ({ id: String(e.userId ?? e.user_id ?? ""), rank: e.rank }))
    .filter((e) => e.id);
}

/**
 * **Leaderboard Giveaway** — peringkat pemberi gift/giveaway Premium.
 *
 * Nilainya: total hari Premium yang BENAR-BENAR diterima orang lain, yaitu SUM(days × claimed)
 * per pemberi di `premium_gifts` (sqld). Gift langsung dihitung begitu terkirim; giveaway
 * dihitung per klaim, jadi slot yang tidak diklaim dan dikembalikan tidak ikut. Aturan sisanya
 * sama dengan papan Level: Developer/pemilik tidak ikut, peringkat selalu unik (1,2,3).
 */
async function hitungEntriGiveaway(batas: number) {
  await Promise.all([
    siapkanSkemaGift(),
    segarkanTagClan().catch(() => {}),
  ]);
  // Ambil lebih banyak: sebagian baris dibuang (Developer/pemilik) dan kita tetap ingin daftar penuh.
  const ambil = Math.max(1, Math.min(Math.floor(batas * 2 + 20), 400));
  const [agregat] = await sqldWajib().sql([{
    // Total sama: yang lebih dulu mencapainya (klaim/gift terakhirnya lebih lama) di atas.
    sql: `SELECT from_id, SUM(days * claimed) AS total_hari, SUM(claimed) AS penerima, COUNT(*) AS jumlah,
                 MAX(COALESCE((SELECT MAX(c.created_at) FROM premium_gift_claims c WHERE c.gift_id = g.id), g.created_at)) AS dicapai
            FROM premium_gifts g
           WHERE claimed > 0
           GROUP BY from_id
           ORDER BY SUM(days * claimed) DESC, dicapai ASC, from_id ASC
           LIMIT ${ambil}`,
  }]);
  // deno-lint-ignore no-explicit-any
  const ids = (agregat as any[]).map((r) => String(r.from_id ?? "")).filter(Boolean);
  if (!ids.length) return [];
  const pengguna = await rows(
    `users?select=id,username,name,avatar_url,public_id,tag,is_developer,email,role,admin_tag_style,dev_tag_style,avatar_frame` +
      `&id=in.(${ids.map((v) => enc(v)).join(",")})`,
  );
  // deno-lint-ignore no-explicit-any
  const peta = new Map<string, any>((pengguna as any[]).map((u) => [String(u.id), u]));
  // deno-lint-ignore no-explicit-any
  const entries: any[] = [];
  // deno-lint-ignore no-explicit-any
  for (const r of agregat as any[]) {
    const id = String(r.from_id ?? "");
    const u = peta.get(id);
    if (!u) continue;
    if (akunStaf(u)) continue;
    const total = Number(r.total_hari) || 0;
    if (total <= 0) continue;
    entries.push({
      rank: entries.length + 1,
      user_id: id,
      username: String(u.username ?? "").trim() || String(u.name ?? "").trim() || "Penonton",
      avatar_url: proxyAvatar(u.avatar_url),
      public_id: u.public_id === null || u.public_id === undefined ? "" : String(u.public_id),
      total_days: total,
      recipients: Number(r.penerima) || 0,
      giveaway_count: Number(r.jumlah) || 0,
      role: String(u.role ?? "member"),
      tag: String(u.tag ?? ""),
      admin_tag_style: String(u.admin_tag_style ?? ""),
      dev_tag_style: String(u.dev_tag_style ?? ""),
      avatar_frame: String(u.avatar_frame ?? ""),
      ...badgeClanDari(id),
    });
    if (entries.length >= batas) break;
  }
  return entries;
}

/**
 * Hitung ulang top 3 kedua papan langsung dari database lalu sinkronkan ke kolom `users`.
 *
 * Dipakai oleh [segarkanPeringkatBerkala] supaya tag peringkat naik/turun/hilang otomatis —
 * tidak bergantung pada ada-tidaknya orang yang membuka layar Leaderboard. Aturannya sama
 * persis dengan rute `/leaderboard/level` (Developer/pemilik tidak ikut, XP sama = yang lebih
 * dulu mencapainya di atas) dan `/leaderboard/donations` (hanya donatur yang tertaut ke akun).
 */
async function hitungTopTiga(): Promise<{
  level: PeringkatPapan[];
  donor: PeringkatPapan[];
  /** `null` = papan Giveaway gagal dihitung (mis. sqld tidak tersedia): kolomnya tidak boleh disentuh. */
  giveaway: PeringkatPapan[] | null;
}> {
  await Promise.all([siapkanSkemaXp(), siapkanSkemaDonasi()]);
  const [xpRows, donasiRows] = await Promise.all([
    rows(
      `user_xp?select=xp,user_id,users!inner(id,tag,is_developer,email,role)&xp=gt.0&order=xp.desc,updated_at.asc,user_id.asc&limit=60`,
    ),
    rows("rpc/kyora_donation_leaderboard", {
      method: "POST",
      body: JSON.stringify({ p_period: "all" }),
    }),
  ]);
  const level: PeringkatPapan[] = [];
  let urutan = 0;
  // deno-lint-ignore no-explicit-any
  for (const r of xpRows as any[]) {
    const u = r.users ?? {};
    if (akunStaf(u)) continue;
    const xp = Number(r.xp) || 0;
    if (xp <= 0) continue;
    // Peringkat selalu berurutan (1, 2, 3): tidak ada top yang dobel.
    const peringkat = ++urutan;
    if (peringkat > 3) break;
    const id = String(r.user_id ?? "");
    if (id) level.push({ id, rank: peringkat });
  }
  // deno-lint-ignore no-explicit-any
  const donor = topTiga((donasiRows as any[]).map((r) => ({
    rank: Number(r.rank) || 0,
    user_id: r.user_id ? String(r.user_id) : "",
  })));
  let giveaway: PeringkatPapan[] | null = null;
  if (sqldKlien) {
    try {
      giveaway = topTiga(await hitungEntriGiveaway(20));
    } catch (e) {
      console.error("[kyora] hitung giveaway gagal:", (e as Error).message);
    }
  }
  return { level, donor, giveaway };
}

let peringkatTerakhirAt = 0;
let peringkatSedangJalan: Promise<void> | null = null;

/**
 * Sinkron peringkat top 3 paling sering sekali per 45 detik per instance. Dipanggil dari rute
 * yang menampilkan tag peringkat (komentar, Chat Global) sebelum membaca data penulis, jadi
 * yang naik/turun peringkat langsung terlihat dan yang keluar dari top 3 kehilangan tagnya.
 * Tidak pernah melempar galat dan menunggu paling lama 3 detik.
 */
async function segarkanPeringkatBerkala(): Promise<void> {
  const sekarang = Date.now();
  if (!peringkatSedangJalan && sekarang - peringkatTerakhirAt < 45_000) return;
  if (!peringkatSedangJalan) {
    peringkatTerakhirAt = sekarang;
    peringkatSedangJalan = (async () => {
      const { level, donor, giveaway } = await hitungTopTiga();
      await perbaruiPeringkatPapan(level, donor, giveaway);
    })()
      .catch((err) => console.error("[kyora] sinkron peringkat gagal:", (err as Error).message))
      .finally(() => {
        peringkatSedangJalan = null;
      });
  }
  await denganBatas(peringkatSedangJalan, 3_000);
}

/** Cache singkat leaderboard publik — 30 detik, cukup menahan polling tanpa terasa basi. */
const CACHE_DONASI_MS = 30_000;
const cacheDonasi = new Map<string, { at: number; data: unknown[] }>();

/** Cache leaderboard Level (XP), batasnya sama dengan leaderboard donatur. */
const CACHE_LEVEL_MS = 30_000;
const cacheLevel = new Map<string, { at: number; data: unknown[] }>();
const cacheGiveaway = new Map<string, { at: number; data: unknown[] }>();

/** Ubah byte menjadi hex huruf kecil. */
function keHex(buf: ArrayBuffer): string {
  return Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256Hex(teks: string): Promise<string> {
  return keHex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(teks)));
}

/**
 * Perbandingan rahasia dengan waktu tetap.
 *
 * `crypto.subtle.timingSafeEqual` tidak tersedia di Deno, jadi dipakai XOR atas byte. Kedua
 * nilai di-hash SHA-256 dulu supaya panjangnya SELALU sama (panjang rahasia tidak bocor lewat
 * lama pembandingan) dan perulangan XOR berjalan atas jumlah byte yang tetap.
 */
async function samaAmanRahasia(a: string, b: string): Promise<boolean> {
  if (!a || !b) return false;
  const [ha, hb] = await Promise.all([sha256Hex(a), sha256Hex(b)]);
  let beda = 0;
  for (let i = 0; i < ha.length; i++) beda |= ha.charCodeAt(i) ^ hb.charCodeAt(i);
  return beda === 0;
}

/* ------------------------------------------------------------------------ backup ---- */
//
// Backup HANYA data penting (bukan dump penuh), dibuat Developer/Admin dari aplikasi,
// bisa diunduh sebagai berkas `.json.gz`, di-upload ke Google Drive, dan di-restore
// secara upsert idempoten (baris yang tidak ada di backup TIDAK dihapus).
//
// ISI BACKUP (daftar putih di TABEL_BACKUP di bawah — tabel di luar daftar tidak ikut):
//   users (tanpa token/sesi/password), app_settings (tanpa `push_state`), bans,
//   user_mutes, packages, global_rooms (konfigurasi room, tanpa pesannya),
//   clans + clan_roles/permissions/settings/admin_settings/members/join_requests/
//   invites/blacklist/rejoin_cooldown/leave_log/kick_requests/chat_mutes/progression/
//   wallets/wallet_ledger/member_contributions/daily_claims/daily_donations/
//   level_rewards/seasons/season_standings/cosmetics/owned/equipped/gacha_items/
//   gacha_inventory/gacha_equipped/gacha_pity/gacha_history/identity_reviews,
//   affinity_relationships, friendships, user_xp, user_kyrstal, kyrstal_bonus_premium,
//   user_borders, user_stiker, bookmarks, history, skip_times,
//   premium_requests (proof_url dikosongkan), premium_checkouts (qris_payload
//   dikosongkan), premium_midtrans (snap_token/redirect_url dikosongkan),
//   premium_events, premium_revokes, premium_payment_log (teks dikosongkan),
//   premium_gifts, premium_gift_claims, premium_hidden, saweria_donations (raw dibuang),
//   staff_requests, serta media penting (avatar/background/clan/stiker/ikon/qris dan
//   media lain yang dirujuk baris penting) lengkap dengan biner base64 + sha256 supaya
//   benar-benar bisa di-restore, bukan sekadar daftar id.
//
// SENGAJA TIDAK IKUT: inbox/chat pribadi, global_messages, clan_chat_messages,
//   clan_hall_*, episode_comments + comment_likes, foto chat/bukti/feedback,
//   sessions, device_tokens, push_event_log, foto_harian, anime_mal (cache),
//   skip_seek_samples, clan_activity, clan_notifications, clan_announcements,
//   clan_admin_audit, global_reads/poll_votes/reactions, token Drive, dan rahasia env.
//
// Google Drive (scope `drive.file`): login bisa dari aplikasi (Developer ketuk
// Login Google, server auth code ditukar backend) ATAU dari panel server
// (menu Backup menampilkan URL login Google; sesudah izin, kode/URL callback
// ditempel kembali ke terminal lalu ditukar backend). Refresh token disimpan
// TERENKRIPSI AES-256-GCM di `public.backup_drive_token` dengan kunci turunan
// `KYORA_BACKUP_SECRET`. Client ID memakai client login Google yang sama, jadi
// konfigurasi wajib di server tinggal `KYORA_GOOGLE_DRIVE_CLIENT_SECRET` +
// `KYORA_BACKUP_SECRET`. Jalur panel butuh redirect URI callback yang
// didaftarkan sekali di Google Cloud Console (env
// `KYORA_GOOGLE_DRIVE_REDIRECT_URI`, atau turunan alamat publik HTTPS).
// Tanpa secret lengkap, endpoint Drive membalas 503 yang jelas.

// Sama dengan client login Google aplikasi kecuali ditimpa env khusus Drive.
const DRIVE_CLIENT_ID = Deno.env.get("KYORA_GOOGLE_DRIVE_CLIENT_ID") ||
  GOOGLE_CLIENT_ID;
const DRIVE_CLIENT_SECRET = Deno.env.get("KYORA_GOOGLE_DRIVE_CLIENT_SECRET") ?? "";
const DRIVE_REDIRECT_URI = Deno.env.get("KYORA_GOOGLE_DRIVE_REDIRECT_URI") ?? "";
const BACKUP_SECRET = Deno.env.get("KYORA_BACKUP_SECRET") ?? "";
const DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file";
const DRIVE_FOLDER_NAMA = "Kyora Backup";
/** Batas total biner media penting dalam satu backup (di atas ini backup ditolak jelas). */
const BACKUP_MAKS_MEDIA_BYTE = 384 * 1024 * 1024;
/** Batas badan unggahan restore (gzip atau JSON) dari aplikasi. */
const BACKUP_MAKS_RESTORE_BYTE = 96 * 1024 * 1024;

class GalatBackup extends Error {
  status: number;
  constructor(status: number, pesan: string) {
    super(pesan);
    this.status = status;
  }
}

interface TabelBackup {
  nama: string;
  /** `pg` selalu Postgres; `auto` sqld bila aktif (otoritatif), selain itu Postgres. */
  sumber: "pg" | "auto";
  kunci: string[];
  /** Kolom yang tidak pernah masuk backup. */
  buang?: string[];
  /** Kolom yang masuk sebagai string kosong; saat restore tidak menimpa nilai sekarang. */
  kosongkan?: string[];
}

/** Urutan = urutan restore (induk sebelum anak yang merujuknya). */
const TABEL_BACKUP: TabelBackup[] = [
  { nama: "users", sumber: "pg", kunci: ["id"] },
  { nama: "app_settings", sumber: "pg", kunci: ["key"] },
  { nama: "bans", sumber: "pg", kunci: ["user_id"] },
  { nama: "user_mutes", sumber: "auto", kunci: ["user_id"] },
  { nama: "packages", sumber: "pg", kunci: ["id"] },
  { nama: "global_rooms", sumber: "pg", kunci: ["id"] },
  { nama: "clan_roles", sumber: "pg", kunci: ["role"] },
  { nama: "clan_role_permissions", sumber: "pg", kunci: ["role", "permission"] },
  { nama: "clans", sumber: "pg", kunci: ["id"] },
  { nama: "clan_settings", sumber: "pg", kunci: ["clan_id"] },
  { nama: "clan_admin_settings", sumber: "pg", kunci: ["id"] },
  { nama: "clan_members", sumber: "pg", kunci: ["clan_id", "user_id"] },
  { nama: "clan_join_requests", sumber: "pg", kunci: ["id"] },
  { nama: "clan_invites", sumber: "pg", kunci: ["id"] },
  { nama: "clan_blacklist", sumber: "pg", kunci: ["clan_id", "user_id"] },
  { nama: "clan_rejoin_cooldown", sumber: "pg", kunci: ["clan_id", "user_id"] },
  { nama: "clan_leave_log", sumber: "pg", kunci: ["user_id"] },
  { nama: "clan_kick_requests", sumber: "pg", kunci: ["id"] },
  { nama: "clan_chat_mutes", sumber: "pg", kunci: ["clan_id", "user_id"] },
  { nama: "clan_progression", sumber: "pg", kunci: ["clan_id"] },
  { nama: "clan_wallets", sumber: "pg", kunci: ["clan_id"] },
  { nama: "clan_wallet_ledger", sumber: "pg", kunci: ["id"] },
  { nama: "clan_member_contributions", sumber: "pg", kunci: ["clan_id", "user_id"] },
  { nama: "clan_daily_claims", sumber: "pg", kunci: ["user_id", "claim_date"] },
  { nama: "clan_daily_donations", sumber: "pg", kunci: ["clan_id", "user_id", "donation_date"] },
  { nama: "clan_level_rewards", sumber: "pg", kunci: ["clan_id", "level"] },
  { nama: "clan_seasons", sumber: "pg", kunci: ["id"] },
  { nama: "clan_season_standings", sumber: "pg", kunci: ["season_id", "clan_id"] },
  { nama: "clan_cosmetics", sumber: "pg", kunci: ["id"] },
  { nama: "clan_owned_cosmetics", sumber: "pg", kunci: ["clan_id", "cosmetic_id"] },
  { nama: "clan_equipped_cosmetics", sumber: "pg", kunci: ["clan_id", "kind"] },
  { nama: "clan_gacha_items", sumber: "pg", kunci: ["id"] },
  { nama: "clan_gacha_inventory", sumber: "pg", kunci: ["clan_id", "item_id"] },
  { nama: "clan_gacha_equipped", sumber: "pg", kunci: ["clan_id", "kind"] },
  { nama: "clan_gacha_pity", sumber: "pg", kunci: ["clan_id"] },
  { nama: "clan_gacha_history", sumber: "pg", kunci: ["id"] },
  { nama: "clan_identity_reviews", sumber: "pg", kunci: ["id"] },
  { nama: "affinity_relationships", sumber: "pg", kunci: ["id"] },
  { nama: "friendships", sumber: "pg", kunci: ["id"] },
  { nama: "user_xp", sumber: "pg", kunci: ["user_id"] },
  { nama: "user_kyrstal", sumber: "pg", kunci: ["user_id"] },
  { nama: "kyrstal_bonus_premium", sumber: "pg", kunci: ["request_id"] },
  { nama: "user_borders", sumber: "pg", kunci: ["user_id", "border_id"] },
  { nama: "user_stiker", sumber: "pg", kunci: ["id"] },
  { nama: "bookmarks", sumber: "auto", kunci: ["user_id", "anime_slug"] },
  { nama: "history", sumber: "auto", kunci: ["user_id", "episode_slug"] },
  { nama: "skip_times", sumber: "pg", kunci: ["id"] },
  { nama: "premium_requests", sumber: "auto", kunci: ["id"], kosongkan: ["proof_url"] },
  { nama: "premium_checkouts", sumber: "auto", kunci: ["id"], kosongkan: ["qris_payload"] },
  { nama: "premium_midtrans", sumber: "auto", kunci: ["order_id"], kosongkan: ["snap_token", "redirect_url"] },
  { nama: "premium_events", sumber: "pg", kunci: ["id"] },
  { nama: "premium_revokes", sumber: "auto", kunci: ["id"] },
  { nama: "premium_payment_log", sumber: "auto", kunci: ["id"], kosongkan: ["teks"] },
  { nama: "premium_gifts", sumber: "auto", kunci: ["id"] },
  { nama: "premium_gift_claims", sumber: "auto", kunci: ["gift_id", "user_id"] },
  { nama: "premium_hidden", sumber: "auto", kunci: ["id"] },
  { nama: "saweria_donations", sumber: "pg", kunci: ["id"], buang: ["raw"] },
  { nama: "staff_requests", sumber: "pg", kunci: ["id"] },
];

const MEDIA_BACKUP_JENIS = ["avatar", "background", "clan", "stiker", "ikon", "qris"];
const MEDIA_BACKUP_TERLARANG = new Set(["bukti", "chat_global", "chat_pb", "chat_clan", "feedback"]);
const BACKUP_PENGECUALIAN = [
  "inbox/chat pribadi", "global_messages", "clan_chat_messages", "clan_hall_*",
  "episode_comments", "foto chat/bukti/feedback", "sessions", "device_tokens",
  "push_event_log", "cache (anime_mal, push_state, foto_harian, skip_seek_samples)",
  "clan_activity/clan_notifications/clan_announcements/clan_admin_audit",
  "token Drive dan rahasia env",
];

/** Tabel token Drive + log backup; dibuat migrasi 20270217, di sini jaring pengaman runtime. */
let skemaBackupSiap: Promise<void> | null = null;
function siapkanSkemaBackup(): Promise<void> {
  skemaBackupSiap ??= (async () => {
    await dbMedia(async (db) => {
      await db.unsafe(`
        CREATE TABLE IF NOT EXISTS public.backup_drive_token (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          refresh_token_enc TEXT NOT NULL,
          email TEXT NOT NULL DEFAULT '',
          folder_id TEXT NOT NULL DEFAULT '',
          connected_by TEXT NOT NULL DEFAULT '',
          updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
        );
        CREATE TABLE IF NOT EXISTS public.backup_oauth_state (
          nonce TEXT PRIMARY KEY,
          user_id TEXT NOT NULL DEFAULT '',
          expires_at TIMESTAMPTZ NOT NULL
        );
        CREATE TABLE IF NOT EXISTS public.backup_log (
          id BIGSERIAL PRIMARY KEY,
          aksi TEXT NOT NULL,
          oleh TEXT NOT NULL DEFAULT '',
          rincian JSONB NOT NULL DEFAULT '{}'::jsonb,
          created_at TIMESTAMPTZ NOT NULL DEFAULT now()
        );
        ALTER TABLE public.backup_drive_token ENABLE ROW LEVEL SECURITY;
        ALTER TABLE public.backup_oauth_state ENABLE ROW LEVEL SECURITY;
        ALTER TABLE public.backup_log ENABLE ROW LEVEL SECURITY;
        REVOKE ALL ON public.backup_drive_token FROM anon, authenticated;
        REVOKE ALL ON public.backup_oauth_state FROM anon, authenticated;
        REVOKE ALL ON public.backup_log FROM anon, authenticated;
      `);
    });
  })().catch((e) => {
    skemaBackupSiap = null;
    throw e;
  });
  return skemaBackupSiap;
}

async function catatBackup(aksi: string, oleh: string, rincian: unknown): Promise<void> {
  try {
    await siapkanSkemaBackup();
    await dbMedia(async (db) =>
      await db`INSERT INTO public.backup_log (aksi, oleh, rincian)
               VALUES (${aksi}, ${oleh}, ${JSON.stringify(rincian ?? {})}::jsonb)`);
  } catch { /* log tidak boleh menggagalkan backup/restore */ }
}

/** Nilai database → nilai JSON yang aman (Date, bigint, bytea, objek bersarang). */
function nilaiJsonBackup(v: unknown): unknown {
  if (v === null || v === undefined) return null;
  if (v instanceof Date) return v.toISOString();
  if (typeof v === "bigint") {
    return v >= BigInt(Number.MIN_SAFE_INTEGER) && v <= BigInt(Number.MAX_SAFE_INTEGER)
      ? Number(v)
      : String(v);
  }
  if (v instanceof Uint8Array) return null; // biner hanya lewat bagian media
  if (Array.isArray(v)) return v.map(nilaiJsonBackup);
  if (typeof v === "object") {
    return Object.fromEntries(
      Object.entries(v as Record<string, unknown>).map(([k, x]) => [k, nilaiJsonBackup(x)]),
    );
  }
  return v;
}

const kutipIdent = (nama: string): string => {
  if (!/^[a-z_][a-z0-9_]*$/.test(nama)) throw new GalatBackup(400, `Nama tidak valid: ${nama}`);
  return `"${nama}"`;
};

interface KolomPg { nama: string; tipe: string; udt: string }
const cacheKolomPg = new Map<string, KolomPg[] | null>();
async function kolomPg(tabel: string): Promise<KolomPg[] | null> {
  if (cacheKolomPg.has(tabel)) return cacheKolomPg.get(tabel) ?? null;
  const baris = await dbMedia(async (db) =>
    await db`
      SELECT column_name AS nama, data_type AS tipe, udt_name AS udt
        FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = ${tabel}
         AND is_generated = 'NEVER'
       ORDER BY ordinal_position`);
  const hasil = (baris as KolomPg[]).length ? (baris as KolomPg[]) : null;
  cacheKolomPg.set(tabel, hasil);
  return hasil;
}

async function kolomSqld(tabel: string): Promise<string[] | null> {
  if (!sqldKlien) return null;
  try {
    const [baris] = await sqldKlien.sql([{ sql: `PRAGMA table_info(${kutipIdent(tabel)})` }]);
    // deno-lint-ignore no-explicit-any
    const nama = (baris as any[]).map((r) => String(r.name));
    return nama.length ? nama : null;
  } catch {
    return null;
  }
}

/** Kolom yang boleh ikut: buang kolom rahasia/token apa pun namanya. */
function kolomBackupSah(def: TabelBackup, semua: string[]): string[] {
  const buang = new Set(def.buang ?? []);
  return semua.filter((k) =>
    !buang.has(k) && !/(token|password|secret|session)/i.test(k)
  );
}

function bersihkanBarisBackup(
  def: TabelBackup,
  // deno-lint-ignore no-explicit-any
  baris: any,
  kolom: string[],
  // deno-lint-ignore no-explicit-any
): any | null {
  if (def.nama === "app_settings" && String(baris.key) === "push_state") return null;
  // deno-lint-ignore no-explicit-any
  const hasil: any = {};
  for (const k of kolom) {
    hasil[k] = (def.kosongkan ?? []).includes(k) ? "" : nilaiJsonBackup(baris[k]);
  }
  return hasil;
}

/** Baca satu tabel backup (berhalaman). `null` = tabel tidak ada di server ini. */
// deno-lint-ignore no-explicit-any
async function bacaTabelBackup(def: TabelBackup): Promise<any[] | null> {
  const pakaiSqld = def.sumber === "auto" && !!sqldKlien;
  if (pakaiSqld) {
    const kolomSemua = await kolomSqld(def.nama);
    if (!kolomSemua) return null;
    const kolom = kolomBackupSah(def, kolomSemua);
    // deno-lint-ignore no-explicit-any
    const hasil: any[] = [];
    for (let offset = 0;; offset += 1000) {
      const [baris] = await sqldKlien!.sql([{
        sql: `SELECT ${kolom.map(kutipIdent).join(", ")} FROM ${kutipIdent(def.nama)} ` +
          `ORDER BY ${def.kunci.map(kutipIdent).join(", ")} LIMIT 1000 OFFSET ${offset}`,
      }]);
      // deno-lint-ignore no-explicit-any
      for (const r of baris as any[]) {
        const bersih = bersihkanBarisBackup(def, r, kolom);
        if (bersih) hasil.push(bersih);
      }
      if ((baris as unknown[]).length < 1000) break;
    }
    return hasil;
  }
  const kolomSemua = await kolomPg(def.nama);
  if (!kolomSemua) return null;
  const kolom = kolomBackupSah(def, kolomSemua.map((k) => k.nama));
  const urut = def.kunci.filter((k) => kolom.includes(k));
  // deno-lint-ignore no-explicit-any
  const hasil: any[] = [];
  for (let offset = 0;; offset += 1000) {
    const baris = await dbMedia(async (db) =>
      await db.unsafe(
        `SELECT ${kolom.map(kutipIdent).join(", ")} FROM public.${kutipIdent(def.nama)}` +
          (urut.length ? ` ORDER BY ${urut.map(kutipIdent).join(", ")}` : "") +
          ` LIMIT 1000 OFFSET ${offset}`,
      ));
    // deno-lint-ignore no-explicit-any
    for (const r of baris as any[]) {
      const bersih = bersihkanBarisBackup(def, r, kolom);
      if (bersih) hasil.push(bersih);
    }
    if ((baris as unknown[]).length < 1000) break;
  }
  return hasil;
}

function bytesKeBase64(bytes: Uint8Array): string {
  let biner = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    biner += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(biner);
}

function base64KeBytes(teks: string): Uint8Array {
  const biner = atob(teks);
  const hasil = new Uint8Array(biner.length);
  for (let i = 0; i < biner.length; i++) hasil[i] = biner.charCodeAt(i);
  return hasil;
}

async function sha256HexBytes(bytes: Uint8Array): Promise<string> {
  return keHex(await crypto.subtle.digest("SHA-256", bytes as unknown as BufferSource));
}

async function gzipBytes(bytes: Uint8Array): Promise<Uint8Array> {
  const aliran = new Blob([bytes as unknown as BlobPart]).stream()
    .pipeThrough(new CompressionStream("gzip"));
  return new Uint8Array(await new Response(aliran).arrayBuffer());
}

async function gunzipBytes(bytes: Uint8Array): Promise<Uint8Array> {
  const aliran = new Blob([bytes as unknown as BlobPart]).stream()
    .pipeThrough(new DecompressionStream("gzip"));
  return new Uint8Array(await new Response(aliran).arrayBuffer());
}

interface HasilBuatBackup {
  // deno-lint-ignore no-explicit-any
  objek: any;
  gzip: Uint8Array;
  namaBerkas: string;
  ringkasan: Record<string, unknown>;
}

/** Buat objek backup + gzip-nya. Melempar GalatBackup bila media terlalu besar. */
async function buatBackup(oleh: Identity): Promise<HasilBuatBackup> {
  // deno-lint-ignore no-explicit-any
  const tabel: Record<string, any[]> = {};
  const jumlah: Record<string, number> = {};
  const dilewati: string[] = [];
  for (const def of TABEL_BACKUP) {
    const baris = await bacaTabelBackup(def);
    if (baris === null) {
      dilewati.push(def.nama);
      continue;
    }
    tabel[def.nama] = baris;
    jumlah[def.nama] = baris.length;
  }

  // Media penting: semua kind penting + media yang dirujuk baris penting di atas
  // (mis. avatar warisan kind `lain`), kecuali kind terlarang (chat/bukti/feedback).
  const dirujuk = new Set<string>();
  for (const baris of Object.values(tabel)) {
    for (const r of baris) {
      for (const id of ekstrakSemuaMediaId(JSON.stringify(r))) dirujuk.add(id);
    }
  }
  for (const r of tabel.user_stiker ?? []) {
    const id = ekstrakMediaId(String(r.kunci ?? ""));
    if (id) dirujuk.add(id);
  }
  for (const r of tabel.app_settings ?? []) {
    const teks = JSON.stringify(r.value ?? {});
    for (const m of teks.matchAll(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi)) {
      dirujuk.add(m[0].toLowerCase());
    }
  }
  const idDirujuk = [...dirujuk];
  const meta = await dbMedia(async (db) =>
    idDirujuk.length
      ? await db`
          SELECT id::text AS id, user_id, kind, mime, ukuran, sha256, lebar, tinggi, created_at
            FROM public.media
           WHERE kind = ANY(${MEDIA_BACKUP_JENIS}::text[])
              OR id = ANY(${idDirujuk}::uuid[])
           ORDER BY created_at ASC, id ASC`
      : await db`
          SELECT id::text AS id, user_id, kind, mime, ukuran, sha256, lebar, tinggi, created_at
            FROM public.media
           WHERE kind = ANY(${MEDIA_BACKUP_JENIS}::text[])
           ORDER BY created_at ASC, id ASC`);
  // deno-lint-ignore no-explicit-any
  const metaPenting = (meta as any[]).filter((m) => !MEDIA_BACKUP_TERLARANG.has(String(m.kind)));
  const totalByte = metaPenting.reduce((n, m) => n + Number(m.ukuran || 0), 0);
  if (totalByte > BACKUP_MAKS_MEDIA_BYTE) {
    throw new GalatBackup(
      413,
      `Media penting terlalu besar untuk satu backup (${Math.round(totalByte / 1048576)} MB, ` +
        `batas ${Math.round(BACKUP_MAKS_MEDIA_BYTE / 1048576)} MB).`,
    );
  }
  // deno-lint-ignore no-explicit-any
  const media: any[] = [];
  for (const m of metaPenting) {
    const [baris] = await dbMedia(async (db) =>
      await db`SELECT data FROM public.media WHERE id = ${String(m.id)}::uuid LIMIT 1`);
    if (!baris) continue;
    const bytes = baris.data instanceof Uint8Array
      ? baris.data
      : new Uint8Array(baris.data as ArrayBuffer);
    media.push({
      id: String(m.id),
      user_id: String(m.user_id),
      kind: String(m.kind),
      mime: String(m.mime),
      ukuran: bytes.length,
      sha256: String(m.sha256),
      lebar: m.lebar === null ? null : Number(m.lebar),
      tinggi: m.tinggi === null ? null : Number(m.tinggi),
      created_at: nilaiJsonBackup(m.created_at),
      data_base64: bytesKeBase64(bytes),
    });
  }

  const dibuatAt = new Date().toISOString();
  const checksum = await sha256HexBytes(new TextEncoder().encode(
    JSON.stringify(tabel) + "|" + media.map((m) => `${m.id}:${m.sha256}`).join(","),
  ));
  const objek = {
    format: "kyora-backup",
    versi: 1,
    dibuat_at: dibuatAt,
    dibuat_oleh: oleh.email,
    checksum,
    pengecualian: BACKUP_PENGECUALIAN,
    tabel_dilewati: dilewati,
    jumlah,
    media_jumlah: media.length,
    media_byte: totalByte,
    tabel,
    media,
  };
  const gzip = await gzipBytes(new TextEncoder().encode(JSON.stringify(objek)));
  const cap = dibuatAt.replace(/[-:]/g, "").replace("T", "-").slice(0, 15);
  return {
    objek,
    gzip,
    namaBerkas: `kyora-backup-${cap}.json.gz`,
    ringkasan: {
      dibuat_at: dibuatAt,
      checksum,
      jumlah,
      tabel_dilewati: dilewati,
      media_jumlah: media.length,
      media_byte: totalByte,
      ukuran_gzip: gzip.length,
    },
  };
}

/** Parameter Postgres sesuai tipe kolom (jsonb/bool/angka/waktu dari JSON backup). */
function parameterPg(kolom: KolomPg, v: unknown): unknown {
  if (v === null || v === undefined) return null;
  if (kolom.tipe === "jsonb" || kolom.tipe === "json") return JSON.stringify(v);
  if (kolom.tipe === "boolean") return v === true || v === 1 || v === "true" || v === "1";
  if (kolom.tipe === "ARRAY") return Array.isArray(v) ? v : [v];
  return v;
}

function castPg(kolom: KolomPg): string {
  if (kolom.tipe === "ARRAY") return `::${kolom.udt.replace(/^_/, "")}[]`;
  const peta: Record<string, string> = {
    "timestamp with time zone": "timestamptz",
    "timestamp without time zone": "timestamp",
    "double precision": "double precision",
    "character varying": "varchar",
  };
  return `::${peta[kolom.tipe] ?? kolom.tipe}`;
}

interface HasilTabelRestore { diterima: number; berhasil: number; gagal: number }

/** Upsert satu tabel Postgres (batch, jatuh ke per-baris agar kegagalan terhitung). */
async function restoreTabelPg(
  def: TabelBackup,
  // deno-lint-ignore no-explicit-any
  baris: any[],
  galat: string[],
): Promise<HasilTabelRestore> {
  const hasil: HasilTabelRestore = { diterima: baris.length, berhasil: 0, gagal: 0 };
  if (!baris.length) return hasil;
  const kolomSemua = await kolomPg(def.nama);
  if (!kolomSemua) {
    hasil.gagal = baris.length;
    galat.push(`${def.nama}: tabel tidak ada di server ini`);
    return hasil;
  }
  const terlarang = new Set([...(def.buang ?? []), ...(def.kosongkan ?? [])]);
  const kunciAda = new Set<string>();
  for (const r of baris) for (const k of Object.keys(r ?? {})) kunciAda.add(k);
  const kolom = kolomSemua.filter((k) =>
    kunciAda.has(k.nama) && !terlarang.has(k.nama) && !/(token|password|secret|session)/i.test(k.nama)
  );
  if (!def.kunci.every((k) => kolom.some((c) => c.nama === k))) {
    hasil.gagal = baris.length;
    galat.push(`${def.nama}: kolom kunci ${def.kunci.join(",")} tidak lengkap di backup`);
    return hasil;
  }
  const ubah = kolom.filter((k) => !def.kunci.includes(k.nama));
  const akhiran = ubah.length
    ? `ON CONFLICT (${def.kunci.map(kutipIdent).join(", ")}) DO UPDATE SET ` +
      ubah.map((k) => `${kutipIdent(k.nama)} = EXCLUDED.${kutipIdent(k.nama)}`).join(", ")
    : `ON CONFLICT (${def.kunci.map(kutipIdent).join(", ")}) DO NOTHING`;
  const jalankan = async (potong: any[]): Promise<void> => {
    const nilai: unknown[] = [];
    const kelompok = potong.map((r) =>
      "(" + kolom.map((k) => {
        nilai.push(parameterPg(k, r[k.nama]));
        return `$${nilai.length}${castPg(k)}`;
      }).join(", ") + ")"
    );
    await dbMedia(async (db) =>
      await db.unsafe(
        `INSERT INTO public.${kutipIdent(def.nama)} (${kolom.map((k) => kutipIdent(k.nama)).join(", ")}) ` +
          `VALUES ${kelompok.join(", ")} ${akhiran}`,
        nilai,
      ));
  };
  for (let i = 0; i < baris.length; i += 200) {
    const potong = baris.slice(i, i + 200);
    try {
      await jalankan(potong);
      hasil.berhasil += potong.length;
    } catch {
      for (const r of potong) {
        try {
          await jalankan([r]);
          hasil.berhasil++;
        } catch (e) {
          hasil.gagal++;
          if (galat.length < 20) galat.push(`${def.nama}: ${(e as Error).message.slice(0, 160)}`);
        }
      }
    }
  }
  // Samakan sequence serial (mis. user_stiker.id) dengan isi hasil restore.
  for (const k of kolom) {
    if (!["integer", "bigint", "smallint"].includes(k.tipe)) continue;
    await dbMedia(async (db) =>
      await db.unsafe(
        `SELECT setval(pg_get_serial_sequence('public.${def.nama}', '${k.nama}'), ` +
          `GREATEST(COALESCE((SELECT MAX(${kutipIdent(k.nama)}) FROM public.${kutipIdent(def.nama)}), 1), 1)) ` +
          `WHERE pg_get_serial_sequence('public.${def.nama}', '${k.nama}') IS NOT NULL`,
      )).catch(() => {});
  }
  return hasil;
}

/** Upsert satu tabel sqld (batch, jatuh ke per-baris agar kegagalan terhitung). */
async function restoreTabelSqld(
  def: TabelBackup,
  // deno-lint-ignore no-explicit-any
  baris: any[],
  galat: string[],
): Promise<HasilTabelRestore> {
  const hasil: HasilTabelRestore = { diterima: baris.length, berhasil: 0, gagal: 0 };
  if (!baris.length) return hasil;
  const kolomSemua = await kolomSqld(def.nama);
  if (!kolomSemua || !sqldKlien) {
    hasil.gagal = baris.length;
    galat.push(`${def.nama}: tabel sqld tidak ada di server ini`);
    return hasil;
  }
  const terlarang = new Set([...(def.buang ?? []), ...(def.kosongkan ?? [])]);
  const kunciAda = new Set<string>();
  for (const r of baris) for (const k of Object.keys(r ?? {})) kunciAda.add(k);
  const kolom = kolomSemua.filter((k) =>
    kunciAda.has(k) && !terlarang.has(k) && !/(token|password|secret|session)/i.test(k)
  );
  if (!def.kunci.every((k) => kolom.includes(k))) {
    hasil.gagal = baris.length;
    galat.push(`${def.nama}: kolom kunci ${def.kunci.join(",")} tidak lengkap di backup`);
    return hasil;
  }
  const ubah = kolom.filter((k) => !def.kunci.includes(k));
  const akhiran = ubah.length
    ? `ON CONFLICT (${def.kunci.map(kutipIdent).join(", ")}) DO UPDATE SET ` +
      ubah.map((k) => `${kutipIdent(k)} = excluded.${kutipIdent(k)}`).join(", ")
    : `ON CONFLICT (${def.kunci.map(kutipIdent).join(", ")}) DO NOTHING`;
  const nilaiSqld = (v: unknown): unknown => {
    if (v === null || v === undefined) return null;
    if (typeof v === "boolean") return v ? 1 : 0;
    if (typeof v === "object") return JSON.stringify(v);
    return v;
  };
  const jalankan = async (potong: any[]): Promise<void> => {
    await sqldKlien!.sql([{
      sql: `INSERT INTO ${kutipIdent(def.nama)} (${kolom.map(kutipIdent).join(", ")}) VALUES ` +
        potong.map(() => `(${kolom.map(() => "?").join(", ")})`).join(", ") + ` ${akhiran}`,
      args: potong.flatMap((r) => kolom.map((k) => nilaiSqld(r[k]))),
    }]);
  };
  for (let i = 0; i < baris.length; i += 100) {
    const potong = baris.slice(i, i + 100);
    try {
      await jalankan(potong);
      hasil.berhasil += potong.length;
    } catch {
      for (const r of potong) {
        try {
          await jalankan([r]);
          hasil.berhasil++;
        } catch (e) {
          hasil.gagal++;
          if (galat.length < 20) galat.push(`${def.nama}: ${(e as Error).message.slice(0, 160)}`);
        }
      }
    }
  }
  return hasil;
}

/** Restore media penting (verifikasi sha256; pemilik harus ada). */
async function restoreMediaBackup(
  // deno-lint-ignore no-explicit-any
  media: any[],
  galat: string[],
): Promise<HasilTabelRestore> {
  const hasil: HasilTabelRestore = { diterima: media.length, berhasil: 0, gagal: 0 };
  for (const m of media) {
    try {
      const id = String(m.id ?? "").toLowerCase();
      const kind = String(m.kind ?? "");
      if (!REGEX_UUID.test(id)) throw new Error("id media tidak valid");
      if (MEDIA_BACKUP_TERLARANG.has(kind) || !MEDIA_JENIS.has(kind)) {
        throw new Error(`kind media tidak boleh di-restore: ${kind}`);
      }
      if (!MEDIA_MIME[String(m.mime ?? "")]) throw new Error("mime media tidak dikenal");
      const bytes = base64KeBytes(String(m.data_base64 ?? ""));
      if (!bytes.length || bytes.length !== Number(m.ukuran)) {
        throw new Error("ukuran media tidak cocok");
      }
      const sha = await sha256HexBytes(bytes);
      if (m.sha256 && sha !== String(m.sha256).toLowerCase()) {
        throw new Error("sha256 media tidak cocok");
      }
      await dbMedia(async (db) =>
        await db`
          INSERT INTO public.media (id, user_id, kind, mime, ukuran, sha256, data, lebar, tinggi, created_at)
          VALUES (${id}::uuid, ${String(m.user_id)}, ${kind}, ${String(m.mime)},
                  ${bytes.length}, ${sha}, ${bytes},
                  ${m.lebar === null || m.lebar === undefined ? null : Number(m.lebar)},
                  ${m.tinggi === null || m.tinggi === undefined ? null : Number(m.tinggi)},
                  ${String(m.created_at ?? new Date().toISOString())}::timestamptz)
          ON CONFLICT (id) DO UPDATE SET
            user_id = EXCLUDED.user_id, kind = EXCLUDED.kind, mime = EXCLUDED.mime,
            ukuran = EXCLUDED.ukuran, sha256 = EXCLUDED.sha256, data = EXCLUDED.data,
            lebar = EXCLUDED.lebar, tinggi = EXCLUDED.tinggi`);
      hasil.berhasil++;
    } catch (e) {
      hasil.gagal++;
      if (galat.length < 20) galat.push(`media: ${(e as Error).message.slice(0, 160)}`);
    }
  }
  return hasil;
}

/**
 * Restore upsert idempoten: hanya tabel daftar putih, baris di luar backup tidak
 * dihapus, kolom kosongkan (proof_url dll.) tidak menimpa nilai sekarang.
 */
async function restoreBackup(objek: any, oleh: Identity): Promise<Record<string, unknown>> {
  if (!objek || objek.format !== "kyora-backup" || Number(objek.versi) !== 1) {
    throw new GalatBackup(400, "Berkas ini bukan backup Kyora versi 1.");
  }
  const tabelMasuk = (objek.tabel && typeof objek.tabel === "object") ? objek.tabel : {};
  const mediaMasuk = Array.isArray(objek.media) ? objek.media : [];
  if (objek.checksum) {
    const hitung = await sha256HexBytes(new TextEncoder().encode(
      JSON.stringify(tabelMasuk) + "|" +
        // deno-lint-ignore no-explicit-any
        mediaMasuk.map((m: any) => `${m.id}:${m.sha256}`).join(","),
    ));
    if (hitung !== String(objek.checksum)) {
      throw new GalatBackup(400, "Checksum backup tidak cocok; berkas rusak atau diubah.");
    }
  }
  const galat: string[] = [];
  const perTabel: Record<string, HasilTabelRestore> = {};
  const dikenal = new Set(TABEL_BACKUP.map((d) => d.nama));
  const diabaikan = Object.keys(tabelMasuk).filter((n) => !dikenal.has(n));
  let mediaHasil: HasilTabelRestore = { diterima: 0, berhasil: 0, gagal: 0 };
  for (const def of TABEL_BACKUP) {
    const baris = Array.isArray(tabelMasuk[def.nama]) ? tabelMasuk[def.nama] : [];
    perTabel[def.nama] = def.sumber === "auto" && sqldKlien
      ? await restoreTabelSqld(def, baris, galat)
      : await restoreTabelPg(def, baris, galat);
    // Media setelah users (FK pemilik), sebelum tabel yang merujuknya tampil.
    if (def.nama === "users") mediaHasil = await restoreMediaBackup(mediaMasuk, galat);
  }
  const ringkasan = {
    ok: true,
    dibuat_at: String(objek.dibuat_at ?? ""),
    tabel: perTabel,
    media: mediaHasil,
    tabel_diabaikan: diabaikan,
    galat,
    catatan: "Upsert idempoten: data yang tidak ada di backup tidak dihapus.",
  };
  await catatBackup("restore", oleh.email, {
    dibuat_at: ringkasan.dibuat_at,
    media: mediaHasil,
    gagal: Object.values(perTabel).reduce((n, t) => n + t.gagal, 0) + mediaHasil.gagal,
  });
  return ringkasan;
}

/** Urai badan restore: gzip, JSON backup langsung, atau amplop {konfirmasi, backup}. */
async function uraiBadanRestore(
  bytes: Uint8Array,
): Promise<{ objek: any; konfirmasi: string }> {
  let teks: string;
  if (bytes.length >= 2 && bytes[0] === 0x1f && bytes[1] === 0x8b) {
    teks = new TextDecoder().decode(await gunzipBytes(bytes));
  } else {
    teks = new TextDecoder().decode(bytes);
  }
  let parsed: any;
  try {
    parsed = JSON.parse(teks);
  } catch {
    throw new GalatBackup(400, "Isi backup bukan JSON/gzip JSON yang valid.");
  }
  if (parsed && parsed.format === "kyora-backup") return { objek: parsed, konfirmasi: "" };
  if (parsed && parsed.backup) {
    return { objek: parsed.backup, konfirmasi: String(parsed.konfirmasi ?? "") };
  }
  throw new GalatBackup(400, "Berkas ini bukan backup Kyora versi 1.");
}

/* ------------------------------------------------------------ Google Drive ---- */

function driveBelumLengkap(): string[] {
  const kurang: string[] = [];
  // Client ID jatuh ke client login Google; redirect URI hanya jalur browser lama.
  if (!DRIVE_CLIENT_SECRET) kurang.push("KYORA_GOOGLE_DRIVE_CLIENT_SECRET");
  if (!BACKUP_SECRET) kurang.push("KYORA_BACKUP_SECRET");
  return kurang;
}

/** Redirect URI callback untuk login Drive dari panel server. */
function redirectDrivePanel(): string {
  if (DRIVE_REDIRECT_URI) return DRIVE_REDIRECT_URI;
  // Alamat publik HTTPS bisa diturunkan jadi callback backend sendiri; URI
  // persisnya tetap harus didaftarkan sekali di Google Cloud Console.
  if (KYORA_PUBLIC_URL.startsWith("https://")) {
    return `${BASE_FUNGSI}/backup/drive/callback`;
  }
  return "";
}

function wajibDriveSiap(): void {
  const kurang = driveBelumLengkap();
  if (kurang.length) {
    throw new GalatBackup(
      503,
      `Google Drive belum dikonfigurasi di server. Isi env: ${kurang.join(", ")} lalu restart backend.`,
    );
  }
}

async function kunciBackupAes(): Promise<CryptoKey> {
  const bahan = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(BACKUP_SECRET),
  );
  return await crypto.subtle.importKey("raw", bahan, "AES-GCM", false, ["encrypt", "decrypt"]);
}

async function enkripsiRahasia(teks: string): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const cipher = new Uint8Array(await crypto.subtle.encrypt(
    { name: "AES-GCM", iv: iv as unknown as BufferSource },
    await kunciBackupAes(),
    new TextEncoder().encode(teks),
  ));
  return `${bytesKeBase64(iv)}.${bytesKeBase64(cipher)}`;
}

async function dekripsiRahasia(tersimpan: string): Promise<string> {
  const [iv64, cipher64] = tersimpan.split(".");
  if (!iv64 || !cipher64) throw new GalatBackup(500, "Token Drive tersimpan rusak.");
  const polos = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: base64KeBytes(iv64) as unknown as BufferSource },
    await kunciBackupAes(),
    base64KeBytes(cipher64) as unknown as BufferSource,
  );
  return new TextDecoder().decode(polos);
}

const base64urlBytes = (bytes: Uint8Array): string =>
  bytesKeBase64(bytes).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function tandaStateBackup(payloadB64: string): Promise<string> {
  const kunci = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(BACKUP_SECRET),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const tanda = new Uint8Array(await crypto.subtle.sign(
    "HMAC",
    kunci,
    new TextEncoder().encode(payloadB64),
  ));
  return base64urlBytes(tanda);
}

/** State OAuth bertanda tangan + nonce sekali pakai di DB (anti-CSRF + anti-replay). */
async function buatStateDrive(
  who: Identity,
  mode = "",
  redirectUri = "",
): Promise<string> {
  await siapkanSkemaBackup();
  await dbMedia(async (db) =>
    await db`DELETE FROM public.backup_oauth_state WHERE expires_at < now()`);
  const nonce = crypto.randomUUID();
  await dbMedia(async (db) =>
    await db`INSERT INTO public.backup_oauth_state (nonce, user_id, expires_at)
             VALUES (${nonce}, ${who.sub}, now() + interval '10 minutes')`);
  const payload = base64urlBytes(new TextEncoder().encode(JSON.stringify({
    sub: who.sub,
    email: who.email,
    nonce,
    mode,
    redirect_uri: redirectUri,
    exp: Date.now() + 10 * 60_000,
  })));
  return `${payload}.${await tandaStateBackup(payload)}`;
}

interface StateDrive {
  sub: string;
  email: string;
  mode: string;
  redirectUri: string;
}

/**
 * Periksa state OAuth. `konsumsi=true` menghapus nonce (sekali pakai);
 * `false` hanya mengintip (callback panel menampilkan kode dulu, nonce baru
 * dikonsumsi saat kode ditempel ke terminal).
 */
async function bacaStateDrive(state: string, konsumsi: boolean): Promise<StateDrive> {
  const [payload, tanda] = state.split(".");
  if (!payload || !tanda) throw new GalatBackup(400, "State OAuth tidak valid.");
  const seharusnya = await tandaStateBackup(payload);
  if (!samaRahasiaSync(tanda, seharusnya)) {
    throw new GalatBackup(400, "State OAuth tidak valid.");
  }
  let isi: any;
  try {
    isi = JSON.parse(new TextDecoder().decode(
      base64KeBytes(payload.replace(/-/g, "+").replace(/_/g, "/")),
    ));
  } catch {
    throw new GalatBackup(400, "State OAuth tidak valid.");
  }
  if (!isi.nonce || Number(isi.exp) < Date.now()) {
    throw new GalatBackup(400, "State OAuth sudah kedaluwarsa; mulai lagi login Google Drive.");
  }
  await siapkanSkemaBackup();
  const baris = konsumsi
    ? await dbMedia(async (db) =>
      await db`DELETE FROM public.backup_oauth_state
                WHERE nonce = ${String(isi.nonce)} AND expires_at > now()
                RETURNING user_id`)
    : await dbMedia(async (db) =>
      await db`SELECT user_id FROM public.backup_oauth_state
                WHERE nonce = ${String(isi.nonce)} AND expires_at > now()`);
  if (!baris.length || String(baris[0].user_id) !== String(isi.sub)) {
    throw new GalatBackup(400, "State OAuth sudah dipakai atau tidak dikenal.");
  }
  return {
    sub: String(isi.sub),
    email: String(isi.email ?? ""),
    mode: String(isi.mode ?? ""),
    redirectUri: String(isi.redirect_uri ?? ""),
  };
}

async function konsumsiStateDrive(state: string): Promise<StateDrive> {
  return await bacaStateDrive(state, true);
}

interface TokenDriveTersimpan {
  refreshToken: string;
  email: string;
  folderId: string;
  connectedBy: string;
  updatedAt: string;
}

async function bacaTokenDrive(): Promise<TokenDriveTersimpan | null> {
  await siapkanSkemaBackup();
  const [baris] = await dbMedia(async (db) =>
    await db`SELECT refresh_token_enc, email, folder_id, connected_by, updated_at
               FROM public.backup_drive_token WHERE id = 1 LIMIT 1`);
  if (!baris) return null;
  return {
    refreshToken: await dekripsiRahasia(String(baris.refresh_token_enc)),
    email: String(baris.email ?? ""),
    folderId: String(baris.folder_id ?? ""),
    connectedBy: String(baris.connected_by ?? ""),
    updatedAt: String(nilaiJsonBackup(baris.updated_at) ?? ""),
  };
}

let cacheAksesDrive: { token: string; sampai: number } | null = null;
async function aksesTokenDrive(): Promise<string> {
  wajibDriveSiap();
  if (cacheAksesDrive && cacheAksesDrive.sampai > Date.now()) return cacheAksesDrive.token;
  const tersimpan = await bacaTokenDrive();
  if (!tersimpan) {
    throw new GalatBackup(409, "Google Drive belum terhubung. Hubungkan dulu dari panel Developer.");
  }
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    signal: AbortSignal.timeout(20_000),
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: DRIVE_CLIENT_ID,
      client_secret: DRIVE_CLIENT_SECRET,
      refresh_token: tersimpan.refreshToken,
      grant_type: "refresh_token",
    }),
  });
  const data: any = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) {
    throw new GalatBackup(
      502,
      "Gagal memperbarui akses Google Drive; hubungkan ulang Drive dari panel Developer.",
    );
  }
  cacheAksesDrive = {
    token: String(data.access_token),
    sampai: Date.now() + Math.max(60, Number(data.expires_in ?? 3600) - 120) * 1000,
  };
  return cacheAksesDrive.token;
}

async function driveApi(path: string, init: RequestInit = {}): Promise<any> {
  const token = await aksesTokenDrive();
  const res = await fetch(`https://www.googleapis.com/drive/v3/${path}`, {
    signal: AbortSignal.timeout(60_000),
    ...init,
    headers: {
      authorization: `Bearer ${token}`,
      ...((init.headers as Record<string, string>) ?? {}),
    },
  });
  const teks = await res.text();
  let data: any = {};
  try {
    data = teks ? JSON.parse(teks) : {};
  } catch { /* biarkan kosong */ }
  if (!res.ok) {
    throw new GalatBackup(
      502,
      `Google Drive menolak permintaan (HTTP ${res.status}): ` +
        String(data?.error?.message ?? teks).slice(0, 200),
    );
  }
  return data;
}

/** Folder `Kyora Backup` di Drive (dibuat sekali, id-nya disimpan). */
async function folderDrive(): Promise<string> {
  const tersimpan = await bacaTokenDrive();
  if (tersimpan?.folderId) return tersimpan.folderId;
  const q = encodeURIComponent(
    `name = '${DRIVE_FOLDER_NAMA}' and mimeType = 'application/vnd.google-apps.folder' and trashed = false`,
  );
  const daftar = await driveApi(`files?q=${q}&fields=files(id,name)&pageSize=5`);
  let id = String(daftar.files?.[0]?.id ?? "");
  if (!id) {
    const dibuat = await driveApi("files?fields=id,name", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        name: DRIVE_FOLDER_NAMA,
        mimeType: "application/vnd.google-apps.folder",
      }),
    });
    id = String(dibuat.id ?? "");
  }
  if (!id) throw new GalatBackup(502, "Folder Kyora Backup di Drive gagal dibuat.");
  await dbMedia(async (db) =>
    await db`UPDATE public.backup_drive_token SET folder_id = ${id} WHERE id = 1`);
  return id;
}

/**
 * Tukar authorization code Google jadi refresh token. Jalur aplikasi
 * (server auth code dari Login Google) tanpa `redirect_uri`; jalur consent
 * browser lama wajib mengirim redirect URI yang sama seperti saat /mulai.
 */
async function tukarCodeDrive(code: string, redirectUri = ""): Promise<string> {
  const body = new URLSearchParams({
    code,
    client_id: DRIVE_CLIENT_ID,
    client_secret: DRIVE_CLIENT_SECRET,
    grant_type: "authorization_code",
  });
  if (redirectUri) body.set("redirect_uri", redirectUri);
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    signal: AbortSignal.timeout(20_000),
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body,
  });
  const data: any = await res.json().catch(() => ({}));
  if (!res.ok || !data.refresh_token) {
    throw new GalatBackup(
      502,
      "Google tidak memberikan refresh token. Ulangi Login Google Drive dari " +
        "panel server atau aplikasi; bila tetap gagal, putuskan akses Kyora " +
        "di akun Google lalu ulangi.",
    );
  }
  return String(data.refresh_token);
}

/**
 * Simpan refresh token Drive TERENKRIPSI (satu baris, menggantikan koneksi
 * lama), lalu isi email akun Drive + siapkan folder `Kyora Backup`.
 * Kegagalan email/folder tidak membatalkan koneksi. Mengembalikan email Drive.
 */
async function simpanKoneksiDrive(
  refreshToken: string,
  olehEmail: string,
): Promise<string> {
  await siapkanSkemaBackup();
  const encToken = await enkripsiRahasia(refreshToken);
  await dbMedia(async (db) =>
    await db`
      INSERT INTO public.backup_drive_token (id, refresh_token_enc, email, folder_id, connected_by, updated_at)
      VALUES (1, ${encToken}, '', '', ${olehEmail}, now())
      ON CONFLICT (id) DO UPDATE SET
        refresh_token_enc = EXCLUDED.refresh_token_enc, email = '',
        folder_id = '', connected_by = EXCLUDED.connected_by, updated_at = now()`);
  cacheAksesDrive = null;
  let emailDrive = "";
  try {
    const tentang = await driveApi("about?fields=user(emailAddress,displayName)");
    emailDrive = String(tentang.user?.emailAddress ?? "");
    if (emailDrive) {
      await dbMedia(async (db) =>
        await db`UPDATE public.backup_drive_token SET email = ${emailDrive} WHERE id = 1`);
    }
    await folderDrive();
  } catch { /* status akan menampilkannya nanti */ }
  await catatBackup(
    "drive_hubung",
    olehEmail,
    emailDrive ? { drive_email: emailDrive } : {},
  );
  return emailDrive;
}

async function uploadBackupKeDrive(
  namaBerkas: string,
  gzip: Uint8Array,
): Promise<{ id: string; name: string; size: number; created_at: string }> {
  const folderId = await folderDrive();
  const token = await aksesTokenDrive();
  const batas = `kyora-${crypto.randomUUID()}`;
  const kepala = new TextEncoder().encode(
    `--${batas}\r\ncontent-type: application/json; charset=UTF-8\r\n\r\n` +
      JSON.stringify({ name: namaBerkas, parents: [folderId] }) +
      `\r\n--${batas}\r\ncontent-type: application/gzip\r\n\r\n`,
  );
  const ekor = new TextEncoder().encode(`\r\n--${batas}--`);
  const badan = new Uint8Array(kepala.length + gzip.length + ekor.length);
  badan.set(kepala, 0);
  badan.set(gzip, kepala.length);
  badan.set(ekor, kepala.length + gzip.length);
  const res = await fetch(
    "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id,name,size,createdTime",
    {
      method: "POST",
      signal: AbortSignal.timeout(180_000),
      headers: {
        authorization: `Bearer ${token}`,
        "content-type": `multipart/related; boundary=${batas}`,
      },
      body: badan as unknown as BodyInit,
    },
  );
  const data: any = await res.json().catch(() => ({}));
  if (!res.ok || !data.id) {
    throw new GalatBackup(
      502,
      `Upload ke Google Drive gagal (HTTP ${res.status}): ` +
        String(data?.error?.message ?? "").slice(0, 200),
    );
  }
  return {
    id: String(data.id),
    name: String(data.name ?? namaBerkas),
    size: Number(data.size ?? gzip.length),
    created_at: String(data.createdTime ?? ""),
  };
}

async function daftarBackupDrive(): Promise<any[]> {
  const folderId = await folderDrive();
  const q = encodeURIComponent(`'${folderId}' in parents and trashed = false`);
  const data = await driveApi(
    `files?q=${q}&orderBy=createdTime desc&pageSize=100` +
      "&fields=files(id,name,size,createdTime,mimeType,md5Checksum)",
  );
  // deno-lint-ignore no-explicit-any
  return (data.files ?? []).map((f: any) => ({
    id: String(f.id),
    name: String(f.name ?? ""),
    size: Number(f.size ?? 0),
    created_at: String(f.createdTime ?? ""),
    mime_type: String(f.mimeType ?? ""),
    md5: String(f.md5Checksum ?? ""),
  }));
}

/** Unduh satu berkas backup dari folder Kyora Backup (di luar folder itu ditolak). */
async function unduhBackupDrive(fileId: string): Promise<{ name: string; bytes: Uint8Array }> {
  if (!/^[A-Za-z0-9_-]{10,200}$/.test(fileId)) {
    throw new GalatBackup(400, "file_id Drive tidak valid.");
  }
  const folderId = await folderDrive();
  const meta = await driveApi(
    `files/${encodeURIComponent(fileId)}?fields=id,name,parents,size,mimeType`,
  );
  if (!Array.isArray(meta.parents) || !meta.parents.includes(folderId)) {
    throw new GalatBackup(403, "Berkas itu bukan backup di folder Kyora Backup.");
  }
  if (Number(meta.size ?? 0) > BACKUP_MAKS_RESTORE_BYTE) {
    throw new GalatBackup(413, "Berkas backup di Drive terlalu besar untuk di-restore.");
  }
  const token = await aksesTokenDrive();
  const res = await fetch(
    `https://www.googleapis.com/drive/v3/files/${encodeURIComponent(fileId)}?alt=media`,
    { signal: AbortSignal.timeout(180_000), headers: { authorization: `Bearer ${token}` } },
  );
  if (!res.ok) throw new GalatBackup(502, `Unduh dari Google Drive gagal (HTTP ${res.status}).`);
  const bytes = new Uint8Array(await res.arrayBuffer());
  if (bytes.length > BACKUP_MAKS_RESTORE_BYTE) {
    throw new GalatBackup(413, "Berkas backup di Drive terlalu besar untuk di-restore.");
  }
  return { name: String(meta.name ?? "kyora-backup.json.gz"), bytes };
}

/* ------------------------------------------------------------- rute backup ---- */

/** Baca JSON kecil (bukan badan restore) dengan batas ketat. */
async function bacaJsonKecil(req: Request): Promise<any> {
  const bytes = await bacaBodyBerbatas(req, 64 * 1024);
  if (bytes === null) throw new GalatBackup(413, "Isi permintaan terlalu besar.");
  if (!bytes.length) return {};
  try {
    return JSON.parse(new TextDecoder().decode(bytes));
  } catch {
    throw new GalatBackup(400, "JSON tidak valid.");
  }
}

function halamanCallbackDrive(judul: string, isi: string, status = 200): Response {
  const aman = (t: string) =>
    t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  return new Response(
    `<!doctype html><html lang="id"><head><meta charset="utf-8">` +
      `<meta name="viewport" content="width=device-width, initial-scale=1">` +
      `<title>${aman(judul)}</title></head>` +
      `<body style="font-family:sans-serif;padding:24px;line-height:1.5">` +
      `<h2>${aman(judul)}</h2>` +
      `<p style="white-space:pre-wrap;word-break:break-all">${aman(isi)}</p></body></html>`,
    { status, headers: { "content-type": "text/html; charset=utf-8", ...HEADER_AMAN } },
  );
}

/**
 * Rute `/backup/*`. Mengembalikan `null` bila bukan rute backup.
 *
 * Kontrak untuk aplikasi (semua kecuali callback wajib header sesi/ID token +
 * `x-kyora-token` seperti rute lain; balasan JSON berbentuk `{data}` / `{error}`):
 *   GET  /backup/info                 (Developer/Admin) isi & pengecualian backup
 *   POST /backup/buat                 (Developer/Admin) -> berkas .json.gz (biner)
 *   POST /backup/restore              (Developer) badan gzip/JSON backup,
 *                                     header `x-kyora-konfirmasi: RESTORE`
 *   GET  /backup/drive/status         (Developer) konfigurasi + koneksi Drive
 *   POST /backup/drive/hubung         (Developer) {code} server auth code dari
 *                                     Login Google di aplikasi -> status terhubung
 *   POST /backup/drive/mulai          (Developer) -> {url} consent browser lama
 *                                     (cadangan; butuh redirect URI di server)
 *   POST /backup/drive/panel/mulai    (panel server) -> {url,state,redirect_uri}
 *                                     URL login Google untuk dibuka di HP/browser
 *   POST /backup/drive/panel/selesai  (panel server) {tempelan,state} kode/URL
 *                                     callback yang ditempel ke terminal
 *   GET  /backup/drive/callback       (publik, dijaga state OAuth) halaman HTML
 *   POST /backup/drive/putuskan       (Developer) cabut + hapus token Drive
 *   POST /backup/drive/upload         (Developer) buat backup lalu upload ke Drive
 *   GET  /backup/drive/daftar         (Developer) daftar berkas di folder Drive
 *   POST /backup/drive/unduh          (Developer) {file_id} -> berkas .json.gz
 *   POST /backup/drive/restore        (Developer) {file_id, konfirmasi:"RESTORE"}
 * Alias panel aplikasi: GET /admin/backup/status,
 *   POST /admin/backup/drive/hubung {code}, GET /admin/backup/drive/login (browser
 *   lama), POST /admin/backup/drive/putus, POST /admin/backup/buat (buat + upload bila Drive
 *   terhubung -> {nama,ukuran,waktu,terupload_drive}), GET /admin/backup/drive/daftar
 *   (-> {items:[{id,nama,ukuran,waktu}]}), POST /admin/backup/drive/restore {id}
 *   (konfirmasi dialog di klien).
 */
async function tanganiRuteBackup(
  req: Request,
  path: string,
  method: string,
  q: URLSearchParams,
): Promise<Response | null> {
  // Alias kompatibilitas panel aplikasi (`/admin/backup/*`, bentuk balasan lama).
  const aliasAdmin = path === "/admin/backup" || path.startsWith("/admin/backup/");
  if (aliasAdmin) {
    const peta: Record<string, string> = {
      "/admin/backup/status": "/backup/drive/status",
      "/admin/backup/drive/hubung": "/backup/drive/hubung",
      "/admin/backup/drive/login": "/backup/drive/mulai",
      "/admin/backup/drive/putus": "/backup/drive/putuskan",
      "/admin/backup/drive/daftar": "/backup/drive/daftar",
      "/admin/backup/drive/restore": "/backup/drive/restore",
    };
    if (path !== "/admin/backup/buat" && !peta[path]) return fail(404, "Rute backup tidak dikenal.");
    if (peta[path]) path = peta[path];
  }
  if (!aliasAdmin && path !== "/backup" && !path.startsWith("/backup/")) return null;
  try {
    // Callback OAuth datang dari browser Google: tanpa header aplikasi. Keamanannya
    // state bertanda tangan + nonce sekali pakai yang dibuat Developer saat /mulai.
    if (path === "/backup/drive/callback" && method === "GET") {
      wajibDriveSiap();
      const galatGoogle = q.get("error") ?? "";
      if (galatGoogle) {
        return halamanCallbackDrive(
          "Google Drive tidak terhubung",
          `Google menolak/membatalkan izin (${galatGoogle}). ` +
            "Ulangi Login Google Drive dari panel server atau aplikasi Kyora.",
          400,
        );
      }
      const code = q.get("code") ?? "";
      const state = q.get("state") ?? "";
      if (!code || !state) {
        return halamanCallbackDrive("Google Drive tidak terhubung", "Kode/state OAuth kosong.", 400);
      }
      // Login dari panel server: kode ditampilkan untuk disalin ke terminal;
      // nonce state belum dikonsumsi sampai kode ditempel di panel.
      const intip = await bacaStateDrive(state, false);
      if (intip.mode === "panel") {
        return halamanCallbackDrive(
          "Salin kode ini ke terminal",
          `Kode login Google Drive:\n\n${code}\n\n` +
            "Tempel kode di atas pada menu Backup panel server " +
            "(atau salin URL lengkap halaman ini dari address bar, sama saja). " +
            "Kode berlaku 10 menit dan hanya bisa dipakai sekali.",
        );
      }
      if (!DRIVE_REDIRECT_URI && !intip.redirectUri) {
        return halamanCallbackDrive(
          "Google Drive tidak terhubung",
          "Login Google Drive dari menu Backup panel server, atau dari aplikasi Kyora.",
          409,
        );
      }
      const siapa = await konsumsiStateDrive(state);
      // Pastikan yang memulai memang masih Developer saat callback tiba.
      if (!(await bolehPanel({ sub: siapa.sub, email: siapa.email, name: "", avatar: "" }))) {
        return halamanCallbackDrive(
          "Google Drive tidak terhubung",
          "Akun yang memulai koneksi bukan Developer.",
          403,
        );
      }
      const refreshToken = await tukarCodeDrive(
        code,
        siapa.redirectUri || DRIVE_REDIRECT_URI,
      );
      await simpanKoneksiDrive(refreshToken, siapa.email);
      return halamanCallbackDrive(
        "Google Drive terhubung",
        "Backup Kyora sekarang bisa di-upload ke folder Kyora Backup. " +
          "Kembali ke aplikasi Kyora atau panel server.",
      );
    }

    const who = await identify(req);
    if (!who) return fail(401, "Login Google diperlukan");
    const developer = await bolehPanel(who);
    const admin = developer || (await bolehPanelAdmin(who));
    const wajibAdmin = () => {
      if (!admin) throw new GalatBackup(403, "Hanya Developer/Admin yang boleh memakai backup.");
    };
    const wajibDeveloper = () => {
      if (!developer) throw new GalatBackup(403, "Hanya Developer yang boleh memakai fitur ini.");
    };

    if (path === "/backup/info" && method === "GET") {
      wajibAdmin();
      const kurang = driveBelumLengkap();
      let terhubung = false;
      let emailDrive = "";
      if (!kurang.length) {
        const tersimpan = await bacaTokenDrive().catch(() => null);
        terhubung = !!tersimpan;
        emailDrive = tersimpan?.email ?? "";
      }
      return ok({
        tabel: TABEL_BACKUP.map((d) => d.nama),
        media_jenis: MEDIA_BACKUP_JENIS,
        pengecualian: BACKUP_PENGECUALIAN,
        maks_media_byte: BACKUP_MAKS_MEDIA_BYTE,
        maks_restore_byte: BACKUP_MAKS_RESTORE_BYTE,
        drive: {
          terkonfigurasi: kurang.length === 0,
          env_kurang: kurang,
          terhubung,
          email: emailDrive,
          folder: DRIVE_FOLDER_NAMA,
        },
      });
    }

    if (aliasAdmin && path === "/admin/backup/buat" && method === "POST") {
      wajibAdmin();
      await bacaJsonKecil(req).catch(() => ({}));
      const hasil = await buatBackup(who);
      let terupload = false;
      let berkas: unknown = null;
      if (!driveBelumLengkap().length && await bacaTokenDrive().catch(() => null)) {
        berkas = await uploadBackupKeDrive(hasil.namaBerkas, hasil.gzip);
        terupload = true;
      }
      await catatBackup("buat", who.email, { ...hasil.ringkasan, terupload_drive: terupload });
      return ok({
        nama: hasil.namaBerkas,
        ukuran: hasil.gzip.length,
        waktu: String(hasil.ringkasan.dibuat_at ?? ""),
        terupload_drive: terupload,
        berkas,
        ringkasan: hasil.ringkasan,
      });
    }

    if (path === "/backup/buat" && method === "POST") {
      wajibAdmin();
      await bacaJsonKecil(req).catch(() => ({}));
      const hasil = await buatBackup(who);
      await catatBackup("buat", who.email, hasil.ringkasan);
      return new Response(hasil.gzip as unknown as BodyInit, {
        status: 200,
        headers: {
          "content-type": "application/gzip",
          "content-disposition": `attachment; filename="${hasil.namaBerkas}"`,
          "x-kyora-backup-nama": hasil.namaBerkas,
          ...HEADER_AMAN,
        },
      });
    }

    if (path === "/backup/restore" && method === "POST") {
      wajibDeveloper();
      const bytes = await bacaBodyBerbatas(req, BACKUP_MAKS_RESTORE_BYTE);
      if (bytes === null) throw new GalatBackup(413, "Berkas backup terlalu besar.");
      if (!bytes.length) throw new GalatBackup(400, "Berkas backup kosong.");
      const { objek, konfirmasi } = await uraiBadanRestore(bytes);
      const sah = konfirmasi === "RESTORE" ||
        (req.headers.get("x-kyora-konfirmasi") ?? "") === "RESTORE" ||
        (q.get("konfirmasi") ?? "") === "RESTORE";
      if (!sah) {
        throw new GalatBackup(
          400,
          'Restore butuh konfirmasi: kirim header x-kyora-konfirmasi: RESTORE.',
        );
      }
      return ok(await restoreBackup(objek, who));
    }

    if (path === "/backup/drive/status" && method === "GET") {
      if (aliasAdmin) wajibAdmin();
      else wajibDeveloper();
      const kurang = driveBelumLengkap();
      if (kurang.length) {
        return ok({
          terkonfigurasi: false,
          konfigurasi_siap: false,
          env_kurang: kurang,
          terhubung: false,
          drive_terhubung: false,
          email: "",
          drive_email: "",
          folder: DRIVE_FOLDER_NAMA,
          redirect_uri_panel: redirectDrivePanel(),
          login_panel_tersedia: !!redirectDrivePanel(),
          pesan: `Google Drive belum dikonfigurasi di server. Isi env: ${kurang.join(", ")} lalu restart backend.`,
        });
      }
      const tersimpan = await bacaTokenDrive();
      return ok({
        terkonfigurasi: true,
        konfigurasi_siap: true,
        env_kurang: [],
        terhubung: !!tersimpan,
        drive_terhubung: !!tersimpan,
        email: tersimpan?.email ?? "",
        drive_email: tersimpan?.email ?? "",
        folder: DRIVE_FOLDER_NAMA,
        folder_id: tersimpan?.folderId ?? "",
        terhubung_oleh: tersimpan?.connectedBy ?? "",
        terhubung_pada: tersimpan?.updatedAt ?? "",
        redirect_uri_panel: redirectDrivePanel(),
        login_panel_tersedia: !!redirectDrivePanel(),
      });
    }

    if (path === "/backup/drive/hubung" && method === "POST") {
      wajibDeveloper();
      wajibDriveSiap();
      const payload = await bacaJsonKecil(req);
      const code = String(payload?.code ?? "").trim();
      if (!code) {
        throw new GalatBackup(
          400,
          "Kode login Google kosong. Ulangi Login Google Drive lalu coba lagi.",
        );
      }
      // Server auth code dari aplikasi ditukar tanpa redirect_uri.
      const refreshToken = await tukarCodeDrive(code);
      const emailDrive = await simpanKoneksiDrive(refreshToken, who.email);
      return ok({
        ok: true,
        terkonfigurasi: true,
        konfigurasi_siap: true,
        terhubung: true,
        drive_terhubung: true,
        email: emailDrive,
        drive_email: emailDrive,
        folder: DRIVE_FOLDER_NAMA,
      });
    }

    if (path === "/backup/drive/panel/mulai" && method === "POST") {
      if (!dariPanel(req)) {
        throw new GalatBackup(403, "Login Drive dari terminal hanya lewat panel server.");
      }
      wajibDeveloper();
      wajibDriveSiap();
      const redirectUri = redirectDrivePanel();
      if (!redirectUri) {
        throw new GalatBackup(
          409,
          "Alamat publik server belum HTTPS, jadi login Drive dari panel belum bisa. " +
            "Isi KYORA_GOOGLE_DRIVE_REDIRECT_URI di .env dengan " +
            "https://<domain>/functions/v1/kyora/backup/drive/callback, daftarkan URI " +
            "persis itu di Google Cloud Console (Authorized redirect URIs OAuth client " +
            "Web), restart backend, lalu ulangi. Atau login Google dari aplikasi Kyora.",
        );
      }
      await bacaJsonKecil(req).catch(() => ({}));
      const state = await buatStateDrive(who, "panel", redirectUri);
      const url = "https://accounts.google.com/o/oauth2/v2/auth?" + new URLSearchParams({
        client_id: DRIVE_CLIENT_ID,
        redirect_uri: redirectUri,
        response_type: "code",
        scope: DRIVE_SCOPE,
        access_type: "offline",
        prompt: "consent",
        state,
      }).toString();
      return ok({ url, state, redirect_uri: redirectUri, kedaluwarsa_dalam_detik: 600 });
    }

    if (path === "/backup/drive/panel/selesai" && method === "POST") {
      if (!dariPanel(req)) {
        throw new GalatBackup(403, "Login Drive dari terminal hanya lewat panel server.");
      }
      wajibDeveloper();
      wajibDriveSiap();
      const payload = await bacaJsonKecil(req);
      const tempelan = String(payload?.tempelan ?? payload?.code ?? "").trim()
        .replace(/^["']|["']$/g, "");
      let code = "";
      let stateTempel = "";
      if (/(^|[?&#])code=/.test(tempelan) || /(^|[?&#])error=/.test(tempelan)) {
        const query = tempelan.includes("?")
          ? tempelan.slice(tempelan.indexOf("?") + 1)
          : tempelan.replace(/^#/, "");
        const params = new URLSearchParams(query.split("#")[0]);
        const galatGoogle = params.get("error") ?? "";
        if (galatGoogle) {
          throw new GalatBackup(
            400,
            `Google menolak/membatalkan izin (${galatGoogle}). Ulangi Login Google Drive.`,
          );
        }
        code = (params.get("code") ?? "").trim();
        stateTempel = (params.get("state") ?? "").trim();
      } else {
        code = tempelan.replace(/\s+/g, "");
      }
      const state = stateTempel || String(payload?.state ?? "").trim();
      if (!code || !state) {
        throw new GalatBackup(
          400,
          "Tempelan kosong/tidak terbaca. Tempel kode dari halaman callback, " +
            "atau URL lengkapnya, lalu coba lagi.",
        );
      }
      const siapa = await konsumsiStateDrive(state);
      if (siapa.mode !== "panel") {
        throw new GalatBackup(
          400,
          "Kode ini bukan dari login panel server. Mulai lagi dari menu " +
            "Backup -> Login Google Drive di panel.",
        );
      }
      if (siapa.sub !== who.sub ||
        !(await bolehPanel({ sub: siapa.sub, email: siapa.email, name: "", avatar: "" }))) {
        throw new GalatBackup(403, "Akun yang memulai koneksi bukan Developer panel ini.");
      }
      const refreshToken = await tukarCodeDrive(
        code,
        siapa.redirectUri || redirectDrivePanel(),
      );
      const emailDrive = await simpanKoneksiDrive(refreshToken, who.email);
      return ok({
        ok: true,
        terkonfigurasi: true,
        konfigurasi_siap: true,
        terhubung: true,
        drive_terhubung: true,
        email: emailDrive,
        drive_email: emailDrive,
        folder: DRIVE_FOLDER_NAMA,
      });
    }

    if (path === "/backup/drive/mulai" && (method === "POST" || (aliasAdmin && method === "GET"))) {
      wajibDeveloper();
      wajibDriveSiap();
      if (!DRIVE_REDIRECT_URI) {
        throw new GalatBackup(
          409,
          "Login Google Drive dari menu Backup panel server, atau dari aplikasi Kyora.",
        );
      }
      await bacaJsonKecil(req).catch(() => ({}));
      const state = await buatStateDrive(who);
      const url = "https://accounts.google.com/o/oauth2/v2/auth?" + new URLSearchParams({
        client_id: DRIVE_CLIENT_ID,
        redirect_uri: DRIVE_REDIRECT_URI,
        response_type: "code",
        scope: DRIVE_SCOPE,
        access_type: "offline",
        prompt: "consent",
        state,
      }).toString();
      return ok({ url, kedaluwarsa_dalam_detik: 600 });
    }

    if (path === "/backup/drive/putuskan" && method === "POST") {
      wajibDeveloper();
      wajibDriveSiap();
      await bacaJsonKecil(req).catch(() => ({}));
      const tersimpan = await bacaTokenDrive();
      if (tersimpan) {
        await fetch("https://oauth2.googleapis.com/revoke", {
          method: "POST",
          signal: AbortSignal.timeout(20_000),
          headers: { "content-type": "application/x-www-form-urlencoded" },
          body: new URLSearchParams({ token: tersimpan.refreshToken }),
        }).catch(() => null);
      }
      await siapkanSkemaBackup();
      await dbMedia(async (db) =>
        await db`DELETE FROM public.backup_drive_token WHERE id = 1`);
      cacheAksesDrive = null;
      await catatBackup("drive_putus", who.email, {});
      return ok({ ok: true, terhubung: false });
    }

    if (path === "/backup/drive/upload" && method === "POST") {
      wajibDeveloper();
      wajibDriveSiap();
      await bacaJsonKecil(req).catch(() => ({}));
      const hasil = await buatBackup(who);
      const berkas = await uploadBackupKeDrive(hasil.namaBerkas, hasil.gzip);
      await catatBackup("drive_upload", who.email, { berkas, ...hasil.ringkasan });
      return ok({ ok: true, berkas, ringkasan: hasil.ringkasan });
    }

    if (path === "/backup/drive/daftar" && method === "GET") {
      wajibDeveloper();
      wajibDriveSiap();
      const berkas = await daftarBackupDrive();
      return ok({
        folder: DRIVE_FOLDER_NAMA,
        berkas,
        // Bentuk alias panel aplikasi.
        items: berkas.map((f) => ({
          id: f.id,
          nama: f.name,
          ukuran: f.size,
          waktu: f.created_at,
        })),
      });
    }

    if (path === "/backup/drive/unduh" && method === "POST") {
      wajibDeveloper();
      wajibDriveSiap();
      const payload = await bacaJsonKecil(req);
      const { name, bytes } = await unduhBackupDrive(String(payload.file_id ?? ""));
      await catatBackup("drive_unduh", who.email, { nama: name, ukuran: bytes.length });
      return new Response(bytes as unknown as BodyInit, {
        status: 200,
        headers: {
          "content-type": "application/gzip",
          "content-disposition": `attachment; filename="${name.replace(/"/g, "")}"`,
          "x-kyora-backup-nama": name,
          ...HEADER_AMAN,
        },
      });
    }

    if (path === "/backup/drive/restore" && method === "POST") {
      wajibDeveloper();
      wajibDriveSiap();
      const payload = await bacaJsonKecil(req);
      // Alias panel aplikasi sudah mengonfirmasi lewat dialog di klien.
      if (!aliasAdmin && String(payload.konfirmasi ?? "") !== "RESTORE") {
        throw new GalatBackup(400, 'Restore butuh konfirmasi: kirim {"konfirmasi":"RESTORE"}.');
      }
      const { name, bytes } = await unduhBackupDrive(
        String(payload.file_id ?? payload.id ?? ""),
      );
      const { objek } = await uraiBadanRestore(bytes);
      const hasil = await restoreBackup(objek, who);
      await catatBackup("drive_restore", who.email, { nama: name });
      return ok({ ...hasil, berkas: name });
    }

    return fail(404, "Rute backup tidak dikenal.");
  } catch (e) {
    if (e instanceof GalatBackup) {
      if (path === "/backup/drive/callback") {
        return halamanCallbackDrive("Google Drive tidak terhubung", e.message, e.status);
      }
      return fail(e.status, e.message);
    }
    console.error("[kyora] backup gagal:", method, path, (e as Error).message);
    if (path === "/backup/drive/callback") {
      return halamanCallbackDrive(
        "Google Drive tidak terhubung",
        "Terjadi kesalahan di server. Coba lagi dari panel server atau aplikasi Kyora.",
        500,
      );
    }
    return fail(500, pesanGalatRamah(e));
  }
}


Deno.serve({ port: PORT }, async (req: Request, info?: Deno.ServeHandlerInfo): Promise<Response> => {
  const url = new URL(req.url);

  // Rapikan path supaya sama seperti backend Node, sehingga aplikasi tidak perlu tahu bedanya.
  //
  // Bentuk path berbeda-beda tergantung runtime:
  //   • di Postgres, `/functions/v1` SUDAH dibuang sebelum fungsi dipanggil → `/kyora/health`
  //   • saat dijalankan lokal (Deno polos / di belakang proksi) → `/functions/v1/kyora/health`
  // Keduanya harus menghasilkan `/health`.
  const path = (() => {
    let p = url.pathname.replace(/^\/functions\/v1/, "");
    const slug = `/${FUNCTION_SLUG}`;
    if (p === slug) return "/";
    if (p.startsWith(`${slug}/`)) p = p.slice(slug.length);
    return p.replace(/\/+$/, "") || "/";
  })();
  const method = req.method.toUpperCase();
  const q = url.searchParams;

  // `/push/scan` dikecualikan: itu dipanggil penjadwal server, bukan aplikasi, dan sudah
  // dilindungi kunci rahasianya sendiri (`x-kyora-cron`).
  // `/img` dan `GET /media/<id>` juga dikecualikan: gambar dipanggil langsung oleh pemuat gambar
  // di aplikasi (Coil), yang tidak mengirim header token apa pun. Tanpa pengecualian ini, avatar
  // selalu gagal tampil. Keamanan `/media` bertumpu pada id UUID acak, bukan header.
  // Pembatas laju per IP, dipasang SEBELUM pemeriksaan token supaya tebakan token pun terbatas.
  // Panel VPS (token panel sah) dan webhook/cron tidak dibatasi: itu lalu lintas server sendiri.
  if (!dariPanel(req) && path !== "/webhook/dana" && path !== "/webhook/midtrans" && path !== "/push/scan") {
    const ip = ipKlien(req, info);
    const mediaPublik = (method === "GET" || method === "HEAD") && (path === "/img" || path.startsWith("/media/"));
    // Rute login: ketat, karena memanggil Google dan membuat sesi.
    if (path === "/session" && method === "POST" && !bolehLaju(`login:${ip}`, 20, 60_000)) {
      return json({ error: "Terlalu banyak percobaan masuk. Coba lagi sebentar lagi." }, 429, { "retry-after": "60" });
    }
    // Gambar/media dimuat banyak sekaligus saat membuka daftar, jadi batasnya terpisah dan lebih longgar.
    // Suara game mengirim permintaan beruntun, jadi punya jatah sendiri.
    const suara = /^\/(game|kyroom)\/rooms\/[0-9a-f-]{36}\/suara$/.test(path);
    if (!bolehLaju(`${mediaPublik ? "media" : suara ? "suara" : "api"}:${ip}`, mediaPublik || suara ? 1500 : 600, 60_000)) {
      return json({ error: "Terlalu banyak permintaan. Coba lagi sebentar lagi." }, 429, { "retry-after": "60" });
    }
  }
  // Tebakan token API yang salah dibatasi lebih ketat lagi (10 salah per menit per IP).
  if (
    API_TOKEN && path !== "/push/scan" && path !== "/img" && path !== "/webhook/dana" && path !== "/webhook/midtrans" &&
    path !== "/backup/drive/callback" &&
    !((method === "GET" || method === "HEAD") && path.startsWith("/media/")) &&
    !samaRahasiaSync(req.headers.get("x-kyora-token") ?? "", API_TOKEN)
  ) {
    if (!bolehLaju(`tokensalah:${ipKlien(req, info)}`, 10, 60_000)) {
      return json({ error: "Terlalu banyak percobaan. Coba lagi sebentar lagi." }, 429, { "retry-after": "60" });
    }
    return fail(401, "Token tidak valid");
  }

  // ── Penegakan pemblokiran ─────────────────────────────────────────────────────────────────
  // Diperiksa terpusat di sini supaya semua rute ikut terlindungi, termasuk rute yang lebih lama
  // dan tidak menyentuh pemeriksaan identitas sendiri. Rute `/ban-status` dikecualikan karena
  // justru itulah yang dipakai aplikasi untuk menampilkan alasan pemblokiran.
  if (path !== "/ban-status") try {
    // Memakai `identify` supaya identitas dikenali dari jalur mana pun (ID token Google, atau
    // header pengujian saat KYORA_TEST_MODE menyala) — kalau hanya memeriksa token Google,
    // penegakan tidak bisa diuji dan luput saat pengujian.
    const siapa = await identify(req);
    if (siapa) {
      const ban = await activeBan(siapa);
      if (ban) {
        return json(
          {
            error: "Akun ini diblokir",
            banned: true,
            reason: ban.reason,
            until_ms: ban.until_ms,
            banned_by: ban.banned_by,
          },
          403,
        );
      }
    }
  } catch (err) {
    // Gangguan database saat memeriksa identitas/ban: balas JSON 503, jangan biarkan Deno
    // menjawab teks polos 500 yang membuat aplikasi salah membaca respons.
    console.error("[kyora] cek identitas/ban gagal:", method, path, (err as Error).message);
    return fail(503, "Server sedang sibuk. Coba lagi sebentar lagi.");
  }

  // deno-lint-ignore no-explicit-any
  const readBody = async (): Promise<any> => {
    // Tolak badan terlalu besar SEBELUM dibaca ke memori (mencegah kehabisan memori).
    const panjangHeader = Number(req.headers.get("content-length") ?? 0);
    if (Number.isFinite(panjangHeader) && panjangHeader > MAKS_BODY_JSON) {
      throw new Error("Isi permintaan terlalu besar");
    }
    let text = "";
    try {
      text = await req.text();
    } catch {
      throw new Error("JSON tidak valid");
    }
    // Header bisa dipalsukan atau tidak ada (chunked), jadi ukuran nyata dicek lagi.
    if (text.length > MAKS_BODY_JSON) throw new Error("Isi permintaan terlalu besar");
    try {
      return text ? JSON.parse(text) : {};
    } catch {
      throw new Error("JSON tidak valid");
    }
  };

  try {
    if (!KYORA_PUBLIC_URL || !SERVICE_KEY) {
      return fail(500, "KYORA_PUBLIC_URL / SERVICE_ROLE_KEY tidak tersedia");
    }
    // Paralel (bukan berurutan) supaya request pertama tidak menunggu 3 x 1,5 detik; kegagalan dicatat.
    await Promise.all([siapkanSkemaSync(), siapkanSkemaTeman(), siapkanSkemaPush()].map((p) =>
      p.catch((e) => console.error("[kyora] siapkan skema gagal:", (e as Error).message))
    ));
    // Latar belakang: memuat ribuan baris anggota clan tidak boleh menahan request pengguna.
    // Request pertama memakai peta lama (kosong); yang berikutnya sudah terisi.
    if (method === "GET") void segarkanTagClan();

    // Clan: modul sendiri di ./clan/. Mengembalikan null untuk rute yang bukan miliknya, jadi rute
    // lain di bawah tidak terpengaruh.
    const balasanClan = await tanganiRuteClan({
      req,
      path,
      method,
      q,
      deps: {
        ok: (d: unknown) => ok(absolutkanMediaClan(d)),
        fail,
        rows,
        rpcJson,
        identify: (r) => identify(r),
        readBody,
        push: async (uid, judul, isi, data) => { await pushKeUser(uid, judul, isi, { ...(data ?? {}) }); },
        kirimPushTag: (opsi) => kirimPushTag({
          ...opsi,
          pengirim: { ...opsi.pengirim, peran: opsi.pengirim.peran },
        }),
        petaBarisPengguna: async (sub: string) => {
          const r = await rows(`users?select=*&id=eq.${enc(sub)}&limit=1`);
          return r[0] ?? null;
        },
        proksikanGambar,
        normalisasiMediaUrl,
        normalisasiMediaDalamPesan,
        hapusMedia: async (urls: string[], jenis?: string[]) => {
          await hapusMediaAman(urls, jenis?.length ? { hanyaJenis: jenis } : {});
        },
        sapuMediaClan: async () => { await sapuMediaClanLuarJendela(); },
        adalahDevUtama: (u) => actorIsOwner(u),
        lengkapiSaldoDevUtama,
        cekMute: cekMutePengguna,
      },
    });
    if (balasanClan) return balasanClan;

    if (path.startsWith("/game")) await segarkanTagClan().catch(() => {});
    const balasanGame = await tanganiRuteGame({
      req,
      path,
      method,
      q,
      deps: {
        ok: (d: unknown) => ok(absolutkanMediaClan(d)),
        fail,
        rows,
        rpcJson,
        identify: (r) => identify(r),
        readBody,
        push: async (uid, judul, isi, data) => { await pushKeUser(uid, judul, isi, { ...(data ?? {}) }); },
        lencana: (id) => ({ clan_tag: tagClanDari(id), ...badgeClanDari(id) }),
        cekMute: cekMutePengguna,
      },
    });
    if (balasanGame) return balasanGame;

    const balasanKyroom = await tanganiRuteKyroom({
      req,
      path,
      method,
      q,
      deps: {
        ok: (d: unknown) => ok(absolutkanMediaClan(d)),
        fail,
        rows,
        rpcJson,
        identify: (r) => identify(r),
        readBody,
        cekMute: cekMutePengguna,
      },
    });
    if (balasanKyroom) return balasanKyroom;

    const balasanBackup = await tanganiRuteBackup(req, path, method, q);
    if (balasanBackup) return balasanBackup;


    /* ------------------------------------------------------------------ panel VPS ---- */
    /**
     * Panel VPS memeriksa apakah `KYORA_PANEL_TOKEN`-nya benar-benar diterima backend.
     *
     * Tanpa rute ini, panel hanya bisa menebak: rute panel yang lain bersifat mengubah data
     * (memberi Premium, mengirim push, mengunggah QRIS), jadi tidak boleh dipakai sebagai
     * uji coba. Rute ini tidak mengubah apa pun — hanya menjawab 200 bila token panel cocok.
     */
    if (path === "/panel/check" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      return ok({ ok: true, panel: true });
    }

    /* ------------------------------------------------------- panel: Clan ---- */
    /** Statistik keseluruhan clan untuk Panel VPS. */
    if (path === "/panel/clan/stats" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const res = await rpcJson("kyora_clan_admin_stats", {});
      if (!res || res.ok !== true) return fail(500, String(res?.error ?? "Gagal memuat statistik clan."));
      return ok(res);
    }

    /** Daftar + pencarian clan (semua status) untuk Panel VPS. */
    if (path === "/panel/clan/list" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const qc = (q.get("q") ?? "").trim();
      const status = (q.get("status") ?? "").trim();
      const limitRaw = Number(q.get("limit") ?? 50);
      const limit = Number.isInteger(limitRaw) ? Math.min(Math.max(limitRaw, 1), 100) : 50;
      let filter = "";
      if (status === "all") {
        // semua status, termasuk yang sudah dihapus
      } else if (status === "dead") {
        filter += `&status=in.(deleted,disbanded)`;
      } else if (status) {
        if (!["active", "suspended", "deleted", "disbanded"].includes(status)) return fail(400, "Status clan tidak valid.");
        filter += `&status=eq.${enc(status)}`;
      } else {
        // Bawaan: clan yang sudah dihapus/dibubarkan tidak ikut tampil di panel.
        filter += `&status=in.(active,suspended)`;
      }
      if (qc) {
        const aman = qc.replace(/[(),*]/g, "").slice(0, 60);
        if (aman) filter += `&or=(name.ilike.*${enc(aman)}*,tag.ilike.*${enc(aman)}*)`;
      }
      const clans = await rows(`clans?select=*${filter}&order=updated_at.desc,id.desc&limit=${limit}`);
      // deno-lint-ignore no-explicit-any
      const ids = (clans as any[]).map((c) => String(c.id));
      if (!ids.length) return ok({ items: [] });
      const inIds = ids.map(enc).join(",");
      const [members, wallets, progs] = await Promise.all([
        rows(`clan_members?select=clan_id&clan_id=in.(${inIds})&limit=10000`),
        rows(`clan_wallets?select=clan_id,balance,total_in,total_out&clan_id=in.(${inIds})&limit=${ids.length}`),
        rows(`clan_progression?select=clan_id,xp,level&clan_id=in.(${inIds})&limit=${ids.length}`),
      ]);
      const counts = new Map<string, number>();
      // deno-lint-ignore no-explicit-any
      for (const m of members as any[]) counts.set(String(m.clan_id), (counts.get(String(m.clan_id)) ?? 0) + 1);
      // deno-lint-ignore no-explicit-any
      const walletMap = new Map((wallets as any[]).map((w) => [String(w.clan_id), w]));
      // deno-lint-ignore no-explicit-any
      const progMap = new Map((progs as any[]).map((p) => [String(p.clan_id), p]));
      // deno-lint-ignore no-explicit-any
      const items = (clans as any[]).map((c) => {
        const w = walletMap.get(String(c.id));
        const p = progMap.get(String(c.id));
        return {
          id: String(c.id), name: String(c.name), tag: String(c.tag), status: String(c.status),
          membership_type: String(c.membership_type), join_policy: String(c.join_policy ?? "open"),
          min_level: Number(c.min_level ?? 1), max_members: Number(c.max_members ?? 30),
          member_count: counts.get(String(c.id)) ?? 0,
          level: Number(p?.level ?? 1), xp: Number(p?.xp ?? 0),
          wallet_balance: Number(w?.balance ?? 0),
          created_at: String(c.created_at), updated_at: String(c.updated_at),
          suspended_reason: String(c.suspended_reason ?? ""), deleted_reason: String(c.deleted_reason ?? ""),
        };
      });
      return ok({ items });
    }

    /** Detail clan + anggota untuk Panel VPS. */
    if (path === "/panel/clan/detail" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const id = String(q.get("id") ?? "").trim();
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) return fail(400, "ID clan tidak valid.");
      const [clanRows, prog, wallet, members, pity, inventory, gachaHist, gachaItems] = await Promise.all([
        rows(`clans?select=*&id=eq.${enc(id)}&limit=1`),
        rows(`clan_progression?select=*&clan_id=eq.${enc(id)}&limit=1`),
        rows(`clan_wallets?select=*&clan_id=eq.${enc(id)}&limit=1`),
        rows(`clan_members?select=user_id,role,joined_at&clan_id=eq.${enc(id)}&order=joined_at.asc&limit=200`),
        rows(`clan_gacha_pity?select=*&clan_id=eq.${enc(id)}&limit=1`),
        rows(`clan_gacha_inventory?select=item_id,acquired_at&clan_id=eq.${enc(id)}&limit=1000`),
        rows(`clan_gacha_history?select=id,item_id,item_name,rarity,is_duplicate,refund_kyrstal,created_at&clan_id=eq.${enc(id)}&order=created_at.desc&limit=20`),
        rows(`clan_gacha_items?select=id,name,kind,icon,color_hex&limit=1000`),
      ]);
      if (!clanRows.length) return fail(404, "Clan tidak ditemukan.");
      // deno-lint-ignore no-explicit-any
      const memberIds = (members as any[]).map((m) => String(m.user_id));
      const users = memberIds.length
        ? await rows(`users?select=id,name,email,username,avatar_url&id=in.(${memberIds.map(enc).join(",")})&limit=${memberIds.length}`)
        : [];
      // deno-lint-ignore no-explicit-any
      const userMap = new Map((users as any[]).map((u) => [String(u.id), u]));
      // deno-lint-ignore no-explicit-any
      const gachaItemMap = new Map((gachaItems as any[]).map((it) => [String(it.id), it]));
      // deno-lint-ignore no-explicit-any
      const gachaHistory = (gachaHist as any[]).map((h) => {
        const it = gachaItemMap.get(String(h.item_id));
        return {
          ...h,
          item_name: String(h.item_name || it?.name || h.item_id),
          kind: String(it?.kind ?? ""),
          icon: String(it?.icon ?? ""),
          color_hex: String(it?.color_hex ?? ""),
        };
      });
      return ok({
        clan: clanRows[0],
        progression: prog[0] ?? { xp: 0, level: 1 },
        wallet: wallet[0] ?? { balance: 0, total_in: 0, total_out: 0 },
        members: (members as any[]).map((m) => {
          const u = userMap.get(String(m.user_id));
          return {
            user_id: String(m.user_id), role: String(m.role), joined_at: String(m.joined_at),
            name: u ? String(u.name ?? "") : "", email: u ? String(u.email ?? "") : "",
            username: u?.username ? String(u.username) : null, avatar_url: u ? String(u.avatar_url ?? "") : "",
          };
        }),
        gacha_pity: pity[0] ?? { pulls_since_legendary: 0, pulls_since_mythic: 0, total_pulls: 0 },
        gacha_inventory_count: (inventory as any[]).length,
        gacha_history: gachaHistory,
      });
    }

    /** Katalog item gacha + statistik gacha (global atau satu clan). */
    if (path === "/panel/clan/gacha" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel vps");
      const clanId = String(q.get("clan_id") ?? "").trim();
      if (clanId && !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(clanId)) {
        return fail(400, "ID clan tidak valid.");
      }
      const filter = clanId ? `&clan_id=eq.${enc(clanId)}` : "";
      const [catalog, pity, inventory, history] = await Promise.all([
        rows(`clan_gacha_items?select=*&order=rarity.asc,kind.asc,name.asc&limit=1000`),
        rows(`clan_gacha_pity?select=*${filter}&limit=10000`),
        rows(`clan_gacha_inventory?select=item_id${filter}&limit=10000`),
        rows(`clan_gacha_history?select=item_id,item_name,rarity,is_duplicate,refund_kyrstal,created_at${filter}&order=created_at.desc&limit=100`),
      ]);
      // deno-lint-ignore no-explicit-any
      const itemMap = new Map((catalog as any[]).map((it) => [String(it.id), it]));
      const rarityCounts: Record<string, number> = { C: 0, R: 0, E: 0, L: 0, M: 0 };
      let refundTotal = 0;
      let dupTotal = 0;
      // deno-lint-ignore no-explicit-any
      for (const h of history as any[]) {
        const r = String(h.rarity ?? "C");
        rarityCounts[r] = (rarityCounts[r] ?? 0) + 1;
        refundTotal += Number(h.refund_kyrstal ?? 0);
        if (h.is_duplicate) dupTotal += 1;
      }
      // deno-lint-ignore no-explicit-any
      const totalPulls = (pity as any[]).reduce((n, p) => n + Number(p.total_pulls ?? 0), 0);
      return ok({
        // deno-lint-ignore no-explicit-any
        items: (catalog as any[]).map((it) => ({
          ...it,
          weight: Number(it.weight ?? 1),
          icon: String(it.icon ?? (it.kind === "warna" ? "warna" : "perisai")),
        })),
        stats: {
          total_pulls: totalPulls,
          pity_rows: (pity as any[]).length,
          inventory_count: (inventory as any[]).length,
          active_items: (catalog as any[]).filter((it) => it.is_active !== false).length,
          recent_pulls: (history as any[]).length,
          recent_rarity: rarityCounts,
          recent_duplicates: dupTotal,
          recent_refund_kyrstal: refundTotal,
        },
        // deno-lint-ignore no-explicit-any
        recent: (history as any[]).map((h) => {
          const it = itemMap.get(String(h.item_id));
          return {
            ...h,
            item_name: String(h.item_name || it?.name || h.item_id),
            kind: String(it?.kind ?? ""),
            icon: String(it?.icon ?? ""),
          };
        }),
      });
    }

    /** Riwayat transaksi kas clan. */
    if (path === "/panel/clan/wallet" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const id = String(q.get("id") ?? "").trim();
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) return fail(400, "ID clan tidak valid.");
      const limitRaw = Number(q.get("limit") ?? 100);
      const limit = Number.isInteger(limitRaw) ? Math.min(Math.max(limitRaw, 1), 200) : 100;
      const [wallet, ledger] = await Promise.all([
        rows(`clan_wallets?select=*&clan_id=eq.${enc(id)}&limit=1`),
        rows(`clan_wallet_ledger?select=*&clan_id=eq.${enc(id)}&order=created_at.desc,id.desc&limit=${limit}`),
      ]);
      return ok({ wallet: wallet[0] ?? { balance: 0, total_in: 0, total_out: 0 }, items: ledger });
    }

    /** Riwayat aktivitas clan. */
    if (path === "/panel/clan/activity" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const id = String(q.get("id") ?? "").trim();
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) return fail(400, "ID clan tidak valid.");
      const limitRaw = Number(q.get("limit") ?? 100);
      const limit = Number.isInteger(limitRaw) ? Math.min(Math.max(limitRaw, 1), 200) : 100;
      const items = await rows(`clan_activity?select=*&clan_id=eq.${enc(id)}&order=created_at.desc,id.desc&limit=${limit}`);
      return ok({ items });
    }

    /** Pengaturan ekonomi & gacha global. */
    if (path === "/panel/clan/settings" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const rowsSetting = await rows(`clan_admin_settings?select=*&id=eq.1&limit=1`);
      return ok({ settings: rowsSetting[0] ?? {} });
    }

    /** Aksi admin clan: suspend/activate/delete (dengan alasan) atau ubah pengaturan. */
    if (path === "/panel/clan/action" && method === "POST") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const payload = await readBody();
      const action = String(payload.action ?? "").trim();
      const actor = String(payload.actor ?? "panel").trim().slice(0, 120) || "panel";
      if (action === "update_settings") {
        const res = await rpcJson("kyora_clan_admin_update_settings", {
          p_actor: actor,
          p_settings: payload.settings ?? {},
        });
        if (!res || res.ok !== true) return fail(Number(res?.status) || 400, String(res?.error ?? "Gagal menyimpan pengaturan clan."));
        return ok(res);
      }
      if (action === "purge_dead") {
        const res = await rpcJson("kyora_clan_purge_dead", { p_actor: actor });
        if (!res || res.ok !== true) return fail(Number(res?.status) || 400, String(res?.error ?? "Gagal membersihkan clan terhapus."));
        return ok(res);
      }
      if (!["suspend", "activate", "delete", "purge"].includes(action)) return fail(400, "Aksi admin clan tidak dikenal.");
      const id = String(payload.clan_id ?? "").trim();
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) return fail(400, "ID clan tidak valid.");
      const res = await rpcJson("kyora_clan_admin_action", {
        p_actor: actor,
        p_action: action,
        p_clan_id: id,
        p_reason: String(payload.reason ?? "").trim().slice(0, 500),
        p_payload: payload,
      });
      if (!res || res.ok !== true) return fail(Number(res?.status) || 400, String(res?.error ?? "Aksi admin clan gagal."));
      return ok(res);
    }

    /** Audit log tindakan administrator clan. */
    if (path === "/panel/clan/audit" && method === "GET") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const limitRaw = Number(q.get("limit") ?? 100);
      const limit = Number.isInteger(limitRaw) ? Math.min(Math.max(limitRaw, 1), 200) : 100;
      const items = await rows(`clan_admin_audit?select=*&order=created_at.desc,id.desc&limit=${limit}`);
      return ok({ items });
    }

    /** Beri Premium tanpa memotong saldo siapa pun: `user_id`, atau `semua: true`. */
    if (path === "/panel/premium" && method === "POST") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const payload = await readBody();
      const hari = Number(payload.days);
      if (!Number.isInteger(hari) || hari < 1 || hari > 3650) return fail(400, "Jumlah hari harus 1–3650");
      await siapkanSkemaPremium();
      const semua = payload.semua === true;
      const userId = String(payload.user_id ?? "").trim();
      if (!semua && !userId) return fail(400, "user_id wajib");
      // deno-lint-ignore no-explicit-any
      const daftar: any[] = semua
        ? await dbGift((tx) => tx`SELECT id::text AS id FROM public.users`)
        : [{ id: userId }];
      const batchPanel = crypto.randomUUID();
      await dbGift(async (tx) => {
        for (const u of daftar) {
          await tambahJamPremium(tx, String(u.id), hari * 24 * 60, {
            id: `panel:${batchPanel}:${u.id}`,
            sumber: "panel",
            hari,
          });
        }
      });
      return ok({ ok: true, jumlah: daftar.length, days: hari });
    }

    /** Notifikasi push ke semua perangkat. */
    if (path === "/panel/push" && method === "POST") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const payload = await readBody();
      const judul = String(payload.title ?? "").trim().slice(0, 80);
      const isi = String(payload.body ?? "").trim().slice(0, 240);
      if (!judul || !isi) return fail(400, "Judul dan isi wajib");
      await kirimKeSemua(judul, isi, { jenis: "panel" });
      return ok({ ok: true });
    }

    /**
     * Unggah **gambar QRIS statis** dari Panel VPS ke database (`media.kind = 'qris'`).
     *
     * Panel mengirim biner mentah (bukan JSON) supaya tidak ada base64 besar di baris perintah.
     * Payload teks QRIS tetap disimpan terpisah di `app_settings.premium_qris`; rute ini hanya
     * menyimpan gambarnya agar Panel tidak bergantung pada berkas di disk VPS.
     *
     * Balasan: `{ id, url, mime, ukuran, lebar, tinggi }` (bentuk sama dengan `POST /media`).
     */
    if (path === "/panel/qris" && method === "POST") {
      if (!dariPanel(req)) return fail(403, "Khusus panel VPS");
      const mime = String(req.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
      if (!MEDIA_MIME[mime]) {
        return fail(415, "Gambar QRIS harus image/jpeg, image/png, atau image/webp");
      }
      const batas = MEDIA_BATAS_BYTE.qris;
      const panjangHeader = Number(req.headers.get("content-length") ?? 0);
      if (Number.isFinite(panjangHeader) && panjangHeader > batas) {
        return fail(413, `Ukuran gambar QRIS melebihi batas ${(batas / 1024 / 1024).toFixed(0)} MB`);
      }
      const buf = new Uint8Array(await req.arrayBuffer());
      if (buf.length === 0) return fail(400, "Berkas kosong");
      if (buf.length > batas) {
        return fail(413, `Ukuran gambar QRIS melebihi batas ${(batas / 1024 / 1024).toFixed(0)} MB`);
      }
      const terdeteksi = mimeDariMagic(buf);
      if (!terdeteksi) return fail(400, "Berkas bukan gambar JPEG/PNG/WebP yang sah");
      if (terdeteksi !== mime) return fail(400, "Isi berkas tidak cocok dengan Content-Type");

      // Pemilik gambar QRIS = akun pemilik pertama yang ada di database. Tidak membuat akun
      // baru: kalau belum ada, Panel harus login sekali dulu.
      const pemilik = await dbMedia(async (db) => {
        for (const email of OWNER_EMAILS) {
          const r = await db`SELECT id::text AS id FROM public.users
                             WHERE lower(email) = ${email} LIMIT 1`;
          if (r.length) return String(r[0].id);
        }
        return "";
      });
      if (!pemilik) return fail(400, "Akun pemilik belum ada. Login ke aplikasi sekali dulu.");

      const { lebar, tinggi } = dimensiGambar(buf, mime);
      try {
        const { row } = await simpanMedia(pemilik, "qris", buf, mime, lebar, tinggi);
        return json(balasanMedia(row));
      } catch (err) {
        if (err instanceof GalatMedia) return fail(err.status, err.message);
        throw err;
      }
    }

    /* ------------------------------------------------------------------------ media ---- */
    /**
     * Unggah media ke **server Kyora sendiri** (`public.media`).
     *
     * Kontrak:
     *  • `POST /media` — badan **biner mentah** (bukan JSON, bukan multipart).
     *    Header `Content-Type: image/jpeg|image/png|image/webp|image/gif|video/mp4` dan
     *    `X-Jenis: avatar|background|bukti|qris|chat_global|chat_pb|chat_clan|stiker|clan|feedback|ikon|lain`.
     *    Wajib login (JWT/sesi yang sama dengan endpoint lain).
     *    Balasan: `{ id, url, mime, ukuran, lebar, tinggi }`.
     *
     * `GET /media/<id>[.<ext>]` sengaja **publik** (tanpa token) karena dipanggil langsung oleh
     * `<img>`, Coil, dan ExoPlayer. Mendukung `ETag` serta `Range` (206 Partial Content untuk MP4).
     */
    if (path === "/media" && method === "POST") {
      const who = await identify(req);
      if (!who) return fail(401, "Login Google diperlukan");

      const jenis = String(req.headers.get("x-jenis") ?? "lain").trim().toLowerCase() || "lain";
      if (!MEDIA_JENIS.has(jenis)) {
        return fail(400, `Jenis media "${jenis}" tidak dikenal.`);
      }
      // Content-Type hanya petunjuk awal: yang menentukan isi berkas (magic bytes) di bawah.
      // Header kosong/umum (application/octet-stream, image/*) tidak lagi menolak berkas sah.
      let mime = String(req.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
      const mimeBolehDitebak = !MEDIA_MIME[mime];
      const batas = MEDIA_BATAS_BYTE[jenis] ?? (10 * 1024 * 1024);
      const panjangHeader = Number(req.headers.get("content-length") ?? 0);
      if (Number.isFinite(panjangHeader) && panjangHeader > batas) {
        return fail(413, `Ukuran berkas melebihi batas ${(batas / 1024 / 1024).toFixed(0)} MB untuk ${jenis}`);
      }

      const buf = await bacaBodyBerbatas(req, batas);
      if (buf === null) {
        return fail(413, `Ukuran berkas melebihi batas ${(batas / 1024 / 1024).toFixed(0)} MB untuk ${jenis}`);
      }
      if (buf.length === 0) return fail(400, "Berkas kosong");
      // Magic bytes: header Content-Type tidak boleh dipercaya begitu saja.
      const terdeteksi = mimeDariMagic(buf);
      if (!terdeteksi) return fail(400, "Berkas bukan gambar JPEG/PNG/WebP/GIF atau video MP4 yang sah");
      // Penyesuaian pintar: isi berkas yang jadi acuan. Content-Type salah/umum cukup dikoreksi,
      // bukan menggagalkan unggahan (mis. GIF yang terkirim sebagai image/jpeg).
      if (terdeteksi !== mime) {
        if (!mimeBolehDitebak && !(mime.startsWith("image/") && terdeteksi.startsWith("image/"))) {
          return fail(400, "Isi berkas tidak cocok dengan Content-Type");
        }
        mime = terdeteksi;
      }

      const { lebar, tinggi } = dimensiGambar(buf, mime);

      // GIF chat bebas untuk semua user (tanpa gate Premium), tetapi unggahannya wajib
      // di bawah 5 MB dan durasinya maksimal 30 detik (keputusan owner).
      if (mime === "image/gif" && JENIS_GIF_CHAT.has(jenis)) {
        if (buf.length >= GIF_CHAT_MAKS_BYTE) {
          return fail(413, "GIF chat harus di bawah 5 MB");
        }
        const durasi = durasiGifMs(buf);
        if (durasi !== null && durasi > GIF_CHAT_MAKS_MS) {
          return fail(400, "Durasi GIF chat maksimal 30 detik");
        }
      }

      // Kuota foto harian (foto chat): maks FOTO_MAKS_HARIAN per akun per hari WIB, reset 00:00 WIB.
      // Slot diambil sebelum menyimpan dan dikembalikan bila penyimpanan gagal.
      const hitungKuotaFoto = JENIS_FOTO_CHAT.has(jenis) &&
        !OWNER_EMAILS.has(String(who.email ?? "").trim().toLowerCase());
      if (hitungKuotaFoto && !(await ambilKuotaFoto(who.sub))) {
        return fail(
          429,
          `Batas kirim foto hari ini sudah habis (maks ${FOTO_MAKS_HARIAN} foto per hari). Reset otomatis jam 00.00 WIB.`,
        );
      }
      try {
        const { row } = await simpanMedia(who.sub, jenis, buf, mime, lebar, tinggi);
        return json(balasanMedia(row));
      } catch (err) {
        if (hitungKuotaFoto) await kembalikanKuotaFoto(who.sub);
        if (err instanceof GalatMedia) return fail(err.status, err.message);
        throw err;
      }
    }

    /** Hapus banyak media draf/batal sekaligus — hanya milik pemanggil yang belum dirujuk aktif. */
    if (path === "/media/hapus" && method === "POST") {
      const who = await identify(req);
      if (!who) return fail(401, "Login Google diperlukan");
      const payload = await readBody();
      const daftarMentah: unknown[] = [
        ...(Array.isArray(payload.ids) ? payload.ids : []),
        ...(Array.isArray(payload.urls) ? payload.urls : []),
      ].slice(0, 25);
      const ids = daftarMentah
        .map((v) => ekstrakMediaId(String(v ?? "")))
        .filter((id): id is string => !!id);
      if (!ids.length) return ok({ ok: true, deleted: 0 });
      const kandidatKuota = await kandidatKembaliKuota(who.sub, ids);
      const deleted = await hapusMediaAman(ids, {
        hanyaPemilik: actorIsOwner(who) ? undefined : who.sub,
      });
      // Foto draf yang dibatalkan sebelum terkirim tidak menghabiskan kuota harian.
      await kembalikanKuotaUntukTerhapus(who.sub, kandidatKuota);
      return ok({ ok: true, deleted });
    }

    /** Sajikan biner media. Publik lewat id UUID acak; mendukung ETag + HTTP Range (untuk MP4). */
    if ((method === "GET" || method === "HEAD") && path.startsWith("/media/")) {
      const id = ekstrakMediaId(path.slice("/media/".length));
      if (!id) return fail(404, "Media tidak ditemukan");
      // Metadata dulu (tanpa biner): cukup untuk 304, HEAD, dan menghitung rentang.
      const found = await dbMedia(async (db) =>
        await db`SELECT mime, sha256, octet_length(data) AS total FROM public.media WHERE id = ${id} LIMIT 1`);
      const row = found[0];
      if (!row) return fail(404, "Media tidak ditemukan");

      const etag = `"${row.sha256}"`;
      const diminta = String(req.headers.get("if-none-match") ?? "");
      if (diminta && diminta.split(",").map((s) => s.trim()).includes(etag)) {
        return new Response(null, {
          status: 304,
          headers: { etag, "cache-control": "public, max-age=31536000, immutable" },
        });
      }
      const total = Number(row.total);
      const headerDasar: Record<string, string> = {
        "content-type": String(row.mime),
        "accept-ranges": "bytes",
        "cache-control": "public, max-age=31536000, immutable",
        etag,
        "x-content-type-options": "nosniff",
        "content-security-policy": "default-src 'none'; sandbox",
        "referrer-policy": "no-referrer",
      };

      const rangeHeader = req.headers.get("range");
      if (rangeHeader && rangeHeader.startsWith("bytes=")) {
        const bagian = rangeHeader.slice("bytes=".length).split(",")[0].trim();
        const [awalStr, akhirStr] = bagian.split("-");
        let start = awalStr ? Number(awalStr) : 0;
        let end = akhirStr ? Number(akhirStr) : total - 1;
        if (!awalStr && akhirStr) {
          const ekor = Number(akhirStr);
          start = Number.isFinite(ekor) ? Math.max(0, total - ekor) : 0;
          end = total - 1;
        }
        if (
          !Number.isInteger(start) || !Number.isInteger(end) ||
          start < 0 || start >= total || end < start
        ) {
          return new Response(null, {
            status: 416,
            headers: { "content-range": `bytes */${total}` },
          });
        }
        end = Math.min(end, total - 1);
        const panjang = end - start + 1;
        let potongan: Uint8Array | null = null;
        if (method !== "HEAD") {
          // Ambil hanya potongan yang diminta (bukan seluruh biner) langsung dari Postgres.
          const irisan = await dbMedia(async (db) =>
            await db`SELECT substring(data from ${start + 1}::int for ${panjang}::int) AS irisan
                       FROM public.media WHERE id = ${id} LIMIT 1`);
          potongan = (irisan[0]?.irisan as Uint8Array | undefined) ?? null;
          if (!potongan) return fail(404, "Media tidak ditemukan");
        }
        return new Response(potongan as unknown as BodyInit | null, {
          status: 206,
          headers: {
            ...headerDasar,
            "content-range": `bytes ${start}-${end}/${total}`,
            "content-length": String(panjang),
          },
        });
      }

      let data: Uint8Array | null = null;
      if (method !== "HEAD") {
        const penuh = await dbMedia(async (db) =>
          await db`SELECT data FROM public.media WHERE id = ${id} LIMIT 1`);
        data = (penuh[0]?.data as Uint8Array | undefined) ?? null;
        if (!data) return fail(404, "Media tidak ditemukan");
      }
      return new Response(data as unknown as BodyInit | null, {
        status: 200,
        headers: {
          ...headerDasar,
          "content-length": String(total),
        },
      });
    }

    /** Hapus media — hanya pemiliknya atau Developer Utama (aman: lewati bila masih dirujuk aktif). */
    if (method === "DELETE" && path.startsWith("/media/")) {
      const who = await identify(req);
      if (!who) return fail(401, "Login Google diperlukan");
      const id = ekstrakMediaId(path.slice("/media/".length));
      if (!id) return fail(404, "Media tidak ditemukan");
      const found = await dbMedia(async (db) =>
        await db`SELECT user_id, kind FROM public.media WHERE id = ${id} LIMIT 1`);
      const row = found[0];
      if (!row) return fail(404, "Media tidak ditemukan");
      const pemilikDev = actorIsOwner(who);
      if (String(row.user_id) !== who.sub && !pemilikDev) {
        return fail(403, "Hanya pemilik media atau Developer Utama yang boleh menghapus");
      }
      const paksa = pemilikDev && q.get("paksa") === "1";
      if (!paksa && (String(row.kind) === "qris" || await mediaMasihDirujuk(id))) {
        return ok({ ok: true, id, skipped: true });
      }
      const kandidatKuota = String(row.user_id) === who.sub ? await kandidatKembaliKuota(who.sub, [id]) : [];
      await dbMedia(async (db) => await db`DELETE FROM public.media WHERE id = ${id}`);
      await kembalikanKuotaUntukTerhapus(who.sub, kandidatKuota);
      return ok({ ok: true, id });
    }

    /* ------------------------------------------------------------------------ stiker ---- */
    /**
     * Koleksi stiker per akun, disimpan di server (`public.user_stiker`) supaya tidak hilang saat
     * cache/data aplikasi dibersihkan atau pindah perangkat. Maks [STIKER_MAKS_JUMLAH] per akun.
     *
     *  • `GET    /stiker`          → `{ stiker: [{ id, url }], jumlah, maks }` (terbaru dulu).
     *  • `POST   /stiker`          → badan `{ url }`; tambah ke koleksi (stiker buatan sendiri atau
     *                                 hasil "Simpan stiker" dari chat). Idempoten. 429 bila penuh.
     *  • `DELETE /stiker`          → badan `{ id }` atau `{ url }`; hapus dari koleksi.
     */
    if (path === "/stiker" && method === "GET") {
      const me = await identify(req);
      if (!me) return fail(401, "Login Google diperlukan");
      return ok(await daftarStikerAkun(me.sub));
    }

    if (path === "/stiker" && method === "POST") {
      const me = await identify(req);
      if (!me) return fail(401, "Login Google diperlukan");
      const payload = await readBody();
      try {
        return ok(await tambahStikerAkun(me.sub, String(payload.url ?? "")));
      } catch (err) {
        if (err instanceof GalatMedia) return fail(err.status, err.message);
        console.error("[kyora] simpan stiker gagal:", (err as Error)?.message ?? err);
        return fail(500, "Stiker gagal disimpan di server. Coba lagi sebentar.");
      }
    }

    if (path === "/stiker" && method === "DELETE") {
      const me = await identify(req);
      if (!me) return fail(401, "Login Google diperlukan");
      const payload = await readBody();
      return ok(await hapusStikerAkun(me.sub, payload.id, String(payload.url ?? "")));
    }

    /* ------------------------------------------------------------------------ upload ---- */
    /**
     * Jalur unggah warisan (`POST /upload`) — sekarang juga menyimpan langsung ke server sendiri
     * (`public.media`), tidak lagi meneruskan ke Imgur atau catbox.moe.
     */
    if (path === "/upload" && method === "POST") {
      const who = await identify(req);
      if (!who) return fail(401, "Login Google diperlukan");

      const jenisMentah = String(req.headers.get("x-jenis") ?? "lain").trim().toLowerCase();
      const jenis = MEDIA_JENIS.has(jenisMentah) ? jenisMentah : "lain";

      const payload = await readBody();
      const data = String(payload.data ?? "").replace(/^data:(?:image|video)\/[\w.+-]+;base64,/, "");
      if (!data) return fail(400, "Data gambar wajib");
      let bytes: Uint8Array;
      try {
        const biner = atob(data);
        bytes = new Uint8Array(biner.length);
        for (let i = 0; i < biner.length; i++) bytes[i] = biner.charCodeAt(i);
      } catch {
        return fail(400, "Data gambar tidak sah");
      }
      const batas = MEDIA_BATAS_BYTE[jenis] ?? (10 * 1024 * 1024);
      if (bytes.length === 0) return fail(400, "Berkas kosong");
      if (bytes.length > batas) {
        return fail(413, `Media terlalu besar (maks ${(batas / 1024 / 1024).toFixed(0)} MB)`);
      }

      // Jenis berkas ditentukan dari ISI (magic bytes), bukan dari nama berkas kiriman klien.
      const terdeteksi = mimeDariMagic(bytes);
      if (!terdeteksi) return fail(400, "Berkas bukan gambar JPEG/PNG/WebP/GIF atau video MP4 yang sah");

      const { lebar, tinggi } = dimensiGambar(bytes, terdeteksi);
      const hitungKuotaFoto = JENIS_FOTO_CHAT.has(jenis) &&
        !OWNER_EMAILS.has(String(who.email ?? "").trim().toLowerCase());
      if (hitungKuotaFoto && !(await ambilKuotaFoto(who.sub))) {
        return fail(
          429,
          `Batas kirim foto hari ini sudah habis (maks ${FOTO_MAKS_HARIAN} foto per hari). Reset otomatis jam 00.00 WIB.`,
        );
      }
      try {
        const { row } = await simpanMedia(who.sub, jenis, bytes, terdeteksi, lebar, tinggi);
        return ok({ url: urlMedia(row.id, row.mime), id: row.id });
      } catch (err) {
        if (hitungKuotaFoto) await kembalikanKuotaFoto(who.sub);
        if (err instanceof GalatMedia) return fail(err.status, err.message);
        throw err;
      }
    }

    /* ------------------------------------------------------------------------ health ---- */
    if (path === "/health") {
      await rows("users?select=id&limit=1");
      return ok({ ok: true, now: new Date().toISOString() });
    }

    /* ------------------------------------------------------------------------ profil ---- */
    /**
     * Identitas yang sedang masuk, menurut **server**.
     *
     * Aplikasi memakainya untuk menyamakan id-nya sendiri dengan `user_id` yang tersimpan pada
     * pesan. Tanpa ini, aplikasi hanya mengandalkan salinan di perangkat — dan kalau salinan itu
     * sudah tidak cocok lagi (mis. setelah akun Google ditautkan ulang sehingga `sub`-nya berubah),
     * pesan sendiri akan tampil di sisi lawan bicara. Itu bug "pesanku ada di kiri".
     */
    if (path === "/me" && method === "GET") {
      await Promise.all([
        sapuPremiumKedaluwarsa().catch(() => {}),
        segarkanTagClan().catch(() => {}),
      ]);
      const me = await identifyAndSave(req, {});
      if (!me) return fail(401, "Login Google diperlukan");
      const r = me.row ?? {};
      return ok({
        ...mapUser({
          ...r,
          id: me.id.sub,
          email: me.id.email,
          name: r.name || me.id.name || "Pengguna",
          avatar_url: r.avatar_url ?? me.id.avatar ?? "",
        }),
      });
    }

    // ---- Nama tag (@username) ------------------------------------------------------------
    // PUT /profile/handle  { handle }  → atur / ganti nama tag. Ganti: 1× per 7 hari.
    if (path === "/profile/handle" && method === "PUT") {
      const payload = await readBody();
      const me = await identifyAndSave(req, { sub: payload.sub, email: payload.email });
      if (!me) return fail(401, "Login Google diperlukan");
      await siapkanSkemaHandle().catch((e) => {
        console.error("[kyora] skema handle gagal:", (e as Error).message);
      });
      const mentah = String(payload.handle ?? "").trim().replace(/^@+/, "");
      if (!POLA_HANDLE_BARU.test(mentah)) {
        return fail(400, "Username 3–20 karakter: hanya huruf biasa (a–z) dan angka. Tanpa simbol, spasi, atau huruf bergaya.");
      }
      const baru = mentah.toLowerCase();
      const devUtama = OWNER_EMAILS.has(String(me.id.email ?? "").trim().toLowerCase());
      if (HANDLE_TERLARANG.has(baru) && !devUtama) {
        return fail(400, "Nama tag ini dicadangkan. Pilih yang lain.");
      }
      // deno-lint-ignore no-explicit-any
      const sekarang: any = (await rows(`users?select=handle,handle_changed_at&id=eq.${enc(me.id.sub)}&limit=1`))[0] ?? {};
      const lama = String(sekarang.handle ?? "").toLowerCase();
      if (lama === baru) return ok({ handle: baru, handle_change_available_at: ms(sekarang.handle_changed_at) + JEDA_GANTI_HANDLE_MS });
      // Pertama kali mengatur (lama kosong) bebas jeda; selanjutnya 7 hari.
      if (lama && !devUtama) {
        const sisa = sisaJedaHandle(sekarang.handle_changed_at);
        if (sisa > 0) {
          return fail(429, `Nama tag hanya bisa diganti 1× per 7 hari. Coba lagi dalam ${teksSisaHandle(sisa)}.`);
        }
      }
      const dipakai = await rows(`users?select=id&handle=eq.${enc(baru)}&id=neq.${enc(me.id.sub)}&limit=1`);
      if (dipakai.length) return fail(409, "Nama tag ini sudah dipakai orang lain. Coba yang lain.");
      const stempel = new Date().toISOString();
      try {
        await rows(`users?id=eq.${enc(me.id.sub)}`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify({ handle: baru, handle_changed_at: stempel }),
        });
      } catch (e) {
        // Dua orang mengambil nama yang sama bersamaan → indeks unik menolak yang kedua.
        if (/23505|duplicate|unique/i.test(String((e as Error).message))) {
          return fail(409, "Nama tag ini sudah dipakai orang lain. Coba yang lain.");
        }
        throw e;
      }
      return ok({ handle: baru, handle_change_available_at: devUtama ? 0 : ms(stempel) + JEDA_GANTI_HANDLE_MS });
    }

    // PUT /profile/bio  { bio }  → simpan bio (maks 160 karakter, kosong = hapus). Tanpa jeda.
    if (path === "/profile/bio" && method === "PUT") {
      const payload = await readBody();
      const me = await identifyAndSave(req, { sub: payload.sub, email: payload.email });
      if (!me) return fail(401, "Login Google diperlukan");
      await siapkanSkemaHandle().catch((e) => {
        console.error("[kyora] skema bio gagal:", (e as Error).message);
      });
      // Rapikan: hapus karakter kontrol, baris kosong berlebih, dan spasi di ujung.
      const bio = String(payload.bio ?? "")
        // deno-lint-ignore no-control-regex
        .replace(/[\u0000-\u0008\u000B-\u001F\u007F]/g, "")
        .replace(/\r\n/g, "\n")
        .replace(/\n{3,}/g, "\n\n")
        .trim();
      if (bio.length > MAKS_BIO) return fail(400, `Bio maksimal ${MAKS_BIO} karakter.`);
      if (bio && cariKataKasar(bio)) {
        return fail(400, "Bio memuat kata yang tidak boleh dipakai. Tolong tulis dengan cara lain.");
      }
      await rows(`users?id=eq.${enc(me.id.sub)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ bio }),
      });
      return ok({ bio });
    }

    // GET /handle/cari?q=ab[&clan=<id>] → saran @mention (hanya akun yang sudah mengatur handle).
    if (path === "/handle/cari" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const kata = String(q.get("q") ?? "").trim().replace(/^@+/, "").toLowerCase().replace(/[^a-z0-9_.]/g, "").slice(0, 20);
      // Saran hanya setelah minimal 1 huruf/angka diketik; "@" saja tidak menampilkan daftar.
      if (!kata) return ok([]);
      const clanId = String(q.get("clan") ?? "").trim();
      let batasId = "";
      if (clanId) {
        const anggota = await rows(`clan_members?select=user_id&clan_id=eq.${enc(clanId)}&limit=500`);
        const ids = (anggota as any[]).map((a) => String(a.user_id)).filter(Boolean);
        if (!ids.includes(me.sub)) return fail(403, "Kamu bukan anggota clan ini.");
        batasId = `&id=in.(${ids.map(enc).join(",")})`;
      }
      const cocok = kata ? `&handle=ilike.${enc(kata + "*")}` : "&handle=not.is.null";
      const hasil = await rows(
        `users?select=id,handle,username,name,avatar_url,avatar_frame&handle=not.is.null${cocok}${batasId}&id=neq.${enc(me.sub)}&order=handle.asc&limit=3`,
      );
      return ok(
        // deno-lint-ignore no-explicit-any
        (hasil as any[]).map((u) => ({
          id: u.id,
          handle: u.handle,
          nama: String(u.username || u.name || ""),
          avatar_url: proxyAvatar(u.avatar_url),
          avatar_frame: String(u.avatar_frame ?? ""),
        })),
      );
    }

    // GET /handle/id?h=nama → id akun pemilik nama tag persis itu (untuk mengetuk @nama di chat → profil).
    if (path === "/handle/id" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const h = String(q.get("h") ?? "").trim().replace(/^@+/, "").toLowerCase().replace(/[^a-z0-9_.]/g, "").slice(0, 20);
      if (!h) return ok(null);
      const hasil = await rows(`users?select=id,handle&handle=eq.${enc(h)}&limit=1`);
      return ok(hasil[0] ? { id: (hasil[0] as any).id, handle: (hasil[0] as any).handle } : null);
    }

    if (path === "/profile" && method === "GET") {
      const sub = q.get("sub") ?? "";
      if (!sub) return fail(400, "Parameter sub wajib");
      const found = await rows(`users?select=*&id=eq.${enc(sub)}`);
      if (!found[0]) return ok(null);
      // Keamanan/privasi: email HANYA dikirim bila yang melihat akunnya sendiri, atau peminta
      // adalah Developer/admin. Dulu endpoint ini membagikan email siapa pun tanpa login.
      // deno-lint-ignore no-explicit-any
      const baris: any = { ...(found[0] as any) };
      const peminta = await identify(req, q.get("sub"), q.get("email"));
      const sendiri = peminta?.sub === String(baris.id);
      const berwewenang = peminta ? await bolehPanelAdmin(peminta) : false;
      if (!sendiri && !berwewenang) baris.email = "";
      return ok(mapUser(baris));
    }

    if (path === "/profile" && method === "PUT") {
      const payload = await readBody();
      // Kolom jeda disembunyikan bila migrasi belum dijalankan: tambal dulu (idempotent),
      // kegagalannya tidak mematikan rute — galat tetap dipetakan ke pesan ramah di bawah.
      await siapkanSkemaJedaProfil().catch((e) => {
        console.error("[kyora] skema jeda profil gagal:", (e as Error).message);
      });
      // `id` dan `email` sengaja DIABAIKAN dari isi permintaan: keduanya diambil dari ID token.
      //
      // Sebelum menyimpan, periksa **jeda ganti nama**: nama tampilan hanya boleh diubah sekali
      // per jam. Diperiksa di server supaya tidak bisa dilewati dengan mengirim permintaan
      // langsung ke API.
      const namaDiminta = String(payload.username ?? "").trim();
      if (namaDiminta.length > 24) {
        return fail(400, "Nama tampilan maksimal 24 karakter");
      }
      const sebelum = await identify(req, payload.id ?? payload.sub, payload.email, payload.name);
      // Jeda 24 jam baru dicatat SETELAH penyimpanan profil benar-benar berhasil. Dulu dicatat
      // lebih dulu: bila simpan gagal di tengah jalan (mis. unggahan GIF), jatah ganti terpakai
      // padahal fotonya tidak tersimpan, dan semua percobaan ulang ditolak "1× per 24 jam".
      const stempelJeda: Record<string, string> = {};
      if (sebelum) {
        // Background profil khusus Premium/admin/Developer. Diperiksa SEBELUM jeda 24 jam
        // dicatat supaya penolakan tidak menghabiskan jatah. Hanya penghapusan (URL kosong)
        // yang boleh untuk akun biasa; memasang gambar/GIF/video atau mengubah blur/posisi
        // ditolak dengan 403.
        const urlBg = payload.background_url === undefined
          ? undefined
          : String(payload.background_url ?? "");
        const sentuhBackground = (urlBg !== undefined && urlBg !== "") ||
          (urlBg === undefined && (payload.background_blur === true ||
            payload.background_type !== undefined || payload.background_scale !== undefined ||
            payload.background_shift_x !== undefined || payload.background_shift_y !== undefined));
        const berhakBg = payload.background_url !== undefined || sentuhBackground
          ? await akunBerhakPremium(sebelum.sub, "member")
          : true;
        if (sentuhBackground && !berhakBg) {
          return fail(403, PESAN_BACKGROUND_PREMIUM);
        }
        // Akun tanpa hak yang MENGHAPUS background lamanya dikecualikan dari jeda 24 jam dan
        // tidak memulai jeda baru: background itu tidak seharusnya ada.
        const bersihkanTanpaHak = !berhakBg && urlBg === "";
        // Jeda ganti profil: nama, foto, dan background **masing-masing** 1× per 24 jam.
        // Hanya field yang benar-benar berubah yang memakai jatah — mengirim ulang nilai yang
        // sama (sinkronisasi profil) tidak menghabiskan kuota.
        // deno-lint-ignore no-explicit-any
        let baris: any[];
        try {
          baris = await rows(
            `users?select=username,name_changed_at,avatar_url,avatar_changed_at,` +
              `background_url,background_changed_at&id=eq.${enc(sebelum.sub)}`,
          );
        } catch (e) {
          // 42703 = kolom belum ada: tambal skemanya lalu ulangi SEKALI.
          if (!String((e as Error).message).includes("42703")) throw e;
          await siapkanSkemaJedaProfil().catch(() => {});
          baris = await rows(
            `users?select=username,name_changed_at,avatar_url,avatar_changed_at,` +
              `background_url,background_changed_at&id=eq.${enc(sebelum.sub)}`,
          );
        }
        // deno-lint-ignore no-explicit-any
        const lama: any = baris[0] ?? {};
        const devUtamaProfil = OWNER_EMAILS.has(String(sebelum.email ?? "").trim().toLowerCase());

        if (!devUtamaProfil) {
          const namaSekarang = String(lama.username ?? "");
          const berubah = namaDiminta !== "" && namaDiminta !== namaSekarang;
          if (berubah) {
            const sisa = sisaJedaProfil(lama.name_changed_at);
            if (sisa > 0) {
              return fail(
                429,
                `Nama hanya bisa diganti 1× per 24 jam. Coba lagi dalam ${teksSisaJeda(sisa)}.`,
              );
            }
            // Dicatat setelah simpan berhasil (lihat `stempelJeda` di bawah).
            stempelJeda.name_changed_at = new Date().toISOString();
          }

          const avatarDiminta = payload.avatar_url === undefined
            ? String(lama.avatar_url ?? "")
            : String(unproxyAvatar(String(payload.avatar_url ?? "")));
          // Sinkron login mengirim foto Google; bila pengguna punya foto sendiri, upsertUser
          // tetap memakai foto lama — itu BUKAN perubahan dan tidak boleh kena jeda 24 jam.
          // Dulu login ditolak 429 di sini, aplikasi jatuh ke profil Google tanpa @username,
          // lalu pengguna disuruh mengatur username lagi.
          const avatarLamaProfil = String(unproxyAvatar(String(lama.avatar_url ?? "")));
          const sinkronFotoGoogle = payload.avatar_set !== true &&
            /googleusercontent\.com/i.test(avatarDiminta) &&
            avatarLamaProfil !== "";
          const avatarBerubah = payload.avatar_url !== undefined &&
            !sinkronFotoGoogle &&
            avatarDiminta !== avatarLamaProfil;
          if (avatarBerubah) {
            const sisa = sisaJedaProfil(lama.avatar_changed_at);
            if (sisa > 0) {
              return fail(
                429,
                `Foto profil hanya bisa diganti 1× per 24 jam. Coba lagi dalam ${teksSisaJeda(sisa)}.`,
              );
            }
            stempelJeda.avatar_changed_at = new Date().toISOString();
          }

          const backgroundDiminta = payload.background_url === undefined
            ? String(lama.background_url ?? "")
            : String(unproxyAvatar(String(payload.background_url ?? "")));
          const backgroundBerubah = payload.background_url !== undefined &&
            backgroundDiminta !== String(unproxyAvatar(String(lama.background_url ?? "")));
          if (backgroundBerubah && !bersihkanTanpaHak) {
            const sisa = sisaJedaProfil(lama.background_changed_at);
            if (sisa > 0) {
              return fail(
                429,
                `Background hanya bisa diganti 1× per 24 jam. Coba lagi dalam ${teksSisaJeda(sisa)}.`,
              );
            }
            stempelJeda.background_changed_at = new Date().toISOString();
          }
        }
      }
      const me = await identifyAndSave(req, {
        sub: payload.id ?? payload.sub,
        email: payload.email,
        name: payload.name,
        avatar: payload.avatar_url,
      });
      if (!me) return fail(401, "Login Google diperlukan");
      // `username` satu-satunya yang memang milik pengguna dan boleh diubah bebas.
      // Foto profil SELALU ikut disimpan.
      //
      // Sebelumnya penulisan hanya terjadi bila `payload.username` ikut dikirim. Akibatnya
      // mengganti foto saja tidak pernah tersimpan — foto kembali ke nilai lama seolah
      // "balik ke default". Nama tetap opsional.
      const akanSimpan = Boolean(payload.username) || Boolean(payload.avatar_url) ||
        payload.background_url !== undefined || payload.background_blur !== undefined ||
        payload.background_type !== undefined || payload.background_scale !== undefined ||
        payload.background_shift_x !== undefined || payload.background_shift_y !== undefined;
      const saved = akanSimpan
        ? await upsertUser({
          id: me.id.sub,
          email: me.id.email,
          name: payload.name ?? me.row?.name ?? "",
          avatar_url: payload.avatar_url ?? me.row?.avatar_url ?? "",
          // Penanda: pengguna benar-benar memilih foto ini (bukan sekadar "login sync" yang
          // ikut mengirim foto Google). Tanpa ini, tombol "hapus foto" di Pengaturan Profil
          // tidak akan berhasil — server menganggap foto Google itu bukan pilihan pengguna.
          avatar_set: payload.avatar_set === true,
          ...(payload.username ? { username: payload.username } : {}),
          // Background profil: URL kosong berarti "tanpa background"; blur hanya penanda tampilan.
          ...(payload.background_url !== undefined
            ? { background_url: String(payload.background_url ?? "") }
            : {}),
          ...(typeof payload.background_blur === "boolean"
            ? { background_blur: payload.background_blur }
            : {}),
          ...(payload.background_type !== undefined
            ? { background_type: String(payload.background_type ?? "image") }
            : {}),
          ...(payload.background_scale !== undefined
            ? { background_scale: Number(payload.background_scale) || 1 }
            : {}),
          ...(payload.background_shift_x !== undefined
            ? { background_shift_x: Number(payload.background_shift_x) || 0 }
            : {}),
          ...(payload.background_shift_y !== undefined
            ? { background_shift_y: Number(payload.background_shift_y) || 0 }
            : {}),
        })
        : me.row;
      // Simpan berhasil: baru sekarang jatah ganti 24 jam dipakai.
      if (saved && Object.keys(stempelJeda).length) {
        await rows(`users?id=eq.${enc(me.id.sub)}`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify(stempelJeda),
        }).catch((e) => console.error("[kyora] catat jeda profil gagal:", (e as Error).message));
      }
      // Foto profil (termasuk GIF) & background (gambar/GIF/MP4) lama di server ikut dihapus saat Simpan berhasil.
      if (saved) {
        if (payload.avatar_set === true || payload.avatar_url !== undefined) {
          await hapusAvatarMediaLama(me.id.sub, me.row?.avatar_url, saved.avatar_url);
        }
        if (payload.background_url !== undefined) {
          await hapusBackgroundMediaLama(me.id.sub, me.row?.background_url, saved.background_url);
        }
      }
      return ok(saved ? mapUser(saved) : null);
    }

    /* ---------------------------------------------------------------------- bookmark ---- */
    if (path === "/bookmarks" && method === "GET") {
      const me = await identify(req, q.get("sub"));
      if (!me) return fail(401, "Login Google diperlukan");
      const sub = me.sub;
      const found = await rows(
        `bookmarks?user_id=eq.${enc(sub)}&select=anime_slug,title,poster,type,quality,status,` +
          `score,episode,total_episodes,episode_slug,source&order=created_at.desc`,
      );
      // `slug` adalah nama yang dibaca aplikasi.
      // deno-lint-ignore no-explicit-any
      return ok(found.map((r: any) => ({ ...r, slug: r.anime_slug })));
    }

    if (path === "/bookmarks" && method === "POST") {
      const payload = await readBody();
      const a = payload.anime ?? {};
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!a.slug) return fail(400, "anime.slug wajib");
      await rows("bookmarks?on_conflict=user_id,anime_slug", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({
          user_id: me.sub,
          anime_slug: a.slug,
          title: a.title ?? "",
          poster: a.poster ?? "",
          type: a.type ?? "",
          quality: a.quality ?? "",
          status: a.status ?? "",
          score: a.score ?? "",
          episode: a.episode ?? "",
          total_episodes: a.total_episodes ?? "",
          episode_slug: a.episode_slug ?? "",
          source: a.source ?? "",
        }),
      });
      return ok({ ok: true });
    }

    if (path === "/bookmarks" && method === "DELETE") {
      const payload = await readBody();
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!payload.slug) return fail(400, "slug wajib");
      await rows(`bookmarks?user_id=eq.${enc(me.sub)}&anime_slug=eq.${enc(payload.slug)}`, {
        method: "DELETE",
      });
      return ok({ ok: true });
    }

    /* ----------------------------------------------------------------------- riwayat ---- */
    if (path === "/history" && method === "GET") {
      const me = await identify(req, q.get("sub"));
      if (!me) return fail(401, "Login Google diperlukan");
      const sub = me.sub;
      const limit = Math.min(Number(q.get("limit") ?? 200) || 200, 500);
      const found = await rows(
        `history?user_id=eq.${enc(sub)}&select=episode_slug,anime_slug,anime_title,` +
          `episode_title,poster,position_ms,duration_ms,updated_at` +
          `&order=updated_at.desc&limit=${limit}`,
      );
      // deno-lint-ignore no-explicit-any
      return ok(found.map((r: any) => ({ ...r, updated_at: ms(r.updated_at) })));
    }

    if (path === "/history" && method === "POST") {
      const payload = await readBody();
      const e = payload.entry ?? {};
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!e.episode_slug) return fail(400, "entry.episode_slug wajib");
      await rows("history?on_conflict=user_id,episode_slug", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({
          user_id: me.sub,
          episode_slug: e.episode_slug,
          anime_slug: e.anime_slug ?? "",
          anime_title: e.anime_title ?? "",
          episode_title: e.episode_title ?? "",
          poster: e.poster ?? "",
          position_ms: Number(e.position_ms) || 0,
          duration_ms: Number(e.duration_ms) || 0,
          // Aplikasi mengirim epoch milidetik; kolomnya timestamptz.
          updated_at: new Date(Number(e.updated_at) || Date.now()).toISOString(),
        }),
      });
      return ok({ ok: true });
    }

    if (path === "/history" && method === "DELETE") {
      const payload = await readBody();
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      // Tanpa filter = bersihkan seluruh riwayat; `anime_slug` / `episode_slug` = hapus yang itu saja.
      // Riwayat ini juga sumber tab Riwayat di Aktivitas profil (`/people/activity`), jadi
      // menghapusnya di sini otomatis menghilangkannya dari aktivitas. Level/XP (`user_xp`) dan
      // Kyrstal tidak disentuh: keduanya tabel terpisah, dihitung dari detik tontonan.
      const animeSlug = String(payload.anime_slug ?? "").trim();
      const episodeSlug = String(payload.episode_slug ?? "").trim();
      const saring = animeSlug
        ? `&anime_slug=eq.${enc(animeSlug)}`
        : episodeSlug
        ? `&episode_slug=eq.${enc(episodeSlug)}`
        : "";
      await rows(`history?user_id=eq.${enc(me.sub)}${saring}`, { method: "DELETE" });
      return ok({ ok: true });
    }

    /* ---------------------------------------------------------------------- komentar ---- */
    // Balasan untuk komentar-komentarku sejak waktu tertentu. Tidak ada tabel notifikasi:
    // yang dibaca adalah komentar itu sendiri. Aplikasi menyimpan hasilnya di perangkat
    // (notifikasi lokal), dipakai sebagai cadangan bila push FCM tidak sampai.
    if (path === "/comments/replies" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const sejakMs = Number(q.get("since") ?? 0);
      const batasBawah = Date.now() - 14 * 24 * 3600 * 1000;
      const sejak = new Date(Math.max(Number.isFinite(sejakMs) ? sejakMs : 0, batasBawah)).toISOString();
      const milikku = await rows(
        `episode_comments?select=id&user_id=eq.${enc(me.sub)}&order=created_at.desc&limit=300`,
      );
      // deno-lint-ignore no-explicit-any
      const ids = (milikku as any[]).map((r) => String(r.id)).filter(Boolean);
      if (!ids.length) return ok([]);
      const balasan = await rows(
        `episode_comments?select=id,episode_slug,user_id,body,created_at,parent_id` +
          `&parent_id=in.(${ids.map(enc).join(",")})&user_id=neq.${enc(me.sub)}` +
          `&created_at=gt.${enc(sejak)}&order=created_at.desc&limit=50`,
      );
      // deno-lint-ignore no-explicit-any
      const pengguna = await penggunaAfinitas((balasan as any[]).map((r) => String(r.user_id)));
      // deno-lint-ignore no-explicit-any
      return ok((balasan as any[]).map((r) => {
        const u = pengguna.get(String(r.user_id)) ?? {};
        return {
          id: String(r.id),
          episode: String(r.episode_slug ?? ""),
          body: String(r.body ?? "").trim().startsWith("#stk ") ? "Mengirim stiker" : String(r.body ?? "").slice(0, 150),
          created_at: ms(r.created_at),
          dari: String(r.user_id),
          ...dataPengirim(u, resolveRole(u.email, u.role)),
        };
      }));
    }

    if (path === "/comments" && method === "GET") {
      const episode = q.get("episode") ?? "";
      if (!episode) return fail(400, "Parameter episode wajib");

      // ── Komentar Developer yang disematkan ─────────────────────────────────────────────
      // Supaya bisa **dibalas** dan memakai **profil asli Developer**, komentar ini bukan lagi
      // kartu terpisah di aplikasi: server memastikan ada satu baris komentar nyata milik pemilik
      // (`pinned = true`) untuk episode ini, dan isinya selalu mengikuti pengaturan di panel.
      // Dengan begitu balasan, notifikasi, dan kartu profil bekerja seperti komentar biasa.
      let devAktif = false;
      try {
        const setelan = await rows("app_settings?select=value&key=eq.broadcast&limit=1");
        const nilai: any = setelan[0]?.value ?? {};
        const teks = String(nilai.dev_comment_text ?? "").trim();
        devAktif = !!nilai.dev_comment_enabled && teks.length > 0;
        if (devAktif) {
          const pemilik = await ownerIdentity();
          if (pemilik) {
            const isi = teks.slice(0, 2000);
            const sudah = await rows(
              `episode_comments?select=id,body&episode_slug=eq.${enc(episode)}&pinned=is.true&limit=1`,
            );
            if (!sudah.length) {
              await rows("episode_comments", {
                method: "POST",
                headers: REPR,
                body: JSON.stringify({
                  episode_slug: episode,
                  anime_slug: "",
                  user_id: pemilik.sub,
                  parent_id: null,
                  body: isi,
                  pinned: true,
                }),
              });
            } else if (String(sudah[0].body ?? "") !== isi) {
              await rows(`episode_comments?id=eq.${enc(String(sudah[0].id))}`, {
                method: "PATCH",
                headers: { ...MERGE, Prefer: "return=minimal" },
                body: JSON.stringify({ body: isi, updated_at: new Date().toISOString() }),
              });
            }
          }
        }
      } catch (err) {
        console.error("[kyora] komentar dev gagal disiapkan:", (err as Error).message);
      }

      await segarkanPeringkatBerkala();
      const found = await rows(
        `episode_comments?episode_slug=eq.${enc(episode)}` +
          `&select=id,episode_slug,anime_slug,parent_id,body,created_at,updated_at,pinned,` +
          `author:users(id,public_id,name,avatar_url,role,email,username,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style)` +
          // Ambil dari yang terbaru supaya komentar baru tidak terpotong batas baris di episode ramai.
          `&order=created_at.desc&limit=5000`,
      );
      // Pohon disusun dari lama ke baru.
      found.reverse();

      // Saat fitur dimatikan, komentar sematan tidak ditampilkan (barisnya tetap ada di database
      // supaya balasan yang menempel padanya tidak hilang).
      // deno-lint-ignore no-explicit-any
      const sumber = (found as any[]).filter((r) => devAktif || !r.pinned);

      // Susun pohon satu tingkat: komentar induk + balasannya.
      //
      // Urutan yang diminta produk:
      //   • **komentar yang disematkan Developer paling atas**, lalu
      //   • **komentar induk terbaru** (percakapan terbaru terlihat lebih dulu),
      //   • **balasan tetap di bawah induknya secara kronologis** (dari lama ke baru), supaya alur
      //     balasan tetap bisa dibaca dari atas ke bawah.
      //
      // Karena itu pohon dibangun memakai urutan `created_at` naik dari server, lalu daftar akar
      // dibalik setelah selesai disusun. Balasan tidak ikut dibalik.
      // deno-lint-ignore no-explicit-any
      const byId = new Map<string, any>();
      // deno-lint-ignore no-explicit-any
      const roots: any[] = [];
      // deno-lint-ignore no-explicit-any
      for (const r of sumber) byId.set(r.id, mapComment(r));
      // deno-lint-ignore no-explicit-any
      for (const r of sumber) {
        const node = byId.get(r.id);
        const parent = r.parent_id ? byId.get(r.parent_id) : null;
        if (parent) parent.replies.push(node);
        else roots.push(node);
      }
      // Suka per komentar: jumlah + apakah penonton ini sudah menyukainya. Kegagalan di sini
      // tidak boleh menggagalkan daftar komentar, jadi dibungkus dan jatuh ke 0 suka.
      try {
        await siapkanSkemaSuka();
        const penonton = await identify(req, q.get("sub"), q.get("email")).catch(() => null);
        const suka = await rows(
          `comment_likes?select=comment_id,user_id&episode_slug=eq.${enc(episode)}&limit=20000`,
        );
        // deno-lint-ignore no-explicit-any
        for (const l of suka as any[]) {
          const node = byId.get(String(l.comment_id));
          if (!node) continue;
          node.likes = (node.likes ?? 0) + 1;
          if (penonton && l.user_id === penonton.sub) node.liked = true;
        }
      } catch (err) {
        console.error("[kyora] suka komentar gagal dimuat:", (err as Error).message);
      }
      roots.reverse();
      // Sematan selalu di paling atas.
      const idxPinned = roots.findIndex((r) => r.pinned);
      if (idxPinned > 0) {
        const [sematan] = roots.splice(idxPinned, 1);
        roots.unshift(sematan);
      }
      return ok(roots);
    }

    if (path === "/comments" && method === "POST") {
      const payload = await readBody();
      const author = payload.author ?? {};
      const text = String(payload.body ?? "").trim();
      if (!payload.episode_slug || !text) return fail(400, "episode_slug dan body wajib");
      if (text.length > 2000) return fail(400, "Komentar terlalu panjang (maks 2000)");
      if (text.startsWith(POLA_GIFT)) return fail(400, "Teks tidak valid");

      // Penulis ditentukan oleh ID token, bukan oleh `author.id` kiriman klien — jadi komentar
      // tidak bisa lagi ditulis atas nama orang lain.
      const me = await identifyAndSave(req, {
        sub: author.id,
        email: author.email,
        name: author.name,
        avatar: author.avatar_url,
      });
      if (!me) return fail(401, "Login Google diperlukan");
      const muteKomentar = await cekMutePengguna(me.id.sub);
      if (muteKomentar) return muteKomentar;

      // Batas komentar per episode: 5 pengguna biasa, 15 Premium/admin/Developer. Dihitung dari
      // komentar milik sendiri di episode yang sama (komentar + balasan).
      const peranKomentar = resolveRole(me.id.email, me.row?.role);
      const batasKomentar = await batasKomentarUntuk(me.id.sub, peranKomentar);
      const terhitung = await rows(
        `episode_comments?select=id&user_id=eq.${enc(me.id.sub)}` +
          `&episode_slug=eq.${enc(String(payload.episode_slug))}&limit=${batasKomentar}`,
      );
      if ((terhitung as unknown[]).length >= batasKomentar) {
        return fail(
          429,
          `Batas ${batasKomentar} komentar per episode. Premium: ${BATAS_KOMENTAR_PREMIUM} komentar.`,
        );
      }

      // Jeda antar komentar: dijaga di server supaya tidak bisa dilewati dengan mengubah APK.
      const terakhir = await rows(
        `episode_comments?select=created_at&user_id=eq.${enc(me.id.sub)}&order=created_at.desc&limit=1`,
      );
      if (terakhir[0]?.created_at) {
        const selisih = (Date.now() - ms(terakhir[0].created_at)) / 1000;
        if (selisih < JEDA_KOMENTAR_DETIK) {
          const sisa = Math.ceil(JEDA_KOMENTAR_DETIK - selisih);
          return fail(429, `Sabar ya — beri jeda ${sisa} detik sebelum mengirim komentar lagi.`);
        }
      }

      // Komentar stiker memakai pola chat (`#stk <url>`), tetapi hanya
      // dari koleksi stiker milik pengirim sendiri — bukan URL bebas.
      const stikerKomentar = text.startsWith("#stk ");
      let bodySimpan = text;
      if (stikerKomentar) {
        const n = normalisasiUrlStiker(text.slice("#stk ".length));
        if (!n) return fail(400, "Stiker tidak valid.");
        const koleksi = await daftarStikerAkun(me.id.sub);
        const milik = koleksi.stiker.some((st) => normalisasiUrlStiker(st.url)?.kunci === n.kunci);
        if (!milik) return fail(400, "Stiker itu bukan dari koleksi kamu.");
        bodySimpan = normalisasiMediaDalamPesan(text);
      } else {
        // Kata kasar: ditolak, bukan disensor, supaya jelas dan tidak memberi kesan dibiarkan.
        const kasar = cariKataKasar(text);
        if (kasar) {
          return fail(400, "Komentar memuat kata yang tidak boleh dipakai. Tolong tulis dengan cara lain.");
        }
      }

      const inserted = await rows("episode_comments", {
        method: "POST",
        headers: REPR,
        body: JSON.stringify({
          episode_slug: payload.episode_slug,
          anime_slug: payload.anime_slug ?? "",
          user_id: me.id.sub,
          parent_id: payload.parent_id || null,
          body: bodySimpan,
        }),
      });
      // Beri tahu penulis komentar induk bahwa komentarnya dibalas. Tidak dikirim ke diri sendiri,
      // dan kegagalannya tidak boleh menggagalkan pengiriman komentar.
      if (payload.parent_id) {
        try {
          const induk = await rows(
            `episode_comments?select=user_id,body,anime_slug&id=eq.${enc(payload.parent_id)}&limit=1`,
          );
          const kepada = String(induk[0]?.user_id ?? "");
          if (kepada && kepada !== me.id.sub) {
            // Notifikasi balasan komentar TIDAK lagi ditulis ke tabel `inbox`.
            //
            // Isinya hanya memberi tahu ("si A membalas komentarmu"), jadi tidak perlu ikut
            // dihitung server, tidak disinkronkan antar perangkat, dan tidak menyisakan data lama
            // di database. Aplikasi menyimpannya sendiri di perangkat begitu push ini tiba
            // (lihat `NotifikasiLokal` di sisi Android).
            //
            // Percakapan pribadi (`kind: "chat"`) dan masukan pengguna tetap ditulis ke `inbox`
            // karena keduanya benar-benar perlu dibalas dan dibaca berulang.
            await pushKeUser(
              kepada,
              `${namaTampil(me.row)} membalas komentarmu`,
              stikerKomentar ? "Mengirim stiker" : text.slice(0, 150),
              {
                jenis: "komentar",
                episode: String(payload.episode_slug ?? ""),
                komentar: String(inserted[0]?.id ?? ""),
                event_id: `komentar:${String(inserted[0]?.id ?? "")}`,
                // Id pengirim balasan. Dipakai aplikasi untuk mengenali siapa yang membalas
                // (mis. membuka kartu profilnya dari panel notifikasi).
                dari: me.id.sub,
                // Data pengirim ikut dikirim supaya notifikasi lokal bisa menampilkan nama, foto,
                // bingkai, dan lencana yang sama seperti di dalam aplikasi.
                ...dataPengirim(me.row, resolveRole(me.id.email, me.row?.role)),
              },
            );
          }
        } catch { /* pemberitahuan bersifat tambahan, bukan syarat komentar terkirim */ }
      }

      const created = mapComment(inserted[0]);
      created.author = {
        id: me.id.sub,
        name: namaTampil(me.row),
        avatar_url: proxyAvatar(me.row?.avatar_url),
        role: resolveRole(me.id.email, me.row?.role),
        username: me.row?.username ?? "",
        public_id: me.row?.public_id ?? "",
        tag: me.row?.tag ?? "",
        is_developer: isDeveloperRow(me.row),
        dev_tag_style: me.row?.dev_tag_style ?? "",
        admin_tag_style: me.row?.admin_tag_style ?? "",
        avatar_frame: bingkaiSah(me.row),
        leader_level_rank: Number(me.row?.leader_level_rank) || 0, premium_aktif: premiumAktifDari(me.row?.premium_until), premium_tag_style: me.row?.premium_tag_style ?? "",
        leader_donor_rank: Number(me.row?.leader_donor_rank) || 0, leader_giveaway_rank: Number(me.row?.leader_giveaway_rank) || 0,
        is_owner: OWNER_EMAILS.has(String(me.id.email ?? "").trim().toLowerCase()),
      };
      return ok(created);
    }

    if (path === "/comments" && method === "DELETE") {
      const payload = await readBody();
      if (!payload.id) return fail(400, "id wajib");

      // Yang diperiksa adalah **yang menghapus**, dan identitasnya datang dari ID token.
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");

      const target = await rows(`episode_comments?select=user_id,body&id=eq.${enc(payload.id)}`);
      if (!target.length) return fail(404, "Komentar tidak ditemukan");
      if (await giftMasihAktif(target[0].body)) return fail(409, GALAT_HAPUS_GIFT);

      const actorRow = await rows(`users?select=role&id=eq.${enc(who.sub)}`);
      const isOwner = target[0].user_id === who.sub;
      const isAdmin = isPrivilegedEmail(who.email) || actorRow[0]?.role === "admin";
      if (!isOwner && !isAdmin) return fail(403, "Tidak boleh menghapus komentar ini");

      await rows(`episode_comments?id=eq.${enc(payload.id)}`, { method: "DELETE" });
      // Suka milik komentar yang dihapus ikut dibersihkan (tidak ada FK karena tipe id bebas).
      await rows(`comment_likes?comment_id=eq.${enc(payload.id)}`, { method: "DELETE" }).catch(() => {});
      return ok({ ok: true });
    }

    // Like / dislike episode. value: "like", "dislike", atau "" untuk membatalkan.
    if (path === "/comments/reaction" && (method === "GET" || method === "POST")) {
      const payload = method === "POST" ? await readBody() : {};
      const episode = String((method === "POST" ? payload.episode : q.get("episode")) ?? "").slice(0, 200);
      if (!episode) return fail(400, "episode wajib");
      let sub = String(q.get("sub") ?? "");
      await siapkanSkemaSuka();
      if (method === "POST") {
        const who = await identify(req, payload.sub, payload.email);
        if (!who) return fail(401, "Login Google diperlukan");
        sub = who.sub;
        const value = String(payload.value ?? "");
        if (value === "like" || value === "dislike") {
          await rows("episode_reactions?on_conflict=episode_slug,user_id", {
            method: "POST",
            headers: { ...MERGE, "Content-Type": "application/json" },
            body: JSON.stringify({ episode_slug: episode, user_id: sub, value }),
          });
        } else {
          await rows(`episode_reactions?episode_slug=eq.${enc(episode)}&user_id=eq.${enc(sub)}`, { method: "DELETE" });
        }
      }
      const semua = await rows<{ user_id: string; value: string }>(
        `episode_reactions?select=user_id,value&episode_slug=eq.${enc(episode)}&limit=20000`,
      );
      return ok({
        likes: semua.filter((r) => r.value === "like").length,
        dislikes: semua.filter((r) => r.value === "dislike").length,
        mine: semua.find((r) => r.user_id === sub)?.value ?? "",
      });
    }

    // Suka / batal suka sebuah komentar. `liked: true` = suka, `false` = batal.
    if (path === "/comments/like" && method === "POST") {
      const payload = await readBody();
      const komentarId = String(payload.comment_id ?? "");
      if (!komentarId) return fail(400, "comment_id wajib");
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      await siapkanSkemaSuka();
      const target = await rows(`episode_comments?select=episode_slug&id=eq.${enc(komentarId)}&limit=1`);
      if (!target.length) return fail(404, "Komentar tidak ditemukan");
      if (payload.liked === false) {
        await rows(
          `comment_likes?comment_id=eq.${enc(komentarId)}&user_id=eq.${enc(who.sub)}`,
          { method: "DELETE" },
        );
      } else {
        await rows("comment_likes?on_conflict=comment_id,user_id", {
          method: "POST",
          headers: { ...MERGE, "Content-Type": "application/json" },
          body: JSON.stringify({
            comment_id: komentarId,
            user_id: who.sub,
            episode_slug: String(target[0].episode_slug ?? ""),
          }),
        });
      }
      const sisa = await rows(`comment_likes?select=user_id&comment_id=eq.${enc(komentarId)}&limit=20000`);
      return ok({ likes: (sisa as unknown[]).length, liked: payload.liked !== false });
    }

    /* ---------------------------------------------------------------------------- sesi ---- */

    /**
     * Tukar ID token Google dengan token sesi Kyora (berlaku 30 hari).
     *
     * Dipanggil aplikasi tepat setelah login. Dengan token ini, permintaan berikutnya tidak lagi
     * bergantung pada ID token Google yang hanya berlaku ±1 jam.
     */
    if (path === "/session" && method === "POST") {
      const idToken = req.headers.get("x-google-id-token") ?? "";
      // Di produksi hanya ID token Google yang diterima. Saat KYORA_TEST_MODE menyala (pengujian
      // lokal), identitas uji juga diterima supaya alur sesi bisa diuji tanpa perangkat.
      const dariToken = idToken
        ? await verifyGoogleIdToken(idToken)
        : (TEST_MODE ? await identify(req) : null);
      if (!dariToken) return fail(401, "ID token Google tidak sah atau sudah kedaluwarsa");

      const token = `${crypto.randomUUID()}${crypto.randomUUID()}`.replace(/-/g, "");
      await rows("sessions?on_conflict=token", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({
          token,
          user_id: dariToken.sub,
          email: dariToken.email.toLowerCase(),
          expires_at: SESI_TAK_KEDALUWARSA,
        }),
      });
      // Sesi lama TIDAK dibuang: sesi permanen harus tetap berlaku di perangkat lain yang sudah
      // masuk. Sesi hanya hilang kalau pengguna menekan Keluar di perangkat itu.
      return ok({ token, expires_at: Date.parse(SESI_TAK_KEDALUWARSA), permanent: true });
    }

    /** Keluar: hapus token sesi yang dikirim, sehingga tidak bisa dipakai lagi. */
    if (path === "/session" && method === "DELETE") {
      const sesi = req.headers.get("x-kyora-session") ?? "";
      if (sesi) {
        await rows(`sessions?token=eq.${enc(sesi)}`, { method: "DELETE" });
        sesiCache.delete(sesi);
      }
      return ok({ ok: true });
    }

    /* ------------------------------------------------------------------------------- ban ---- */

    /** Keadaan pemblokiran untuk pengguna yang sedang masuk. Dijawab walau ia sedang diblokir. */
    if (path === "/ban-status" && method === "GET") {
      const who = await identify(req, q.get("sub"), q.get("email"));
      if (!who) return fail(401, "Login Google diperlukan");
      const ban = await activeBan(who);
      return ok(
        ban
          ? { banned: true, reason: ban.reason, until_ms: ban.until_ms, banned_by: ban.banned_by }
          : { banned: false, reason: "", until_ms: 0, banned_by: "" },
      );
    }

    /** Daftar pemblokiran — khusus pembuat aplikasi (Developer). */
    if (path === "/bans" && method === "GET") {
      const who = await identify(req, q.get("sub"), q.get("email"));
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(who))) {
        return fail(403, "Hanya Developer yang boleh melihat daftar pemblokiran");
      }
      const found = await rows("bans?select=*&order=created_at.desc&limit=500");
      // deno-lint-ignore no-explicit-any
      return ok((found as any[]).map((r) => ({
        user_id: r.user_id ?? "",
        email: r.email ?? "",
        name: r.name ?? "",
        reason: r.reason ?? "",
        until_ms: Number(r.until_ms ?? 0),
        banned_by: r.banned_by ?? "",
        created_at: ms(r.created_at),
        active: Number(r.until_ms ?? 0) === 0 || Number(r.until_ms ?? 0) > Date.now(),
      })));
    }

    /** Tambahkan pemblokiran. `until_ms = 0` berarti permanen. */
    if (path === "/bans" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      // Blokir akun hanya untuk Developer Utama; Admin menggunakan fitur Mute.
      if (!(await bolehPanel(who))) {
        return fail(403, "Hanya Developer Utama yang boleh memblokir pengguna");
      }
      const userId = String(payload.user_id ?? "").trim();
      const reason = String(payload.reason ?? "").trim();
      if (!userId) return fail(400, "user_id wajib");
      if (!reason) return fail(400, "Alasan pemblokiran wajib diisi");

      const target = await rows(
        `users?select=id,email,name,username,avatar_url,public_id,role&id=eq.${enc(userId)}&limit=1`,
      );
      if (!target.length) return fail(404, "Pengguna tidak ditemukan");
      // Pemilik aplikasi kebal dari pemblokiran — kalau tidak, satu kesalahan bisa mengunci
      // pemiliknya sendiri keluar dari aplikasinya.
      if (OWNER_EMAILS.has(String(target[0].email ?? "").trim().toLowerCase())) {
        return fail(400, "Akun pemilik aplikasi tidak bisa diblokir");
      }
      // Tidak bisa memblokir diri sendiri.
      if (String(target[0].id) === String(who.sub)) {
        return fail(400, "Kamu tidak bisa memblokir akunmu sendiri");
      }
      // Admin tidak boleh memblokir admin lain — hanya Developer yang boleh.
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase()) && target[0].role === "admin") {
        return fail(403, "Hanya Developer yang bisa memblokir admin lain");
      }

      const until = Number(payload.until_ms ?? 0) || 0;

      // Admin biasa: catat sebagai permintaan, jangan langsung memblokir.
      if (!(await bolehLangsung(who))) {
        const sudah = await rows(
          `staff_requests?select=id&kind=eq.ban&status=eq.pending&target_id=eq.${enc(userId)}&limit=1`,
        );
        if (sudah.length) {
          return ok({
            ok: true,
            pending: true,
            request_id: sudah[0].id,
            message: "Permintaan blokir ini sudah menunggu persetujuan Developer",
          });
        }
        const dibuat = await rows("staff_requests", {
          method: "POST",
          headers: REPR,
          body: JSON.stringify({
            kind: "ban",
            target_id: userId,
            target_name: namaTampil(target[0]),
            target_email: String(target[0].email ?? "").toLowerCase(),
            target_public_id: String(target[0].public_id ?? ""),
            target_avatar: String(proxyAvatar(target[0].avatar_url) ?? ""),
            reason,
            payload: { until_ms: until, reason },
            requested_by: who.sub,
            requested_by_name: who.name || who.email,
          }),
        });
        await kabarkanPermintaanBaru(who, "ban", namaTampil(target[0]), reason);
        return ok({
          ok: true,
          pending: true,
          request_id: dibuat[0]?.id ?? "",
          message: "Permintaan blokir dikirim. Menunggu persetujuan Developer.",
        });
      }

      await rows("bans?on_conflict=user_id", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({
          user_id: userId,
          email: String(target[0].email ?? "").toLowerCase(),
          name: target[0].name ?? "",
          reason,
          until_ms: until,
          banned_by: who.email,
        }),
      });
      lupakanCacheBan();
      return ok({ ok: true, user_id: userId, until_ms: until, reason });
    }

    /** Cabut pemblokiran, termasuk sebelum waktunya habis. */
    if (path === "/bans" && method === "DELETE") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(who))) {
        return fail(403, "Hanya Developer Utama yang boleh mencabut pemblokiran");
      }
      const userId = String(payload.user_id ?? "").trim();
      if (!userId) return fail(400, "user_id wajib");

      // Admin biasa: pencabutan blokir juga harus disetujui Developer utama.
      if (!(await bolehLangsung(who))) {
        const target = await rows(
          `users?select=id,email,name,username,avatar_url,public_id&id=eq.${enc(userId)}&limit=1`,
        );
        const sudah = await rows(
          `staff_requests?select=id&kind=eq.unban&status=eq.pending&target_id=eq.${enc(userId)}&limit=1`,
        );
        if (sudah.length) {
          return ok({
            ok: true,
            pending: true,
            request_id: sudah[0].id,
            message: "Permintaan pencabutan blokir ini sudah menunggu persetujuan Developer",
          });
        }
        const dibuat = await rows("staff_requests", {
          method: "POST",
          headers: REPR,
          body: JSON.stringify({
            kind: "unban",
            target_id: userId,
            target_name: target.length ? namaTampil(target[0]) : "",
            target_email: target.length ? String(target[0].email ?? "").toLowerCase() : "",
            target_public_id: target.length ? String(target[0].public_id ?? "") : "",
            target_avatar: target.length ? String(proxyAvatar(target[0].avatar_url) ?? "") : "",
            reason: "",
            payload: {},
            requested_by: who.sub,
            requested_by_name: who.name || who.email,
          }),
        });
        await kabarkanPermintaanBaru(
          who,
          "unban",
          target.length ? namaTampil(target[0]) : "pengguna",
        );
        return ok({
          ok: true,
          pending: true,
          request_id: dibuat[0]?.id ?? "",
          message: "Permintaan pencabutan blokir dikirim. Menunggu persetujuan Developer.",
        });
      }

      await rows(`bans?user_id=eq.${enc(userId)}`, { method: "DELETE" });
      lupakanCacheBan();
      return ok({ ok: true, user_id: userId });
    }

    /* ------------------------------------------------------------------- mute pengguna ---- */

    /** Cek status mute sendiri, atau cek pengguna lain (khusus Admin & Developer Utama). */
    if (path === "/mute-status" && method === "GET") {
      const who = await identify(req, q.get("sub") ?? undefined, q.get("email") ?? undefined);
      if (!who) return fail(401, "Login Google diperlukan");
      const targetParam = String(q.get("user_id") ?? "").trim();
      let targetId = who.sub;
      if (targetParam && targetParam !== who.sub) {
        if (!(await bolehPanelAdmin(who))) {
          return fail(403, "Hanya Admin atau Developer Utama yang boleh memeriksa mute pengguna lain");
        }
        targetId = targetParam;
      }
      const m = await statusMutePengguna(targetId);
      if (!m) {
        return ok({ muted: false, user_id: targetId, reason: "", until_ms: 0, muted_by: "" });
      }
      return ok({
        muted: true,
        user_id: m.user_id,
        reason: m.reason,
        until_ms: m.until_ms,
        muted_by: m.muted_by,
      });
    }

    /** Daftar pengguna yang sedang di-mute (Admin & Developer Utama). */
    if (path === "/mutes" && method === "GET") {
      const who = await identify(req, q.get("sub") ?? undefined, q.get("email") ?? undefined);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Admin atau Developer Utama yang boleh melihat daftar mute");
      }
      await siapkanSkemaMute();
      const t = sqldWajib();
      const kini = Date.now();
      await t.sql([{ sql: "DELETE FROM user_mutes WHERE until_ms <= ?", args: [kini] }]).catch(() => {});
      const [daftar] = await t.sql([{
        sql: "SELECT user_id, email, name, reason, until_ms, muted_by, created_at FROM user_mutes WHERE until_ms > ? ORDER BY created_at DESC LIMIT 500",
        args: [kini],
      }]);
      // deno-lint-ignore no-explicit-any
      return ok((daftar as any[]).map((r) => ({
        user_id: String(r.user_id ?? ""),
        email: String(r.email ?? ""),
        name: String(r.name ?? ""),
        reason: String(r.reason ?? ""),
        until_ms: Number(r.until_ms ?? 0),
        muted_by: String(r.muted_by ?? ""),
        created_at: ms(r.created_at),
        active: Number(r.until_ms ?? 0) > kini,
      })));
    }

    /** Mute pengguna (Admin & Developer Utama, langsung aktif tanpa persetujuan). */
    if (path === "/mutes" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Admin atau Developer Utama yang boleh me-mute pengguna");
      }
      const userId = String(payload.user_id ?? "").trim();
      if (!userId) return fail(400, "user_id wajib");
      const reason = String(payload.reason ?? "").trim().slice(0, 240);

      const target = await rows(
        `users?select=id,email,name,username,role,is_developer&id=eq.${enc(userId)}&limit=1`,
      );
      if (!target.length) return fail(404, "Pengguna tidak ditemukan");
      const targetEmail = String(target[0].email ?? "").trim().toLowerCase();
      const actorIsDevUtama = await bolehPanel(who);

      if (OWNER_EMAILS.has(targetEmail)) {
        return fail(400, "Akun Developer Utama tidak bisa di-mute");
      }
      if (String(target[0].id) === String(who.sub)) {
        return fail(400, "Kamu tidak bisa me-mute akunmu sendiri");
      }
      if (!actorIsDevUtama && (target[0].role === "admin" || target[0].is_developer === true)) {
        return fail(403, "Hanya Developer Utama yang bisa me-mute admin lain");
      }

      const kini = Date.now();
      let untilMs = 0;
      const rawUntil = Number(payload.until_ms ?? 0);
      const rawDurationMs = Number(payload.duration_ms ?? 0);
      const rawDuration = Number(payload.duration ?? 0);
      const rawUnit = String(payload.unit ?? "menit").trim().toLowerCase();

      if (Number.isFinite(rawUntil) && rawUntil > kini) {
        untilMs = Math.floor(rawUntil);
      } else if (Number.isFinite(rawDurationMs) && rawDurationMs > 0) {
        untilMs = kini + Math.floor(rawDurationMs);
      } else if (Number.isFinite(rawDuration) && rawDuration > 0) {
        const faktor =
          rawUnit === "hari" || rawUnit === "day" || rawUnit === "days" || rawUnit === "d"
            ? 86_400_000
            : rawUnit === "jam" || rawUnit === "hour" || rawUnit === "hours" || rawUnit === "h"
            ? 3_600_000
            : 60_000;
        untilMs = kini + Math.floor(rawDuration * faktor);
      } else {
        return fail(400, "Durasi mute wajib diisi (menit, jam, atau hari)");
      }

      const maksMs = 365 * 86_400_000;
      if (untilMs - kini < 60_000) untilMs = kini + 60_000;
      if (untilMs - kini > maksMs) untilMs = kini + maksMs;

      await siapkanSkemaMute();
      const t = sqldWajib();
      const oleh = who.name || who.email || "Developer";
      const sekarang = new Date().toISOString();
      await t.sql([{
        sql: `INSERT INTO user_mutes (user_id, email, name, reason, until_ms, muted_by, created_at)
              VALUES (?, ?, ?, ?, ?, ?, ?)
              ON CONFLICT(user_id) DO UPDATE SET
                email = excluded.email,
                name = excluded.name,
                reason = excluded.reason,
                until_ms = excluded.until_ms,
                muted_by = excluded.muted_by,
                created_at = excluded.created_at`,
        args: [userId, targetEmail, namaTampil(target[0]), reason, untilMs, oleh, sekarang],
      }]);

      const sisaLabel = formatSisaMute(untilMs - kini);
      void pushKeUser(
        userId,
        "Akunmu di-mute sementara",
        `Chat & komentar dikunci selama ${sisaLabel}.` + (reason ? ` Alasan: ${reason}` : ""),
        { jenis: "mute", event_id: `mute:${userId}:${untilMs}` },
      ).catch(() => {});

      return ok({
        ok: true,
        muted: true,
        user_id: userId,
        until_ms: untilMs,
        reason,
        muted_by: oleh,
      });
    }

    /** Cabut mute pengguna (Admin & Developer Utama). */
    if (path === "/mutes" && method === "DELETE") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Admin atau Developer Utama yang boleh mencabut mute");
      }
      const userId = String(payload.user_id ?? "").trim();
      if (!userId) return fail(400, "user_id wajib");
      await siapkanSkemaMute();
      const t = sqldWajib();
      await t.sql([{ sql: "DELETE FROM user_mutes WHERE user_id = ?", args: [userId] }]);
      void pushKeUser(
        userId,
        "Mute akunmu dicabut",
        "Kamu sudah bisa berkomentar dan mengirim chat kembali.",
        { jenis: "unmute", event_id: `unmute:${userId}:${Math.floor(Date.now() / 60000)}` },
      ).catch(() => {});
      return ok({ ok: true, user_id: userId });
    }

    /* --------------------------------------------------------------------------- pengguna ---- */

    /**
     * Daftar pengguna aplikasi — **khusus pemilik**.
     *
     * Dipakai panel pemilik untuk memulai percakapan pribadi dengan pengguna mana pun, bukan
     * hanya menunggu mereka mengirim pesan lebih dulu. Admin biasa tidak bisa mengaksesnya.
     */
    if (path === "/users" && method === "GET") {
      const who = await identify(req, q.get("sub"), q.get("email"));
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Developer atau Admin yang boleh melihat daftar pengguna");
      }
      const cari = String(q.get("q") ?? "").trim().toLowerCase();
      // Admin biasa tidak menerima alamat email pengguna. Panel Admin memilih akun lewat
      // nama/username/ID publik, jadi email tidak dibutuhkan — dan tidak boleh ikut terbaca.
      const lengkap = await bolehLangsung(who);
      const found = await rows(
        "users?select=id,public_id,email,name,username,avatar_url,role,created_at,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style&order=created_at.desc&limit=500",
      );
      const daftar = (found as any[])
        // Akun sendiri tidak ikut ditampilkan: daftar ini dipakai untuk memilih akun yang akan
        // dijadikan admin atau diblokir, dan menyertakan diri sendiri hanya membuat salah pilih.
        .filter((r) => String(r.id) !== who.sub)
        .map((r) => ({
          id: r.id,
          public_id: r.public_id ?? "",
          email: lengkap ? (r.email ?? "") : "",
          // Nama tampilan yang berlaku (username bila ada) — bukan nama akun Google, supaya
          // pencarian akun menampilkan nama yang sama dengan di chat dan profil.
          name: namaTampil(r) || String(r.email ?? "").split("@")[0],
          username: r.username ?? "",
          avatar_url: proxyAvatar(r.avatar_url),
          role: resolveRole(r.email, r.role),
          is_owner: OWNER_EMAILS.has(String(r.email ?? "").trim().toLowerCase()),
          tag: r.tag ?? "",
          is_developer: isDeveloperRow(r),
          dev_tag_style: r.dev_tag_style ?? "",
          admin_tag_style: r.admin_tag_style ?? "",
          avatar_frame: bingkaiSah(r),
          leader_level_rank: Number(r.leader_level_rank) || 0, premium_aktif: premiumAktifDari(r.premium_until), premium_tag_style: r.premium_tag_style ?? "",
          leader_donor_rank: Number(r.leader_donor_rank) || 0, leader_giveaway_rank: Number(r.leader_giveaway_rank) || 0,
        }))
        .filter((u) =>
          !cari ||
          String(u.name).toLowerCase().includes(cari) ||
          String(u.username ?? "").toLowerCase().includes(cari) ||
          String(u.public_id ?? "").toLowerCase().includes(cari) ||
          String(u.email).toLowerCase().includes(cari)
        );
      return ok(daftar);
    }

    /* ------------------------------------------------------------------------kotak masuk ---- */

    /** Satu baris pesan untuk aplikasi. `created_at` selalu angka (epoch ms). */
    // deno-lint-ignore no-explicit-any
    const mapInbox = (r: any) => ({
      id: r.id,
      kind: r.kind ?? "system",
      title: r.title ?? "",
      body: proksikanGambar(r.body ?? ""),
      edited: !!r.edited_at,
      ref_id: r.ref_id ?? "",
      ref_slug: r.ref_slug ?? "",
      from_id: r.from_id ?? "",
      from_name: r.from_name ?? "",
      from_avatar: r.from_avatar ?? "",
      from_avatar_frame: r.from_avatar_frame ?? "",
      reply_id: r.reply_id ?? "",
      reply_preview: rapikanCuplikan(r.reply_preview),
      from_role: r.from_role ?? "",
      from_email: r.from_email ?? "",
      from_tag: r.from_tag ?? "",
      // Identitas pengirim selengkap author Chat Global, supaya chat
      // pribadi menampilkan bingkai avatar, centang, tag peran, public
      // id, dan badge clan yang sama.
      from_public_id: r.from_public_id ?? "",
      from_is_developer: !!r.from_is_developer,
      from_is_owner: !!r.from_is_owner,
      from_dev_tag_style: r.from_dev_tag_style ?? "",
      from_admin_tag_style: r.from_admin_tag_style ?? "",
      from_premium_aktif: !!r.from_premium_aktif,
      from_clan_id: r.from_clan_id ?? "",
      from_clan_tag: r.from_clan_tag ?? "",
      from_clan_tier: r.from_clan_tier ?? "",
      from_clan_color: r.from_clan_color ?? "",
      from_clan_emblem: r.from_clan_emblem ?? "",
      is_read: !!r.is_read,
      created_at: ms(r.created_at),
    });

    /**
     * Isi `from_name`/`from_avatar`/`from_role` pada baris kotak masuk dari tabel `users`.
     *
     * Baris pesan menyimpan salinan nama saat pesan dibuat. Salinan itu bisa basi (mis. pengguna
     * belum mengisi nama, atau sudah mengubahnya), dan itulah sebabnya daftar percakapan pernah
     * menampilkan "Pengguna". Sekarang sumber kebenarannya tabel pengguna.
     */
    // deno-lint-ignore no-explicit-any
    async function lengkapiPengirim(baris: any[], sertakanEmail = false): Promise<void> {
      const id = [...new Set(baris.map((r) => String(r?.from_id ?? "")).filter(Boolean))];
      if (!id.length) return;
      const daftar = await rows(
        `users?select=id,public_id,email,name,username,avatar_url,role,tag,avatar_frame,is_developer,dev_tag_style,admin_tag_style,premium_until&id=in.(${id.map((v) => enc(v)).join(",")})`,
      );
      // deno-lint-ignore no-explicit-any
      const peta = new Map<string, any>((daftar as any[]).map((u) => [String(u.id), u]));
      for (const r of baris) {
        const u = peta.get(String(r.from_id ?? ""));
        if (!u) continue;
        r.from_name = namaTampil(u);
        r.from_avatar = proxyAvatar(u.avatar_url || r.from_avatar || "");
        r.from_avatar_frame = bingkaiSah(u);
        r.from_role = resolveRole(u.email, u.role);
        // Email lawan bicara hanya dibuka untuk Developer. Pengguna biasa cukup tahu nama &
        // fotonya — alamat email orang lain bukan informasi yang perlu disebar.
        r.from_email = "";  // alamat email tidak pernah dibuka ke orang lain
        r.from_tag = u.tag ?? "";
        r.from_public_id = u.public_id ?? "";
        r.from_is_developer = isDeveloperRow(u);
        r.from_is_owner = OWNER_EMAILS.has(String(u.email ?? "").trim().toLowerCase());
        r.from_dev_tag_style = u.dev_tag_style ?? "";
        r.from_admin_tag_style = u.admin_tag_style ?? "";
        r.from_premium_aktif = premiumAktifDari(u.premium_until);
        const badgeClan = badgeClanDari(u.id) as {
          clan_id?: string;
          clan_tag?: string;
          clan_tier?: string;
          clan_color?: string;
          clan_emblem?: string;
        };
        r.from_clan_id = badgeClan.clan_id ?? "";
        r.from_clan_tag = badgeClan.clan_tag ?? "";
        r.from_clan_tier = badgeClan.clan_tier ?? "";
        r.from_clan_color = badgeClan.clan_color ?? "";
        r.from_clan_emblem = badgeClan.clan_emblem ?? "";
      }
    }

    /** Sub pemilik pertama yang punya baris di `users` — tujuan chat dari pengguna biasa. */
    async function ownerIdentity(): Promise<{ sub: string; name: string; avatar: string } | null> {
      const daftar = [...OWNER_EMAILS];
      const found = await rows(
        `users?select=id,name,avatar_url,email&role=eq.admin&order=created_at.asc&limit=50`,
      );
      // deno-lint-ignore no-explicit-any
      for (const r of found as any[]) {
        if (daftar.includes(String(r.email ?? "").trim().toLowerCase())) {
          return { sub: String(r.id), name: r.name || "Gxyenn", avatar: r.avatar_url ?? "" };
        }
      }
      return null;
    }

    /** Kunci percakapan: pasangan id yang diurutkan, jadi kedua arah memakai kunci yang sama. */
    const threadKey = (a: string, b: string) => (a < b ? `${a}|${b}` : `${b}|${a}`);

    // Daftar notifikasi TIDAK lagi disimpan/dibaca dari server: isi
    // lonceng murni penyimpanan lokal perangkat. Server hanya mengirim
    // push peristiwa (FCM) dan endpoint deteksi ringan (balasan komentar,
    // permintaan teman/afinitas) yang hasilnya ditulis app ke lokal.

    // Satu percakapan utuh dengan seseorang (kedua arah).
    if (path === "/inbox/thread" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const lawan = String(q.get("with") ?? "");
      if (!lawan) return fail(400, "Parameter with wajib");
      if (!(await idTeman(me.sub)).has(lawan)) return fail(403, "Kalian harus berteman untuk membuka chat pribadi.");
      const found = await rows(
        // Dicari lewat pasangan pengirim–penerima (bukan `thread_key`): kunci itu bisa berbeda untuk
        // pesan lama yang dibuat dengan id yang berlainan, dan itulah yang membuat percakapan
        // kadang kosong padahal daftar Chat Manager menampilkannya.
        `inbox?or=(and(user_id.eq.${enc(me.sub)},from_id.eq.${enc(lawan)}),and(user_id.eq.${enc(lawan)},from_id.eq.${enc(me.sub)}))` +
          "&select=*&order=created_at.desc&limit=200",
      );
      // Masukan (`feedback`) memakai `thread_key` yang sama dengan percakapan biasa, tetapi
      // TIDAK pernah ditampilkan di percakapan: bagi pengguna, masukan mereka tidak boleh
      // muncul di chat dengan Developer — masukan hanya terbaca di daftar **System**
      // (lihat /system/feedback). Balasan lanjutan (kind = "chat") tetap tampil normal di
      // kedua sisi, jadi percakapan setelah masukan tetap bisa berlanjut.
      // Diambil dari yang TERBARU (supaya percakapan panjang tidak kehilangan pesan baru),
      // lalu dibalik ke urutan naik.
      // Chat pribadi berumur lebih dari 3 hari sudah kedaluwarsa: tidak ditampilkan lagi
      // walau sapuan permanennya belum sempat berjalan.
      void sapuKedaluwarsaChat().catch(() => {});
      const batasKedaluwarsa = Date.now() - KEDALUWARSA_CHAT_MS;
      const tampil = (found as any[]).filter((r) =>
        r.kind !== "feedback" &&
        !(r.kind === "chat" && ms(r.created_at) < batasKedaluwarsa)
      ).reverse();
      await lengkapiPengirim(tampil, false);
      return ok(tampil.map(mapInbox));
    }

    /**
     * Ringkasan percakapan untuk **satu pengguna**: satu baris per lawan bicara.
     *
     * Dipakai bersama oleh `/chat/threads` dan `/inbox/threads` supaya Chat Manager (untuk semua
     * pengguna) dan panel Developer menampilkan angka yang sama persis.
     */
    async function ringkasPercakapan(me: Identity) {
      // Email orang lain hanya dibuka untuk Developer — pengguna biasa cukup tahu nama,
      // username, dan fotonya.
      const bolehEmail = false;
      const teman = await idTeman(me.sub);
      // `feedback` ikut dibaca supaya Developer melihat masukan pengguna di Chat Manager.
      // Bagi pengirimnya sendiri, baris itu disaring keluar di bawah — masukan bukan percakapan
      // yang perlu dilihat pengguna.
      const found = await rows(
        `inbox?kind=in.(chat,feedback)&or=(user_id.eq.${enc(me.sub)},from_id.eq.${enc(me.sub)})` +
          "&select=user_id,from_id,from_name,from_avatar,body,created_at,is_read,kind" +
          "&order=created_at.desc&limit=500",
      );

      // Nama lawan bicara diambil dari tabel pengguna (bukan dari salinan di baris pesan, yang
      // bisa basi) — inilah yang memperbaiki daftar percakapan yang tampil "Pengguna".
      // deno-lint-ignore no-explicit-any
      const lawanIds = [...new Set((found as any[]).map((r) =>
        String(r.from_id && r.from_id !== me.sub ? r.from_id : r.user_id)
      ).filter((v) => v && v !== me.sub))];
      // deno-lint-ignore no-explicit-any
      const profilPeta = new Map<string, any>();
      if (lawanIds.length) {
        const profil = await rows(
        `users?select=id,public_id,email,name,username,avatar_url,role,tag,avatar_frame,is_developer,dev_tag_style,admin_tag_style,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style,last_seen_at&id=in.(${lawanIds.map((v) => enc(v)).join(",")})`,
        );
        // deno-lint-ignore no-explicit-any
        for (const u of profil as any[]) profilPeta.set(String(u.id), u);
      }

      // Satu baris per lawan bicara: pesan terbaru menang, plus jumlah yang belum dibaca.
      // deno-lint-ignore no-explicit-any
      const peta = new Map<string, any>();
      // deno-lint-ignore no-explicit-any
      for (const r of found as any[]) {
        const lawan = String(r.from_id && r.from_id !== me.sub ? r.from_id : r.user_id);
        if (r.kind !== "feedback" && !teman.has(lawan)) continue;
        // Chat pribadi kedaluwarsa (>3 hari) tidak lagi membentuk daftar percakapan.
        if (r.kind === "chat" && ms(r.created_at) < Date.now() - KEDALUWARSA_CHAT_MS) continue;
        // Masukan (`feedback`) TIDAK pernah tampil di daftar percakapan — siapa pun pemanggilnya.
        // Bagi Developer, masukan terkumpul di percakapan **System** (lihat /system/feedback);
        // bagi pengirim, masukannya tidak boleh terlihat sebagai "chat dengan Developer".
        if (r.kind === "feedback") continue;
        if (!lawan || lawan === me.sub) continue;
        const u = profilPeta.get(lawan);
        const ada = peta.get(lawan);
        if (!ada) {
          peta.set(lawan, {
            id: lawan,
            public_id: u?.public_id ?? null,
            name: namaTampil(u),
            username: u?.username ?? "",
            avatar_url: proxyAvatar(u?.avatar_url),
            email: bolehEmail ? (u?.email ?? "") : "",
            role: resolveRole(u?.email, u?.role),
            tag: u?.tag ?? "",
            avatar_frame: bingkaiSah(u),
            leader_level_rank: Number(u?.leader_level_rank) || 0, premium_aktif: premiumAktifDari(u?.premium_until), premium_tag_style: u?.premium_tag_style ?? "",
            leader_donor_rank: Number(u?.leader_donor_rank) || 0, leader_giveaway_rank: Number(u?.leader_giveaway_rank) || 0,
            is_developer: u ? isDeveloperRow(u) : false,
            dev_tag_style: u?.dev_tag_style ?? "",
            admin_tag_style: u?.admin_tag_style ?? "",
            online: sedangOnline(u?.last_seen_at),
            kind: r.kind === "feedback" ? "feedback" : "chat",
            last: proksikanGambar(r.body ?? ""),
            last_at: ms(r.created_at),
            unread: r.user_id === me.sub && !r.is_read ? 1 : 0,
          });
        } else {
          // Label `feedback` selalu menang atas `chat` biasa supaya Developer tidak melewatkannya.
          if (r.kind === "feedback") ada.kind = "feedback";
          if (r.user_id === me.sub && !r.is_read) ada.unread += 1;
        }
      }
      return [...peta.values()].sort((a, b) => b.last_at - a.last_at);
    }

    // Chat Manager (semua pengguna): daftar percakapan pribadiku. `/inbox/threads` dipertahankan
    // sebagai nama lama supaya panel Developer yang sudah ada tetap bekerja.
    if ((path === "/chat/threads" || path === "/inbox/threads") && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      return ok(await ringkasPercakapan(me));
    }

    /**
     * Jumlah yang belum dibaca, dipisah per jenis.
     *
     * Dipakai aplikasi untuk lonceng (komentar), ikon Chat, dan popup chat mengambang
     * (percakapan pribadi + pengumuman + chat global).
     */
    if (path === "/chat/unread" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      // Balasan komentar tidak lagi dihitung di sini.
      //
      // Angkanya dulu diambil dari tabel `inbox`, padahal balasan baru tidak lagi ditulis ke sana;
      // sisa baris lamanya pun tidak pernah bisa ditandai terbaca lagi oleh aplikasi (penandaannya
      // sekarang lokal). Kalau tetap dihitung, angkanya akan tertahan di atas nol selamanya dan
      // memunculkan lencana hantu. Aplikasi menghitung lonceng komentar dari daftar lokalnya
      // sendiri, jadi nilai 0 di sini memang yang benar.
      const komentar: { id?: unknown }[] = [];
      const teman = await idTeman(me.sub);
      const dm = await rows(
        `inbox?user_id=eq.${enc(me.sub)}&kind=eq.chat&is_read=eq.false&select=id,from_id&limit=500`,
      );
      // deno-lint-ignore no-explicit-any
      const unreadDm = (dm as any[]).filter((r) => teman.has(String(r.from_id))).length;
      // Masukan yang belum dibaca ikut dihitung **hanya untuk Developer** — pengguna tidak pernah
      // melihat percakapan itu, jadi tidak boleh muncul sebagai badge di HP-nya.
      let masukan = 0;
      if (await bolehPanel(me)) {
        const fb = await rows(
          `inbox?user_id=eq.${enc(me.sub)}&kind=eq.feedback&is_read=eq.false&select=id&limit=200`,
        );
        masukan = fb.length;
      }
      // Chat global & pengumuman: pesan yang lebih baru daripada penanda "sudah dibaca" milik pengguna.
      let announcement = 0;
      let globalChat = 0;
      try {
        const rooms = await rows("global_rooms?select=id,kind&is_active=eq.true&limit=50");
        const peta = await petaBacaGlobal(me.sub);
        // deno-lint-ignore no-explicit-any
        for (const room of rooms as any[]) {
          const sejak = peta.get(String(room.id)) ?? "1970-01-01T00:00:00Z";
          const belum = await rows(
            `global_messages?room_id=eq.${enc(String(room.id))}&deleted_at=is.null&created_at=gt.${enc(sejak)}` +
              `&user_id=neq.${enc(me.sub)}&select=id&limit=200`,
          );
          if (room.kind === "announcement") announcement += belum.length;
          else globalChat += belum.length;
        }
      } catch {
        announcement = 0;
        globalChat = 0;
      }
      return ok({
        comments: komentar.length,
        dm: unreadDm + masukan,
        global: announcement,
        announcement,
        global_chat: globalChat,
      });
    }

    /**
     * Cari orang untuk diajak chat — berdasarkan nama, username, email, atau id.
     *
     * Terbuka untuk semua pengguna yang sudah masuk (bukan hanya Developer), karena chat
     * antar-pengguna memang fiturnya. Yang tidak dibuka: seluruh direktori dalam satu tarikan —
     * hasilnya selalu dibatasi (20 akun terbaru tanpa kata kunci, 40 saat mencari), jadi tidak ada
     * yang bisa mengunduh daftar pengguna hanya dengan membuka layar.
     */
    if (path === "/chat/search" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      await siapkanSkemaHandle().catch((e) => {
        console.error("[kyora] skema handle gagal:", (e as Error).message);
      });
      const mentah = String(q.get("q") ?? "").trim().toLowerCase();
      const kolom =
        "id,public_id,email,name,username,handle,avatar_url,role,tag,avatar_frame,is_developer,dev_tag_style,admin_tag_style,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style,affinity_requests_enabled,last_seen_at,created_at";
      const bukanSaya = `&id=neq.${enc(me.sub)}`;
      // Aturan cari (Chat Manager):
      //  • angka saja ("1", "ID 1", "#1") → ID publik PERSIS. Ketik 1 = akun ber-ID 1 saja,
      //    tidak ikut menampilkan 10, 21, 100, dst. Tidak ada = hasil kosong.
      //  • teks / "@nama" → @username (handle) — BUKAN nama tampilan. Handle persis menang;
      //    kalau tidak ada yang persis, handle yang diawali teks itu.
      //  • email persis hanya untuk akun Developer Utama (dipakai kartu "Hubungi Developer").
      //  • kosong → akun yang terakhir aktif.
      // Dulu semua dicocokkan "mengandung" pada 200 akun terakhir aktif, termasuk nama tampilan,
      // sehingga ID 1 memunculkan banyak akun lain dan @username tidak bisa dicari.
      // deno-lint-ignore no-explicit-any
      let found: any[] = [];
      const idPublik = mentah.replace(/^(id\s*[:#]?\s*|#)/, "");
      if (!mentah) {
        found = await rows(
          `users?select=${kolom}${bukanSaya}&order=last_seen_at.desc.nullslast,created_at.desc&limit=20`,
        );
      } else if (/^\d{1,12}$/.test(idPublik)) {
        found = await rows(`users?select=${kolom}&public_id=eq.${enc(idPublik)}${bukanSaya}&limit=1`);
      } else if (/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(mentah)) {
        found = OWNER_EMAILS.has(mentah)
          ? await rows(`users?select=${kolom}&email=eq.${enc(mentah)}${bukanSaya}&limit=1`)
          : [];
      } else {
        const handle = mentah.replace(/^@+/, "").replace(/[^a-z0-9]/g, "").slice(0, 20);
        if (handle) {
          found = await rows(`users?select=${kolom}&handle=eq.${enc(handle)}${bukanSaya}&limit=1`);
          if (!found.length) {
            found = await rows(
              `users?select=${kolom}&handle=ilike.${enc(handle + "*")}${bukanSaya}&order=handle.asc&limit=40`,
            );
          }
        }
      }
      const teman = found.length ? await idTeman(me.sub) : new Set<string>();
      return ok(found.map((u) => ({
        id: u.id,
        public_id: u.public_id ?? null,
        email: "",
        name: namaTampil(u),
        username: u.username ?? "",
        handle: u.handle ?? "",
        avatar_url: u.avatar_url ?? "",
        role: resolveRole(u.email, u.role),
        tag: u.tag ?? "",
        is_developer: isDeveloperRow(u),
        dev_tag_style: u.dev_tag_style ?? "",
        admin_tag_style: u.admin_tag_style ?? "",
        avatar_frame: bingkaiSah(u),
        leader_level_rank: Number(u.leader_level_rank) || 0, premium_aktif: premiumAktifDari(u.premium_until), premium_tag_style: u.premium_tag_style ?? "",
        leader_donor_rank: Number(u.leader_donor_rank) || 0, leader_giveaway_rank: Number(u.leader_giveaway_rank) || 0,
        affinity_requests_enabled: u.affinity_requests_enabled !== false,
        is_friend: teman.has(String(u.id)),
      })));
    }

    /* ---------------------------------------------------------------------- pertemanan ---- */
    if (path === "/friends" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const found = await rows(
        `friendships?select=*&or=(requester_id.eq.${enc(me.sub)},addressee_id.eq.${enc(me.sub)})&order=created_at.desc&limit=500`,
      );
      // deno-lint-ignore no-explicit-any
      const daftar = found as any[];
      const users = await penggunaAfinitas(daftar.map((r) =>
        String(r.requester_id) === me.sub ? String(r.addressee_id) : String(r.requester_id)
      ));
      const mapped = daftar.map((r) => bentukTeman(r, me.sub, users));
      return ok({
        incoming: mapped.filter((r) => r.status === "pending" && !r.from_me),
        outgoing: mapped.filter((r) => r.status === "pending" && r.from_me),
        friends: mapped.filter((r) => r.status === "accepted"),
      });
    }

    if (path === "/friends/profile" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(q.get("id") ?? "");
      if (!id) return fail(400, "Parameter id wajib");
      let found = await rows(`users?select=id&id=eq.${enc(id)}&limit=1`);
      if (!found.length && /^\d{1,9}$/.test(id)) found = await rows(`users?select=id&public_id=eq.${enc(id)}&limit=1`);
      if (!found.length) return fail(404, "Pengguna tidak ditemukan");
      const targetId = String(found[0].id);
      if (targetId === me.sub) return ok({ is_friend: false, can_request: false, pair: null });
      const pairRows = await rows(
        `friendships?select=*&or=(and(requester_id.eq.${enc(me.sub)},addressee_id.eq.${enc(targetId)}),` +
          `and(requester_id.eq.${enc(targetId)},addressee_id.eq.${enc(me.sub)}))&order=created_at.desc&limit=1`,
      );
      const pair = pairRows[0] ?? null;
      const users = await penggunaAfinitas([targetId]);
      const accepted = String(pair?.status ?? "") === "accepted";
      const pending = String(pair?.status ?? "") === "pending";
      return ok({
        is_friend: accepted,
        can_request: !pair || (!accepted && !pending),
        pair: pair ? bentukTeman(pair, me.sub, users) : null,
      });
    }

    if (path === "/friends/request" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const target = String(payload.target_id ?? "").trim();
      const result = await rpcJson("kyora_friend_request", { p_actor: me.sub, p_target: target });
      if (!result.ok) return fail(409, String(result.error ?? "Permintaan teman tidak dapat dikirim."));
      await kirimKabarTeman(target, me.sub, String(result.id), "request");
      return ok({ id: String(result.id), status: "pending" });
    }

    if (path === "/friends/decision" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "");
      const accept = payload.accept === true;
      const relation = await rows(`friendships?select=requester_id,addressee_id&id=eq.${enc(id)}&limit=1`);
      const result = await rpcJson("kyora_friend_decision", {
        p_actor: me.sub,
        p_id: id,
        p_accept: accept,
      });
      if (!result.ok) return fail(409, String(result.error ?? "Permintaan teman tidak dapat diproses."));
      if (relation.length) {
        const other = String(relation[0].requester_id) === me.sub
          ? String(relation[0].addressee_id)
          : String(relation[0].requester_id);
        await kirimKabarTeman(other, me.sub, id, accept ? "accepted" : "declined");
      }
      return ok({ status: String(result.status) });
    }

    if (path === "/friends/cancel" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const result = await rpcJson("kyora_friend_cancel", { p_actor: me.sub, p_id: String(payload.id ?? "") });
      if (!result.ok) return fail(409, String(result.error ?? "Permintaan teman tidak dapat dibatalkan."));
      return ok({ status: "cancelled" });
    }

    if (path === "/friends/remove" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const result = await rpcJson("kyora_friend_remove", { p_actor: me.sub, p_id: String(payload.id ?? "") });
      if (!result.ok) return fail(409, String(result.error ?? "Pertemanan tidak dapat dihapus."));
      return ok({ ok: true });
    }

    /* ---------------------------------------------------------------------- afinitas ---- */
    if (path === "/affinity" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const [found, prefs] = await Promise.all([
        rows(`affinity_relationships?select=*&or=(from_user_id.eq.${enc(me.sub)},to_user_id.eq.${enc(me.sub)})&order=created_at.desc&limit=200`),
        rows(`users?select=affinity_public,affinity_requests_enabled&id=eq.${enc(me.sub)}&limit=1`),
      ]);
      // deno-lint-ignore no-explicit-any
      const daftar = found as any[];
      const users = await penggunaAfinitas(daftar.map((r) => String(r.from_user_id) === me.sub ? String(r.to_user_id) : String(r.from_user_id)));
      // deno-lint-ignore no-explicit-any
      const mapped = daftar.map((r) => bentukAfinitas(r, me.sub, users));
      const pref = prefs[0] ?? {};
      return ok({
        public_enabled: pref.affinity_public !== false,
        requests_enabled: pref.affinity_requests_enabled !== false,
        incoming: mapped.filter((r) => r.status === "pending" && !r.from_me),
        outgoing: mapped.filter((r) => r.status === "pending" && r.from_me),
        active: mapped.filter((r) => r.status === "accepted"),
      });
    }

    if (path === "/affinity/profile" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(q.get("id") ?? "");
      if (!id) return fail(400, "Parameter id wajib");
      let found = await rows(`users?select=id,public_id,name,username,avatar_url,role,email,tag,is_developer,avatar_frame,affinity_public,affinity_requests_enabled&id=eq.${enc(id)}&limit=1`);
      if (!found.length && /^\d{1,9}$/.test(id)) {
        found = await rows(`users?select=id,public_id,name,username,avatar_url,role,email,tag,is_developer,avatar_frame,affinity_public,affinity_requests_enabled&public_id=eq.${enc(id)}&limit=1`);
      }
      if (!found.length) return fail(404, "Pengguna tidak ditemukan");
      // deno-lint-ignore no-explicit-any
      const target = found[0] as any;
      const targetId = String(target.id);
      const self = targetId === me.sub;
      const isFriend = !self && (await idTeman(me.sub)).has(targetId);
      const pasangan = `and(from_user_id.eq.${enc(me.sub)},to_user_id.eq.${enc(targetId)}),and(from_user_id.eq.${enc(targetId)},to_user_id.eq.${enc(me.sub)})`;
      const pairRows = await rows(`affinity_relationships?select=*&or=(${pasangan})&order=created_at.desc&limit=1`);
      const pair = pairRows[0] ?? null;
      // deno-lint-ignore no-explicit-any
      let hubungan: any[] = [];
      if (self || target.affinity_public !== false) {
        const rels = await rows(`affinity_relationships?select=*&status=eq.accepted&or=(from_user_id.eq.${enc(targetId)},to_user_id.eq.${enc(targetId)})&order=updated_at.desc&limit=20`);
        // deno-lint-ignore no-explicit-any
        const rowsRel = rels as any[];
        const users = await penggunaAfinitas(rowsRel.map((r) => String(r.from_user_id) === targetId ? String(r.to_user_id) : String(r.from_user_id)));
        hubungan = rowsRel.map((r) => bentukAfinitas(r, targetId, users));
      }
      const lastClosed = await rows(
        `affinity_relationships?select=status,closed_at&or=(${pasangan})&status=in.(declined,ended)&order=closed_at.desc&limit=1`,
      );
      const tutupAt = lastClosed[0]?.closed_at ? Date.parse(String(lastClosed[0].closed_at)) : 0;
      const jeda = tutupAt > Date.now() - 24 * 60 * 60 * 1000;
      const aktif = pair && ["pending", "accepted"].includes(String(pair.status));
      return ok({
        visible: self || target.affinity_public !== false,
        relationships: hubungan,
        pair: pair && (aktif || jeda)
          ? bentukAfinitas(pair, me.sub, new Map([[targetId, target]]))
          : null,
        can_request: isFriend && !aktif && !jeda && target.affinity_requests_enabled !== false,
        request_enabled: target.affinity_requests_enabled !== false,
        is_friend: isFriend,
      });
    }

    if (path === "/affinity/request" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const target = String(payload.target_id ?? "").trim();
      const kind = String(payload.kind ?? "");
      if (!(await idTeman(me.sub)).has(target)) return fail(403, "Berteman dulu sebelum meminta Afinitas.");
      const result = await rpcJson("kyora_affinity_request", { p_actor: me.sub, p_target: target, p_kind: kind });
      if (!result.ok) return fail(409, String(result.error ?? "Permintaan tidak dapat dikirim."));
      await kirimKabarAfinitas(target, me.sub, String(result.id), "request", kind);
      return ok({ id: String(result.id), status: "pending" });
    }

    if (path === "/affinity/decision" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "");
      const accept = payload.accept === true;
      const relation = await rows(`affinity_relationships?select=kind,from_user_id,to_user_id&id=eq.${enc(id)}&limit=1`);
      if (!relation.length) return fail(404, "Permintaan tidak ditemukan.");
      if (accept) {
        const other = String(relation[0].from_user_id) === me.sub
          ? String(relation[0].to_user_id)
          : String(relation[0].from_user_id);
        if (!(await idTeman(me.sub)).has(other)) return fail(403, "Berteman dulu sebelum menerima Afinitas.");
      }
      const result = await rpcJson("kyora_affinity_decide", { p_actor: me.sub, p_id: id, p_accept: accept });
      if (!result.ok) return fail(409, String(result.error ?? "Permintaan tidak dapat diproses."));
      await kirimKabarAfinitas(String(result.other_id), me.sub, id, accept ? "accepted" : "declined", String(relation[0].kind));
      return ok({ status: String(result.status) });
    }

    if (path === "/affinity/cancel" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const result = await rpcJson("kyora_affinity_cancel", { p_actor: me.sub, p_id: String(payload.id ?? "") });
      if (!result.ok) return fail(409, String(result.error ?? "Permintaan tidak dapat dibatalkan."));
      return ok({ status: "cancelled" });
    }

    if (path === "/affinity/end" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "");
      const relation = await rows(`affinity_relationships?select=from_user_id,to_user_id,kind&id=eq.${enc(id)}&limit=1`);
      if (!relation.length) return fail(404, "Hubungan tidak ditemukan.");
      const item = relation[0];
      const other = String(item.from_user_id) === me.sub ? String(item.to_user_id) : String(item.from_user_id);
      const result = await rpcJson("kyora_affinity_end", { p_actor: me.sub, p_id: id });
      if (!result.ok) return fail(409, String(result.error ?? "Hubungan tidak dapat diakhiri."));
      await kirimKabarAfinitas(other, me.sub, id, "ended", String(item.kind));
      return ok({ status: "ended" });
    }

    if (path === "/affinity/preferences" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      if (typeof payload.public !== "boolean" || typeof payload.requests_enabled !== "boolean") {
        return fail(400, "Pilihan visibilitas dan permintaan wajib diisi.");
      }
      const result = await rpcJson("kyora_affinity_preferences", {
        p_actor: me.sub,
        p_public: payload.public,
        p_requests: payload.requests_enabled,
      });
      if (!result.ok) return fail(404, String(result.error ?? "Preferensi tidak dapat disimpan."));
      return ok({ public_enabled: payload.public, requests_enabled: payload.requests_enabled });
    }

    /**
     * Kartu profil publik satu pengguna.
     *
     * Dipakai ketika nama/foto di komentar ditekan: aplikasi menampilkan peran, label, statistik
     * singkat, plus tombol Chat. Email hanya ikut untuk Developer atau pemilik akun itu sendiri —
     * bukan informasi yang perlu dibuka ke semua orang.
     */
    if (path === "/people" && method === "GET") {
      await segarkanTagClan().catch(() => {});
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(q.get("id") ?? "");
      if (!id) return fail(400, "Parameter id wajib");
      // Kolom bio & handle dibuat idempotent; tanpa ini select di bawah gagal di database lama.
      await siapkanSkemaHandle().catch(() => {});
      // `id` boleh berupa id internal (subjek Google) ATAU ID publik 1–9 digit. Pengguna
      // biasanya hanya tahu ID pendeknya, jadi keduanya diterima.
      let found = await rows(
        `users?select=id,public_id,email,name,username,avatar_url,role,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style,background_url,background_blur,background_type,background_scale,background_shift_x,background_shift_y,created_at,last_seen_at,bio,handle&id=eq.${enc(id)}&limit=1`,
      );
      if (!found.length && /^\d{1,9}$/.test(id)) {
        found = await rows(
          `users?select=id,public_id,email,name,username,avatar_url,role,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style,background_url,background_blur,background_type,background_scale,background_shift_x,background_shift_y,created_at,last_seen_at,bio,handle&public_id=eq.${enc(id)}&limit=1`,
        );
      }
      if (!found.length) return fail(404, "Pengguna tidak ditemukan");
      // deno-lint-ignore no-explicit-any
      const u = found[0] as any;
      const bolehEmail = String(u.id) === me.sub;
      // Statistik ringan: jumlah komentar. Datanya sudah ada di database, jadi tidak perlu tabel
      // tambahan hanya untuk satu nomor ini.
      let komentar = 0;
      try {
        const c = await rows(`episode_comments?select=id&user_id=eq.${enc(String(u.id))}&limit=1000`);
        komentar = c.length;
      } catch { /* statistik bersifat tambahan */ }
      // Jumlah teman; -1 bila gagal dihitung (aplikasi menampilkan "-").
      let teman = -1;
      try {
        teman = (await idTeman(String(u.id))).size;
      } catch { /* statistik bersifat tambahan */ }
      return ok({
        friends: teman,
        id: u.id,
        public_id: u.public_id ?? "",
        email: bolehEmail ? (u.email ?? "") : "",
        name: namaTampil(u),
        username: u.username ?? "",
        bio: u.bio ?? "",
        handle: u.handle ?? "",
        avatar_url: proxyAvatar(u.avatar_url),
        role: resolveRole(u.email, u.role),
        tag: u.tag ?? "",
        is_developer: isDeveloperRow(u),
        dev_tag_style: u.dev_tag_style ?? "",
        admin_tag_style: u.admin_tag_style ?? "",
        avatar_frame: bingkaiSah(u),
        leader_level_rank: Number(u.leader_level_rank) || 0, premium_aktif: premiumAktifDari(u.premium_until), premium_tag_style: u.premium_tag_style ?? "",
        leader_donor_rank: Number(u.leader_donor_rank) || 0, leader_giveaway_rank: Number(u.leader_giveaway_rank) || 0,
        background_url: u.background_type === "video"
          ? unproxyAvatar(String(u.background_url ?? ""))
          : proxyAvatar(u.background_url),
        background_blur: u.background_blur === true,
        background_type: u.background_type ?? "image",
        background_scale: Number(u.background_scale ?? 1) || 1,
        background_shift_x: Number(u.background_shift_x ?? 0) || 0,
        background_shift_y: Number(u.background_shift_y ?? 0) || 0,
        is_owner: OWNER_EMAILS.has(String(u.email ?? "").trim().toLowerCase()),
        ...badgeClanDari(u.id),
        created_at: ms(u.created_at),
        last_seen_at: ms(u.last_seen_at),
        // Online = terlihat dalam 75 detik terakhir (klien mengirim ping tiap ±30 detik).
        online: sedangOnline(u.last_seen_at),
        comments: komentar,
      });
    }

    /**
     * Aktivitas publik satu pengguna untuk halaman profil: komentar terbaru dan riwayat tonton.
     *
     * `id` boleh id internal atau ID publik pendek (sama seperti `/people`). Pemilik akun bisa
     * menyembunyikannya lewat `/profile/activity-visibility`; saat disembunyikan, orang lain
     * hanya menerima `visible: false` tanpa isi. Pemilik akun selalu melihat miliknya sendiri.
     *
     * Judul/poster komentar tidak disimpan di tabel komentar, jadi dilengkapi dari riwayat tonton
     * (anime_slug yang sama); bila tidak ada, aplikasi memakai nama dari slug.
     */
    if (path === "/people/activity" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(q.get("id") ?? "");
      if (!id) return fail(400, "Parameter id wajib");
      await siapkanSkemaDonasi();
      let found = await rows(`users?select=id,activity_public&id=eq.${enc(id)}&limit=1`);
      if (!found.length && /^\d{1,9}$/.test(id)) {
        found = await rows(`users?select=id,activity_public&public_id=eq.${enc(id)}&limit=1`);
      }
      if (!found.length) return fail(404, "Pengguna tidak ditemukan");
      // deno-lint-ignore no-explicit-any
      const u = found[0] as any;
      const uid = String(u.id);
      const self = uid === me.sub;
      const publik = u.activity_public !== false;
      if (!self && !publik) {
        return ok({ visible: false, is_public: false, comments: [], history: [] });
      }
      const batas = Math.max(1, Math.min(Math.floor(Number(q.get("limit")) || 40), 100));
      const [komentar, riwayat] = await Promise.all([
        rows(
          `episode_comments?user_id=eq.${enc(uid)}&or=(pinned.is.false,pinned.is.null)` +
            `&select=id,episode_slug,anime_slug,parent_id,body,created_at` +
            `&order=created_at.desc&limit=${batas}`,
        ),
        rows(
          `history?user_id=eq.${enc(uid)}&select=episode_slug,anime_slug,anime_title,` +
            `episode_title,poster,position_ms,duration_ms,updated_at` +
            `&order=updated_at.desc&limit=${batas}`,
        ),
      ]);
      // Lengkapi judul & poster untuk komentar dari riwayat siapa pun (satu baris per anime).
      // deno-lint-ignore no-explicit-any
      const slugAnime = Array.from(new Set((komentar as any[]).map((c) => String(c.anime_slug ?? "")).filter(Boolean)))
        .slice(0, 60);
      // deno-lint-ignore no-explicit-any
      const infoAnime = new Map<string, any>();
      // deno-lint-ignore no-explicit-any
      for (const h of riwayat as any[]) {
        if (h.anime_slug && !infoAnime.has(h.anime_slug)) infoAnime.set(h.anime_slug, h);
      }
      const kurang = slugAnime.filter((s) => !infoAnime.has(s));
      if (kurang.length) {
        try {
          const lain = await rows(
            `history?anime_slug=in.(${kurang.map(enc).join(",")})&anime_title=neq.` +
              `&select=anime_slug,anime_title,poster&limit=200`,
          );
          // deno-lint-ignore no-explicit-any
          for (const h of lain as any[]) {
            if (h.anime_slug && !infoAnime.has(h.anime_slug)) infoAnime.set(h.anime_slug, h);
          }
        } catch { /* judul hanyalah pelengkap */ }
      }
      return ok({
        visible: true,
        is_public: publik,
        // deno-lint-ignore no-explicit-any
        comments: (komentar as any[]).map((c) => {
          const a = infoAnime.get(String(c.anime_slug ?? ""));
          return {
            id: c.id,
            episode_slug: c.episode_slug,
            anime_slug: c.anime_slug ?? "",
            anime_title: a?.anime_title ?? "",
            poster: a?.poster ?? "",
            body: String(c.body ?? "").trim().startsWith("#stk ") ? "Mengirim stiker" : proksikanGambar(c.body ?? ""),
            is_reply: !!c.parent_id,
            created_at: ms(c.created_at),
          };
        }),
        // deno-lint-ignore no-explicit-any
        history: (riwayat as any[]).map((h) => ({ ...h, updated_at: ms(h.updated_at) })),
      });
    }

    /** Pemilik akun menyalakan/mematikan aktivitas publik di profilnya. */
    if (path === "/profile/activity-visibility" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (typeof payload.public !== "boolean") return fail(400, "Field public (boolean) wajib");
      await siapkanSkemaDonasi();
      const baris = await rows(`users?id=eq.${enc(who.sub)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ activity_public: payload.public }),
      });
      if (!baris.length) return fail(404, "Profil tidak ditemukan");
      return ok({ ok: true, is_public: payload.public });
    }

    /* ------------------------------------------------------------ kehadiran (online) ---- */
    // Ping ringan dari aplikasi yang sedang terbuka: hanya memperbarui last_seen_at.
    /* ---------------------------------------------------------------------- level & XP ---- */
    /* ------------------------------------------------------------------- polling ---- */
    /** Hasil polling untuk beberapa pesan sekaligus: jumlah suara per pilihan + pilihanku. */
    if (path === "/global/poll" && method === "GET") {
      await siapkanSkemaPoll();
      const ids = (q.get("ids") ?? "").split(",").map((s) => s.trim()).filter(Boolean).slice(0, 50);
      if (!ids.length) return ok({});
      const me = await identify(req, q.get("sub") ?? undefined);
      const found = await rows(
        `global_poll_votes?select=message_id,user_id,option&message_id=in.(${ids.map((v) => enc(v)).join(",")})`,
      );
      // deno-lint-ignore no-explicit-any
      const hasil: Record<string, { counts: number[]; mine: number }> = {};
      for (const id of ids) hasil[id] = { counts: [0, 0, 0, 0, 0, 0], mine: -1 };
      // deno-lint-ignore no-explicit-any
      for (const v of found as any[]) {
        const h = hasil[v.message_id];
        const o = Number(v.option);
        if (!h || o < 0 || o > 5) continue;
        h.counts[o]++;
        if (me && v.user_id === me.sub) h.mine = o;
      }
      return ok(hasil);
    }

    /** Pilih satu opsi polling. Memilih ulang mengganti pilihan sebelumnya. */
    if (path === "/global/poll/vote" && method === "POST") {
      await siapkanSkemaPoll();
      const payload = await readBody();
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      const msgId = String(payload.message_id ?? "");
      const opsi = Math.floor(Number(payload.option));
      if (!msgId || !(opsi >= 0 && opsi <= 5)) return fail(400, "Pilihan tidak valid");
      const pesan = await rows(`global_messages?select=body,deleted_at&id=eq.${enc(msgId)}&limit=1`);
      // deno-lint-ignore no-explicit-any
      const baris = pesan[0] as any;
      const body = baris && !baris.deleted_at ? String(baris.body ?? "") : "";
      if (!body.startsWith("#poll ")) return fail(404, "Polling tidak ditemukan");
      let jumlah = 0;
      try { jumlah = (JSON.parse(body.slice(6)).o ?? []).length; } catch { /* */ }
      if (opsi >= jumlah) return fail(400, "Pilihan tidak valid");
      await rows("global_poll_votes?on_conflict=message_id,user_id", {
        method: "POST",
        headers: { ...MERGE, "Content-Type": "application/json" },
        body: JSON.stringify({ message_id: msgId, user_id: me.sub, option: opsi, updated_at: new Date().toISOString() }),
      });
      return ok({ ok: true });
    }

    /** Reaksi pengumuman: jumlah per emoji + reaksiku. */
    if (path === "/global/react" && method === "GET") {
      await siapkanSkemaPoll();
      const ids = (q.get("ids") ?? "").split(",").map((s) => s.trim()).filter(Boolean).slice(0, 50);
      if (!ids.length) return ok({});
      const me = await identify(req);
      const found = await rows(
        `global_reactions?select=message_id,user_id,reaction&message_id=in.(${ids.map((v) => enc(v)).join(",")})`,
      );
      const hasil: Record<string, { counts: number[]; mine: number }> = {};
      for (const id of ids) hasil[id] = { counts: [0, 0, 0, 0, 0, 0], mine: -1 };
      // deno-lint-ignore no-explicit-any
      for (const v of found as any[]) {
        const h = hasil[v.message_id];
        const r = Number(v.reaction);
        if (!h || r < 0 || r > 5) continue;
        h.counts[r]++;
        if (me && v.user_id === me.sub) h.mine = r;
      }
      return ok(hasil);
    }

    /** Beri / ganti / cabut (reaction = -1) reaksi pada pengumuman. */
    if (path === "/global/react" && method === "POST") {
      await siapkanSkemaPoll();
      const payload = await readBody();
      const me = await identify(req);
      if (!me) return fail(401, "Login Google diperlukan");
      const msgId = String(payload.message_id ?? "");
      const r = Math.floor(Number(payload.reaction));
      if (!msgId || !(r >= -1 && r <= 5)) return fail(400, "Reaksi tidak valid");
      const [pesan] = await rows(`global_messages?select=room_id,deleted_at&id=eq.${enc(msgId)}&limit=1`);
      // deno-lint-ignore no-explicit-any
      const baris = pesan as any;
      if (!baris || baris.deleted_at) return fail(404, "Pengumuman tidak ditemukan");
      if (r < 0) {
        await rows(`global_reactions?message_id=eq.${enc(msgId)}&user_id=eq.${enc(me.sub)}`, { method: "DELETE" });
      } else {
        await rows("global_reactions?on_conflict=message_id,user_id", {
          method: "POST",
          headers: { ...MERGE, "Content-Type": "application/json" },
          body: JSON.stringify({ message_id: msgId, user_id: me.sub, reaction: r, updated_at: new Date().toISOString() }),
        });
      }
      return ok({ ok: true });
    }

    /* ------------------------------------------------------------------- Kyrstal ---- */
    if (path === "/kyrstal" && method === "GET") {
      await siapkanSkemaKyrstal();
      const me = await identify(req);
      if (!me) return fail(401, "Login Google diperlukan");
      await susulanPremiumUntuk(me.sub);
      // deno-lint-ignore no-explicit-any
      const [k] = await rows<any>(`user_kyrstal?select=saldo,pity,pity_warna,total_didapat&user_id=eq.${enc(me.sub)}&limit=1`);
      // deno-lint-ignore no-explicit-any
      const punya = await rows<any>(`user_borders?select=border_id,jumlah&user_id=eq.${enc(me.sub)}`);
      // deno-lint-ignore no-explicit-any
      const [u] = await rows<any>(`users?select=avatar_frame&id=eq.${enc(me.sub)}&limit=1`);
      // deno-lint-ignore no-explicit-any
      const punyaWarna = await rows<any>(`user_warna_nama?select=warna_id,jumlah&user_id=eq.${enc(me.sub)}`);
      const jumlahWarna = new Map<string, number>(punyaWarna.map((b) => [String(b.warna_id), Number(b.jumlah) || 1]));
      const jumlah = new Map<string, number>(punya.map((b) => [String(b.border_id), Number(b.jumlah) || 1]));
      const pemilik = actorIsOwner(await identify(req));
      // Developer utama: SEMUA border gacha (baru + lama) terbuka. Hanya tampilan/pemasangan —
      // tidak menulis baris `user_borders`, jadi koleksi aslinya tidak berubah.
      if (pemilik) {
        for (const id of SEMUA_BORDER_BISA_DIPASANG) jumlah.set(id, Math.max(jumlah.get(id) ?? 0, 1));
      }
      if (pemilik) {
        for (const id of SEMUA_WARNA_NAMA) jumlahWarna.set(id, Math.max(jumlahWarna.get(id) ?? 0, 1));
      }
      const pity = Number(k?.pity ?? 0);
      const pityWarna = Number(k?.pity_warna ?? 0);
      return ok({
        warna: {
          pity_sisa: Math.max(PITY_WARNA - pityWarna, 0),
          kembali: KEMBALI_WARNA_1,
          terpasang: ambilNc(u?.avatar_frame).slice(3),
          kolam: (Object.keys(KOLAM_WARNA) as RaritasGacha[]).flatMap((r) =>
            KOLAM_WARNA[r].map((id) => ({ id, raritas: r, jumlah: jumlahWarna.get(id) ?? 0 }))
          ),
        },
        tak_terbatas: pemilik,
        saldo: Number(k?.saldo ?? 0),
        total_didapat: Number(k?.total_didapat ?? 0),
        harga_tarik: HARGA_TARIK,
        harga_tarik_10: HARGA_TARIK_10,
        pity_maks: PITY_EPIC,
        pity_sisa: Math.max(PITY_EPIC - pity, 0),
        terpasang: String(u?.avatar_frame ?? ""),
        per_level: (await hadiahLevel()).kyrstalPerLevel,
        premium_per_hari: KYRSTAL_PER_HARI_PREMIUM,
        peluang: PELUANG_BORDER.map(([r]) => ({ raritas: r, persen: 0, // peluang tidak lagi ditampilkan ke pemain
           kembali: KEMBALI_DUPLIKAT_1, kembali_10: KEMBALI_DUPLIKAT_10 })),
        kolam: [
          ...(Object.keys(KOLAM_BORDER) as TingkatBorderGacha[]).flatMap((r) =>
            KOLAM_BORDER[r].map((id) => ({ id, raritas: r as RaritasBorder, jumlah: jumlah.get(id) ?? 0 }))
          ),
          // Mythic & Imortal: tidak bisa ditarik, hanya ditampilkan bila dimiliki.
          ...BORDER_SIMPANAN.flatMap(([r, ids]) =>
            ids.filter((id) => (jumlah.get(id) ?? 0) > 0).map((id) => ({ id, raritas: r, jumlah: jumlah.get(id) ?? 0 }))
          ),
        ],
      });
    }

    /**
     * Susulan bonus Kyrstal untuk pembelian Premium SEBELUM fitur Kyrstal rilis — hanya Developer utama.
     *
     * Dua tahap: tanpa `apply: true` hanya melaporkan (tidak mengubah apa pun). `sebelum` = waktu rilis
     * Kyrstal (ISO); transaksi yang disetujui setelahnya sudah dibayar otomatis, jadi tidak disentuh.
     * Bonus dihitung dari lama paket (hari) — paket harga lama (5k/1 bln, 10k/2 bln, 15k/4 bln) dan
     * harga sekarang sama-sama mengikuti tabel bonus yang sama. Pasangan harga+hari yang tidak cocok
     * dengan daftar mana pun dilewati dan dilaporkan. Aman dijalankan berulang (tiap transaksi sekali).
     */
    if (path === "/kyrstal/susulan-premium" && method === "POST") {
      await siapkanSkemaKyrstal();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!actorIsOwner(who)) return fail(403, "Hanya Developer Utama");
      const apply = payload.apply === true;
      let batas = Date.parse(String(payload.sebelum ?? ""));
      if (!Number.isFinite(batas)) {
        if (apply) return fail(400, "Isi `sebelum` (waktu rilis Kyrstal, ISO) untuk menjalankan susulan");
        const [m] = await dbGift((tx) => tx`SELECT min(updated_at) AS awal FROM public.user_kyrstal`);
        batas = m?.awal ? new Date(m.awal).getTime() : Date.now();
      }
      // deno-lint-ignore no-explicit-any
      const disetujui = await rows<any>(
        "premium_requests?select=id,user_id,package_name,amount,duration_days,created_at,decided_at&status=eq.approved&order=created_at.asc&limit=5000",
      );
      const sudah = new Set<string>(
        (await dbGift((tx) => tx`SELECT request_id FROM public.kyrstal_bonus_premium`)).map((r) => String(r.request_id)),
      );
      const cocok = (a: number, d: number, daftar: Array<[number, number]>) => daftar.some(([x, y]) => x === a && y === d);
      const layak: Array<{ id: string; user_id: string; paket: string; harga: number; hari: number; daftar: string; bonus: number }> = [];
      const dilewati: Array<{ id: string; alasan: string; paket: string; harga: number; hari: number }> = [];
      for (const r of disetujui) {
        const id = String(r.id);
        const waktu = ms(r.decided_at ?? r.created_at);
        const harga = Number(r.amount) || 0;
        const hari = Number(r.duration_days) || 0;
        const paket = String(r.package_name ?? "");
        if (sudah.has(id)) continue;
        if (!(waktu < batas)) continue;
        const lama = cocok(harga, hari, HARGA_PREMIUM_LAMA);
        const kini = cocok(harga, hari, HARGA_PREMIUM_KINI);
        if (!lama && !kini) {
          dilewati.push({ id, alasan: "harga dan lama paket tidak cocok dengan daftar harga lama maupun sekarang", paket, harga, hari });
          continue;
        }
        const bonus = bonusKyrstalPremium(hari);
        if (bonus > 0) layak.push({ id, user_id: String(r.user_id), paket, harga, hari, daftar: lama && kini ? "lama/sekarang" : lama ? "lama" : "sekarang", bonus });
      }
      let diberi = 0;
      if (apply) {
        for (const x of layak) {
          if (await beriBonusPremium(x.id, x.user_id, x.bonus, "susulan").catch(() => false)) diberi++;
        }
      }
      return ok({
        mode: apply ? "dijalankan" : "pratinjau",
        sebelum: new Date(batas).toISOString(),
        transaksi: layak.length,
        pengguna: new Set(layak.map((x) => x.user_id)).size,
        total_kyrstal: layak.reduce((a, x) => a + x.bonus, 0),
        diberi,
        daftar: layak.slice(0, 300),
        dilewati: dilewati.slice(0, 100),
      });
    }

    /** Kirim Kyrstal ke akun mana pun lewat ID publiknya — hanya Developer utama. */
    if (path === "/kyrstal/gift" && method === "POST") {
      await siapkanSkemaKyrstal();
      const payload = await readBody();
      // Tanpa sub/email kiriman klien: hanya sesi atau token Google terverifikasi.
      if (!actorIsOwner(await identify(req))) return fail(403, "Khusus Developer utama");
      const target = String(payload.target ?? "").trim();
      if (!/^\d{1,9}$/.test(target)) return fail(400, "ID tujuan harus angka (maks 9 digit)");
      const jumlah = Number(payload.jumlah);
      if (!Number.isSafeInteger(jumlah) || jumlah < 1 || jumlah > 1_000_000_000_000) {
        return fail(400, "Jumlah harus 1 sampai 1.000.000.000.000");
      }
      // deno-lint-ignore no-explicit-any
      const [u] = await rows<any>(`users?select=id,name,username&public_id=eq.${enc(target)}&limit=1`);
      if (!u) return fail(404, `Akun dengan ID ${target} tidak ditemukan`);
      await tambahKyrstal(String(u.id), jumlah);
      await pushKeUser(String(u.id), "Kamu menerima gift Kyrstal", `${jumlah.toLocaleString("id-ID")} Kyrstal sudah masuk ke akunmu.`, {
        jenis: "gift",
      }).catch(() => {});
      // deno-lint-ignore no-explicit-any
      const [k] = await rows<any>(`user_kyrstal?select=saldo&user_id=eq.${enc(String(u.id))}&limit=1`);
      return ok({ nama: namaTampil(u), saldo: Number(k?.saldo ?? 0) });
    }

    if (path === "/kyrstal/gacha" && method === "POST") {
      await siapkanSkemaKyrstal();
      const payload = await readBody();
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      const n = Number(payload.jumlah) === 10 ? 10 : 1;
      const untukWarna = String(payload.jenis ?? "border") === "warna";
      // Developer utama: Kyrstal tak terbatas. identify(req) tanpa sub/email kiriman klien,
      // jadi hanya sesi atau token Google yang terverifikasi yang lolos.
      const takTerbatas = actorIsOwner(await identify(req));
      const biaya = takTerbatas ? 0 : n === 10 ? HARGA_TARIK_10 : HARGA_TARIK;
      if (untukWarna) {
        // Gacha Warna Nama: harga sama dengan Border, koleksi dan pity sendiri.
        const hw = await dbGift(async (tx) => {
          await tx`INSERT INTO public.user_kyrstal (user_id) VALUES (${me.sub}) ON CONFLICT (user_id) DO NOTHING`;
          const [k] = await tx`SELECT saldo, pity_warna FROM public.user_kyrstal WHERE user_id = ${me.sub} FOR UPDATE`;
          if (Number(k.saldo) < biaya) return { galat: "Kyrstal tidak cukup" };
          let saldo = Number(k.saldo) - biaya;
          let pity = Number(k.pity_warna);
          const punya = new Set<string>(
            (await tx`SELECT warna_id FROM public.user_warna_nama WHERE user_id = ${me.sub}`).map((r) => String(r.warna_id)),
          );
          const keluar: Array<{ id: string; raritas: RaritasGacha; baru: boolean; kembali: number }> = [];
          for (let i = 0; i < n; i++) {
            pity++;
            const raritas = tarikRaritasGacha(pity >= PITY_WARNA);
            if (raritas !== "basic") pity = 0;
            const daftar = KOLAM_WARNA[raritas];
            const id = daftar[Math.min(Math.floor(acak() * daftar.length), daftar.length - 1)];
            const baru = !punya.has(id);
            const sudahKembali = keluar.reduce((a, h) => a + h.kembali, 0);
            const kembali = baru || takTerbatas
              ? 0
              : n === 10 ? Math.min(KEMBALI_WARNA_1, KEMBALI_WARNA_10 - sudahKembali) : KEMBALI_WARNA_1;
            punya.add(id);
            saldo += kembali;
            await tx`
              INSERT INTO public.user_warna_nama (user_id, warna_id) VALUES (${me.sub}, ${id})
              ON CONFLICT (user_id, warna_id) DO UPDATE SET jumlah = public.user_warna_nama.jumlah + 1`;
            keluar.push({ id, raritas, baru, kembali });
          }
          await tx`UPDATE public.user_kyrstal SET saldo = ${saldo}, pity_warna = ${pity}, updated_at = now() WHERE user_id = ${me.sub}`;
          return { keluar, saldo, pity };
        });
        if ("galat" in hw) return fail(400, hw.galat as string);
        return ok({ hasil: hw.keluar, saldo: hw.saldo, pity_sisa: Math.max(PITY_WARNA - hw.pity, 0) });
      }
      const hasil = await dbGift(async (tx) => {
        await tx`INSERT INTO public.user_kyrstal (user_id) VALUES (${me.sub}) ON CONFLICT (user_id) DO NOTHING`;
        const [k] = await tx`SELECT saldo, pity FROM public.user_kyrstal WHERE user_id = ${me.sub} FOR UPDATE`;
        if (Number(k.saldo) < biaya) return { galat: "Kyrstal tidak cukup" };
        let saldo = Number(k.saldo) - biaya;
        let pity = Number(k.pity);
        const punya = new Set<string>(
          (await tx`SELECT border_id FROM public.user_borders WHERE user_id = ${me.sub}`).map((r) => String(r.border_id)),
        );
        const keluar: Array<{ id: string; raritas: TingkatBorderGacha; baru: boolean; kembali: number }> = [];
        for (let i = 0; i < n; i++) {
          pity++;
          const raritas = tarikRaritas(pity >= PITY_EPIC);
          if (raritas !== "basic") pity = 0;
          const daftar = KOLAM_BORDER[raritas];
          const id = daftar[Math.min(Math.floor(acak() * daftar.length), daftar.length - 1)];
          const baru = !punya.has(id);
          const sudahKembali = keluar.reduce((a, h) => a + h.kembali, 0);
          const kembali = baru || takTerbatas
            ? 0
            : n === 10 ? Math.min(KEMBALI_DUPLIKAT_1, KEMBALI_DUPLIKAT_10 - sudahKembali) : KEMBALI_DUPLIKAT_1;
          punya.add(id);
          saldo += kembali;
          await tx`
            INSERT INTO public.user_borders (user_id, border_id) VALUES (${me.sub}, ${id})
            ON CONFLICT (user_id, border_id) DO UPDATE SET jumlah = public.user_borders.jumlah + 1`;
          keluar.push({ id, raritas, baru, kembali });
        }
        await tx`UPDATE public.user_kyrstal SET saldo = ${saldo}, pity = ${pity}, updated_at = now() WHERE user_id = ${me.sub}`;
        return { keluar, saldo, pity };
      });
      if ("galat" in hasil) return fail(400, hasil.galat as string);
      return ok({ hasil: hasil.keluar, saldo: hasil.saldo, pity_sisa: Math.max(PITY_EPIC - hasil.pity, 0) });
    }

    /** Pasang (atau lepas, `id` kosong) border koleksi sebagai bingkai foto profil. */
    if (path === "/kyrstal/equip" && method === "POST") {
      await siapkanSkemaKyrstal();
      const payload = await readBody();
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "").trim().toLowerCase();
      if (id) {
        if (!SEMUA_BORDER_BISA_DIPASANG.has(id)) return fail(400, "Border tidak dikenal");
        // Developer utama boleh memasang border mana pun (semua terbuka).
        const pemilik = actorIsOwner(await identify(req));
        const punya = pemilik
          ? [1]
          : await rows(`user_borders?select=border_id&user_id=eq.${enc(me.sub)}&border_id=eq.${enc(id)}&limit=1`);
        if (!punya.length) return fail(403, "Kamu belum punya border ini");
      }
      // Warna kustom hanya untuk Imortal: tepat 4 warna heksadesimal; selain itu diabaikan.
      let kode = id;
      if (id === ID_IMORTAL && Array.isArray(payload.warna) && payload.warna.length === 4) {
        const w = payload.warna.map((x: unknown) => String(x ?? "").trim().toLowerCase().replace(/^#/, ""));
        if (w.every((x: string) => /^[0-9a-f]{6}$/.test(x))) kode = `${id},w=${w.join("-")}`;
      }
      // Warna nama yang sudah terpasang (token `nc=`) tidak ikut terhapus saat ganti border.
      // deno-lint-ignore no-explicit-any
      const [lama] = await rows<any>(`users?select=avatar_frame&id=eq.${enc(me.sub)}&limit=1`);
      kode = gabungNc(kode, ambilNc(lama?.avatar_frame));
      const baris = await rows(`users?id=eq.${enc(me.sub)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ avatar_frame: kode }),
      });
      if (!baris.length) return fail(404, "Profil tidak ditemukan");
      return ok({ ok: true, style: kode });
    }

    /** Pasang (atau lepas, `id` kosong) warna nama hasil gacha. Disimpan sebagai token `nc=<id>`. */
    if (path === "/kyrstal/equip-warna" && method === "POST") {
      await siapkanSkemaKyrstal();
      const payload = await readBody();
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "").trim().toLowerCase();
      if (id) {
        if (!SEMUA_WARNA_NAMA.has(id)) return fail(400, "Warna tidak dikenal");
        const pemilik = actorIsOwner(await identify(req));
        const punya = pemilik
          ? [1]
          : await rows(`user_warna_nama?select=warna_id&user_id=eq.${enc(me.sub)}&warna_id=eq.${enc(id)}&limit=1`);
        if (!punya.length) return fail(403, "Kamu belum punya warna ini");
      }
      // deno-lint-ignore no-explicit-any
      const [lama] = await rows<any>(`users?select=avatar_frame&id=eq.${enc(me.sub)}&limit=1`);
      const tanpaWarna = String(lama?.avatar_frame ?? "").split(",").map((x) => x.trim()).filter((t) => t && !TOKEN_NC.test(t.toLowerCase())).join(",");
      const kode = gabungNc(tanpaWarna, id ? `nc=${id}` : "");
      const baris = await rows(`users?id=eq.${enc(me.sub)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ avatar_frame: kode }),
      });
      if (!baris.length) return fail(404, "Profil tidak ditemukan");
      return ok({ ok: true, style: kode });
    }

    if (path === "/xp" && method === "GET") {
      await siapkanSkemaXp();
      const ids = (q.get("ids") ?? "").split(",").map((s) => s.trim()).filter(Boolean).slice(0, 50);
      if (!ids.length) return ok({});
      const found = await rows(`user_xp?select=user_id,xp&user_id=in.(${ids.map((v) => enc(v)).join(",")})`);
      // Pengguna yang belum punya baris = 0 XP.
      const hasil: Record<string, number> = Object.fromEntries(ids.map((v) => [v, 0]));
      // deno-lint-ignore no-explicit-any
      for (const r of found as any[]) hasil[r.user_id] = Number(r.xp) || 0;
      // Developer utama selalu Lv.99999.
      const akun = await rows(`users?select=id,email&id=in.(${ids.map((v) => enc(v)).join(",")})`);
      // deno-lint-ignore no-explicit-any
      for (const u of akun as any[]) {
        if (OWNER_EMAILS.has(String(u.email ?? "").trim().toLowerCase())) hasil[u.id] = XP_PEMILIK;
      }
      return ok(hasil);
    }

    if (path === "/xp/add" && method === "POST") {
      await siapkanSkemaXp();
      const payload = await readBody();
      const me = await identify(req, payload.sub);
      if (!me) return fail(401, "Login Google diperlukan");
      if (OWNER_EMAILS.has(String(me.email ?? "").trim().toLowerCase())) {
        return ok({ total: XP_PEMILIK, gained: 0 });
      }
      const detik = Math.min(Math.max(Math.floor(Number(payload.seconds) || 0), 0), 21600);
      const found = await rows("rpc/kyora_add_xp", {
        method: "POST",
        body: JSON.stringify({ p_user: me.sub, p_seconds: detik }),
      });
      // deno-lint-ignore no-explicit-any
      const r = (found as any[])[0] ?? {};
      let total = Number(r.total) || 0;
      let gained = Number(r.gained) || 0;
      // Premium: 3× lipat XP per menit — tambahan 2× dari yang baru saja didapat.
      if (gained > 0) {
        const prem = await sedangPremium(me.sub).catch(() => ({ aktif: false, until: 0 }));
        if (prem.aktif) {
          const bonus = gained * 2;
          await rows(`user_xp?user_id=eq.${enc(me.sub)}`, {
            method: "PATCH",
            headers: REPR,
            body: JSON.stringify({ xp: total + bonus }),
          }).then(() => { total += bonus; gained += bonus; }).catch(() => {});
        }
      }
      // Kyrstal: `kyrstal_per_level` (bawaan 250) HANYA saat level naik. Tiap menit tonton tidak memberi Kyrstal;
      // yang dihitung jumlah level yang terlewati oleh XP di request ini (XP gift tidak ikut).
      let kyrstal = 0;
      if (gained > 0) {
        const perLevel = (await hadiahLevel()).kyrstalPerLevel;
        const levelNaik = Math.floor(total / 1000) - Math.floor((total - gained) / 1000);
        kyrstal = Math.max(0, levelNaik) * perLevel;
        if (kyrstal > 0) {
          await tambahKyrstal(me.sub, kyrstal).catch((e) => {
            kyrstal = 0;
            console.error("[kyora] Kyrstal tontonan gagal:", (e as Error).message);
          });
        }
      }
      return ok({ total, gained, kyrstal, premium_multiplier: gained > 0 ? 3 : 1 });
    }

    /* ----------------------------------------------------------- leaderboard donatur ---- */
    /**
     * Peringkat donatur Saweria. **Publik** (tanpa login) karena isinya memang untuk dibagikan.
     *
     * Selalu peringkat **keseluruhan**: total semua donasi tertaut per akun, terbesar di atas.
     * Donasi ulang dengan ID Kyora + email yang sama menambah total akun itu (bukan baris baru).
     * Parameter `period` sudah dihapus — nilai apa pun diabaikan (aplikasi lama tetap jalan).
     * Hasil di-cache 30 detik di memori fungsi supaya aplikasi boleh menyegarkan sesering apa
     * pun tanpa membebani database; cache dikosongkan saat ada donasi baru masuk.
     */
    if (path === "/leaderboard/donations" && method === "GET") {
      // Leaderboard donatur sudah dihapus dari aplikasi — selalu kosong (APK lama ikut bersih).
      if (true) return ok([]);
      await siapkanSkemaDonasi();
      const period = "all";
      const cached = cacheDonasi.get(period);
      if (cached && Date.now() - cached.at < CACHE_DONASI_MS) {
        return ok({ period, entries: cached.data });
      }
      const found = await rows("rpc/kyora_donation_leaderboard", {
        method: "POST",
        body: JSON.stringify({ p_period: period }),
      });
      // deno-lint-ignore no-explicit-any
      const entries = (found as any[]).map((r) => ({
        rank: Number(r.rank) || 0,
        donor_name: String(r.donor_name ?? "Donatur").trim() || "Donatur",
        total: Number(r.total) || 0,
        count: Number(r.donation_count) || 0,
        last_donation_at: ms(r.last_donation_at),
        last_message: String(r.last_message ?? ""),
        user_id: r.user_id ? String(r.user_id) : "",
        avatar_url: proxyAvatar(r.avatar_url),
        public_id: r.public_id === null || r.public_id === undefined ? "" : String(r.public_id),
      }));
      cacheDonasi.set(period, { at: Date.now(), data: entries });
      // Sinkron peringkat top 3 dijalankan ringan & tidak boleh menggagalkan jawaban.
      await denganBatas(
        perbaruiPeringkatPapan(null, topTiga(entries)).catch(() => {}),
        3_000,
      );
      return ok({ period, entries });
    }

    /* ---------------------------------------------------------------- leaderboard level ---- */
    /**
     * Peringkat Level (XP). **Publik**, seperti leaderboard donatur.
     *
     * Sengaja TIDAK memakai fungsi SQL/RPC baru: datanya diambil langsung dari `user_xp`
     * yang disambung ke `users`, lalu level/tier dihitung di sini dengan aturan yang sama
     * seperti aplikasi (`XpStore.level`: level = xp / 1000 + 1, tier mengikuti BATAS_TIER).
     * Dengan begitu rute ini langsung hidup setelah function di-deploy — tidak menunggu migrasi.
     *
     * Developer utama tidak pernah masuk peringkat:
     *   • `is_developer = true`,
     *   • `tag` bernilai "Developer" (jaring pengaman bila kolomnya belum ter-set),
     *   • email di `OWNER_EMAILS` — akun pemilik selalu Lv.99999 dan akan menutupi puncak.
     *
     * Email hanya dipakai untuk penyaringan, tidak pernah ikut dikembalikan.
     * Query: `limit` (bawaan 100, maksimal 200).
     */
    if (path === "/leaderboard/level" && method === "GET") {
      await segarkanTagClan().catch(() => {});
      const batas = Math.max(1, Math.min(Math.floor(Number(q.get("limit")) || 100), 100));
      const kunci = `lv:${batas}`;
      const cached = cacheLevel.get(kunci);
      if (cached && Date.now() - cached.at < CACHE_LEVEL_MS) {
        return ok({ entries: cached.data });
      }
      await siapkanSkemaXp();
      // Ambil lebih banyak dari yang diminta: sebagian baris akan dibuang karena akun
      // Developer/pemilik, dan kita tetap ingin daftar penuh sampai `batas`.
      const ambil = Math.min(batas * 2 + 20, 400);
      const found = await rows(
        `user_xp?select=xp,user_id,users!inner(id,username,name,avatar_url,public_id,tag,is_developer,email,role,admin_tag_style,dev_tag_style,avatar_frame)` +
          `&xp=gt.0&order=xp.desc,updated_at.asc,user_id.asc&limit=${ambil}`,
      );

      const BATAS_TIER = [1, 50, 100, 400, 1500, 5500, 10_000, 25_000, 75_000, 150_000];
      const TIER = [
        "Stone", "Bronze", "Silver", "Gold", "Emerald",
        "Sapphire", "Amethyst", "Ruby Star", "Celestial", "Eternal",
      ];
      // deno-lint-ignore no-explicit-any
      const entries: any[] = [];
      // deno-lint-ignore no-explicit-any
      for (const r of found as any[]) {
        const u = r.users ?? {};
        if (akunStaf(u)) continue;
        const xp = Number(r.xp) || 0;
        if (xp <= 0) continue;

        const level = Math.floor(xp / 1000) + 1;
        let tierIndex = 0;
        for (let i = 0; i < BATAS_TIER.length; i++) if (level >= BATAS_TIER[i]) tierIndex = i;

        entries.push({
          rank: entries.length + 1,
          user_id: String(r.user_id ?? ""),
          username:
            String(u.username ?? "").trim() || String(u.name ?? "").trim() || "Penonton",
          avatar_url: proxyAvatar(u.avatar_url),
          public_id: u.public_id === null || u.public_id === undefined ? "" : String(u.public_id),
          xp,
          level,
          tier: TIER[tierIndex],
          tier_index: tierIndex,
          // Lencana & bingkai pengguna, supaya Leaderboard menampilkannya apa adanya.
          role: String(u.role ?? "member"),
          tag: String(u.tag ?? ""),
          admin_tag_style: String(u.admin_tag_style ?? ""),
          dev_tag_style: String(u.dev_tag_style ?? ""),
          avatar_frame: String(u.avatar_frame ?? ""),
          ...badgeClanDari(r.user_id),
        });
        if (entries.length >= batas) break;
      }
      cacheLevel.set(kunci, { at: Date.now(), data: entries });
      // Sinkron peringkat top 3 papan Level — prinsipnya sama dengan papan Donatur.
      await denganBatas(
        perbaruiPeringkatPapan(topTiga(entries), null).catch(() => {}),
        3_000,
      );
      return ok({ entries });
    }

    /**
     * Leaderboard **Giveaway**: peringkat pemberi gift/giveaway Premium berdasarkan total hari
     * yang diterima orang lain (lihat [hitungEntriGiveaway]). Publik, tanpa email.
     * Query: `limit` (bawaan 100, maksimal 100).
     */
    if (path === "/leaderboard/giveaway" && method === "GET") {
      const batas = Math.max(1, Math.min(Math.floor(Number(q.get("limit")) || 100), 100));
      const kunci = `gw:${batas}`;
      const cached = cacheGiveaway.get(kunci);
      if (cached && Date.now() - cached.at < CACHE_LEVEL_MS) {
        return ok({ entries: cached.data });
      }
      if (!sqldKlien) return ok({ entries: [] });
      const entries = await hitungEntriGiveaway(batas);
      cacheGiveaway.set(kunci, { at: Date.now(), data: entries });
      // Sinkron peringkat top 3 papan Giveaway — prinsipnya sama dengan papan Level.
      await denganBatas(
        perbaruiPeringkatPapan(null, null, topTiga(entries)).catch(() => {}),
        3_000,
      );
      return ok({ entries });
    }

    /**
     * Webhook donasi Saweria: **DICABUT** (2026-12). Pemilik repo menyatakan webhook Saweria
     * tidak dipakai lagi, jadi rute `POST /webhook/saweria` beserta verifikasi tanda tangannya
     * dihapus. Data historis di tabel `saweria_donations` TIDAK dihapus dan tetap dibaca
     * leaderboard donatur; yang berhenti hanyalah penulisan baru lewat webhook. Donasi baru,
     * bila nanti dibutuhkan lagi, harus lewat jalur/webhook baru yang diverifikasi.
     */

    /**
     * Daftar donasi yang BELUM tertaut ke akun Kyora — alat moderasi Developer/admin.
     *
     * Hanya donasi terbaru dengan `link_status != 'verified'`, tanpa email donatur. Dipakai
     * untuk memeriksa donasi yang namanya salah tulis sehingga tidak muncul di leaderboard.
     */
    if (path === "/leaderboard/donations/pending" && method === "GET") {
      await siapkanSkemaDonasi();
      const who = await identify(req, q.get("sub"), q.get("email"));
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Developer atau admin yang boleh melihat donasi tertunda");
      }
      const batas = Math.min(Math.max(Number(q.get("limit")) || 50, 1), 200);
      const ditemukan = await rows(
        `saweria_donations?select=id,donor_name,amount,message,created_at,link_status` +
          `&link_status=neq.verified&order=created_at.desc&limit=${batas}`,
      );
      // deno-lint-ignore no-explicit-any
      const entries = (ditemukan as any[]).map((r) => ({
        id: String(r.id ?? ""),
        donor_name: String(r.donor_name ?? ""),
        amount: Number(r.amount) || 0,
        message: String(r.message ?? ""),
        created_at: ms(r.created_at),
        link_status: String(r.link_status ?? "none"),
      }));
      return ok({ entries });
    }

    /** Sembunyikan / tampilkan kembali satu donasi (moderasi spam). Khusus Developer/admin. */
    if (path === "/leaderboard/donations/hide" && method === "POST") {
      await siapkanSkemaDonasi();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Developer atau admin yang boleh menyembunyikan donasi");
      }
      const id = String(payload.id ?? payload.external_id ?? "").trim();
      if (!id) return fail(400, "id donasi wajib");
      const sembunyikan = payload.hidden !== false;
      const diubah = await rows(`saweria_donations?id=eq.${enc(id)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ hidden: sembunyikan, updated_at: new Date().toISOString() }),
      });
      if (!diubah.length) return fail(404, "Donasi tidak ditemukan");
      cacheDonasi.clear();
      return ok({ ok: true, hidden: sembunyikan });
    }

    /** Jumlah pengguna yang sedang online (last_seen < 75 detik; cache server ±10 detik). */
    if (path === "/presence/online" && method === "GET") {
      const me = await identify(req, q.get("sub") ?? undefined);
      if (!me) return fail(401, "Login Google diperlukan");
      return ok({ online: await jumlahOnline() });
    }

    if (path === "/presence/ping" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      await rows(`users?id=eq.${enc(me.sub)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ last_seen_at: new Date().toISOString() }),
      });
      return ok({ ok: true });
    }

    if (path === "/inbox/read" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      if (payload.all) {
        await rows(`inbox?user_id=eq.${enc(me.sub)}&is_read=eq.false`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify({ is_read: true }),
        });
        return ok({ ok: true });
      }
      const ids: string[] = Array.isArray(payload.ids) ? payload.ids.map(String) : [];
      for (const id of ids) {
        await rows(`inbox?id=eq.${enc(id)}&user_id=eq.${enc(me.sub)}`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify({ is_read: true }),
        });
      }
      return ok({ ok: true });
    }

    if (path === "/inbox" && method === "DELETE") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!payload.id) return fail(400, "id wajib");
      // HANYA pemilik pesan yang bisa menghapusnya — Developer sekalipun tidak bisa
      // menghapus pesan orang lain (privasi percakapan).
      // Pesan DM disimpan dengan user_id = PENERIMA dan from_id = PENGIRIM. Filter lama
      // memakai user_id, sehingga pengirim tidak pernah bisa menghapus pesannya sendiri —
      // permintaan selalu ditolak dan pesan tetap ada. Pemilik pesan adalah `from_id`.
      const filter = `inbox?id=eq.${enc(payload.id)}&from_id=eq.${enc(me.sub)}`;
      // deno-lint-ignore no-explicit-any
      const terhapus = await rows<any>(filter, { method: "DELETE", headers: REPR });
      if (!terhapus.length) return fail(403, "Hanya pesanmu sendiri yang bisa dihapus");
      const mediaIds = terhapus.flatMap((r) => ekstrakSemuaMediaId(String(r?.body ?? "")));
      if (mediaIds.length) {
        void hapusMediaAman(mediaIds, { hanyaJenis: ["chat_pb", "feedback", "lain"] });
      }
      return ok({ ok: true });
    }

    /** Profil satu pengguna — dipakai header percakapan supaya nama & fotonya selalu benar. */
    if (path === "/inbox/peer" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(q.get("id") ?? "");
      if (!id) return fail(400, "Parameter id wajib");
      const found = await rows(`users?select=id,public_id,email,name,username,avatar_url,role,tag,avatar_frame,is_developer,dev_tag_style,admin_tag_style,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style&id=eq.${enc(id)}&limit=1`);
      if (!found.length) return fail(404, "Pengguna tidak ditemukan");
      const u = found[0];
      // Email hanya untuk dirinya sendiri — tidak untuk Developer maupun admin.
      const bolehEmail = String(u.id) === me.sub;
      return ok({
        id: u.id,
        public_id: u.public_id ?? "",
        email: bolehEmail ? (u.email ?? "") : "",
        name: namaTampil(u),
        username: u.username ?? "",
        avatar_url: proxyAvatar(u.avatar_url),
        role: resolveRole(u.email, u.role),
        tag: u.tag ?? "",
        avatar_frame: bingkaiSah(u),
        is_developer: isDeveloperRow(u),
        dev_tag_style: u.dev_tag_style ?? "",
        admin_tag_style: u.admin_tag_style ?? "",
        leader_level_rank: Number(u.leader_level_rank) || 0, premium_aktif: premiumAktifDari(u.premium_until), premium_tag_style: u.premium_tag_style ?? "",
        leader_donor_rank: Number(u.leader_donor_rank) || 0, leader_giveaway_rank: Number(u.leader_giveaway_rank) || 0,
      });
    }

    /**
     * Hapus **seluruh percakapan** dengan seseorang.
     *
     * Karena percakapan hanya punya satu salinan baris (dipakai kedua pihak), penghapusan ini
     * membuat pesannya hilang di kedua sisi sekaligus — termasuk dari daftar notifikasi.
     */
    if (path === "/inbox/thread" && method === "DELETE") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const lawan = String(payload.with ?? "");
      if (!lawan) return fail(400, "Parameter with wajib");
      const akuPemilik = await bolehPanel(me);
      // Pengguna biasa hanya boleh menghapus percakapannya sendiri; Developer boleh semuanya.
      if (!akuPemilik && lawan !== me.sub) {
        // Sudah pasti miliknya: kunci percakapan selalu memuat id-nya sendiri.
      }
      const filterThread =
        `inbox?kind=in.(chat,feedback)&or=(and(user_id.eq.${enc(me.sub)},from_id.eq.${enc(lawan)}),and(user_id.eq.${enc(lawan)},from_id.eq.${enc(me.sub)}))`;
      // deno-lint-ignore no-explicit-any
      const pesanLama = await rows<any>(`${filterThread}&select=body&limit=5000`).catch(() => []);
      await rows(filterThread, { method: "DELETE" });
      const mediaIds = pesanLama.flatMap((r) => ekstrakSemuaMediaId(String(r?.body ?? "")));
      if (mediaIds.length) {
        void hapusMediaAman(mediaIds, { hanyaJenis: ["chat_pb", "feedback", "lain"] });
      }
      return ok({ ok: true, with: lawan });
    }

    // Kirim pesan chat.
    //
    // • Semua pengguna bisa mengirim ke siapa pun — chat antar-pengguna dibuka sejak Kyora v2.
    // • Bila tujuan tidak disebut, pesan diarahkan ke Developer (cara tombol "Chat Developer"
    //   dan aplikasi versi lama bekerja).
    if (path === "/inbox/chat" && method === "POST") {
      const payload = await readBody();
      const me = await identifyAndSave(req, {
        sub: payload.sub,
        email: payload.email,
        name: payload.name,
        avatar: payload.avatar_url,
      });
      if (!me) return fail(401, "Login Google diperlukan");
      const muteChat = await cekMutePengguna(me.id.sub);
      if (muteChat) return muteChat;

      const text = String(payload.body ?? "").trim();
      if (!text) return fail(400, "Pesan tidak boleh kosong");
      // URL gambar (mis. hasil unggahan) lebih panjang dari teks biasa, jadi batasnya dilonggarkan
      // khusus untuk pesan yang berbentuk tautan.
      const batas = (text.startsWith("http") || text.startsWith("#img")) ? 2000 : 1000;
      if (text.length > batas) return fail(400, `Pesan terlalu panjang (maks ${batas})`);
      if (jumlahFotoPesan(text) > FOTO_MAKS_PER_PESAN) {
        return fail(400, `Maksimal ${FOTO_MAKS_PER_PESAN} foto dalam satu pesan.`);
      }

      // Jeda anti-spam, ditegakkan server supaya tidak bisa dilewati dengan mengubah APK.
      const terakhir = await rows(
        `inbox?from_id=eq.${enc(me.id.sub)}&kind=eq.chat&select=created_at&order=created_at.desc&limit=1`,
      );
      if (terakhir[0]?.created_at) {
        const sisa = JEDA_CHAT_DETIK - (Date.now() - ms(terakhir[0].created_at)) / 1000;
        if (sisa > 0) {
          return fail(429, `Sabar ya — tunggu ${Math.ceil(sisa)} detik sebelum mengirim pesan lagi.`);
        }
      }

      let kepada = String(payload.to ?? "");
      if (!kepada) {
        const pemilik = await ownerIdentity();
        if (!pemilik) return fail(503, "Pemilik aplikasi belum dikenal server");
        kepada = pemilik.sub;
      }
      if (kepada === me.id.sub) return fail(400, "Tidak bisa mengirim pesan ke diri sendiri");
      // Tujuan harus benar-benar ada. Tanpa pemeriksaan ini, pesan bisa ditujukan ke id karangan
      // dan tidak akan pernah terlihat siapa pun.
      const tujuan = await rows(`users?select=id&id=eq.${enc(kepada)}&limit=1`);
      if (!tujuan.length) return fail(404, "Pengguna tujuan tidak ditemukan");
      if (!(await idTeman(me.id.sub)).has(kepada)) return fail(403, "Tambahkan pengguna ini sebagai teman sebelum mengirim chat pribadi.");

      const bodySimpan = normalisasiMediaDalamPesan(text);
      const masuk = await rows("inbox", {
        method: "POST",
        headers: REPR,
        body: JSON.stringify({
          user_id: kepada,
          kind: "chat",
          thread_key: threadKey(me.id.sub, kepada),
          title: namaTampil(me.row),
          body: bodySimpan,
          from_id: me.id.sub,
          from_name: namaTampil(me.row),
          from_avatar: me.row?.avatar_url ?? "",
          // Balasan pesan: dipakai untuk menampilkan kutipan di atas isi pesan.
          reply_id: String(payload.reply_id ?? ""),
          reply_preview: rapikanCuplikan(payload.reply_preview),
          from_role: resolveRole(me.id.email, me.row?.role),
          is_read: false,
        }),
      });

      // Kabar ke HP penerima — khusus percakapan pribadi, bukan chat global.
      await pushKeUser(
        kepada,
        `Pesan dari ${namaTampil(me.row)}`,
        text.startsWith("#stk ") ? "Mengirim stiker"
          : (text.startsWith("http") || text.startsWith("#img")) ? "Mengirim sebuah gambar" : text.slice(0, 150),
        {
          jenis: "chat",
          dari: me.id.sub,
          event_id: `chat:${String(masuk[0]?.id ?? "")}`,
          // Sama seperti balasan di Chat Global: mengetuk notifikasi membuka percakapan **dan**
          // melompat ke pesan yang dibalas dengan sorotan singkat.
          pesan: String(masuk[0]?.id ?? ""),
          dibalas: String(payload.reply_id ?? ""),
          ...dataPengirim(me.row, resolveRole(me.id.email, me.row?.role)),
        },
      );
      return ok({ ok: true });
    }

    // Edit pesan pribadi milik sendiri. Foto yang menempel dipertahankan, hanya teksnya berubah.
    if (path === "/inbox/chat" && method === "PUT") {
      const payload = await readBody();
      const me = await identifyAndSave(req, { sub: payload.sub, email: payload.email });
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "");
      const teks = String(payload.text ?? "").trim();
      if (!id || !teks) return fail(400, "id dan teks wajib");
      if (teks.length > 1000) return fail(400, "Pesan terlalu panjang (maks 1000)");
      if (/^#(imgs?|stk|gift) /.test(teks)) return fail(400, "Teks tidak valid");
      const filter = `inbox?id=eq.${enc(id)}&from_id=eq.${enc(me.id.sub)}&kind=eq.chat`;
      const asal = await rows(`${filter}&select=body,user_id&limit=1`);
      if (!asal.length) return fail(403, "Hanya pesanmu sendiri yang bisa diedit");
      if (!(await idTeman(me.id.sub)).has(String(asal[0].user_id))) {
        return fail(403, "Kalian harus berteman untuk mengubah chat pribadi.");
      }
      const lama = String(asal[0].body ?? "");
      if (lama.startsWith("#stk ")) return fail(400, "Stiker tidak bisa diedit");
      if (lama.startsWith(POLA_GIFT)) return fail(400, "Giveaway tidak bisa diedit");
      const isi = /^#imgs? /.test(lama)
        ? `${lama.split("\n")[0].replace(/^#img /, "#imgs ")}\n${teks}`
        : teks;
      await rows(filter, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ body: isi, edited_at: new Date().toISOString() }),
      });
      return ok({ ok: true });
    }

    /**
     * Masukan dari pengguna → masuk kotak masuk Developer sebagai `kind = "feedback"`.
     *
     * **Kenapa bukan chat biasa.** Masukan tidak boleh tercampur percakapan pribadi: pengguna
     * tidak perlu melihat "percakapan" dengan Developer, sedangkan Developer perlu melihatnya
     * dengan label khusus. Pembedanya kolom `kind`.
     *
     * **Kenapa `thread_key` tetap diisi.** Rute `/inbox/thread` mencari pesan lewat kunci itu.
     * Dengan memakai pasangan id yang sama seperti chat biasa, Developer bisa **membuka dan
     * membaca** masukan tersebut memakai jalur yang sudah ada — tanpa rute baca terpisah.
     * Baris `feedback` sendiri disaring keluar dari `/inbox/thread` dan `ringkasPercakapan`:
     * masukan hanya terbaca lewat **System** (`/system/feedback`), tidak pernah tampil di
     * percakapan biasa.
     *
     * **Kenapa metadata ditulis di sini.** Kategori, versi aplikasi, dan tipe perangkat
     * ditempel server, bukan oleh aplikasi. Isi masukan jadi tetap bersih — sebelumnya aplikasi
     * menulis blok `[FEEDBACK SISTEM]` sendiri di badan pesan sehingga yang dibaca Developer
     * selalu header yang sama, dan nilai itu juga bisa dipalsukan dari sisi klien.
     */
    if (path === "/feedback" && method === "POST") {
      const payload = await readBody();
      const me = await identifyAndSave(req, {
        sub: payload.sub,
        email: payload.email,
        name: payload.name,
        avatar: payload.avatar_url,
      });
      if (!me) return fail(401, "Login Google diperlukan");

      const teks = String(payload.body ?? "").trim();
      if (!teks) return fail(400, "Isi masukan tidak boleh kosong");
      if (teks.length > 5000) return fail(400, "Masukan terlalu panjang (maks 5000)");

      // Jeda anti-spam per pengguna.
      const terakhir = await rows(
        `inbox?from_id=eq.${enc(me.id.sub)}&kind=eq.feedback&select=created_at&order=created_at.desc&limit=1`,
      );
      if (terakhir[0]?.created_at) {
        const sisa = JEDA_FEEDBACK_DETIK - (Date.now() - ms(terakhir[0].created_at)) / 1000;
        if (sisa > 0) {
          return fail(429, `Sabar ya — tunggu ${Math.ceil(sisa)} detik sebelum mengirim masukan lagi.`);
        }
      }

      const pemilik = await ownerIdentity();
      if (!pemilik) return fail(503, "Pemilik aplikasi belum dikenal server");

      const kategori = String(payload.kategori ?? "Lainnya").trim().slice(0, 40) || "Lainnya";
      const device = String(payload.device ?? "").trim().slice(0, 120);
      const versi = String(payload.app_version ?? "").trim().slice(0, 40);

      // Lampiran ditulis aplikasi sebagai penanda `#imgs` di badan pesan — bentuk yang sama
      // dengan chat bergambar, jadi tampil sebagai gambar di sisi Developer tanpa penanganan
      // khusus. Daftar `images` hanya cadangan untuk klien lama yang belum menulis penanda itu.
      let isi = teks;
      if (fotoDalam(teks) === 0 && Array.isArray(payload.images)) {
        const urls = payload.images
          .map((u: unknown) => String(u))
          .filter((u: string) => u.startsWith("http") || u.startsWith("/media/"));
        if (urls.length) isi = `#imgs ${urls.join("|")}\n${teks}`;
      }
      if (jumlahFotoPesan(isi) > FOTO_MAKS_PER_PESAN) {
        return fail(400, `Maksimal ${FOTO_MAKS_PER_PESAN} foto dalam satu masukan.`);
      }
      isi = normalisasiMediaDalamPesan(isi);

      // Jejak teknis ditaruh di baris terpisah: terbaca Developer, tetapi tidak mengganggu isi.
      const jejak: string[] = [];
      // Alamat email pengirim sengaja TIDAK ditulis: Developer cukup melihat nama dan ID.
      if (versi) jejak.push(`Versi aplikasi: ${versi}`);
      if (device) jejak.push(`Perangkat: ${device}`);
      if (jejak.length) isi = `${isi}\n\n— ${jejak.join(" · ")}`;

      const masukMasukan = await rows("inbox", {
        method: "POST",
        headers: REPR,
        body: JSON.stringify({
          user_id: pemilik.sub,
          kind: "feedback",
          thread_key: threadKey(me.id.sub, pemilik.sub),
          title: `Masukan: ${kategori}`,
          body: isi,
          from_id: me.id.sub,
          from_name: namaTampil(me.row),
          from_avatar: me.row?.avatar_url ?? "",
          from_role: resolveRole(me.id.email, me.row?.role),
          is_read: false,
        }),
      });

      // Kabar ke HP Developer supaya masukan tidak menunggu dibuka manual. `jenis: "chat"`
      // dipakai supaya mengetuk notifikasi langsung membuka percakapan orangnya — masukan itu
      // memang bisa dibaca lewat rute percakapan.
      await pushKeUser(
        pemilik.sub,
        `Masukan baru · ${kategori}`,
        fotoDalam(isi) > 0 ? "Mengirim foto" : teks.slice(0, 150),
        {
          jenis: "feedback",
          dari: me.id.sub,
          event_id: `feedback:${String(masukMasukan[0]?.id ?? "")}`,
          ...dataPengirim(me.row, resolveRole(me.id.email, me.row?.role)),
        },
      );
      return ok({ ok: true });
    }

    /**
     * **System** — kumpulan masukan pengguna untuk Developer.
     *
     * Dibuat sebagai percakapan tersendiri supaya masukan tidak bercampur dengan DM pengguna.
     * Setiap entri tampil sebagai pesan dari "System": isi masukan + informasi pengirimnya.
     * Hanya Developer/admin yang boleh membacanya.
     */
    if (path === "/system/feedback" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(me))) {
        return fail(403, "Hanya Developer yang boleh membuka System");
      }
      const found = await rows(
        "inbox?kind=eq.feedback&select=*&order=created_at.desc&limit=300",
      );
      await lengkapiPengirim(found as any[], true);
      // deno-lint-ignore no-explicit-any
      return ok((found as any[]).map((r) => {
        const m = mapInbox(r);
        // Masukan lama masih memuat baris "Email: …"; dibuang saat ditampilkan.
        m.body = m.body.replace(/Email:\s*\S+\s*·?\s*/g, "");
        return { ...m, sistem: "System" };
      }));
    }

    /** Tandai semua masukan di System sudah dibaca. */
    if (path === "/system/feedback/read" && method === "POST") {
      const me = await identify(req, null, null);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(me))) {
        return fail(403, "Hanya Developer yang boleh membuka System");
      }
      await rows("inbox?kind=eq.feedback&is_read=eq.false", {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ is_read: true }),
      });
      return ok({ ok: true });
    }

    /* --------------------------------------------------------------------- chat global ---- */

    /**
     * Chat Global: room yang dikelola Developer dan otomatis tampil di semua pengguna.
     *
     * Dua jenis room, dan bedanya ditegakkan di server — bukan sekadar disembunyikan di antarmuka:
     *   • `room`         — semua pengguna boleh menulis, dengan jeda per-pesan (slow mode),
     *   • `announcement` — hanya Developer yang boleh menulis. Bagi pengguna lain isinya read-only.
     */
    function cuplikanGlobalPesan(rawBody: string, deleted: boolean): { preview: string; is_foto: boolean } {
      if (deleted) return { preview: "Pesan dihapus", is_foto: false };
      const t = String(rawBody ?? "").trim();
      if (!t) return { preview: "", is_foto: false };
      if (t.startsWith("#stk ")) return { preview: "Mengirim stiker", is_foto: false };
      if (t.startsWith(POLA_GIFT)) return { preview: "🎁 Gift Premium", is_foto: false };
      if (
        t.startsWith("#imgs ") ||
        t.startsWith("#img ") ||
        /^https?:\/\/.+\.(png|jpe?g|webp|gif)(\?.*)?$/i.test(t)
      ) {
        const caption = t.startsWith("#imgs ")
          ? t.split("\n").slice(1).join(" ").trim()
          : "";
        return { preview: caption || "Foto", is_foto: true };
      }
      return { preview: t.slice(0, 120), is_foto: false };
    }

    // deno-lint-ignore no-explicit-any
    const mapGlobalMessage = (r: any, quoted?: any) => {
      const infoBalasan = quoted
        ? cuplikanGlobalPesan(String(quoted.body ?? ""), !!quoted.deleted_at)
        : { preview: r.reply_id ? "Pesan lama" : "", is_foto: false };
      return {
        id: r.id,
        room_id: r.room_id,
        user_id: r.user_id ?? "",
        // Isi pesan yang sudah dihapus tidak pernah dikirim ke aplikasi — yang tersisa hanya
        // penandanya, sehingga riwayat moderasi tetap ada tanpa teksnya beredar lagi.
        body: r.deleted_at ? "" : proksikanGambar(r.body ?? ""),
        deleted: !!r.deleted_at,
        edited: !!r.edited_at,
        reply_id: r.reply_id ?? "",
        reply_preview: infoBalasan.preview,
        reply_is_foto: infoBalasan.is_foto,
        created_at: ms(r.created_at),
        author: {
          id: r.author?.id ?? r.user_id ?? "",
          name: namaTampil(r.author),
          username: r.author?.username ?? "",
          public_id: r.author?.public_id ?? "",
          avatar_url: proxyAvatar(r.author?.avatar_url),
          role: resolveRole(r.author?.email, r.author?.role),
          tag: r.author?.tag ?? "",
          is_developer: isDeveloperRow(r.author),
          dev_tag_style: r.author?.dev_tag_style ?? "",
          // Gaya pita tag ADMIN ikut dikirim — tanpa ini, perubahan gaya badge admin tidak pernah
          // terlihat di Chat Global (peta komentar sudah mengirimnya sejak awal).
          admin_tag_style: r.author?.admin_tag_style ?? "",
          avatar_frame: bingkaiSah(r.author),
          // Peringkat Leaderboard ikut dikirim — tanpa ini tag TOP LEVEL/DONATUR baru muncul
          // setelah profil pengirim dibuka.
          leader_level_rank: Number(r.author?.leader_level_rank) || 0, premium_aktif: premiumAktifDari(r.author?.premium_until), premium_tag_style: r.author?.premium_tag_style ?? "",
          leader_donor_rank: Number(r.author?.leader_donor_rank) || 0, leader_giveaway_rank: Number(r.author?.leader_giveaway_rank) || 0,
          online: sedangOnline(r.author?.last_seen_at),
          is_owner: OWNER_EMAILS.has(String(r.author?.email ?? "").trim().toLowerCase()),
          clan_tag: tagClanDari(r.author?.id ?? r.user_id),
          ...badgeClanDari(r.author?.id ?? r.user_id),
        },
      };
    };

    // deno-lint-ignore no-explicit-any
    const mapGlobalRoom = (r: any, unread: number) => ({
      id: r.id,
      slug: r.slug ?? "",
      name: r.name ?? "",
      description: r.description ?? "",
      kind: r.kind === "announcement" ? "announcement" : "room",
      icon: r.icon ?? "chat",
      sort_order: Number(r.sort_order ?? 0),
      slow_seconds: r.kind === "announcement" ? Number(r.slow_seconds ?? 5) : 5,
      is_active: r.is_active !== false,
      unread,
      created_at: ms(r.created_at),
    });

    /** Peta "sudah dibaca sampai kapan" milik satu pengguna, per room. */
    async function petaBacaGlobal(userId: string): Promise<Map<string, string>> {
      try {
        const dibaca = await rows(
          `global_reads?user_id=eq.${enc(userId)}&select=room_id,last_read_at`,
        );
        // deno-lint-ignore no-explicit-any
        return new Map((dibaca as any[]).map((r) => [
          String(r.room_id),
          String(r.last_read_at ?? ""),
        ]));
      } catch {
        return new Map();
      }
    }

    /** Daftar room aktif, lengkap dengan jumlah pesan yang belum dibaca milik pemanggil. */
    if (path === "/global/rooms" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      // Room global itu **otomatis ada**: bila tabel masih kosong, seed dua room bawaan
      // (percakapan + pengumuman) sekali di sini. Tidak ada lagi tombol "buat room" di panel
      // dan pengguna tidak pernah melihat daftar kosong.
      const ada = await rows("global_rooms?select=id&limit=1");
      if (!ada.length) {
        try {
          await rows("global_rooms", {
            method: "POST",
            headers: REPR,
            body: JSON.stringify([
              {
                slug: "global",
                name: "Obrolan Global",
                description: "Room percakapan untuk semua pengguna Kyora.",
                kind: "room",
                icon: "chat",
                sort_order: 0,
                slow_seconds: 5,
                is_active: true,
              },
              {
                slug: "pengumuman",
                name: "Pengumuman",
                description: "Info resmi dari Developer dan admin — hanya mereka yang bisa menulis.",
                kind: "announcement",
                icon: "campaign",
                sort_order: -1,
                slow_seconds: 0,
                is_active: true,
              },
            ]),
          });
        } catch {
          // Bila seeding gagal (mis. tabel diisi bersamaan), biarkan GET berjalan normal.
        }
      }
      const found = await rows(
        "global_rooms?select=*&is_active=eq.true&order=sort_order.asc,created_at.asc&limit=50",
      );
      const peta = await petaBacaGlobal(me.sub);

      // Semua pesan terbaru ditarik sekali lalu dikelompokkan di memori — jauh lebih hemat
      // daripada satu permintaan database per room.
      const terbaru = await rows(
        "global_messages?select=room_id,body,created_at,deleted_at,user_id&order=created_at.desc&limit=400",
      );
      // deno-lint-ignore no-explicit-any
      const akhir = new Map<string, any>();
      // deno-lint-ignore no-explicit-any
      for (const m of terbaru as any[]) {
        const k = String(m.room_id);
        if (!akhir.has(k)) akhir.set(k, m);
      }

      const hasil: unknown[] = [];
      // deno-lint-ignore no-explicit-any
      for (const r of found as any[]) {
        const sejak = peta.get(String(r.id)) ?? "1970-01-01T00:00:00Z";
        let belum = 0;
        try {
          const x = await rows(
            `global_messages?room_id=eq.${enc(String(r.id))}&deleted_at=is.null&created_at=gt.${enc(sejak)}` +
              `&user_id=neq.${enc(me.sub)}&select=id&limit=200`,
          );
          belum = x.length;
        } catch {
          belum = 0;
        }
        const m = akhir.get(String(r.id));
        hasil.push({
          ...mapGlobalRoom(r, belum),
          last_body: m ? (m.deleted_at ? "" : proksikanGambar(m.body ?? "")) : "",
          last_at: m ? ms(m.created_at) : 0,
        });
      }
      return ok(hasil);
    }

    /** Pesan satu room, dikembalikan dalam urutan naik (terlama → terbaru). */
    if (path === "/global/messages" && method === "GET") {
      const me = await identify(req, q.get("sub"), q.get("email"));
      if (!me) return fail(401, "Login Google diperlukan");
      const roomId = String(q.get("room") ?? "");
      if (!roomId) return fail(400, "Parameter room wajib");
      const limit = Math.min(Number(q.get("limit") ?? 60) || 60, 150);
      // `pesan` (opsional): id pesan yang ingin **dilihat** aplikasi — dipakai saat pengguna
      // mengetuk notifikasi "pesanmu dibalas". Jendela biasa hanya memuat N pesan terbaru, jadi
      // pesan balasan yang lebih lama tidak akan ikut terkirim; dengan parameter ini server
      // mengirim jendela yang **berakhir di pesan tersebut**, supaya aplikasi bisa melompat ke
      // sana (dan menyorotnya) walau pesannya sudah jauh di atas.
      const pesanSasaran = String(q.get("pesan") ?? "").trim();
      await segarkanPeringkatBerkala();
      let found = await rows(
        `global_messages?room_id=eq.${enc(roomId)}&deleted_at=is.null` +
          `&select=*,author:users(id,public_id,name,username,avatar_url,role,email,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style,last_seen_at)` +
          `&order=created_at.desc&limit=${limit}`,
      );
      if (pesanSasaran && !(found as any[]).some((r) => String(r.id) === pesanSasaran)) {
        try {
          const jangkar = await rows(
            `global_messages?select=created_at&room_id=eq.${enc(roomId)}&id=eq.${enc(pesanSasaran)}&limit=1`,
          );
          const waktu = String(jangkar[0]?.created_at ?? "");
          if (waktu) {
            found = await rows(
              `global_messages?room_id=eq.${enc(roomId)}` +
                `&select=*,author:users(id,public_id,name,username,avatar_url,role,email,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style,last_seen_at)` +
                `&deleted_at=is.null&created_at=lte.${enc(waktu)}&order=created_at.desc&limit=${limit}`,
            );
          }
        } catch {
          // Gagal mencari jangkar: pakai jendela biasa saja, aplikasi tetap menampilkan room.
        }
      }
      // Gift/giveaway yang BELUM HABIS (masih ada slot & belum kedaluwarsa) tidak boleh hilang dari
      // chat hanya karena sudah terdorong keluar dari jendela pesan terbaru. Pesannya diambil
      // terpisah dan digabung ke jendela; begitu habis/kedaluwarsa, ia lepas dengan sendirinya.
      if (sqldKlien) {
        try {
          await siapkanSkemaGift();
          const [aktif] = await sqldKlien.sql([{
            sql: "SELECT id FROM premium_gifts WHERE closed = 0 AND claimed < slots AND expires_at >= ?",
            args: [sekarangIso()],
          }]);
          // deno-lint-ignore no-explicit-any
          const badanGift = (aktif as any[]).slice(0, 100).map((g) => `${POLA_GIFT}${String(g.id)}`);
          if (badanGift.length) {
            const sudahAda = new Set((found as any[]).map((r) => String(r.id)));
            const giftLama = await rows(
              `global_messages?room_id=eq.${enc(roomId)}` +
                `&select=*,author:users(id,public_id,name,username,avatar_url,role,email,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style,last_seen_at)` +
                `&deleted_at=is.null&body=in.(${badanGift.map((b) => enc(b)).join(",")})` +
                `&order=created_at.desc&limit=100`,
            );
            const tambahan = (giftLama as any[]).filter((r) => !sudahAda.has(String(r.id)));
            if (tambahan.length) {
              found = [...(found as any[]), ...tambahan].sort(
                (a, b) => String(b.created_at).localeCompare(String(a.created_at)),
              );
            }
          }
        } catch {
          // Gagal mengambil gift lama: jendela biasa tetap dikirim.
        }
      }
      // Lengkapi cuplikan pesan yang dibalas (termasuk bila pesan asalnya lebih lama dari batas).
      // deno-lint-ignore no-explicit-any
      const petaPesan = new Map<string, any>();
      // deno-lint-ignore no-explicit-any
      for (const r of found as any[]) petaPesan.set(String(r.id), r);
      const replyIds = Array.from(
        new Set(
          // deno-lint-ignore no-explicit-any
          (found as any[])
            .map((r) => String(r.reply_id ?? ""))
            .filter((rid) => rid && !petaPesan.has(rid)),
        ),
      ).slice(0, 50);
      if (replyIds.length) {
        try {
          const ekstra = await rows(
            `global_messages?select=id,body,deleted_at&id=in.(${replyIds.map(enc).join(",")})`,
          );
          // deno-lint-ignore no-explicit-any
          for (const e of ekstra as any[]) petaPesan.set(String(e.id), e);
        } catch {
          // Abaikan bila lookup tambahan gagal; aplikasi tetap punya cadangan "Pesan".
        }
      }
      // `created_at.desc` dipakai untuk mengambil yang TERBARU; setelah itu urutannya dibalik
      // supaya aplikasi menerima urutan naik dan bisa langsung memasangnya di daftar.
      // deno-lint-ignore no-explicit-any
      const pesan = (found as any[]).reverse().map((r) => {
        const rid = String(r.reply_id ?? "");
        return mapGlobalMessage(r, rid ? petaPesan.get(rid) : undefined);
      });
      return ok(pesan);
    }

    /** Kirim pesan ke sebuah room global. */
    if (path === "/global/messages" && method === "POST") {
      const payload = await readBody();
      const me = await identifyAndSave(req, {
        sub: payload.sub,
        email: payload.email,
        name: payload.name,
        avatar: payload.avatar_url,
      });
      if (!me) return fail(401, "Login Google diperlukan");
      const muteGlobal = await cekMutePengguna(me.id.sub);
      if (muteGlobal) return muteGlobal;

      const roomId = String(payload.room ?? "");
      const text = String(payload.body ?? "").trim();
      if (!roomId) return fail(400, "Parameter room wajib");
      if (!text) return fail(400, "Pesan tidak boleh kosong");
      if (text.startsWith(POLA_GIFT)) return fail(400, "Teks tidak valid");
      const batasGlobal = (text.startsWith("http") || text.startsWith("#img")) ? 2000 : 1000;
      if (text.length > batasGlobal) return fail(400, `Pesan terlalu panjang (maks ${batasGlobal})`);
      if (jumlahFotoPesan(text) > FOTO_MAKS_PER_PESAN) {
        return fail(400, `Maksimal ${FOTO_MAKS_PER_PESAN} foto dalam satu pesan.`);
      }

      const roomRows = await rows(`global_rooms?select=*&id=eq.${enc(roomId)}&limit=1`);
      if (!roomRows.length) return fail(404, "Room tidak ditemukan");
      // deno-lint-ignore no-explicit-any
      const room = roomRows[0] as any;
      if (room.is_active === false) return fail(403, "Room ini sedang ditutup Developer");

      const istimewa = await bolehPanel(me.id);
      // Yang boleh menulis di channel Pengumuman: Developer, dan admin yang sudah diangkat.
      // Perannya dibaca dari database, bukan dari kiriman klien.
      // Channel Pengumuman sekarang KHUSUS Developer Utama (pemilik asli).
      const bolehUmumkan = OWNER_EMAILS.has(String(me.id.email ?? "").trim().toLowerCase());
      if (room.kind === "announcement" && !bolehUmumkan) {
        return fail(403, "Channel Pengumuman hanya bisa ditulis Developer Utama");
      }
      // Polling (`#poll {json}`) hanya boleh dibuat di Pengumuman.
      if (text.startsWith("#poll ")) {
        if (room.kind !== "announcement") return fail(400, "Polling hanya bisa dibuat di Pengumuman");
        try {
          const p = JSON.parse(text.slice(6));
          const opsi = Array.isArray(p.o) ? p.o : [];
          if (!String(p.q ?? "").trim() || opsi.length < 2 || opsi.length > 6) throw new Error();
        } catch {
          return fail(400, "Format polling tidak valid (2–6 pilihan)");
        }
      }

      // Jeda per-pesan (slow mode). Developer dikecualikan supaya pengelolaan tidak tersendat.
      if (!istimewa) {
        // Chat Global selalu 5 detik, apa pun nilai lama yang tersimpan di database.
        const jeda = room.kind === "announcement" ? Math.max(0, Number(room.slow_seconds ?? 5)) : 5;
        if (jeda > 0) {
          const terakhir = await rows(
            `global_messages?room_id=eq.${enc(roomId)}&user_id=eq.${enc(me.id.sub)}` +
              "&select=created_at&order=created_at.desc&limit=1",
          );
          const t = terakhir[0]?.created_at ? ms(terakhir[0].created_at) : 0;
          if (t) {
            const sisa = jeda - (Date.now() - t) / 1000;
            if (sisa > 0) {
              return fail(429, `Sabar ya — tunggu ${Math.ceil(sisa)} detik sebelum mengirim lagi di room ini.`);
            }
          }
        }
      }

      // Jeda khusus foto: setelah mengirim 2 foto, tunggu 1 menit sebelum mengirim foto lagi.
      // Teks biasa tetap mengikuti jeda per-room di atas.
      if (fotoDalam(text) >= 2) {
        const lima = await rows(
          `global_messages?room_id=eq.${enc(roomId)}&user_id=eq.${enc(me.id.sub)}` +
            "&select=body,created_at&order=created_at.desc&limit=5",
        );
        // deno-lint-ignore no-explicit-any
        const fotoTerakhir = (lima as any[]).find((m) => fotoDalam(String(m.body ?? "")) >= 2);
        if (fotoTerakhir) {
          const selisih = (Date.now() - ms(fotoTerakhir.created_at)) / 1000;
          if (selisih < JEDA_FOTO_DETIK) {
            const sisa = Math.ceil(JEDA_FOTO_DETIK - selisih);
            return fail(429, `Setelah kirim 2 foto, tunggu ${sisa} detik lagi sebelum mengirim foto.`);
          }
        }
      }

      // Kata kasar ditolak, bukan disensor — sama seperti komentar. Daftar katanya bisa
      // diperluas/dimatikan admin & Developer lewat pengaturan `chat_filter`; daftar dasar
      // selalu aktif.
      const saringan = await saringanChat();
      if (saringan.enabled && !/^#stk (?:https?:\/\/|\/media\/)\S+$/.test(text) && cariKataKasarDengan(text.replace(/^#imgs [^\n]*/, ""), saringan.normal, saringan.pendek)) {
        return fail(400, "Pesan memuat kata yang tidak boleh dipakai. Tolong tulis dengan cara lain.");
      }

      const bodySimpan = normalisasiMediaDalamPesan(text);
      const inserted = await rows("global_messages", {
        method: "POST",
        headers: REPR,
        body: JSON.stringify({
          room_id: roomId,
          user_id: me.id.sub,
          body: bodySimpan,
          // Pengumuman bersifat satu arah: tidak bisa dibalas.
          reply_id: room.kind === "announcement" ? null : (payload.reply_id || null),
        }),
      });
      // Pesan baru mendorong pesan lama keluar jendela 50 terbaru: sapu foto Chat Global yang sudah tak terlihat.
      if (room.kind !== "announcement") {
        await pangkasChatGlobal(roomId);
        void sapuMediaGlobalLuarJendela();
      }
      // Hanya Pengumuman yang mengirim notifikasi; Chat Global tidak.
      if (room.kind === "announcement") {
        const siaran = kirimKeSemua(
          `Pengumuman · ${String(room.name ?? "Kyora")}`,
          text.startsWith("#stk ") ? "Ada stiker baru"
            : text.startsWith("#img") ? "Ada foto pengumuman baru"
            : text.startsWith("#poll ") ? `Polling baru: ${(() => { try { return String(JSON.parse(text.slice(6)).q ?? "").slice(0, 120); } catch { return ""; } })()}`
            : text.slice(0, 150),
          {
            jenis: "pengumuman",
            room: roomId,
            dari: me.id.sub,
            event_id: `pengumuman:${String((inserted[0] as any)?.id ?? "")}`,
            ...dataPengirim(me.row, resolveRole(me.id.email, me.row?.role)),
          },
          "",
          true,
        ).catch((err) => console.error("[kyora] push pengumuman gagal:", (err as Error).message));
        // deno-lint-ignore no-explicit-any
        const runtime = (globalThis as any).EdgeRuntime;
        if (runtime?.waitUntil) runtime.waitUntil(siaran);
        else await siaran;
      }
      // Chat Global tidak punya notifikasi — kecuali ada yang membalas pesan kita atau men-tag @handle.
      let penerimaBalasan = "";
      if (room.kind !== "announcement" && payload.reply_id) {
        try {
          const asal = await rows(
            `global_messages?select=user_id&id=eq.${enc(String(payload.reply_id))}&limit=1`,
          );
          const penerima = String(asal[0]?.user_id ?? "");
          penerimaBalasan = penerima;
          if (penerima && penerima !== me.id.sub) {
            const kabar = pushKeUser(
              penerima,
              `${namaTampil(me.row)} membalas pesanmu`,
              text.startsWith("#stk ") ? "Mengirim stiker"
                : (text.startsWith("#img") || text.startsWith("http")) ? "Mengirim sebuah foto" : text.slice(0, 150),
              {
                jenis: "balasan_global",
                room: roomId,
                dari: me.id.sub,
                // Satu balasan = satu push, walau permintaan kirim diulang (retry klien/jaringan).
                event_id: `balasan_global:${String(inserted[0]?.id ?? "")}`,
                // Dua id ikut dikirim supaya aplikasi bisa **masuk ke dalam** room lalu melompat ke
                // pesan yang tepat dengan sorotan: `pesan` adalah balasan barunya, `dibalas` adalah
                // pesan kita yang dibalas. Tanpa ini, mengetuk notifikasi hanya membuka room di
                // posisi terbaru dan pengguna harus mencari sendiri pesannya.
                pesan: String(inserted[0]?.id ?? ""),
                dibalas: String(payload.reply_id ?? ""),
                ...dataPengirim(me.row, resolveRole(me.id.email, me.row?.role)),
              },
            );
            // deno-lint-ignore no-explicit-any
            const runtime = (globalThis as any).EdgeRuntime;
            if (runtime?.waitUntil) runtime.waitUntil(kabar);
            else await kabar;
          }
        } catch (err) {
          console.error("[kyora] push balasan global gagal:", (err as Error).message);
        }
      }
      // Tag @handle: notifikasi untuk tiap orang yang disebut (yang sudah mengatur nama tag).
      if (room.kind !== "announcement") {
        const kabarTag = kirimPushTag({
          teks: text,
          pengirim: { sub: me.id.sub, row: me.row, peran: resolveRole(me.id.email, me.row?.role) },
          lokasi: "global",
          tempatId: roomId,
          pesanId: String((inserted[0] as any)?.id ?? ""),
          namaTempat: `Chat Global · ${String(room.name ?? "Kyora")}`,
          // Pemilik pesan yang dibalas sudah dapat kabar "membalas pesanmu".
          kecuali: penerimaBalasan ? new Set([penerimaBalasan]) : undefined,
        });
        // deno-lint-ignore no-explicit-any
        const runtimeTag = (globalThis as any).EdgeRuntime;
        if (runtimeTag?.waitUntil) runtimeTag.waitUntil(kabarTag);
        else await kabarTag;
      }
      // deno-lint-ignore no-explicit-any
      return ok({ ok: true, id: (inserted[0] as any)?.id ?? "" });
    }

    // Edit pesan global milik sendiri.
    if (path === "/global/messages" && method === "PUT") {
      const payload = await readBody();
      const me = await identifyAndSave(req, { sub: payload.sub, email: payload.email });
      if (!me) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "");
      const teks = String(payload.text ?? "").trim();
      if (!id || !teks) return fail(400, "id dan teks wajib");
      if (teks.length > 1000) return fail(400, "Pesan terlalu panjang (maks 1000)");
      if (/^#(imgs?|stk|gift) /.test(teks)) return fail(400, "Teks tidak valid");
      const filter = `global_messages?id=eq.${enc(id)}&user_id=eq.${enc(me.id.sub)}&deleted_at=is.null`;
      const asal = await rows(`${filter}&select=body&limit=1`);
      if (!asal.length) return fail(403, "Hanya pesanmu sendiri yang bisa diedit");
      const lama = String(asal[0].body ?? "");
      if (lama.startsWith("#stk ")) return fail(400, "Stiker tidak bisa diedit");
      if (lama.startsWith(POLA_GIFT)) return fail(400, "Giveaway tidak bisa diedit");
      const saringan = await saringanChat();
      if (saringan.enabled && cariKataKasarDengan(teks, saringan.normal, saringan.pendek)) {
        return fail(400, "Pesan memuat kata yang tidak boleh dipakai. Tolong tulis dengan cara lain.");
      }
      const isi = /^#imgs? /.test(lama)
        ? `${lama.split("\n")[0].replace(/^#img /, "#imgs ")}\n${teks}`
        : teks;
      await rows(filter, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ body: isi, edited_at: new Date().toISOString() }),
      });
      return ok({ ok: true });
    }

    /**
     * Hapus pesan global — atau **seluruh pesan satu room** (`all: true`).
     *
     * • Pesan **milik sendiri**: setiap pengguna boleh menghapusnya.
     * • Pesan **orang lain**: hanya **Developer Utama** (pemilik aplikasi) — admin dengan akses
     *   panel pun tidak bisa, sesuai kebijakan moderasi Kyora.
     * • `all: true` (bersihkan satu room): Developer Utama saja. Barisnya dihapus permanen
     *   dari database, jadi tidak menyisakan "Pesan dihapus".
     */
    if (path === "/global/messages" && method === "DELETE") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");

      const ownerUtama = OWNER_EMAILS.has(me.email.trim().toLowerCase());
      if (payload.all === true) {
        // Bersihkan seluruh pesan satu room — khusus Developer Utama.
        if (!ownerUtama) return fail(403, "Hanya Developer Utama yang bisa menghapus semua pesan room");
        const roomId = String(payload.room ?? "");
        if (!roomId) return fail(400, "Parameter room wajib");
        // Hapus permanen, termasuk sisa baris "Pesan dihapus" dari penghapusan sebelumnya.
        // Gift yang belum habis diklaim dipertahankan.
        if (sqldKlien) {
          await siapkanSkemaGift();
          await sqldKlien.sql([{
            sql: `DELETE FROM global_messages WHERE room_id = ? AND id NOT IN (
                    SELECT m.id FROM global_messages m
                      JOIN premium_gifts g ON m.body = '#gift ' || g.id
                     WHERE m.room_id = ? AND g.closed = 0 AND g.claimed < g.slots AND g.expires_at >= ?)`,
            args: [roomId, roomId, sekarangIso()],
          }]);
        } else {
          await rows(`global_messages?room_id=eq.${enc(roomId)}`, { method: "DELETE", headers: REPR });
        }
        void sapuMediaGlobalLuarJendela(true);
        return ok({ ok: true, all: true, room: roomId });
      }

      const id = String(payload.id ?? "");
      if (!id) return fail(400, "id wajib");

      const target = await rows(`global_messages?select=user_id,body&id=eq.${enc(id)}&limit=1`);
      if (!target.length) return fail(404, "Pesan tidak ditemukan");
      if (await giftMasihAktif(target[0].body)) return fail(409, GALAT_HAPUS_GIFT);
      const milikSendiri = String(target[0].user_id ?? "") === me.sub;
      if (!milikSendiri && !ownerUtama) {
        return fail(403, "Hanya Developer Utama yang bisa menghapus pesan orang lain");
      }

      // Moderasi lunak: barisnya tetap ada, isinya disembunyikan. Dengan begitu balasan yang
      // menunjuk ke pesan ini tidak menggantung, dan jejak moderasi tidak hilang.
      await rows(`global_messages?id=eq.${enc(id)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ deleted_at: new Date().toISOString(), deleted_by: me.sub }),
      });
      // Foto milik pesan global yang dihapus langsung dibuang dari server (stiker tetap aman).
      const mediaPesan = ekstrakSemuaMediaId(String(target[0].body ?? ""));
      if (mediaPesan.length) {
        void hapusMediaAman(mediaPesan, { hanyaJenis: ["chat_global", "lain"] });
      }
      return ok({ ok: true });
    }

    /** Buat atau ubah room global — khusus Developer. */
    if (path === "/global/rooms" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(me))) {
        return fail(403, "Hanya Developer yang boleh mengelola room global");
      }

      const kind = payload.kind === "announcement" ? "announcement" : "room";
      const patch = {
        name: String(payload.name ?? "").trim().slice(0, 60),
        description: String(payload.description ?? "").trim().slice(0, 200),
        kind,
        icon: String(payload.icon ?? "chat").trim().slice(0, 24) || "chat",
        sort_order: Number.isFinite(Number(payload.sort_order)) ? Number(payload.sort_order) : 0,
        slow_seconds: Math.max(0, Math.min(600, Number(payload.slow_seconds ?? 5) || 5)),
        is_active: payload.is_active !== false,
      };
      if (!patch.name) return fail(400, "Nama room wajib");

      const id = String(payload.id ?? "").trim();
      if (id) {
        await rows(`global_rooms?id=eq.${enc(id)}`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify(patch),
        });
        const saved = await rows(`global_rooms?select=*&id=eq.${enc(id)}&limit=1`);
        // deno-lint-ignore no-explicit-any
        return ok(mapGlobalRoom(saved[0] as any, 0));
      }

      // Slug dibuat dari nama supaya room selalu punya penanda yang mudah dibaca; kalau sudah
      // dipakai, ditambah angka.
      const dasar =
        (String(payload.slug ?? "").trim() || patch.name)
          .toLowerCase()
          .replace(/[^a-z0-9]+/g, "-")
          .replace(/^-+|-+$/g, "")
          .slice(0, 32) || "room";
      let slug = dasar;
      for (let i = 2; i < 50; i++) {
        const ada = await rows(`global_rooms?select=id&slug=eq.${enc(slug)}&limit=1`);
        if (!ada.length) break;
        slug = `${dasar}-${i}`;
      }

      const created = await rows("global_rooms", {
        method: "POST",
        headers: REPR,
        body: JSON.stringify({ ...patch, slug, created_by: me.email }),
      });
      // deno-lint-ignore no-explicit-any
      return ok(mapGlobalRoom(created[0] as any, 0));
    }

    /** Hapus room global — khusus Developer. `hard: true` menghapus pesannya juga. */
    if (path === "/global/rooms" && method === "DELETE") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(me))) {
        return fail(403, "Hanya Developer yang boleh menghapus room global");
      }
      const id = String(payload.id ?? "");
      if (!id) return fail(400, "id wajib");
      if (payload.hard === true) {
        await rows(`global_rooms?id=eq.${enc(id)}`, { method: "DELETE" });
        await sqldKlien?.hapusRoom(id);
        void sapuMediaGlobalLuarJendela(true);
      } else {
        // Bawaan: nonaktifkan saja. Pesannya tetap tersimpan kalau nanti room dihidupkan lagi.
        await rows(`global_rooms?id=eq.${enc(id)}`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify({ is_active: false }),
        });
      }
      return ok({ ok: true });
    }

    /** Tandai sebuah room sudah dibaca — dipakai badge pada ikon Chat. */
    if (path === "/global/read" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      const roomId = String(payload.room ?? "");
      if (!roomId) return fail(400, "Parameter room wajib");
      await rows("global_reads?on_conflict=user_id,room_id", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({
          user_id: me.sub,
          room_id: roomId,
          last_read_at: new Date().toISOString(),
        }),
      });
      return ok({ ok: true });
    }

    /**
     * **Hapus seluruh data aplikasi** — hanya Developer.
     *
     * Yang dihapus: bookmark, riwayat, komentar, kotak masuk, pesan & room Chat Global, penanda
     * baca, dan daftar pemblokiran. Yang **disimpan**: akun pengguna (`users` — supaya tidak ada
     * yang perlu login ulang) dan pengaturan aplikasi. Sesi login juga dibersihkan, kecuali sesi
     * pemanggil sendiri supaya ia tidak ikut terlempar keluar.
     *
     * Wajib menyertakan frasa konfirmasi yang persis — penghapusan tidak bisa dibatalkan, jadi
     * satu salah ketik tidak boleh menghapus apa pun.
     */
    if (path === "/admin/purge" && method === "POST") {
      const payload = await readBody();
      const me = await identify(req, payload.sub, payload.email);
      if (!me) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(me))) {
        return fail(403, "Hanya Developer yang boleh menghapus data aplikasi");
      }
      if (String(payload.confirm ?? "").trim().toUpperCase() !== KONFIRMASI_HAPUS) {
        return fail(400, `Ketik "${KONFIRMASI_HAPUS}" untuk mengonfirmasi`);
      }

      // Urutan penting: pesan dulu, baru room (kalau tidak, pesannya sudah terhapus duluan
      // lewat ON DELETE CASCADE — tidak berbahaya, tetapi laporannya jadi tidak akurat).
      const tabel: Array<[string, string]> = [
        ["bookmarks", "user_id=not.is.null"],
        ["history", "user_id=not.is.null"],
        ["episode_comments", "id=not.is.null"],
        ["inbox", "id=not.is.null"],
        ["global_messages", "id=not.is.null"],
        ["global_reads", "user_id=not.is.null"],
        ["bans", "user_id=not.is.null"],
      ];
      const laporan: Record<string, string> = {};
      for (const [nama, filter] of tabel) {
        try {
          await rows(`${nama}?${filter}`, { method: "DELETE" });
          laporan[nama] = "dihapus";
        } catch (err) {
          laporan[nama] = (err as Error).message;
        }
      }
      // Sesi: semua kecuali sesi yang sedang dipakai pemanggil.
      try {
        const sesiSaya = req.headers.get("x-kyora-session") ?? "";
        if (sesiSaya) {
          await rows(`sessions?token=neq.${enc(sesiSaya)}`, { method: "DELETE" });
        } else {
          await rows("sessions?token=not.is.null", { method: "DELETE" });
        }
        sesiCache.clear();
        laporan["sessions"] = "dibersihkan (sesi Developer sendiri dipertahankan)";
      } catch (err) {
        laporan["sessions"] = (err as Error).message;
      }
      // Bersihkan media lampiran chat & masukan yang tidak lagi dirujuk.
      try {
        await dbMedia(async (db) =>
          await db`DELETE FROM public.media WHERE kind IN ('chat_global', 'chat_pb', 'feedback')`);
        laporan["media_chat"] = "dihapus";
      } catch (err) {
        laporan["media_chat"] = (err as Error).message;
      }

      return ok({ ok: true, tabel: laporan, akun_dipertahankan: true });
    }

    /* ----------------------------------------------------------------------- gambar ---- */
    /**
     * Proksi gambar avatar. Alamat aslinya (alamat lama catbox/imgur) tidak pernah dikirim ke aplikasi; yang
     * dipakai adalah tautan ini. Sumbernya dibatasi ke layanan yang kita kelola, jadi endpoint
     * ini tidak bisa dipakai untuk memuat sembarang alamat.
     */
    if (path === "/img" && method === "GET") {
      const kode = q.get("u") ?? "";
      if (!kode) return fail(400, "Parameter u wajib");
      let asli = "";
      try {
        asli = base64urlDecode(kode);
      } catch {
        return fail(400, "Tautan gambar tidak sah");
      }
      // HTTPS saja dan host harus ada di daftar izin.
      if (!/^https:/i.test(asli) || !hostGambar(asli)) {
        return fail(400, "Sumber gambar tidak diizinkan");
      }
      try {
        // Redirect diikuti MANUAL dan tiap tujuan diperiksa ulang terhadap daftar izin. Dengan
        // `redirect: "follow"` bawaan, host yang diizinkan bisa mengalihkan server ini ke alamat
        // internal (SSRF) atau ke host mana pun.
        let tujuan = asli;
        let upstream: Response | null = null;
        for (let lompat = 0; lompat <= 3; lompat++) {
          const r = await fetch(tujuan, {
            headers: { "user-agent": "Kyora/1.0" },
            redirect: "manual",
            signal: AbortSignal.timeout(10_000),
          });
          if (r.status >= 300 && r.status < 400) {
            const lokasi = r.headers.get("location") ?? "";
            await r.body?.cancel().catch(() => {});
            let berikut = "";
            try {
              berikut = new URL(lokasi, tujuan).toString();
            } catch {
              return fail(502, "Gambar tidak bisa dimuat");
            }
            if (!/^https:/i.test(berikut) || !hostGambar(berikut)) {
              return fail(400, "Sumber gambar tidak diizinkan");
            }
            tujuan = berikut;
            continue;
          }
          upstream = r;
          break;
        }
        if (!upstream || !upstream.ok || !upstream.body) return fail(502, "Gambar tidak bisa dimuat");
        // Hanya gambar yang boleh disajikan: HTML/skrip dari host yang diizinkan tidak diteruskan.
        const tipe = (upstream.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
        if (!/^image\/(jpeg|png|webp|gif)$/.test(tipe)) {
          await upstream.body.cancel().catch(() => {});
          return fail(415, "Sumber bukan gambar");
        }
        const ukuran = Number(upstream.headers.get("content-length") ?? 0);
        if (Number.isFinite(ukuran) && ukuran > 25 * 1024 * 1024) {
          await upstream.body.cancel().catch(() => {});
          return fail(413, "Gambar terlalu besar");
        }
        return new Response(upstream.body, {
          status: 200,
          headers: {
            "content-type": tipe,
            "cache-control": "public, max-age=86400, s-maxage=604800",
            "access-control-allow-origin": "*",
            "x-content-type-options": "nosniff",
            "content-security-policy": "default-src 'none'; sandbox",
            "referrer-policy": "no-referrer",
          },
        });
      } catch (err) {
        console.error("[kyora] /img gagal:", (err as Error).message);
        return fail(502, "Gambar tidak bisa diambil");
      }
    }

    /* -------------------------------------------------------------------- pengaturan ---- */
    // Dibaca TANPA login: pengumuman dan mode perawatan harus bisa diketahui sebelum masuk,
    // karena keduanya bisa memblokir aplikasi. Isinya bukan rahasia.
    if (path === "/settings" && method === "GET") {
      // Info rilis disegarkan sendiri (paling sering sekali per 15 menit) supaya pengguna
      // ditawari pembaruan begitu APK baru terbit — tanpa perlu ada yang menekan tombol.
      await refreshReleaseIfStale().catch(() => {});
      const found = await rows("app_settings?select=key,value");
      const out: Record<string, unknown> = {};
      // deno-lint-ignore no-explicit-any
      for (const r of found as any[]) out[r.key] = nilaiPengaturan(r.key, r.value);
      // Filter Chat Global SELALU ikut dikirim — juga saat belum pernah disimpan — supaya
      // Panel bisa menampilkan daftar kata bawaan dan pengaturannya tanpa nilai kosong.
      out.chat_filter = nilaiChatFilter(out.chat_filter);
      return ok(out);
    }

    // Hanya pemilik yang boleh mengubah.
    if (path === "/settings" && method === "PUT") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      const pemilikAsli = OWNER_EMAILS.has(who.email.trim().toLowerCase());
      if (!pemilikAsli && !(await bolehPanel(who))) {
        return fail(403, "Hanya Developer dan admin yang boleh mengubah pengaturan");
      }
      const key = String(payload.key ?? "");
      if (!SETTING_KEYS.has(key)) return fail(400, "Kunci pengaturan tidak dikenal");
      // Kunci sensitif hanya boleh diubah Developer: mode perawatan bisa mengunci seluruh
      // aplikasi, `avatar_icons` mengatur konten khusus Dev, dan `update` mengendalikan rilis.
      if (!pemilikAsli && SETTING_KEYS_DEV.has(key)) {
        return fail(403, "Pengaturan ini hanya bisa diubah Developer");
      }
      // Ikon profil dikirim lewat proksi, jadi URL-nya dikembalikan ke aslinya sebelum disimpan.
      // chat_filter: simpan HANYA pengaturannya — daftar kata bawaan selalu dihitung ulang
      // dari kode server, tidak pernah ikut tersimpan (bisa jadi usang kalau ikut disimpan).
      let value: unknown = key === "avatar_icons"
        ? tanpaProksiIkon(payload.value ?? {})
        : (payload.value ?? {});
      if (key === "chat_filter" && value && typeof value === "object" && !Array.isArray(value)) {
        const f = value as Record<string, unknown>;
        value = {
          enabled: f.enabled !== false,
          extra_words: Array.isArray(f.extra_words) ? f.extra_words : [],
          disabled_base: Array.isArray(f.disabled_base) ? f.disabled_base : [],
        };
      }
      let ikonLama: string[] = [];
      if (key === "avatar_icons") {
        const prev = await rows("app_settings?select=value&key=eq.avatar_icons&limit=1").catch(() => []);
        const prevItems = Array.isArray(prev[0]?.value?.items) ? prev[0].value.items : [];
        // deno-lint-ignore no-explicit-any
        ikonLama = prevItems.map((it: any) => String(it?.url ?? "")).filter(Boolean);
      }
      await rows("app_settings?on_conflict=key", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({ key, value, updated_at: new Date().toISOString() }),
      });
      if (key === "avatar_icons" && ikonLama.length) {
        const baruItems = Array.isArray((value as { items?: unknown[] })?.items)
          ? (value as { items: Array<{ url?: string }> }).items
          : [];
        const idBaru = new Set(baruItems.map((it) => ekstrakMediaId(String(it?.url ?? ""))).filter(Boolean));
        const dibuang = ikonLama.map((u) => ekstrakMediaId(u)).filter((id): id is string => !!id && !idBaru.has(id));
        if (dibuang.length) {
          void hapusMediaAman(dibuang, { hanyaJenis: ["ikon", "avatar", "lain"] });
        }
      }
      // Filter Chat Global dibaca dengan cache 30 detik — setelah diubah, buang cache supaya
      // perubahan langsung berlaku tanpa menunggu.
      if (key === "chat_filter") lupakanCacheSaringan();
      if (key === "gift_limits") cacheBatasGift = null;
      if (key === "reward_level") cacheHadiahLevel = null;
      const saved = await rows(`app_settings?select=key,value&key=eq.${enc(key)}`);
      return ok(saved[0] ?? { key, value });
    }

    /* -------------------------------------------------------- persetujuan Developer ---- */

    /**
     * Daftar permintaan tindakan admin (angkat admin / blokir / cabut blokir).
     *
     * Developer melihat semua permintaan; admin biasa hanya melihat permintaannya sendiri —
     * itulah yang ditampilkan sebagai "menunggu persetujuan" di Panel Admin.
     */
    if (path === "/staff-requests" && method === "GET") {
      const who = await identify(req, q.get("sub"), q.get("email"));
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Developer atau Admin yang boleh melihat permintaan");
      }
      const lengkap = await bolehLangsung(who);
      const status = String(q.get("status") ?? "").trim();
      let filter = "";
      if (status) filter += `&status=eq.${enc(status)}`;
      if (!lengkap) filter += `&requested_by=eq.${enc(who.sub)}`;
      const found = await rows(
        `staff_requests?select=*&order=created_at.desc&limit=200${filter}`,
      );
      // deno-lint-ignore no-explicit-any
      return ok((found as any[]).map((r) => ({
        id: r.id,
        kind: r.kind,
        target_id: r.target_id ?? "",
        target_name: r.target_name ?? "",
        target_public_id: r.target_public_id ?? "",
        target_avatar: proxyAvatar(r.target_avatar) ?? "",
        reason: r.reason ?? "",
        tag: String(r.payload?.tag ?? ""),
        admin_name: String(r.payload?.name ?? ""),
        until_ms: Number(r.payload?.until_ms ?? 0),
        requested_by: r.requested_by ?? "",
        requested_by_name: r.requested_by_name ?? "",
        status: r.status ?? "pending",
        decided_by: r.decided_by ?? "",
        decided_at: ms(r.decided_at),
        created_at: ms(r.created_at),
      })));
    }

    /** Setujui atau tolak satu permintaan — khusus Developer. */
    if (path === "/staff-requests/decide" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanel(who))) {
        return fail(403, "Hanya Developer yang boleh menyetujui permintaan");
      }
      const id = String(payload.id ?? "").trim();
      if (!id) return fail(400, "id wajib");
      const approve = payload.approve === true;
      const found = await rows(`staff_requests?select=*&id=eq.${enc(id)}&limit=1`);
      if (!found.length) return fail(404, "Permintaan tidak ditemukan");
      // deno-lint-ignore no-explicit-any
      const reqRow = found[0] as any;
      if (reqRow.status !== "pending") return fail(400, "Permintaan ini sudah diputuskan");

      if (approve) {
        const target = await rows(
          `users?select=id,email,name,username,role&id=eq.${enc(String(reqRow.target_id))}&limit=1`,
        );
        if (!target.length) return fail(404, "Akun tujuan sudah tidak ada");
        const targetEmail = String(target[0].email ?? "").toLowerCase();
        if (!OWNER_EMAILS.has(targetEmail)) {
          if (reqRow.kind === "admin") {
            // deno-lint-ignore no-explicit-any
            const p: any = reqRow.payload ?? {};
            const patch: Record<string, unknown> = {
              role: "admin",
              added_by: reqRow.requested_by_name || reqRow.requested_by || who.email,
            };
            const tag = String(p.tag ?? "").trim().slice(0, 24);
            const nama = String(p.name ?? "").trim().slice(0, 40);
            patch.tag = tag;
            if (nama) patch.name = nama;
            const badge = String(p.admin_tag_style ?? "").trim().toLowerCase().slice(0, 48);
            if (badge) patch.admin_tag_style = badge;
            await rows(`users?id=eq.${enc(String(target[0].id))}`, {
              method: "PATCH",
              headers: REPR,
              body: JSON.stringify(patch),
            });
          } else if (reqRow.kind === "ban") {
            // deno-lint-ignore no-explicit-any
            const p: any = reqRow.payload ?? {};
            const until = Number(p.until_ms ?? reqRow.until_ms ?? 0) || 0;
            const reason = String(p.reason ?? reqRow.reason ?? "").trim();
            await rows("bans?on_conflict=user_id", {
              method: "POST",
              headers: MERGE,
              body: JSON.stringify({
                user_id: String(target[0].id),
                email: targetEmail,
                name: target[0].name ?? "",
                reason,
                until_ms: until,
                banned_by: who.email,
              }),
            });
            lupakanCacheBan();
          } else if (reqRow.kind === "unban") {
            await rows(`bans?user_id=eq.${enc(String(reqRow.target_id))}`, { method: "DELETE" });
            lupakanCacheBan();
          }
        }
      }

      const status = approve ? "approved" : "rejected";
      await rows(`staff_requests?id=eq.${enc(id)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({
          status,
          decided_by: who.email,
          decided_at: new Date().toISOString(),
        }),
      });
      return ok({ ok: true, id, status });
    }

    /** Batalkan permintaan yang masih menunggu — oleh pembuatnya sendiri, atau Developer. */
    if (path === "/staff-requests" && method === "DELETE") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      const id = String(payload.id ?? "").trim();
      if (!id) return fail(400, "id wajib");
      const found = await rows(`staff_requests?select=id,status,requested_by&id=eq.${enc(id)}&limit=1`);
      if (!found.length) return fail(404, "Permintaan tidak ditemukan");
      if (String(found[0].status) !== "pending") return fail(400, "Permintaan ini sudah diputuskan");
      const milikSendiri = String(found[0].requested_by) === who.sub;
      if (!milikSendiri && !(await bolehLangsung(who))) {
        return fail(403, "Kamu tidak boleh membatalkan permintaan ini");
      }
      await rows(`staff_requests?id=eq.${enc(id)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({
          status: "rejected",
          decided_by: who.email,
          decided_at: new Date().toISOString(),
        }),
      });
      return ok({ ok: true, id, status: "rejected" });
    }

    /* ------------------------------------------------------------------------- admin ---- */
    if (path === "/admins" && method === "GET") {
      // Keamanan: daftar admin memuat alamat email — dulu endpoint ini terbuka TANPA LOGIN,
      // sehingga siapa pun bisa memanen email semua admin aplikasi. Sekarang wajib login,
      // dan hanya Developer/admin yang boleh melihatnya (dipakai Panel Admin).
      const whoAdmins = await identify(req, q.get("sub"), q.get("email"));
      if (!whoAdmins) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(whoAdmins))) {
        return fail(403, "Hanya Developer atau Admin yang boleh melihat daftar admin");
      }
      const found = await rows(
        "users?select=id,public_id,email,name,avatar_url,role,added_by,tag,is_developer,dev_tag_style,admin_tag_style,avatar_frame,leader_level_rank,leader_donor_rank,leader_giveaway_rank,premium_until,premium_tag_style&role=eq.admin&order=created_at.asc",
      );
      // deno-lint-ignore no-explicit-any
      return ok((found as any[]).map((r) => ({
        id: r.id,
        public_id: r.public_id ?? "",
        email: r.email,
        name: r.name ?? "",
        avatar_url: proxyAvatar(r.avatar_url),
        addedBy: r.added_by ?? null,
        isOwner: OWNER_EMAILS.has(String(r.email ?? "").trim().toLowerCase()),
        tag: r.tag ?? "",
        isDeveloper: isDeveloperRow(r),
        adminTagStyle: r.admin_tag_style ?? "",
        avatar_frame: bingkaiSah(r),
      })));
    }

    if (path === "/admins" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      // Admin juga boleh mengangkat admin baru (Panel Admin). Yang tetap owner-only:
      // mengatur akses panel Developer (is_developer) di bawah.
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Developer atau Admin yang boleh menambah admin");
      }
      // Target bisa ditentukan lewat email ATAU user_id (aplikasi memilih dari daftar pengguna).
      const targetEmail = String(payload.email ?? "").trim().toLowerCase();
      const targetId = String(payload.user_id ?? "").trim();
      const target = targetId
        ? await rows(
          `users?select=id,email,name,username,avatar_url,public_id,role&id=eq.${enc(targetId)}&limit=1`,
        )
        : await rows(
          `users?select=id,email,name,username,avatar_url,public_id,role&email=eq.${enc(targetEmail)}&limit=1`,
        );
      if (!target.length) return fail(404, "Pengguna itu belum pernah masuk ke Kyora");
      const email = String(target[0].email ?? "").toLowerCase();
      if (OWNER_EMAILS.has(email)) return ok({ ok: true, email });
      // Sudah admin? Tolak — tidak ada pengangkatan ganda.
      if (String(target[0].role ?? "") === "admin") {
        return fail(400, "Akun itu sudah menjadi admin");
      }

      // Nama tampilan dan label (jabatan) bisa diatur langsung saat mengangkat admin.
      const tag = String(payload.tag ?? "").trim().slice(0, 24);
      const nama = String(payload.name ?? "").trim().slice(0, 40);
      const badgeStyle = String(payload.admin_tag_style ?? "").trim().toLowerCase().slice(0, 48);
      const pemilikAsli = OWNER_EMAILS.has(who.email.trim().toLowerCase());

      // Hanya pemilik asli yang boleh mengatur akses panel Developer.
      if (typeof payload.is_developer === "boolean" && payload.is_developer && !pemilikAsli) {
        return fail(403, "Hanya pemilik asli yang boleh memberi akses panel Developer");
      }

      // Admin biasa TIDAK langsung mengangkat admin: permintaannya menunggu Developer utama.
      if (!(await bolehLangsung(who))) {
        const sudah = await rows(
          `staff_requests?select=id&kind=eq.admin&status=eq.pending&target_id=eq.${enc(String(target[0].id))}&limit=1`,
        );
        if (sudah.length) {
          return ok({
            ok: true,
            pending: true,
            request_id: sudah[0].id,
            message: "Permintaan pengangkatan admin ini sudah menunggu persetujuan Developer",
          });
        }
        const dibuat = await rows("staff_requests", {
          method: "POST",
          headers: REPR,
          body: JSON.stringify({
            kind: "admin",
            target_id: String(target[0].id),
            target_name: nama || namaTampil(target[0]),
            target_email: email,
            target_public_id: String(target[0].public_id ?? ""),
            target_avatar: String(proxyAvatar(target[0].avatar_url) ?? ""),
            reason: "",
            payload: {
              tag,
              name: nama,
              admin_tag_style: badgeStyle,
              is_developer: typeof payload.is_developer === "boolean" ? payload.is_developer : false,
            },
            requested_by: who.sub,
            requested_by_name: who.name || who.email,
          }),
        });
        await kabarkanPermintaanBaru(
          who,
          "admin",
          nama || namaTampil(target[0]),
          tag ? `jabatan ${tag}` : "",
        );
        return ok({
          ok: true,
          pending: true,
          request_id: dibuat[0]?.id ?? "",
          message: "Permintaan pengangkatan admin dikirim. Menunggu persetujuan Developer.",
        });
      }

      // deno-lint-ignore no-explicit-any
      const patch: any = { role: "admin", added_by: who.email };
      patch.tag = tag;
      // `name` opsional: kalau diisi, nama tampilan admin ikut diganti. Kalau kosong, nama yang
      // sudah dipakai akun itu dibiarkan — mengangkat admin tidak boleh menghapus namanya.
      if (nama) patch.name = nama;
      if (badgeStyle) patch.admin_tag_style = badgeStyle;
      // Akses panel Developer hanya boleh DIUBAH pemilik asli. Admin biasa yang mengangkat
      // admin baru tidak perlu mengirim `is_developer` sama sekali; kalau ia tetap mengirim
      // `false` (nilai bawaan), itu bukan perubahan apa pun dan harus diabaikan — bukan
      // ditolak. Inilah yang dulu membuat Panel Admin SELALU gagal saat mengangkat admin:
      // aplikasi mengirim `is_developer:false`, server menolaknya dengan 403.
      if (typeof payload.is_developer === "boolean" && pemilikAsli) {
        patch.is_developer = payload.is_developer;
      }
      await rows(`users?id=eq.${enc(String(target[0].id))}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify(patch),
      });
      return ok({
        ok: true,
        email,
        name: patch.name ?? "",
        tag: patch.tag,
        is_developer: patch.is_developer ?? false,
      });
    }

    /** Ganti gaya pita tag ADMIN seorang admin — Developer ATAU admin biasa (Panel Admin). */
    if (path === "/admins/badge-style" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      // Fitur atur gaya badge dipindah dari Panel Developer ke Panel Admin, jadi admin biasa
      // juga berhak menyimpan gaya badge — bukan lagi hanya pemilik.
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Developer atau admin yang boleh mengatur gaya badge");
      }
      const userId = String(payload.user_id ?? "").trim();
      if (!userId) return fail(400, "user_id wajib");
      const gaya = String(payload.style ?? "").trim().toLowerCase().slice(0, 48);
      await rows(`users?id=eq.${enc(userId)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ admin_tag_style: gaya }),
      });
      return ok({ ok: true, style: gaya });
    }

    if (path === "/admins" && method === "DELETE") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      // Hanya pemilik/Developer utama. Admin biasa — sekalipun diangkat lebih dulu — tidak
      // boleh mencabut status admin siapa pun, termasuk admin lain. Aturan ini juga dijaga di
      // aplikasi: Panel Admin tidak lagi menampilkan tombol "Cabut admin".
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase())) {
        return fail(403, "Hanya Developer yang boleh mencabut admin");
      }
      const email = String(payload.email ?? "").trim().toLowerCase();
      if (OWNER_EMAILS.has(email)) return fail(400, "Pemilik aplikasi tidak bisa dicabut");
      const changed = await rows(`users?email=eq.${enc(email)}`, {
        method: "PATCH",
        headers: REPR,
        // Label dan akses panel ikut dicabut: keduanya bagian dari status admin, jadi tidak
        // boleh tertinggal setelah adminnya dicabut.
        body: JSON.stringify({
          role: "member",
          added_by: null,
          tag: "",
          is_developer: false,
          avatar_frame: "",
          admin_tag_style: "",
          dev_tag_style: "",
        }),
      });
      if (!changed.length) return fail(404, "Admin tidak ditemukan");
      return ok({ ok: true, email });
    }

    /* ------------------------------------------------ gaya pita tag Developer ---- */
    // Gaya pita tag DEVELOPER. HANYA pemilik asli yang boleh mengubahnya - bukan admin lain,
    // dan bukan pemegang akses panel Developer. Gaya ini tampil di komentar dan obrolan.
    /* ------------------------------------------------------------------- premium ---- */
    /** Info premium milik sendiri, daftar paket, transaksi menunggu, dan riwayat penolakan terakhir. */
    if (path === "/premium" && method === "GET") {
      await siapkanSkemaPremium();
      const who = await identify(req);
      if (!who) return fail(401, "Login Google diperlukan");
      await susulanPremiumUntuk(who.sub);
      // Riwayat yang sudah dihapus Developer dari Panel Transaksi ikut hilang di sisi pengguna.
      const tersembunyi = await riwayatTersembunyi(who.sub);
      const prem = await sedangPremium(who.sub);
      // deno-lint-ignore no-explicit-any
      const userRow = (await rows<any>(
        `users?select=premium_started_at,premium_package&id=eq.${enc(who.sub)}&limit=1`,
      ))[0] ?? {};
      // deno-lint-ignore no-explicit-any
      const riwayat = (await rows<any>(
        `premium_requests?select=id,package_name,amount,status,rejection_reason,created_at,decided_at&user_id=eq.${enc(who.sub)}&order=created_at.desc&limit=40`,
      )).filter((r) => !tersembunyi.has(String(r.id))).slice(0, 20);
      // Pengajuan manual (unggah bukti bayar) yang masih menunggu keputusan Developer Utama,
      // dan penolakan terakhir supaya pengguna tahu alasannya sebelum mengirim ulang.
      // deno-lint-ignore no-explicit-any
      const menunggu = (await rows<any>(
        `premium_requests?select=id,package_id,package_name,amount,duration_days,proof_url,note,status,created_at&user_id=eq.${enc(who.sub)}&status=eq.pending&order=created_at.desc&limit=5`,
      )).find((r) => !tersembunyi.has(String(r.id)));
      // deno-lint-ignore no-explicit-any
      const ditolakTerakhir = !menunggu ? (await rows<any>(
        `premium_requests?select=id,package_name,amount,rejection_reason,decided_at&user_id=eq.${enc(who.sub)}&status=eq.rejected&order=decided_at.desc&limit=5`,
      )).find((r) => !tersembunyi.has(String(r.id))) : null;
      // Pesanan Midtrans yang tidak berakhir lunas tetap tampil di riwayat (lunas sudah ada di
      // `premium_requests` sebagai transaksi disetujui), dan pesanan yang masih menunggu bayar dikirim
      // supaya aplikasi bisa melanjutkannya setelah kembali dari latar belakang atau dibuka ulang.
      let midtransRiwayat: Array<Record<string, unknown>> = [];
      let midtransMenunggu: PesananMidtrans | null = null;
      try {
        const [gagal, tunggu] = await sqldWajib().sql([
          {
            sql: `SELECT * FROM premium_midtrans WHERE user_id = ? AND status IN ('failed', 'expired', 'refunded')
                   ORDER BY created_at DESC LIMIT 20`,
            args: [who.sub],
          },
          {
            sql: `SELECT * FROM premium_midtrans WHERE user_id = ? AND status = 'pending' AND expires_at > ?
                   ORDER BY created_at DESC LIMIT 1`,
            args: [who.sub, new Date().toISOString()],
          },
        ]);
        const alasanGagal: Record<string, string> = {
          failed: "Pembayaran gagal atau dibatalkan",
          expired: "Waktu pembayaran habis",
          refunded: "Dana pembayaran dikembalikan",
        };
        midtransRiwayat = gagal
          .map(urutPesananMidtrans)
          .filter((p) => !tersembunyi.has(p.order_id))
          .map((p) => ({
            id: p.order_id,
            package_name: p.package_name,
            amount: p.amount,
            status: "rejected",
            rejection_reason: alasanGagal[p.status] ?? "Pembayaran tidak selesai",
            created_at: Date.parse(p.created_at) || 0,
            decided_at: Date.parse(p.updated_at) || 0,
          }));
        if (tunggu[0]) {
          const p = urutPesananMidtrans(tunggu[0]);
          if (!tersembunyi.has(p.order_id)) midtransMenunggu = p;
        }
      } catch (e) {
        console.error("[kyora] riwayat Midtrans gagal dibaca:", (e as Error).message);
      }
      const riwayatGabung = [
        ...riwayat.map((r) => ({
          id: r.id,
          package_name: r.package_name ?? "1 Bulan",
          amount: Number(r.amount) || HARGA_PREMIUM,
          status: r.status,
          rejection_reason: r.rejection_reason ?? "",
          created_at: ms(r.created_at),
          decided_at: r.decided_at ? ms(r.decided_at) : 0,
        })),
        ...midtransRiwayat,
        // deno-lint-ignore no-explicit-any
      ].sort((a: any, b: any) => Number(b.created_at) - Number(a.created_at)).slice(0, 20);
      const mode = await modeBayar();
      const daftarPaket = await paketPremiumAktif();
      // Peristiwa perolehan Premium terbaru (sumber + status sebelum) untuk popup Unlock
      // Premium lintas perangkat. Gagal baca (tabel belum ada) tidak boleh menjatuhkan layar.
      // deno-lint-ignore no-explicit-any
      let eventPremium: any[] = [];
      try {
        const barisEvent = await rows(
          `premium_events?select=id,source,premium_before,premium_until,package_name,duration_days,from_id,created_at` +
            `&user_id=eq.${enc(who.sub)}&order=created_at.desc&limit=20`,
        );
        const dariIds = [...new Set(barisEvent.map((r) => String(r.from_id ?? "")).filter(Boolean))];
        const namaDari = new Map<string, string>();
        if (dariIds.length) {
          const pengirim = await rows(
            `users?select=id,name,username&id=in.(${dariIds.map(enc).join(",")})&limit=${dariIds.length}`,
          );
          for (const u of pengirim) namaDari.set(String(u.id), namaTampil(u));
        }
        eventPremium = barisEvent.map((r) => ({
          id: String(r.id),
          source: String(r.source),
          premium_before: r.premium_before === true,
          until: r.premium_until ? ms(r.premium_until) : 0,
          package_name: String(r.package_name ?? ""),
          duration_days: Number(r.duration_days) || 0,
          from_id: String(r.from_id ?? ""),
          from_name: namaDari.get(String(r.from_id ?? "")) ?? "",
          created_at: ms(r.created_at),
        }));
      } catch (e) {
        console.error("[kyora] event Premium gagal dibaca:", (e as Error).message);
      }
      return ok({
        events: eventPremium,
        payment_mode: mode,
        history: riwayatGabung,
        midtrans_siap: midtransSiap(),
        midtrans_pending: midtransMenunggu ? pesananMidtransKeApp(midtransMenunggu) : null,
        price: (await paketPremiumAktif())[0]?.price ?? HARGA_PREMIUM,
        days: 30,
        // Mode manual: tiap paket membawa QRIS dinamis sesuai nominalnya.
        packages: mode === "manual"
          ? await Promise.all(daftarPaket.map(async (p) => ({ ...p, qris: await qrisPaket(p.price) })))
          : daftarPaket,
        qris: await qrisPaket(daftarPaket[0]?.price ?? HARGA_PREMIUM),
        active: prem.aktif,
        until: prem.until,
        started_at: userRow.premium_started_at ? ms(userRow.premium_started_at) : 0,
        package_name: userRow.premium_package ?? "",
        pending: !!menunggu,
        pending_at: menunggu ? ms(menunggu.created_at) : 0,
        pending_request: menunggu ? {
          id: menunggu.id,
          package_id: menunggu.package_id ?? "1m",
          package_name: menunggu.package_name ?? "1 Bulan",
          amount: Number(menunggu.amount) || HARGA_PREMIUM,
          duration_days: Number(menunggu.duration_days) || 30,
          proof_url: proxyAvatar(menunggu.proof_url),
          note: menunggu.note ?? "",
          status: menunggu.status,
          created_at: ms(menunggu.created_at),
        } : null,
        last_rejected: ditolakTerakhir ? {
          id: ditolakTerakhir.id,
          package_name: ditolakTerakhir.package_name ?? "1 Bulan",
          amount: Number(ditolakTerakhir.amount) || HARGA_PREMIUM,
          rejection_reason: ditolakTerakhir.rejection_reason ?? "",
          decided_at: ditolakTerakhir.decided_at ? ms(ditolakTerakhir.decided_at) : 0,
        } : null,
      });
    }

    if (path === "/premium/gift" && method === "GET") {
      await siapkanSkemaGift();
      await kembalikanGift();
      const ids = (q.get("ids") ?? "").split(",").map((v) => v.trim().toLowerCase())
        .filter((v) => /^[0-9a-f-]{36}$/.test(v)).slice(0, 50);
      if (!ids.length) return ok({});
      const me = await identify(req);
      const aku = me?.sub ?? "";
      const [daftar] = await sqldWajib().sql([{
        sql: `SELECT g.id, g.from_id, g.days, g.slots, g.claimed, g.closed, g.expires_at, g.message, g.claim_at,
                     EXISTS (SELECT 1 FROM premium_gift_claims c
                              WHERE c.gift_id = g.id AND c.user_id = ?) AS diklaim
                FROM premium_gifts g
               WHERE g.to_id IS NULL AND g.id IN (${ids.map(() => "?").join(",")})`,
        args: [aku, ...ids],
      }]);
      const diterima = await hariDiterimaHariIni(aku);
      const batas = await batasGift();
      const jamPremium = aku ? await jamPremiumTersisa(aku) : 0;
      const klaimTutup = batas.premiumMaksHari > 0 && jamPremium >= batas.premiumMaksHari * 24;
      const alasanTutup = klaimTutup
        ? `Premium kamu masih ${Math.floor(jamPremium / 24)} hari, klaim ditutup sampai sisanya di bawah ` +
          `${batas.premiumMaksHari} hari.`
        : "";
      const sekarang = sekarangIso();
      const hadiah = await hadiahLevel();
      const hasil: Record<string, unknown> = {};
      for (const g of daftar) {
        hasil[String(g.id)] = {
          days: Number(g.days),
          slots: Number(g.slots),
          claimed: Number(g.claimed),
          mine: Number(g.diklaim) === 1,
          own: g.from_id === aku,
          ended: Number(g.closed) === 1 || String(g.expires_at) < sekarang,
          // Selalu false: APK lama (< 2.82.3) menampilkan teks "Premium-mu sudah 30 hari atau lebih" (keliru)
          // bila true, dan teksnya tidak bisa diubah dari server. Batasnya tetap ditegakkan di `klaimGift`,
          // yang mengirim pesan yang benar saat tombol klaim diketuk.
          full: false,
          // Klaim ditutup karena sisa Premium penerima sudah mencapai `premium_maks_hari`.
          claim_closed: klaimTutup,
          claim_closed_reason: alasanTutup,
          claim_max_hours: batas.premiumMaksHari * 24, // APK lama membaca jam
          claim_max_days: batas.premiumMaksHari,
          premium_hours: Math.floor(jamPremium),
          received_today: diterima,
          message: String(g.message ?? ""),
          // Sisa waktu (bukan jam server) supaya jam HP yang meleset tidak mengganggu timer.
          claim_in_ms: Math.max(0, (Date.parse(String(g.claim_at ?? "")) || 0) - Date.now()),
          limit_days: batas.klaimHari,
          reset_in_ms: msSampaiReset(batas.jendelaKlaimHari, batas.resetJam),
          fee_per_day: POTONGAN_GIFT_PER_HARI,
          xp_per_day: hadiah.levelPerHariGift * 1000,
          kyrstal_per_level: hadiah.kyrstalPerLevel,
          kyrstal_per_day: hadiah.levelPerHariGift * hadiah.kyrstalPerLevelGift,
        };
      }
      return ok(hasil);
    }

    /** Kirim gift ke satu user (`to`), atau buat giveaway di room chat / komentar episode. */
    if (path === "/premium/gift" && method === "POST") {
      await siapkanSkemaGift();
      const payload = await readBody();
      const me = await identifyAndSave(req, { sub: payload.sub, email: payload.email });
      if (!me) return fail(401, "Login Google diperlukan");
      await kembalikanGift();

      const hari = Number(payload.days);
      const ke = String(payload.to ?? "").trim();
      const room = String(payload.room ?? "").trim();
      const episode = String(payload.episode_slug ?? "").trim();
      const orang = ke ? 1 : Number(payload.slots);
      const maksHariGift = ke ? GIFT_PRIBADI_MAKS_TEKNIS : GIFT_MAKS_HARI;
      if (!Number.isInteger(hari) || hari < 1 || hari > maksHariGift) {
        return fail(400, `Jumlah hari harus 1–${maksHariGift}`);
      }
      if (!Number.isInteger(orang) || orang < 1 || orang > GIFT_MAKS_ORANG) {
        return fail(400, `Jumlah orang harus 1–${GIFT_MAKS_ORANG}`);
      }
      if (ke) {
        if (ke === me.id.sub) return fail(400, "Tidak bisa gift ke diri sendiri");
        const ada = await rows(`users?select=id&id=eq.${enc(ke)}&limit=1`);
        if (!ada.length) return fail(404, "Penerima tidak ditemukan");
      } else if (room) {
        const r = await rows(`global_rooms?select=kind,is_active&id=eq.${enc(room)}&limit=1`);
        // deno-lint-ignore no-explicit-any
        const info = r[0] as any;
        if (!info || info.is_active === false) return fail(404, "Room tidak tersedia");
        if (info.kind === "announcement") return fail(400, "Giveaway tidak bisa dibuat di Pengumuman");
      } else if (!episode) {
        return fail(400, "Tujuan gift belum dipilih");
      }

      const pesan = String(payload.message ?? "").trim().slice(0, 100);
      if (pesan) {
        const saringan = await saringanChat();
        if (saringan.enabled && cariKataKasarDengan(pesan, saringan.normal, saringan.pendek)) {
          return fail(400, "Pesan gift memuat kata yang tidak boleh dipakai.");
        }
      }
      const jeda = Math.max(0, Math.min(10, Math.floor(Number(payload.delay_seconds) || 0)));
      // `context` dari aplikasi (profil | chat_global | komentar); versi lama ditebak dari tujuan.
      const konteks = konteksGift(payload.context, ke, room);
      const gift = await buatGift(me.id.sub, ke || null, hari, orang, pesan, jeda, konteks);
      if ("galat" in gift) return fail(400, gift.galat);

      if (ke) {
        await pushKeUser(
          ke,
          `${namaTampil(me.row)} memberimu Premium`,
          `${gift.hari} hari Premium sudah aktif di akunmu.`,
          {
            jenis: "gift",
            dari: me.id.sub,
            event_id: `gift:${gift.id}`,
            ...dataPengirim(me.row, resolveRole(me.id.email, me.row?.role)),
          },
        ).catch(() => {});
      } else {
        let pesanGift: unknown[] = [];
        try {
          pesanGift = await rows(room ? "global_messages" : "episode_comments", {
            method: "POST",
            headers: REPR,
            body: JSON.stringify(
              room ? { room_id: room, user_id: me.id.sub, body: POLA_GIFT + gift.id, reply_id: null } : {
                episode_slug: episode,
                anime_slug: String(payload.anime_slug ?? ""),
                user_id: me.id.sub,
                parent_id: null,
                body: POLA_GIFT + gift.id,
              },
            ),
          });
        } catch (err) {
          // Pesannya gagal terkirim: saldo pemberi dikembalikan.
          await kembalikanGift(gift.id);
          throw err;
        }
        // Giveaway di Chat Global: kabari semua perangkat yang notifikasinya aktif, supaya yang
        // sedang tidak membuka room tetap sempat mengklaim. (Giveaway di komentar episode tidak.)
        if (room) {
          const siaran = kirimKeSemua(
            `🎁 ${namaTampil(me.row)} bagi-bagi Premium`,
            `${gift.hari} hari Premium untuk ${gift.orang} orang${pesan ? ` — ${pesan}` : ""}. Ketuk untuk klaim!`,
            {
              jenis: "giveaway_global",
              room,
              // Id pesannya ikut dikirim supaya aplikasi bisa melompat langsung ke kartu gift-nya.
              // deno-lint-ignore no-explicit-any
              pesan: String((pesanGift[0] as any)?.id ?? ""),
              dari: me.id.sub,
              event_id: `giveaway:${gift.id}`,
              ...dataPengirim(me.row, resolveRole(me.id.email, me.row?.role)),
            },
            "",
            true,
          ).catch((err) => console.error("[kyora] push giveaway gagal:", (err as Error).message));
          // deno-lint-ignore no-explicit-any
          const runtime = (globalThis as any).EdgeRuntime;
          if (runtime?.waitUntil) runtime.waitUntil(siaran);
          else await siaran;
        }
      }
      return ok({
        ok: true,
        id: gift.id,
        days: gift.hari,
        slots: gift.orang,
        trimmed: false,
        context: konteks,
      });
    }

    /**
     * Kompatibilitas APK lama (≤ 2.89.1): pengiriman sudah tidak berkuota, jadi yang dilaporkan
     * hanya pagar teknis. `to` = gift ke user, `context` = chat_global/komentar.
     */
    if (path === "/premium/gift/quota" && method === "GET") {
      const me = await identify(req);
      if (!me) return fail(401, "Login Google diperlukan");
      const ke = String(q.get("to") ?? "").trim();
      const maks = ke ? GIFT_PRIBADI_MAKS_TEKNIS : GIFT_MAKS_HARI;
      const total = ke ? maks : maks * GIFT_MAKS_ORANG;
      return ok({
        context: konteksGift(q.get("context"), ke, String(q.get("room") ?? "")),
        limit_days: total,
        used_days: 0,
        remaining_days: total,
        max_per_gift_days: maks,
        claim_days: GIFT_MAKS_HARI,
      });
    }

    if (path === "/premium/gift/claim" && method === "POST") {
      await siapkanSkemaGift();
      const payload = await readBody();
      const me = await identifyAndSave(req, { sub: payload.sub, email: payload.email });
      if (!me) return fail(401, "Login Google diperlukan");
      const hasil = await klaimGift(String(payload.id ?? ""), me.id.sub);
      if ("galat" in hasil) return fail(409, hasil.galat);
      return ok({ ok: true, hours: hasil.jam, days: hasil.hari });
    }

    /**
     * Kelola Premium & hadiah Kyrstal — khusus Developer Utama (Panel Transaksi → Kelola).
     * GET: harga normal, diskon (+ batas waktu), bonus Kyrstal per paket, dan hadiah naik level.
     * PUT `{ packages: { "<id>": { base_price, price, until, bonus_kyrstal } }, reward: { kyrstal_per_level, level_per_hari_gift } }`:
     * `price` = harga diskon, `until` = akhir diskon (ms epoch; 0/null = tanpa batas). Semua opsional; `null`
     * mengembalikan ke bawaan. Diskon yang lewat waktunya otomatis berhenti. Berlaku ≤15 detik.
     * Paket baru: `add_package: { name, duration_days, price, bonus_kyrstal? }`; hapus paket tambahan:
     * `delete_package: "<id>"` (paket bawaan tidak bisa dihapus, maksimal 12 paket tambahan).
     */
    if (path === "/premium/manage" && (method === "GET" || method === "PUT")) {
      const payload = method === "PUT" ? await readBody() : {};
      const who = await identify(req, payload.sub ?? q.get("sub"), payload.email ?? q.get("email"));
      if (!who) return fail(401, "Login Google diperlukan");
      if (!OWNER_EMAILS.has(String(who.email ?? "").trim().toLowerCase())) return fail(403, "Khusus Developer Utama");
      const ringkasan = async () => {
        const hadiah = await hadiahLevel();
        return {
          packages: await Promise.all((await paketPremiumAktif()).map(async (p) => {
            const o = (await aturanPaket())[p.id];
            return {
              id: p.id,
              name: p.name,
              duration_days: p.duration_days,
              duration_label: p.duration_label,
              base_default: (await paketDasar()).find((x) => x.id === p.id)?.price ?? p.price,
              custom: !PREMIUM_PACKAGES.some((x) => x.id === p.id),
              normal_price: p.normal_price ?? p.price,
              price: p.price,
              discount_percent: p.discount_percent ?? 0,
              discount_active: (p.discount_percent ?? 0) > 0,
              discount_price: o?.price ?? 0,
              discount_until: o?.until ?? 0,
              bonus_kyrstal: p.bonus_kyrstal ?? 0,
              bonus_default: (await paketDasar()).find((x) => x.id === p.id)?.bonus_kyrstal ?? bonusKyrstalPremium(p.duration_days),
            };
          })),
          reward: {
            kyrstal_per_level: hadiah.kyrstalPerLevel,
            level_per_hari_gift: hadiah.levelPerHariGift,
            kyrstal_per_level_gift: hadiah.kyrstalPerLevelGift,
          },
        };
      };
      if (method === "GET") return ok(await ringkasan());

      const bulat = (v: unknown): number | null =>
        typeof v === "number" || (typeof v === "string" && v.trim() !== "") ? Math.floor(Number(v)) : null;
      const tulis = (key: string, value: unknown) =>
        rows("app_settings?on_conflict=key", {
          method: "POST",
          headers: MERGE,
          body: JSON.stringify({ key, value, updated_at: new Date().toISOString() }),
        });

      if (
        (payload.packages && typeof payload.packages === "object") || payload.add_package || payload.delete_package
      ) {
        const lama = await rows("app_settings?select=value&key=eq.premium_pricing&limit=1");
        // deno-lint-ignore no-explicit-any
        const nilaiLama: Record<string, any> = (lama[0] as any)?.value ?? {};
        const simpan: Record<string, AturanPaket> = { ...(nilaiLama.packages ?? {}) };
        // deno-lint-ignore no-explicit-any
        let custom: any[] = Array.isArray(nilaiLama.custom) ? [...nilaiLama.custom] : [];

        // Hapus paket tambahan (paket bawaan tidak bisa dihapus).
        if (payload.delete_package) {
          const idHapus = String(payload.delete_package).trim().toLowerCase();
          if (!custom.some((c) => String(c?.id) === idHapus)) {
            return fail(404, "Paket tambahan tidak ditemukan (paket bawaan tidak bisa dihapus)");
          }
          custom = custom.filter((c) => String(c?.id) !== idHapus);
          delete simpan[idHapus];
        }

        // Tambah paket baru.
        if (payload.add_package && typeof payload.add_package === "object") {
          const ap = payload.add_package as Record<string, unknown>;
          const nama = String(ap.name ?? "").trim().slice(0, 30);
          const hari = bulat(ap.duration_days);
          const harga = bulat(ap.price);
          const bonus = ap.bonus_kyrstal === undefined || ap.bonus_kyrstal === null ? null : bulat(ap.bonus_kyrstal);
          if (!nama) return fail(400, "Nama paket wajib diisi");
          if (hari === null || !Number.isFinite(hari) || hari < 1 || hari > 3650) {
            return fail(400, "Lama paket harus 1 sampai 3650 hari");
          }
          if (harga === null || !Number.isFinite(harga) || harga < HARGA_MIN_PAKET || harga > HARGA_MAKS_PAKET) {
            return fail(400, `Harga paket harus Rp${HARGA_MIN_PAKET} sampai Rp${HARGA_MAKS_PAKET}`);
          }
          if (bonus !== null && (!Number.isFinite(bonus) || bonus < 0 || bonus > BONUS_MAKS_PAKET)) {
            return fail(400, `Bonus Kyrstal harus 0 sampai ${BONUS_MAKS_PAKET}`);
          }
          if (custom.length >= MAKS_PAKET_TAMBAHAN) {
            return fail(400, `Paket tambahan maksimal ${MAKS_PAKET_TAMBAHAN}. Hapus yang tidak dipakai dulu.`);
          }
          const id = `p${Date.now().toString(36)}${Math.floor(Math.random() * 36).toString(36)}`;
          custom.push({
            id, name: nama, duration_days: hari, price: harga,
            ...(bonus !== null ? { bonus_kyrstal: bonus } : {}),
          });
        }

        // Aturan per paket (harga normal, diskon + batas waktu, bonus) — termasuk paket tambahan.
        const dasarSemua = [
          ...PREMIUM_PACKAGES.map((x) => ({ id: x.id, name: x.name, price: x.price })),
          ...custom.map((c) => ({ id: String(c.id), name: String(c.name), price: Number(c.price) })),
        ];
        if (payload.packages && typeof payload.packages === "object") {
          for (const dasar of dasarSemua) {
            const o = (payload.packages as Record<string, Record<string, unknown>>)[dasar.id];
            if (!o || typeof o !== "object") continue;
            const a: AturanPaket = { ...(simpan[dasar.id] ?? {}) };
            if ("base_price" in o) {
              const harga = bulat(o.base_price);
              if (harga === null || harga === dasar.price) delete a.base_price;
              else if (!Number.isFinite(harga) || harga < HARGA_MIN_PAKET || harga > HARGA_MAKS_PAKET) {
                return fail(400, `Harga normal ${dasar.name} harus Rp${HARGA_MIN_PAKET} sampai Rp${HARGA_MAKS_PAKET}`);
              } else a.base_price = harga;
            }
            const hargaNormal = a.base_price ?? dasar.price;
            if ("price" in o) {
              const diskon = bulat(o.price);
              if (diskon === null) { delete a.price; delete a.until; }
              else if (!Number.isFinite(diskon) || diskon < HARGA_MIN_PAKET) {
                return fail(400, `Harga diskon ${dasar.name} minimal Rp${HARGA_MIN_PAKET}`);
              } else a.price = diskon;
            }
            if ("until" in o) {
              const u = bulat(o.until);
              if (u === null || u === 0) delete a.until;
              else if (!Number.isFinite(u) || u <= Date.now()) {
                return fail(400, `Waktu berakhir diskon ${dasar.name} sudah lewat`);
              } else a.until = u;
            }
            if (a.price !== undefined && a.price >= hargaNormal) {
              return fail(400, `Harga diskon ${dasar.name} harus lebih rendah dari harga normal (Rp${hargaNormal})`);
            }
            if (a.price === undefined) delete a.until;
            if ("bonus_kyrstal" in o) {
              const bonus = bulat(o.bonus_kyrstal);
              if (bonus === null) delete a.bonus_kyrstal;
              else if (!Number.isFinite(bonus) || bonus < 0 || bonus > BONUS_MAKS_PAKET) {
                return fail(400, `Bonus Kyrstal ${dasar.name} harus 0 sampai ${BONUS_MAKS_PAKET}`);
              } else a.bonus_kyrstal = bonus;
            }
            if (Object.keys(a).length === 0) delete simpan[dasar.id];
            else simpan[dasar.id] = a;
          }
        }
        await tulis("premium_pricing", { ...nilaiLama, packages: simpan, custom });
        cacheAturanPaket = null;
      }

      if (payload.reward && typeof payload.reward === "object") {
        const r = payload.reward as Record<string, unknown>;
        const lama = await rows("app_settings?select=value&key=eq.reward_level&limit=1");
        // deno-lint-ignore no-explicit-any
        const simpan: Record<string, unknown> = { ...((lama[0] as any)?.value ?? {}) };
        if ("kyrstal_per_level" in r) {
          const n = bulat(r.kyrstal_per_level);
          if (n === null) delete simpan.kyrstal_per_level;
          else if (!Number.isFinite(n) || n < 0 || n > 100_000) return fail(400, "Kyrstal per level harus 0 sampai 100000");
          else simpan.kyrstal_per_level = n;
        }
        if ("level_per_hari_gift" in r) {
          const n = bulat(r.level_per_hari_gift);
          if (n === null) delete simpan.level_per_hari_gift;
          else if (!Number.isFinite(n) || n < 0 || n > 100) return fail(400, "Level gift per hari harus 0 sampai 100");
          else simpan.level_per_hari_gift = n;
        }
        if ("kyrstal_per_level_gift" in r) {
          const n = bulat(r.kyrstal_per_level_gift);
          if (n === null) delete simpan.kyrstal_per_level_gift;
          else if (!Number.isFinite(n) || n < 0 || n > 100_000) return fail(400, "Kyrstal per level gift harus 0 sampai 100000");
          else simpan.kyrstal_per_level_gift = n;
        }
        await tulis("reward_level", simpan);
        cacheHadiahLevel = null;
      }
      return ok(await ringkasan());
    }

    /** Ganti mode pembayaran Premium. Khusus Developer Utama. */
    if (path === "/premium/mode" && (method === "GET" || method === "PUT")) {
      const payload = method === "PUT" ? await readBody() : {};
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase())) return fail(403, "Khusus Developer Utama");
      if (method === "PUT") {
        const mode = String(payload.mode ?? "");
        if (mode !== "midtrans" && mode !== "manual") return fail(400, "Mode harus midtrans atau manual");
        await rows("app_settings?on_conflict=key", {
          method: "POST",
          headers: MERGE,
          body: JSON.stringify({ key: "premium_mode", value: { mode }, updated_at: new Date().toISOString() }),
        });
      }
      return ok({ mode: await modeBayar() });
    }

    /** QRIS pembayaran yang dipakai — dibaca Panel Transaksi. Khusus Developer Utama. */
    if (path === "/premium/qris-setting" && method === "GET") {
      const who = await identify(req);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase())) return fail(403, "Khusus Developer Utama");
      const f = await rows("app_settings?select=value,updated_at&key=eq.premium_qris&limit=1");
      // deno-lint-ignore no-explicit-any
      const nilai = (f[0] as any)?.value ?? {};
      const tersimpan = String(nilai?.payload ?? "").trim();
      const mediaId = String(nilai?.media_id ?? "").trim();
      const custom = !!tersimpan && periksaQris(tersimpan).ok;
      const aktif = custom ? tersimpan : QRIS_BAWAAN;
      const cek = periksaQris(aktif);
      // Konversi otomatis: satu QRIS statis dipakai untuk semua paket — server membuat QRIS
      // dinamis per nominal. Panel VPS menampilkan daftar ini sebagai pratinjau sebelum menyimpan.
      const paketQris = await Promise.all((await paketPremiumAktif()).map(async (p) => ({
        id: p.id,
        name: p.name,
        amount: p.price,
        duration_days: p.duration_days,
        duration_label: p.duration_label,
        qris_payload: await qrisPaket(p.price),
      })));
      return ok({
        custom,
        payload: aktif,
        merchant: cek.ok ? cek.merchant : "",
        city: cek.ok ? cek.kota : "",
        updated_at: custom ? ((f[0] as any)?.updated_at ?? null) : null,
        // Gambar QRIS statis yang diunggah Panel (disimpan di media kind='qris').
        media_id: mediaId,
        media_url: mediaId ? urlMedia(mediaId) : "",
        packages: paketQris,
      });
    }

    /** Ganti QRIS pembayaran (`payload` kosong = kembali ke QRIS bawaan). Khusus Developer Utama. */
    if (path === "/premium/qris-setting" && method === "PUT") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase())) return fail(403, "Khusus Developer Utama");
      // Hanya buang baris baru/tab di tepi. Spasi DI DALAM nilai tag (mis. nama merchant
      // "Kab. Pandeglang") adalah bagian data QRIS; menghapusnya membuat CRC tidak cocok.
      const baru = String(payload.payload ?? "").replace(/[\r\n\t]+/g, "").trim();
      if (baru) {
        const cek = periksaQris(baru);
        if (!cek.ok) return fail(400, cek.galat);
      }
      // `media_id` opsional: gambar QRIS yang baru diunggah lewat `POST /panel/qris`.
      // Hanya diterima bila barisnya memang kind='qris' dan milik akun pemilik.
      let mediaId = String(payload.media_id ?? "").trim();
      if (mediaId) {
        if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(mediaId)) {
          return fail(400, "media_id QRIS tidak sah");
        }
        const ada = await dbMedia(async (db) =>
          await db`SELECT id::text AS id FROM public.media WHERE id = ${mediaId} AND kind = 'qris' LIMIT 1`);
        if (!ada.length) return fail(400, "Gambar QRIS tidak ditemukan");
      } else if (!baru) {
        mediaId = "";
      }
      // Payload kosong = kembali ke QRIS bawaan, jadi gambar yang baru diunggah tidak dipakai:
      // buang supaya tidak menggantung (kind `qris` tidak pernah disapu otomatis).
      if (!baru && mediaId) {
        void hapusMediaAman([mediaId], { hanyaJenis: ["qris"], izinkanQris: true });
        mediaId = "";
      }
      const sebelumnyaQris = await rows("app_settings?select=value&key=eq.premium_qris&limit=1").catch(() => []);
      const mediaIdLama = ekstrakMediaId(String(sebelumnyaQris[0]?.value?.media_id ?? ""));
      const value = baru ? { payload: baru, ...(mediaId ? { media_id: mediaId } : {}) } : {};
      await rows("app_settings?on_conflict=key", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({ key: "premium_qris", value, updated_at: new Date().toISOString() }),
      });
      if (mediaIdLama && mediaIdLama !== mediaId.toLowerCase()) {
        void hapusMediaAman([mediaIdLama], { hanyaJenis: ["qris"], izinkanQris: true });
      }
      const cek = periksaQris(baru || QRIS_BAWAAN);
      const paketQris = await Promise.all((await paketPremiumAktif()).map(async (p) => ({
        id: p.id,
        name: p.name,
        amount: p.price,
        duration_days: p.duration_days,
        duration_label: p.duration_label,
        qris_payload: await qrisPaket(p.price),
      })));
      return ok({
        ok: true,
        custom: !!baru,
        merchant: cek.ok ? cek.merchant : "",
        city: cek.ok ? cek.kota : "",
        media_id: mediaId,
        media_url: mediaId ? urlMedia(mediaId) : "",
        packages: paketQris,
      });
    }

    /**
     * Webhook pembayaran otomatis DANA (notifikasi DANA Bisnis dari MacroDroid). Khusus server.
     *
     * Autentikasi: header `x-device-secret` harus sama dengan `DANA_WEBHOOK_SECRET`. Secret
     * kosong berarti endpoint MENOLAK semua (503) — tidak pernah ada mode "izinkan semua".
     * Pembandingan memakai XOR waktu tetap ([samaAmanRahasia]), bukan `===`.
     * Body boleh teks biasa atau JSON; body yang tidak bisa dibaca dijawab 400, bukan 500.
     *
     * Idempoten: satu checkout hanya bisa dilunasi sekali (`UPDATE ... WHERE status = 'created'`
     * + `checkout_id` unik di `premium_requests`). Notifikasi ganda tidak menambah Premium dua kali.
     */
    if (path === "/webhook/dana" && method === "POST") {
      if (!DANA_WEBHOOK_SECRET) return fail(503, "Isi secret DANA_WEBHOOK_SECRET");
      const dikirim = (req.headers.get("x-device-secret") ?? "").trim();
      if (!dikirim || !(await samaAmanRahasia(dikirim, DANA_WEBHOOK_SECRET))) {
        return fail(401, "Secret tidak sah");
      }
      let teks = "";
      try {
        teks = teksNotifDana(await req.text());
      } catch {
        return fail(400, "Body webhook tidak bisa dibaca");
      }
      if (!teks) return fail(400, "Body webhook kosong");
      const nominal = nominalNotifDana(teks);
      if (!nominal.length) {
        console.warn("[kyora] notifikasi DANA diabaikan (bukan uang masuk):", teks);
        await catatNotifDana([], "tidak-cocok", "", teks);
        return ok({ status: "diabaikan" });
      }
      await siapkanSkemaPremium();
      let status: HasilLunasi = "tidak-cocok";
      let amount = nominal[0];
      for (const n of nominal) {
        const hasil = await lunasiOtomatis(n);
        if (hasil === "aktif") {
          status = "aktif";
          amount = n;
          break;
        }
        if (hasil === "kedaluwarsa" && status === "tidak-cocok") {
          status = "kedaluwarsa";
          amount = n;
        }
      }
      await catatNotifDana(nominal, status, "", teks);
      if (status !== "aktif") {
        console.warn(`[kyora] pembayaran DANA ${status}:`, nominal.join(", "));
      }
      return ok({ status, amount });
    }

    /**
     * Webhook Midtrans (HTTP Notification). Khusus server; URL-nya diisi di dashboard Midtrans
     * (Settings → Configuration → Payment Notification URL):  <backend>/webhook/midtrans
     *
     * Keamanan berlapis: (1) `signature_key` = SHA-512(order_id + status_code + gross_amount + ServerKey)
     * harus cocok; (2) isi notifikasi TIDAK dipercaya — status sebenarnya ditanyakan ulang ke API Midtrans
     * dengan Server Key. Notifikasi uji dari dashboard (order tak dikenal) dijawab 200 supaya tidak diulang.
     * Galat internal dijawab 500 agar Midtrans mengirim ulang.
     */
    if (path === "/webhook/midtrans" && method === "POST") {
      if (!midtransSiap()) return fail(503, "Isi MIDTRANS_SERVER_KEY");
      // deno-lint-ignore no-explicit-any
      let n: any;
      try {
        n = JSON.parse(await req.text());
      } catch {
        return fail(400, "Body webhook tidak bisa dibaca");
      }
      const orderId = String(n?.order_id ?? "").trim();
      const kode = String(n?.status_code ?? "");
      const bruto = String(n?.gross_amount ?? "");
      const tandatangan = String(n?.signature_key ?? "").trim().toLowerCase();
      if (!orderId || !tandatangan) return fail(400, "Notifikasi tidak lengkap");
      const seharusnya = await sha512Hex(orderId + kode + bruto + MIDTRANS_SERVER_KEY);
      if (!(await samaAmanRahasia(tandatangan, seharusnya))) return fail(401, "Tanda tangan tidak sah");
      await siapkanSkemaPremium();
      try {
        const pesanan = await ambilPesananMidtrans(orderId);
        if (!pesanan) return ok({ status: "tidak-ada" });
        const hasil = await sinkronkanPesananMidtrans(orderId, true);
        return ok({ status: hasil?.status ?? "tidak-ada" });
      } catch (e) {
        console.error(`[kyora] webhook Midtrans ${orderId} gagal:`, (e as Error).message);
        return fail(500, "Gagal memproses notifikasi");
      }
    }

    /** Buat pesanan pembayaran QRIS Midtrans untuk satu paket Premium (QR tampil langsung di aplikasi). */
    if (path === "/premium/midtrans/checkout" && method === "POST") {
      await siapkanSkemaPremium();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!midtransSiap() || (await modeBayar()) === "manual") return fail(503, PESAN_PAYMENT_MAINTENANCE);
      const pkg = (await paketPremiumAktif()).find((p) => p.id === String(payload.package_id ?? "").trim().toLowerCase());
      if (!pkg) return fail(400, "Paket Premium tidak valid");
      let pesanan: PesananMidtrans;
      try {
        pesanan = await buatPesananMidtrans(who.sub, pkg, who.name, who.email);
      } catch (e) {
        console.error("[kyora] checkout Midtrans gagal:", (e as Error).message);
        return fail(503, PESAN_PAYMENT_MAINTENANCE);
      }
      void kabarkanPembelianPremium(who, "checkout", pkg.name, pkg.price, pesanan.order_id);
      return ok(pesananMidtransKeApp(pesanan));
    }

    /**
     * Status satu pesanan Midtrans milik pengguna. Aplikasi memanggil ini berkala (dan saat kembali dari
     * latar belakang); selagi `pending`, server menanyakan Midtrans langsung sehingga Premium tetap aktif
     * walau webhook terlambat.
     */
    if (path === "/premium/midtrans/status" && method === "GET") {
      await siapkanSkemaPremium();
      const who = await identify(req);
      if (!who) return fail(401, "Login Google diperlukan");
      const orderId = (url.searchParams.get("order_id") ?? "").trim();
      if (!orderId) return fail(400, "order_id wajib diisi");
      const awal = await ambilPesananMidtrans(orderId);
      if (!awal || (awal.user_id !== who.sub && !actorIsOwner(who))) return fail(404, "Pesanan tidak ditemukan");
      const pesanan = (await sinkronkanPesananMidtrans(orderId)) ?? awal;
      const prem = await sedangPremium(pesanan.user_id);
      return ok({ ...pesananMidtransKeApp(pesanan), premium_active: prem.aktif, until: prem.until });
    }

    /** Sinkron paksa satu pesanan Midtrans dari Panel Transaksi (memantau lunas/refund) — HANYA Developer Utama. */
    if (path === "/premium/midtrans/sync" && method === "POST") {
      await siapkanSkemaPremium();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!actorIsOwner(who)) return fail(403, "Panel Transaksi hanya dapat diakses oleh Developer Utama");
      const orderId = String(payload.order_id ?? "").trim();
      if (!orderId) return fail(400, "order_id wajib diisi");
      if (!midtransSiap()) return fail(503, "Pembayaran Midtrans belum diaktifkan di server");
      const pesanan = await sinkronkanPesananMidtrans(orderId, true);
      if (!pesanan) return fail(404, "Pesanan tidak ditemukan");
      return ok({ ok: true, status: pesanan.status, midtrans_status: pesanan.midtrans_status, payment_type: pesanan.payment_type });
    }

    // Sesi QRIS lama (pelunasan otomatis DANA) tetap nonaktif; bukti bayar manual hanya saat mode manual.
    if (path === "/premium/checkout" && method === "POST") {
      return fail(410, "Sesi QRIS ini sudah tidak dipakai. Buka lagi halaman Premium.");
    }
    if (path === "/premium/request" && method === "POST" && (await modeBayar()) !== "manual") {
      return fail(410, "Pembayaran manual sedang tidak aktif. Buka lagi halaman Premium.");
    }

    if (path === "/premium/checkout" && method === "POST") {
      await siapkanSkemaPremium();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      const pkg = await cariPaketPremium(String(payload.package_id ?? ""));
      if (!pkg) return fail(400, "Paket Premium tidak valid");
      const co = await buatCheckoutUnik(who.sub, pkg);
      // Membuka QRIS belum berarti membeli: Developer baru dikabari setelah bukti bayar dikirim
      // (`/premium/request`).
      return ok({
        checkout_id: co.id,
        package_id: pkg.id,
        package_name: pkg.name,
        duration_days: pkg.duration_days,
        duration_label: pkg.duration_label,
        amount: co.amount,
        qris: co.qris,
        expires_at: co.expiresAt,
      });
    }

    /**
     * Pengajuan Premium manual: pembeli mengunggah bukti bayar, transaksi masuk antrean
     * `pending` dan menunggu keputusan Developer Utama di Panel Transaksi.
     *
     * Jalur ini berdampingan dengan pelunasan otomatis DANA. Bila `checkout_id` dikirim, sesi
     * QRIS-nya ditandai `submitted` supaya webhook DANA (yang hanya mengklaim `status = 'created'`)
     * tidak memproses pembayaran yang sama dua kali.
     */
    if (path === "/premium/request" && method === "POST") {
      await siapkanSkemaPremium();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      const buktiMentah = String(payload.proof_url ?? "").trim().slice(0, 1000);
      // Bukti baru berupa tautan internal `/media/<id>` (disimpan relatif). URL https lama
      // tetap diterima supaya APK versi sebelumnya masih bisa mengirim bukti.
      const bukti = urlMediaInternal(buktiMentah)
        ? normalisasiMediaUrl(buktiMentah)
        : buktiMentah;
      if (!urlMediaInternal(bukti) && !/^https:\/\//.test(bukti)) {
        return fail(400, "Bukti transaksi wajib diunggah");
      }
      const pkg = await cariPaketPremium(String(payload.package_id ?? "1m"));
      if (!pkg) return fail(400, "Paket Premium tidak valid");
      const checkoutId = String(payload.checkout_id ?? "").trim().slice(0, 80);

      // Satu transaksi menunggu per pengguna. Diperiksa eksplisit (bukan hanya mengandalkan
      // indeks unik) supaya pengguna mendapat pesan yang jelas, bukan galat basis data.
      await riwayatTersembunyi(who.sub); // buang transaksi tertunda yang sudah dihapus Developer
      const adaPending = await rows(
        `premium_requests?select=id&user_id=eq.${enc(who.sub)}&status=eq.pending&limit=1`,
      );
      if (adaPending.length) return fail(409, "Permintaanmu masih menunggu verifikasi Developer Utama");

      const duplikatBukti = await rows(
        `premium_requests?select=id&proof_url=eq.${enc(bukti)}&limit=1`,
      );
      if (duplikatBukti.length) return fail(409, "Bukti transaksi ini sudah pernah dikirim");

      if (checkoutId) {
        // deno-lint-ignore no-explicit-any
        const co = (await rows<any>(
          `premium_checkouts?select=id,user_id,package_id,status&id=eq.${enc(checkoutId)}&limit=1`,
        ))[0];
        if (!co || String(co.user_id) !== who.sub) return fail(400, "Sesi pembayaran QRIS tidak valid");
        if (co.status !== "created") return fail(409, "Sesi pembayaran QRIS ini sudah digunakan");
        if (String(co.package_id) !== pkg.id) return fail(400, "Paket tidak sesuai dengan sesi QRIS");
      }

      const id = crypto.randomUUID();
      try {
        // deno-lint-ignore no-explicit-any
        await rows<any>("premium_requests", {
          method: "POST",
          headers: REPR,
          body: JSON.stringify({
            id,
            user_id: who.sub,
            proof_url: bukti,
            note: String(payload.note ?? "").trim().slice(0, 200),
            package_id: pkg.id,
            package_name: pkg.name,
            duration_days: pkg.duration_days,
            amount: pkg.price,
            status: "pending",
            rejection_reason: "",
            decided_by: "",
            checkout_id: checkoutId,
            created_at: new Date().toISOString(),
          }),
        });
      } catch (e) {
        const pesan = (e as Error).message ?? "";
        if (/UNIQUE|unique/i.test(pesan)) {
          return fail(409, "Permintaanmu masih menunggu verifikasi Developer Utama");
        }
        throw e;
      }
      // Sesi QRIS ditandai terpakai hanya setelah pengajuan benar-benar tersimpan.
      if (checkoutId) {
        await rows(`premium_checkouts?id=eq.${enc(checkoutId)}`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify({ status: "submitted" }),
        }).catch(() => {});
      }
      void kabarkanPembelianPremium(who, "bukti", pkg.name, pkg.price, id);
      return ok({ ok: true, id, status: "pending" });
    }

    /**
     * Setujui / tolak pengajuan Premium — HANYA Developer Utama (Panel Transaksi & panel VPS).
     * Penolakan wajib beralasan supaya pembeli tahu apa yang harus diperbaiki.
     */
    if (path === "/premium/requests/decide" && method === "POST") {
      await siapkanSkemaPremium();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!actorIsOwner(who)) return fail(403, "Hanya Developer Utama yang boleh memutuskan transaksi");
      const id = String(payload.id ?? "").trim();
      if (!id) return fail(400, "ID transaksi wajib diisi");
      const setuju = payload.approve === true;
      const alasan = setuju ? "" : (String(payload.reason ?? "").trim().slice(0, 200) || "Bukti pembayaran tidak valid");
      let hasil = await putuskanPremium(id, setuju, alasan, who!.sub);
      if (hasil === "tidak-ada") {
        // Daftar Panel Transaksi juga memuat sesi QRIS (`premium_checkouts`) yang belum terbayar;
        // id-nya id checkout, bukan id `premium_requests`. Tanpa cabang ini approve/tolak pada
        // baris itu selalu "Transaksi tidak ditemukan".
        const t = sqldWajib();
        if (setuju) {
          const [[co]] = await t.sql([{
            sql: `UPDATE premium_checkouts SET status = 'paid'
                   WHERE id = ? AND status = 'created'
               RETURNING id, user_id, package_id, package_name, duration_days, amount`,
            args: [id],
          }]);
          if (co) {
            await aktifkanDariCheckout(co as Checkout, Number(co.amount) || 0);
            hasil = "ok";
          } else {
            const [ada] = await t.sql([{ sql: "SELECT 1 AS ada FROM premium_checkouts WHERE id = ?", args: [id] }]);
            if (ada.length) hasil = "sudah";
          }
        } else {
          const [[co]] = await t.sql([{
            sql: `UPDATE premium_checkouts SET status = 'rejected'
                   WHERE id = ? AND status = 'created' RETURNING id`,
            args: [id],
          }]);
          if (co) return ok({ ok: true, status: "rejected" });
          const [ada] = await t.sql([{ sql: "SELECT 1 AS ada FROM premium_checkouts WHERE id = ?", args: [id] }]);
          if (ada.length) hasil = "sudah";
        }
      }
      if (hasil === "tidak-ada") {
        // Pesanan Midtrans yang belum lunas. Menyetujui TIDAK mengaktifkan begitu saja: status dicek
        // langsung ke Midtrans, jadi Premium hanya aktif untuk pembayaran yang benar-benar masuk.
        const pm = await ambilPesananMidtrans(id);
        if (pm) {
          if (setuju) {
            if (!midtransSiap()) return fail(503, "Pembayaran Midtrans belum diaktifkan di server");
            const sinkron = await sinkronkanPesananMidtrans(id, true);
            if (sinkron?.status === "paid") return ok({ ok: true, status: "approved" });
            if (sinkron?.status === "pending") return fail(409, "Pesanan ini belum dibayar menurut Midtrans");
            return fail(409, "Pesanan ini sudah ditutup di Midtrans");
          }
          const [[tutup]] = await sqldWajib().sql([{
            sql: `UPDATE premium_midtrans SET status = 'failed', updated_at = ?, revoke_note = ?
                   WHERE order_id = ? AND status = 'pending' RETURNING order_id`,
            args: [new Date().toISOString(), alasan, id],
          }]);
          if (!tutup) return fail(409, "Transaksi ini sudah diputuskan sebelumnya");
          // Batalkan di Midtrans supaya halaman bayarnya tidak bisa dipakai lagi (gagal tidak menggagalkan penolakan).
          if (midtransSiap()) {
            await midtransPanggil(`${MIDTRANS_API_URL}/${encodeURIComponent(id)}/cancel`, { method: "POST" }).catch((e) =>
              console.warn("[kyora] pembatalan Midtrans:", (e as Error).message)
            );
          }
          void pushKeUser(pm.user_id, "Pembayaran dibatalkan", `Pesanan paket ${pm.package_name} dibatalkan: ${alasan}`, {
            jenis: "premium_trx",
            tahap: "rejected",
            event_id: `premium:decide:${id}`,
          }).catch(() => {});
          return ok({ ok: true, status: "rejected" });
        }
        return fail(404, "Transaksi tidak ditemukan");
      }
      if (hasil === "sudah") return fail(409, "Transaksi ini sudah diputuskan sebelumnya");
      // deno-lint-ignore no-explicit-any
      const baris = (await rows<any>(
        `premium_requests?select=user_id,package_name&id=eq.${enc(id)}&limit=1`,
      ))[0];
      if (baris?.user_id) {
        const isi = setuju
          ? `Pembayaran paket ${baris.package_name ?? "Premium"} disetujui. Premium-mu sudah aktif.`
          : `Pembayaran paket ${baris.package_name ?? "Premium"} ditolak: ${alasan}`;
        void pushKeUser(String(baris.user_id), setuju ? "Premium aktif" : "Pembayaran ditolak", isi, {
          jenis: "premium_trx",
          tahap: setuju ? "approved" : "rejected",
          event_id: `premium:decide:${id}`,
        }).catch(() => {});
      }
      return ok({ ok: true, status: setuju ? "approved" : "rejected" });
    }

    /** Daftar pengajuan & riwayat transaksi Premium — HANYA Developer Utama (Panel Transaksi). */
    if (path === "/premium/requests" && method === "GET") {
      await siapkanSkemaPremium();
      const who = await identify(req);
      if (!actorIsOwner(who)) {
        return fail(403, "Panel Transaksi hanya dapat diakses oleh Developer Utama");
      }
      await sapuPremiumKedaluwarsa(true);
      const status = (url.searchParams.get("status") ?? "pending").trim().toLowerCase();
      const q = (url.searchParams.get("q") ?? "").trim().toLowerCase();
      // Gabungan transaksi berhasil dan sesi QRIS yang belum/tidak dibayar.
      const [, selesai, sesi, sembunyi, midtrans] = await sqldWajib().sql([
        SKEMA_SEMBUNYI,
        { sql: "SELECT * FROM premium_requests WHERE status IN ('pending', 'approved', 'rejected') ORDER BY created_at DESC LIMIT 300" },
        { sql: "SELECT * FROM premium_checkouts WHERE status = 'created' ORDER BY created_at DESC LIMIT 300" },
        { sql: "SELECT id FROM premium_hidden" },
        { sql: "SELECT * FROM premium_midtrans ORDER BY created_at DESC LIMIT 300" },
      ]);
      const tersembunyi = new Set(sembunyi.map((r) => String(r.id)));
      const batas = Date.now() - BAYAR_BERLAKU_MS;
      const pesananMidtrans = midtrans.map(urutPesananMidtrans);
      const petaMidtrans = new Map(pesananMidtrans.map((p) => [p.order_id, p]));
      // Pesanan Midtrans yang sudah lunas muncul lewat transaksi `approved` miliknya (checkout_id = order_id),
      // jadi di sini hanya yang belum/tidak lunas: menunggu bayar, gagal, kedaluwarsa.
      const kini = Date.now();
      const midtransBelumLunas = pesananMidtrans
        .filter((p) => p.status === "pending" || p.status === "failed" || p.status === "expired")
        .map((p) => ({
          id: p.order_id, user_id: p.user_id, proof_url: "", note: "", package_id: p.package_id,
          package_name: p.package_name, duration_days: p.duration_days, amount: p.amount,
          status: p.status === "pending" ? (Date.parse(p.expires_at) >= kini ? "pending" : "expired")
            : p.status === "failed" ? "rejected" : "expired",
          rejection_reason: p.status === "failed" ? "Pembayaran gagal atau dibatalkan" : "",
          created_at: p.created_at, decided_at: null,
        }));
      // deno-lint-ignore no-explicit-any
      const gabungan: any[] = [
        ...selesai,
        ...sesi.map((r) => ({ ...r, status: Date.parse(String(r.created_at)) >= batas ? "pending" : "expired" })),
        ...midtransBelumLunas,
      ];
      const daftar = gabungan
        .filter((r) => !tersembunyi.has(String(r.id)) && (status === "all" || !status || r.status === status))
        .sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)));
      const ids = [...new Set(daftar.map((r) => String(r.user_id)))];
      // deno-lint-ignore no-explicit-any
      const pengguna = ids.length ? await rows<any>(
        `users?select=id,public_id,name,username,avatar_url,premium_until,premium_started_at,premium_package&id=in.(${ids.map((v) => enc(v)).join(",")})`,
      ) : [];
      const peta = new Map(pengguna.map((u) => [String(u.id), u]));
      const mapped = daftar.map((r) => {
        const u = peta.get(String(r.user_id)) ?? {};
        // Sumber transaksi: Midtrans (id pesanan = id baris atau `checkout_id`), DANA otomatis, atau bukti manual.
        const midtransTerkait = petaMidtrans.get(String(r.id)) ?? petaMidtrans.get(String(r.checkout_id ?? ""));
        const sumber = midtransTerkait ? "midtrans"
          : String(r.note ?? "") === "Otomatis DANA" ? "dana"
          : r.proof_url ? "manual" : "qris";
        // Pesanan yang kemudian dicabut/di-refund ditampilkan dengan statusnya yang terbaru.
        const statusTampil = midtransTerkait && r.status === "approved" &&
            (midtransTerkait.status === "revoked" || midtransTerkait.status === "refunded")
          ? midtransTerkait.status
          : r.status;
        return {
          source: sumber,
          order_id: midtransTerkait?.order_id ?? "",
          payment_type: midtransTerkait?.payment_type ?? "",
          midtrans_status: midtransTerkait?.midtrans_status ?? "",
          revoke_note: midtransTerkait?.revoke_note ?? "",
          id: r.id,
          user_id: r.user_id,
          name: u.username || u.name || "Pengguna",
          username: u.username ?? "",
          public_id: u.public_id == null ? "" : String(u.public_id),
          avatar_url: proxyAvatar(u.avatar_url),
          proof_url: proxyAvatar(r.proof_url),
          note: r.note ?? "",
          package_id: r.package_id ?? "1m",
          package_name: r.package_name ?? "1 Bulan",
          duration_days: Number(r.duration_days) || 30,
          amount: Number(r.amount) || HARGA_PREMIUM,
          status: statusTampil,
          rejection_reason: r.rejection_reason ?? "",
          created_at: ms(r.created_at),
          decided_at: r.decided_at ? ms(r.decided_at) : 0,
          premium_until: u.premium_until ? ms(u.premium_until) : 0,
        };
      });
      const filtered = !q ? mapped : mapped.filter((item) =>
        item.name.toLowerCase().includes(q) ||
        item.username.toLowerCase().includes(q) ||
        item.public_id.toLowerCase().includes(q) ||
        item.user_id.toLowerCase().includes(q) ||
        item.package_name.toLowerCase().includes(q)
      );
      return ok(filtered);
    }

    /** Hapus riwayat terpilih dari Panel Transaksi — HANYA Developer Utama. */
    if (path === "/premium/history/delete" && method === "POST") {
      await siapkanSkemaPremium();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!actorIsOwner(who)) return fail(403, "Panel Transaksi hanya dapat diakses oleh Developer Utama");
      const ids = (Array.isArray(payload.ids) ? payload.ids : [])
        .map((v: unknown) => String(v).trim()).filter(Boolean).slice(0, 600);
      if (!ids.length) return fail(400, "Pilih riwayat yang akan dihapus");
      // Ambil bukti milik transaksi pending/otomatis yang akan dibuang agar medianya ikut bersih.
      const buktiLama: string[] = [];
      for (const id of ids) {
        const [r] = await sqldWajib().sql([{
          sql: "SELECT proof_url FROM premium_requests WHERE (id = ? OR checkout_id = ?) AND status IN ('pending', 'otomatis')",
          args: [id, id],
        }]);
        // deno-lint-ignore no-explicit-any
        for (const row of r as any[]) {
          if (row?.proof_url) buktiLama.push(String(row.proof_url));
        }
      }
      await sqldWajib().sql([
        SKEMA_SEMBUNYI,
        ...ids.map((id: string) => ({ sql: "INSERT OR IGNORE INTO premium_hidden (id) VALUES (?)", args: [id] })),
        // Transaksi yang belum diputuskan dibuang sungguhan, supaya tidak tampil "Diproses"
        // di sisi pengguna. Yang sudah disetujui/ditolak hanya disembunyikan.
        ...ids.map((id: string) => ({
          sql: "DELETE FROM premium_requests WHERE (id = ? OR checkout_id = ?) AND status IN ('pending', 'otomatis')",
          args: [id, id],
        })),
      ]);
      if (buktiLama.length) {
        void hapusMediaAman(buktiLama, { hanyaJenis: ["bukti", "lain"] });
      }
      return ok({ ok: true, deleted: ids.length });
    }

    /** Hapus Premium penuh dari user — HANYA Developer Utama. */
    if (path === "/premium/revoke" && method === "POST") {
      await siapkanSkemaPremium();
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!actorIsOwner(who)) return fail(403, "Panel Transaksi hanya dapat diakses oleh Developer Utama");
      const userId = String(payload.user_id ?? "").trim();
      if (!userId) return fail(400, "ID pengguna wajib diisi");
      // Penyesuaian: `days` > 0 = kurangi sebagian (hari); kosong/0 = cabut penuh seperti semula.
      // `order_id` menandai pesanan Midtrans yang dicabut, `reason` dikirim ke pengguna dan dicatat.
      const hariKurang = payload.days === undefined || payload.days === null || payload.days === "" ? 0 : Number(payload.days);
      if (!Number.isInteger(hariKurang) || hariKurang < 0 || hariKurang > 3650) {
        return fail(400, "Jumlah hari harus bilangan bulat 0–3650");
      }
      const alasan = String(payload.reason ?? "").trim().slice(0, 200);
      const orderId = String(payload.order_id ?? "").trim().slice(0, 80);
      const t = sqldWajib();
      let jenis: "penuh" | "sebagian" = "penuh";
      let sisaMs = 0;
      if (hariKurang > 0) {
        // Kunci baris supaya dua pencabutan bersamaan tidak saling menimpa.
        const hasil = await dbGift(async (tx) => {
          const [u] = await tx`SELECT premium_until FROM public.users WHERE id::text = ${userId} FOR UPDATE`;
          if (!u) return null;
          const sekarangMs = Date.now();
          const sampai = u.premium_until ? ms(u.premium_until) : 0;
          if (sampai <= sekarangMs) return { habis: true, sampai: 0 };
          const baru = sampai - hariKurang * 86_400_000;
          if (baru <= sekarangMs) return { habis: true, sampai: 0 };
          await tx`UPDATE public.users SET premium_until = ${new Date(baru).toISOString()}::timestamptz WHERE id::text = ${userId}`;
          return { habis: false, sampai: baru };
        });
        if (!hasil) return fail(404, "Pengguna tidak ditemukan");
        if (!hasil.habis) {
          jenis = "sebagian";
          sisaMs = hasil.sampai;
        }
      }
      if (jenis === "penuh") {
        await siapkanSkemaGift();
        await t.sql([{ sql: "UPDATE premium_gifts SET closed = 1 WHERE from_id = ?", args: [userId] }]);
        const ada = await hapusPremiumUser(userId);
        if (!ada) return fail(404, "Pengguna tidak ditemukan");
      }
      // Jejak audit + penanda pesanan Midtrans. Kegagalan mencatat tidak membatalkan pencabutan yang sudah berjalan.
      try {
        const sekarang = new Date().toISOString();
        await t.sql([
          {
            sql: `INSERT INTO premium_revokes (id, user_id, oleh, alasan, order_id, jenis, hari, created_at)
                  VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
            args: [crypto.randomUUID(), userId, who!.sub, alasan, orderId, jenis, jenis === "sebagian" ? hariKurang : 0, sekarang],
          },
          ...(orderId && jenis === "penuh"
            ? [{
              sql: `UPDATE premium_midtrans SET status = 'revoked', revoked_at = ?, revoke_note = ?, updated_at = ?
                     WHERE order_id = ? AND user_id = ? AND status IN ('paid', 'refunded')`,
              args: [sekarang, alasan, sekarang, orderId, userId],
            }]
            : []),
        ]);
      } catch (e) {
        console.error("[kyora] catatan pencabutan Premium gagal:", (e as Error).message);
      }
      void pushKeUser(
        userId,
        jenis === "penuh" ? "Premium dicabut" : "Masa Premium dikurangi",
        (jenis === "penuh" ? "Premium-mu dicabut oleh Developer." : `Masa Premium-mu dikurangi ${hariKurang} hari.`) +
          (alasan ? ` Alasan: ${alasan}` : ""),
        { jenis: "premium_trx", tahap: "revoked", event_id: `premium:revoke:${userId}:${hariKurang}:${sisaMs}:${Math.floor(Date.now() / 60000)}` },
      ).catch(() => {});
      return ok({ ok: true, jenis, until: sisaMs });
    }

    /** Monitoring pengguna Premium (aktif & kedaluwarsa) — HANYA Developer Utama. */
    if (path === "/premium/subscribers" && method === "GET") {
      await siapkanSkemaPremium();
      const who = await identify(req);
      if (!actorIsOwner(who)) return fail(403, "Panel Transaksi hanya dapat diakses oleh Developer Utama");
      await sapuPremiumKedaluwarsa(true);
      const q = (url.searchParams.get("q") ?? "").trim().toLowerCase();
      // deno-lint-ignore no-explicit-any
      const daftar = await rows<any>(
        `users?select=id,public_id,name,username,avatar_url,premium_started_at,premium_until,premium_package&premium_until=not.is.null&order=premium_until.desc&limit=300`,
      );
      const sekarang = Date.now();
      const mapped = daftar.map((u) => {
        const until = u.premium_until ? ms(u.premium_until) : 0;
        const started = u.premium_started_at ? ms(u.premium_started_at) : 0;
        const active = until > sekarang;
        const remainingDays = active ? Math.max(1, Math.ceil((until - sekarang) / (24 * 3600 * 1000))) : 0;
        return {
          user_id: u.id,
          name: u.username || u.name || "Pengguna",
          username: u.username ?? "",
          public_id: u.public_id == null ? "" : String(u.public_id),
          avatar_url: proxyAvatar(u.avatar_url),
          package_name: u.premium_package || "1 Bulan",
          started_at: started,
          until,
          remaining_days: remainingDays,
          active,
        };
      });
      const filtered = !q ? mapped : mapped.filter((item) =>
        item.name.toLowerCase().includes(q) ||
        item.username.toLowerCase().includes(q) ||
        item.public_id.toLowerCase().includes(q) ||
        item.package_name.toLowerCase().includes(q)
      );
      return ok(filtered);
    }

    if (path === "/profile/dev-tag-style" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      // Hanya Developer DAN admin/moderator yang boleh memakai/mengatur gaya tag.
      const premiumAktif = (await sedangPremium(who.sub).catch(() => ({ aktif: false }))).aktif;
      // Premium biasa tidak bisa lagi mengganti warna centang (selalu biru); khusus Developer/Moderator.
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Hanya Developer atau Moderator yang boleh mengubah gaya tag & warna centang");
      }
      const gaya = String(payload.style ?? "").trim().toLowerCase().slice(0, 40);
      // Target "premium": gaya badge PREMIUM milik Developer/admin yang juga Premium aktif.
      // Disimpan di kolom terpisah supaya badge peran dan badge PREMIUM bisa beda gaya.
      if (String(payload.target ?? "").trim().toLowerCase() === "premium") {
        if (!premiumAktif) return fail(403, "Gaya badge Premium hanya untuk akun dengan Premium aktif");
        if (!(await bolehPanelAdmin(who))) {
          return fail(403, "Gaya badge Premium terpisah hanya untuk Developer/admin yang membeli Premium");
        }
        const medali = (gaya.split(".")[4] ?? "").trim();
        if (medali && medali !== "bawaan") return fail(403, "Paket lencana ini khusus Developer");
        const hasil = await rows(`users?id=eq.${enc(who.sub)}`, {
          method: "PATCH",
          headers: REPR,
          body: JSON.stringify({ premium_tag_style: gaya }),
        });
        if (!hasil.length) return fail(404, "Profil tidak ditemukan");
        return ok({ ok: true, style: gaya });
      }
      const adalahDev = await bolehPanel(who);
      // Paket Developer (bingkai medali = segmen ke-5 terisi) khusus Developer.
      const bingkaiMedali = (gaya.split(".")[4] ?? "").trim();
      if (!adalahDev && bingkaiMedali && bingkaiMedali !== "bawaan") {
        return fail(403, "Paket lencana ini khusus Developer");
      }
      // Developer menyimpan di dev_tag_style; Admin di admin_tag_style (terpisah).
      const kolom = adalahDev ? "dev_tag_style" : "admin_tag_style";
      const baris = await rows(`users?id=eq.${enc(who.sub)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ [kolom]: gaya }),
      });
      if (!baris.length) return fail(404, "Profil tidak ditemukan");
      return ok({ ok: true, style: gaya });
    }

    /**
     * Gaya **bingkai foto profil** (mis. `"ring.glow.aurora"`) — banyak bingkai bisa dipakai
     * sekaligus, jadi nilainya daftar dipisah koma.
     *
     * Hanya **Developer** (pemilik) dan **admin** yang boleh memakai bingkai; pengguna biasa
     * ditolak (dan karenanya tidak akan pernah melihat bingkai di foto orang lain).
     */
    if (path === "/profile/avatar-frame" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!(await bolehPanelAdmin(who))) {
        return fail(403, "Fitur bingkai hanya untuk Developer dan admin");
      }
      const gaya = String(payload.style ?? "").trim().toLowerCase().slice(0, 120);
      // Bingkai premium (awalan "dev_") khusus Developer; Admin hanya bisa melihatnya.
      if (gaya.split(",").some((id) => id.trim().startsWith("dev_")) && !(await bolehPanel(who))) {
        return fail(403, "Bingkai ini khusus Developer");
      }
      // Warna nama (`nc=`) dipasang lewat gacha Warna Nama; di sini tidak ikut terhapus.
      // deno-lint-ignore no-explicit-any
      const [lamaDev] = await rows<any>(`users?select=avatar_frame&id=eq.${enc(who.sub)}&limit=1`);
      const gayaBaru = ambilNc(gaya) ? gaya : gabungNc(gaya, ambilNc(lamaDev?.avatar_frame));
      const baris = await rows(`users?id=eq.${enc(who.sub)}`, {
        method: "PATCH",
        headers: REPR,
        body: JSON.stringify({ avatar_frame: gayaBaru }),
      });
      if (!baris.length) return fail(404, "Profil tidak ditemukan");
      return ok({ ok: true, style: gayaBaru });
    }

    /* ------------------------------------------------------------------------ rilis ---- */
    // Ambil rilis terbaru dari repo publik lalu simpan ke pengaturan `update`.
    if (path === "/update/check" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase())) {
        return fail(403, "Hanya Developer yang boleh menyegarkan info rilis");
      }
      try {
        const value = await fetchLatestRelease();
        if (!value) return fail(502, "Rilis terbaru belum memuat berkas APK");
        await rows("app_settings?on_conflict=key", {
          method: "POST",
          headers: MERGE,
          body: JSON.stringify({ key: "update", value, updated_at: new Date().toISOString() }),
        });
        return ok(value);
      } catch (err) {
        return fail(502, `Gagal menghubungi GitHub: ${(err as Error).message}`);
      }
    }

    /* -------------------------------------------------------------------- lewati intro ---- */
    // Jendela intro/outro. Dibaca TANPA login (isinya bukan rahasia) supaya pemutaran tidak
    // menunggu sesi. Urutan prioritas: manual > aniskip/crowd > coba AniSkip sekali.
    if (path === "/skip" && method === "GET") {
      const slug = String(q.get("anime") ?? "").trim();
      const episode = String(q.get("episode") ?? "").trim();
      const panjang = Number(q.get("panjang") ?? 0) || 0;
      const judul = String(q.get("judul") ?? "").trim();
      if (!slug) return fail(400, "Parameter anime wajib diisi");

      // deno-lint-ignore no-explicit-any
      const ambil = async (ep: string): Promise<any | null> => {
        const found = await rows(
          "skip_times?select=*&anime_slug=eq." + enc(slug) +
            "&episode_number=eq." + enc(ep) + "&limit=1",
        );
        return found[0] ?? null;
      };

      const tepat = episode ? await ambil(episode) : null;
      const seri = await ambil("");

      // Tanda tangan Developer selalu menang, di tingkat mana pun.
      if (tepat?.sumber === "manual") return ok(rapiJendela(tepat));
      if (seri) return ok(rapiJendela(seri));
      // Baris sudah punya OP -> tidak perlu keluar jaringan lagi.
      if (tepat && tepat.op_start != null) return ok(rapiJendela(tepat));
      // Baris ada tapi OP-nya kosong -> pakai OP episode terdekat yang sudah tersimpan (seri yang
      // sama). Ini murni pembacaan database, tanpa waktu tunggu jaringan.
      if (tepat) {
        const dekat = await opTerdekatDb(slug, episode);
        if (dekat) {
          return ok(rapiJendela({
            ...tepat,
            op_start: dekat.startTime,
            op_end: dekat.endTime,
          }));
        }
      }

      // Belum ada sama sekali (atau barisnya kosong) -> tanya AniSkip sekali, termasuk cadangan OP
      // dari episode tetangga di seri yang sama. Diberi batas waktu supaya pemutaran tidak pernah
      // tertahan lama oleh layanan luar.
      if (episode && judul) {
        const hasil = await denganBatas(cariDariAniSkip(slug, episode, panjang, judul), 7000);
        if (hasil) return ok(rapiJendela(hasil));
      }
      if (tepat) return ok(rapiJendela(tepat));
      return ok({});
    }

    /** Tandai intro/outro sebuah anime - HANYA Developer. */
    if (path === "/skip/manual" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase())) {
        return fail(403, "Hanya Developer yang boleh menandai intro");
      }
      const slug = String(payload.anime ?? "").trim();
      if (!slug) return fail(400, "Anime tidak dikenal");
      const episode = String(payload.episode ?? "").trim();
      const angka = (v: unknown) => {
        const n = Number(v);
        return Number.isFinite(n) && n > 0 ? n : null;
      };
      const baris = {
        anime_slug: slug,
        episode_number: episode,
        op_start: angka(payload.op_start),
        op_end: angka(payload.op_end),
        ed_start: angka(payload.ed_start),
        ed_end: angka(payload.ed_end),
        sumber: "manual",
        updated_at: new Date().toISOString(),
      };
      const simpan = await rows("skip_times?on_conflict=anime_slug,episode_number", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify(baris),
      });
      return ok(rapiJendela(simpan[0] ?? baris));
    }

    /** Hapus tanda Developer, kembali ke data otomatis - HANYA Developer. */
    if (path === "/skip/hapus" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      if (!OWNER_EMAILS.has(who.email.trim().toLowerCase())) {
        return fail(403, "Hanya Developer yang boleh menghapus tanda intro");
      }
      const slug = String(payload.anime ?? "").trim();
      if (!slug) return fail(400, "Anime tidak dikenal");
      const episode = String(payload.episode ?? "").trim();
      await rows(
        "skip_times?anime_slug=eq." + enc(slug) + "&episode_number=eq." + enc(episode),
        { method: "DELETE", headers: REPR },
      );
      return ok({ dihapus: true });
    }

    /**
     * Catat lompatan pengguna untuk dipelajari.
     *
     * Hanya lompatan di awal episode yang menarik - itulah jendela intro. Lompatan di tengah
     * film (mencari adegan) sengaja diabaikan supaya datanya tidak tercemar.
     */
    if (path === "/skip/sample" && method === "POST") {
      const payload = await readBody();
      const who = await identify(req, payload.sub, payload.email);
      if (!who) return fail(401, "Login Google diperlukan");
      const slug = String(payload.anime ?? "").trim();
      const episode = String(payload.episode ?? "").trim();
      const dari = Number(payload.dari);
      const ke = Number(payload.ke);
      if (!slug || !episode) return fail(400, "Anime/episode kosong");
      if (!Number.isFinite(dari) || !Number.isFinite(ke)) return fail(400, "Waktu tidak valid");
      // Lompatan harus di awal episode dan cukup jauh untuk berarti.
      if (dari > 240 || ke <= dari + 15 || ke > 300) return ok({ dicatat: false });

      await rows("skip_seek_samples", {
        method: "POST",
        headers: REPR,
        body: JSON.stringify({
          anime_slug: slug,
          episode_number: episode,
          dari: Math.round(dari),
          ke: Math.round(ke),
          user_id: who.sub,
        }),
      });

      const dipelajari = await pelajariLompatan(slug, episode).catch(() => false);
      return ok({ dicatat: true, dipelajari });
    }

    /* ------------------------------------------------------------------------ notifikasi ---- */

    /** Daftarkan token perangkat FCM milik pemanggil. */
    if (path === "/push/register" && method === "POST") {
      const id = await identify(req);
      if (!id) return fail(401, "Login Google diperlukan");
      const body = await req.json().catch(() => ({}));
      const perangkat = String(body?.token ?? "").trim();
      if (!perangkat) return fail(400, "Token perangkat kosong");
      const deviceId = String(body?.device_id ?? "").trim().slice(0, 128);
      const aktif = body?.enabled === undefined ? true : !!body.enabled;
      // Satu perangkat fisik hanya boleh punya satu token aktif untuk user yang sama.
      // Saat token FCM berotasi, token lama dihapus supaya tidak mengirim notifikasi ganda.
      if (deviceId) {
        await rows(
          `device_tokens?user_id=eq.${enc(id.sub)}&device_id=eq.${enc(deviceId)}&token=neq.${enc(perangkat)}`,
          { method: "DELETE" },
        ).catch(() => {});
      }
      // SATU sakelar untuk semua kabar Kyora (episode/rilis + balasan). `enabled` adalah
      // sakelar induknya; `reply_push` hanya cerminannya supaya aplikasi versi lama tetap
      // konsisten. Karena itu `body.reply` tidak lagi dibaca terpisah.
      await rows("device_tokens?on_conflict=token", {
        method: "POST",
        headers: MERGE,
        body: JSON.stringify({
          token: perangkat,
          user_id: id.sub,
          email: (id.email ?? "").toLowerCase(),
          platform: String(body?.platform ?? "android"),
          device_id: deviceId,
          enabled: aktif,
          reply_push: aktif,
          updated_at: new Date().toISOString(),
        }),
      });
      return ok({ terdaftar: true, aktif });
    }

    /** Nyalakan / matikan notifikasi (warisan "balasan") \u2014 kini menyetel sakelar induk juga. */
    if (path === "/push/reply" && method === "POST") {
      const id = await identify(req);
      if (!id) return fail(401, "Login Google diperlukan");
      const body = await req.json().catch(() => ({}));
      const aktif = body?.enabled === undefined ? true : !!body.enabled;
      // Notifikasi sudah disatukan: endpoint warisan ini tetap ada, tetapi sekarang
      // menyalakan/mematikan SEMUA kabar sekaligus supaya `enabled` tetap jadi sakelar induk.
      await rows(`device_tokens?user_id=eq.${enc(id.sub)}`, {
        method: "PATCH",
        headers: { ...MERGE, Prefer: "return=minimal" },
        body: JSON.stringify({ enabled: aktif, reply_push: aktif, updated_at: new Date().toISOString() }),
      });
      return ok({ balasan: aktif });
    }

    /** Nyalakan / matikan notifikasi untuk semua perangkat pemanggil. */
    if (path === "/push/enabled" && method === "POST") {
      const id = await identify(req);
      if (!id) return fail(401, "Login Google diperlukan");
      const body = await req.json().catch(() => ({}));
      const aktif = !!body?.enabled;
      await rows(`device_tokens?user_id=eq.${enc(id.sub)}`, {
        method: "PATCH",
        headers: { ...MERGE, Prefer: "return=minimal" },
        body: JSON.stringify({ enabled: aktif, reply_push: aktif, updated_at: new Date().toISOString() }),
      });
      return ok({ aktif });
    }

    /** Hapus token (dipakai saat keluar akun atau mematikan notifikasi). */
    if (path === "/push/unregister" && method === "POST") {
      const id = await identify(req);
      if (!id) return fail(401, "Login Google diperlukan");
      const body = await req.json().catch(() => ({}));
      const perangkat = String(body?.token ?? "").trim();
      if (perangkat) {
        await rows(`device_tokens?token=eq.${enc(perangkat)}`, { method: "DELETE" });
      } else {
        await rows(`device_tokens?user_id=eq.${enc(id.sub)}`, { method: "DELETE" });
      }
      return ok({ dihapus: true });
    }

    /**
     * Kirim notifikasi uji ke perangkat pemanggil.
     *
     * **Hanya admin dan Developer.** Fitur ini alat pemeriksaan internal, bukan untuk semua
     * pengguna — jadi diperiksa di sini juga, bukan hanya disembunyikan di tampilan.
     */
    if (path === "/push/test" && method === "POST") {
      const id = await identify(req);
      if (!id) return fail(401, "Login Google diperlukan");
      const baris = await rows(`users?select=email,is_developer&id=eq.${enc(id.sub)}&limit=1`);
      const boleh = isPrivilegedEmail(baris[0]?.email) || baris[0]?.is_developer === true;
      if (!boleh) return fail(403, "Uji notifikasi hanya untuk admin dan Developer");
      const daftar = await rows(`device_tokens?select=token&user_id=eq.${enc(id.sub)}`);
      let terkirim = 0;
      for (const r of daftar) {
        const hasil = await kirimFcm(
          String(r.token),
          "Notifikasi Kyora aktif",
          "Kalau kamu melihat ini, kabar episode baru akan sampai ke HP ini.",
          { jenis: "test" },
        );
        if (hasil === "ok") terkirim++;
        // Token yang sudah tidak berlaku langsung dibuang supaya daftar tetap bersih.
        if (hasil === "stale") {
          await rows(`device_tokens?token=eq.${enc(String(r.token))}`, { method: "DELETE" });
        }
      }
      return ok({ terkirim, perangkat: daftar.length });
    }

    /** Pemindaian berkala (dipanggil penjadwal, bukan aplikasi). */
    if (path === "/push/scan" && (method === "POST" || method === "GET")) {
      const kunci = req.headers.get("x-kyora-cron") ?? "";
      if (!CRON_TOKEN || !samaRahasiaSync(kunci, CRON_TOKEN)) return fail(401, "Tidak diizinkan");
      return ok(await pushScanSekali());
    }

    /* ----------------------------------------------------------------------- katalog ---- */
    // Meneruskan /anime/* ke penyedia katalog. API katalog sekarang PRIVAT: kunci wajib dan hanya
    // hidup di secret server (`KYORA_CATALOG_KEY`).
    //
    // Aturan yang penting:
    //   • JANGAN menambahkan `source` ke URL upstream — parameter itu (nilai apa pun) membuat
    //     penyedia membalas 404 sejak API diprivatkan.
    //   • Kunci dikirim lewat header `X-API-Key`, bukan query `key`.
    //   • Query klien diteruskan apa adanya, kecuali `key`, `apikey`, dan `source`.
    const rute = /^\/(anime|donghua|manga|manhwa|manhua)\/(.*)$/.exec(path);
    if (rute && method === "GET") {
      const [, jenis, sub] = rute;
      // Anti-spam: episode paling mahal (mengambil link stream baru), jadi batasnya lebih ketat.
      // Hanya penghitung di memori; hasil katalog tetap tidak disimpan di server.
      const ip = ipKlien(req, info);
      // Chapter komik hanya daftar gambar, tetapi dibatasi juga supaya tidak disedot massal.
      const lolos = sub.startsWith("episode/") || sub.startsWith("chapter/")
        ? bolehLaju(`episode:${ip}`, 30, 60_000)
        : bolehLaju(`katalog:${ip}`, 150, 60_000);
      if (!lolos) {
        return json({ error: "Terlalu cepat. Tunggu sebentar lalu coba lagi." }, 429, { "retry-after": "60" });
      }
      if (!CATALOG_KEY) {
        return fail(
          503,
          "Katalog belum dikonfigurasi di server: secret KYORA_CATALOG_KEY kosong",
        );
      }
      const akar = jenis === "anime"
        ? CATALOG_PATH
        : jenis === "donghua" ? DONGHUA_PATH : `${KOMIK_PATH}/${jenis}`;
      const target = new URL(`${CATALOG_BASE}${akar}/${sub}`);
      for (const [k, v] of q.entries()) {
        if (k === "source" || k === "key" || k === "apikey") continue;
        target.searchParams.append(k, v);
      }

      try {
        const upstream = await fetch(target, {
          signal: AbortSignal.timeout(15_000),
          headers: {
            accept: "application/json",
            "user-agent": "Kyora/1.0 (Android)",
            "X-API-Key": CATALOG_KEY,
          },
        });
        const text = await upstream.text();
        return new Response(text, {
          status: upstream.status,
          headers: { "content-type": "application/json; charset=utf-8" },
        });
      } catch (err) {
        // Jangan bocorkan alamat penyedia ke klien.
        console.error("[kyora] katalog gagal:", (err as Error).message);
        return fail(502, "Katalog sedang tidak bisa dihubungi");
      }
    }

    return fail(404, `Rute tidak dikenal: ${method} ${path}`);
  } catch (err) {
    // Detail teknis hanya ke log; aplikasi menerima kalimat Indonesia yang aman.
    console.error("[kyora]", method, path, (err as Error).message);
    return fail(500, pesanGalatRamah(err));
  }
});
