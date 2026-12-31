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
    this.nama = 'Kyora AI',
    required this.model,
    required this.developer,
    required this.kuota,
  });

  factory StatusAi.fromJson(Json j) => StatusAi(
    aktif: j['aktif'] == true,
    siap: j['siap'] == true,
    nama: textOf(j['nama'], 'Kyora AI'),
    // Server hanya mengirim nama model ke Developer.
    model: textOf(j['model']),
    developer: j['developer'] == true,
    kuota: KuotaAi.fromJson(objectOf(j['kuota'])),
  );

  final bool aktif;
  final bool siap;

  /// Nama AI yang diatur Developer (tampil untuk semua user).
  final String nama;

  /// Nama model teknis; kosong untuk user biasa dan admin.
  final String model;
  final bool developer;
  final KuotaAi kuota;

  StatusAi copyWith({bool? aktif, bool? siap, KuotaAi? kuota}) => StatusAi(
    aktif: aktif ?? this.aktif,
    siap: siap ?? this.siap,
    nama: nama,
    model: model,
    developer: developer,
    kuota: kuota ?? this.kuota,
  );

  /// AI bisa diajak chat sekarang (nyala, API key Gemini terisi, kuota ada).
  bool get bisaChat => aktif && siap && !kuota.habis;

  /// Alasan chat belum bisa dipakai, untuk ditampilkan apa adanya.
  /// Kosong bila [bisaChat].
  String get alasanBelumBisa {
    if (!aktif) return 'AI sedang dimatikan oleh developer.';
    if (!siap) {
      return 'Chat AI belum disiapkan: '
          'API key Gemini belum diisi di server.';
    }
    if (kuota.habis) {
      return 'Kuota chat AI kamu sudah habis. '
          'Pengguna VIP dapat jatah lebih besar.';
    }
    return '';
  }
}

/// Satu hasil katalog dari balasan AI (search/jadwal/rekomendasi),
/// ditampilkan sebagai kartu ketuk-untuk-detail di bawah gelembung.
class HasilKatalogAi {
  const HasilKatalogAi({
    required this.jenis,
    required this.slug,
    required this.judul,
    this.poster = '',
    this.episode = '',
    this.status = '',
    this.rating = '',
  });

  factory HasilKatalogAi.fromJson(Json j) => HasilKatalogAi(
    jenis: textOf(j['jenis'], 'anime'),
    slug: textOf(j['slug']),
    judul: textOf(j['judul']),
    poster: textOf(j['poster']),
    episode: textOf(j['episode']),
    status: textOf(j['status']),
    rating: textOf(j['rating']),
  );

  final String jenis;
  final String slug;
  final String judul;
  final String poster;
  final String episode;
  final String status;
  final String rating;

  /// Slug dengan awalan mode katalog (sama seperti penanda CatalogApi),
  /// supaya DetailScreen membuka katalog yang benar.
  String get slugPenuh {
    const awalan = {
      'donghua': 'dh--',
      'manga': 'mg--',
      'manhwa': 'mw--',
      'manhua': 'mh--',
    };
    final p = awalan[jenis] ?? '';
    if (p.isEmpty || slug.startsWith(p)) return slug;
    return '$p$slug';
  }

  String get labelJenis => switch (jenis) {
    'donghua' => 'Donghua',
    'manga' => 'Manga',
    'manhwa' => 'Manhwa',
    'manhua' => 'Manhua',
    _ => 'Anime',
  };

  String get ringkas => [
    labelJenis,
    if (episode.isNotEmpty) episode,
    if (status.isNotEmpty) status,
    if (rating.isNotEmpty) '★ $rating',
  ].join(' · ');
}

/// Satu langkah proses yang dilakukan server (cari/jadwal/detail/
/// kelola/berpikir), dianimasikan aplikasi sebelum jawaban diketik.
class LangkahAi {
  const LangkahAi({required this.jenis, required this.label});

  factory LangkahAi.fromJson(Json j) => LangkahAi(
    jenis: textOf(j['jenis'], 'berpikir'),
    label: textOf(j['label'], 'Berpikir…'),
  );

  final String jenis;
  final String label;
}

/// Tebakan langkah dari teks user, ditampilkan selagi menunggu server.
/// Langkah resmi dari respons server menggantikannya sesudah tiba.
List<LangkahAi> langkahTebakanAi(String teks, {bool developer = false}) {
  final t = teks.toLowerCase();
  if (developer &&
      RegExp(
        r'\b(status server|restart|perbarui backend|backup|'
        r'nyalakan ai|matikan ai|pemakaian ai|kuota|persona|nama ai|'
        r'keamanan ai|penolakan|blokir kata|cari user|beri vip|'
        r'cabut vip|mute|unmute|ban|unban|bantuan kelola)\b',
      ).hasMatch(t)) {
    return const [
      LangkahAi(jenis: 'kelola', label: 'Menjalankan perintah kelola…'),
    ];
  }
  if (RegExp(r'\b(jadwal|rilis|tayang)\b').hasMatch(t) &&
      RegExp(
        r'\b(hari ini|besok|senin|selasa|rabu|kamis|jumat|sabtu|minggu)\b',
      ).hasMatch(t)) {
    return const [
      LangkahAi(jenis: 'jadwal', label: 'Mengecek jadwal…'),
      LangkahAi(jenis: 'berpikir', label: 'Berpikir…'),
    ];
  }
  if (RegExp(
    r'\b(rekomendasi|rekomendasikan|populer|trending)\b',
  ).hasMatch(t)) {
    return const [
      LangkahAi(jenis: 'rekomendasi', label: 'Mencari rekomendasi…'),
      LangkahAi(jenis: 'berpikir', label: 'Berpikir…'),
    ];
  }
  if (RegExp(
    r'\b(cari|carikan|detail|sinopsis|tentang|info|episode|chapter)\b',
  ).hasMatch(t)) {
    return const [
      LangkahAi(jenis: 'cari', label: 'Mencari anime…'),
      LangkahAi(jenis: 'detail', label: 'Membuka detail…'),
      LangkahAi(jenis: 'berpikir', label: 'Berpikir…'),
    ];
  }
  return const [LangkahAi(jenis: 'berpikir', label: 'Berpikir…')];
}

