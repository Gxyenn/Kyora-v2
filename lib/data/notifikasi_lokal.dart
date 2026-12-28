import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Kotak notifikasi lokal — port `NotifikasiLokal.kt`.
///
/// Balasan komentar, peristiwa afinitas/teman, dan gift hanya dicatat di
/// perangkat (maks [maks] item), bukan di database server. Kunci preferensi
/// memakai nama yang sama dengan Kotlin (`kyora_notifikasi_lokal.*`) supaya
/// perilaku dan catatan dedup-nya identik.
class NotifikasiLokal {
  NotifikasiLokal(this.prefs, {String akun = ''}) : _akun = akun.trim();

  final SharedPreferences prefs;

  /// Pemilik kotak. Kunci penyimpanan dipisah per akun supaya ganti
  /// akun tidak membocorkan notifikasi akun sebelumnya. Kotak lama
  /// (tanpa akun) dipindahkan sekali ke akun pertama yang membacanya.
  final String _akun;

  String _k(String dasar) => _akun.isEmpty ? dasar : '$dasar.$_akun';

  void _pindahkanLama() {
    if (_akun.isEmpty) return;
    for (final dasar in [
      kunci,
      kunciImpor,
      kunciImporSelesai,
      kunciPermintaan,
      kunciBalasanSejak,
    ]) {
      if (prefs.containsKey(_k(dasar)) || !prefs.containsKey(dasar)) {
        continue;
      }
      final v = prefs.get(dasar);
      if (v is String) prefs.setString(_k(dasar), v);
      if (v is bool) prefs.setBool(_k(dasar), v);
      if (v is int) prefs.setInt(_k(dasar), v);
      prefs.remove(dasar);
    }
  }

  static const namaPrefs = 'kyora_notifikasi_lokal';
  static const kunci = '$namaPrefs.items';
  static const kunciImpor = '$namaPrefs.impor_ids';
  static const kunciImporSelesai = '$namaPrefs.impor_selesai';
  static const kunciPermintaan = '$namaPrefs.permintaan_ids';
  static const kunciBalasanSejak = '$namaPrefs.balasan_sejak';
  static const maks = 80;
  static const maksImpor = 200;
  static const maksPermintaan = 300;

  static final _acak = Random();

