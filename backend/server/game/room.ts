/**
 *  Kyora · Game · room duel catur (rute `/game`)
 *
 *  Room disimpan di memori server: umurnya pendek, jadi tidak perlu migrasi database.
 *  Konsekuensinya room hilang saat server dijalankan ulang.
 */
import { Chess } from "npm:chess.js@1.4.0";
import { bentrok, dilarang, keBalasan, terlaluSering, tidakDitemukan, tidakValid } from "../clan/errors.ts";
import type { KonteksClan } from "../clan/types.ts";
import { enc, petaPengguna, wajibLogin } from "../clan/validation.ts";

interface Room {
  id: string;
  tuan: string;
  tamu: string | null;
  /** Bila diisi, hanya akun ini yang boleh bergabung (ajakan custom). */
  diajak: string | null;
  /** "cari" = matchmaking otomatis, "room" = dibuat sendiri, "ajak" = duel custom undangan. */
  mode: "cari" | "room" | "ajak";
  dibuat: number;
  /** Terakhir kali salah satu pemain membuka room atau daftar room. */
  aktif: number;
  /** Ada setelah lawan bergabung. Tuan rumah memegang putih. */
  catur: Chess | null;
  /** Hasil bila selesai karena menyerah; akhir lain dibaca dari [catur]. */
  menyerah: string | null;
  /** Pemain yang kehabisan waktu (kalah waktu). */
  habisWaktu: string | null;
  /** Sisa waktu catur masing-masing pemain (ms); mulai dari 10 menit. */
  waktuTuanMs: number;
  waktuTamuMs: number;
  /** Kapan giliran aktif saat ini mulai berjalan. */
  mulaiGiliranPada: number | null;
  /** Pemain yang sudah meninggalkan room yang pertandingannya selesai. */
  pergi: Set<string>;
  /** Penonton dan kapan terakhir terlihat. */
  penonton: Map<string, number>;
  /** Kapan partai berakhir; room dihapus sebentar setelahnya. */
  selesaiPada?: number;
  /** Kapan tiap pemain terakhir menghubungi server. */
  terlihat?: Map<string, number>;
  /** Partai dibatalkan karena pemain terputus. */
  batal?: boolean;
  pesan: { n: number; dari: string; teks: string; emote: boolean; waktu: number }[];
  /** Potongan suara terbaru dari pemain; penunggu dibangunkan saat ada yang baru. */
  suara?: { n: number; dari: string; data: string }[];
  penunggu?: Set<() => void>;
}

const BASI_MS = 40 * 60_000;
const MAKS_ROOM = 200;
const JEDA_AJAK_MS = 30_000;
/** Selama ini pemain boleh terputus lalu menyambung lagi sebelum partai dibatalkan. */
const PUTUS_MS = 60_000;
/** Waktu main per pemain: 10 menit (600.000 ms). */
export const WAKTU_MAIN_MS = 10 * 60_000;
const rooms = new Map<string, Room>();
const ajakTerakhir = new Map<string, number>();

/** Untuk tes. */
export function kosongkanRoom() {
  rooms.clear();
  ajakTerakhir.clear();
}

/** Mulai papan baru dengan jam catur 10 menit untuk masing-masing pemain. */
function mulaiPertandingan(r: Room, kini: number) {
  r.catur = new Chess();
  r.waktuTuanMs = WAKTU_MAIN_MS;
  r.waktuTamuMs = WAKTU_MAIN_MS;
  r.mulaiGiliranPada = kini;
  r.habisWaktu = null;
  r.aktif = kini;
}

/** Hitung sisa waktu aktual kedua pemain pada timestamp [kini] tanpa mutasi. */
function hitungWaktu(r: Room, kini: number): { tuanMs: number; tamuMs: number } {
  const c = r.catur;
  if (!c) return { tuanMs: WAKTU_MAIN_MS, tamuMs: WAKTU_MAIN_MS };
  if (r.batal || r.menyerah || r.habisWaktu || c.isGameOver()) {
    return { tuanMs: Math.max(0, r.waktuTuanMs), tamuMs: Math.max(0, r.waktuTamuMs) };
  }
  const berjalan = Math.max(0, kini - (r.mulaiGiliranPada ?? kini));
  if (c.turn() === "w") {
    return { tuanMs: Math.max(0, r.waktuTuanMs - berjalan), tamuMs: Math.max(0, r.waktuTamuMs) };
  }
  return { tuanMs: Math.max(0, r.waktuTuanMs), tamuMs: Math.max(0, r.waktuTamuMs - berjalan) };
}

