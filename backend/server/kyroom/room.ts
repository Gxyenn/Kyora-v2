/**
 *  Kyora · Kyroom · room ngobrol suara & nobar (rute `/kyroom`)
 *
 *  Room disimpan di memori server (hilang saat server dijalankan ulang).
 *  - Suara dikirim per potongan pendek lewat server dengan long-poll berlatensi rendah.
 *  - Nobar HANYA menyimpan & meneruskan sinyal status dari host (episode, posisi, play/pause,
 *    kecepatan, revisi); video diputar langsung oleh masing-masing perangkat klien.
 */
import { bentrok, dilarang, keBalasan, terlaluSering, tidakDitemukan, tidakValid } from "../clan/errors.ts";
import type { KonteksClan } from "../clan/types.ts";
import { petaPengguna, wajibLogin } from "../clan/validation.ts";

interface Anggota {
  masuk: number;
  terlihat: number;
  /** Mikrofon mati atas kemauan sendiri. */
  bisu: boolean;
  /** Dibisukan pemilik room; tidak bisa bicara sampai diizinkan lagi. */
  dibisukan: boolean;
  /** Halaman room sedang terbuka di HP-nya; menentukan siapa pemegang kendali nobar. */
  diLayar: boolean;
}

interface NobarState {
  eps: string;
  judul: string;
  anime_slug: string;
  posisi: number;
  main: boolean;
  speed: number;
  sejak: number;
  rev: number;
}

interface LemparEmote {
  n: number;
  dari: string;
  ke: string;
  kode: string;
  waktu: number;
}

interface PesanChat {
  n: number;
  dari: string;
  nama: string;
  avatar_url: string;
  avatar_frame: string;
  teks: string;
  waktu: number;
}

interface Room {
  id: string;
  nama: string;
  host: string;
  dibuat: number;
  anggota: Map<string, Anggota>;
  dikeluarkan: Set<string>;
  /** Sinyal nobar anime: diatur host, anggota lain memutar video sendiri mengikuti sinyal ini. */
  nobar: NobarState | null;
  nobarRev: number;
  nomorSuara: number;
  suara: { n: number; dari: string; data: string; waktu: number }[];
  nomorEmote: number;
  emote: LemparEmote[];
  emoteTerakhir: Map<string, number>;
  nomorChat: number;
  chat: PesanChat[];
  chatTerakhir: Map<string, number[]>;
  penunggu: Set<() => void>;
}

export const MAKS_ANGGOTA = 8;
export const EMOTE_SAH = new Set(["tomat", "hati", "kue", "bunga", "salju", "api", "bintang", "petir"]);
const MAKS_ROOM = 50;
const PUTUS_MS = 60_000;
const ANTRE_SUARA = 96;
/** Potongan suara yang lebih tua dari ini dibuang agar pendengar tidak mengalami delay menumpuk. */
const UMUR_SUARA_MS = 2_500;
const ANTRE_EMOTE = 32;
const UMUR_EMOTE_MS = 6_000;
const JEDA_EMOTE_MS = 1_000;
const ANTRE_CHAT = 80;
const MAKS_TEKS_CHAT = 240;
const rooms = new Map<string, Room>();

/** Untuk tes. */
export function kosongkanKyroom() {
  rooms.clear();
}

function formatNobar(r: Room) {
  if (!r.nobar) return null;
  const elapsedSec = r.nobar.main ? ((Date.now() - r.nobar.sejak) / 1000) * r.nobar.speed : 0;
  return {
    eps: r.nobar.eps,
    judul: r.nobar.judul,
    anime_slug: r.nobar.anime_slug,
    main: r.nobar.main,
    speed: r.nobar.speed,
    rev: r.nobar.rev,
    posisi: Math.max(0, r.nobar.posisi + elapsedSec),
  };
}

/** Keluarkan anggota; room tanpa anggota dihapus, host pindah ke anggota terlama. */
function lepas(r: Room, sub: string) {
  r.anggota.delete(sub);
  if (!r.anggota.size) rooms.delete(r.id);
  else if (r.host === sub) r.host = [...r.anggota].sort((a, b) => a[1].masuk - b[1].masuk)[0][0];
  r.penunggu.forEach((bangun) => bangun());
}

function bersihkan(kini: number) {
  for (const r of [...rooms.values()]) {
    for (const [sub, a] of [...r.anggota]) if (kini - a.terlihat > PUTUS_MS) lepas(r, sub);
  }
}

const roomMilik = (sub: string) => [...rooms.values()].find((r) => r.anggota.has(sub));

function anggotaBaru(kini: number): Anggota {
  return { masuk: kini, terlihat: kini, bisu: true, dibisukan: false, diLayar: true };
}

