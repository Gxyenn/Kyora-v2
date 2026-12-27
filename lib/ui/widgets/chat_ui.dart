import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'kyora_surface.dart';

/// Komponen chat Kyora — satu bahasa visual untuk chat global, DM, clan,
/// Clan Hall, Kyroom, catur, dan komentar.
///
/// Latar chat = gradasi dasar `KyoraBackdrop` di `main.dart` + glow aksen
/// lembut di sepertiga atas ([GlowChat], maks [K.glowMaks] = 8%);
/// layar chat cukup `Scaffold` transparan. Tanpa tema obrolan (keputusan
/// owner): gelembung sendiri [K.accent] + teks [K.onAccent], gelembung
/// lain [K.surface1], tanpa blur per pesan (skill §11), bar input
/// permukaan bar (blur hanya di bar/modal).

/// Sudut gelembung: ekor kecil di sisi pengirim.
BorderRadius sudutGelembung(bool dariAku) => BorderRadius.only(
  topLeft: Radius.circular(dariAku ? 22 : 6),
  topRight: const Radius.circular(22),
  bottomLeft: const Radius.circular(22),
  bottomRight: Radius.circular(dariAku ? 6 : 22),
);

/// Glow aksen latar chat (DESIGN.md §2): radial lembut di sepertiga atas,
/// alpha puncak [K.glowMaks] (8%) memudar ke transparan di atas
/// gradasi dasar. Bungkus isi layar chat; tidak menangkap sentuhan.
class GlowChat extends StatelessWidget {
  const GlowChat({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -1.15),
              radius: 1.1,
              colors: [
                K.accent.withValues(alpha: K.glowMaks),
                K.accent.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

/// Dekorasi gelembung chat standar (global/DM/clan/Kyroom/catur, skill
/// §11): sendiri [K.accent] solid (teks/ikon di atasnya [K.onAccent]),
/// lain [K.surface1], sorot [K.accentTint]. Tanpa gradien, blur per
/// pesan, atau garis tepi.
BoxDecoration dekorasiGelembung({required bool dariAku, bool sorot = false}) =>
    BoxDecoration(
      color: sorot
          ? K.accentTint
          : dariAku
          ? K.chatBubbleSendiri
          : K.chatBubbleLain,
      borderRadius: sudutGelembung(dariAku),
    );

/// Kapsul melayang tempat lampiran, kutipan, dan kolom tulis.
class ChatDock extends StatelessWidget {
  const ChatDock({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => KyoraSurface(
    // Dock melayang = permukaan bar (blur + hairline, fallback Basic solid).
    level: KyoraSurfaceLevel.bar,
    borderRadius: BorderRadius.circular(K.radiusPopup),
    padding: const EdgeInsets.all(6),
    child: Column(mainAxisSize: MainAxisSize.min, children: children),
  );
}

/// Tombol aksi di bar input chat (stiker/foto/gift/polling/lompat):
/// lingkaran netral, ikon [K.ikonMenu], area sentuh mengikuti
/// [KyoraDimens.chatTombolIkon] (36dp kompak, 40dp standar).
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
  Widget build(BuildContext context) {
    final ukuran = KyoraDimensScope.of(context).chatTombolIkon;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: IconButton(
        tooltip: keterangan,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: K.surface2,
          disabledBackgroundColor: K.surface2,
          // Ikon chat selalu aksen (DESIGN.md §2); nonaktif 55%.
          foregroundColor: warna ?? K.accent,
          disabledForegroundColor: K.accent.withValues(alpha: .55),
          fixedSize: Size(ukuran, ukuran),
          minimumSize: Size(ukuran, ukuran),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(ikon, size: K.ikonMenu),
      ),
    );
  }
}

/// Satu pilihan di menu tombol +.
typedef AksiTambah = ({IconData ikon, String label, VoidCallback onTap});

/// Tombol + di bar input: diketuk memunculkan pilihan di atasnya.
class TombolTambahChat extends StatelessWidget {
  const TombolTambahChat({super.key, required this.aksi, this.aktif = true});
  final List<AksiTambah> aksi;
  final bool aktif;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    alignmentOffset: const Offset(0, 8),
    style: MenuStyle(
      backgroundColor: WidgetStatePropertyAll(K.modal),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    menuChildren: [
      for (final a in aksi)
        MenuItemButton(
          leadingIcon: Icon(a.ikon, size: K.ikonMenu, color: K.accent),
          onPressed: a.onTap,
          child: Text(a.label, style: KyoraTeks.judulBaris),
        ),
    ],
    builder: (context, menu, _) => TombolChat(
      KyoraIcons.plus,
      'Tambah',
      aktif ? () => menu.isOpen ? menu.close() : menu.open() : null,
    ),
  );
}

/// Tombol kirim chat: satu-satunya aksen berwarna di bar input.
/// [labelTunggu] menampilkan hitung mundur cooldown menggantikan ikon.
class TombolKirimChat extends StatelessWidget {
  const TombolKirimChat({
    super.key,
    required this.onTap,
    this.mengirim = false,
    this.labelTunggu,
    this.keterangan = 'Kirim pesan',
  });
  final VoidCallback? onTap;
  final bool mengirim;
  final String? labelTunggu;
  final String keterangan;

  @override
  Widget build(BuildContext context) {
    final aktif = onTap != null;
    return Semantics(
      button: true,
      enabled: aktif,
      label: keterangan,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: K.sentuhMin,
            height: K.sentuhMin,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: aktif ? K.accent : K.surface2,
              shape: BoxShape.circle,
            ),
            child: mengirim
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: K.onAccent,
                    ),
                  )
                : labelTunggu != null
                ? Text(
                    labelTunggu!,
                    style: TextStyle(
                      color: aktif
                          ? K.onAccent
                          : K.accent.withValues(alpha: .55),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Icon(
                    KyoraIcons.send,
                    size: K.ikonMenu - 1,
                    // Ikon kirim nonaktif: aksen 55% (DESIGN.md §2).
                    color: aktif ? K.onAccent : K.accent.withValues(alpha: .55),
                  ),
          ),
        ),
      ),
    );
  }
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
    padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
    decoration: BoxDecoration(
      color: K.accentTint,
      borderRadius: BorderRadius.circular(K.radiusBaris),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: K.accent,
          child: Icon(ikon, size: 15, color: K.onAccent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: K.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (cuplikan.isNotEmpty)
                Text(
                  cuplikan,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KyoraTeks.caption,
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Batal',
          onPressed: onBatal,
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 40),
            fixedSize: const Size(40, 40),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: K.accent,
          ),
          icon: const Icon(KyoraIcons.close, size: K.ikonKecil),
        ),
      ],
    ),
  );
}

