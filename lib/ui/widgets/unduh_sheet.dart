import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'clan_gaya.dart';
import 'common.dart';

typedef PilihanUnduh = ({List<Episode> episodes, String kualitas});

/// Bagian-bagian sheet unduh yang dipakai bersama oleh detail, watch, dan
/// pembaca komik supaya tampilannya sama.

/// Judul kecil bagian sheet unduh.
class JudulUnduh extends StatelessWidget {
  const JudulUnduh(this.teks, {super.key});
  final String teks;

  @override
  Widget build(BuildContext context) => Text(
    teks,
    style: const TextStyle(
      color: K.text,
      fontSize: 13,
      fontWeight: FontWeight.w700,
    ),
  );
}

/// Kepala sheet: poster kecil, judul anime, dan tombol tutup.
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      spacing: 12,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(width: 46, height: 64, child: Poster(poster)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              const Text(
                'Unduh',
                style: TextStyle(
                  color: K.text,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                judul,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: K.muted, fontSize: 11.5),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Tutup',
          onPressed: onTutup,
          icon: const Icon(KyoraIcons.close, size: 18),
        ),
      ],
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

/// Pilihan resolusi: kartu sama lebar, yang terpilih berwarna penuh.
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

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      for (final k in pilihan)
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onPilih(k),
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                gradient: k == terpilih ? K.primaryBrush : null,
                color: k == terpilih ? null : K.kartuTipis,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      k,
                      style: TextStyle(
                        color: k == terpilih ? Colors.white : K.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_ketResolusi(k).isNotEmpty)
                    Text(
                      _ketResolusi(k),
                      style: TextStyle(
                        color: k == terpilih ? Colors.white70 : K.muted,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// Susunan petak episode/chapter (dipakai juga hitungan tahan-geser).
const gridUnduh = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 5,
  mainAxisExtent: 44,
  mainAxisSpacing: 8,
  crossAxisSpacing: 8,
);

/// Petak nomor episode/chapter; terpilih diberi warna aksen.
class PetakUnduh extends StatelessWidget {
  const PetakUnduh({
    super.key,
    required this.episode,
    required this.aktif,
    required this.onTap,
  });
  final Episode episode;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: aktif ? K.accent : K.kartuTipis,
        borderRadius: BorderRadius.circular(12),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          spacing: 3,
          children: [
            if (aktif)
              const Icon(Icons.check_rounded, size: 14, color: Colors.white),
            Text(
              episode.label,
              style: TextStyle(
                color: aktif ? Colors.white : K.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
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
    final warna = onTap == null ? K.muted : Colors.white;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 52,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: onTap == null ? null : K.primaryBrush,
          color: onTap == null ? K.elevated : null,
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
            Text(
              label,
              style: TextStyle(
                color: warna,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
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
              Row(
                children: [
                  const Expanded(child: JudulUnduh('Episode')),
                  TextButton(
                    onPressed: () => set(() {
                      terpilih.clear();
                      if (!semua) {
                        terpilih.addAll(episodes.map((e) => e.slug));
                      }
                    }),
                    child: Text(semua ? 'Batal' : 'Pilih semua'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  gridDelegate: gridUnduh,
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
