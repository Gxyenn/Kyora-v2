import '../core/config.dart';
import 'models.dart';
import 'suara_pcm.dart';

/* ------------------------------------------------------------------ Afinitas ---- */

class AffinityKind {
  const AffinityKind(this.wire, this.label, this.limit);
  final String wire, label;
  final int limit;
  static const partner = AffinityKind('partner', 'Partner', 1);
  static const friend = AffinityKind('friend', 'Best Friend', 5);
  static const sibling = AffinityKind('sibling', 'Sibling', 5);
  static const trusted = AffinityKind('trusted', 'Trusted', 5);
  static const semua = [partner, friend, sibling, trusted];
  static AffinityKind fromWire(String value) =>
      semua.firstWhere((e) => e.wire == value, orElse: () => friend);
}

class AffinityEntry {
  AffinityEntry.fromJson(Json j)
    : id = textOf(j['id']),
      userId = textOf(j['user_id'], textOf(j['userId'])),
      publicId = textOf(j['public_id']),
      name = textOf(j['name'], 'Pengguna'),
      avatarUrl = textOf(j['avatar_url']),
      role = textOf(j['role'], 'member'),
      tag = textOf(j['tag']),
      isDeveloper =
          j['is_developer'] == true || textOf(j['role']) == 'developer',
      avatarFrame = textOf(j['avatar_frame']),
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']),
      premium = j['premium_aktif'] == true,
      kind = AffinityKind.fromWire(textOf(j['kind'], 'friend')),
      status = textOf(j['status'], 'pending'),
      fromMe = j['from_me'] == true || j['fromMe'] == true,
      createdAt = intOf(j['created_at'], intOf(j['createdAt'])),
      updatedAt = intOf(j['updated_at'], intOf(j['updatedAt']));
  final String id, userId, publicId, name, avatarUrl, role, tag;
  final String avatarFrame, devTagStyle, adminTagStyle;
  final bool isDeveloper, fromMe, premium;
  final AffinityKind kind;
  final String status;
  final int createdAt, updatedAt;
  bool get active => status == 'active' || status == 'accepted';
}

class AffinityState {
  AffinityState.fromJson(Json j)
    : publicEnabled = j['public'] != false && j['public_enabled'] != false,
      requestsEnabled =
          j['requests_enabled'] != false && j['requestsEnabled'] != false,
      incoming = objectsOf(j['incoming']).map(AffinityEntry.fromJson).toList(),
      outgoing = objectsOf(j['outgoing']).map(AffinityEntry.fromJson).toList(),
      active = objectsOf(j['active']).map(AffinityEntry.fromJson).toList();
  final bool publicEnabled, requestsEnabled;
  final List<AffinityEntry> incoming, outgoing, active;
}

class AffinityProfile {
  AffinityProfile.fromJson(Json j)
    : visible = j['visible'] == true,
      relationships = objectsOf(
        j['relationships'],
      ).map(AffinityEntry.fromJson).toList(),
      pair = j['pair'] is Map
          ? AffinityEntry.fromJson(objectOf(j['pair']))
          : null,
      canRequest = j['can_request'] == true,
      // Server mengirim `request_enabled` (tunggal) di /affinity/profile;
      // `requests_enabled` hanya bentuk preferensi /affinity.
      requestEnabled = j['request_enabled'] != false,
      isFriend = j['is_friend'] == true;
  final bool visible, canRequest, requestEnabled, isFriend;
  final List<AffinityEntry> relationships;
  final AffinityEntry? pair;
}

/// Keadaan pertemanan dengan satu profil — `GET /friends/profile`
/// (cermin `FriendProfile`/`parseFriendProfile` Kotlin Inbox.kt).
class FriendProfile {
  FriendProfile.fromJson(Json j)
    : pair = j['pair'] is Map ? ChatPerson.friend(objectOf(j['pair'])) : null,
      pairStatus = textOf(objectOf(j['pair'])['status']),
      pairFromMe = objectOf(j['pair'])['from_me'] == true,
      canRequest = j['can_request'] == true,
      isFriend = j['is_friend'] == true;
  const FriendProfile.kosong()
    : pair = null,
      pairStatus = '',
      pairFromMe = false,
      canRequest = false,
      isFriend = false;
  final ChatPerson? pair;
  final String pairStatus;
  final bool pairFromMe, canRequest, isFriend;
  bool get pendingKeluar => pairStatus == 'pending' && pairFromMe;
  bool get pendingMasuk => pairStatus == 'pending' && !pairFromMe;
}

/// Aksi afinitas yang berlaku terhadap profil yang dibuka — urutan
/// pemeriksaan persis blok `when` Kotlin UserProfileScreen.kt:900-947.
/// Server: `can_request` hanya true bila sudah berteman, tidak ada pair
/// aktif, tidak dalam jeda 24 jam, dan permintaan tidak dimatikan.
enum AksiAfinitasPair {
  sembunyi,
  terhubung,
  pendingBukanTeman,
  pendingKeluar,
  pendingMasuk,
  jeda,
  bisaMinta,
  permintaanDimatikan,
  belumTeman,
  tidakAda,
}

