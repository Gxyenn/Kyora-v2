import 'extra_models.dart';

/// Aturan popup Unlock Premium (owner):
/// - **Beli** Premium → popup tampil.
/// - **Gift** Premium dari teman → popup tampil hanya bila penerima
///   **belum** Premium sebelum gift masuk.
/// - Gift saat penerima **sudah** Premium → tidak tampil.
/// - **Claim** Premium (klaim giveaway) → tidak tampil.
///
/// Desain popupnya meniru `PopupPremiumTerbuka` Kotlin (segel gembok
/// terbuka); di Kotlin popup itu hanya untuk pembelian yang disetujui,
/// aturan gift di atas adalah perluasan owner untuk Flutter.
///
/// Sumber deteksi utama: catatan server `premium_events` (dikirim
/// `GET /premium` sebagai `events`) — tiap perolehan dicatat beserta
/// status Premium SEBELUM peristiwa itu, jadi keputusannya benar
/// lintas perangkat: claim di perangkat lain tidak memunculkan popup
/// di sini, gift saat belum Premium memunculkan, gift saat sudah
/// Premium tidak, beli memunculkan.
///
/// Bila server belum mengirim `events` (backend lama), jalur lama
/// dipakai sebagai cadangan:
/// - Beli: riwayat `approved` di `/premium` (persis `PremiumRayakan`
///   Kotlin, jendela [jendelaPopupPremiumMs]).
/// - Gift pribadi: push `jenis=gift` (`event_id=gift:<id>`), atau
///   transisi status nonaktif → aktif dengan `started_at` segar.
/// - Claim di perangkat ini ditandai eksplisit oleh pemanggil supaya
///   transisinya tidak disalahartikan sebagai gift.
enum SumberPerolehanPremium { beli, gift, claim }

/// Keputusan dasar empat aturan owner, tanpa melihat dedup/jendela.
bool bolehTampilPopupPremium(
  SumberPerolehanPremium sumber, {
  required bool premiumSebelum,
}) => switch (sumber) {
  SumberPerolehanPremium.beli => true,
  SumberPerolehanPremium.gift => !premiumSebelum,
  SumberPerolehanPremium.claim => false,
};

/// Jendela perayaan sama dengan Kotlin (`JENDELA_MS`): peristiwa yang
/// lebih lama dari ini tidak dirayakan supaya pengguna lama tidak
/// dikejutkan popup untuk perolehan yang sudah lewat.
const int jendelaPopupPremiumMs = 3 * 24 * 60 * 60 * 1000;

/// Status Premium terakhir yang diketahui perangkat ini untuk satu akun.
/// Dipakai membedakan gift-belum-Premium dari gift-sudah-Premium:
/// [until] yang sudah lewat berarti saat gift masuk penerima sedang
/// tidak Premium, walau catatan ini dibuat saat ia masih Premium.
class StatusPremiumTerakhir {
  const StatusPremiumTerakhir({required this.until, required this.pada});

  factory StatusPremiumTerakhir.fromJson(Map<String, dynamic> j) =>
      StatusPremiumTerakhir(
        until: (j['until'] as num?)?.toInt() ?? 0,
        pada: (j['pada'] as num?)?.toInt() ?? 0,
      );

  /// Akhir masa Premium (ms epoch); 0 = tidak/belum Premium.
  final int until;

  /// Kapan status ini dicatat (ms epoch).
  final int pada;

  bool aktifPada(int sekarang) => until > sekarang;

  Map<String, dynamic> toJson() => {'until': until, 'pada': pada};
}

/// Isi popup yang siap ditampilkan.
class PopupPremiumData {
  const PopupPremiumData({
    required this.kunci,
    required this.sumber,
    required this.berlakuSampai,
    this.labelChip = '',
    this.bonusKyrstal = 0,
  });

  /// Kunci dedup persisten; satu transaksi/peristiwa hanya sekali popup.
  final String kunci;
  final SumberPerolehanPremium sumber;

  /// Akhir masa Premium (ms epoch); 0 bila tidak diketahui.
  final int berlakuSampai;

  /// Chip ringkasan, mis. `Paket 1 Bulan` / `Gift dari Budi`.
  final String labelChip;

  /// Bonus Kyrstal pembelian; gift tidak mendapat bonus (0 = sembunyi).
  final int bonusKyrstal;
}

/// Hasil keputusan satu pemeriksaan.
class HasilPutusanPopupPremium {
  const HasilPutusanPopupPremium({this.popup, this.tandai = const {}});

  /// Popup yang harus ditampilkan, `null` bila tidak ada.
  final PopupPremiumData? popup;

