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
        child: Text(
          episode.label,
          style: TextStyle(
            color: aktif ? Colors.white : K.text,
            fontSize: 13,
            fontWeight: FontWeight.w700,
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
              Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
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
