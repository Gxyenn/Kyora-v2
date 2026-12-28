import 'dart:convert';

/// Payload push Kyora — cermin kontrak `data` server + `PushRouter.kt`.
///
/// Semua nilai dari server berupa string. File ini murni (tanpa plugin)
/// supaya pemetaan jenis/ID/routing bisa diuji unit.
class PushPayload {
  const PushPayload(this.data);

  factory PushPayload.fromData(Map<dynamic, dynamic> raw) => PushPayload({
    for (final e in raw.entries) '${e.key}': '${e.value ?? ''}',
  });

  factory PushPayload.fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return const PushPayload({});
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return PushPayload.fromData(decoded);
    } catch (_) {
      // Payload rusak diperlakukan sebagai notifikasi biasa.
    }
    return const PushPayload({});
  }

  final Map<String, String> data;

  String get jenis {
    final j = data['jenis'] ?? '';
    if (j.isNotEmpty) return j;
    // Transfer leader clan memakai kunci `type`, bukan `jenis` (inkonsistensi
    // backend/Kotlin). Di Flutter ditangani sebagai jenis sendiri.
    if ((data['type'] ?? '') == 'clan_leader_transfer') {
      return 'clan_leader_transfer';
    }
    return '';
  }

  String get dari => data['dari'] ?? '';
  String get nama => data['nama'] ?? '';
  String get avatar => data['avatar'] ?? '';
  String get bingkai => data['bingkai'] ?? '';
  String get peran => data['peran'] ?? '';
  String get label => data['label'] ?? '';
  String get episode => data['episode'] ?? '';
  String get komentar => data['komentar'] ?? '';
  String get room => data['room'] ?? '';
  String get pesan => data['pesan'] ?? '';
  String get dibalas => data['dibalas'] ?? '';
  String get relasi => data['relasi'] ?? '';
  String get aksi => data['aksi'] ?? '';
  String get lokasi => data['lokasi'] ?? '';
  String get kind => data['kind'] ?? '';
  String get slug => data['slug'] ?? '';

  /// Mode katalog kabar update (anime/donghua/manga/manhwa/manhua).
  String get mode => data['mode'] ?? '';

  /// Kabar episode/chapter baru judul yang di-bookmark. Payload lama
  /// broadcast memakai `jenis=anime` tanpa mode; diperlakukan sama.
  bool get isUpdate =>
      jenis == 'update' || (jenis == 'anime' && slug.isNotEmpty);

  /// Slug detail bertanda mode (`dh--…`/`mg--…`/…; anime polos).
  /// Payload baru sudah bertanda; payload lama anime polos apa adanya.
  String get slugDetail {
    if (slug.isEmpty) return '';
    const prefix = {
      'donghua': 'dh--',
      'manga': 'mg--',
      'manhwa': 'mw--',
      'manhua': 'mh--',
    };
    final p = prefix[mode] ?? '';
    if (p.isEmpty || slug.startsWith(p)) return slug;
    // Slug sudah bertanda mode lain: jangan ditandai dua kali.
    if (prefix.values.any(slug.startsWith)) return slug;
    return '$p$slug';
  }

  /// Kunci dedup kanonik per peristiwa: kabar update lama
  /// (`anime:<penanda>`) dan baru (`update:anime:<penanda>`) untuk
  /// episode yang sama dianggap satu, jadi masa transisi backend
  /// tidak menggandakan notifikasi/lonceng.
  String get kunciDedup {
    if (isUpdate) {
      final penanda = eventId
          .replaceFirst(
            RegExp(r'^update:(anime|donghua|manga|manhwa|manhua):'),
            '',
          )
          .replaceFirst(RegExp(r'^anime:'), '');
      final m = mode.isNotEmpty ? mode : 'anime';
      if (penanda.isNotEmpty) return 'update:$m:$penanda';
      return 'update:$m:$slugDetail#$episode';
    }
    return eventId;
  }

  String get image => data['image'] ?? '';
  String get eventId => data['event_id'] ?? '';

  String get title => data['title'] ?? '';
  String get body => data['body'] ?? data['message'] ?? '';

  bool get sosial => jenis == 'afinitas' || jenis == 'friend';
  String get channelId => sosial ? 'kyora_sosial' : 'kyora_updates';

  /// Nama drawable ikon kecil, sama dengan `ikonUntuk` Kotlin.
  String get ikon => switch (jenis) {
    'chat' || 'balasan_global' || 'tag_chat' => 'ic_stat_chat',
    'komentar' => 'ic_stat_reply',
    'pengumuman' => 'ic_stat_announce',
    'feedback' => 'ic_stat_feedback',
    _ => 'ic_stat_kyora',
  };

  /// SubText, sama dengan `PushNotifier.posting` Kotlin (hanya tampil bila
  /// ada foto pengirim; pemanggil yang memutuskan).
  String get subText => switch (jenis) {
    'pengumuman' => 'Pengumuman',
    'gift' => 'Gift untukmu',
    'giveaway_global' => 'Giveaway Premium',
    'afinitas' => 'Afinitas',
    'friend' => 'Permintaan teman',
    'balasan_global' => 'Balasan di Chat Global',
    'tag_chat' when aksi == 'balas' => 'Balasan di Chat Clan',
    'tag_chat' =>
      lokasi == 'clan'
          ? 'Kamu di-tag di Chat Clan'
          : 'Kamu di-tag di Chat Global',
    'feedback' => 'Masukan pengguna',
    'staff_request' => 'Persetujuan admin',
    'premium_trx' => 'Panel Transaksi',
    'update' || 'anime' => 'Update bookmark',
    'clan_leader_transfer' => 'Clan',
    _ =>
      peran == 'developer'
          ? 'Developer'
          : peran == 'admin'
          ? 'Admin'
          : label.isNotEmpty
          ? label
          : 'Pesan pribadi',
  };

  /// Warna aksen sosial (ARGB), sama dengan `warnaSosial` Kotlin.
  int get warnaSosial {
    if (jenis == 'friend') return 0xFF4FC3F7;
    return switch (kind) {
      'partner' => 0xFFFF6B9D,
      'friend' => 0xFFFFB347,
      'sibling' => 0xFF6BA8FF,
      'trusted' => 0xFFA78BFA,
      _ => 0xFFFF6B9D,
    };
  }

  bool get adaFotoPengirim => data.containsKey('nama');

  /// Jenis yang memicu sinyal refresh chat + suppression, sama dengan daftar
  /// di `PushNotifier.tampilkan` Kotlin.
  bool get jenisChat => const {
    'chat',
    'pengumuman',
    'feedback',
    'balasan_global',
    'afinitas',
    'friend',
    'premium_trx',
    'giveaway_global',
    'tag_chat',
    'gift',
  }.contains(jenis);

  /// ID notifikasi stabil — rumus persis `notifId` Kotlin (Java hashCode).
  /// [sekarangMs] hanya dipakai bila tidak ada inti sama sekali.
  int notifId({int? sekarangMs}) {
    if (sosial && aksi == 'request' && relasi.isNotEmpty) {
      return javaHashCode('$jenis|req|$relasi');
    }
    final inti = switch (jenis) {
      'chat' => dari,
      'balasan_global' => room,
      _ => _intiUmum(),
    };
    if (inti.isEmpty) {
      final ms =
          (sekarangMs ?? DateTime.now().millisecondsSinceEpoch) & 0xFFFFFFFF;
      return ms >= 0x80000000 ? ms - 0x100000000 : ms;
    }
    return javaHashCode('$jenis|$inti');
  }

  String _intiUmum() {
    if (eventId.isNotEmpty) return eventId;
    if (komentar.isNotEmpty) return komentar;
    if (slug.isNotEmpty || episode.isNotEmpty) return '$slug#$episode';
    if (pesan.isNotEmpty) return pesan;
    if (relasi.isNotEmpty) return relasi;
    final versi = data['versi'] ?? '';
    if (versi.isNotEmpty) return versi;
    if (room.isNotEmpty) return room;
    return dari;
  }

  String toJsonString() => jsonEncode(data);
}