/** Periksa apakah pemain yang sedang gilirannya sudah kehabisan waktu; jika iya, kalah waktu. */
function sinkronWaktu(r: Room, kini: number) {
  const c = r.catur;
  if (!c || r.batal || r.menyerah || r.habisWaktu || c.isGameOver()) return;
  const { tuanMs, tamuMs } = hitungWaktu(r, kini);
  if (c.turn() === "w" && tuanMs <= 0) {
    r.waktuTuanMs = 0;
    r.habisWaktu = r.tuan;
    r.selesaiPada ??= kini;
  } else if (c.turn() === "b" && tamuMs <= 0) {
    r.waktuTamuMs = 0;
    r.habisWaktu = r.tamu;
    r.selesaiPada ??= kini;
  }
}

function bersihkan(kini: number) {
  for (const [id, r] of rooms) {
    const putus = [r.tuan, r.tamu].some((p) => p && !r.pergi.has(p) && kini - (r.terlihat?.get(p) ?? kini) > PUTUS_MS);
    if (putus && !hasilAkhir(r)) {
      if (!r.catur) { rooms.delete(id); continue; }
      r.batal = true;
    }
    sinkronWaktu(r, kini);
    if (hasilAkhir(r)) r.selesaiPada ??= kini;
    if (kini - r.aktif > BASI_MS || (r.selesaiPada && kini - r.selesaiPada > 60_000)) rooms.delete(id);
  }
}

const roomMilik = (sub: string) =>
  [...rooms.values()].find((r) => (r.tuan === sub || r.tamu === sub) && !r.pergi.has(sub) && !hasilAkhir(r));

/** `null` selama belum selesai. `pemenang` = null berarti seri. */
function hasilAkhir(r: Room): { pemenang: string | null; alasan: string } | null {
  const c = r.catur;
  if (!c) return null;
  if (r.batal) return { pemenang: null, alasan: "Koneksi terputus" };
  if (r.menyerah) return { pemenang: r.menyerah === r.tuan ? r.tamu : r.tuan, alasan: "Menyerah" };
  if (r.habisWaktu) return { pemenang: r.habisWaktu === r.tuan ? r.tamu : r.tuan, alasan: "Waktu habis" };
  if (c.isCheckmate()) return { pemenang: c.turn() === "w" ? r.tamu : r.tuan, alasan: "Skakmat" };
  if (c.isStalemate()) return { pemenang: null, alasan: "Pat" };
  if (c.isDraw()) return { pemenang: null, alasan: "Seri" };
  return null;
}

/** Posisi papan dari sudut pandang [saya]; langkah sah hanya dikirim ke pemain yang sedang giliran. */
function papan(r: Room, saya: string, kini: number) {
  const c = r.catur;
  if (!c) return null;
  sinkronWaktu(r, kini);
  const selesai = hasilAkhir(r);
  const giliran = c.turn() === "w" ? r.tuan : r.tamu;
  const akhir = c.history({ verbose: true }).at(-1);
  const { tuanMs, tamuMs } = hitungWaktu(r, kini);
  return {
    fen: c.fen(),
    giliran: selesai ? null : giliran,
    skak: c.inCheck(),
    langkah: !selesai && giliran === saya ? [...new Set(c.moves({ verbose: true }).map((m) => m.from + m.to))] : [],
    terakhir: akhir ? akhir.from + akhir.to : "",
    selesai,
    riwayat: c.history(),
    waktu_tuan_ms: tuanMs,
    waktu_tamu_ms: tamuMs,
    sisa_ms: selesai ? 0 : (c.turn() === "w" ? tuanMs : tamuMs),
  };
}

