import 'cloud_api.dart';
import 'models.dart';

/// Kontrak backend Ky (`/ai/...`): status + kuota, chat, dan
/// riwayat. Pengaturan/aksi kelola Developer tidak ada di aplikasi:
/// hanya lewat perintah chat dan panel server.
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
    this.nama = 'Kyoai',
    required this.model,
    required this.developer,
    required this.kuota,
  });

  factory StatusAi.fromJson(Json j) => StatusAi(
    aktif: j['aktif'] == true,
    siap: j['siap'] == true,
    nama: textOf(j['nama'], 'Kyoai'),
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
    if (!aktif) return 'Kyoai sedang dimatikan oleh developer.';
    if (!siap) {
      return 'Kyoai belum disiapkan: '
          'API key Gemini belum diisi di server.';
    }
    if (kuota.habis) {
      return 'Kuota chat dengan Kyoai kamu sudah habis. '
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

/// Batas kata per pesan Chat AI, sama dengan server.
const maksKataAi = 500;

/// Hitung kata: pisah spasi/whitespace, yang kosong diabaikan.
int hitungKataAi(String teks) {
  final bersih = teks.trim();
  return bersih.isEmpty ? 0 : bersih.split(RegExp(r'\s+')).length;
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

final _polaKutipan = RegExp(r'^> ([^\n]*)\n\n');

/// Pisahkan kutipan balasan (`> ...`) dari isi pesan.
(String, String) pisahKutipan(String isi) {
  final m = _polaKutipan.firstMatch(isi);
  return m == null ? ('', isi) : (m.group(1)!, isi.substring(m.end));
}

/// Satu baris pendek dari sebuah pesan, tanpa markdown.
String cuplikanAi(String isi) {
  final polos = pisahKutipan(
    isi,
  ).$2.replaceAll(RegExp(r'[*`#>_]'), '').trim();
  final kata = polos.split(RegExp(r'\s+')).take(25).join(' ');
  return kata.length > 160 ? '${kata.substring(0, 160)}…' : kata;
}

/// Pesan balasan: kutipan ikut di isi pesan supaya AI paham dan tersimpan
/// di riwayat.
String denganKutipan(PesanAi dibalas, String teks) =>
    '> ${dibalas.dariUser ? 'Aku' : 'Kyoai'}: '
    '${cuplikanAi(dibalas.content)}\n\n$teks';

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

/// Satu tugas terjadwal Developer.
class JadwalAi {
  JadwalAi.fromJson(Json j)
    : id = textOf(j['id']),
      judul = textOf(j['judul']),
      ulang = textOf(j['ulang'], 'sekali'),
      aktif = j['aktif'] == true,
      berikutnya = DateTime.tryParse(textOf(j['berikutnya'])),
      hasil = textOf(j['terakhir_hasil']);

  final String id, judul, ulang, hasil;
  final bool aktif;
  final DateTime? berikutnya;

  /// Selalu ditampilkan dalam WIB, sama dengan jawaban Kyoai.
  String get waktu {
    final t = berikutnya?.toUtc().add(const Duration(hours: 7));
    if (t == null) return '-';
    String dua(int n) => n.toString().padLeft(2, '0');
    return '${dua(t.day)}/${dua(t.month)}/${t.year} '
        '${dua(t.hour)}.${dua(t.minute)} WIB';
  }
}

extension AiApi on CloudApi {
  Future<List<JadwalAi>> _jadwal(String method, [Json? body]) async {
    final data = objectOf(
      (await call(method, '/ai/jadwal', body: body))['data'],
    );
    return [for (final j in objectsOf(data['jadwal'])) JadwalAi.fromJson(j)];
  }

  Future<List<JadwalAi>> aiJadwal() => _jadwal('GET');
  Future<List<JadwalAi>> aiAturJadwal(String id, {required bool aktif}) =>
      _jadwal('POST', {'id': id, 'aktif': aktif});
  Future<List<JadwalAi>> aiHapusJadwal(String id) =>
      _jadwal('POST', {'id': id, 'hapus': true});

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

  /// Riwayat chat dengan Ky milik sendiri (3 hari, lalu terhapus).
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
}