AksiAfinitasPair aksiAfinitasPair(AffinityProfile? a, {required bool isSelf}) {
  if (isSelf || a == null) return AksiAfinitasPair.sembunyi;
  final pair = a.pair;
  if (pair?.status == 'accepted') return AksiAfinitasPair.terhubung;
  if (pair?.status == 'pending' && !a.isFriend) {
    return AksiAfinitasPair.pendingBukanTeman;
  }
  if (pair?.status == 'pending' && pair!.fromMe) {
    return AksiAfinitasPair.pendingKeluar;
  }
  if (pair?.status == 'pending') return AksiAfinitasPair.pendingMasuk;
  if (pair?.status == 'ended' || pair?.status == 'declined') {
    return AksiAfinitasPair.jeda;
  }
  if (a.canRequest) return AksiAfinitasPair.bisaMinta;
  if (!a.requestEnabled) return AksiAfinitasPair.permintaanDimatikan;
  if (!a.isFriend) return AksiAfinitasPair.belumTeman;
  return AksiAfinitasPair.tidakAda;
}

/// Saringan tambah-afinitas: hanya dari daftar teman sendiri, cocok nama
/// atau ID publik (persis Kotlin AfinitasScreen.kt:322-326), bukan
/// pencarian semua akun.
List<ChatPerson> saringTemanAfinitas(List<ChatPerson> teman, String kata) {
  final q = kata.trim().toLowerCase();
  if (q.isEmpty) return List.of(teman);
  return teman
      .where(
        (f) =>
            f.name.toLowerCase().contains(q) ||
            f.publicId.toLowerCase().contains(q),
      )
      .toList();
}

/* ------------------------------------------------------------------ Kyrstal ---- */

class RarityInfo {
  const RarityInfo(this.code, this.label);
  final String code, label;
  static RarityInfo from(String raw) {
    const map = {
      'basic': 'Basic',
      'langka': 'Langka',
      'super': 'Super Langka',
      'epik': 'Epik',
      'legendaris': 'Legendaris',
      'mythic': 'Mythic',
      'imortal': 'Imortal',
    };
    final key = raw.trim().toLowerCase();
    return RarityInfo(
      map.containsKey(key) ? key : 'basic',
      map[key] ?? 'Basic',
    );
  }
}

class BorderKoleksi {
  BorderKoleksi.fromJson(Json j)
    : id = textOf(j['id']),
      raritas = RarityInfo.from(textOf(j['raritas'])),
      jumlah = intOf(j['jumlah']);
  final String id;
  final RarityInfo raritas;
  final int jumlah;
  bool get dimiliki => jumlah > 0;
}

class PeluangBorder {
  PeluangBorder.fromJson(Json j)
    : raritas = RarityInfo.from(textOf(j['raritas'])),
      persen = double.tryParse('${j['persen']}') ?? 0,
      kembali = intOf(j['kembali']),
      kembali10 = intOf(j['kembali_10']);
  final RarityInfo raritas;
  final double persen;
  final int kembali, kembali10;
}

class WarnaKoleksi {
  WarnaKoleksi.fromJson(Json j)
    : id = textOf(j['id']),
      raritas = RarityInfo.from(textOf(j['raritas'])),
      jumlah = intOf(j['jumlah']);
  final String id;
  final RarityInfo raritas;
  final int jumlah;
  bool get dimiliki => jumlah > 0;
}

class InfoWarna {
  InfoWarna.fromJson(Json? j)
    : kolam = objectsOf(j?['kolam']).map(WarnaKoleksi.fromJson).toList(),
      terpasang = textOf(j?['terpasang']),
      pitySisa = intOf(j?['pity_sisa']),
      kembali = intOf(j?['kembali'], 50);
  final List<WarnaKoleksi> kolam;
  final String terpasang;
  final int pitySisa, kembali;
}

class KyrstalInfo {
  KyrstalInfo.fromJson(Json j)
    : saldo = intOf(j['saldo']),
      takTerbatas = j['tak_terbatas'] == true,
      hargaTarik = intOf(j['harga_tarik'], 500),
      hargaTarik10 = intOf(j['harga_tarik_10'], 2000),
      pitySisa = intOf(j['pity_sisa']),
      pityMaks = intOf(j['pity_maks'], 30),
      terpasang = textOf(j['terpasang']),
      perLevel = intOf(j['per_level'], 250),
      premiumPerHari = intOf(j['premium_per_hari'], 20),
      peluang = objectsOf(j['peluang']).map(PeluangBorder.fromJson).toList(),
      kolam = objectsOf(j['kolam']).map(BorderKoleksi.fromJson).toList(),
      warna = InfoWarna.fromJson(
        j['warna'] is Map ? objectOf(j['warna']) : null,
      );
  final int saldo, hargaTarik, hargaTarik10, pitySisa, pityMaks;
  final int perLevel, premiumPerHari;
  final bool takTerbatas;
  final String terpasang;
  final List<PeluangBorder> peluang;
  final List<BorderKoleksi> kolam;
  final InfoWarna warna;
}

class HasilTarik {
  HasilTarik.fromJson(Json j)
    : id = textOf(j['id']),
      raritas = RarityInfo.from(textOf(j['raritas'])),
      baru = j['baru'] == true,
      kembali = intOf(j['kembali']);
  final String id;
  final RarityInfo raritas;
  final bool baru;
  final int kembali;
}

class HasilGacha {
  HasilGacha.fromJson(Json j)
    : hasil = objectsOf(j['hasil']).map(HasilTarik.fromJson).toList(),
      saldo = intOf(j['saldo']),
      pitySisa = intOf(j['pity_sisa']);
  final List<HasilTarik> hasil;
  final int saldo, pitySisa;
}

/* --------------------------------------------------------------------- Gift ---- */

