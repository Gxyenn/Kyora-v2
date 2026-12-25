// Alat ekspor/impor database sqld/libSQL lewat HTTP (/v2/pipeline).
// Dipakai untuk mencadangkan sqld secara berkala dan memulihkan cadangan JSONL Kyora sendiri.
// Impor dari database lain sudah dihapus.
// Format berkas: JSON per baris (.jsonl). Cara pakai: lihat `vps/BACKUP-README.md`.
//
//   deno run -A sqld-alat.ts ekspor <berkas.jsonl>   (alamat & token dari env DB_URL, DB_TOKEN)
//   deno run -A sqld-alat.ts impor  <berkas.jsonl>
import { createReadStream } from "node:fs";
import { createInterface } from "node:readline";

// deno-lint-ignore no-explicit-any
type Nilai = any;
type Pernyataan = { sql: string; args?: Nilai[] };

const URL_DB = (Deno.env.get("DB_URL") ?? "").trim().replace(/^libsql:\/\//, "https://").replace(/\/+$/, "");
const TOKEN = (Deno.env.get("DB_TOKEN") ?? "").trim();
const BATCH = 500;
const q = (nama: string) => `"${nama.replaceAll('"', '""')}"`;

async function kirim(daftar: Pernyataan[]) {
  const res = await fetch(`${URL_DB}/v2/pipeline`, {
    method: "POST",
    headers: { Authorization: `Bearer ${TOKEN}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      requests: [
        ...daftar.map((p) => ({ type: "execute", stmt: { sql: p.sql, args: p.args ?? [] } })),
        { type: "close" },
      ],
    }),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}: ${(await res.text()).slice(0, 300)}`);
  const data = await res.json();
  return daftar.map((_, i) => {
    const r = data.results?.[i];
    if (r?.type !== "ok") throw new Error(r?.error?.message ?? "jawaban tidak dikenal");
    return r.response.result;
  });
}

async function ekspor(berkas: string) {
  const enc = new TextEncoder();
  const f = await Deno.open(berkas, { write: true, create: true, truncate: true });
  const tulis = async (o: unknown) => { await f.write(enc.encode(JSON.stringify(o) + "\n")); };
  await tulis({ t: "info", waktu: new Date().toISOString() });

  const [skema] = await kirim([{
    sql: "SELECT type, name, sql FROM sqlite_master WHERE sql IS NOT NULL " +
      "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'libsql_%' " +
      "ORDER BY CASE type WHEN 'table' THEN 0 ELSE 1 END, rowid",
  }]);
  const tabel: string[] = [];
  for (const r of skema.rows) {
    const [jenis, nama, sql] = r.map((c: Nilai) => c.value);
    await tulis({ t: "skema", jenis, nama, sql });
    if (jenis === "table") tabel.push(nama);
  }

  let total = 0;
  for (const nama of tabel) {
    let n = 0;
    const [info] = await kirim([{ sql: `SELECT * FROM ${q(nama)} LIMIT 0` }]);
    await tulis({ t: "kolom", tabel: nama, v: info.cols.map((c: Nilai) => c.name) });
    for (;;) {
      let hasil;
      try {
        [hasil] = await kirim([{ sql: `SELECT * FROM ${q(nama)} ORDER BY rowid LIMIT ${BATCH} OFFSET ${n}` }]);
      } catch {
        [hasil] = await kirim([{ sql: `SELECT * FROM ${q(nama)} LIMIT ${BATCH} OFFSET ${n}` }]);
      }
      for (const baris of hasil.rows) await tulis({ t: "baris", tabel: nama, v: baris });
      n += hasil.rows.length;
      if (hasil.rows.length < BATCH) break;
    }
    console.log(`  ${nama}: ${n} baris`);
    total += n;
  }
  f.close();
  console.log(`Ekspor selesai: ${tabel.length} tabel, ${total} baris → ${berkas}`);
}

async function impor(berkas: string, timpa = false) {
  const abaikan = (e: unknown) => {
    if (!/already exists/i.test((e as Error).message)) throw e;
  };
  const akhir: string[] = [];
  const dibersihkan = new Set<string>();
  let antrean: Pernyataan[] = [];
  let tabelAntrean = "";
  let tabelTerakhir = "";
  let total = 0;
  const kolom: Record<string, string[]> = {};
  const kosongkan = async () => {
    if (!antrean.length) return;
    const n = antrean.length;
    // Satu transaksi per kelompok: jauh lebih cepat daripada commit per baris (terutama di disk VPS yang lambat).
    // Bila gagal di tengah, koneksi ditutup dan transaksi otomatis dibatalkan.
    await kirim([{ sql: "BEGIN" }, ...antrean, { sql: "COMMIT" }]);
    const sebelum = total;
    total += n; antrean = [];
    if (Math.floor(total / 1000) > Math.floor(sebelum / 1000) || tabelAntrean !== tabelTerakhir) {
      console.log(`  ... ${total} baris masuk (${tabelAntrean})`);
      tabelTerakhir = tabelAntrean;
    }
  };

  const baca = createInterface({ input: createReadStream(berkas), crlfDelay: Infinity });
  for await (const garis of baca) {
    if (!garis.trim()) continue;
    const o = JSON.parse(garis);
    if (o.t === "skema") {
      if (o.jenis === "table") {
        await kirim([{ sql: o.sql }]).catch(abaikan);
        if (timpa && o.nama && !dibersihkan.has(o.nama)) {
          await kirim([{ sql: `DELETE FROM ${q(o.nama)}` }]);
          dibersihkan.add(o.nama);
        }
      } else akhir.push(o.sql);
    } else if (o.t === "kolom") {
      kolom[o.tabel] = o.v;
      if (timpa && o.tabel && !dibersihkan.has(o.tabel)) {
        await kirim([{ sql: `DELETE FROM ${q(o.tabel)}` }]).catch(() => {});
        dibersihkan.add(o.tabel);
      }
    } else if (o.t === "baris") {
      if (o.tabel !== tabelAntrean) { await kosongkan(); tabelAntrean = o.tabel; }
      const aksi = timpa ? "INSERT OR REPLACE" : "INSERT OR IGNORE";
      antrean.push({
        sql: `${aksi} INTO ${q(o.tabel)} ${kolom[o.tabel] ? `(${kolom[o.tabel].map(q).join(",")})` : ""} VALUES (${o.v.map(() => "?").join(",")})`,
        args: o.v,
      });
      if (antrean.length >= 200) await kosongkan();
    }
  }
  await kosongkan();
  for (const sql of akhir) await kirim([{ sql }]).catch(abaikan);
  console.log(`Impor selesai: ${total} baris dimasukkan dari ${berkas}`);
}

const [perintah, berkas, ...opsi] = Deno.args;
const timpa = opsi.includes("--timpa") || opsi.includes("--replace");
if (!URL_DB || !berkas || !["ekspor", "impor"].includes(perintah ?? "")) {
  console.error("Pakai: DB_URL=... DB_TOKEN=... deno run -A sqld-alat.ts <ekspor|impor> <berkas.jsonl> [--timpa]");
  Deno.exit(1);
}
await (perintah === "ekspor" ? ekspor(berkas) : impor(berkas, timpa));