  /// Kunci yang harus dicatat persisten sebagai sudah diproses,
  /// termasuk peristiwa yang sengaja tidak dirayakan (gift saat sudah
  /// Premium, transisi karena claim) supaya tidak dinilai ulang.
  final Set<String> tandai;
}

/// Bonus Kyrstal membeli Premium menurut lama paket (hari);
/// cermin `bonusKyrstalPaket` Kotlin / tabel server.
int bonusKyrstalPaket(int hari) => switch (hari) {
  >= 10800 => 600000,
  >= 7200 => 400000,
  >= 3600 => 200000,
  >= 1800 => 100000,
  >= 360 => 20000,
  >= 180 => 10000,
  >= 120 => 6500,
  >= 60 => 3500,
  >= 30 => 1000,
  >= 7 => 500,
  _ => 0,
};

/// Putuskan popup dari satu hasil `GET /premium`.
///
/// [baseline] status terakhir yang dicatat perangkat (`null` = belum
/// pernah memeriksa; transisi gift tidak bisa dibuktikan, jadi hanya
/// pembelian yang bisa memicu popup pada pemeriksaan pertama).
/// [premiumSebelum] dipakai bila [baseline] kosong tetapi status
/// sebelum peristiwa diketahui dari profil di memori (push gift masuk
/// saat aplikasi terbuka, profil belum disegarkan).
/// [sudah] kunci dedup yang sudah tercatat persisten.
/// [giftEventId] `gift:<id>` dari push gift pribadi yang baru masuk/
/// tersimpan, [giftPada] waktu push itu dicatat (0 = sekarang),
/// [dariNama] nama pemberi bila diketahui.
/// [klaimBaru] ada klaim giveaway yang baru saja berhasil di perangkat
/// ini: transisi nonaktif → aktif yang menyertainya adalah claim,
/// bukan gift, jadi tidak dirayakan.
HasilPutusanPopupPremium putuskanPopupPremium({
  required PremiumInfo info,
  required StatusPremiumTerakhir? baseline,
  required Set<String> sudah,
  required int sekarang,
  bool? premiumSebelum,
  String giftEventId = '',
  int giftPada = 0,
  String dariNama = '',
  bool klaimBaru = false,
}) {
  final tandai = <String>{};
  final sebelum = baseline?.aktifPada(sekarang) ?? premiumSebelum;

  // --- Jalur utama: peristiwa yang dicatat server. ---
  // Id peristiwa server sama dengan kunci dedup lama (`beli:<id>`,
  // `gift:<id>`), jadi popup yang sudah tampil lewat jalur lama tidak
  // berulang, dan sebaliknya.
  final events = info.events.where((e) => e.id.isNotEmpty).toList();
  if (events.isNotEmpty) {
    // Semua peristiwa yang terlihat dicatat sekaligus: yang tidak
    // dirayakan (claim/refund, gift saat sudah Premium, peristiwa
    // lama) tidak dinilai ulang, dan dua perolehan berurutan hanya
    // memunculkan satu popup (perolehan layak paling awal).
    tandai.addAll(events.map((e) => e.id));
    if (giftEventId.isNotEmpty) tandai.add(giftEventId);
    final urut = [...events]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    for (final e in urut) {
      if (sudah.contains(e.id)) continue;
      if (e.createdAt <= 0 || sekarang - e.createdAt > jendelaPopupPremiumMs) {
        continue;
      }
      final sumber = switch (e.source) {
        'beli' => SumberPerolehanPremium.beli,
        'gift' || 'panel' => SumberPerolehanPremium.gift,
        _ =>
          SumberPerolehanPremium.claim, // claim/refund/asing: tidak dirayakan
      };
      if (!bolehTampilPopupPremium(sumber, premiumSebelum: e.premiumBefore)) {
        continue;
      }
      // Gift yang masa Premium-nya sudah habis lagi tidak dirayakan
      // terlambat; pembelian tetap (persis jalur lama).
      if (sumber == SumberPerolehanPremium.gift && !info.active) continue;
      PremiumPackage? paket;
      for (final p in info.packages) {
        if (p.name == e.packageName) paket = p;
      }
      return HasilPutusanPopupPremium(
        popup: PopupPremiumData(
          kunci: e.id,
          sumber: sumber,
          berlakuSampai: info.until > 0 ? info.until : e.until,
          labelChip: switch (sumber) {
            SumberPerolehanPremium.beli =>
              e.packageName.isEmpty ? '' : 'Paket ${e.packageName}',
            SumberPerolehanPremium.gift =>
              e.source == 'panel'
                  ? 'Premium dari Kyora'
                  : (e.fromName.trim().isEmpty
                        ? (dariNama.trim().isEmpty
                              ? ''
                              : 'Gift dari ${dariNama.trim()}')
                        : 'Gift dari ${e.fromName.trim()}'),
            SumberPerolehanPremium.claim => '',
          },
          bonusKyrstal: sumber == SumberPerolehanPremium.beli
              ? (paket == null
                    ? bonusKyrstalPaket(e.durationDays)
                    : (paket.bonusKyrstal >= 0
                          ? paket.bonusKyrstal
                          : bonusKyrstalPaket(paket.durationDays)))
              : 0,
        ),
        tandai: tandai,
      );
    }
    return HasilPutusanPopupPremium(tandai: tandai);
  }

  // --- Beli: transaksi approved terbaru yang belum dirayakan. ---
  final disetujui = info.history.where((h) => h.status == 'approved');
  PremiumHistory? baru;
  for (final h in disetujui) {
    if (h.id.isEmpty || sudah.contains('beli:${h.id}')) continue;
    if (h.decidedAt <= 0) continue;
    if (sekarang - h.decidedAt > jendelaPopupPremiumMs) continue;
    if (baru == null || h.decidedAt > baru.decidedAt) baru = h;
  }
  if (baru != null &&
      bolehTampilPopupPremium(
        SumberPerolehanPremium.beli,
        premiumSebelum: sebelum ?? false,
      )) {
    // Semua yang disetujui dicatat sekaligus (Kotlin): dua transaksi
    // berurutan hanya memunculkan satu popup, dan tidak berulang.
    tandai.addAll([
      for (final h in disetujui)
        if (h.id.isNotEmpty) 'beli:${h.id}',
    ]);
    if (giftEventId.isNotEmpty) tandai.add(giftEventId);
    PremiumPackage? paket;
    for (final p in info.packages) {
      if (p.name == baru.packageName) paket = p;
    }
    final bonus = paket == null
        ? bonusKyrstalPaket(baru.durationDays)
        : (paket.bonusKyrstal >= 0
              ? paket.bonusKyrstal
              : bonusKyrstalPaket(paket.durationDays));
    return HasilPutusanPopupPremium(
      popup: PopupPremiumData(
        kunci: 'beli:${baru.id}',
        sumber: SumberPerolehanPremium.beli,
        berlakuSampai: info.until,
        labelChip: 'Paket ${baru.packageName}',
        bonusKyrstal: bonus,
      ),
      tandai: tandai,
    );
  }

  // --- Gift pribadi: peristiwa push eksplisit atau transisi status. ---
  final eksplisit =
      giftEventId.startsWith('gift:') && !sudah.contains(giftEventId);
  if (eksplisit) tandai.add(giftEventId);
  // Transisi hanya dipercaya bila periode Premium ini benar-benar baru
  // dimulai setelah catatan terakhir: `started_at` server diset ulang
  // saat Premium ditambah ke akun yang sedang tidak Premium. Tanpa
  // ini, baseline basi (mis. beli di perangkat lain berbulan lalu)
  // akan disalahartikan sebagai gift baru.
  final transisi =
      baseline != null &&
      sebelum == false &&
      info.active &&
      info.startedAt > 0 &&
      info.startedAt >= baseline.pada - 5 * 60 * 1000 &&
      sekarang - info.startedAt <= jendelaPopupPremiumMs;
  final kunciTransisi = 'gift-transisi:${info.until}';
  if (transisi && (klaimBaru || sudah.contains(kunciTransisi))) {
    // Claim di perangkat ini (atau transisi yang sudah diproses):
    // catat supaya tidak dinilai ulang sebagai gift berikutnya.
    tandai.add(kunciTransisi);
  }
  final giftSegar =
      giftPada <= 0 || sekarang - giftPada <= jendelaPopupPremiumMs;
  final adaGift = (eksplisit && giftSegar) || (transisi && !klaimBaru);
  if (adaGift &&
      info.active &&
      sebelum != null &&
      bolehTampilPopupPremium(
        SumberPerolehanPremium.gift,
        premiumSebelum: sebelum,
      )) {
    final kunci = eksplisit && giftSegar ? giftEventId : kunciTransisi;
    if (!sudah.contains(kunci)) {
      tandai.add(kunci);
      if (transisi) tandai.add(kunciTransisi);
      return HasilPutusanPopupPremium(
        popup: PopupPremiumData(
          kunci: kunci,
          sumber: SumberPerolehanPremium.gift,
          berlakuSampai: info.until,
          labelChip: dariNama.trim().isEmpty
              ? ''
              : 'Gift dari ${dariNama.trim()}',
        ),
        tandai: tandai,
      );
    }
  }
  return HasilPutusanPopupPremium(tandai: tandai);
}