class GiftStatus {
  GiftStatus.fromJson(Json j)
    : days = intOf(j['days']),
      slots = intOf(j['slots'], 1),
      claimed = intOf(j['claimed']),
      mine = j['mine'] == true,
      own = j['own'] == true,
      ended = j['ended'] == true,
      claimClosed = j['claim_closed'] == true,
      claimClosedReason = textOf(j['claim_closed_reason']),
      premiumHours = intOf(j['premium_hours']),
      claimMaxDays = intOf(j['claim_max_days'], 30),
      xpPerDay = intOf(j['xp_per_day'], 2000),
      kyrstalPerDay = intOf(j['kyrstal_per_day'], 50),
      message = textOf(j['message']),
      claimInMs = intOf(j['claim_in_ms']);
  final int days, slots, claimed, premiumHours, claimMaxDays;
  final int xpPerDay, kyrstalPerDay, claimInMs;
  final bool mine, own, ended, claimClosed;
  final String claimClosedReason, message;
  bool get selesai => ended || claimed >= slots;
}

class HasilKlaimGift {
  HasilKlaimGift.fromJson(Json j)
    : jam = intOf(j['hours']),
      hari = intOf(j['days']);
  final int jam, hari;
}

class HasilKirimGift {
  HasilKirimGift.fromJson(Json j)
    : id = textOf(j['id']),
      hari = intOf(j['days']),
      orang = intOf(j['slots'], 1);
  final String id;
  final int hari, orang;
}

/* ---------------------------------------------------------------------- VIP ---- */

/// Istilah pengguna sekarang VIP; nama paket dari server yang masih
/// mengandung "Premium" dinormalisasi saat dibaca.
String namaVip(String nama) => nama.replaceAll('Premium', 'VIP');

class PremiumPackage {
  PremiumPackage.fromJson(Json j)
    : id = textOf(j['id']),
      name = namaVip(textOf(j['name'], 'VIP')),
      price = intOf(j['price'], 12000),
      durationDays = intOf(j['duration_days'], 30),
      durationLabel = textOf(j['duration_label'], textOf(j['name'], '30 hari')),
      normalPrice = intOf(j['normal_price'], intOf(j['price'], 12000)),
      discountPercent = intOf(j['discount_percent']),
      discountUntil = intOf(j['discount_until']),
      bonusKyrstal = intOf(j['bonus_kyrstal'], -1),
      qris = textOf(j['qris']);
  final String id, name, durationLabel, qris;
  final int price, durationDays, normalPrice, discountPercent;
  final int discountUntil, bonusKyrstal;
}

List<PremiumPackage> defaultPremiumPackages() => [
  PremiumPackage.fromJson({
    'id': '1w',
    'name': '1 Minggu',
    'price': 5000,
    'duration_days': 7,
    'duration_label': '7 hari',
  }),
  PremiumPackage.fromJson({
    'id': '1m',
    'name': '1 Bulan',
    'price': 10000,
    'duration_days': 30,
    'duration_label': '30 hari',
  }),
  PremiumPackage.fromJson({
    'id': '2m',
    'name': '2 Bulan',
    'price': 16000,
    'duration_days': 60,
    'duration_label': '60 hari',
  }),
  PremiumPackage.fromJson({
    'id': '4m',
    'name': '4 Bulan',
    'price': 30000,
    'duration_days': 120,
    'duration_label': '120 hari',
  }),
  PremiumPackage.fromJson({
    'id': '6m',
    'name': '6 Bulan',
    'price': 45000,
    'duration_days': 180,
    'duration_label': '180 hari',
  }),
  PremiumPackage.fromJson({
    'id': '1y',
    'name': '1 Tahun',
    'price': 65000,
    'duration_days': 365,
    'duration_label': '365 hari',
  }),
];

class PremiumPending {
  PremiumPending.fromJson(Json j)
    : id = textOf(j['id']),
      packageId = textOf(j['package_id'], '1m'),
      packageName = namaVip(textOf(j['package_name'], '1 Bulan')),
      amount = intOf(j['amount'], 12000),
      durationDays = intOf(j['duration_days'], 30),
      proofUrl = textOf(j['proof_url']),
      status = textOf(j['status'], 'pending'),
      createdAt = intOf(j['created_at']);
  final String id, packageId, packageName, proofUrl, status;
  final int amount, durationDays, createdAt;
}

class PremiumRejected {
  PremiumRejected.fromJson(Json j)
    : id = textOf(j['id']),
      packageName = namaVip(textOf(j['package_name'], '1 Bulan')),
      amount = intOf(j['amount'], 12000),
      rejectionReason = textOf(j['rejection_reason']),
      decidedAt = intOf(j['decided_at']);
  final String id, packageName, rejectionReason;
  final int amount, decidedAt;
}

