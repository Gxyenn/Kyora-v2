import 'package:flutter/material.dart';

import '../../state/pemutar_musik.dart';
import '../kyora_icons.dart';
import '../screens/pemutar_musik_screen.dart';
import '../theme.dart';
import 'common.dart';

/// Baris daftar musik: sampul, judul, keterangan, dan ekor.
class BarisMusik extends StatelessWidget {
  const BarisMusik({
    super.key,
    required this.sampul,
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.ekor = '',
    this.aktif = false,
    this.bulat = false,
  });
  final String sampul, judul, keterangan, ekor;
  final bool aktif, bulat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: SampulMusik(sampul, ukuran: 50, bulat: bulat),
    title: Text(
      judul,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: aktif ? K.accent : K.text,
        fontWeight: FontWeight.w700,
      ),
    ),
    subtitle: keterangan.isEmpty
        ? null
        : Text(
            keterangan,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: K.muted),
          ),
    trailing: ekor.isEmpty
        ? null
        : Text(ekor, style: const TextStyle(color: K.muted, fontSize: 12)),
  );
}

class SampulMusik extends StatelessWidget {
  const SampulMusik(
    this.url, {
    super.key,
    required this.ukuran,
    this.bulat = false,
  });
  final String url;
  final double ukuran;
  final bool bulat;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(bulat ? ukuran / 2 : 10),
    child: Poster(url, width: ukuran, height: ukuran, label: 'Sampul lagu'),
  );
}

/// Bilah pemutar ringkas; kosong bila tidak ada lagu.
class MiniMusik extends StatelessWidget {
  const MiniMusik({super.key});

  @override
  Widget build(BuildContext context) {
    final pemutar = PemutarMusik.instance;
    return ListenableBuilder(
      listenable: pemutar,
      builder: (context, _) {
        final lagu = pemutar.lagu;
        if (lagu == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Material(
            color: K.sheetSurface,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              onTap: () => openPage(
                Navigator.of(context, rootNavigator: true).context,
                const PemutarMusikScreen(),
              ),
              leading: SampulMusik(lagu.sampul, ukuran: 42),
              title: Text(
                lagu.judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                pemutar.galat ?? lagu.artis,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (pemutar.memuat)
                    const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    IconButton(
                      tooltip: pemutar.bermain ? 'Jeda' : 'Putar',
                      icon: Icon(
                        pemutar.bermain
                            ? KyoraIcons.pause
                            : KyoraIcons.playArrow,
                        color: K.text,
                      ),
                      onPressed: pemutar.putarJeda,
                    ),
                  IconButton(
                    tooltip: 'Tutup pemutar',
                    icon: const Icon(KyoraIcons.close, color: K.muted),
                    onPressed: pemutar.tutup,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
