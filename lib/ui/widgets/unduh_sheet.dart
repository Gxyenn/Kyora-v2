import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'kyora_komponen.dart';

typedef PilihanUnduh = ({List<Episode> episodes, String kualitas});

/// Sheet unduh ala DownloadPickerSheet Kotlin: resolusi di atas, lalu
/// pilih satu atau banyak episode.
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
              const Text(
                'Resolusi',
                style: TextStyle(
                  color: K.secondaryText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in kualitas)
                    KyoraGlassPill(
                      label: k,
                      selected: k == q,
                      onTap: () => set(() => q = k),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Episode',
                      style: TextStyle(
                        color: K.secondaryText,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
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
              Expanded(
                child: ListView.builder(
                  itemCount: episodes.length,
                  itemBuilder: (_, i) {
                    final e = episodes[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: KyoraGlassCard(
                        radius: 16,
                        padding: EdgeInsets.zero,
                        bordered: terpilih.contains(e.slug),
                        child: CheckboxListTile(
                          value: terpilih.contains(e.slug),
                          title: Text('Episode ${e.number}'),
                          controlAffinity: ListTileControlAffinity.trailing,
                          onChanged: (v) => set(
                            () => v == true
                                ? terpilih.add(e.slug)
                                : terpilih.remove(e.slug),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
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