/** Host memegang kendali nobar; selagi ia di halaman lain, anggota terlama yang masih di room. */
function pengendali(r: Room): string {
  if (r.anggota.get(r.host)?.diLayar) return r.host;
  const ganti = [...r.anggota].filter(([, a]) => a.diLayar).sort((a, b) => a[1].masuk - b[1].masuk)[0];
  return ganti?.[0] ?? r.host;
}

async function tampilkan(k: KonteksClan, daftar: Room[], saya: string) {
  const orang = await petaPengguna(k.deps, daftar.flatMap((r) => [...r.anggota.keys()]));
  return daftar.map((r) => {
    const diDalam = r.anggota.has(saya);
    return {
      id: r.id,
      nama: r.nama,
      host: r.host,
      pengendali: pengendali(r),
      maks: MAKS_ANGGOTA,
      saya_di_dalam: diDalam,
      nobar_rev: r.nobarRev,
      nobar: formatNobar(r),
      emote_n: r.nomorEmote,
      chat_n: r.nomorChat,
      chat: diDalam ? r.chat.slice(-30).map((c) => ({ ...c, saya: c.dari === saya })) : [],
      anggota: [...r.anggota].sort((a, b) => a[1].masuk - b[1].masuk).map(([id, a]) => {
        const u = orang.get(id);
        return {
          id,
          saya: id === saya,
          nama: String(u?.name || "Pengguna"),
          avatar_url: String(u?.avatar_url || ""),
          avatar_frame: String(u?.avatar_frame || ""),
          bisu: a.bisu || a.dibisukan,
          dibisukan: a.dibisukan,
        };
      }),
    };
  });
}

