/**
 *  Kyora · Clan · pintu masuk rute
 *
 *  Dipanggil sekali dari `Deno.serve` di `../index.ts`, SETELAH pemeriksaan token aplikasi dan
 *  pemblokiran (jadi semua rute Clan otomatis ikut terlindungi). Awalan rute: `/clan`.
 */
import { penanganActivity } from "./activity.ts";
import { penanganChat } from "./chat.ts";
import { penanganClan } from "./clan.ts";
import { penanganGacha } from "./gacha.ts";
import { penanganHall } from "./hall.ts";
import { penanganIdentitas } from "./identity.ts";
import { penanganKosmetik } from "./kosmetik.ts";
import { penanganLeaderboard } from "./leaderboard.ts";
import { penanganMembership } from "./membership.ts";
import { penanganReward } from "./reward.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import { penanganWallet } from "./wallet.ts";
import { penanganXp } from "./xp.ts";

/** Daftar penangan rute, dicoba berurutan. */
const PENANGAN: PenanganRute[] = [
  penanganMembership,
  penanganXp,
  penanganWallet,
  penanganReward,
  penanganLeaderboard,
  penanganKosmetik,
  penanganGacha,
  penanganIdentitas,
  penanganHall,
  penanganChat,
  penanganActivity,
  penanganClan,
];

export const awalanClan = "/clan";

/** `Response` bila rute milik Clan dan tertangani; `null` bila bukan (lanjut ke rute lain). */
export async function tanganiRuteClan(k: KonteksClan): Promise<Response | null> {
  if (k.path !== awalanClan && !k.path.startsWith(`${awalanClan}/`)) return null;
  for (const penangan of PENANGAN) {
    const balasan = await penangan(k);
    if (balasan) return balasan;
  }
  return k.deps.fail(404, "Rute Clan tidak ditemukan.");
}
