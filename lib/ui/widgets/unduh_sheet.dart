import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';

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
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: K.accent.withValues(alpha: .16),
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
  Widget build(BuildContext context) => Container(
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
              const Text(
                'UNDUH',
                style: TextStyle(
                  color: K.muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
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

/// Pilihan resolusi: petak sejajar satu baris, yang terpilih terisi aksen.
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
    children: [for (final k in pilihan) Expanded(child: _petak(k))],
  );

  Widget _petak(String k) {
    final aktif = k == terpilih;
    final keterangan = _ketResolusi(k);
    return Semantics(
      button: true,
      selected: aktif,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onPilih(k),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: aktif ? K.primaryBrush : null,
            color: aktif ? null : K.kartuTipis,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: aktif ? K.accent : K.hairlineSoft),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  k,
                  style: TextStyle(
                    color: aktif ? Colors.white : K.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (keterangan.isNotEmpty)
                  Text(
                    keterangan,
                    style: TextStyle(
                      color: aktif ? Colors.white70 : K.muted,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
        gradient: aktif ? K.primaryBrush : null,
        color: aktif ? null : K.kartuTipis,
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: aktif ? K.accent : K.hairlineSoft),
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
        height: 48,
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
