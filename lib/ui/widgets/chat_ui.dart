import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Komponen chat Kyora — satu bahasa visual untuk chat global, DM, clan,
/// Clan Hall, Kyroom, catur, dan komentar.
///
/// Latar chat = latar Home/layar lain (`KyoraBackdrop` di `main.dart`:
/// gradasi netral + debu bintang); layar chat cukup `Scaffold` transparan.
/// Fitur tema obrolan (katalog bubble/backdrop per pengguna) sedang
/// dimatikan atas permintaan owner — warna gelembung/bar/input semuanya
/// dari token [K] yang tenang: gelembung sendiri dan lawan sama-sama
/// kaca putih tipis (Kyroom pengecualian), bar input permukaan sheet solid.

/// Sudut gelembung: ekor kecil di sisi pengirim.
BorderRadius sudutGelembung(bool dariAku) => BorderRadius.only(
  topLeft: Radius.circular(dariAku ? 26 : 8),
  topRight: const Radius.circular(26),
  bottomLeft: const Radius.circular(26),
  bottomRight: Radius.circular(dariAku ? 8 : 26),
);

/// Dekorasi gelembung chat standar (global/DM/clan/catur): kaca bergradasi
/// tanpa garis tepi. Pesan sendiri memakai warna yang sama dengan pesan
/// lawan — pembedanya posisi dan ekor sudut ([sudutGelembung]).
/// Pengecualian Kyroom ([kyroom] = true): pesan sendiri tetap aksen supaya
/// mudah dikenali di tengah daftar peserta room.
BoxDecoration dekorasiGelembung({
  required bool dariAku,
  bool sorot = false,
  bool kyroom = false,
}) => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: sorot
        ? [K.gold.withValues(alpha: .30), K.gold.withValues(alpha: .16)]
        : kyroom && dariAku
        ? [K.action.withValues(alpha: .55), K.action.withValues(alpha: .28)]
        : const [Color(0x22FFFFFF), Color(0x0DFFFFFF)],
  ),
  border: Border.all(color: K.hairlineSoft),
  borderRadius: sudutGelembung(dariAku),
);

/// Kapsul melayang tempat lampiran, kutipan, dan kolom tulis.
class ChatDock extends StatelessWidget {
  const ChatDock({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(7),
    decoration: BoxDecoration(
      // Pill dock: permukaan sheet solid + garis rambut, radius kartu besar.
      color: K.chatBar,
      borderRadius: BorderRadius.circular(32),
      border: Border.all(color: K.hairline),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 6)),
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
    this.latar,
  });
  final IconData ikon;
  final String keterangan;
  final VoidCallback? onTap;
  final Color? warna;

  /// Isian lingkaran; bawaan netral, aktif bisa ungu elektrik.
  final Color? latar;

  @override
  Widget build(BuildContext context) {
    final ukuran = KyoraDimensScope.of(context).chatTombolIkon;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: IconButton(
        tooltip: keterangan,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: latar ?? K.chatAksiIsi,
          disabledBackgroundColor: K.chatAksiIsi,
          foregroundColor: warna ?? K.secondaryText,
          disabledForegroundColor: K.muted,
          shape: const CircleBorder(),
          fixedSize: Size(ukuran, ukuran),
          minimumSize: Size(ukuran, ukuran),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(ikon, size: K.ikonMenu + 1),
      ),
    );
  }
}

/// Satu pilihan di menu tombol +.
typedef AksiTambah = ({IconData ikon, String label, VoidCallback onTap});

/// Tombol + di bar input: membuka/menutup panel lampiran di area
/// keyboard (lihat [PanelBawahChat]), bukan menu popup — popup lama
/// terhalang keyboard sehingga daftar lampiran tidak muncul.
class TombolTambahChat extends StatelessWidget {
  const TombolTambahChat({
    super.key,
    required this.onTap,
    this.aktif = true,
    this.terbuka = false,
  });
  final VoidCallback onTap;
  final bool aktif;

