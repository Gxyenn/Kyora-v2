/**
 * Penyimpanan sqld untuk tabel yang berat: chat, komentar, riwayat, dan bookmark.
 *
 * `rows()` di index.ts berbicara dengan gaya PostgREST. Modul ini menerjemahkan bagian gaya itu
 * yang memang dipakai ke SQL sqld (HTTP `/v2/pipeline`), jadi rute-rutenya tidak perlu diubah.
 * Filter yang tidak dikenal sengaja dilempar sebagai error: lebih baik gagal terang-terangan
 * daripada diam-diam menghapus atau menampilkan baris yang salah.
 *
 * Skema dibuat otomatis, dan data lama disalin sekali dari Postgres (tidak dihapus di sana).
 */

// deno-lint-ignore-file no-explicit-any
type Baris = Record<string, any>;
export type Pernyataan = { sql: string; args?: unknown[] };
type Jenis = "teks" | "waktu" | "bool" | "angka";
type Tabel = { kolom: Record<string, Jenis>; kunci: string[]; indeks: string[] };

const teks = (...nama: string[]) => Object.fromEntries(nama.map((n) => [n, "teks" as Jenis]));

const TABEL: Record<string, Tabel> = {
  clan_chat_messages: {
    kolom: {
      ...teks("id", "clan_id", "user_id", "body", "reply_id", "deleted_by"),
      created_at: "waktu", deleted_at: "waktu",
    },
    kunci: ["id"],
    indeks: ["clan_id, created_at DESC", "user_id, created_at DESC"],
  },
  global_messages: {
    kolom: {
      ...teks("id", "room_id", "user_id", "body", "reply_id", "deleted_by"),
      created_at: "waktu", updated_at: "waktu", edited_at: "waktu", deleted_at: "waktu",
    },
    kunci: ["id"],
    indeks: ["room_id, created_at DESC", "user_id, created_at DESC", "created_at DESC"],
  },
  global_reads: {
    kolom: { ...teks("user_id", "room_id"), last_read_at: "waktu" },
    kunci: ["user_id", "room_id"],
    indeks: [],
  },
  global_poll_votes: {
    kolom: { ...teks("message_id", "user_id"), option: "angka", updated_at: "waktu" },
    kunci: ["message_id", "user_id"],
    indeks: [],
  },
  global_reactions: {
    kolom: { ...teks("message_id", "user_id"), reaction: "angka", updated_at: "waktu" },
    kunci: ["message_id", "user_id"],
    indeks: [],
  },
  inbox: {
    kolom: {
      ...teks(
        "id", "user_id", "kind", "thread_key", "title", "body", "ref_id", "ref_slug",
        "from_id", "from_name", "from_avatar", "reply_id", "reply_preview", "from_role",
      ),
      is_read: "bool", created_at: "waktu", edited_at: "waktu",
    },
    kunci: ["id"],
    indeks: ["user_id, kind, is_read, created_at DESC", "from_id, kind, created_at DESC", "kind, created_at DESC"],
  },
  episode_comments: {
    kolom: {
      ...teks("id", "episode_slug", "anime_slug", "user_id", "parent_id", "body"),
      pinned: "bool", created_at: "waktu", updated_at: "waktu",
    },
    kunci: ["id"],
    indeks: ["episode_slug, created_at", "user_id, created_at DESC", "parent_id"],
  },
  comment_likes: {
    kolom: { ...teks("comment_id", "user_id", "episode_slug"), created_at: "waktu" },
    kunci: ["comment_id", "user_id"],
    indeks: ["episode_slug"],
  },
  episode_reactions: {
    kolom: { ...teks("episode_slug", "user_id", "value"), created_at: "waktu" },
    kunci: ["episode_slug", "user_id"],
    indeks: ["episode_slug"],
  },
  history: {
    kolom: {
      ...teks("user_id", "episode_slug", "anime_slug", "anime_title", "episode_title", "poster"),
      position_ms: "angka", duration_ms: "angka", updated_at: "waktu",
    },
    kunci: ["user_id", "episode_slug"],
    indeks: ["user_id, updated_at DESC", "anime_slug"],
  },
  premium_requests: {
    kolom: {
      ...teks(
        "id", "user_id", "proof_url", "note", "package_id", "package_name", "status",
        "rejection_reason", "decided_by", "checkout_id",
      ),
      duration_days: "angka", amount: "angka", created_at: "waktu", decided_at: "waktu",
    },
    kunci: ["id"],
    // Satu pengguna hanya boleh punya satu transaksi menunggu (menahan kiriman ganda bersamaan),
    // dan satu checkout hanya boleh menghasilkan satu transaksi (menahan approve ganda).
    indeks: [
      "status, created_at DESC",
      "user_id, created_at DESC",
      "UNIQUE user_id WHERE status = 'pending'",
      "UNIQUE checkout_id WHERE checkout_id <> ''",
    ],
  },
  premium_checkouts: {
    kolom: {
      ...teks("id", "user_id", "package_id", "package_name", "qris_payload", "status"),
      duration_days: "angka", amount: "angka", created_at: "waktu",
    },
    kunci: ["id"],
    // `amount` diindeks karena webhook DANA mencocokkan pembayaran lewat nominal.
    indeks: ["user_id, created_at DESC", "amount, created_at DESC"],
  },
  premium_payment_log: {
    kolom: {
      ...teks("id", "hasil", "checkout_id", "teks"),
      nominal: "angka", created_at: "waktu",
    },
    kunci: ["id"],
    indeks: ["created_at DESC"],
  },
  // Pesanan Midtrans (Snap). `order_id` dipakai juga sebagai `premium_requests.checkout_id`,
  // jadi satu pesanan hanya bisa menghasilkan satu transaksi Premium (indeks unik di atas).
  // `status`: pending | paid | failed | expired | revoked.
  premium_midtrans: {
    kolom: {
      ...teks(
        "order_id", "user_id", "package_id", "package_name", "status", "midtrans_status",
        "payment_type", "transaction_id", "fraud_status", "snap_token", "redirect_url", "revoke_note",
      ),
      duration_days: "angka", amount: "angka",
      created_at: "waktu", updated_at: "waktu", expires_at: "waktu", paid_at: "waktu", revoked_at: "waktu",
    },
    kunci: ["order_id"],
    indeks: ["user_id, created_at DESC", "status, created_at DESC"],
  },
  // Jejak audit pencabutan Premium dari Panel Transaksi (penuh atau sebagian).
  premium_revokes: {
    kolom: {
      ...teks("id", "user_id", "oleh", "alasan", "order_id", "jenis"),
      hari: "angka", created_at: "waktu",
    },
    kunci: ["id"],
    indeks: ["user_id, created_at DESC"],
  },
  premium_gifts: {
    kolom: {
      // `message` (ucapan pemberi), `claim_at` (timer klaim giveaway), dan `context`
      // (profil/chat_global/komentar — pemisah limit gift) dulu ditambahkan backend lewat
      // ALTER TABLE setelah tabel dibuat. Karena sqld membuat skema dari peta ini, semuanya
      // harus ada di sini juga — kalau tidak, kolomnya tidak pernah dibuat.
      ...teks("id", "from_id", "to_id", "message", "claim_at", "context"),
      days: "angka", slots: "angka", claimed: "angka", closed: "bool",
      created_at: "waktu", expires_at: "waktu",
    },
    kunci: ["id"],
    indeks: ["expires_at"],
  },
  premium_gift_claims: {
    kolom: { ...teks("gift_id", "user_id"), created_at: "waktu" },
    kunci: ["gift_id", "user_id"],
    indeks: [],
  },
  bookmarks: {
    kolom: {
      ...teks(
        "user_id", "anime_slug", "title", "poster", "type", "quality", "status", "score",
        "episode", "total_episodes", "episode_slug", "source",
      ),
      created_at: "waktu",
    },
    kunci: ["user_id", "anime_slug"],
    // Indeks slug: kabar episode/chapter baru mencari pengikut per judul.
    indeks: ["user_id, created_at DESC", "anime_slug"],
  },
  // Riwayat Panel Transaksi yang "dihapus" hanya disembunyikan di sini (datanya tetap utuh).
  // Sebelumnya tabel ini hanya dibuat lewat SQL mentah di index.ts, jadi tidak ikut peta.
  premium_hidden: {
    kolom: { id: "teks" },
    kunci: ["id"],
    indeks: [],
  },
};

