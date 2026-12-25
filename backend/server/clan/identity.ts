/**
 * Kyora · Clan · modul identitas (ganti nama/tag berbayar, cooldown, review) dan papan pengumuman.
 */
import { dilarang, keBalasan, tidakValid } from "./errors.ts";
import type { KonteksClan, PenanganRute } from "./types.ts";
import {
  cekRpcOk,
  enc,
  mengandungKataTerlarang,
  validasiNamaClan,
  validasiTagClan,
  wajibLogin,
  wajibUuid,
} from "./validation.ts";

export const penanganIdentitas: PenanganRute = async (k: KonteksClan) => {
  const { req, path, method, q, deps } = k;

  try {
    // GET /clan/identity/check?name=&tag=&clan_id= — cek ketersediaan live
    if (path === "/clan/identity/check" && method === "GET") {
      const clanIdRaw = (q.get("clan_id") ?? "").trim();
      const clanId = clanIdRaw ? wajibUuid(clanIdRaw, "ID clan") : null;
      const name = (q.get("name") ?? "").trim();
      const tag = (q.get("tag") ?? "").trim();
      if (!name && !tag) throw tidakValid("Isi nama atau tag yang ingin dicek.");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_identity_check", {
          p_clan_id: clanId,
          p_name: name || null,
          p_tag: tag || null,
        }),
        "Gagal memeriksa ketersediaan identitas.",
      );
      return deps.ok(res);
    }

    // POST /clan/:id/identity — ganti nama/tag dari kas clan
    const matchChange = path.match(/^\/clan\/([^/]+)\/identity$/);
    if (matchChange && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchChange[1], "ID clan");
      const body = await deps.readBody();
      const name = body.name !== undefined ? validasiNamaClan(body.name) : null;
      const tag = body.tag !== undefined ? validasiTagClan(body.tag) : null;
      if (name === null && tag === null) throw tidakValid("Tidak ada perubahan identitas yang dikirim.");
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_change_identity", {
          p_actor: me.sub,
          p_clan_id: clanId,
          p_name: name,
          p_tag: tag,
        }),
        "Gagal mengubah identitas clan.",
      );
      return deps.ok(res);
    }

    // GET /clan/:id/identity/reviews — antrian review identitas clan
    const matchReviews = path.match(/^\/clan\/([^/]+)\/identity\/reviews$/);
    if (matchReviews && method === "GET") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const clanId = wajibUuid(matchReviews[1], "ID clan");
      const mem = await deps.rows(`clan_members?select=role&clan_id=eq.${enc(clanId)}&user_id=eq.${enc(me.sub)}&limit=1`);
      if (!mem.length) throw dilarang("Hanya anggota clan yang bisa melihat antrian review identitas.");
      const items = await deps.rows(
        `clan_identity_reviews?select=*&clan_id=eq.${enc(clanId)}&order=created_at.desc,id.desc&limit=30`,
      );
      return deps.ok({ items });
    }

    // POST /clan/identity/reviews/:reviewId/review — admin menyetujui/menolak flag review
    const matchReview = path.match(/^\/clan\/identity\/reviews\/([^/]+)\/review$/);
    if (matchReview && method === "POST") {
      const me = await deps.identify(req);
      wajibLogin(me);
      const reviewId = wajibUuid(matchReview[1], "ID review");
      const body = await deps.readBody();
      const res = cekRpcOk(
        await deps.rpcJson("kyora_clan_review_identity", {
          p_actor: me.sub,
          p_review_id: reviewId,
          p_approve: body.approve === true,
        }),
        "Gagal memproses review identitas.",
      );
      return deps.ok(res);
    }

    return null;
  } catch (err) {
    return keBalasan(err, deps.fail);
  }
};