class PremiumHistory {
  PremiumHistory.fromJson(Json j)
    : id = textOf(j['id']),
      userId = textOf(j['user_id']),
      name = textOf(j['name'], 'Pengguna'),
      username = textOf(j['username']),
      publicId = textOf(j['public_id']),
      avatarUrl = textOf(j['avatar_url']),
      proofUrl = textOf(j['proof_url']),
      note = textOf(j['note']),
      packageId = textOf(j['package_id'], '1m'),
      packageName = namaVip(textOf(j['package_name'], '1 Bulan')),
      durationDays = intOf(j['duration_days'], 30),
      amount = intOf(j['amount'], 12000),
      status = textOf(j['status'], 'pending'),
      rejectionReason = textOf(j['rejection_reason']),
      createdAt = intOf(j['created_at']),
      decidedAt = intOf(j['decided_at']),
      premiumUntil = intOf(j['premium_until']),
      source = textOf(j['source']),
      orderId = textOf(j['order_id']),
      paymentType = textOf(j['payment_type']),
      midtransStatus = textOf(j['midtrans_status']),
      revokeNote = textOf(j['revoke_note']);
  final String id, userId, name, username, publicId, avatarUrl;
  final String proofUrl, note, packageId, packageName, status;
  final String rejectionReason, source, orderId, paymentType;
  final String midtransStatus, revokeNote;
  final int amount, durationDays, createdAt, decidedAt, premiumUntil;

  bool get isMidtrans =>
      source.toLowerCase() == 'midtrans' ||
      midtransStatus.isNotEmpty ||
      orderId.isNotEmpty;
  bool get isPending => status == 'pending';
}

class PremiumSubscriber {
  PremiumSubscriber.fromJson(Json j)
    : userId = textOf(j['user_id']),
      name = textOf(j['name'], 'Pengguna'),
      username = textOf(j['username']),
      publicId = textOf(j['public_id']),
      avatarUrl = textOf(j['avatar_url']),
      packageName = namaVip(textOf(j['package_name'], '1 Bulan')),
      startedAt = intOf(j['started_at']),
      until = intOf(j['until']),
      remainingDays = intOf(j['remaining_days']),
      active = j['active'] == true;
  final String userId, name, username, publicId, avatarUrl, packageName;
  final int startedAt, until, remainingDays;
  final bool active;
}

class MidtransOrder {
  MidtransOrder.fromJson(Json j)
    : orderId = textOf(j['order_id']),
      packageId = textOf(j['package_id']),
      packageName = namaVip(textOf(j['package_name'])),
      durationDays = intOf(j['duration_days'], 30),
      amount = intOf(j['amount']),
      status = textOf(j['status'], 'pending'),
      midtransStatus = textOf(j['midtrans_status']),
      paymentType = textOf(j['payment_type']),
      qrString = textOf(j['qr_string']),
      qrUrl = textOf(j['qr_url']),
      expiresAt = intOf(j['expires_at']),
      createdAt = intOf(j['created_at']),
      premiumActive = j['premium_active'] == true,
      until = intOf(j['until']);
  final String orderId, packageId, packageName, status, midtransStatus;
  final String paymentType, qrString, qrUrl;
  final int durationDays, amount, expiresAt, createdAt, until;
  final bool premiumActive;
}

/// Satu perolehan Premium yang dicatat server (`premium_events`):
/// sumbernya (beli/gift/claim/panel/refund) + apakah penerima sudah
/// Premium sebelum peristiwa itu. Popup Unlock Premium memutuskan dari
/// catatan ini supaya benar lintas perangkat.
class PremiumEvent {
  PremiumEvent.fromJson(Json j)
    : id = textOf(j['id']),
      source = textOf(j['source']),
      premiumBefore = j['premium_before'] == true,
      until = intOf(j['until']),
      packageName = namaVip(textOf(j['package_name'])),
      durationDays = intOf(j['duration_days']),
      fromId = textOf(j['from_id']),
      fromName = textOf(j['from_name']),
      createdAt = intOf(j['created_at']);
  final String id, source, packageName, fromId, fromName;
  final bool premiumBefore;
  final int until, durationDays, createdAt;
}

class PremiumInfo {
  PremiumInfo.fromJson(Json j)
    : price = intOf(j['price'], 12000),
      days = intOf(j['days'], 30),
      packages = objectsOf(j['packages']).map(PremiumPackage.fromJson).toList(),
      qris = textOf(j['qris']),
      active = j['active'] == true,
      until = intOf(j['until']),
      startedAt = intOf(j['started_at']),
      packageName = namaVip(textOf(j['package_name'])),
      pending = j['pending'] == true,
      pendingAt = intOf(j['pending_at']),
      pendingRequest = j['pending_request'] is Map
          ? PremiumPending.fromJson(objectOf(j['pending_request']))
          : null,
      lastRejected = j['last_rejected'] is Map
          ? PremiumRejected.fromJson(objectOf(j['last_rejected']))
          : null,
      history = objectsOf(j['history']).map(PremiumHistory.fromJson).toList(),
      events = objectsOf(j['events']).map(PremiumEvent.fromJson).toList(),
      midtransSiap = j['midtrans_siap'] == true,
      modeManual = textOf(j['payment_mode']) == 'manual',
      midtransPending = j['midtrans_pending'] is Map
          ? MidtransOrder.fromJson(objectOf(j['midtrans_pending']))
          : null {
    if (packages.isEmpty) packages = defaultPremiumPackages();
  }
  final int price, days, until, startedAt, pendingAt;
  final String qris, packageName;
  final bool active, pending, midtransSiap, modeManual;
  List<PremiumPackage> packages;
  final PremiumPending? pendingRequest;
  final PremiumRejected? lastRejected;
  final List<PremiumHistory> history;

  /// Peristiwa perolehan Premium terbaru dari server (terbaru dulu);
  /// kosong pada server lama yang belum mencatatnya.
  final List<PremiumEvent> events;
  final MidtransOrder? midtransPending;
}

/* ------------------------------------------------------- Remote config & update ---- */