/// `String.hashCode()` Java/Kotlin: h = 31*h + codeUnit, 32-bit signed.
int javaHashCode(String s) {
  var h = 0;
  for (final unit in s.codeUnits) {
    h = (31 * h + unit) & 0xFFFFFFFF;
  }
  return h >= 0x80000000 ? h - 0x100000000 : h;
}

/// Tujuan navigasi hasil ketukan notifikasi.
enum PushTujuan {
  detailJudul,
  episodeKomentar,
  afinitas,
  chatManager,
  chatPribadi,
  globalRoom,
  clan,
  system,
  panelTransaksi,
  premium,
  game,
  tidakAda,
}

/// Petakan payload ke tujuan — cermin `MainActivity` Kotlin, dengan dua
/// perbaikan yang disepakati: `premium_trx` non-owner ke layar Premium
/// (Kotlin selalu ke Panel Transaksi), dan `clan_leader_transfer` ke Clan.
PushTujuan tujuanUntuk(PushPayload p, {required bool isOwner}) {
  if (p.isUpdate) {
    return p.slugDetail.isEmpty ? PushTujuan.tidakAda : PushTujuan.detailJudul;
  }
  return switch (p.jenis) {
    'komentar' =>
      p.episode.isEmpty ? PushTujuan.tidakAda : PushTujuan.episodeKomentar,
    'afinitas' => PushTujuan.afinitas,
    'friend' => PushTujuan.chatManager,
    'chat' ||
    'gift' => p.dari.isEmpty ? PushTujuan.tidakAda : PushTujuan.chatPribadi,
    'pengumuman' ||
    'balasan_global' ||
    'giveaway_global' => PushTujuan.globalRoom,
    'tag_chat' => p.lokasi == 'clan' ? PushTujuan.clan : PushTujuan.globalRoom,
    'feedback' => PushTujuan.system,
    'premium_trx' => isOwner ? PushTujuan.panelTransaksi : PushTujuan.premium,
    'ajak_catur' => PushTujuan.game,
    'clan_leader_transfer' => PushTujuan.clan,
    _ => PushTujuan.tidakAda,
  };
}

/// Id pesan yang harus dilompat: `pesan`, cadangan `dibalas` (chat/balasan).
String pesanTujuan(PushPayload p) => p.pesan.isNotEmpty ? p.pesan : p.dibalas;