  List<InboxItem> muat() {
    _pindahkanLama();
    try {
      final mentah = prefs.getString(_k(kunci));
      if (mentah == null) return const [];
      final arr = jsonDecode(mentah);
      if (arr is! List) return const [];
      final items = [
        for (final e in arr)
          if (e is Map) InboxItem.fromJson(Map<String, dynamic>.from(e)),
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<void> simpan(List<InboxItem> items) => prefs.setString(
    _k(kunci),
    jsonEncode([for (final i in items.take(maks)) i.toJson()]),
  );

  int get belumDibaca => muat().where((i) => !i.isRead).length;

  /// Catat balasan komentar (atau gift, dengan [slugEpisode] kosong dan
  /// [komentarId] = event_id, sama seperti Kotlin). Balasan yang sama —
  /// termasuk yang sudah dihapus pengguna — tidak dicatat ulang.
  Future<List<InboxItem>> tambah({
    required String judul,
    required String isi,
    required String slugEpisode,
    required String komentarId,
    required String dariId,
    required String dariNama,
    required String dariAvatar,
    required String dariPeran,
    required String dariFrame,
    String jenis = 'reply',
    String pesanId = '',
    int? waktu,
  }) async {
    if (komentarId.isNotEmpty) {
      final kunciBalasan = 'reply:$komentarId';
      final sudah = _muatPermintaan();
      if (sudah.contains(kunciBalasan)) return muat();
      await _simpanPermintaan([...sudah, kunciBalasan]);
    }
    final sekarang = DateTime.now().millisecondsSinceEpoch;
    final item = InboxItem(
      id: 'lokal-$sekarang-${1000 + _acak.nextInt(9000)}',
      kind: jenis,
      replyId: pesanId,
      title: judul,
      body: isi,
      refId: komentarId,
      refSlug: slugEpisode,
      fromId: dariId,
      fromName: dariNama.isEmpty ? 'Pengguna' : dariNama,
      fromAvatar: dariAvatar,
      createdAt: waktu ?? sekarang,
      fromRole: dariPeran,
      fromAvatarFrame: dariFrame,
    );
    final hasil = [
      item,
      ...muat().where((i) => komentarId.isEmpty || i.refId != komentarId),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final dipotong = hasil.take(maks).toList();
    await simpan(dipotong);
    return dipotong;
  }

  /// Catat kabar episode/chapter baru judul bookmark ke lonceng.
  /// [kunci] kunci dedup kanonik peristiwa (`update:<mode>:<penanda>`):
  /// kabar yang sama — termasuk bentuk lama broadcast anime dan yang
  /// sudah dihapus pengguna — tidak dicatat ulang.
  Future<List<InboxItem>> tambahUpdate({
    required String judul,
    required String isi,
    required String kunci,
    required String slugDetail,
    required String poster,
  }) async {
    if (kunci.isNotEmpty) {
      final sudah = _muatPermintaan();
      if (sudah.contains(kunci)) return muat();
      await _simpanPermintaan([...sudah, kunci]);
    }
    final item = InboxItem(
      id: 'lokal-$kunci',
      kind: 'update',
      title: judul,
      body: isi,
      refId: kunci,
      refSlug: slugDetail,
      fromName: 'Kyora',
      fromAvatar: poster,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    final hasil = [item, ...muat().where((i) => i.id != item.id)]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final dipotong = hasil.take(maks).toList();
    await simpan(dipotong);
    return dipotong;
  }

  /// Catat peristiwa afinitas (bukan permintaan) dengan id stabil.
  Future<List<InboxItem>> tambahAfinitas({
    required String eventId,
    required String judul,
    required String isi,
    required String relationId,
    required String aksi,
    required String dariId,
    required String dariNama,
    required String dariAvatar,
    required String dariPeran,
    required String dariFrame,
    String jenis = 'affinity',
  }) async {
    final localId =
        'lokal-afinitas-${eventId.isEmpty ? DateTime.now().millisecondsSinceEpoch : eventId}';
    final item = InboxItem(
      id: localId,
      kind: jenis,
      title: judul,
      body: isi,
      refId: relationId,
      refSlug: aksi,
      fromId: dariId,
      fromName: dariNama.isEmpty ? 'Pengguna' : dariNama,
      fromAvatar: dariAvatar,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      fromRole: dariPeran,
      fromAvatarFrame: dariFrame,
    );
    final hasil = [item, ...muat().where((i) => i.id != localId)]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final dipotong = hasil.take(maks).toList();
    await simpan(dipotong);
    return dipotong;
  }

  /// Catat permintaan masuk afinitas/teman. Mengembalikan daftar terbaru,
  /// atau `null` bila permintaan ini sudah pernah diberitahukan.
  Future<List<InboxItem>?> tambahPermintaan({
    required String kind,
    required String eventId,
    required String judul,
    required String isi,
    required String refId,
    required String dariId,
    required String dariNama,
    required String dariAvatar,
    required String dariPeran,
    required String dariFrame,
  }) async {
    if (eventId.isEmpty) return null;
    final kunciPermintaan = '$kind:$eventId';
    final sudah = _muatPermintaan();
    if (sudah.contains(kunciPermintaan)) return null;
    final item = InboxItem(
      id: 'lokal-$kind-$eventId',
      kind: kind,
      title: judul,
      body: isi,
      refId: refId,
      fromId: dariId,
      fromName: dariNama.isEmpty ? 'Pengguna' : dariNama,
      fromAvatar: dariAvatar,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      fromRole: dariPeran,
      fromAvatarFrame: dariFrame,
    );
    final hasil = [item, ...muat().where((i) => i.id != item.id)]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final dipotong = hasil.take(maks).toList();
    await simpan(dipotong);
    await _simpanPermintaan([...sudah, kunciPermintaan]);
    return dipotong;
  }

  /// Pindahkan sisa notifikasi lama dari server ke daftar lokal (sekali).
  Future<List<InboxItem>> imporLama(List<InboxItem> lama) async {
    if (lama.isEmpty) return muat();
    final ada = muat();
    final idAda = ada.map((i) => i.id).toSet();
    final sudahDiimpor = _muatImpor();
    final baru = lama
        .where((i) => !idAda.contains(i.id) && !sudahDiimpor.contains(i.id))
        .toList();
    if (baru.isEmpty) return ada;
    await _simpanImpor([...sudahDiimpor, ...baru.map((i) => i.id)]);
    final hasil = [...ada, ...baru]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final dipotong = hasil.take(maks).toList();
    await simpan(dipotong);
    return dipotong;
  }

  int? get balasanSejak => prefs.getInt(_k(kunciBalasanSejak));

  Future<void> simpanBalasanSejak(int ms) =>
      prefs.setInt(_k(kunciBalasanSejak), ms);

  bool get imporSelesai => prefs.getBool(_k(kunciImporSelesai)) ?? false;

  Future<void> tandaiImporSelesai() => prefs.setBool(_k(kunciImporSelesai), true);

  Future<List<InboxItem>> tandaiDibaca(String id) => _ubah(
    (daftar) => [
      for (final i in daftar) i.id == id ? i.copyWith(isRead: true) : i,
    ],
  );

  Future<List<InboxItem>> tandaiSemuaDibaca() =>
      _ubah((daftar) => [for (final i in daftar) i.copyWith(isRead: true)]);

  Future<List<InboxItem>> hapus(String id) =>
      _ubah((daftar) => daftar.where((i) => i.id != id).toList());

  Future<List<InboxItem>> _ubah(
    List<InboxItem> Function(List<InboxItem>) aksi,
  ) async {
    final hasil = aksi(muat());
    await simpan(hasil);
    return hasil;
  }

  List<String> _muatDaftarId(String key) {
    try {
      final mentah = prefs.getString(_k(key));
      if (mentah == null) return const [];
      final arr = jsonDecode(mentah);
      if (arr is! List) return const [];
      return [
        for (final e in arr)
          if (e is String && e.isNotEmpty) e,
      ];
    } catch (_) {
      return const [];
    }
  }

  List<String> _muatPermintaan() => _muatDaftarId(kunciPermintaan);
  List<String> _muatImpor() => _muatDaftarId(kunciImpor);

  Future<void> _simpanPermintaan(List<String> ids) => prefs.setString(
    _k(kunciPermintaan),
    jsonEncode(
      ids.length <= maksPermintaan
          ? ids
          : ids.sublist(ids.length - maksPermintaan),
    ),
  );

  Future<void> _simpanImpor(List<String> ids) => prefs.setString(
    _k(kunciImpor),
    jsonEncode(
      ids.length <= maksImpor ? ids : ids.sublist(ids.length - maksImpor),
    ),
  );
}
