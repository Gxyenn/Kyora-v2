import { kosongkanKyroom, MAKS_ANGGOTA, tanganiRuteKyroom } from "./room.ts";

async function panggil(sub: string | null, method: string, path: string, body: unknown = {}) {
  const url = new URL("http://x" + path);
  const res = await tanganiRuteKyroom({
    req: new Request(url, { method }),
    path: url.pathname,
    method,
    q: url.searchParams,
    deps: {
      ok: (d: unknown) => Response.json({ data: d }),
      fail: (status: number, error: string) => Response.json({ error }, { status }),
      rows: async () => [],
      rpcJson: async () => null,
      identify: async () => (sub ? { sub } : null),
      readBody: async () => body,
      // deno-lint-ignore no-explicit-any
    } as any,
  });
  return { status: res!.status, ...(await res!.json()) };
}

function sama(a: unknown, b: unknown) {
  if (a !== b) throw new Error(`${a} !== ${b}`);
}

Deno.test("kyroom: buat, gabung, suara, bisukan, keluarkan, host pindah", async () => {
  kosongkanKyroom();
  sama((await panggil(null, "GET", "/kyroom/rooms")).status, 401);
  sama((await panggil("ani", "POST", "/kyroom/rooms", { nama: "a" })).status, 400);
  const r = (await panggil("ani", "POST", "/kyroom/rooms", { nama: "Santai" })).data;
  const dasar = `/kyroom/rooms/${r.id}`;
  sama((await panggil("budi", "GET", `${dasar}/suara`)).status, 403);
  sama((await panggil("budi", "POST", `${dasar}/join`)).data.anggota.length, 2);
  sama((await panggil("ani", "POST", `${dasar}/suara`, { data: "AAAA" })).status, 200);
  sama((await panggil("budi", "GET", `${dasar}/suara?sejak=0`)).data.suara.length, 1);
  sama((await panggil("budi", "POST", `${dasar}/aksi`, { target: "ani", aksi: "keluarkan" })).status, 403);
  await panggil("ani", "POST", `${dasar}/aksi`, { target: "budi", aksi: "bisukan" });
  sama((await panggil("budi", "POST", `${dasar}/suara`, { data: "AAAA" })).status, 403);
  await panggil("ani", "POST", `${dasar}/aksi`, { target: "budi", aksi: "keluarkan" });
  sama((await panggil("budi", "POST", `${dasar}/join`)).status, 403);
  sama((await panggil("cici", "POST", `${dasar}/join`)).status, 200);
  await panggil("ani", "POST", `${dasar}/leave`);
  sama((await panggil("cici", "GET", dasar)).data.host, "cici");
  await panggil("cici", "POST", `${dasar}/leave`);
  sama((await panggil("ani", "GET", "/kyroom/rooms")).data.rooms.length, 0);
});

Deno.test("kyroom: kendali nobar pindah selagi host di halaman lain", async () => {
  kosongkanKyroom();
  const dasar = `/kyroom/rooms/${(await panggil("ani", "POST", "/kyroom/rooms", { nama: "Titip" })).data.id}`;
  await panggil("budi", "POST", `${dasar}/join`);
  const isi = { eps: "x-episode-1", judul: "X - Ep 1", posisi: 5, main: true };
  await panggil("ani", "POST", `${dasar}/nobar`, isi);
  const awal = (await panggil("ani", "GET", dasar)).data;
  const pergi = (await panggil("ani", "POST", `${dasar}/layar`, { aktif: false })).data;
  sama(pergi.pengendali === awal.pengendali, false);
  sama((await panggil("budi", "POST", `${dasar}/nobar`, isi)).status, 200);
  sama((await panggil("budi", "POST", `${dasar}/nobar`, { eps: "" })).status, 403);
  sama((await panggil("ani", "POST", `${dasar}/layar`, { aktif: true })).data.pengendali, awal.pengendali);
  sama((await panggil("budi", "POST", `${dasar}/nobar`, isi)).status, 403);
});

Deno.test("kyroom: room penuh", async () => {
  kosongkanKyroom();
  const dasar = `/kyroom/rooms/${(await panggil("u0", "POST", "/kyroom/rooms", { nama: "Ramai" })).data.id}`;
  for (let i = 1; i < MAKS_ANGGOTA; i++) sama((await panggil(`u${i}`, "POST", `${dasar}/join`)).status, 200);
  sama((await panggil("lebih", "POST", `${dasar}/join`)).status, 409);
});

