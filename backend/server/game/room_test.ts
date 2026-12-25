import { kosongkanRoom, tanganiRuteGame, WAKTU_MAIN_MS } from "./room.ts";

const sama = (a: unknown, b: unknown) => {
  if (a !== b) throw new Error(`${a} !== ${b}`);
};

async function panggil(sub: string | null, method: string, path: string, body: unknown = {}) {
  const res = await tanganiRuteGame({
    req: new Request("http://x"),
    path,
    method,
    q: new URLSearchParams(),
    deps: {
      ok: (d) => Response.json({ data: d }),
      fail: (s, m) => Response.json({ error: m }, { status: s }),
      // deno-lint-ignore no-explicit-any
      rows: (p: string) => Promise.resolve((p.includes("handle=eq.budi") ? [{ id: "budi" }] : []) as any),
      rpcJson: () => Promise.resolve({}),
      identify: () => Promise.resolve(sub ? { sub, email: "", name: sub, avatar: "" } : null),
      readBody: () => Promise.resolve(body),
    },
  });
  return { status: res!.status, data: (await res!.json()).data };
}

Deno.test("buat, gabung, penuh, keluar", async () => {
  kosongkanRoom();
  sama((await panggil(null, "GET", "/game/rooms")).status, 401);
  const buat = await panggil("ani", "POST", "/game/rooms");
  const dasar = `/game/rooms/${buat.data.id}`;
  sama((await panggil("ani", "POST", "/game/rooms")).status, 409);
  sama((await panggil("budi", "POST", `${dasar}/join`)).data.peran_saya, "tamu");
  sama((await panggil("cici", "POST", `${dasar}/join`)).status, 409);
  sama((await panggil("cici", "POST", `${dasar}/leave`)).status, 403);
  await panggil("budi", "POST", `${dasar}/leave`);
  sama((await panggil("budi", "GET", dasar)).data.peran_saya, null);
  sama((await panggil("ani", "GET", dasar)).data.main.selesai.pemenang, "ani");
  await panggil("ani", "POST", `${dasar}/leave`);
  sama((await panggil("ani", "GET", dasar)).status, 404);
});

Deno.test("ajakan hanya untuk yang diajak", async () => {
  kosongkanRoom();
  const buat = await panggil("ani", "POST", "/game/rooms", { ajak: "@Budi" });
  const dasar = `/game/rooms/${buat.data.id}`;
  sama((await panggil("cici", "POST", `${dasar}/join`)).status, 403);
  sama((await panggil("budi", "GET", "/game/rooms")).data.rooms[0].untuk_saya, true);
  sama((await panggil("budi", "POST", `${dasar}/join`)).status, 200);
});

Deno.test("giliran, langkah sah, skakmat", async () => {
  kosongkanRoom();
  const dasar = `/game/rooms/${(await panggil("ani", "POST", "/game/rooms")).data.id}`;
  await panggil("budi", "POST", `${dasar}/join`);
  const jalan = (s: string, dari: string, ke: string) => panggil(s, "POST", `${dasar}/move`, { dari, ke });
  sama((await jalan("budi", "e7", "e5")).status, 409);
  sama((await jalan("ani", "e2", "e5")).status, 400);
  sama((await jalan("cici", "e2", "e4")).status, 403);
  await jalan("ani", "f2", "f3");
  await jalan("budi", "e7", "e5");
  await jalan("ani", "g2", "g4");
  const akhir = (await jalan("budi", "d8", "h4")).data.main;
  sama(akhir.selesai.pemenang, "budi");
  sama(akhir.selesai.alasan, "Skakmat");
  sama((await jalan("ani", "a2", "a3")).status, 409);
});

