import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'clan_ui.dart' show Foto, FotoLabel, FotoTekan;
import 'kyora_komponen.dart';

typedef PilihanUnduh = ({List<Episode> episodes, String kualitas});

/// Sheet unduh ala DownloadPickerSheet Kotlin: resolusi di atas, lalu
/// pilih satu atau banyak episode. Kartu solid radius besar, chip pil,
/// CTA pil lebar.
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
              const FotoLabel('Resolusi'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in kualitas)
                    FotoTekan(
                      onTap: () => set(() => q = k),
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(sheet)
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: k == q ? K.action : Foto.kartu,
                          borderRadius: BorderRadius.circular(50),
                          border: Border.all(
                            color: k == q ? Colors.transparent : Foto.garis,
                          ),
                        ),
                        child: Text(
                          k,
                          style: TextStyle(
                            color: k == q ? Colors.white : K.secondaryText,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(child: FotoLabel('Episode')),
                  TextButton(
                    onPressed: () => set(() {
                      terpilih.clear();
                      if (!semua) {
                        terpilih.addAll(episodes.map((e) => e.slug));
                      }
                    }),
                    child: Text(
                      semua ? 'Batal' : 'Pilih semua',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView.builder(
                  itemCount: episodes.length,
                  itemBuilder: (_, i) {
                    final e = episodes[i];
                    final dipilih = terpilih.contains(e.slug);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FotoTekan(
                        onTap: () => set(
                          () => dipilih
                              ? terpilih.remove(e.slug)
                              : terpilih.add(e.slug),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: dipilih
                                ? Color.alphaBlend(
                                    K.action.withValues(alpha: .22),
                                    Foto.kartu,
                                  )
                                : Foto.kartu,
                            borderRadius: BorderRadius.circular(
                              Foto.radiusDalam,
                            ),
                            border: Border.all(
                              color: dipilih
                                  ? K.accent.withValues(alpha: .65)
                                  : Foto.garis,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: dipilih ? K.ikonBrush : null,
                                  color: dipilih ? null : Foto.kartuDalam,
                                ),
                                child: Text(
                                  e.number,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: dipilih ? Colors.white : K.muted,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  'Episode ${e.number}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Foto.nama(16),
                                ),
                              ),
                              Checkbox(
                                value: dipilih,
                                onChanged: (v) => set(
                                  () => v == true
                                      ? terpilih.add(e.slug)
                                      : terpilih.remove(e.slug),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: terpilih.isEmpty
                    ? null
                    : () => Navigator.pop(sheet, (
                        episodes: episodes
                            .where((e) => terpilih.contains(e.slug))
                            .toList(),
                        kualitas: q,
                      )),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: Text('Unduh ${terpilih.length} episode'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