  /// Panel lampiran sedang terbuka: ikon + berputar jadi ×.
  final bool terbuka;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: terbuka ? 0.125 : 0,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240),
    curve: Curves.easeOutCubic,
    child: TombolChat(
      KyoraIcons.plus,
      terbuka ? 'Tutup lampiran' : 'Tambah',
      aktif ? onTap : null,
      warna: terbuka ? Colors.white : null,
      latar: terbuka ? K.action : null,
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(50),
          child: Container(
            width: 54,
            height: K.sentuhMin,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // CTA pill ungu elektrik saat siap kirim.
              gradient: aktif ? K.primaryBrush : null,
              color: aktif ? null : K.chatAksiIsi,
              borderRadius: BorderRadius.circular(50),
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
                      color: aktif ? Colors.white : K.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : Icon(
                    KyoraIcons.send,
                    size: K.ikonMenu,
                    color: aktif ? Colors.white : K.muted,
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
    margin: const EdgeInsets.only(bottom: 7),
    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
    decoration: BoxDecoration(
      color: K.chatBalasIsi,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: K.action,
          child: Icon(ikon, size: 16, color: Colors.white),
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
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (cuplikan.isNotEmpty)
                Text(
                  cuplikan,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 12.5),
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
            foregroundColor: K.secondaryText,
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
  hintStyle: const TextStyle(color: K.muted, fontSize: 15),
  counterText: '',
  isDense: true,
  filled: false,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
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
                  fontSize: dimens.chatInputSp + 0.5,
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

/// Geser pesan untuk membalas, meniru persis `ChatBubble` Kotlin
/// (`ChatCommon.kt`): jarak geser dibatasi [batasGeser]dp, balasan terpicu
/// saat dilepas melewati [ambang]×[batasGeser] (≈41dp — bukan 25% lebar
/// layar seperti `Dismissible` lama yang membuat pesan meluncur keluar
/// layar sebelum terpicu), gelembung hanya bergerak [faktorVisual]× jarak
/// geser, dan ikon balas muncul di celah luar gelembung membesar sampai
/// ambang. Kotlin tidak memakai haptic di sini. Snap-back dianimasikan
/// halus (Kotlin langsung reset; owner minta halus).
class GeserBalasChat extends StatefulWidget {
  const GeserBalasChat({
    super.key,
    required this.onBalas,
    required this.child,
    this.aktif = true,
  });

  static const double batasGeser = 92;
  static const double ambang = 0.45;
  static const double faktorVisual = 0.32;

  final VoidCallback onBalas;
  final Widget child;
  final bool aktif;

  @override
  State<GeserBalasChat> createState() => _GeserBalasChatState();
}

class _GeserBalasChatState extends State<GeserBalasChat>
    with SingleTickerProviderStateMixin {
  double _geser = 0;
  late final AnimationController _balik;
  Animation<double>? _animasiBalik;

  @override
  void initState() {
    super.initState();
    // Dibuat di initState, bukan lazy: dispose tidak boleh memicu
    // pembuatan AnimationController (lookup ancestor saat unmount).
    _balik = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
  }

  @override
  void dispose() {
    _balik.dispose();
    super.dispose();
  }

  void _snapBack() {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _geser = 0);
      return;
    }
    _animasiBalik = Tween<double>(begin: _geser, end: 0).animate(
      CurvedAnimation(parent: _balik, curve: Curves.easeOutCubic),
    )..addListener(() => setState(() => _geser = _animasiBalik!.value));
    _balik.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.aktif) return widget.child;
    final alfa = (_geser.abs() / GeserBalasChat.batasGeser).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _balik.stop(),
      onHorizontalDragUpdate: (d) => setState(
        () => _geser = (_geser + d.delta.dx).clamp(
          -GeserBalasChat.batasGeser,
          GeserBalasChat.batasGeser,
        ),
      ),
      onHorizontalDragEnd: (_) {
        if (_geser.abs() > GeserBalasChat.batasGeser * GeserBalasChat.ambang) {
          widget.onBalas();
        }
        _snapBack();
      },
      onHorizontalDragCancel: _snapBack,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (alfa > 0.04)
            Positioned(
              // Ikon duduk di LUAR gelembung mengisi celah yang terbuka.
              left: _geser > 0
                  ? -32 + _geser * GeserBalasChat.faktorVisual
                  : null,
              right: _geser < 0
                  ? -32 - _geser * GeserBalasChat.faktorVisual
                  : null,
              top: 0,
              bottom: 0,
              child: Center(
                child: Opacity(
                  opacity: math.min(alfa * 2, 1),
                  child: Transform.scale(
                    scale:
                        0.7 + 0.3 * math.min(alfa / GeserBalasChat.ambang, 1),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: K.primaryBrush,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        KyoraIcons.reply,
                        size: 17,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_geser * GeserBalasChat.faktorVisual, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

/// Isi panel bawah chat yang menggantikan area keyboard.
enum ModePanelChat { tutup, lampiran, stikerGif }

/// Keadaan panel bawah chat, port `rememberPanelStiker` Kotlin
/// (`ChatUi.kt`): panel bergantian tempat dengan keyboard — membuka panel
/// menurunkan keyboard, mengetuk kolom teks menaikkan keyboard lagi dan
/// panel bertahan sampai keyboard selesai naik. Tinggi panel mengikuti
/// tinggi keyboard terakhir (bersama semua layar chat), dibatasi
/// 180..min(320, 40% tinggi layar).
class PanelChatController extends ChangeNotifier {
  PanelChatController(this.focusNode) {
    focusNode.addListener(_fokusBerubah);
  }

  final FocusNode focusNode;
  ModePanelChat _mode = ModePanelChat.tutup;
  bool _menungguKeyboard = false;
  Timer? _timerKeyboard;

  /// Tinggi keyboard terakhir (tanpa navbar), dipakai bersama.
  static double _tinggiKeyboard = 280;

  ModePanelChat get mode => _mode;
  bool get terbuka => _mode != ModePanelChat.tutup;

  double tinggiPanel(double tinggiLayar) {
    final maks = (tinggiLayar * 0.40).clamp(180.0, 320.0);
    return _tinggiKeyboard.clamp(180.0, maks);
  }

  /// Catat tinggi keyboard penuh selagi panel tertutup (Kotlin: ime>200dp).
  void catatKeyboard(double inset) {
    if (!terbuka && inset > 200) _tinggiKeyboard = inset;
  }

  /// Buka panel [mode]: keyboard turun, panel naik menggantikannya.
  void buka(ModePanelChat mode) {
    _timerKeyboard?.cancel();
    _menungguKeyboard = false;
    _mode = mode;
    // Fokus dilepas supaya mengetuk kolom teks memunculkan keyboard lagi.
    focusNode.unfocus();
    notifyListeners();
  }

  /// Tombol panel yang sama diketuk lagi: kembali ke keyboard.
  void alih(ModePanelChat mode) => _mode == mode ? keKeyboard() : buka(mode);

  void tutup() {
    _timerKeyboard?.cancel();
    _menungguKeyboard = false;
    if (_mode == ModePanelChat.tutup) return;
    _mode = ModePanelChat.tutup;
    notifyListeners();
  }

  /// Kembali ke keyboard: panel bertahan sampai keyboard selesai naik
  /// (Kotlin menunggu 350ms) supaya bar input tidak melompat.
  void keKeyboard() {
    if (!terbuka || _menungguKeyboard) return;
    _menungguKeyboard = true;
    focusNode.requestFocus();
    _jadwalTutup();
  }

  void _fokusBerubah() {
    // Kolom teks diketuk saat panel terbuka: keyboard naik, panel menyusul
    // tutup setelah animasinya selesai.
    if (focusNode.hasFocus && terbuka && !_menungguKeyboard) {
      _menungguKeyboard = true;
      _jadwalTutup();
    }
  }

  void _jadwalTutup() {
    _timerKeyboard?.cancel();
    _timerKeyboard = Timer(const Duration(milliseconds: 350), () {
      _menungguKeyboard = false;
      _mode = ModePanelChat.tutup;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _timerKeyboard?.cancel();
    focusNode.removeListener(_fokusBerubah);
    super.dispose();
  }
}

/// Panel di bawah bar input yang menempati area keyboard: saat keyboard
/// turun panel tumbuh mengisi ruangnya (dan sebaliknya), jadi bar input
/// diam di tempat. Taruh tepat di bawah composer dalam kolom layar;
/// `Scaffold` tetap resize mengikuti keyboard.
class PanelBawahChat extends StatefulWidget {
  const PanelBawahChat({
    super.key,
    required this.controller,
    required this.lampiran,
    required this.stikerGif,
  });

  final PanelChatController controller;

  /// Pilihan tombol + (Stiker & GIF/Foto/Gift/polling).
  final List<AksiTambah> lampiran;

  /// Isi panel stiker/GIF (tab di dalamnya).
  final Widget stikerGif;

  @override
  State<PanelBawahChat> createState() => _PanelBawahChatState();
}

class _PanelBawahChatState extends State<PanelBawahChat>
    with WidgetsBindingObserver {
  // Isi terakhir dipertahankan selama animasi tutup.
  ModePanelChat _terakhir = ModePanelChat.lampiran;
  double _insetTerakhir = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Keyboard naik/turun mengubah metrik view; panel mengikuti inset-nya
  /// tiap frame supaya pertukaran keyboard↔panel mulus.
  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        // Inset mentah dari View: Scaffold menghapus viewInsets dari
        // MediaQuery body-nya (resize), jadi MediaQuery di sini selalu 0.
        final view = View.of(context);
        final inset = view.viewInsets.bottom / view.devicePixelRatio;
        controller.catatKeyboard(inset);
        final mode = controller.mode;
        if (mode != ModePanelChat.tutup) _terakhir = mode;
        final target = mode == ModePanelChat.tutup
            ? 0.0
            : controller.tinggiPanel(MediaQuery.of(context).size.height);
        // Panel mengisi sisa area keyboard: inset + tinggi panel tetap,
        // jadi pertukaran keyboard↔panel tidak menggeser bar input.
        final tinggi = (target - inset).clamp(0.0, target);
        final insetSebelumnya = _insetTerakhir;
        _insetTerakhir = inset;
        return PopScope(
          canPop: mode == ModePanelChat.tutup,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) controller.tutup();
          },
          child: AnimatedContainer(
            // Saat keyboard bergerak (atau baru selesai), tinggi mengikuti
            // inset tiap frame; animasi hanya untuk buka/tutup panel
            // tanpa keyboard terlibat.
            duration:
                inset == 0 &&
                    insetSebelumnya == 0 &&
                    !MediaQuery.disableAnimationsOf(context)
                ? const Duration(milliseconds: 260)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            height: tinggi,
            decoration: const BoxDecoration(
              color: K.sheetSurface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              border: Border(top: BorderSide(color: K.hairline)),
            ),
            clipBehavior: Clip.antiAlias,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: controller.tinggiPanel(
                  MediaQuery.of(context).size.height,
                ),
                child: SizedBox(
                  height: controller.tinggiPanel(
                    MediaQuery.of(context).size.height,
                  ),
                  child: _terakhir == ModePanelChat.lampiran
                      ? _PanelLampiran(aksi: widget.lampiran)
                      : widget.stikerGif,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Daftar lampiran tombol + di dalam panel bawah (bukan popup).
class _PanelLampiran extends StatelessWidget {
  const _PanelLampiran({required this.aksi});
  final List<AksiTambah> aksi;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
    children: [
      for (final a in aksi)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: K.kartuTipis,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: a.onTap,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: K.action.withValues(alpha: .22),
                      child: Icon(a.ikon, size: 22, color: K.accent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        a.label,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Icon(
                      KyoraIcons.chevronRight,
                      size: 18,
                      color: K.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