Deno.test("kyroom: nobar hanya diatur host dan membangunkan sinyal revisi", async () => {
  kosongkanKyroom();
  const dasar = `/kyroom/rooms/${(await panggil("ani", "POST", "/kyroom/rooms", { nama: "Nobar" })).data.id}`;
  await panggil("budi", "POST", `${dasar}/join`);
  const isi = { eps: "x-episode-1", judul: "X - Ep 1", anime_slug: "x-anime", posisi: 30, main: false, speed: 1.25 };
  sama((await panggil("budi", "POST", `${dasar}/nobar`, isi)).status, 403);
  const res = (await panggil("ani", "POST", `${dasar}/nobar`, isi)).data;
  sama(res.nobar.rev, 1);
  sama(res.nobar.speed, 1.25);
  sama(res.nobar.anime_slug, "x-anime");
  const suara = (await panggil("budi", "GET", `${dasar}/suara?sejak=0&nobar_rev=0`)).data;
  sama(suara.nobar_rev, 1);
  sama(suara.nobar.posisi, 30);
  sama((await panggil("ani", "POST", `${dasar}/nobar`, { eps: "" })).data.nobar, null);
});

Deno.test("kyroom: lempar emote ke avatar dan chat room tersinkron lewat long-poll", async () => {
  kosongkanKyroom();
  const dasar = `/kyroom/rooms/${(await panggil("ani", "POST", "/kyroom/rooms", { nama: "Seru" })).data.id}`;
  await panggil("budi", "POST", `${dasar}/join`);

  // Emote: tolak kode tidak sah atau lempar ke diri sendiri
  sama((await panggil("ani", "POST", `${dasar}/emote`, { ke: "budi", kode: "alien" })).status, 400);
  sama((await panggil("ani", "POST", `${dasar}/emote`, { ke: "ani", kode: "tomat" })).status, 400);
  const em = await panggil("ani", "POST", `${dasar}/emote`, { ke: "budi", kode: "tomat" });
  sama(em.status, 200);
  sama(em.data.n, 1);
  // Jeda antar lemparan mencegah spam
  sama((await panggil("ani", "POST", `${dasar}/emote`, { ke: "budi", kode: "hati" })).status, 429);

  // Chat: tolak kosong, terima pesan sah
  sama((await panggil("ani", "POST", `${dasar}/chat`, { teks: "   " })).status, 400);
  const ch = await panggil("ani", "POST", `${dasar}/chat`, { teks: "Halo semua!" });
  sama(ch.status, 200);
  sama(ch.data.n, 1);
  sama(ch.data.pesan.teks, "Halo semua!");

  // Budi menerima emote & chat lewat /suara
  const poll = (await panggil("budi", "GET", `${dasar}/suara?sejak=0&emote_n=0&chat_n=0`)).data;
  sama(poll.emote_n, 1);
  sama(poll.emote.length, 1);
  sama(poll.emote[0].kode, "tomat");
  sama(poll.emote[0].ke, "budi");
  sama(poll.chat_n, 1);
  sama(poll.chat.length, 1);
  sama(poll.chat[0].teks, "Halo semua!");
  sama(poll.chat[0].saya, false);

  // Anggota baru yang baru gabung langsung melihat riwayat chat terbaru
  const cici = (await panggil("cici", "POST", `${dasar}/join`)).data;
  sama(cici.chat.length, 1);
  sama(cici.chat_n, 1);
});

Deno.test("kyroom: nobar dijeda hanya saat tidak ada lagi yang menonton", async () => {
  kosongkanKyroom();
  const r = (await panggil("ani", "POST", "/kyroom/rooms", { nama: "Nobar" })).data;
  const dasar = `/kyroom/rooms/${r.id}`;
  await panggil("budi", "POST", `${dasar}/join`);
  await panggil("ani", "POST", `${dasar}/nobar`, { eps: "e1", posisi: 30, main: true });
  const hostPergi = (await panggil("ani", "POST", `${dasar}/layar`, { aktif: false })).data;
  sama(hostPergi.nobar.main, true);
  sama(hostPergi.pengendali, "budi");
  const semuaPergi = (await panggil("budi", "POST", `${dasar}/layar`, { aktif: false })).data;
  sama(semuaPergi.nobar.main, false);
  sama(semuaPergi.nobar.posisi >= 30, true);
});
