import 'package:flutter/foundation.dart';

/// Gaya badge clan per pengguna, mengikuti `LencanaClanStore` Kotlin.
/// [clanId] ikut dicatat bila server mengirim `clan_id` supaya badge bisa
/// diketuk menuju clan-nya; kosong berarti id harus diresolusi saat diketuk.
typedef LencanaClan = ({
  String tag,
  String warna,
  String emblem,
  String clanId,
});

final ValueNotifier<Map<String, LencanaClan>> lencanaClan = ValueNotifier({});

/// Pengguna yang boleh menampilkan foto profil GIF bergerak
/// (Premium/admin/Developer), cermin `bolehGifAvatar` Kotlin. Hanya id yang
/// terbukti berhak yang tercatat `true`; tidak tercatat = tidak boleh
/// (foto Google ditampilkan statis), persis Kotlin.
final ValueNotifier<Map<String, bool>> aksesGifAvatar = ValueNotifier({});

bool _benar(Object? v) => v == true || v == 1 || '$v'.toLowerCase() == 'true';

/// Baca lencana clan + hak GIF avatar dari balasan server mana pun.
///
/// Satu pemindaian rekursif untuk semua peta pengguna: `clan_tag`/
/// `clan_color`/`clan_emblem`/`clan_id` untuk badge clan, dan
/// `tag`/`role`/`user_role`/`is_developer`/`premium_aktif` untuk hak GIF.
/// Peta yang tidak menyebut field terkait tidak mengubah catatan lama,
/// supaya balasan sebagian tidak menghapus data yang sudah diketahui.
void catatLencanaPengguna(Object? json) {
  final clan = <String, LencanaClan?>{};
  final gif = <String, bool>{};
  void telusuri(Object? v) {
    if (v is List) {
      v.forEach(telusuri);
    } else if (v is Map) {
      final id = '${v['user_id'] ?? v['id'] ?? ''}'.trim();
      if (id.isNotEmpty && v.containsKey('clan_tag')) {
        final tag = '${v['clan_tag'] ?? ''}'.trim();
        clan[id] = tag.isEmpty
            ? null
            : (
                tag: tag,
                warna: '${v['clan_color'] ?? ''}',
                emblem: '${v['clan_emblem'] ?? v['clan_tier'] ?? ''}',
                clanId: '${v['clan_id'] ?? ''}'.trim(),
              );
      }
      // Hak GIF hanya dari peta yang memang menyebut identitas peran/tag;
      // peta clan sendiri (tag = tag clan, tanpa avatar) tidak ikut.
      final peran = '${v['user_role'] ?? v['role'] ?? ''}'.trim().toLowerCase();
      final tag = '${v['tag'] ?? v['user_tag'] ?? ''}';
      final menyebutPeran =
          v.containsKey('is_developer') ||
          v.containsKey('premium_aktif') ||
          v.containsKey('user_role') ||
          (v.containsKey('role') && v.containsKey('avatar_url')) ||
          (v.containsKey('tag') && v.containsKey('avatar_url'));
      if (id.isNotEmpty && menyebutPeran) {
        gif[id] =
            _benar(v['is_developer']) ||
            peran == 'developer' ||
            peran == 'admin' ||
            _benar(v['premium_aktif']) ||
            tag.trim().toUpperCase() == 'PREMIUM';
      }
      v.values.forEach(telusuri);
    }
  }

  telusuri(json);
  if (clan.isNotEmpty) {
    final baru = {...lencanaClan.value};
    var berubah = false;
    clan.forEach((id, l) {
      // clan_id kosong dari balasan sebagian tidak menimpa id yang dikenal.
      final simpan = l != null && l.clanId.isEmpty && baru[id] != null
          ? (
              tag: l.tag,
              warna: l.warna,
              emblem: l.emblem,
              clanId: baru[id]!.clanId,
            )
          : l;
      if (baru[id] == simpan) return;
      simpan == null ? baru.remove(id) : baru[id] = simpan;
      berubah = true;
    });
    if (berubah) lencanaClan.value = baru;
  }
  if (gif.isNotEmpty) {
    final baru = {...aksesGifAvatar.value};
    var berubah = false;
    gif.forEach((id, boleh) {
      if (baru[id] == boleh) return;
      baru[id] = boleh;
      berubah = true;
    });
    if (berubah) aksesGifAvatar.value = baru;
  }
}