/** Kolom yang boleh kosong; sisanya diberi nilai bawaan seperti di Postgres. */
const BOLEH_NULL = new Set([
  "user_id", "to_id", "decided_at", "parent_id", "reply_id", "updated_at", "edited_at", "deleted_at",
  "paid_at", "revoked_at",
]);
/** Tabel yang dulu ikut pindah lewat `ON UPDATE CASCADE` saat id akun berganti. */
const IKUT_ID_AKUN = ["global_messages", "episode_comments", "history", "bookmarks"];

const skema = (): Pernyataan[] => [
  ...Object.entries(TABEL).flatMap(([nama, t]) => [
    {
      sql: `CREATE TABLE IF NOT EXISTS ${nama} (` +
        Object.entries(t.kolom).map(([k, j]) =>
          `"${k}" ${j === "bool" || j === "angka" ? "INTEGER" : "TEXT"}`
        ).join(", ") +
        `, PRIMARY KEY (${t.kunci.join(", ")}))`,
    },
    ...t.indeks.map((isi, i) => {
      // "UNIQUE kolom WHERE syarat" = indeks unik sebagian.
      if (isi.startsWith("UNIQUE ")) {
        const [kolom, syarat] = isi.slice(7).split(" WHERE ");
        return {
          sql: `CREATE UNIQUE INDEX IF NOT EXISTS ${nama}_unik${i} ON ${nama} (${kolom})` +
            (syarat ? ` WHERE ${syarat}` : ""),
        };
      }
      return { sql: `CREATE INDEX IF NOT EXISTS ${nama}_idx${i} ON ${nama} (${isi})` };
    }),
  ]),
  { sql: "CREATE TABLE IF NOT EXISTS kyora_meta (kunci TEXT PRIMARY KEY, nilai TEXT NOT NULL)" },
];

