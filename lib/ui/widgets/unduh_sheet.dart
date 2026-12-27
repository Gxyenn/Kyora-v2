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
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in kualitas)
                    KyoraChip(
                      label: k,
                      terpilih: k == q,
                      onTap: () => set(() => q = k),
                    ),
                ],
              ),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Episode',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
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
                    final dipilih = terpilih.contains(e.slug);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: dipilih ? K.pilihanBrush : K.kacaSedang,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: CheckboxListTile(
                          value: dipilih,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text('Episode ${e.number}'),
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
              KyoraTombol(
                label: 'Unduh ${terpilih.length} episode',
                ikon: KyoraIcons.download,
                lebarPenuh: true,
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