/// Dekorasi kolom teks chat (skill §7.2): isian surface2, radius 14,
/// tinggi min 48, ring fokus aksen, kursor aksen (di [BarInputChat]).
InputDecoration dekorasiChat(String petunjuk) {
  OutlineInputBorder garis([Color? warna]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(K.radiusInput),
    borderSide: warna == null
        ? BorderSide.none
        : BorderSide(color: warna, width: 1.5),
  );
  return InputDecoration(
    hintText: petunjuk,
    hintStyle: TextStyle(color: K.textMuted, fontSize: 14),
    counterText: '',
    isDense: true,
    filled: true,
    fillColor: K.surface2,
    border: garis(),
    enabledBorder: garis(),
    focusedBorder: garis(K.accent),
    constraints: const BoxConstraints(minHeight: 48),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );
}

/// Bar input chat bersama: [atas] (panel balas/edit, chip foto, saran
/// mention) di atas baris [kiri] + kolom tulis + tombol kirim, semua di
/// dalam [ChatDock]. Aman di lebar 320dp & font besar: tombol kiri
/// menyusut mengikuti dimens kompak, kolom tulis selalu `Expanded`,
/// baris rata bawah saat teks multi-baris. Keyboard naik ditangani
/// `Scaffold` (resize) — bar ini cukup ditaruh di dasar kolom layar.
class BarInputChat extends StatelessWidget {
  const BarInputChat({
    super.key,
    required this.controller,
    required this.petunjuk,
    required this.onKirim,
    this.kiri = const [],
    this.atas = const [],
    this.focusNode,
    this.maxLength = 1000,
    this.maxLines = 4,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.mengirim = false,
    this.labelTunggu,
    this.kirimAktif = true,
  });

  final TextEditingController controller;
  final String petunjuk;
  final VoidCallback onKirim;

  /// Tombol aksi di kiri kolom tulis (stiker/foto/gift/polling).
  final List<Widget> kiri;

  /// Panel di atas baris input (balas/edit, foto terlampir, mention).
  final List<Widget> atas;
  final FocusNode? focusNode;
  final int maxLength;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final bool mengirim;
  final String? labelTunggu;
  final bool kirimAktif;

  @override
  Widget build(BuildContext context) {
    final dimens = KyoraDimensScope.of(context);
    return ChatDock(
      children: [
        ...atas,
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ...kiri,
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: maxLines,
                maxLength: maxLength,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: textInputAction,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                cursorColor: K.accentText,
                style: TextStyle(
                  color: K.textPrimary,
                  fontSize: dimens.chatInputSp,
                  height: dimens.chatInputLineHeight / dimens.chatInputSp,
                ),
                decoration: dekorasiChat(petunjuk),
              ),
            ),
            const SizedBox(width: 6),
            TombolKirimChat(
              onTap: kirimAktif && !mengirim && labelTunggu == null
                  ? onKirim
                  : null,
              mengirim: mengirim,
              labelTunggu: labelTunggu,
            ),
          ],
        ),
      ],
    );
  }
}
