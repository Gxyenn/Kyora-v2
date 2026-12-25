/**
 * Saringan kata kasar untuk chat Clan & Clan Hall.
 * Daftar dan aturan pencocokan sama dengan saringan Chat Global / komentar di index.ts:
 * huruf besar-kecil diabaikan, angka/simbol umum disamakan, huruf berulang dipadatkan,
 * imbuhan wajar dilepas, dan kata pendek hanya cocok sebagai kata utuh.
 */
const KATA_KASAR: readonly string[] = [
  "anjing", "anjg", "anjir", "anjay", "ajg", "anjrot", "bangsat", "bangsad", "bgst", "bajingan",
  "kontol", "kntl", "memek", "mmk", "ngentot", "ngentod", "ngentd", "entot", "pepek",
  "titit", "pukimak", "kimak", "jancok", "jancuk", "jembut", "kampret", "keparat", "goblok",
  "gblk", "tolol", "idiot", "bego", "dungu", "sialan", "monyet", "babi", "taik",
  "brengsek", "setan", "lonte", "sundal", "jablay",
  "fuck", "fck", "fuk", "shit", "bitch", "bastard", "asshole", "dickhead", "motherfucker",
  "pussy", "cunt", "whore", "slut", "nigger",
];

const KATA_KASAR_PENDEK: readonly string[] = ["asu", "tai", "cok", "anj", "telk", "sex", "tolo"];

// deno-lint-ignore no-control-regex
const TAK_TERLIHAT = /[\u200B-\u200F\u202A-\u202E\u2060-\u2064\uFEFF]/g;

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

const padatKata = (s: string): string =>
  s.toLowerCase().replace(/[^a-z0-9]/g, "").replace(/(.)\1+/g, "$1");

const KATA_NORMAL: readonly string[] = [...new Set(KATA_KASAR.map(padatKata))];
const KATA_NORMAL_PENDEK: readonly string[] = [...new Set(KATA_KASAR_PENDEK.map(padatKata))];

const AWALAN: readonly string[] = [
  "meng", "meny", "menge", "men", "mem", "me", "peng", "pem", "pen", "per", "di", "ter", "ber",
  "ke", "se",
];
const AKHIRAN: readonly string[] = ["nya", "kah", "lah", "ku", "mu", "kan", "an", "in", "i"];

function kataTerlarang(kata: string): string | null {
  const kandidat = new Set<string>([kata]);
  for (const a of AWALAN) {
    if (kata.startsWith(a) && kata.length > a.length + 2) kandidat.add(kata.slice(a.length));
  }
  for (const t of [...kandidat]) {
    for (const b of AKHIRAN) {
      if (t.endsWith(b) && t.length > b.length + 2) kandidat.add(t.slice(0, -b.length));
    }
  }
  for (const k of KATA_NORMAL) if (kandidat.has(k)) return k;
  for (const k of KATA_NORMAL_PENDEK) if (kandidat.has(k)) return k;
  return null;
}

/** Kembalikan kata kasar yang ditemukan, atau `null` bila teks bersih. */
export function cariKataKasarClan(text: string): string | null {
  const kata = samakanGaya(text).split(/[^a-z0-9]+/).filter(Boolean).map(padatKata);
  for (const t of kata) {
    const k = kataTerlarang(t);
    if (k) return k;
  }
  const semua = [...KATA_NORMAL, ...KATA_NORMAL_PENDEK];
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