export async function tanganiRuteKyroom(k: KonteksClan): Promise<Response | null> {
  const { req, path, method, deps } = k;
  if (path !== "/kyroom" && !path.startsWith("/kyroom/")) return null;
  try {
    const me = await deps.identify(req);
    wajibLogin(me);
    const kini = Date.now();
    bersihkan(kini);
    const punya = roomMilik(me.sub);
    if (punya) punya.anggota.get(me.sub)!.terlihat = kini;

    if (path === "/kyroom/rooms" && method === "GET") {
      const daftar = [...rooms.values()].sort((a, b) => b.anggota.size - a.anggota.size || b.dibuat - a.dibuat);
      return deps.ok({ rooms: await tampilkan(k, daftar, me.sub) });
    }

    if (path === "/kyroom/rooms" && method === "POST") {
      const muteRes = await deps.cekMute?.(me.sub);
      if (muteRes) return muteRes;
      const nama = String((await deps.readBody())?.nama ?? "").replace(/\s+/g, " ").trim().slice(0, 40);
      if (nama.length < 3) throw tidakValid("Room name needs at least 3 characters.");
      // Dicek setelah `await`, supaya ketukan ganda tidak membuat dua room.
      if (roomMilik(me.sub)) throw bentrok("You are still in another room. Leave it first.");
      if (rooms.size >= MAKS_ROOM) throw bentrok("Too many rooms right now. Try again soon.");
      const room: Room = {
        id: crypto.randomUUID(),
        nama,
        host: me.sub,
        dibuat: kini,
        anggota: new Map([[me.sub, anggotaBaru(kini)]]),
        dikeluarkan: new Set(),
        nobar: null,
        nobarRev: 0,
        nomorSuara: 0,
        suara: [],
        nomorEmote: 0,
        emote: [],
        emoteTerakhir: new Map(),
        nomorChat: 0,
        chat: [],
        chatTerakhir: new Map(),
        penunggu: new Set(),
      };
      rooms.set(room.id, room);
      return deps.ok((await tampilkan(k, [room], me.sub))[0]);
    }

    const cocok = path.match(/^\/kyroom\/rooms\/([0-9a-f-]{36})(\/join|\/leave|\/layar|\/mic|\/aksi|\/suara|\/nobar|\/emote|\/chat)?$/);
    if (!cocok) return deps.fail(404, "Rute Kyroom tidak ditemukan.");
    const room = rooms.get(cocok[1]);
    const aksi = cocok[2];
    if (aksi === "/leave" && method === "POST") {
      if (room?.anggota.has(me.sub)) lepas(room, me.sub);
      return deps.ok({ ok: true });
    }
    if (!room) throw tidakDitemukan("This room is closed.");

    if (aksi === "/join" && method === "POST") {
      // Akun yang sedang kena mute chat juga tidak boleh ikut ngobrol suara.
      const muteRes = await deps.cekMute?.(me.sub);
      if (muteRes) return muteRes;
      if (!room.anggota.has(me.sub)) {
        if (rooms.get(room.id) !== room) throw tidakDitemukan("This room is closed.");
        if (roomMilik(me.sub)) throw bentrok("You are still in another room. Leave it first.");
        if (room.dikeluarkan.has(me.sub)) throw dilarang("You were removed from this room.");
        if (room.anggota.size >= MAKS_ANGGOTA) throw bentrok("Room is full.");
        room.anggota.set(me.sub, anggotaBaru(kini));
      }
      return deps.ok((await tampilkan(k, [room], me.sub))[0]);
    }

    const saya = room.anggota.get(me.sub);
    if (!saya) throw dilarang("You are not in this room.");
    if (!aksi && method === "GET") return deps.ok((await tampilkan(k, [room], me.sub))[0]);

    if (aksi === "/layar" && method === "POST") {
      saya.diLayar = (await deps.readBody())?.aktif !== false;
      // Tidak ada lagi yang menonton: jeda di posisi terakhir supaya tidak berjalan sendiri.
      if (room.nobar?.main && ![...room.anggota.values()].some((a) => a.diLayar)) {
        const posisi = formatNobar(room)!.posisi;
        room.nobar = { ...room.nobar, posisi, main: false, sejak: Date.now(), rev: ++room.nobarRev };
      }
      room.penunggu.forEach((bangun) => bangun());
      return deps.ok((await tampilkan(k, [room], me.sub))[0]);
    }

    if (aksi === "/mic" && method === "POST") {
      saya.bisu = (await deps.readBody())?.bisu !== false;
      return deps.ok({ ok: true });
    }

    if (aksi === "/aksi" && method === "POST") {
      const body = await deps.readBody();
      if (room.host !== me.sub) throw dilarang("Only the host can do this.");
      const target = String(body?.target ?? "");
      const a = room.anggota.get(target);
      if (!a || target === me.sub) throw tidakValid("Member not found.");
      if (body?.aksi === "bisukan") a.dibisukan = true;
      else if (body?.aksi === "izinkan") a.dibisukan = false;
      else if (body?.aksi === "keluarkan") {
        room.dikeluarkan.add(target);
        lepas(room, target);
      } else throw tidakValid("Unknown action.");
      return deps.ok((await tampilkan(k, [room], me.sub))[0]);
    }

    if (aksi === "/nobar" && method === "POST") {
      const body = await deps.readBody();
      const eps = String(body?.eps ?? "").slice(0, 200);
      // Pemegang kendali sementara boleh mengatur video, tetapi hanya host yang boleh menghentikan.
      if (room.host !== me.sub && (pengendali(room) !== me.sub || !eps || !room.nobar)) {
        throw dilarang("Only the host can do this.");
      }
      const speedRaw = Number(body?.speed);
      const speed = Number.isFinite(speedRaw) ? Math.min(2, Math.max(0.5, speedRaw)) : (room.nobar?.speed ?? 1);
      const rev = ++room.nobarRev;
      room.nobar = eps
        ? {
          eps,
          judul: String(body?.judul ?? "").slice(0, 160),
          anime_slug: String(body?.anime_slug ?? room.nobar?.anime_slug ?? "").slice(0, 200),
          posisi: Math.max(0, Number(body?.posisi) || 0),
          main: body?.main !== false,
          speed,
          sejak: Date.now(),
          rev,
        }
        : null;
      // Langsung bangunkan semua listener agar sinkronisasi nobar instan tanpa menunggu poll 2 detik.
      room.penunggu.forEach((bangun) => bangun());
      return deps.ok((await tampilkan(k, [room], me.sub))[0]);
    }

    if (aksi === "/emote" && method === "POST") {
      const body = await deps.readBody();
      const ke = String(body?.ke ?? "");
      const kode = String(body?.kode ?? "").trim().toLowerCase();
      if (!EMOTE_SAH.has(kode)) throw tidakValid("Unknown emote.");
      if (!ke || ke === me.sub || !room.anggota.has(ke)) throw tidakValid("Member not found.");
      const sekarang = Date.now();
      const terakhir = room.emoteTerakhir.get(me.sub) ?? 0;
      if (sekarang - terakhir < JEDA_EMOTE_MS) throw terlaluSering("Slow down.");
      room.emoteTerakhir.set(me.sub, sekarang);
      while (room.emote.length && sekarang - room.emote[0].waktu > UMUR_EMOTE_MS * 2) room.emote.shift();
      const ev: LemparEmote = { n: ++room.nomorEmote, dari: me.sub, ke, kode, waktu: sekarang };
      room.emote.push(ev);
      if (room.emote.length > ANTRE_EMOTE) room.emote.shift();
      room.penunggu.forEach((bangun) => bangun());
      return deps.ok({ ok: true, n: ev.n, emote: ev });
    }

    if (aksi === "/chat" && method === "POST") {
      const muteRes = await deps.cekMute?.(me.sub);
      if (muteRes) return muteRes;
      const body = await deps.readBody();
      const teks = String(body?.teks ?? "").replace(/\s+/g, " ").trim().slice(0, MAKS_TEKS_CHAT);
      if (!teks) throw tidakValid("Message cannot be empty.");
      const sekarang = Date.now();
      const riwayat = (room.chatTerakhir.get(me.sub) ?? []).filter((t) => sekarang - t < 4_000);
      if (riwayat.length >= 5) throw terlaluSering("Slow down.");
      riwayat.push(sekarang);
      room.chatTerakhir.set(me.sub, riwayat);
      const orang = await petaPengguna(k.deps, [me.sub]);
      const u = orang.get(me.sub);
      const pesan: PesanChat = {
        n: ++room.nomorChat,
        dari: me.sub,
        nama: String(u?.name || "Pengguna"),
        avatar_url: String(u?.avatar_url || ""),
        avatar_frame: String(u?.avatar_frame || ""),
        teks,
        waktu: sekarang,
      };
      room.chat.push(pesan);
      if (room.chat.length > ANTRE_CHAT) room.chat.shift();
      room.penunggu.forEach((bangun) => bangun());
      return deps.ok({ ok: true, n: pesan.n, pesan: { ...pesan, saya: true } });
    }

    if (aksi === "/suara" && method === "POST") {
      if (saya.dibisukan) throw dilarang("You are muted by the host.");
      const data = String((await deps.readBody())?.data ?? "");
      if (!data || data.length > 16_000) throw tidakValid("Invalid audio.");
      const sekarang = Date.now();
      // Bersihkan potongan basi agar buffer tetap ringan dan real-time.
      while (room.suara.length && sekarang - room.suara[0].waktu > UMUR_SUARA_MS * 2) room.suara.shift();
      // Batas wajar untuk potongan 160 ms (~15-16 paket / 2,5 detik per pembicara).
      if (room.suara.filter((s) => s.dari === me.sub && sekarang - s.waktu < UMUR_SUARA_MS).length >= 28) {
        throw terlaluSering("Slow down.");
      }
      room.suara.push({ n: ++room.nomorSuara, dari: me.sub, data, waktu: sekarang });
      if (room.suara.length > ANTRE_SUARA) room.suara.shift();
      room.penunggu.forEach((bangun) => bangun());
      return deps.ok({ ok: true });
    }

    if (aksi === "/suara" && method === "GET") {
      const sejak = Number(k.q.get("sejak") ?? -1);
      const revKlien = Number(k.q.get("nobar_rev") ?? -1);
      const emoteSejak = Number(k.q.get("emote_n") ?? -1);
      const chatSejak = Number(k.q.get("chat_n") ?? -1);
      const baru = () => {
        const sekarang = Date.now();
        return room.suara
          .filter((s) => s.n > sejak && s.dari !== me.sub && sekarang - s.waktu <= UMUR_SUARA_MS)
          .map(({ n, dari, data }) => ({ n, dari, data }));
      };
      const nobarBerubah = () => revKlien >= 0 && room.nobarRev !== revKlien;
      const emoteBaru = () => {
        if (emoteSejak < 0) return [];
        const sekarang = Date.now();
        return room.emote.filter((e) => e.n > emoteSejak && e.dari !== me.sub && sekarang - e.waktu <= UMUR_EMOTE_MS);
      };
      const chatBaru = () => {
        if (chatSejak < 0) return [];
        return room.chat.filter((c) => c.n > chatSejak).map((c) => ({ ...c, saya: c.dari === me.sub }));
      };
      const adaPembaruan = () =>
        baru().length > 0 || nobarBerubah() || emoteBaru().length > 0 || chatBaru().length > 0;
      // Permintaan pertama hanya mengambil posisi terakhir; selanjutnya ditahan sampai ada suara/nobar/emote/chat.
      if (sejak >= 0 && !adaPembaruan()) {
        await new Promise<void>((selesai) => {
          const bangun = () => {
            if (!adaPembaruan() && room.anggota.has(me.sub)) return;
            clearTimeout(jam);
            room.penunggu.delete(bangun);
            selesai();
          };
          const jam = setTimeout(() => { room.penunggu.delete(bangun); selesai(); }, 8_000);
          room.penunggu.add(bangun);
        });
      }
      const boleh = room.anggota.has(me.sub);
      return deps.ok({
        n: room.nomorSuara,
        suara: sejak < 0 || !boleh ? [] : baru(),
        nobar_rev: room.nobarRev,
        nobar: boleh ? formatNobar(room) : null,
        emote_n: room.nomorEmote,
        emote: emoteSejak < 0 || !boleh ? [] : emoteBaru(),
        chat_n: room.nomorChat,
        chat: chatSejak < 0 || !boleh ? [] : chatBaru(),
      });
    }
    return deps.fail(404, "Rute Kyroom tidak ditemukan.");
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
}
