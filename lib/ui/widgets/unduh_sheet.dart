import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'clan_gaya.dart';
import 'common.dart';
import 'kyora_komponen.dart';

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

/// Pilihan resolusi: satu bilah berisi segmen sama lebar.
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: GayaClan.kartu(),
    child: Row(
      children: [
        for (final k in pilihan)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPilih(k),
              child: Container(
                height: 40,
                alignment: Alignment.center,
                decoration: k == terpilih
                    ? GayaClan.kartuUtama(radius: 16)
                    : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    k,
                    style: TextStyle(
                      color: k == terpilih ? K.text : K.muted,
                      fontSize: 13,
                      fontWeight: k == terpilih
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Baris episode/chapter: miniatur, judul, tanda pilih. Tinggi tetap 66
/// (dipakai perhitungan seleksi tahan-geser).
class BarisUnduh extends StatelessWidget {
  const BarisUnduh({
    super.key,
    required this.komik,
    required this.episode,
    required this.poster,
    required this.aktif,
    required this.onTap,
  });
  final bool komik;
  final Episode episode;
  final String poster;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      height: 66,
      padding: const EdgeInsets.all(6),
      decoration: aktif
          ? GayaClan.kartuUtama(radius: GayaClan.radiusKontrol)
          : BoxDecoration(
              color: K.kartuTipis,
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
            ),
      child: Row(
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Poster(poster),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${komik ? 'Chapter' : 'Episode'} ${episode.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (episode.title.isNotEmpty)
                  Text(
                    episode.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 11),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(
              aktif
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 22,
              color: aktif ? K.accent : K.muted,
            ),
          ),
        ],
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
              KyoraSheetHeader(
                judul: 'Unduh',
                subjudul: judul,
                ikon: KyoraIcons.download,
                onClose: () => Navigator.pop(sheet),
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
                child: ListView.builder(
                  shrinkWrap: true,
                  itemExtent: 74,
                  itemCount: episodes.length,
                  itemBuilder: (_, i) {
                    final e = episodes[i];
                    final dipilih = terpilih.contains(e.slug);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: BarisUnduh(
                        komik: false,
                        episode: e,
                        poster: poster,
                        aktif: dipilih,
                        onTap: () => set(
                          () => dipilih
                              ? terpilih.remove(e.slug)
                              : terpilih.add(e.slug),
                        ),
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
