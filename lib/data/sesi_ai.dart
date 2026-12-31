import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'ai_kyora.dart';

/// Sesi Chat AI yang hidup di luar layar: tombol back tidak menghapus
/// chat dan balasan yang sedang diproses tetap disimpan.
class SesiAi {
  SesiAi._(this._prefs, this._kunci) {
    _muat();
  }

  static final Map<String, SesiAi> _semua = {};
  static const _umur = Duration(days: 3);

  static SesiAi untuk(SharedPreferences prefs, String akun) =>
      _semua.putIfAbsent(akun, () => SesiAi._(prefs, 'chat_ai_$akun'));

  final SharedPreferences _prefs;
  final String _kunci;
  final List<PesanAi> pesan = [];

  /// Permintaan yang masih berjalan (null = tidak ada).
  Future<BalasanAi>? tunggu;

  Future<BalasanAi> minta(Future<BalasanAi> Function() kirim) =>
      tunggu ??= kirim()
          .then((h) {
            if (h.balasan.isNotEmpty) {
              pesan.add(
                PesanAi.assistant(
                  h.balasan,
                  hasil: h.hasil,
                  langkah: h.langkah,
                ),
              );
              simpan();
            }
            return h;
          })
          .whenComplete(() => tunggu = null);

  void simpan() {
    final awal = pesan.length > 60 ? pesan.length - 60 : 0;
    _prefs.setString(
      _kunci,
      jsonEncode({
        'waktu': DateTime.now().millisecondsSinceEpoch,
        'pesan': [
          for (final p in pesan.skip(awal))
            {
              ...p.toJson(),
              'hasil': [
                for (final h in p.hasil)
                  {
                    'jenis': h.jenis,
                    'slug': h.slug,
                    'judul': h.judul,
                    'poster': h.poster,
                    'episode': h.episode,
                    'status': h.status,
                    'rating': h.rating,
                  },
              ],
            },
        ],
      }),
    );
  }

  void _muat() {
    final mentah = _prefs.getString(_kunci);
    if (mentah == null) return;
    try {
      final data = jsonDecode(mentah) as Map<String, dynamic>;
      final waktu = DateTime.fromMillisecondsSinceEpoch(data['waktu'] as int);
      if (DateTime.now().difference(waktu) > _umur) return;
      for (final m in data['pesan'] as List) {
        pesan.add(
          PesanAi(
            role: m['role'] as String,
            content: m['content'] as String,
            hasil: [
              for (final h in m['hasil'] as List)
                HasilKatalogAi.fromJson(Map<String, dynamic>.from(h as Map)),
            ],
          ),
        );
      }
    } catch (_) {
      pesan.clear();
    }
  }
}
