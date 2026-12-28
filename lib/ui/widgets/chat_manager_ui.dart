import 'package:flutter/material.dart';

import '../theme.dart';
import 'ikon_tabler.dart';

/// Jenis ikon layar Pesan.
enum IkonPesan {
  kembali,
  tutup,
  obrolan,
  bacaSemua,
  kyroom,
  atur,
  teman,
  cari,
  tulis,
  pengumuman,
  room,
  sistem,
}

class GambarIkonPesan extends StatelessWidget {
  const GambarIkonPesan(this.jenis, {super.key, this.size = 22, this.warna});

  final IkonPesan jenis;
  final double size;
  final Color? warna;

  @override
  Widget build(BuildContext context) => IkonTabler(switch (jenis) {
    IkonPesan.kembali => Tabler.arrowLeft,
    IkonPesan.tutup => Tabler.x,
    IkonPesan.obrolan => Tabler.messages,
    IkonPesan.bacaSemua => Tabler.checks,
    IkonPesan.kyroom => Tabler.headphones,
    IkonPesan.atur => Tabler.adjustments,
    IkonPesan.teman => Tabler.usersGroup,
    IkonPesan.cari => Tabler.search,
    IkonPesan.tulis => Tabler.send,
    IkonPesan.pengumuman => Tabler.speakerphone,
    IkonPesan.room => Tabler.messageDots,
    IkonPesan.sistem => Tabler.shieldCheck,
  }, size: size, warna: warna ?? K.text);
}

/// Ubin kaca persegi membulat untuk tombol header.
class UbinPesan extends StatelessWidget {
  const UbinPesan({
    super.key,
    required this.ikon,
    required this.tooltip,
    required this.onTap,
    this.size = 44,
  });

  final IkonPesan ikon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: K.surfaceTint,
      borderRadius: BorderRadius.circular(15),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Center(child: GambarIkonPesan(ikon)),
        ),
      ),
    ),
  );
}

/// Angka kecil membulat (jumlah belum dibaca).
class AngkaPesan extends StatelessWidget {
  const AngkaPesan(this.jumlah, {super.key, this.warna});
  final int jumlah;
  final Color? warna;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 20),
    height: 20,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: warna ?? K.action,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      jumlah > 99 ? '99+' : '$jumlah',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// Tab dua pilihan dengan isian yang meluncur. [terpilih] di luar 0..1 berarti
/// tidak ada yang aktif.
class TabPesan extends StatelessWidget {
  const TabPesan({
    super.key,
    required this.label,
    required this.jumlah,
    required this.terpilih,
    required this.onPilih,
  });

  final List<String> label;
  final List<int> jumlah;
  final int terpilih;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) {
    final durasi = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    final aktif = terpilih >= 0 && terpilih < label.length;
    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: durasi,
            curve: Curves.easeOutBack,
            alignment: Alignment(terpilih == 1 ? 1 : -1, 0),
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: AnimatedOpacity(
                duration: durasi,
                opacity: aktif ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: K.surfaceTint,
                    borderRadius: BorderRadius.circular(21),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < label.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == terpilih,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onPilih(i),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                label[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: i == terpilih ? K.text : K.muted,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (jumlah[i] > 0) ...[
                              const SizedBox(width: 6),
                              AngkaPesan(jumlah[i]),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
