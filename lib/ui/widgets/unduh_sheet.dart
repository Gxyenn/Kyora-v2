import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../theme.dart';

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
  return showModalBottomSheet<PilihanUnduh>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: K.sheetSurface,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, set) {
        final semua = terpilih.length == episodes.length;
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheet).height * .8,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Unduh', style: Theme.of(sheet).textTheme.titleLarge),
                  Text(
                    judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  const Text('Resolusi'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final k in kualitas)
                        ChoiceChip(
                          label: Text(k),
                          selected: k == q,
                          onSelected: (_) => set(() => q = k),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      const Expanded(child: Text('Episode')),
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
                        return CheckboxListTile(
                          value: terpilih.contains(e.slug),
                          title: Text('Episode ${e.number}'),
                          onChanged: (v) => set(
                            () => v == true
                                ? terpilih.add(e.slug)
                                : terpilih.remove(e.slug),
                          ),
                        );
                      },
                    ),
                  ),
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
            ),
          ),
        );
      },
    ),
  );
}