Deno.test("penonton bisa lihat, chat, dan pergi", async () => {
  kosongkanRoom();
  const dasar = `/game/rooms/${(await panggil("ani", "POST", "/game/rooms")).data.id}`;
  await panggil("budi", "POST", `${dasar}/join`);
  sama((await panggil("cici", "POST", `${dasar}/chat`, { teks: "hai" })).status, 403);
  sama((await panggil("cici", "GET", dasar)).data.penonton.length, 1);
  sama((await panggil("cici", "POST", `${dasar}/chat`, { teks: "hai" })).data.pesan[0].teks, "hai");
  sama((await panggil("cici", "POST", `${dasar}/leave`)).status, 200);
  sama((await panggil("ani", "GET", dasar)).data.penonton.length, 0);
});

Deno.test("room selesai hilang dari daftar", async () => {
  kosongkanRoom();
  const dasar = `/game/rooms/${(await panggil("ani", "POST", "/game/rooms")).data.id}`;
  await panggil("budi", "POST", `${dasar}/join`);
  await panggil("budi", "POST", `${dasar}/leave`);
  sama((await panggil("cici", "GET", "/game/rooms")).data.rooms.length, 0);
  sama((await panggil("budi", "GET", "/game/rooms")).data.rooms.length, 0);
  sama((await panggil("ani", "GET", "/game/rooms")).data.rooms.length, 1);
  sama((await panggil("ani", "POST", "/game/rooms")).status, 200);
});

Deno.test("pemain terputus membatalkan partai", async () => {
  kosongkanRoom();
  const asli = Date.now;
  let kini = asli();
  Date.now = () => kini;
  try {
    const dasar = `/game/rooms/${(await panggil("ani", "POST", "/game/rooms")).data.id}`;
    await panggil("budi", "POST", `${dasar}/join`);
    kini += 45_000;
    await panggil("ani", "GET", dasar);
    kini += 20_000;
    sama((await panggil("ani", "GET", dasar)).data.main.selesai.alasan, "Koneksi terputus");
  } finally {
    Date.now = asli;
  }
});

Deno.test("matchmaking memasangkan pencari dan terpisah dari daftar room", async () => {
  kosongkanRoom();
  const room = (await panggil("dodi", "POST", "/game/rooms")).data;
  const a = (await panggil("ani", "POST", "/game/rooms", { mode: "cari" })).data;
  sama(a.mode, "cari");
  sama(a.tamu, null);
  sama((await panggil("cici", "GET", "/game/rooms")).data.rooms.length, 1);
  const b = (await panggil("budi", "POST", "/game/rooms", { mode: "cari" })).data;
  sama(b.id, a.id);
  sama(b.peran_saya, "tamu");
  sama(b.main.waktu_tuan_ms, WAKTU_MAIN_MS);
  sama(b.main.waktu_tamu_ms, WAKTU_MAIN_MS);
  sama(b.id === room.id, false);
  sama((await panggil("cici", "GET", "/game/rooms")).data.rooms.length, 2);
});

Deno.test("jam catur 10 menit berkurang saat giliran dan kalah jika habis", async () => {
  kosongkanRoom();
  const asli = Date.now;
  let kini = asli();
  Date.now = () => kini;
  try {
    const dasar = `/game/rooms/${(await panggil("ani", "POST", "/game/rooms")).data.id}`;
    await panggil("budi", "POST", `${dasar}/join`);
    // 10 detik berlalu di giliran putih (ani), lalu ani melangkah
    kini += 10_000;
    const setelahPutih = (await panggil("ani", "POST", `${dasar}/move`, { dari: "e2", ke: "e4" })).data.main;
    sama(setelahPutih.waktu_tuan_ms, WAKTU_MAIN_MS - 10_000);
    sama(setelahPutih.waktu_tamu_ms, WAKTU_MAIN_MS);
    // Simulasi koneksi tetap aktif selama 10 menit di giliran hitam (budi) tanpa melangkah
    for (let i = 0; i < 90; i++) {
      kini += 10_000;
      await panggil("ani", "GET", dasar);
      await panggil("budi", "GET", dasar);
    }
    const akhir = (await panggil("ani", "GET", dasar)).data.main;
    sama(akhir.waktu_tamu_ms, 0);
    sama(akhir.selesai.pemenang, "ani");
    sama(akhir.selesai.alasan, "Waktu habis");
  } finally {
    Date.now = asli;
  }
});
