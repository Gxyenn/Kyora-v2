import 'package:flutter/foundation.dart';

import 'cache_swr.dart';

/// Gaya badge clan per pengguna, mengikuti `LencanaClanStore` Kotlin.
/// [tier] (kode style dari level clan, `clan_tier`) disimpan terpisah dari
/// [emblem] gacha (`clan_emblem`): emblem gacha menang untuk gambar medali,
/// tier menentukan ornamen + warna/emblem cadangan. [clanId] ikut dicatat
/// bila server mengirim `clan_id` supaya badge bisa diketuk menuju clan-nya;
/// kosong berarti id harus diresolusi saat diketuk.
typedef LencanaClan = ({
  String tag,
  String tier,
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

/// Batas entri store lencana/GIF supaya tidak tumbuh tanpa batas selama
/// proses hidup; yang paling lama tidak disentuh dibuang lebih dulu.
const maksEntriLencana = 500;

Map<K, V> _batasiLencana<K, V>(Map<K, V> peta) {
  while (peta.length > maksEntriLencana) {
    peta.remove(peta.keys.first);
  }
  return peta;
}

/// Buang seluruh lencana/GIF tercatat — dipanggil saat logout/ganti
/// akun supaya hak/badge akun lama tidak tampil di akun berikutnya.
void bersihkanLencanaPengguna() {
  if (lencanaClan.value.isNotEmpty) lencanaClan.value = {};
  if (aksesGifAvatar.value.isNotEmpty) aksesGifAvatar.value = {};
}

/// 20 style badge clan: style baru tiap 50 level (`URUTAN_TIER_CLAN`
/// ClanBanner.kt; urutan sama dengan server).
const kodeTierClan = [
  'bulat',
  'perisai',
  'bintang',
  'kristal',
  'mahkota',
  'safir',
  'zamrud',
  'rubi',
  'topaz',
  'opal',
  'kobalt',
  'giok',
  'amber',
  'obsidian',
  'aurora',
  'nova',
  'galaksi',
  'petir',
  'fajar',
  'abadi',
];

/// Nama style badge clan (`NAMA_TINGKAT_CLAN` Kotlin).
const namaTierClan = [
  'Dasar',
  'Perisai',
  'Bintang',
  'Kristal',
  'Imperial',
  'Safir',
  'Zamrud',
  'Rubi',
  'Topaz',
  'Opal',
  'Kobalt',
  'Giok',
  'Amber',
  'Obsidian',
  'Aurora',
  'Nova',
  'Galaksi',
  'Petir',
  'Fajar',
  'Abadi',
];

/// Warna cadangan tiap style (`WARNA_TINGKAT_CLAN` Kotlin), dipakai bila
/// clan belum memasang warna gacha.
const warnaTierClanHex = [
  '#64748B',
  '#38BDF8',
  '#7052E8',
  '#F59E0B',
  '#F43F5E',
  '#2563EB',
  '#10B981',
  '#E11D48',
  '#FB923C',
  '#A5B4FC',
  '#1D4ED8',
  '#34D399',
  '#D97706',
  '#64748B',
  '#2DD4BF',
  '#E879F9',
  '#8B5CF6',
  '#FACC15',
  '#FB7185',
  '#FDE68A',
];

/// Indeks style (0–19) dari level clan: `level / 50` (`indeksTingkatClan`
/// Kotlin; Lv.1–49 Dasar, Lv.50 Perisai, …, Lv.1000 Abadi).
int indeksStyleClanDariLevel(int level) =>
    ((level < 1 ? 1 : level) ~/ 50).clamp(0, kodeTierClan.length - 1);

/// Indeks style dari kode tier; kode tak dikenal/kosong = Dasar, persis
/// `indeksDariKodeTier` Kotlin (`imperial` adalah alias `mahkota`).
int indeksStyleClanDariKode(String tier) {
  final t = tier.trim().toLowerCase();
  if (t == 'imperial') return 4;
  final i = kodeTierClan.indexOf(t);
  return i < 0 ? 0 : i;
}

/// Kode tier dari level clan (`tierDariLevel` Kotlin).
String kodeTierClanDariLevel(int level) =>
    kodeTierClan[indeksStyleClanDariLevel(level)];

/// Level pertama style ke-[indeks] (0 = Dasar di Lv.1).
int levelAwalStyleClan(int indeks) =>
    indeks <= 0 ? 1 : indeks.clamp(0, kodeTierClan.length - 1) * 50;

/// Peringkat badge 1–5 (I–V) di dalam style aktif; naik tiap 10 level
/// (`peringkatBadgeClan` Kotlin).
int peringkatBadgeClanDariLevel(int level) {
  final lv = level < 1 ? 1 : level;
  final awal = indeksStyleClanDariLevel(lv) * 50;
  return ((lv - awal) ~/ 10 + 1).clamp(1, 5);
}

/// Angka romawi peringkat I–V.
String romawiPeringkatClan(int peringkat) =>
    const ['I', 'II', 'III', 'IV', 'V'][peringkat.clamp(1, 5) - 1];

bool _benar(Object? v) => v == true || v == 1 || '$v'.toLowerCase() == 'true';

/// Catat/hapus lencana satu pengguna secara manual (`LencanaClanStore.catat`
/// Kotlin), untuk seeding dari data clan yang sudah dimuat. Tag kosong atau
/// [lencana] `null` menghapus catatan.
void catatLencanaClanManual(String userId, LencanaClan? lencana) {
  CacheStatisAkun.daftarkan(bersihkanLencanaPengguna);
  if (userId.trim().isEmpty) return;
  final lama = lencanaClan.value[userId];
  if (lencana == null || lencana.tag.trim().isEmpty) {
    if (lama == null) return;
    lencanaClan.value = {...lencanaClan.value}..remove(userId);
  } else if (lama != lencana) {
    lencanaClan.value = _batasiLencana({...lencanaClan.value, userId: lencana});
  }
}

/// Baca lencana clan + hak GIF avatar dari balasan server mana pun.
///
/// Satu pemindaian rekursif untuk semua peta pengguna: `clan_tag`/
/// `clan_tier`/`clan_color`/`clan_emblem`/`clan_id` untuk badge clan, dan
/// `tag`/`role`/`user_role`/`is_developer`/`premium_aktif` untuk hak GIF.
/// Field yang tidak disebut balasan sebagian tidak menimpa catatan lama
/// (field yang disebut, termasuk kosong, tetap menimpa — mis. emblem/warna
/// gacha dilepas), supaya balasan sebagian tidak menghapus data yang sudah
/// diketahui.
void catatLencanaPengguna(Object? json) {
  CacheStatisAkun.daftarkan(bersihkanLencanaPengguna);
  // Nilai null di catatan sebagian berarti field-nya tidak disebut server.
  final clan =
      <
        String,
        ({
          String tag,
          String? tier,
          String? warna,
          String? emblem,
          String? clanId,
        })?
      >{};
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
                tier: v.containsKey('clan_tier')
                    ? '${v['clan_tier'] ?? ''}'.trim()
                    : null,
                warna: v.containsKey('clan_color')
                    ? '${v['clan_color'] ?? ''}'
                    : null,
                emblem: v.containsKey('clan_emblem')
                    ? '${v['clan_emblem'] ?? ''}'.trim()
                    : null,
                clanId: v.containsKey('clan_id')
                    ? '${v['clan_id'] ?? ''}'.trim()
                    : null,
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
      final lama = baru[id];
      final simpan = l == null
          ? null
          : (
              tag: l.tag,
              tier: l.tier ?? lama?.tier ?? '',
              warna: l.warna ?? lama?.warna ?? '',
              emblem: l.emblem ?? lama?.emblem ?? '',
              // clan_id kosong dari balasan sebagian tidak menimpa id lama.
              clanId: (l.clanId == null || l.clanId!.isEmpty)
                  ? lama?.clanId ?? ''
                  : l.clanId!,
            );
      if (lama == simpan) return;
      simpan == null ? baru.remove(id) : baru[id] = simpan;
      berubah = true;
    });
    if (berubah) lencanaClan.value = _batasiLencana(baru);
  }
  if (gif.isNotEmpty) {
    final baru = {...aksesGifAvatar.value};
    var berubah = false;
    gif.forEach((id, boleh) {
      if (baru[id] == boleh) return;
      baru[id] = boleh;
      berubah = true;
    });
    if (berubah) aksesGifAvatar.value = _batasiLencana(baru);
  }
}
