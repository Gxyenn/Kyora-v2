import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Komponen chat mengikuti ChatUi.kt / ChatCommon.kt Kyora Kotlin.

/// Sudut gelembung: ekor kecil di sisi pengirim.
BorderRadius sudutGelembung(bool dariAku) => BorderRadius.only(
  topLeft: Radius.circular(dariAku ? 22 : 6),
  topRight: const Radius.circular(22),
  bottomLeft: const Radius.circular(22),
  bottomRight: Radius.circular(dariAku ? 6 : 22),
);

/// Kapsul melayang tempat lampiran, kutipan, dan kolom tulis. Tanpa garis tepi.
class ChatDock extends StatelessWidget {
  const ChatDock({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: const Color(0xF71C1B26),
      borderRadius: BorderRadius.circular(28),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 14)],
    ),
    child: Column(mainAxisSize: MainAxisSize.min, children: children),
  );
}

class TombolChat extends StatelessWidget {
  const TombolChat(
    this.ikon,
    this.keterangan,
    this.onTap, {
    super.key,
    this.warna,
  });
  final IconData ikon;
  final String keterangan;
  final VoidCallback? onTap;
  final Color? warna;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 4),
    child: IconButton(
      tooltip: keterangan,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: K.accent.withValues(alpha: .14),
        fixedSize: const Size(40, 40),
      ),
      icon: Icon(ikon, size: 19, color: warna ?? K.accent),
    ),
  );
}

/// Panel "Membalas …" / "Edit pesan" di atas kolom tulis.
class ChatBalasBar extends StatelessWidget {
  const ChatBalasBar({
    super.key,
    required this.judul,
    required this.cuplikan,
    required this.onBatal,
    this.ikon = KyoraIcons.reply,
  });
  final String judul, cuplikan;
  final VoidCallback onBatal;
  final IconData ikon;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
    decoration: BoxDecoration(
      color: K.accent.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: K.accent.withValues(alpha: .22),
          child: Icon(ikon, size: 15, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (cuplikan.isNotEmpty)
                Text(
                  cuplikan,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 11),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Batal',
          onPressed: onBatal,
          icon: const Icon(KyoraIcons.close, size: 17),
        ),
      ],
    ),
  );
}

/// Dekorasi kolom teks yang menyatu dengan dock.
InputDecoration dekorasiChat(String petunjuk) => InputDecoration(
  hintText: petunjuk,
  counterText: '',
  isDense: true,
  filled: false,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
);
