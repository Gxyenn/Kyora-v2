import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../state/kyroom_session.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'avatar_frame.dart';
import 'chat_ui.dart';
import 'common.dart';
import 'warna_nama.dart';

/// Popup chat Kyroom mengambang 340×292, bisa diseret dari pegangan/
/// judul (ketuk dua kali kembali ke bawah), tanpa scrim — video, avatar,
/// dan lemparan emote di atasnya tetap terlihat (port `PopupChatKyroom`).
class PopupChatKyroom extends StatefulWidget {
  const PopupChatKyroom({
    super.key,
    required this.sesi,
    required this.area,
    required this.atasAman,
    required this.bawahAman,
  });

  final KyroomSession sesi;

  /// Ukuran area room tempat popup boleh bergerak.
  final Size area;
  final double atasAman;
  final double bawahAman;

  @override
  State<PopupChatKyroom> createState() => _PopupChatKyroomState();
}

class _PopupChatKyroomState extends State<PopupChatKyroom> {
  final _teks = TextEditingController();
  final _gulir = ScrollController();
  bool _mengirim = false;
  String _galat = '';
  int _jumlahTerakhir = 0;

  KyroomSession get sesi => widget.sesi;

  @override
  void initState() {
    super.initState();
    sesi.addListener(_berubah);
    _jumlahTerakhir = sesi.pesanChat.length;
    WidgetsBinding.instance.addPostFrameCallback((_) => _keBawah());
  }

  @override
  void dispose() {
    sesi.removeListener(_berubah);
    _teks.dispose();
    _gulir.dispose();
    super.dispose();
  }

  void _berubah() {
    if (!mounted) return;
    if (sesi.pesanChat.length != _jumlahTerakhir) {
      _jumlahTerakhir = sesi.pesanChat.length;
      WidgetsBinding.instance.addPostFrameCallback((_) => _keBawah());
    }
    setState(() {});
  }