/** Waktu disimpan satu format (ISO UTC) supaya perbandingan teksnya benar. */
function nilai(jenis: Jenis, v: unknown): unknown {
  if (v === undefined || v === null) return null;
  if (jenis === "bool") return v === true || v === "true" || v === 1 || v === "1" ? 1 : 0;
  if (jenis === "angka") return Math.trunc(Number(v) || 0);
  if (jenis === "waktu") {
    const t = Date.parse(String(v));
    return Number.isFinite(t) ? new Date(t).toISOString() : String(v);
  }
  return String(v);
}

function bawaan(tabel: string, kolom: string, b: Baris): unknown {
  const v = b[kolom];
  if (v !== undefined && v !== null) return v;
  if (kolom === "id") return crypto.randomUUID();
  if (BOLEH_NULL.has(kolom) && !(tabel === "inbox" && (kolom === "reply_id" || kolom === "user_id"))) {
    // `history.updated_at` selalu dibutuhkan untuk urutan.
    return tabel === "history" && kolom === "updated_at" ? new Date().toISOString() : null;
  }
  const jenis = TABEL[tabel].kolom[kolom];
  if (jenis === "waktu") return new Date().toISOString();
  if (jenis === "bool") return false;
  if (jenis === "angka") return 0;
  return tabel === "inbox" && kolom === "kind" ? "system" : "";
}

const buka = (s: string) => decodeURIComponent(s.replace(/\+/g, " "));

/** Pecah di koma tingkat teratas (koma di dalam kurung milik `and(...)` / `in.(...)`). */
function pecah(s: string): string[] {
  const hasil: string[] = [];
  let dalam = 0;
  let awal = 0;
  for (let i = 0; i < s.length; i++) {
    if (s[i] === "(") dalam++;
    else if (s[i] === ")") dalam--;
    else if (s[i] === "," && dalam === 0) {
      hasil.push(s.slice(awal, i));
      awal = i + 1;
    }
  }
  hasil.push(s.slice(awal));
  return hasil.filter(Boolean);
}

