import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Komponen chat Kyora — satu bahasa visual untuk chat global, DM, clan,
/// Clan Hall, Kyroom, catur, dan komentar.
///
/// Latar chat = gradasi dasar `KyoraBackdrop` di `main.dart` + glow aksen
/// lembut di sepertiga atas ([GlowChat], maks [K.glowChatMaks] = 10%,
/// DESIGN.md §2 Backgrounds); layar chat cukup `Scaffold` transparan.
/// Fitur tema obrolan (katalog bubble/backdrop per pengguna) sedang
/// dimatikan atas permintaan owner — warna gelembung/bar/input semuanya
/// dari token [K] yang tenang: gelembung sendiri aksen transparan,
/// gelembung lain kaca putih tipis, bar input permukaan sheet solid.

/// Sudut gelembung: ekor kecil di sisi pengirim.
BorderRadius sudutGelembung(bool dariAku) => BorderRadius.only(
  topLeft: Radius.circular(dariAku ? 22 : 6),
  topRight: const Radius.circular(22),
  bottomLeft: const Radius.circular(22),
  bottomRight: Radius.circular(dariAku ? 6 : 22),
);

/// Glow aksen latar chat (DESIGN.md §2): radial lembut di sepertiga atas,
/// alpha puncak [K.glowChatMaks] (10%) memudar ke transparan di atas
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
                K.accent.withValues(alpha: K.glowChatMaks),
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

/// Dekorasi gelembung chat standar (global/DM/clan/Kyroom/catur): isian
/// datar dari token kaca — sendiri [K.chatBubbleSendiri] (aksen 20%),
/// lain [K.chatBubbleLain] (= KacaTipis), sorot [K.tagIsi]. Tanpa
/// gradien kilap, blur, atau garis tepi (DESIGN.md §2 Glass).
BoxDecoration dekorasiGelembung({required bool dariAku, bool sorot = false}) =>
    BoxDecoration(
      color: sorot
          ? K.tagIsi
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    // Dock melayang = permukaan solid sheet/navbar (DESIGN.md §2/§7),
    // tanpa tint aksen.
    decoration: BoxDecoration(
      color: K.chatBar,
      borderRadius: BorderRadius.circular(28),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 4)),
      ],
    ),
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
          backgroundColor: K.chatAksiIsi,
          disabledBackgroundColor: K.chatAksiIsi,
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
      backgroundColor: const WidgetStatePropertyAll(K.sheetSurface),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    menuChildren: [
      for (final a in aksi)
        MenuItemButton(
          leadingIcon: Icon(a.ikon, size: K.ikonMenu, color: K.accent),
          onPressed: a.onTap,
          child: Text(a.label, style: const TextStyle(color: K.text)),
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
              gradient: aktif ? K.primaryBrush : null,
              color: aktif ? null : K.chatAksiIsi,
              shape: BoxShape.circle,
            ),
            child: mengirim
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : labelTunggu != null
                ? Text(
                    labelTunggu!,
                    style: TextStyle(
                      color: aktif
                          ? Colors.white
                          : K.accent.withValues(alpha: .55),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Icon(
                    KyoraIcons.send,
                    size: K.ikonMenu - 1,
                    // Ikon kirim nonaktif: aksen 55% (DESIGN.md §2).
                    color: aktif
                        ? Colors.white
                        : K.accent.withValues(alpha: .55),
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
      color: K.chatBalasIsi,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: K.accent.withValues(alpha: .18),
          child: Icon(ikon, size: 15, color: K.accent),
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
                style: const TextStyle(
                  color: K.text,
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

/// Dekorasi kolom teks yang menyatu dengan dock.
InputDecoration dekorasiChat(String petunjuk) => InputDecoration(
  hintText: petunjuk,
  hintStyle: const TextStyle(color: K.muted),
  counterText: '',
  isDense: true,
  filled: false,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
);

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
                style: TextStyle(
                  color: K.text,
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