  void _keBawah() {
    if (_gulir.hasClients) {
      _gulir.animateTo(
        _gulir.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _kirim() async {
    final isi = _teks.text.trim();
    if (isi.isEmpty || _mengirim) return;
    setState(() {
      _mengirim = true;
      _galat = '';
    });
    try {
      await sesi.kirimChat(isi);
      if (mounted) _teks.clear();
    } catch (e) {
      if (mounted) setState(() => _galat = friendlyError(e));
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = sesi.room;
    if (room == null) return const SizedBox.shrink();
    final lebar = math.min(lebarPopupChatKyroom, widget.area.width - 32);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final dasar = Offset(
      (widget.area.width - lebar) / 2,
      widget.area.height - tinggiPopupChatKyroom - widget.bawahAman - 12,
    );
    return Transform.translate(
      offset: Offset(sesi.geserChat.dx, keyboard ? 0 : sesi.geserChat.dy),
      child: Container(
        width: lebar,
        height: tinggiPopupChatKyroom,
        decoration: BoxDecoration(
          color: K.sheetSurface,
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: () => setState(() => sesi.geserChat = Offset.zero),
              onPanUpdate: (d) {
                setState(() {
                  sesi.geserChat = clampGeserDalamLayar(
                    sesi.geserChat + d.delta,
                    dasar: dasar,
                    ukuran: Size(lebar, tinggiPopupChatKyroom),
                    layar: widget.area,
                    atas: widget.atasAman,
                    bawah: widget.bawahAman,
                  );
                });
              },
              child: Column(
                children: [
                  const KyoraDragHandle(),
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: K.secondary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          KyoraIcons.forum,
                          color: K.accent,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Row(
                          children: [
                            const Text(
                              'Room chat',
                              style: TextStyle(
                                color: K.text,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '· ${room.anggota.length} people',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _TombolBulatPopup(
                        ikon: KyoraIcons.close,
                        label: 'Close',
                        warnaIkon: K.accent,
                        onTap: () => sesi.aturChatTerbuka(false),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: sesi.pesanChat.isEmpty
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(KyoraIcons.forum, color: K.accent, size: 20),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: Text(
                            'No messages yet. Say hi.',
                            style: TextStyle(
                              color: K.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: _gulir,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      itemCount: sesi.pesanChat.length,
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _BarisPesanKyroom(sesi.pesanChat[i]),
                      ),
                    ),
            ),
            if (_galat.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _galat,
                  style: const TextStyle(
                    color: K.rose,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _teks,
                    maxLength: 240,
                    maxLines: 2,
                    minLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _kirim(),
                    onChanged: (_) {
                      if (_galat.isNotEmpty) setState(() => _galat = '');
                      setState(() {});
                    },
                    decoration: InputDecoration(
                      hintText: 'Write a message',
                      counterText: '',
                      filled: true,
                      fillColor: K.kolomPopup,
                      isDense: true,
                      constraints: const BoxConstraints(minHeight: 46),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    style: const TextStyle(color: K.text, fontSize: 12.5),
                  ),
                ),
                const SizedBox(width: 8),
                Builder(
                  builder: (context) {
                    final boleh = _teks.text.trim().isNotEmpty && !_mengirim;
                    return GestureDetector(
                      onTap: boleh ? _kirim : null,
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: boleh ? K.primaryBrush : null,
                          color: boleh ? null : K.secondary,
                        ),
                        child: Icon(
                          KyoraIcons.send,
                          size: 19,
                          color: boleh
                              ? Colors.white
                              : K.accent.withValues(alpha: .55),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BarisPesanKyroom extends StatelessWidget {
  const _BarisPesanKyroom(this.p);
  final KyroomMessage p;

  String get _jam {
    if (p.waktu <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(p.waktu);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (p.saya) {
      // Pengecualian keputusan owner: bubble pesan sendiri tetap beda
      // warna (aksen) dari pesan orang lain.
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 260),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: dekorasiGelembung(dariAku: true, kyroom: true),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                p.teks,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (_jam.isNotEmpty)
                Text(
                  _jam,
                  style: TextStyle(
                    color: K.text.withValues(alpha: .7),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 40,
          child: Center(
            child: FramedAvatar(
              url: p.avatarUrl,
              size: 28,
              frameId: p.bingkai,
              userId: p.dari,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: NamaWarna(
                      p.nama,
                      id: idWarnaNama(p.bingkai),
                      cadangan: K.accent,
                      ukuran: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_jam.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      _jam,
                      style: const TextStyle(
                        color: K.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Container(
                constraints: const BoxConstraints(maxWidth: 250),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: dekorasiGelembung(dariAku: false, kyroom: true),
                child: Text(
                  p.teks,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TombolBulatPopup extends StatelessWidget {
  const _TombolBulatPopup({
    required this.ikon,
    required this.label,
    required this.onTap,
    this.warnaIkon,
    this.aktif = false,
  });
  final IconData ikon;
  final String label;
  final VoidCallback onTap;
  final Color? warnaIkon;
  final bool aktif;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: aktif ? K.rose.withValues(alpha: .2) : K.secondary,
        ),
        child: Icon(
          ikon,
          size: 18,
          color: warnaIkon ?? (aktif ? K.rose : K.text),
        ),
      ),
    ),
  );
}

/// Popup anggota Kyroom: header avatar+nama+senyap-untuk-saya+X, grid
/// emote lempar, dan kontrol host (port `PopupAnggotaKyroom` Kotlin).
/// Satu gaya popup untuk semua popup Kyroom: sheet bawah dengan pegangan,
/// naik mengikuti keyboard.
Future<T?> sheetKyroom<T>(BuildContext context, WidgetBuilder builder) =>
    showSheetHalus<T>(
      context: konteksDialogKyora(context),
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: builder(sheet),
      ),
    );

/// Isi sheet Kyroom: judul, keterangan atau isian, lalu satu tombol utama.
class IsiSheetKyroom extends StatelessWidget {
  const IsiSheetKyroom({
    super.key,
    required this.judul,
    required this.anak,
    required this.label,
    required this.onTap,
    this.bahaya = false,
  });
  final String judul, label;
  final Widget anak;
  final VoidCallback onTap;
  final bool bahaya;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            judul,
            style: const TextStyle(
              color: K.text,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          anak,
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: bahaya ? K.rose : K.accent,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(label),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    ),
  );
}

Future<void> tampilPopupAnggotaKyroom(
  BuildContext context, {
  required KyroomSession sesi,
  required KyroomMember target,
}) {
  return sheetKyroom<void>(
    context,
    (dialogContext) => ListenableBuilder(
      listenable: sesi,
      builder: (context, _) {
        final room = sesi.room;
        final kini = room?.anggota.where((a) => a.id == target.id).firstOrNull;
        if (room == null || kini == null) {
          return const SizedBox.shrink();
        }
        final disenyapkan = sesi.suara?.senyap.contains(kini.id) ?? false;
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Center(
                          child: FramedAvatar(
                            url: kini.avatarUrl,
                            size: 32,
                            frameId: kini.bingkai,
                            userId: kini.id,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            NamaWarna(
                              kini.nama,
                              id: idWarnaNama(kini.bingkai),
                              cadangan: K.text,
                              ukuran: 15,
                              fontWeight: FontWeight.w700,
                            ),
                            Text(
                              kini.dibisukan
                                  ? 'Muted by host'
                                  : disenyapkan
                                  ? 'Muted for you'
                                  : kini.bisu
                                  ? 'Mic off'
                                  : 'In room',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: kini.dibisukan || disenyapkan
                                    ? K.rose
                                    : K.muted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _TombolBulatPopup(
                        ikon: disenyapkan
                            ? KyoraIcons.volumeOff
                            : KyoraIcons.volumeUp,
                        label: disenyapkan ? 'Unmute for me' : 'Mute for me',
                        aktif: disenyapkan,
                        onTap: () => sesi.aturSenyap(kini.id, !disenyapkan),
                      ),
                      const SizedBox(width: 8),
                      _TombolBulatPopup(
                        ikon: KyoraIcons.close,
                        label: 'Close',
                        onTap: () => Navigator.pop(dialogContext),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Throw emote',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.15,
                    children: [
                      for (final e in daftarEmoteKyroom)
                        Material(
                          color: K.surface,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () async {
                              Navigator.pop(dialogContext);
                              try {
                                await sesi.lemparEmote(kini.id, e.kode);
                              } catch (err) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(friendlyError(err))),
                                  );
                                }
                              }
                            },
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                GambarEmoteKyroom(e.kode, ukuran: 24),
                                const SizedBox(height: 4),
                                Text(
                                  e.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: K.muted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (room.sayaHost) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Host controls',
                      style: TextStyle(
                        color: K.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _BarisAksiIkon(
                      ikon: kini.dibisukan ? Icons.mic : Icons.mic_off,
                      teks: kini.dibisukan
                          ? 'Allow to speak'
                          : 'Mute for everyone',
                      warna: kini.dibisukan ? K.text : K.rose,
                      onTap: () async {
                        Navigator.pop(dialogContext);
                        try {
                          await sesi.aksiHost(
                            kini.id,
                            kini.dibisukan ? 'izinkan' : 'bisukan',
                          );
                        } catch (_) {}
                      },
                    ),
                    const SizedBox(height: 8),
                    _BarisAksiIkon(
                      ikon: KyoraIcons.logout,
                      teks: 'Remove from room',
                      warna: K.rose,
                      onTap: () async {
                        Navigator.pop(dialogContext);
                        try {
                          await sesi.aksiHost(kini.id, 'keluarkan');
                        } catch (_) {}
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _BarisAksiIkon extends StatelessWidget {
  const _BarisAksiIkon({
    required this.ikon,
    required this.teks,
    required this.warna,
    required this.onTap,
  });
  final IconData ikon;
  final String teks;
  final Color warna;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(ikon, size: 19, color: warna),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                teks,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: warna,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Lapisan proyektil emote: terbang melengkung dari avatar pengirim ke
/// avatar tujuan, lalu cincin benturan + percikan (port
/// `LapisanLemparEmote`/`ProyektilEmote` Kotlin).
class LapisanLemparEmote extends StatelessWidget {
  const LapisanLemparEmote({
    super.key,
    required this.emoteAktif,
    required this.posisiAvatar,
    required this.ukuranLayar,
  });

  final List<EmoteAktifKyroom> emoteAktif;

  /// id anggota -> pusat avatar relatif area room.
  final Map<String, Offset> posisiAvatar;
  final Size ukuranLayar;

  @override
  Widget build(BuildContext context) {
    if (emoteAktif.isEmpty || ukuranLayar.isEmpty) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: Stack(
        children: [
          for (final ev in emoteAktif)
            if (posisiAvatar[ev.emote.ke] != null)
              _ProyektilEmote(
                key: ValueKey(ev.emote.n),
                ev: ev,
                asal:
                    posisiAvatar[ev.emote.dari] ??
                    Offset(ukuranLayar.width / 2, ukuranLayar.height * .85),
                tujuan: posisiAvatar[ev.emote.ke]!,
              ),
        ],
      ),
    );
  }
}

class _ProyektilEmote extends StatelessWidget {
  const _ProyektilEmote({
    super.key,
    required this.ev,
    required this.asal,
    required this.tujuan,
  });
  final EmoteAktifKyroom ev;
  final Offset asal;
  final Offset tujuan;

  @override
  Widget build(BuildContext context) {
    final item = cariEmoteKyroom(ev.emote.kode);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1150),
      builder: (context, p, _) {
        const batasTerbang = .48;
        if (p < batasTerbang) {
          final t = (p / batasTerbang).clamp(0.0, 1.0);
          final u = 1 - t;
          final kontrol = Offset(
            (asal.dx + tujuan.dx) / 2,
            math.min(asal.dy, tujuan.dy) - 105,
          );
          final x =
              u * u * asal.dx + 2 * u * t * kontrol.dx + t * t * tujuan.dx;
          final y =
              u * u * asal.dy + 2 * u * t * kontrol.dy + t * t * tujuan.dy;
          final skala = .85 + .45 * math.sin(t * math.pi);
          return Positioned(
            left: x - 20,
            top: y - 20,
            child: Transform.rotate(
              angle: t * 520 * math.pi / 180,
              child: Transform.scale(
                scale: skala,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: GambarEmoteKyroom(item.kode, ukuran: 34),
                  ),
                ),
              ),
            ),
          );
        }
        final t = ((p - batasTerbang) / (1 - batasTerbang)).clamp(0.0, 1.0);
        final alpha = (1 - t).clamp(0.0, 1.0);
        final skala = 1 + .55 * (1 - (1 - t) * (1 - t));
        return Stack(
          children: [
            Positioned(
              left: tujuan.dx - 56,
              top: tujuan.dy - 56,
              child: CustomPaint(
                size: const Size.square(112),
                painter: _PelukisBenturan(item.warna, t, alpha),
              ),
            ),
            Positioned(
              left: tujuan.dx - 20,
              top: tujuan.dy - 20,
              child: Opacity(
                opacity: alpha,
                child: Transform.scale(
                  scale: skala,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: GambarEmoteKyroom(item.kode, ukuran: 36),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PelukisBenturan extends CustomPainter {
  const _PelukisBenturan(this.warna, this.t, this.alpha);
  final Color warna;
  final double t;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = Offset(size.width / 2, size.height / 2);
    final radiusMaks = size.shortestSide / 2;
    canvas.drawCircle(
      pusat,
      radiusMaks * (.35 + .65 * t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * (1 - t * .5)
        ..color = warna.withValues(alpha: alpha * .65),
    );
    for (var i = 0; i < 7; i++) {
      final sudut = i * (2 * math.pi / 7) + .3;
      final jarak = radiusMaks * (.25 + .72 * t);
      canvas.drawCircle(
        pusat + Offset(math.cos(sudut) * jarak, math.sin(sudut) * jarak),
        4.2 * (1 - t * .65),
        Paint()..color = warna.withValues(alpha: alpha * .9),
      );
    }
  }

  @override
  bool shouldRepaint(_PelukisBenturan old) =>
      old.warna != warna || old.t != t || old.alpha != alpha;
}

class ItemEmoteKyroom {
  const ItemEmoteKyroom(this.kode, this.label, this.warna);
  final String kode, label;
  final Color warna;
}

const List<ItemEmoteKyroom> daftarEmoteKyroom = [
  ItemEmoteKyroom('tomat', 'Tomat', Color(0xFFEF4444)),
  ItemEmoteKyroom('hati', 'Hati', Color(0xFFF43F5E)),
  ItemEmoteKyroom('kue', 'Kue', Color(0xFFF5B301)),
  ItemEmoteKyroom('bunga', 'Bunga', Color(0xFFEC4899)),
  ItemEmoteKyroom('salju', 'Salju', Color(0xFF38BDF8)),
  ItemEmoteKyroom('api', 'Api', Color(0xFFF97316)),
  ItemEmoteKyroom('bintang', 'Bintang', Color(0xFFFACC15)),
  ItemEmoteKyroom('petir', 'Petir', Color(0xFFA855F7)),
];

class EmoteKyroomPainter extends CustomPainter {
  const EmoteKyroomPainter(this.kode, this.warna);
  final String kode;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = warna;
    final hi = Paint()..color = Colors.white.withValues(alpha: .75);
    switch (kode) {
      case 'tomat':
        canvas.drawCircle(Offset(w * .5, h * .58), w * .36, fill);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * .5, h * .24),
            width: w * .38,
            height: h * .14,
          ),
          Paint()..color = const Color(0xFF22C55E),
        );
      case 'hati':
        canvas.drawCircle(Offset(w * .34, h * .38), w * .22, fill);
        canvas.drawCircle(Offset(w * .66, h * .38), w * .22, fill);
        canvas.drawPath(
          Path()
            ..moveTo(w * .14, h * .46)
            ..lineTo(w * .86, h * .46)
            ..lineTo(w * .5, h * .86)
            ..close(),
          fill,
        );
      case 'kue':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * .16, h * .44, w * .68, h * .40),
            const Radius.circular(6),
          ),
          fill,
        );
        canvas.drawRect(Rect.fromLTWH(w * .45, h * .20, w * .10, h * .24), hi);
        canvas.drawCircle(
          Offset(w * .5, h * .16),
          w * .08,
          Paint()..color = const Color(0xFFF97316),
        );
      case 'bunga':
        for (var i = 0; i < 5; i++) {
          final dx = i == 0
              ? 1.0
              : (i == 1 ? .31 : (i == 2 ? -.81 : (i == 3 ? -.81 : .31)));
          final dy = i == 0
              ? 0.0
              : (i == 1 ? .95 : (i == 2 ? .59 : (i == 3 ? -.59 : -.95)));
          canvas.drawCircle(
            Offset(w * .5 + w * .24 * dx, h * .5 + h * .24 * dy),
            w * .17,
            fill,
          );
        }
        canvas.drawCircle(
          Offset(w * .5, h * .5),
          w * .13,
          Paint()..color = const Color(0xFFFEF08A),
        );
      case 'salju':
        final p = Paint()
          ..color = warna
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(w * .5, h * .14), Offset(w * .5, h * .86), p);
        canvas.drawLine(Offset(w * .14, h * .5), Offset(w * .86, h * .5), p);
        canvas.drawLine(Offset(w * .24, h * .24), Offset(w * .76, h * .76), p);
        canvas.drawLine(Offset(w * .76, h * .24), Offset(w * .24, h * .76), p);
      case 'api':
        canvas.drawPath(
          Path()
            ..moveTo(w * .5, h * .12)
            ..quadraticBezierTo(w * .86, h * .46, w * .72, h * .82)
            ..quadraticBezierTo(w * .5, h * .94, w * .28, h * .82)
            ..quadraticBezierTo(w * .14, h * .46, w * .5, h * .12)
            ..close(),
          fill,
        );
        canvas.drawCircle(
          Offset(w * .5, h * .66),
          w * .16,
          Paint()..color = const Color(0xFFFEF08A),
        );
      case 'bintang':
        canvas.drawPath(
          Path()
            ..moveTo(w * .5, h * .10)
            ..lineTo(w * .62, h * .38)
            ..lineTo(w * .90, h * .50)
            ..lineTo(w * .62, h * .62)
            ..lineTo(w * .50, h * .90)
            ..lineTo(w * .38, h * .62)
            ..lineTo(w * .10, h * .50)
            ..lineTo(w * .38, h * .38)
            ..close(),
          fill,
        );
      default: // petir
        canvas.drawPath(
          Path()
            ..moveTo(w * .58, h * .10)
            ..lineTo(w * .24, h * .54)
            ..lineTo(w * .48, h * .54)
            ..lineTo(w * .40, h * .90)
            ..lineTo(w * .76, h * .44)
            ..lineTo(w * .52, h * .44)
            ..close(),
          fill,
        );
    }
  }

  @override
  bool shouldRepaint(EmoteKyroomPainter old) =>
      old.kode != kode || old.warna != warna;
}

/// Gambar satu emote Kyroom.
class GambarEmoteKyroom extends StatelessWidget {
  const GambarEmoteKyroom(this.kode, {super.key, this.ukuran = 34});
  final String kode;
  final double ukuran;
  @override
  Widget build(BuildContext context) {
    final item =
        daftarEmoteKyroom.where((e) => e.kode == kode).firstOrNull ??
        daftarEmoteKyroom.first;
    return CustomPaint(
      size: Size.square(ukuran),
      painter: EmoteKyroomPainter(item.kode, item.warna),
    );
  }
}

ItemEmoteKyroom cariEmoteKyroom(String kode) =>
    daftarEmoteKyroom.where((e) => e.kode == kode).firstOrNull ??
    daftarEmoteKyroom.first;