function satuSyarat(tabel: string, kolom: string, isi: string, args: unknown[]): string {
  const jenis = TABEL[tabel].kolom[kolom];
  if (!jenis) throw new Error(`sqld: kolom tidak dikenal "${kolom}"`);
  const nama = `"${kolom}"`;
  if (isi === "is.null") return `${nama} IS NULL`;
  if (isi === "not.is.null") return `${nama} IS NOT NULL`;
  if (isi === "is.true") return `${nama} = 1`;
  if (isi === "is.false") return `${nama} = 0`;
  const titik = isi.indexOf(".");
  const op = isi.slice(0, titik);
  const v = isi.slice(titik + 1);
  const banding = ({ eq: "=", neq: "<>", gt: ">", gte: ">=", lt: "<", lte: "<=" } as Record<string, string>)[op];
  if (banding) {
    args.push(nilai(jenis, buka(v)));
    return `${nama} ${banding} ?`;
  }
  if (op === "like" || op === "ilike") {
    args.push(buka(v).replace(/\*/g, "%"));
    return op === "ilike" ? `LOWER(${nama}) LIKE LOWER(?)` : `${nama} LIKE ?`;
  }
  if (op === "in") {
    const daftar = pecah(v.replace(/^\(|\)$/g, ""));
    args.push(...daftar.map((x) => nilai(jenis, buka(x))));
    return daftar.length ? `${nama} IN (${daftar.map(() => "?").join(",")})` : "0";
  }
  throw new Error(`sqld: filter tidak didukung "${kolom}=${isi}"`);
}

/** Isi `or=(...)` / `and(...)`. */
function gabungan(tabel: string, isi: string, sambung: "OR" | "AND", args: unknown[]): string {
  const bagian = pecah(isi.replace(/^\(|\)$/g, "")).map((b) => {
    if (b.startsWith("and(")) return gabungan(tabel, b.slice(3), "AND", args);
    if (b.startsWith("or(")) return gabungan(tabel, b.slice(2), "OR", args);
    const titik = b.indexOf(".");
    return satuSyarat(tabel, b.slice(0, titik), b.slice(titik + 1), args);
  });
  return `(${bagian.join(` ${sambung} `)})`;
}

function uraikan(path: string) {
  const [tabel, kueri = ""] = path.split(/\?(.*)/s);
  const params = new Map<string, string>();
  const syarat: string[] = [];
  const args: unknown[] = [];
  for (const potong of kueri.split("&").filter(Boolean)) {
    const sama = potong.indexOf("=");
    const k = potong.slice(0, sama);
    const v = potong.slice(sama + 1);
    if (["select", "order", "limit", "on_conflict"].includes(k)) params.set(k, v);
    else if (k === "or") syarat.push(gabungan(tabel, v, "OR", args));
    else syarat.push(satuSyarat(tabel, k, v, args));
  }
  return { tabel, params, di: syarat.length ? ` WHERE ${syarat.join(" AND ")}` : "", args };
}