class PesanAi {
  const PesanAi({
    required this.role,
    required this.content,
    this.hasil = const [],
    this.langkah = const [],
  });

  const PesanAi.user(this.content)
    : role = 'user',
      hasil = const [],
      langkah = const [];
  const PesanAi.assistant(
    this.content, {
    this.hasil = const [],
    this.langkah = const [],
  }) : role = 'assistant';

  final String role;
  final String content;

  /// Hasil katalog yang menyertai balasan AI (tidak ikut dikirim ulang).
  final List<HasilKatalogAi> hasil;

  /// Langkah proses server untuk balasan ini (animasi selesai).
  final List<LangkahAi> langkah;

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
  const BalasanAi({
    required this.balasan,
    required this.kuota,
    this.hasil = const [],
    this.langkah = const [],
  });

  factory BalasanAi.fromJson(Json j) => BalasanAi(
    balasan: textOf(j['balasan']),
    kuota: KuotaAi.fromJson(objectOf(j['kuota'])),
    hasil: [
      if (j['hasil'] is List)
        for (final h in j['hasil'] as List)
          if (h is Map && textOf(objectOf(h)['slug']).isNotEmpty)
            HasilKatalogAi.fromJson(objectOf(h)),
    ],
    langkah: [
      if (j['langkah'] is List)
        for (final l in j['langkah'] as List)
          if (l is Map) LangkahAi.fromJson(objectOf(l)),
    ],
  );

  final String balasan;
  final KuotaAi kuota;
  final List<HasilKatalogAi> hasil;
  final List<LangkahAi> langkah;
}

/// Isi panel kelola AI (developer saja).
class KelolaAi {
  const KelolaAi({
    required this.aktif,
    required this.kuotaUser,
    required this.kuotaVip,
    required this.persona,
    this.nama = 'Kyora AI',
    this.keamanan = 'ketat',
    this.penolakan = 'santai',
    this.kataBlokir = const [],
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
    nama: textOf(j['nama'], 'Kyora AI'),
    keamanan: textOf(j['keamanan'], 'ketat'),
    penolakan: textOf(j['penolakan'], 'santai'),
    kataBlokir: [
      if (j['kata_blokir'] is List)
        for (final k in j['kata_blokir'] as List) k.toString(),
    ],
    model: textOf(j['model']),
    siap: j['siap'] == true,
    pemakaianHariIni: intOf(j['pemakaian_hari_ini']),
    pemakaian7Hari: intOf(j['pemakaian_7hari']),
  );

  final bool aktif;
  final int kuotaUser;
  final int kuotaVip;
  final String persona;
  final String nama;

  /// `ketat` atau `santai` (inti berbahaya selalu ditolak).
  final String keamanan;

  /// `santai` (lucu) atau `tegas`.
  final String penolakan;
  final List<String> kataBlokir;
  final String model;
  final bool siap;
  final int pemakaianHariIni;
  final int pemakaian7Hari;

  KelolaAi copyWith({bool? aktif}) => KelolaAi(
    aktif: aktif ?? this.aktif,
    kuotaUser: kuotaUser,
    kuotaVip: kuotaVip,
    persona: persona,
    nama: nama,
    keamanan: keamanan,
    penolakan: penolakan,
    kataBlokir: kataBlokir,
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

  /// Kirim riwayat sesi ini dan terima balasan AI (Gemini API lewat
  /// server; API key tidak pernah ada di aplikasi).
  /// Error 503 (AI mati/key belum diisi) dan 429 (kuota habis/terlalu
  /// cepat) membawa pesan ramah dari server sebagai AppFailure.
  Future<BalasanAi> aiChat(List<PesanAi> pesan) async => BalasanAi.fromJson(
    objectOf(
      (await call(
        'POST',
        '/ai/chat',
        body: {
          'pesan': [for (final p in riwayatUntukKirim(pesan)) p.toJson()],
        },
        timeout: const Duration(seconds: 90),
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
    String? nama,
    String? keamanan,
    String? penolakan,
    List<String>? kataBlokir,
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
          'nama': ?nama,
          'keamanan': ?keamanan,
          'penolakan': ?penolakan,
          'kata_blokir': ?kataBlokir,
        },
      ))['data'],
    ),
  );

  /// Riwayat Chat AI tersimpan milik sendiri (3 hari, lalu terhapus).
  Future<List<PesanAi>> aiRiwayat() async {
    final data = objectOf((await call('GET', '/ai/riwayat'))['data']);
    return [
      if (data['pesan'] is List)
        for (final m in data['pesan'] as List)
          if (m is Map)
            PesanAi(
              role: textOf(objectOf(m)['role'], 'user'),
              content: objectOf(m)['content']?.toString() ?? '',
              hasil: [
                if (objectOf(m)['hasil'] is List)
                  for (final h in objectOf(m)['hasil'] as List)
                    if (h is Map &&
                        textOf(objectOf(h)['slug']).isNotEmpty)
                      HasilKatalogAi.fromJson(objectOf(h)),
              ],
            ),
    ];
  }

  Future<void> aiHapusRiwayat() async {
    await call('DELETE', '/ai/riwayat');
  }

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
