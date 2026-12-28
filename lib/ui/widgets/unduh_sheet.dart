import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'kyora_komponen.dart';
import 'pemutar_ui.dart';

typedef PilihanUnduh = ({List<Episode> episodes, String kualitas});

/// Sheet unduh: resolusi sebagai pil, episode sebagai baris pilihan kaca
/// yang sama dengan sheet pemutar lain.
Future<PilihanUnduh?> pilihUnduhan(
  BuildContext context, {
  required String judul,
  required List<Episode> episodes,
  required Episode awal,
  required List<String> kualitas,
}) {
  var q = kualitas.first;
  final terpilih = <String>{awal.slug};
  return showKyoraSheet<PilihanUnduh>(
    context,
    tinggiMaks: 0.92,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, set) {
        final semua = terpilih.length == episodes.length;
        return SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .74,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KyoraSheetHeader(
                judul: 'Unduh',
                subjudul: judul,
                ikon: KyoraIcons.download,
                onClose: () => Navigator.pop(sheet),
              ),
              const SizedBox(height: 6),
              const Text(
                'RESOLUSI',
                style: TextStyle(
                  color: K.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in kualitas)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => set(() => q = k),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: k == q
                              ? K.accent.withValues(alpha: .24)
                              : Colors.white.withValues(alpha: .05),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          k,
                          style: TextStyle(
                            color: k == q ? K.text : K.muted,
                            fontSize: 13,
                            fontWeight: k == q
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'EPISODE',
                      style: TextStyle(
                        color: K.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .8,
                      ),
                    ),
                  ),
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
              Expanded(
                child: ListView.builder(
                  itemCount: episodes.length,
                  itemBuilder: (_, i) {
                    final e = episodes[i];
                    final dipilih = terpilih.contains(e.slug);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: BarisPilihanPemutar(
                        label: 'Episode ${e.number}',
                        terpilih: dipilih,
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
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
                onPressed: terpilih.isEmpty
                    ? null
                    : () => Navigator.pop(sheet, (
                        episodes: episodes
                            .where((e) => terpilih.contains(e.slug))
                            .toList(),
                        kualitas: q,
                      )),
                child: Text('Unduh ${terpilih.length} episode'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