export function buatsqld(opsi: {
  url: string;
  token: string;
  /** Pembaca Postgres asli — untuk menyalin data lama dan mengambil profil penulis. */
  pg: (path: string) => Promise<Baris[]>;
}) {
  const alamat = opsi.url.trim().replace(/^libsql:\/\//, "https://").replace(/\/+$/, "");

  /**
   * sqld 0.24.33 punya bug write-lock yang sudah dikenal (libsql issue #2286): bila beberapa
   * penulis berjalan bersamaan dan sebuah checkpoint otomatis ikut mengantre, kunci tulis bisa
   * tertinggal di koneksi yang sudah menyerah. Sejak itu SEMUA tulis membeku selamanya (baca
   * masih jalan), sqld memutar CPU, dan akhirnya semua koneksi penuh sehingga setiap permintaan
   * dijawab `429 Timed out while opening database connection`. Aplikasi hanya melihat 429 itu.
   *
   * Dua penangkal di sisi klien:
   *  1. Satu pipeline TULIS dalam satu waktu (penulis diserialkan) — pemicu utamanya hilang.
   *  2. Coba ulang dengan jeda untuk 429 / 5xx yang jelas belum commit.
   * Penangkal di sisi server ada di `vps/docker-compose.yml` (+ `vps/sehat-sqld.sh`).
   */
  const BATAS_COBA = 4;
  const POLA_TULIS = /^\s*(insert|update|delete|replace|alter|create|drop)\b/i;
  const menulis = (daftar: Pernyataan[]) => daftar.some((p) => POLA_TULIS.test(p.sql));
  const tidur = (ms: number) => new Promise((r) => setTimeout(r, ms));

  let antrean: Promise<unknown> = Promise.resolve();
  function sendirian<T>(kerja: () => Promise<T>): Promise<T> {
    const giliran = antrean.then(kerja, kerja);
    antrean = giliran.catch(() => {}); // antrean tidak boleh putus karena satu kegagalan
    return giliran;
  }

  /** Galat yang aman diulang: koneksi tidak pernah terbuka atau transaksi ditolak, jadi belum
   *  ada yang commit dan pengulangan tidak menggandakan data. */
  function bolehUlang(status: number, isi: string): boolean {
    if (status === 429) return true;
    return status >= 500 &&
      /Timed out while opening|DbCreateTimeout|database is locked|SQLITE_BUSY|no transaction is active/i
        .test(isi);
  }

  function pesanGalat(status: number, isi: string): string {
    if (status === 429 || /Timed out while opening|DbCreateTimeout/i.test(isi)) {
      return "sqld HTTP 429: database sedang sibuk. Coba lagi sesaat lagi " +
        "(bila menetap: bash vps/sehat-sqld.sh)";
    }
    return `sqld HTTP ${status}: ${isi.slice(0, 300)}`;
  }

  async function jalankan(daftar: Pernyataan[]): Promise<Baris[][]> {
    const body = JSON.stringify({
      requests: [
        ...daftar.map((p) => ({
          type: "execute",
          stmt: {
            sql: p.sql,
            args: (p.args ?? []).map((a) =>
              a === null
                ? { type: "null" }
                : typeof a === "number"
                ? { type: "integer", value: String(a) }
                : { type: "text", value: String(a) }
            ),
          },
        })),
        { type: "close" },
      ],
    });

    const kirim = async () => {
      for (let coba = 1;; coba++) {
        const res = await fetch(`${alamat}/v2/pipeline`, {
          method: "POST",
          signal: AbortSignal.timeout(15_000), // sqld macet tidak boleh menahan antrean tulis selamanya
          headers: {
            Authorization: `Bearer ${opsi.token.trim()}`,
            "Content-Type": "application/json",
          },
          body,
        });
        if (res.ok) return await res.json();
        const isi = (await res.text()).slice(0, 300);
        if (coba >= BATAS_COBA || !bolehUlang(res.status, isi)) {
          throw new Error(pesanGalat(res.status, isi));
        }
        await tidur(200 * 2 ** (coba - 1) + Math.floor(Math.random() * 150));
      }
    };

    const data = menulis(daftar) ? await sendirian(kirim) : await kirim();
    return daftar.map((_, i) => {
      const r = data.results?.[i];
      if (r?.type !== "ok") throw new Error(`sqld: ${r?.error?.message ?? "jawaban tidak dikenal"}`);
      const hasil = r.response.result;
      return hasil.rows.map((baris: Baris[]) =>
        Object.fromEntries(
          hasil.cols.map((c: Baris, n: number) => [
            c.name,
            baris[n].type === "null" ? null : baris[n].value,
          ]),
        )
      );
    });
  }

  /** Kembalikan angka & boolean ke bentuk yang sama dengan jawaban Postgres. */
  function rapikan(tabel: string, daftar: Baris[]): Baris[] {
    for (const b of daftar) {
      for (const k of Object.keys(b)) {
        const jenis = TABEL[tabel].kolom[k];
        if (b[k] === null) continue;
        if (jenis === "bool") b[k] = Number(b[k]) === 1;
        else if (jenis === "angka") b[k] = Number(b[k]);
      }
    }
    return daftar;
  }

  function sisip(tabel: string, daftar: Baris[], akhiran = "", awalan = "INSERT"): Pernyataan {
    const kolom = Object.keys(TABEL[tabel].kolom);
    const tanda = `(${kolom.map(() => "?").join(",")})`;
    return {
      sql: `${awalan} INTO ${tabel} (${kolom.map((k) => `"${k}"`).join(",")}) VALUES ` +
        `${daftar.map(() => tanda).join(",")} ${akhiran}`,
      args: daftar.flatMap((b) => kolom.map((k) => nilai(TABEL[tabel].kolom[k], bawaan(tabel, k, b)))),
    };
  }

  /**
   * Salin data lama dari Postgres, sekali per tabel. Aman diulang bila terputus di tengah:
   * posisinya dicatat dan baris yang sudah ada dilewati.
   */
  async function salinDataLama() {
    const [meta] = await jalankan([{ sql: "SELECT kunci, nilai FROM kyora_meta" }]);
    const catatan = new Map(meta.map((m) => [m.kunci, m.nilai]));
    const catat = (kunci: string, isi: string): Pernyataan => ({
      sql: "INSERT OR REPLACE INTO kyora_meta (kunci, nilai) VALUES (?, ?)",
      args: [kunci, isi],
    });

    for (const [tabel, t] of Object.entries(TABEL)) {
      if (catatan.has(`salin_${tabel}`)) continue;
      let lewati = Number(catatan.get(`posisi_${tabel}`) ?? 0);
      for (;;) {
        let potong: Baris[];
        try {
          potong = await opsi.pg(
            `${tabel}?select=*&order=${t.kunci.map((k) => `${k}.asc`).join(",")}&limit=200&offset=${lewati}`,
          );
        } catch (err) {
          // Tabel yang belum pernah dibuat di Postgres berarti tidak ada data lama.
          if (/PGRST205|42P01|does not exist|Could not find the table/i.test((err as Error).message)) break;
          throw err;
        }
        if (!potong.length) break;
        lewati += potong.length;
        await jalankan([
          sisip(tabel, potong, "", "INSERT OR IGNORE"),
          catat(`posisi_${tabel}`, String(lewati)),
        ]);
      }
      await jalankan([catat(`salin_${tabel}`, "selesai")]);
    }
  }

  let persiapan: Promise<void> | null = null;
  const siap = () =>
    persiapan ??= (async () => {
      await jalankan(skema());
      await salinDataLama();
    })().catch((err) => {
      persiapan = null; // dicoba lagi pada permintaan berikutnya
      throw err;
    });

  /** Profil penulis tetap di Postgres; disimpan sebentar supaya polling chat tidak membebaninya. */
  const ingatan = new Map<string, { sampai: number; baris: Baris }>();
  async function tempelPenulis(daftar: Baris[], kolom: string) {
    const sekarang = Date.now();
    if (ingatan.size > 2000) ingatan.clear();
    const ids = [...new Set(daftar.map((b) => b.user_id).filter(Boolean))] as string[];
    const kurang = ids.filter((id) => !((ingatan.get(`${id}|${kolom}`)?.sampai ?? 0) > sekarang));
    if (kurang.length) {
      const pilih = kolom.split(",").includes("id") ? kolom : `id,${kolom}`;
      const users = await opsi.pg(
        `users?select=${pilih}&id=in.(${kurang.map(encodeURIComponent).join(",")})`,
      );
      for (const u of users) ingatan.set(`${u.id}|${kolom}`, { sampai: sekarang + 30_000, baris: u });
    }
    for (const b of daftar) b.author = ingatan.get(`${b.user_id}|${kolom}`)?.baris ?? null;
  }

  async function rows(path: string, init?: RequestInit): Promise<Baris[]> {
    await siap();
    const { tabel, params, di, args } = uraikan(path);
    const t = TABEL[tabel];
    const metode = (init?.method ?? "GET").toUpperCase();
    const periksa = (nama: string[]) => {
      const asing = nama.find((k) => !t.kolom[k]);
      if (asing) throw new Error(`sqld: kolom tidak dikenal "${asing}" di ${tabel}`);
    };

    if (metode === "GET") {
      let select = params.get("select") ?? "*";
      const embed = select.match(/,?author:users\(([^)]*)\)/);
      if (embed) select = select.replace(embed[0], "");
      const minta = select.split(",").filter(Boolean);
      periksa(minta.filter((k) => k !== "*"));
      if (embed && !minta.includes("*") && !minta.includes("user_id")) minta.push("user_id");
      const urut = (params.get("order") ?? "").split(",").filter(Boolean).map((o) => {
        const [kolom, arah] = o.split(".");
        periksa([kolom]);
        return `"${kolom}" ${arah === "desc" ? "DESC" : "ASC"}`;
      });
      const batas = Math.floor(Number(params.get("limit")) || 1000);
      const [hasil] = await jalankan([{
        sql: `SELECT ${minta.map((k) => (k === "*" ? k : `"${k}"`)).join(",") || "*"} FROM ${tabel}${di}` +
          (urut.length ? ` ORDER BY ${urut.join(",")}` : "") + ` LIMIT ${batas}`,
        args,
      }]);
      rapikan(tabel, hasil);
      if (embed) await tempelPenulis(hasil, embed[1]);
      return hasil;
    }

    if (metode === "POST") {
      const isi = JSON.parse(String(init?.body ?? "{}"));
      const daftar: Baris[] = Array.isArray(isi) ? isi : [isi];
      periksa(daftar.flatMap((b) => Object.keys(b)));
      let akhiran = "RETURNING *";
      const kunci = params.get("on_conflict")?.split(",");
      if (kunci) {
        periksa(kunci);
        // Hanya kolom yang dikirim yang diperbarui — sama dengan `merge-duplicates`.
        const ubah = Object.keys(daftar[0]).filter((k) => !kunci.includes(k));
        akhiran = `ON CONFLICT (${kunci.join(",")}) DO ` +
          (ubah.length ? `UPDATE SET ${ubah.map((k) => `"${k}" = excluded."${k}"`).join(",")}` : "NOTHING") +
          ` ${akhiran}`;
      }
      const [hasil] = await jalankan([sisip(tabel, daftar, akhiran)]);
      return rapikan(tabel, hasil);
    }

    // Tanpa filter berarti seluruh tabel — tidak pernah dimaksudkan oleh rute mana pun.
    if (!di) throw new Error(`sqld: ${metode} tanpa filter ditolak`);

    if (metode === "PATCH") {
      const ubah = Object.entries(JSON.parse(String(init?.body ?? "{}")));
      periksa(ubah.map(([k]) => k));
      const [hasil] = await jalankan([{
        sql: `UPDATE ${tabel} SET ${ubah.map(([k]) => `"${k}" = ?`).join(",")}${di} RETURNING *`,
        args: [...ubah.map(([k, v]) => nilai(t.kolom[k], v)), ...args],
      }]);
      return rapikan(tabel, hasil);
    }

    if (metode === "DELETE") {
      // Balasan ikut terhapus bersama induknya, seperti `ON DELETE CASCADE`.
      const sql = tabel === "episode_comments"
        ? `WITH RECURSIVE kena(id) AS (SELECT id FROM episode_comments${di} UNION ` +
          `SELECT c.id FROM episode_comments c JOIN kena k ON c.parent_id = k.id) ` +
          `DELETE FROM episode_comments WHERE id IN (SELECT id FROM kena) RETURNING *`
        : `DELETE FROM ${tabel}${di} RETURNING *`;
      const [hasil] = await jalankan([{ sql, args }]);
      return rapikan(tabel, hasil);
    }

    throw new Error(`sqld: metode tidak didukung ${metode}`);
  }

  return {
    mengurus: (path: string) => Object.hasOwn(TABEL, path.split("?")[0]),
    rows,
    /** SQL mentah (gift & giveaway). Nilai kembali apa adanya sebagai teks; pemanggil mengubah angkanya. */
    async sql(daftar: Pernyataan[]): Promise<Baris[][]> {
      await siap();
      return daftar.length ? await jalankan(daftar) : [];
    },
    /** Pengganti `ON DELETE CASCADE` saat room dihapus permanen di Postgres. */
    async hapusRoom(roomId: string) {
      await siap();
      await jalankan([
        { sql: "DELETE FROM global_messages WHERE room_id = ?", args: [roomId] },
        { sql: "DELETE FROM global_reads WHERE room_id = ?", args: [roomId] },
      ]);
    },
    /** Pengganti `ON UPDATE CASCADE` saat id akun berpindah (email sama, subject baru). */
    async gantiIdAkun(lama: string, baru: string) {
      await siap();
      await jalankan(IKUT_ID_AKUN.map((tabel) => ({
        sql: `UPDATE ${tabel} SET user_id = ? WHERE user_id = ?`,
        args: [baru, lama],
      })));
    },
  };
}
