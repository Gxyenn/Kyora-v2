/**
 *  Kyora · Clan · galat aplikasi
 *
 *  Format galat mengikuti server utama: `{ "error": "<kalimat Indonesia>" }` dengan status HTTP.
 *  Pesan hanya berisi kalimat ramah (tanpa detail SQL), karena `fail()` meneruskannya apa adanya.
 */
export class GalatClan extends Error {
  constructor(public status: number, message: string) {
    super(message);
    this.name = "GalatClan";
  }
}

export const tidakLogin = () => new GalatClan(401, "Login Google diperlukan");
export const dilarang = (pesan = "Kamu tidak punya izin untuk aksi ini.") => new GalatClan(403, pesan);
export const tidakDitemukan = (pesan = "Data tidak ditemukan.") => new GalatClan(404, pesan);
export const bentrok = (pesan: string) => new GalatClan(409, pesan);
export const tidakValid = (pesan: string) => new GalatClan(400, pesan);
export const terlaluSering = (pesan: string) => new GalatClan(429, pesan);

/** Ubah galat Clan menjadi balasan; galat lain dilempar lagi supaya ditangani `pesanGalatRamah`. */
export function keBalasan(err: unknown, fail: (s: number, m: string) => Response): Response {
  if (err instanceof GalatClan) return fail(err.status, err.message);
  throw err;
}