async function tampilkan(k: KonteksClan, daftar: Room[], saya: string) {
  const kini = Date.now();
  for (const r of daftar) for (const [id, t] of r.penonton) if (kini - t > 6_000) r.penonton.delete(id);
  const orang = await petaPengguna(k.deps, daftar.flatMap((r) => [r.tuan, r.tamu ?? "", r.diajak ?? "", ...r.penonton.keys(), ...r.pesan.map((p) => p.dari)]));
  const pemain = (id: string | null) => {
    if (!id) return null;
    const u = orang.get(id);
    return {
      id,
      nama: String(u?.name || "Pengguna"),
      handle: String(u?.handle || u?.username || ""),
      avatar_url: String(u?.avatar_url || ""),
      avatar_frame: String(u?.avatar_frame || ""),
      role: String(u?.role || ""),
      tag: String(u?.tag || ""),
      is_developer: u?.is_developer === true,
      dev_tag_style: String(u?.dev_tag_style || ""),
      admin_tag_style: String(u?.admin_tag_style || ""),
      ...k.deps.lencana?.(id),
    };
  };
  return daftar.map((r) => ({
    id: r.id,
    mode: r.mode,
    tuan: pemain(r.tuan),
    tamu: pemain(r.tamu),
    diajak: pemain(r.diajak),
    peran_saya: r.pergi.has(saya) ? null : r.tuan === saya ? "tuan" : r.tamu === saya ? "tamu" : null,
    untuk_saya: r.diajak === saya,
    main: papan(r, saya, kini),
    penonton: [...r.penonton.keys()].map(pemain),
    pesan: r.pesan.map((p) => ({ n: p.n, dari: p.dari, nama: pemain(p.dari)!.nama, teks: p.teks, emote: p.emote, baru: kini - p.waktu < 4_000 })),
  }));
}

