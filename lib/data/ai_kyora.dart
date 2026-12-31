import 'cloud_api.dart';
import 'models.dart';

/// Kontrak backend Chat AI (`/ai/...`): status + kuota, chat, panel
/// kelola khusus developer, dan aksi server tetap yang diantrekan.
/// Batas/sisa kuota `null` berarti tanpa batas (developer).

int? _intAtauNull(dynamic v) {
  if (v is bool || v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse('$v'.trim());
}

class KuotaAi {
  const KuotaAi({this.batas, this.terpakai = 0, this.sisa});

  factory KuotaAi.fromJson(Json j) => KuotaAi(
    batas: _intAtauNull(j['batas']),
    terpakai: intOf(j['terpakai']),
    sisa: _intAtauNull(j['sisa']),
  );

  final int? batas;
  final int terpakai;
  final int? sisa;

  bool get tanpaBatas => batas == null;
  bool get habis => sisa != null && sisa! <= 0;

  String get label {
    if (tanpaBatas) return 'Tanpa batas';
    final s = sisa ?? (batas! - terpakai).clamp(0, batas!);
    return 'Sisa $s dari $batas';
  }
}

class StatusAi {
  const StatusAi({
    required this.aktif,
    required this.siap,
    required this.model,
    required this.developer,
    required this.kuota,
  });

  factory StatusAi.fromJson(Json j) => StatusAi(
    aktif: j['aktif'] == true,
    siap: j['siap'] == true,
    model: textOf(j['model']),
    developer: j['developer'] == true,
    kuota: KuotaAi.fromJson(objectOf(j['kuota'])),
  );

  final bool aktif;
  final bool siap;
  final String model;
  final bool developer;
  final KuotaAi kuota;

  StatusAi copyWith({bool? aktif, bool? siap, KuotaAi? kuota}) => StatusAi(
    aktif: aktif ?? this.aktif,
    siap: siap ?? this.siap,
    model: model,
    developer: developer,
    kuota: kuota ?? this.kuota,
  );

  /// AI bisa diajak chat sekarang (nyala, model terpasang, kuota ada).
  bool get bisaChat => aktif && siap && !kuota.habis;

  /// Alasan chat belum bisa dipakai, untuk ditampilkan apa adanya.
  /// Kosong bila [bisaChat].
  String get alasanBelumBisa {
    if (!aktif) return 'AI sedang dimatikan oleh developer.';
    if (!siap) return 'AI belum siap di server. Coba lagi nanti.';
    if (kuota.habis) {
      return 'Kuota chat AI kamu sudah habis. '
          'Pengguna VIP dapat jatah lebih besar.';
    }
    return '';
  }
}

class PesanAi {
  const PesanAi({required this.role, required this.content});

  const PesanAi.user(this.content) : role = 'user';
  const PesanAi.assistant(this.content) : role = 'assistant';

  final String role;
  final String content;

  bool get dariUser => role == 'user';

  Json toJson() => {'role': role, 'content': content};
}

/// Riwayat yang dikirim ke server: pesan kosong dibuang, hanya
/// [maks] pesan terakhir yang ikut supaya konteks tetap ringan.
List<PesanAi> riwayatUntukKirim(List<PesanAi> pesan, {int maks = 12}) {
  final isi = [
    for (final p in pesan)
      if (p.content.trim().isNotEmpty) p,
  ];
  return isi.length <= maks ? isi : isi.sublist(isi.length - maks);
}

class BalasanAi {
  const BalasanAi({required this.balasan, required this.kuota});

  factory BalasanAi.fromJson(Json j) => BalasanAi(
    balasan: textOf(j['balasan']),
    kuota: KuotaAi.fromJson(objectOf(j['kuota'])),
  );

  final String balasan;
  final KuotaAi kuota;
}

/// Isi panel kelola AI (developer saja).
class KelolaAi {
  const KelolaAi({
    required this.aktif,
    required this.kuotaUser,
    required this.kuotaVip,
    required this.persona,
    required this.model,
    required this.siap,
    required this.pemakaianHariIni,
    required this.pemakaian7Hari,
  });

  factory KelolaAi.fromJson(Json j) => KelolaAi(
    aktif: j['aktif'] == true,
    kuotaUser: intOf(j['kuota_user']),
    kuotaVip: intOf(j['kuota_vip']),
    // Persona bisa berisi spasi/baris baru yang berarti; jangan di-trim
    // seperti textOf, cukup pastikan berupa teks.
    persona: j['persona']?.toString() ?? '',
    model: textOf(j['model']),
    siap: j['siap'] == true,
    pemakaianHariIni: intOf(j['pemakaian_hari_ini']),
    pemakaian7Hari: intOf(j['pemakaian_7hari']),
  );

  final bool aktif;
  final int kuotaUser;
  final int kuotaVip;
  final String persona;
  final String model;
  final bool siap;
  final int pemakaianHariIni;
  final int pemakaian7Hari;

  KelolaAi copyWith({bool? aktif}) => KelolaAi(
    aktif: aktif ?? this.aktif,
    kuotaUser: kuotaUser,
    kuotaVip: kuotaVip,
    persona: persona,
    model: model,
    siap: siap,
    pemakaianHariIni: pemakaianHariIni,
    pemakaian7Hari: pemakaian7Hari,
  );
}

/// Satu aksi server tetap yang diantrekan lewat `POST /ai/aksi`.
class AksiAi {
  const AksiAi({
    required this.id,
    required this.aksi,
    required this.status,
    this.hasil = '',
  });

  factory AksiAi.fromJson(Json j) => AksiAi(
    id: textOf(j['id']),
    aksi: textOf(j['aksi']),
    status: textOf(j['status'], 'antre'),
    hasil: j['hasil']?.toString() ?? '',
  );

  final String id;
  final String aksi;

  /// `antre`, `jalan`, `selesai`, atau `gagal`.
  final String status;
  final String hasil;

  bool get tuntas => status == 'selesai' || status == 'gagal';
  bool get gagal => status == 'gagal';
}

extension AiApi on CloudApi {
  Future<StatusAi> aiStatus() async =>
      StatusAi.fromJson(objectOf((await call('GET', '/ai/status'))['data']));

  /// Kirim riwayat sesi ini dan terima balasan AI. Model lokal di
  /// server bisa lambat, jadi batas waktunya lebih longgar dari biasa.
  /// Error 503 (AI mati/belum dipasang) dan 429 (kuota habis/terlalu
  /// cepat) membawa pesan ramah dari server sebagai AppFailure.
  Future<BalasanAi> aiChat(List<PesanAi> pesan) async => BalasanAi.fromJson(
    objectOf(
      (await call(
        'POST',
        '/ai/chat',
        body: {
          'pesan': [for (final p in riwayatUntukKirim(pesan)) p.toJson()],
        },
        timeout: const Duration(seconds: 120),
      ))['data'],
    ),
  );

  Future<KelolaAi> aiKelola() async =>
      KelolaAi.fromJson(objectOf((await call('GET', '/ai/kelola'))['data']));

  Future<KelolaAi> aiSimpanKelola({
    bool? aktif,
    int? kuotaUser,
    int? kuotaVip,
    String? persona,
  }) async => KelolaAi.fromJson(
    objectOf(
      (await call(
        'POST',
        '/ai/kelola',
        body: {
          'aktif': ?aktif,
          'kuota_user': ?kuotaUser,
          'kuota_vip': ?kuotaVip,
          'persona': ?persona,
        },
      ))['data'],
    ),
  );

  /// Antrekan satu aksi tetap: `status`, `restart-backend`,
  /// `restart-full`, `perbarui`, `backup-pintar`, atau `backup-full`.
  /// Tidak ada perintah bebas dari aplikasi.
  Future<AksiAi> aiAksi(String aksi) async => AksiAi.fromJson(
    objectOf(
      (await call('POST', '/ai/aksi', body: {'aksi': aksi}))['data'],
    ),
  );

  Future<AksiAi> aiAksiStatus(String id) async => AksiAi.fromJson(
    objectOf(
      (await call('GET', '/ai/aksi/${Uri.encodeComponent(id)}'))['data'],
    ),
  );
}
