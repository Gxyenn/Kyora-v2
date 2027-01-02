import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'cahaya_soft.dart';
import 'common.dart';
import 'pemutar_ui.dart';

typedef PilihanUnduh = ({List<Episode> episodes, String kualitas});

/// Bagian-bagian sheet unduh yang dipakai bersama oleh detail, watch, dan
/// pembaca komik supaya tampilannya sama.

/// Judul kecil bagian sheet unduh, dengan penanda aksen.
class JudulUnduh extends StatelessWidget {
  const JudulUnduh(this.teks, {super.key});
  final String teks;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      Container(
        width: 4,
        height: 14,
        decoration: BoxDecoration(
          gradient: K.primaryBrush,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      Text(
        teks,
        style: const TextStyle(
          color: K.text,
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

/// Baris judul daftar episode: jumlah terpilih + pil "Pilih semua".
class KepalaPilihan extends StatelessWidget {
  const KepalaPilihan({
    super.key,
    required this.judul,
    required this.jumlah,
    required this.semua,
    required this.onSemua,
  });
  final String judul;
  final int jumlah;
  final bool semua;
  final VoidCallback onSemua;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      JudulUnduh(judul),
      Expanded(
        child: Text(
          jumlah == 0 ? '' : '$jumlah dipilih',
          style: const TextStyle(color: K.muted, fontSize: 11.5),
        ),
      ),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSemua,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: semua ? K.primaryBrush : null,
            color: semua ? null : K.accent.withValues(alpha: .16),
            borderRadius: BorderRadius.circular(50),
          ),
          child: Text(
            semua ? 'Batal' : 'Pilih semua',
            style: const TextStyle(
              color: K.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ],
  );
}

/// Kepala sheet: kartu poster, judul tontonan, dan tombol tutup.
class KepalaUnduh extends StatelessWidget {
  const KepalaUnduh({
    super.key,
    required this.judul,
    required this.poster,
    required this.onTutup,
  });
  final String judul, poster;
  final VoidCallback onTutup;

  @override
  Widget build(BuildContext context) => CahayaSoft(
    warna: K.accent,
    intensitas: .8,
    sebaran: 16,
    posisi: const Alignment(-.72, 0),
    child: Container(
    margin: const EdgeInsets.only(bottom: 18),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(K.radiusKartu),
      gradient: LinearGradient(
        colors: [K.accent.withValues(alpha: .24), K.kartuTipis],
      ),
    ),
    child: Row(
      spacing: 12,
      children: [
        if (poster.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Poster(poster, width: 48, height: 66, label: judul),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Row(
                spacing: 6,
                children: [
                  Icon(KyoraIcons.download, size: 13, color: K.accent),
                  const Text(
                    'UNDUH',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.6,
                    ),
                  ),
                ],
              ),
              Text(
                judul,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Tutup',
          onPressed: onTutup,
          style: IconButton.styleFrom(backgroundColor: K.elevated),
          icon: const Icon(KyoraIcons.close, size: 16, color: K.text),
        ),
      ],
    ),
    ),
  );
}

/// Keterangan singkat di bawah angka resolusi.
String _ketResolusi(String k) {
  final n = int.tryParse(RegExp(r'\d+').stringMatch(k) ?? '');
  if (n == null) return '';
  return n <= 480
      ? 'Hemat'
      : n <= 720
      ? 'Jernih'
      : 'Tajam';
}

/// Pilihan resolusi: satu baris berisi nilai aktif; diketuk memunculkan
/// daftar yang sama seperti tombol Ganti di watch.
class PilihanResolusi extends StatelessWidget {
  const PilihanResolusi({
    super.key,
    required this.pilihan,
    required this.terpilih,
    required this.onPilih,
  });
  final List<String> pilihan;
  final String terpilih;
  final ValueChanged<String> onPilih;

  String _label(String k) {
    final ket = _ketResolusi(k);
    return ket.isEmpty ? k : '$k · $ket';
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (tombol) => Material(
      color: Colors.white.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => tampilMenuPilihan(tombol, [
          for (final k in pilihan)
            (label: _label(k), terpilih: k == terpilih, onTap: () => onPilih(k)),
        ]),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: Row(
            spacing: 10,
            children: [
              CahayaSoft(
                warna: K.accent,
                intensitas: .8,
                sebaran: 10,
                child: Icon(
                  KyoraIcons.highQuality,
                  size: 18,
                  color: K.accent,
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  child: Text(
                    _label(terpilih),
                    key: ValueKey(terpilih),
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const Icon(Icons.expand_more_rounded, size: 20, color: K.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tinggi satu baris daftar episode/chapter termasuk jaraknya (dipakai juga
/// hitungan tahan-geser).
const double tinggiBarisUnduh = 52;

/// Baris episode/chapter; terpilih diberi tint aksen dan centang.
class PetakUnduh extends StatelessWidget {
  const PetakUnduh({
    super.key,
    required this.episode,
    required this.aktif,
    required this.onTap,
    this.satuan = 'Episode',
  });
  final Episode episode;
  final bool aktif;
  final VoidCallback onTap;
  final String satuan;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Semantics(
      button: true,
      selected: aktif,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(
            color: aktif
                ? K.accent.withValues(alpha: .18)
                : Colors.white.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  '$satuan ${episode.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: K.text,
                    fontSize: 14,
                    fontWeight: aktif ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: anim,
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: Icon(
                  aktif
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  key: ValueKey(aktif),
                  size: 20,
                  color: aktif ? K.accent : K.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tombol utama sheet unduh.
class TombolUnduh extends StatelessWidget {
  const TombolUnduh({
    super.key,
    required this.label,
    required this.onTap,
    this.sibuk = false,
  });
  final String label;
  final VoidCallback? onTap;
  final bool sibuk;

  @override
  Widget build(BuildContext context) {
    final warna = onTap == null ? K.muted : K.text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: CahayaSoft(
        warna: K.accent,
        intensitas: onTap == null ? 0 : .9,
        sebaran: 16,
        child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        height: 48,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: onTap == null ? null : K.primaryBrush,
          color: onTap == null
              ? Colors.white.withValues(alpha: .08)
              : null,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (sibuk)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: warna),
              )
            else
              Icon(KyoraIcons.download, color: warna, size: 18),
            const SizedBox(width: 10),
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              child: Text(
                label,
                key: ValueKey(label),
                style: TextStyle(
                  color: warna,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// Sheet unduh episode dari layar tonton.
Future<PilihanUnduh?> pilihUnduhan(
  BuildContext context, {
  required String judul,
  required List<Episode> episodes,
  required Episode awal,
  required List<String> kualitas,
  String poster = '',
}) {
  var q = kualitas.first;
  final terpilih = <String>{awal.slug};
  return showKyoraSheet<PilihanUnduh>(
    context,
    warna: K.lembarWarna,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, set) {
        final semua = terpilih.length == episodes.length;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * .74,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KepalaUnduh(
                judul: judul,
                poster: poster,
                onTutup: () => Navigator.pop(sheet),
              ),
              const JudulUnduh('Resolusi'),
              const SizedBox(height: 10),
              PilihanResolusi(
                pilihan: kualitas,
                terpilih: q,
                onPilih: (k) => set(() => q = k),
              ),
              const SizedBox(height: 16),
              KepalaPilihan(
                judul: 'Episode',
                jumlah: terpilih.length,
                semua: semua,
                onSemua: () => set(() {
                  final batal = semua;
                  terpilih.clear();
                  if (!batal) terpilih.addAll(episodes.map((e) => e.slug));
                }),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemExtent: tinggiBarisUnduh,
                  itemCount: episodes.length,
                  itemBuilder: (_, i) {
                    final e = episodes[i];
                    final dipilih = terpilih.contains(e.slug);
                    return PetakUnduh(
                      episode: e,
                      aktif: dipilih,
                      onTap: () => set(
                        () => dipilih
                            ? terpilih.remove(e.slug)
                            : terpilih.add(e.slug),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              TombolUnduh(
                label: 'Unduh ${terpilih.length} episode',
                onTap: terpilih.isEmpty
                    ? null
                    : () => Navigator.pop(sheet, (
                        episodes: episodes
                            .where((e) => terpilih.contains(e.slug))
                            .toList(),
                        kualitas: q,
                      )),
              ),
            ],
          ),
        );
      },
    ),
  );
}