export async function tanganiRuteGame(k: KonteksClan): Promise<Response | null> {
  const { req, path, method, deps } = k;
  if (path !== "/game" && !path.startsWith("/game/")) return null;
  try {
    const me = await deps.identify(req);
    wajibLogin(me);
    const kini = Date.now();
    bersihkan(kini);
    const punya = roomMilik(me.sub);
    if (punya) {
      punya.aktif = kini;
      (punya.terlihat ??= new Map()).set(me.sub, kini);
    }

    if (path === "/game/rooms" && method === "GET") {
      // Urutan: room sendiri, ajakan untukku, lalu yang terbaru.
      const bobot = (r: Room) => r === punya ? 2 : r.diajak === me.sub ? 1 : 0;
      // Partai selesai hilang dari daftar, kecuali bagi yang masih ada di dalamnya.
      const daftar = [...rooms.values()]
        // Antrean matchmaking orang lain tidak tampil di daftar room.
        .filter((r) => r.mode !== "cari" || r.catur || r === punya)
        .filter((r) => !hasilAkhir(r) || r.penonton.has(me.sub) || ((r.tuan === me.sub || r.tamu === me.sub) && !r.pergi.has(me.sub)))
        .sort((a, b) => bobot(b) - bobot(a) || b.dibuat - a.dibuat)
        .slice(0, 50);
      return deps.ok({ rooms: await tampilkan(k, daftar, me.sub) });
    }

    if (path === "/game/rooms" && method === "POST") {
      if (punya) throw bentrok("Kamu masih ada di room lain. Keluar dulu.");
      const body = await deps.readBody();
      const handle = String(body?.ajak ?? "").trim().replace(/^@/, "").toLowerCase();
      let diajak: string | null = null;
      if (handle) {
        if (!/^[a-z0-9][a-z0-9_.]{2,19}$/.test(handle)) throw tidakValid("Nama tag tidak valid.");
        if (kini - (ajakTerakhir.get(me.sub) ?? 0) < JEDA_AJAK_MS) {
          throw terlaluSering("Tunggu sebentar sebelum mengundang lagi.");
        }
        const [u] = await deps.rows(`users?select=id&handle=eq.${enc(handle)}&limit=1`);
        if (!u) throw tidakDitemukan("Pengguna dengan nama tag itu tidak ditemukan.");
        if (String(u.id) === me.sub) throw tidakValid("Tidak bisa mengundang diri sendiri.");
        diajak = String(u.id);
      }
      // Dicek ulang setelah jeda `await`, supaya ketukan ganda tidak membuat dua room.
      if (roomMilik(me.sub)) throw bentrok("Kamu masih ada di room lain. Keluar dulu.");
      const mode = diajak ? "ajak" : body?.mode === "cari" ? "cari" : "room";
      if (mode === "cari") {
        // Tanpa `await` sampai lawan terpasang, jadi dua pencari tidak bisa sama-sama menunggu.
        const lawan = [...rooms.values()].find((r) => r.mode === "cari" && !r.catur && r.tuan !== me.sub);
        if (lawan) {
          lawan.tamu = me.sub;
          (lawan.terlihat ??= new Map()).set(me.sub, kini);
          mulaiPertandingan(lawan, kini);
          return deps.ok((await tampilkan(k, [lawan], me.sub))[0]);
        }
      }
      if (rooms.size >= MAKS_ROOM) throw bentrok("Room sedang penuh. Coba lagi sebentar lagi.");
      const room: Room = {
        id: crypto.randomUUID(),
        mode,
        tuan: me.sub,
        tamu: null,
        diajak,
        dibuat: kini,
        aktif: kini,
        catur: null,
        menyerah: null,
        habisWaktu: null,
        waktuTuanMs: WAKTU_MAIN_MS,
        waktuTamuMs: WAKTU_MAIN_MS,
        mulaiGiliranPada: null,
        pergi: new Set(),
        penonton: new Map(),
        pesan: [],
      };
      room.terlihat = new Map([[me.sub, kini]]);
      rooms.set(room.id, room);
      const [hasil] = await tampilkan(k, [room], me.sub);
      if (diajak) {
        ajakTerakhir.set(me.sub, kini);
        // Push tidak boleh menggagalkan pembuatan room.
        deps.push?.(diajak, "Undangan Custom Catur", `${hasil.tuan?.nama} mengundangmu main Custom Catur (10 menit). Ketuk untuk membuka.`, { jenis: "ajak_catur" })
          ?.catch(() => {});
      }
      return deps.ok(hasil);
    }

    const cocok = path.match(/^\/game\/rooms\/([0-9a-f-]{36})(\/join|\/leave|\/move|\/chat|\/suara)?$/);
    if (cocok) {
      const room = rooms.get(cocok[1]);
      if (!room) throw tidakDitemukan("Room sudah ditutup.");
      const aksi = cocok[2];
      const pemainRoom = (room.tuan === me.sub || room.tamu === me.sub) && !room.pergi.has(me.sub);
      // Membuka room yang sedang bermain tanpa jadi pemain = menonton.
      if (!aksi && method === "GET" && room.catur && !pemainRoom) room.penonton.set(me.sub, kini);
      // Suara: hanya pemain yang boleh bicara, penonton hanya mendengar.
      if (aksi === "/suara" && method === "POST") {
        if (!pemainRoom) throw dilarang("Hanya pemain yang bisa bicara.");
        const data = String((await deps.readBody())?.data ?? "");
        if (!data || data.length > 12_000) throw tidakValid("Suara tidak valid.");
        const antre = (room.suara ??= []);
        antre.push({ n: (antre.at(-1)?.n ?? 0) + 1, dari: me.sub, data });
        if (antre.length > 12) antre.shift();
        room.penunggu?.forEach((bangun) => bangun());
        return deps.ok({ ok: true });
      }
      if (aksi === "/suara" && method === "GET") {
        if (!pemainRoom && !room.penonton.has(me.sub)) throw dilarang("Kamu tidak ada di room ini.");
        const sejak = Number(k.q.get("sejak") ?? -1);
        const baru = () => (room.suara ?? []).filter((s) => s.n > sejak && s.dari !== me.sub);
        // Permintaan pertama hanya mengambil posisi terakhir; selanjutnya ditahan sampai ada suara.
        if (sejak >= 0 && !baru().length) {
          await new Promise<void>((selesai) => {
            const tunggu = (room.penunggu ??= new Set());
            const bangun = () => {
              if (!baru().length) return;
              clearTimeout(jam);
              tunggu.delete(bangun);
              selesai();
            };
            const jam = setTimeout(() => { tunggu.delete(bangun); selesai(); }, 8_000);
            tunggu.add(bangun);
          });
        }
        return deps.ok({ n: room.suara?.at(-1)?.n ?? 0, suara: sejak < 0 ? [] : baru() });
      }
      if (aksi === "/chat" && method === "POST") {
        if (!pemainRoom && !room.penonton.has(me.sub)) throw dilarang("Kamu tidak ada di room ini.");
        const muteRes = await deps.cekMute?.(me.sub);
        if (muteRes) return muteRes;
        const body = await deps.readBody();
        if (body?.emote === true && !pemainRoom) {
          throw dilarang("Penonton tidak bisa mengirim emote.");
        }
        const teks = String(body?.teks ?? "").trim().slice(0, 200);
        if (!teks) throw tidakValid("Pesan kosong.");
        const akhir = room.pesan.findLast((p) => p.dari === me.sub);
        if (akhir && kini - akhir.waktu < 800) throw terlaluSering("Pelan-pelan.");
        room.pesan.push({ n: (room.pesan.at(-1)?.n ?? 0) + 1, dari: me.sub, teks, emote: body?.emote === true, waktu: kini });
        if (room.pesan.length > 40) room.pesan.shift();
        return deps.ok((await tampilkan(k, [room], me.sub))[0]);
      }
      if (!aksi && method === "GET") return deps.ok((await tampilkan(k, [room], me.sub))[0]);
      if (aksi === "/join" && method === "POST") {
        if (room.tuan !== me.sub && room.tamu !== me.sub) {
          if (punya) throw bentrok("Kamu masih ada di room lain. Keluar dulu.");
          if (room.tamu) throw bentrok("Room sudah penuh.");
          if (room.diajak && room.diajak !== me.sub) throw dilarang("Room ini khusus untuk orang yang diundang.");
          room.tamu = me.sub;
          (room.terlihat ??= new Map()).set(me.sub, kini);
          mulaiPertandingan(room, kini);
        }
        return deps.ok((await tampilkan(k, [room], me.sub))[0]);
      }
      if (aksi === "/move" && method === "POST") {
        const body = await deps.readBody();
        const c = room.catur;
        if (room.tuan !== me.sub && room.tamu !== me.sub) throw dilarang("Kamu bukan pemain di room ini.");
        const sekarang = Date.now();
        sinkronWaktu(room, sekarang);
        if (!c || hasilAkhir(room)) throw bentrok("Pertandingan tidak sedang berjalan.");
        if ((c.turn() === "w" ? room.tuan : room.tamu) !== me.sub) throw bentrok("Belum giliranmu.");
        const berjalan = Math.max(0, sekarang - (room.mulaiGiliranPada ?? sekarang));
        const giliranSebelum = c.turn();
        try {
          c.move({
            from: String(body?.dari ?? ""),
            to: String(body?.ke ?? ""),
            promotion: ["q", "r", "b", "n"].includes(body?.promosi) ? body.promosi : "q",
          });
        } catch {
          throw tidakValid("Langkah tidak sah.");
        }
        // Kurangi waktu pemain yang baru melangkah, lalu mulai jam lawan.
        if (giliranSebelum === "w") {
          room.waktuTuanMs = Math.max(0, room.waktuTuanMs - berjalan);
        } else {
          room.waktuTamuMs = Math.max(0, room.waktuTamuMs - berjalan);
        }
        room.mulaiGiliranPada = sekarang;
        room.aktif = sekarang;
        return deps.ok((await tampilkan(k, [room], me.sub))[0]);
      }
      if (aksi === "/leave" && method === "POST") {
        if (room.tuan !== me.sub && room.tamu !== me.sub && room.penonton.delete(me.sub)) return deps.ok({ ok: true });
        // Sudah ada pertandingan: keluar di tengah = menyerah; room hilang setelah keduanya pergi.
        if (room.catur) {
          if (room.tuan !== me.sub && room.tamu !== me.sub) throw dilarang();
          if (!hasilAkhir(room)) room.menyerah = me.sub;
          room.pergi.add(me.sub);
          if (room.pergi.size >= 2) rooms.delete(room.id);
          return deps.ok({ ok: true });
        }
        // Tuan rumah keluar = room ditutup. Yang diajak bisa menolak ajakan.
        if (room.tuan === me.sub || (room.diajak === me.sub && room.tamu !== me.sub)) rooms.delete(room.id);
        else throw dilarang();
        return deps.ok({ ok: true });
      }
    }
    return deps.fail(404, "Rute Game tidak ditemukan.");
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
}
