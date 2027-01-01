import 'package:flutter/material.dart';

import '../../state/pemutar_musik.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/musik_ui.dart';

/// Pemutar layar penuh dengan lirik tersinkron.
class PemutarMusikScreen extends StatefulWidget {
  const PemutarMusikScreen({super.key});
  @override
  State<PemutarMusikScreen> createState() => _PemutarMusikScreenState();
}

class _PemutarMusikScreenState extends State<PemutarMusikScreen> {
  static const _tinggiBaris = 44.0;
  final _gulir = ScrollController();
  final _pemutar = PemutarMusik.instance;
  int _barisTerakhir = -1;

  @override
  void initState() {
    super.initState();
    _pemutar.addListener(_ikutiLirik);
  }

  @override
  void dispose() {
    _pemutar.removeListener(_ikutiLirik);
    _gulir.dispose();
    super.dispose();
  }

  void _ikutiLirik() {
    final baris = _pemutar.lirik?.aktif(_pemutar.posisi) ?? -1;
    if (baris == _barisTerakhir || !_gulir.hasClients) return;
    _barisTerakhir = baris;
    final tujuan = (baris - 1) * _tinggiBaris;
    _gulir.animateTo(
      tujuan.clamp(0.0, _gulir.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  String _waktu(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _lirik() {
    final lirik = _pemutar.lirik;
    if (lirik == null || !lirik.ada) {
      return Center(
        child: Text(
          _pemutar.memuat ? 'Memuat…' : 'Lirik belum tersedia',
          style: const TextStyle(color: K.muted),
        ),
      );
    }
    if (lirik.baris.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Text(
          lirik.polos,
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.secondaryText, height: 1.8),
        ),
      );
    }
    // Cuplikan 30 detik tidak sejajar dengan waktu lirik lagu penuh.
    final aktif = _pemutar.pratinjau ? -1 : lirik.aktif(_pemutar.posisi);
    return ListView.builder(
      controller: _gulir,
      itemExtent: _tinggiBaris,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: lirik.baris.length,
      itemBuilder: (context, i) => Center(
        child: Text(
          lirik.baris[i].teks,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: i == aktif ? K.text : K.muted,
            fontSize: i == aktif ? 17 : 14,
            fontWeight: i == aktif ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: K.latarBawah,
    appBar: AppBar(title: const Text('Sedang diputar')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _pemutar,
        builder: (context, _) {
          final lagu = _pemutar.lagu;
          if (lagu == null) {
            return const Center(
              child: Text('Tidak ada lagu', style: TextStyle(color: K.muted)),
            );
          }
          final total = _pemutar.durasi.inMilliseconds.toDouble();
          final posisi = _pemutar.posisi.inMilliseconds.toDouble();
          return Column(
            children: [
              const SizedBox(height: 8),
              SampulMusik(lagu.sampul, ukuran: 200),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  lagu.judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(lagu.artis, style: const TextStyle(color: K.muted)),
              if (_pemutar.galat != null)
                Text(
                  _pemutar.galat!,
                  style: const TextStyle(color: K.destructive, fontSize: 12),
                )
              else if (_pemutar.pratinjau)
                const Text(
                  'Cuplikan 30 detik',
                  style: TextStyle(color: K.gold, fontSize: 12),
                ),
              Expanded(child: _lirik()),
              Slider(
                value: total > 0 ? posisi.clamp(0.0, total) : 0,
                max: total > 0 ? total : 1,
                onChanged: total > 0
                    ? (v) => _pemutar.geser(Duration(milliseconds: v.round()))
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _waktu(_pemutar.posisi),
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                    Text(
                      _waktu(_pemutar.durasi),
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Sebelumnya',
                    iconSize: 34,
                    color: K.text,
                    onPressed: _pemutar.sebelum,
                    icon: const Icon(KyoraIcons.skipPrevious),
                  ),
                  const SizedBox(width: 20),
                  IconButton.filled(
                    tooltip: _pemutar.bermain ? 'Jeda' : 'Putar',
                    iconSize: 38,
                    onPressed: _pemutar.memuat ? null : _pemutar.putarJeda,
                    icon: Icon(
                      _pemutar.bermain
                          ? KyoraIcons.pause
                          : KyoraIcons.playArrow,
                    ),
                  ),
                  const SizedBox(width: 20),
                  IconButton(
                    tooltip: 'Berikutnya',
                    iconSize: 34,
                    color: K.text,
                    onPressed: _pemutar.adaBerikut ? _pemutar.berikut : null,
                    icon: const Icon(KyoraIcons.skipNext),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    ),
  );
}