class MaintenanceInfo {
  MaintenanceInfo.fromJson(Json? j)
    : enabled = j?['enabled'] == true,
      title = textOf(j?['title']).trim().isEmpty
          ? 'Kyora sedang dirawat'
          : textOf(j?['title']).trim(),
      message = textOf(j?['message']).trim().isEmpty
          ? 'Kami sedang membenahi beberapa bagian supaya lebih nyaman '
                'dipakai. Coba lagi sebentar lagi ya.'
          : textOf(j?['message']).trim(),
      untilMs = intOf(j?['until_ms']);
  final bool enabled;
  final String title;
  final String message;

  /// Epoch ms kapan perawatan berakhir. `0` = sampai dimatikan pemilik.
  final int untilMs;

  /// Cermin `MaintenanceState.blocksNow` Kotlin.
  bool blocksNow([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return enabled && (untilMs <= 0 || now < untilMs);
  }

  bool get active => blocksNow();

  int? remainingMs([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return untilMs > now ? untilMs - now : null;
  }
}

class BroadcastInfo {
  BroadcastInfo.fromJson(Json? j)
    : id = textOf(j?['id']),
      title = textOf(j?['title']),
      message = textOf(j?['message'], textOf(j?['body'])),
      imageUrl = textOf(j?['image_url'], textOf(j?['imageUrl'])),
      icon = textOf(j?['icon'], 'kyora'),
      link = textOf(j?['link']),
      linkLabel = textOf(j?['link_label'], textOf(j?['linkLabel'])),
      delaySeconds = intOf(j?['delay_seconds'], 2).clamp(0, 60),
      showOnce = j?['show_once'] != false,
      active = j?['active'] == true || j?['enabled'] == true;
  final String id, title, message, imageUrl, icon, link, linkLabel;
  final int delaySeconds;
  final bool showOnce;
  final bool active;

  /// Penanda popup yang sudah ditutup (cermin `fingerprint` Kotlin).
  String get fingerprint => id.isNotEmpty ? id : '$title|$message|$link';
  bool get hasContent => active && (title.isNotEmpty || message.isNotEmpty);
}

class AppUpdate {
  AppUpdate.fromJson(Json? j)
    : version = textOf(j?['version']),
      versionCode = intOf(j?['version_code'], intOf(j?['versionCode'])),
      url = textOf(j?['url']),
      notes = textOf(j?['notes']),
      mandatory = j?['mandatory'] == true,
      publishedAt = intOf(j?['published_at'], intOf(j?['publishedAt']));
  final String version, url, notes;
  final int versionCode, publishedAt;
  final bool mandatory;
  bool newerThan(int installed) => versionCode > installed && url.isNotEmpty;
}

/// Satu tautan sosial pemilik: judul bebas + alamat (`SocialLink` Kotlin).
class SocialLink {
  const SocialLink(this.title, this.url);
  final String title, url;

  /// Hanya tautan berjudul **dan** beralamat yang ditampilkan.
  bool get valid => title.trim().isNotEmpty && url.trim().isNotEmpty;
}

/// Tautan media sosial pemilik (`SocialLinks` Kotlin): daftar bebas
/// `{links:[{title,url}]}`; bentuk lama berkunci tetap tetap dibaca.
class SocialLinks {
  const SocialLinks([this.links = const []]);
  final List<SocialLink> links;

  List<SocialLink> get entries => links.where((l) => l.valid).toList();
  bool get isEmpty => entries.isEmpty;

  factory SocialLinks.fromJson(Json? j) {
    if (j == null) return const SocialLinks();
    if (j['links'] is List) {
      return SocialLinks([
        for (final e in objectsOf(j['links']))
          if (textOf(e['title'], textOf(e['name'])).isNotEmpty ||
              textOf(e['url'], textOf(e['link'])).isNotEmpty)
            SocialLink(
              textOf(e['title'], textOf(e['name'])),
              textOf(e['url'], textOf(e['link'])),
            ),
      ]);
    }
    const lama = [
      ('Instagram', 'instagram'),
      ('X', 'x'),
      ('Discord', 'discord'),
      ('Telegram', 'telegram'),
      ('YouTube', 'youtube'),
      ('TikTok', 'tiktok'),
      ('Website', 'website'),
    ];
    return SocialLinks([
      for (final (judul, kunci) in lama)
        if (textOf(j[kunci]).isNotEmpty) SocialLink(judul, textOf(j[kunci])),
    ]);
  }
}

/// Tautan donasi Saweria (kunci `donation`, cermin `DonationConfig` Kotlin).
/// Tidak pernah ditebak; kosong = tombol Donate tetap tampil, dialog
/// menjelaskan donasi belum dibuka dan tombol buka dinonaktifkan.
class DonationConfig {
  DonationConfig.fromJson(Json? j)
    : saweriaUrl = textOf(j?['saweria_url']).trim();
  final String saweriaUrl;
  bool get tersedia => saweriaUrl.isNotEmpty;
}

/// Komentar Developer yang disematkan di semua episode (cermin `DevComment`
/// Kotlin). Nilainya dititipkan pada objek `broadcast` (`dev_comment_*`);
/// server mengirimnya sebagai komentar nyata `pinned = true` teratas, jadi
/// tampilannya memakai kartu komentar biasa + penanda "Disematkan".
class DevComment {
  DevComment.fromJson(Json? j)
    : enabled = j?['dev_comment_enabled'] == true,
      text = textOf(j?['dev_comment_text']);
  final bool enabled;
  final String text;
  bool get tampil => enabled && text.trim().isNotEmpty;
}

class RemoteConfig {
  RemoteConfig.fromJson(Json j)
    : maintenance = MaintenanceInfo.fromJson(
        j['maintenance'] is Map ? objectOf(j['maintenance']) : null,
      ),
      broadcast = BroadcastInfo.fromJson(
        j['broadcast'] is Map ? objectOf(j['broadcast']) : null,
      ),
      social = SocialLinks.fromJson(
        j['social'] is Map ? objectOf(j['social']) : null,
      ),
      devComment = DevComment.fromJson(
        j['broadcast'] is Map ? objectOf(j['broadcast']) : null,
      ),
      donation = DonationConfig.fromJson(
        j['donation'] is Map ? objectOf(j['donation']) : null,
      ),
      avatarIcons = objectsOf(objectOf(j['avatar_icons'])['items'])
          .map((e) => textOf(e['url'], textOf(e['link'])))
          .where((e) => e.isNotEmpty)
          .toList(),
      chatFilterEnabled = objectOf(j['chat_filter'])['enabled'] != false,
      chatFilterExtra = _daftarKata(
        objectOf(j['chat_filter'])['extra_words'],
      ).ifEmptyDaftar(_daftarKata(objectOf(j['chat_filter'])['words'])),
      chatFilterDisabledBase = _daftarKata(
        objectOf(j['chat_filter'])['disabled_base'],
      ),
      chatFilterBase = _daftarKata(objectOf(j['chat_filter'])['base_words']),
      chatFilterBaseShort = _daftarKata(
        objectOf(j['chat_filter'])['base_words_short'],
      ),
      update = AppUpdate.fromJson(
        j['update'] is Map ? objectOf(j['update']) : null,
      );
  final MaintenanceInfo maintenance;
  final BroadcastInfo broadcast;
  final SocialLinks social;
  final DevComment devComment;
  final DonationConfig donation;
  final List<String> avatarIcons;
  final bool chatFilterEnabled;
  final List<String> chatFilterExtra;

  /// Kata bawaan yang dimatikan admin/Developer (`disabled_base`).
  final List<String> chatFilterDisabledBase;

  /// Daftar bawaan dari server (`base_words` + `base_words_short`).
  final List<String> chatFilterBase;
  final List<String> chatFilterBaseShort;
  final AppUpdate update;

  /// Kata yang benar-benar disaring di klien: tambahan selalu aktif,
  /// bawaan yang tidak dimatikan lewat `disabled_base` (semantik server:
  /// `disabled_base` tidak bisa mematikan `extra_words`).
  List<String> get chatFilterWords {
    final mati = chatFilterDisabledBase
        .map((w) => w.trim().toLowerCase())
        .toSet();
    final hasil = <String>[];
    final terlihat = <String>{};
    void tambah(String kata, {required bool bisaDimatikan}) {
      final kunci = kata.trim().toLowerCase();
      if (kunci.isEmpty ||
          (bisaDimatikan && mati.contains(kunci)) ||
          !terlihat.add(kunci)) {
        return;
      }
      hasil.add(kata);
    }

    for (final kata in chatFilterExtra) {
      tambah(kata, bisaDimatikan: false);
    }
    for (final kata in [...chatFilterBase, ...chatFilterBaseShort]) {
      tambah(kata, bisaDimatikan: true);
    }
    return hasil;
  }
}

List<String> _daftarKata(Object? v) => (v is List ? v : const [])
    .map((e) => textOf(e).trim())
    .where((e) => e.isNotEmpty)
    .toSet()
    .toList();

extension on List<String> {
  List<String> ifEmptyDaftar(List<String> lain) => isEmpty ? lain : this;
}

/* ------------------------------------------- Ban & mute (status + moderasi) ---- */

// Model daftar ban/admin/staff-request (BanEntry/AdminEntry/StaffRequest/
// AksiHasil) dihapus: tidak ada UI Kotlin yang memakainya (Panel Admin
// in-app sudah dicabut; jalur admin asli panel VPS). Lihat moderasi.dart.

class BanInfo {
  BanInfo.fromJson(Json? j)
    : banned = j?['banned'] == true,
      reason = textOf(j?['reason']),
      untilMs = intOf(j?['until_ms']),
      bannedBy = textOf(j?['banned_by']);
  final bool banned;
  final String reason;
  final int untilMs;
  final String bannedBy;
}

class MuteInfo {
  MuteInfo.fromJson(Json? j)
    : muted = j?['muted'] == true,
      reason = textOf(j?['reason']),
      untilMs = intOf(j?['until_ms']),
      mutedBy = textOf(j?['muted_by']);
  final bool muted;
  final String reason;
  final int untilMs;
  final String mutedBy;
  bool get aktif => muted && untilMs > DateTime.now().millisecondsSinceEpoch;

  /// Sisa mute terbaca manusia — port `MuteInfo.formatSisa` Kotlin.
  String formatSisa([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final sisa = muted && untilMs > now ? untilMs - now : 0;
    if (sisa <= 0) return '0 detik';
    final detik = (sisa + 999) ~/ 1000;
    if (detik < 60) return '$detik detik';
    final menitTotal = (detik + 59) ~/ 60;
    if (menitTotal < 60) return '$menitTotal menit';
    final jamTotal = menitTotal ~/ 60;
    final sisaMenit = menitTotal % 60;
    if (jamTotal < 24) {
      return sisaMenit > 0 ? '$jamTotal jam $sisaMenit menit' : '$jamTotal jam';
    }
    final hari = jamTotal ~/ 24;
    final sisaJam = jamTotal % 24;
    return sisaJam > 0 ? '$hari hari $sisaJam jam' : '$hari hari';
  }
}

/* ------------------------------------------------------------------ Kyroom ---- */

class KyroomMember {
  const KyroomMember({
    required this.id,
    required this.saya,
    required this.nama,
    this.avatarUrl = '',
    this.bingkai = '',
    this.bisu = true,
    this.dibisukan = false,
  });

  KyroomMember.fromJson(Json j)
    : id = textOf(j['id']),
      saya = j['saya'] == true,
      nama = textOf(j['nama'], 'Pengguna'),
      avatarUrl = textOf(j['avatar_url']),
      bingkai = textOf(j['avatar_frame']),
      bisu = j['bisu'] == true,
      dibisukan = j['dibisukan'] == true;
  final String id, nama, avatarUrl, bingkai;
  final bool saya, bisu, dibisukan;
}

class KyroomNobar {
  const KyroomNobar({
    required this.eps,
    required this.judul,
    required this.animeSlug,
    required this.posisi,
    required this.main,
    required this.speed,
    required this.rev,
  });

  KyroomNobar.fromJson(Json? j)
    : eps = textOf(j?['eps']),
      judul = textOf(j?['judul']),
      animeSlug = textOf(j?['anime_slug']),
      posisi = double.tryParse('${j?['posisi']}') ?? 0,
      main = j?['main'] == true,
      speed = (double.tryParse('${j?['speed']}') ?? 1).clamp(.5, 2),
      rev = intOf(j?['rev']);
  final String eps, judul, animeSlug;
  final double posisi, speed;
  final bool main;
  final int rev;

  KyroomNobar copyWith({
    String? eps,
    String? judul,
    String? animeSlug,
    double? posisi,
    bool? main,
    double? speed,
    int? rev,
  }) => KyroomNobar(
    eps: eps ?? this.eps,
    judul: judul ?? this.judul,
    animeSlug: animeSlug ?? this.animeSlug,
    posisi: posisi ?? this.posisi,
    main: main ?? this.main,
    speed: speed ?? this.speed,
    rev: rev ?? this.rev,
  );
}

class KyroomMessage {
  const KyroomMessage({
    required this.n,
    required this.dari,
    required this.saya,
    required this.nama,
    this.avatarUrl = '',
    this.bingkai = '',
    required this.teks,
    this.waktu = 0,
  });

  KyroomMessage.fromJson(Json j)
    : n = intOf(j['n']),
      dari = textOf(j['dari']),
      saya = j['saya'] == true,
      nama = textOf(j['nama'], 'Pengguna'),
      avatarUrl = textOf(j['avatar_url']),
      bingkai = textOf(j['avatar_frame']),
      teks = textOf(j['teks']),
      waktu = intOf(j['waktu']);
  final int n;
  final String dari, nama, avatarUrl, bingkai, teks;
  final bool saya;
  final int waktu;
}

class KyroomEmote {
  const KyroomEmote({
    required this.n,
    required this.dari,
    required this.ke,
    required this.kode,
    this.waktu = 0,
  });

  KyroomEmote.fromJson(Json j)
    : n = intOf(j['n']),
      dari = textOf(j['dari']),
      ke = textOf(j['ke']),
      kode = textOf(j['kode']),
      waktu = intOf(j['waktu']);
  final int n;
  final String dari, ke, kode;
  final int waktu;
}

class KyroomRoom {
  const KyroomRoom({
    required this.id,
    required this.nama,
    required this.host,
    required this.maks,
    required this.anggota,
    required this.nobar,
    required this.nobarRev,
    required this.pengendali,
    required this.emoteN,
    required this.chatN,
    required this.chat,
  });

  KyroomRoom.fromJson(Json j)
    : id = textOf(j['id']),
      nama = textOf(j['nama'], 'Kyroom'),
      host = textOf(j['host']),
      maks = intOf(j['maks'], 8),
      anggota = objectsOf(j['anggota']).map(KyroomMember.fromJson).toList(),
      nobar = j['nobar'] is Map
          ? KyroomNobar.fromJson(objectOf(j['nobar']))
          : null,
      nobarRev = intOf(j['nobar_rev']),
      pengendali = textOf(j['pengendali'], textOf(j['host'])),
      emoteN = intOf(j['emote_n']),
      chatN = intOf(j['chat_n']),
      chat = objectsOf(j['chat']).map(KyroomMessage.fromJson).toList();
  final String id, nama, host, pengendali;
  final int maks, nobarRev, emoteN, chatN;
  final List<KyroomMember> anggota;
  final KyroomNobar? nobar;
  final List<KyroomMessage> chat;
  bool get sayaHost => anggota.any((a) => a.saya && a.id == host);
  String? get sayaId => anggota.where((a) => a.saya).firstOrNull?.id;
  bool get sayaPengendali => sayaId != null && sayaId == pengendali;
  bool get dibisukan => anggota.any((a) => a.saya && a.dibisukan);

  KyroomRoom copyWith({
    String? nama,
    String? host,
    List<KyroomMember>? anggota,
    KyroomNobar? nobar,
    bool hapusNobar = false,
    int? nobarRev,
    String? pengendali,
    int? emoteN,
    int? chatN,
    List<KyroomMessage>? chat,
  }) => KyroomRoom(
    id: id,
    nama: nama ?? this.nama,
    host: host ?? this.host,
    maks: maks,
    anggota: anggota ?? this.anggota,
    nobar: hapusNobar ? null : (nobar ?? this.nobar),
    nobarRev: nobarRev ?? this.nobarRev,
    pengendali: pengendali ?? this.pengendali,
    emoteN: emoteN ?? this.emoteN,
    chatN: chatN ?? this.chatN,
    chat: chat ?? this.chat,
  );
}

class KyroomSuara {
  KyroomSuara.fromJson(Json j)
    : n = intOf(j['n']),
      nobarRev = intOf(j['nobar_rev']),
      nobar = j['nobar'] is Map
          ? KyroomNobar.fromJson(objectOf(j['nobar']))
          : null,
      adaNobarRev = j.containsKey('nobar_rev'),
      emoteN = intOf(j['emote_n']),
      chatN = intOf(j['chat_n']),
      chat = objectsOf(j['chat']).map(KyroomMessage.fromJson).toList(),
      emote = objectsOf(j['emote']).map(KyroomEmote.fromJson).toList(),
      suara = objectsOf(j['suara'])
          .map((x) => PotonganSuaraMasuk(textOf(x['dari']), textOf(x['data'])))
          .toList();
  final int n, nobarRev, emoteN, chatN;
  final KyroomNobar? nobar;
  final bool adaNobarRev;
  final List<KyroomMessage> chat;
  final List<KyroomEmote> emote;

  /// Potongan PCM base64 dari anggota lain (long-poll gabungan).
  final List<PotonganSuaraMasuk> suara;
}

/* ---------------------------------------------------------------- Reader komik ---- */

class ChapterPage {
  /// Chapter dari unduhan di perangkat: [images] berisi jalur berkas.
  const ChapterPage.lokal({
    required this.slug,
    required this.title,
    required this.images,
    required this.prev,
    required this.next,
    this.daftar = const [],
  }) : headers = const {},
       nomor = '',
       seriSlug = '',
       seriJudul = '',
       poster = '';

  ChapterPage.fromJson(Json j)
    : slug = textOf(j['slug'], textOf(objectOf(j['chapter'])['slug'])),
      title = textOf(j['title'], 'Chapter'),
      images = _gambarChapter(j['images']),
      prev = _slugNav(j, 'prev_chapter'),
      next = _slugNav(j, 'next_chapter'),
      headers = _headersChapter(j['image_headers']),
      nomor = textOf(objectOf(j['chapter'])['number']),
      seriSlug = textOf(objectOf(j['comic'])['slug']),
      seriJudul = textOf(objectOf(j['comic'])['title']),
      poster = normalisasiPoster(textOf(objectOf(j['comic'])['poster'])),
      daftar = objectsOf(
        j['all_chapters'],
      ).map(Episode.fromJson).where((e) => e.slug.isNotEmpty).toList();

  /// `image_headers` dari API yang utama; Referer komiku + UA hanya
  /// cadangan bila API tidak mengirimnya (tanpa itu CDN balas 403).
  static Map<String, String> _headersChapter(dynamic value) {
    final h = <String, String>{
      for (final e in objectOf(value).entries)
        if (textOf(e.value).isNotEmpty) e.key: textOf(e.value),
    };
    bool ada(String nama) =>
        h.keys.any((k) => k.toLowerCase() == nama.toLowerCase());
    if (!ada('Referer')) h['Referer'] = 'https://komiku.org/';
    if (!ada('User-Agent')) h['User-Agent'] = AppConfig.streamAgent;
    return h;
  }

  /// Halaman berurutan menurut nomor `page` bila API menyertakannya
  /// (port `parseChapter` Kotlin); tanpa nomor, urutan API dipertahankan.
  static List<String> _gambarChapter(dynamic value) {
    final mentah = value is List ? value : const [];
    final berpasangan =
        <(int, int, String)>[
          for (var i = 0; i < mentah.length; i++)
            (
              mentah[i] is Map
                  ? (int.tryParse('${mentah[i]['page']}') ?? i)
                  : i,
              i,
              textOf(
                mentah[i] is Map
                    ? (mentah[i]['url'] ?? mentah[i]['src'])
                    : mentah[i],
              ),
            ),
        ]..sort((a, b) {
          final c = a.$1.compareTo(b.$1);
          return c != 0 ? c : a.$2.compareTo(b.$2);
        });
    return [
      for (final e in berpasangan)
        if (normalisasiPoster(e.$3).startsWith('http')) normalisasiPoster(e.$3),
    ];
  }

  /// `prev_chapter`/`next_chapter` bisa slug polos atau objek `{slug}`.
  static String _slugNav(Json j, String kunci) {
    final v = objectOf(j['navigation'])[kunci];
    final s = v is Map ? textOf(v['slug']) : textOf(v);
    return s == 'null' ? '' : s;
  }

  final String slug, title, prev, next;
  final List<String> images;

  /// Wajib dikirim saat memuat gambar, kalau tidak CDN membalas 403.
  final Map<String, String> headers;

  /// Nomor chapter + identitas seri dari payload chapter (port
  /// `ChapterKomik` Kotlin) — dipakai manifes unduhan offline.
  final String nomor, seriSlug, seriJudul, poster;

  /// Seluruh chapter seri (`all_chapters`) untuk daftar offline.
  final List<Episode> daftar;
}
