import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/cache_swr.dart';
import '../../data/clan.dart';
import '../../data/suara_gacha.dart';
import '../../data/lencana_pengguna.dart';
import '../../data/media_upload.dart' show urlGif;
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/clan_gaya.dart';
import '../widgets/level.dart';
import '../widgets/warna_nama.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_ui.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/chat_extras.dart';
import '../widgets/clan_ui.dart';
import '../widgets/gacha_banner.dart';
import '../widgets/gacha_ui.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'clan_beranda.dart'
    show ClanSkeletonList, ClanStateCard, JudulKelola, KosongKelola;
import 'episode_open.dart';
import 'public_profile_screen.dart';

String _err(Object e) =>
    e is AppFailure ? e.message : 'Belum bisa memuat data clan. Coba lagi.';

String _clock(String iso) {
  if (iso.isEmpty) return '';
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return iso;
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Waktu relatif riwayat (`waktuRelatifIso` + `timeAgo` Kotlin): kosong =
/// baru saja, tak terbaca = 16 karakter pertama, >= 30 hari = tanggal.
String _relatif(String iso) {
  if (iso.trim().isEmpty) return 'baru saja';
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) {
    return (iso.length > 16 ? iso.substring(0, 16) : iso).replaceAll('T', ' ');
  }
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'baru saja';
  if (d.inHours < 1) return '${d.inMinutes} menit lalu';
  if (d.inDays < 1) return '${d.inHours} jam lalu';
  if (d.inDays < 30) return '${d.inDays} hari lalu';
  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${t.day} ${bulan[t.month - 1]} ${t.year}';
}

/// Dekorasi kartu kaca seragam: gradasi putih tipis, tanpa garis tepi.
BoxDecoration _dekorKaca([double radius = 22]) => BoxDecoration(
  borderRadius: BorderRadius.circular(radius),
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Colors.white.withValues(alpha: .07),
      Colors.white.withValues(alpha: .03),
    ],
  ),
);

/// Kolom isian seragam: tanpa garis tepi, isi putih tipis, radius 16.
InputDecoration _kolomIsian(String label) => InputDecoration(
  labelText: label,
  labelStyle: const TextStyle(color: K.muted, fontSize: 13),
  filled: true,
  fillColor: Colors.white.withValues(alpha: .05),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
    borderSide: BorderSide.none,
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
    borderSide: BorderSide.none,
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
    borderSide: BorderSide.none,
  ),
);

/// Tombol pil tint: aksen alpha .26 (atau latar lembut bila [lembut]),
/// bukan isian warna penuh.
Widget _tombolPil({
  required String label,
  IconData? ikon,
  bool lembut = false,
  required VoidCallback? onPressed,
}) {
  final gaya = FilledButton.styleFrom(
    backgroundColor: lembut
        ? Colors.white.withValues(alpha: .08)
        : K.accent.withValues(alpha: .26),
    foregroundColor: lembut ? K.secondaryText : Colors.white,
    disabledBackgroundColor: Colors.white.withValues(alpha: .05),
    disabledForegroundColor: K.muted,
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
  );
  return ikon == null
      ? FilledButton(style: gaya, onPressed: onPressed, child: Text(label))
      : FilledButton.icon(
          style: gaya,
          onPressed: onPressed,
          icon: Icon(ikon, size: 17),
          label: Text(label),
        );
}

/// Baris pilihan sheet: kartu kaca radius 22, ikon dalam kotak tint;
/// baris berbahaya memakai tint merah.
Widget _barisMenuSheet({
  required IconData ikon,
  required String label,
  bool bahaya = false,
  required VoidCallback onTap,
}) {
  final warna = bahaya ? K.rose : K.secondaryText;
  return Container(
    decoration: bahaya
        ? BoxDecoration(
            color: K.rose.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
          )
        : _dekorKaca(),
    child: InkWell(
      borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: warna.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              ),
              child: Icon(ikon, size: K.ikonAksi, color: warna),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: bahaya ? K.rose : K.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Chat Clan
// ---------------------------------------------------------------------------

/// Chip peran clan ringkas di baris identitas pesan — label/warna/ukuran
/// persis `RoleBadgeChip(ringkas = true)` Kotlin; member tidak ditampilkan.
Widget? _clanRoleChip(String role) {
  final (label, tint) = switch (role.toLowerCase()) {
    'leader' => ('Leader', const Color(0xFFF5C451)),
    'vice' => ('Vice Leader', const Color(0xFFA78BFA)),
    'admiral' => ('Admiral', const Color(0xFFFB923C)),
    'officer' => ('Officer', const Color(0xFF38BDF8)),
    _ => (null, null),
  };
  if (label == null || tint == null) return null;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: tint.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      label,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(color: tint, fontSize: 9.5, fontWeight: FontWeight.w700),
    ),
  );
}

class ClanChatScreen extends StatefulWidget {
  const ClanChatScreen({
    super.key,
    required this.clanId,
    required this.clanName,
    this.canModerate = false,
    this.tertanam = false,
  });
  final String clanId, clanName;
  final bool canModerate;

  /// true = tanpa Scaffold/AppBar, dipasang di dalam chat global.
  final bool tertanam;

  @override
  State<ClanChatScreen> createState() => _ClanChatScreenState();
}

class _ClanChatScreenState extends State<ClanChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  late final _panel = PanelChatController(_focus);
  final List<ClanChatMessage> _messages = [];

  final _keys = <String, GlobalKey>{};
  Timer? _timer;
  bool _loading = true, _sending = false, _mengunggah = false;
  String? _error, _highlight;
  int _online = 0;
  ClanChatMessage? _reply, _edit;
  XFile? _foto;

  @override
  void initState() {
    super.initState();
    // Cache-first: pesan clan terakhir langsung tampil, refresh latar
    // menggabungkannya per-id.
    final cache = context.read<AppState>().cloud.cacheClanChatPage(
      widget.clanId,
    );
    if (cache != null) {
      _messages.addAll(cache.items.reversed);
      _online = cache.onlineCount;
      _loading = _messages.isEmpty;
      if (_messages.isNotEmpty) _scrollBottom();
    }
    _load();
    _timer = Timer.periodic(const Duration(milliseconds: 3500), (_) => _poll());
  }

  bool get _dekatBawah =>
      !_scroll.hasClients ||
      _scroll.offset >= _scroll.position.maxScrollExtent - 240;

  List<ClanChatMessage> _gabung(List<ClanChatMessage> segarTerbalik) =>
      gabungPerId(
        _messages,
        segarTerbalik,
        id: (m) => m.id,
        sama: pesanClanSama,
      );

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    _panel.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final wasEmpty = _messages.isEmpty;
    setState(() {
      _loading = wasEmpty;
      _error = null;
    });
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
    try {
      final page = await cloud.clanChat(widget.clanId);
      if (!mounted || !cloud.ruangCacheSama(uid, generasi)) return;
      final gabung = _gabung(page.items.reversed.toList());
      final dekatBawah = _dekatBawah;
      setState(() {
        _messages
          ..clear()
          ..addAll(gabung);
        _online = page.onlineCount;
        _loading = false;
      });
      if (wasEmpty || dekatBawah) _scrollBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_messages.isEmpty) _error = _err(e);
        _loading = false;
      });
    }
  }

  Future<void> _poll() async {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
    try {
      // Muat ulang penuh seperti Kotlin: edit/hapus pesan orang lain ikut
      // terlihat, bukan hanya pesan baru. Merge per-id: baris tak berubah
      // tidak dibangun ulang, pesan baru muncul otomatis.
      final page = await cloud.clanChat(widget.clanId);
      if (!mounted || !cloud.ruangCacheSama(uid, generasi)) return;
      final fresh = _gabung(page.items.reversed.toList());
      final lastChanged =
          fresh.isNotEmpty &&
          (_messages.isEmpty || fresh.last.id != _messages.last.id);
      if (daftarIdentik(_messages, fresh) && page.onlineCount == _online) {
        return;
      }
      final dekatBawah = _dekatBawah;
      setState(() {
        _messages
          ..clear()
          ..addAll(fresh);
        _online = page.onlineCount;
        _loading = false;
        _error = null;
        if (_edit != null && fresh.every((m) => m.id != _edit!.id)) {
          _edit = null;
          _input.clear();
        }
      });
      // Hanya ikut turun bila memang sedang di dekat bawah; membaca
      // pesan lama tidak ditarik paksa.
      if (lastChanged && dekatBawah) _scrollBottom();
    } catch (_) {
      // Polling gagal sesaat tidak menutup layar.
    }
  }

  void _scrollBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final foto = _edit == null ? _foto : null;
    if ((text.isEmpty && foto == null) || _sending) return;
    final edit = _edit;
    if (edit != null && text == edit.caption.trim()) {
      // Tidak ada yang berubah: cukup tutup mode edit (persis Kotlin).
      _input.clear();
      setState(() => _edit = null);
      return;
    }
    setState(() {
      _sending = true;
      _mengunggah = foto != null;
    });
    String? fotoTerunggah;
    final cloud = context.read<AppState>().cloud;
    try {
      if (edit != null) {
        await cloud.editClanChat(widget.clanId, edit.id, text);
        if (!mounted) return;
        _input.clear();
        setState(() {
          _edit = null;
          final i = _messages.indexWhere((m) => m.id == edit.id);
          if (i >= 0) {
            _messages[i] = _messages[i].copyWith(
              body: edit.editedBody(text),
              edited: true,
            );
          }
        });
      } else {
        var body = text;
        if (foto != null) {
          final url = await uploadChatPhoto(
            context: context,
            file: foto,
            jenis: 'chat_clan',
          );
          fotoTerunggah = url;
          body = '#imgs $url${text.isEmpty ? '' : '\n$text'}';
        }
        await cloud.sendClanChat(
          widget.clanId,
          body,
          replyId: _reply?.id ?? '',
        );
        if (!mounted) return;
        _input.clear();
        setState(() {
          _reply = null;
          _foto = null;
        });
      }
      await _poll();
    } catch (e) {
      cloud.hapusDiLatar(fotoTerunggah);
      if (mounted) message(context, e);
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _mengunggah = false;
        });
      }
    }
  }

  Future<void> _lompatKe(String id) async {
    final target = _keys[id]?.currentContext;
    if (target == null) {
      message(
        context,
        const AppFailure('Pesan yang dibalas sudah tidak ada di daftar.'),
      );
      return;
    }
    setState(() => _highlight = id);
    await Scrollable.ensureVisible(target, alignment: .35, duration: K.motion);
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    if (mounted && _highlight == id) setState(() => _highlight = null);
  }

  String _pratinjauKutipan(ClanChatMessage m) {
    final asli = _messages.where((x) => x.id == m.replyId).firstOrNull;
    if (asli != null) {
      if (asli.isSticker) return 'Stiker';
      final teks = asli.caption;
      return teks.length > 60 ? teks.substring(0, 60) : teks;
    }
    return m.replyPreview.isEmpty ? 'Pesan' : m.replyPreview;
  }

  Future<void> _sendSticker(String url) async {
    try {
      await context.read<AppState>().cloud.sendClanChat(
        widget.clanId,
        '#stk $url',
        replyId: _reply?.id ?? '',
      );
      if (!mounted) return;
      setState(() => _reply = null);
      await _poll();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Future<void> _photo() async {
    final pick = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pick == null || !mounted) return;
    if (await pick.length() >= 5 * 1024 * 1024) {
      if (mounted) {
        message(
          context,
          const AppFailure('Foto harus di bawah 5 MB, jadi tidak dilampirkan.'),
        );
      }
      return;
    }
    setState(() => _foto = pick);
  }

  Future<void> _menu(ClanChatMessage m) async {
    final me = context.read<AppState>().user?.id;
    final mine = m.userId == me;
    final choice = await showSheetHalus<String>(
      context: context,
      backgroundColor: K.sheetSurface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              _barisMenuSheet(
                ikon: KyoraIcons.reply,
                label: 'Balas',
                onTap: () => Navigator.pop(sheet, 'reply'),
              ),
              _barisMenuSheet(
                ikon: KyoraIcons.person,
                label: 'Lihat profil ${m.name}',
                onTap: () => Navigator.pop(sheet, 'profile'),
              ),
              if ((m.isSticker && !mine) ||
                  (m.isPhoto &&
                      urlGif(
                        m.body
                            .trim()
                            .split('\n')
                            .first
                            .substring(6)
                            .split('|')
                            .first
                            .trim(),
                      )))
                _barisMenuSheet(
                  ikon: KyoraIcons.bookmarkBorder,
                  label: 'Simpan ke koleksi',
                  onTap: () => Navigator.pop(sheet, 'simpanStiker'),
                ),
              if (m.canEditBy(me))
                _barisMenuSheet(
                  ikon: KyoraIcons.edit,
                  label: 'Edit',
                  onTap: () => Navigator.pop(sheet, 'edit'),
                ),
              if (mine)
                _barisMenuSheet(
                  ikon: KyoraIcons.deleteSweep,
                  label: 'Hapus pesan',
                  bahaya: true,
                  onTap: () => Navigator.pop(sheet, 'delete'),
                ),
              if (!mine && widget.canModerate)
                _barisMenuSheet(
                  ikon: KyoraIcons.deleteSweep,
                  label: 'Hapus (moderasi)',
                  bahaya: true,
                  onTap: () => Navigator.pop(sheet, 'delete'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    try {
      if (choice == 'reply') {
        setState(() {
          _reply = m;
          _edit = null;
        });
      } else if (choice == 'edit') {
        setState(() {
          _panel.tutup();
          _edit = m;
          _reply = null;
          _input.text = m.caption;
          _input.selection = TextSelection.collapsed(
            offset: _input.text.length,
          );
        });
        _focus.requestFocus();
      } else if (choice == 'simpanStiker') {
        await cloud.stikerTambah(
          m.isSticker
              ? m.body.substring(5).trim()
              : m.body
                    .trim()
                    .split('\n')
                    .first
                    .substring(6)
                    .split('|')
                    .first
                    .trim(),
        );
        if (mounted) {
          message(context, const AppFailure('Disimpan ke koleksi.'));
        }
      } else if (choice == 'profile') {
        await openPage(context, PublicProfileScreen(userId: m.userId));
      } else if (choice == 'delete') {
        await cloud.deleteClanChat(widget.clanId, m.id);
        if (!mounted) return;
        setState(() {
          _messages.removeWhere((x) => x.id == m.id);
          if (_edit?.id == m.id) {
            _edit = null;
            _input.clear();
          }
        });
      }
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Widget _bubble(ClanChatMessage m) {
    final mine = m.userId == context.read<AppState>().user?.id;
    final isSticker = m.isSticker;
    final isPhoto = m.isPhoto;
    final photoUrl = isPhoto
        ? m.body.trim().split('\n').first.substring(6).split('|').first.trim()
        : '';
    final caption = m.caption;
    final centang = warnaCentang(
      developer: m.isDeveloper,
      admin: m.userRole == 'admin',
      tag: m.userTag,
      devTagStyle: m.devTagStyle,
      adminTagStyle: m.adminTagStyle,
    );
    final i = _messages.indexOf(m);
    final showAuthor = i <= 0 || _messages[i - 1].userId != m.userId;
    void profil() => openPage(context, PublicProfileScreen(userId: m.userId));
    Widget gambar(String url, double sisi, BoxFit fit) => ClipRRect(
      borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
      child: Image.network(
        resolveMediaUrl(url),
        width: sisi,
        height: sisi,
        fit: fit,
        errorBuilder: (_, _, _) => SizedBox(
          width: sisi,
          height: sisi,
          child: const Icon(KyoraIcons.brokenImage, color: K.muted),
        ),
      ),
    );

    final card = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * .72,
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: dekorasiGelembung(dariAku: mine, sorot: _highlight == m.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m.replyId.isNotEmpty)
            GestureDetector(
              onTap: () => _lompatKe(m.replyId),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: K.panelIsi,
                  borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Kosmetik warna nama pengirim asal, seperti gelembung
                    // utama; pesan asal tak ada di daftar -> aksen polos.
                    NamaWarna(
                      m.replyName.isEmpty ? 'Balasan' : m.replyName,
                      id: idWarnaNama(
                        _messages
                                .where((x) => x.id == m.replyId)
                                .firstOrNull
                                ?.avatarFrame ??
                            '',
                      ),
                      cadangan: K.accent,
                      ukuran: 10.5,
                    ),
                    Text(
                      _pratinjauKutipan(m),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          if (showAuthor) ...[
            GestureDetector(
              onTap: profil,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: NamaWarna(
                      m.name,
                      id: idWarnaNama(m.avatarFrame),
                      cadangan: K.text,
                    ),
                  ),
                  if (centang != null) ...[
                    const SizedBox(width: 3),
                    CentangUser(
                      warna: centang,
                      ukuran: 16.5,
                      bingkai: bingkaiCentangUntuk(
                        developer: m.isDeveloper,
                        admin: m.userRole == 'admin',
                        tag: m.userTag,
                        devTagStyle: m.devTagStyle,
                        adminTagStyle: m.adminTagStyle,
                      ),
                    ),
                  ],
                  if (m.online) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.circle, size: 7, color: K.success),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 5,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LencanaPeranUser(
                  developer: m.isDeveloper,
                  admin: m.userRole == 'admin',
                  tag: m.userTag,
                  devTagStyle: m.devTagStyle,
                  adminTagStyle: m.adminTagStyle,
                  fontSize: 11,
                ),
                ?_clanRoleChip(m.role),
                LencanaLevelUser(
                  cloud: context.read<AppState>().cloud,
                  userId: m.userId,
                  developer: m.isDeveloper,
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (isSticker)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () =>
                  tampilkanPopupStiker(context, m.body.substring(5).trim()),
              child: Stack(
                children: [
                  gambar(m.body.substring(5).trim(), 128, BoxFit.contain),
                  if (urlGif(m.body.substring(5).trim()))
                    const Positioned(left: 6, bottom: 6, child: LencanaGif()),
                ],
              ),
            )
          else ...[
            if (isPhoto)
              Stack(
                children: [
                  gambar(photoUrl, 220, BoxFit.cover),
                  if (urlGif(photoUrl))
                    const Positioned(left: 8, bottom: 8, child: LencanaGif()),
                ],
              ),
            if (caption.isNotEmpty || !isPhoto)
              Padding(
                padding: EdgeInsets.only(top: isPhoto ? 6 : 0),
                child: TeksMention(
                  isPhoto ? caption : m.body,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 13,
                    height: 1.4,
                  ),
                  onMention: (h) => bukaProfilMention(context, h),
                ),
              ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: Text(
              '${m.edited ? 'diedit · ' : ''}${_clock(m.createdAt)}',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
          ),
        ],
      ),
    );
    final avatar = SizedBox(
      width: 52,
      child: showAuthor
          ? GestureDetector(
              onTap: profil,
              child: FramedAvatar(
                url: m.avatarUrl,
                size: 52,
                frameId: m.avatarFrame,
                userId: m.userId,
              ),
            )
          : null,
    );
    return KeyedSubtree(
      key: _keys.putIfAbsent(m.id, GlobalKey.new),
      child: Padding(
        padding: EdgeInsets.only(top: showAuthor ? 10 : 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: mine
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            if (!mine) ...[avatar, const SizedBox(width: 6)],
            Flexible(
              child: GeserBalasChat(
                onBalas: () => setState(() {
                  _reply = m;
                  _edit = null;
                }),
                child: GestureDetector(
                  onLongPress: () => _menu(m),
                  child: card,
                ),
              ),
            ),
            if (mine) ...[const SizedBox(width: 6), avatar],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    // Latar = latar Home (KyoraBackdrop di main); tanpa tema obrolan.
    final isi = Column(
      children: [
        Expanded(
          child: _loading
              ? ListView(
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
                  children: const [ClanSkeletonList(rows: 4)],
                )
              : _error != null
              ? Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: ClanStateCard(
                    ikon: Icons.cloud_off_rounded,
                    judul: 'Chat Gagal Dimuat',
                    subjudul: _error!,
                    aksiLabel: 'Coba Lagi',
                    onAksi: _load,
                  ),
                )
              : _messages.isEmpty
              ? Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: const ClanStateCard(
                    ikon: Icons.forum_rounded,
                    judul: 'Belum ada pesan',
                    subjudul: 'Mulai obrolan pertama dengan anggota clanmu.',
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
                  itemCount: _messages.length,
                  itemBuilder: (_, i) => AnimasiHemat(
                    key: ValueKey('clan-${_messages[i].id}'),
                    child: _bubble(_messages[i]),
                  ),
                ),
        ),
        SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
                child: BarInputChat(
                  controller: _input,
                  focusNode: _focus,
                  petunjuk: _mengunggah
                      ? 'Mengunggah foto…'
                      : 'Tulis pesan clan…',
                  maxLength: _foto != null && _edit == null ? 500 : 1000,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  onKirim: _send,
                  mengirim: _sending,
                  atas: [
                    if (_foto != null && _edit == null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                        decoration: _dekorKaca(16),
                        child: Row(
                          children: [
                            const Icon(
                              KyoraIcons.image,
                              size: K.ikonKecil,
                              color: K.secondaryText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _foto!.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Hapus foto',
                              style: IconButton.styleFrom(
                                minimumSize: const Size(40, 40),
                                fixedSize: const Size(40, 40),
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                foregroundColor: K.secondaryText,
                              ),
                              onPressed: () => setState(() => _foto = null),
                              icon: const Icon(
                                KyoraIcons.close,
                                size: K.ikonKecil,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_edit != null)
                      ChatBalasBar(
                        ikon: KyoraIcons.edit,
                        judul: 'Edit pesan',
                        cuplikan: _edit!.caption.isEmpty
                            ? 'Foto'
                            : _edit!.caption,
                        onBatal: () => setState(() {
                          _edit = null;
                          _input.clear();
                        }),
                      ),
                    if (_reply != null)
                      ChatBalasBar(
                        judul: 'Membalas ${_reply!.name}',
                        cuplikan: _reply!.isSticker
                            ? 'Stiker'
                            : _reply!.caption.isEmpty
                            ? 'Foto'
                            : _reply!.caption,
                        onBatal: () => setState(() => _reply = null),
                      ),
                  ],
                  kiri: [
                    if (_edit == null)
                      AnimatedBuilder(
                        animation: _panel,
                        builder: (_, _) => TombolTambahChat(
                          aktif: !_sending,
                          terbuka: _panel.mode == ModePanelChat.lampiran,
                          onTap: () => _panel.alih(ModePanelChat.lampiran),
                        ),
                      ),
                  ],
                ),
              ),
              // Panel lampiran/stiker-GIF menggantikan area keyboard.
              PanelBawahChat(
                controller: _panel,
                lampiran: [
                  (
                    ikon: KyoraIcons.sticker,
                    label: 'Stiker & GIF',
                    onTap: () => _panel.buka(ModePanelChat.stikerGif),
                  ),
                  (
                    ikon: KyoraIcons.image,
                    label: 'Foto',
                    onTap: () {
                      _panel.tutup();
                      _photo();
                    },
                  ),
                ],
                stikerGif: PanelStikerGif(
                  jenisUpload: 'chat_clan',
                  onSend: _sendSticker,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    if (widget.tertanam) return isi;
    return ScaffoldClan(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                K.action.withValues(alpha: .24),
                K.gold.withValues(alpha: .10),
              ],
            ),
            borderRadius: BorderRadius.circular(50),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chat ${widget.clanName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_online > 0)
                Text(
                  '$_online online',
                  style: const TextStyle(color: K.muted, fontSize: 11),
                ),
            ],
          ),
        ),
      ),
      body: isi,
    );
  }
}

// ---------------------------------------------------------------------------
// Clan Hall (nobar)
// ---------------------------------------------------------------------------

class ClanHallScreen extends StatefulWidget {
  const ClanHallScreen({
    super.key,
    required this.clanId,
    required this.clanName,
    this.canHost = false,
  });
  final String clanId, clanName;
  final bool canHost;

  @override
  State<ClanHallScreen> createState() => _ClanHallScreenState();
}

class _ClanHallScreenState extends State<ClanHallScreen> {
  final _chat = TextEditingController();
  Timer? _timer;
  ClanHallData? _data;
  String? _error;
  bool _loading = true, _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _chat.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cloud = context.read<AppState>().cloud;
      final data = await cloud.clanHall(widget.clanId);
      try {
        await cloud.clanHallHeartbeat(widget.clanId);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _err(e);
        _loading = false;
      });
    }
  }

  Future<void> _tick() async {
    if (!mounted) return;
    try {
      final cloud = context.read<AppState>().cloud;
      await cloud.clanHallHeartbeat(widget.clanId).catchError((Object _) {});
      final data = await cloud.clanHall(widget.clanId);
      if (mounted) setState(() => _data = data);
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _chat.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<AppState>().cloud.sendClanHallChat(
        widget.clanId,
        text,
      );
      if (!mounted) return;
      _chat.clear();
      await _tick();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _atur() async {
    final r = _data?.room;
    final animeSlug = TextEditingController(text: r?.animeSlug ?? '');
    final animeTitle = TextEditingController(text: r?.animeTitle ?? '');
    final episodeSlug = TextEditingController(text: r?.episodeSlug ?? '');
    final episodeTitle = TextEditingController(text: r?.episodeTitle ?? '');
    final pos = TextEditingController(
      text: '${(r?.positionSeconds ?? 0).round()}',
    );
    var play = r?.isPlaying ?? false;
    final ok = await showDialogHalus<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (context, atur) => AlertDialog(
          backgroundColor: K.sheetSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          title: const Text(
            'Atur tayangan Hall',
            style: TextStyle(
              color: K.text,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                TextField(
                  controller: animeTitle,
                  decoration: _kolomIsian('Judul anime'),
                ),
                TextField(
                  controller: animeSlug,
                  decoration: _kolomIsian('Slug anime'),
                ),
                TextField(
                  controller: episodeTitle,
                  decoration: _kolomIsian('Judul episode'),
                ),
                TextField(
                  controller: episodeSlug,
                  decoration: _kolomIsian('Slug episode'),
                ),
                TextField(
                  controller: pos,
                  keyboardType: TextInputType.number,
                  decoration: _kolomIsian('Posisi (detik)'),
                ),
                Container(
                  decoration: _dekorKaca(),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
                    onTap: () => atur(() => play = !play),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Sedang diputar',
                              style: TextStyle(
                                color: K.text,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: play,
                            onChanged: (v) => atur(() => play = v),
                            activeTrackColor: K.accent.withValues(alpha: .26),
                            activeThumbColor: Colors.white,
                            inactiveTrackColor: Colors.white.withValues(
                              alpha: .08,
                            ),
                            inactiveThumbColor: K.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            _tombolPil(
              label: 'Batal',
              lembut: true,
              onPressed: () => Navigator.pop(d, false),
            ),
            _tombolPil(
              label: 'Simpan',
              onPressed: () => Navigator.pop(d, true),
            ),
          ],
        ),
      ),
    );
    final aS = animeSlug.text.trim();
    final aT = animeTitle.text.trim();
    final eS = episodeSlug.text.trim();
    final eT = episodeTitle.text.trim();
    final p = double.tryParse(pos.text.trim()) ?? 0;
    animeSlug.dispose();
    animeTitle.dispose();
    episodeSlug.dispose();
    episodeTitle.dispose();
    pos.dispose();
    if (ok != true || !mounted) return;
    try {
      await context.read<AppState>().cloud.updateClanHall(
        widget.clanId,
        animeSlug: aS,
        animeTitle: aT,
        episodeSlug: eS,
        episodeTitle: eT,
        positionSeconds: p,
        isPlaying: play,
      );
      await _tick();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final r = d?.room;
    return ScaffoldClan(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text('Clan Hall · ${widget.clanName}'),
        actions: [
          if (widget.canHost)
            IconButton(
              tooltip: 'Atur tayangan',
              onPressed: _atur,
              icon: const Icon(
                KyoraIcons.settings,
                size: K.ikonAksi,
                color: K.text,
              ),
            ),
        ],
      ),
      body: _loading
          ? ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              children: const [ClanSkeletonList(rows: 3)],
            )
          : _error != null
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClanStateCard(
                ikon: Icons.cloud_off_rounded,
                judul: 'Clan Hall Gagal Dimuat',
                subjudul: _error!,
                aksiLabel: 'Coba Lagi',
                onAksi: _load,
              ),
            )
          : Column(
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  padding: const EdgeInsets.all(16),
                  decoration: _dekorKaca(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(KyoraIcons.liveTv, color: K.accent, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              r == null || r.animeTitle.isEmpty
                                  ? 'Belum ada tayangan'
                                  : r.animeTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (r != null && r.isPlaying)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: K.rose.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(50),
                              ),
                              child: const Text(
                                'LIVE',
                                style: TextStyle(
                                  color: K.rose,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: .8,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (r != null && r.episodeTitle.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${r.episodeTitle} · ${(r.positionSeconds).round()} dtk',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (r != null && r.episodeSlug.isNotEmpty)
                            _tombolPil(
                              label: 'Tonton',
                              ikon: KyoraIcons.playArrow,
                              onPressed: () => openEpisodeSlug(
                                context,
                                r.episodeSlug,
                                animeSlug: r.animeSlug,
                                animeTitle: r.animeTitle,
                              ),
                            ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: K.kartuTipis,
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              '${d?.viewers.length ?? 0} penonton',
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if ((d?.viewers ?? const []).isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 38,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: d!.viewers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 6),
                            itemBuilder: (_, i) {
                              final v = d.viewers[i];
                              return Tooltip(
                                message: v.name,
                                child: ClipOval(
                                  child: Poster(
                                    v.avatarUrl,
                                    width: 34,
                                    height: 34,
                                    label: v.name,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: (d?.messages ?? const []).isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: ClanStateCard(
                              ikon: Icons.forum_rounded,
                              judul: 'Chat Hall kosong',
                              subjudul: 'Sapa penonton lain saat nobar.',
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          itemCount: d!.messages.length,
                          itemBuilder: (_, i) {
                            final m = d.messages[i];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipOval(
                                    child: Poster(
                                      m.avatarUrl,
                                      width: 28,
                                      height: 28,
                                      label: m.name,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: NamaBercentangUser(
                                                nama: m.name,
                                                centang: warnaCentang(
                                                  developer: m.isDeveloper,
                                                  admin: m.userRole == 'admin',
                                                  tag: m.tag,
                                                  devTagStyle: m.devTagStyle,
                                                  adminTagStyle:
                                                      m.adminTagStyle,
                                                ),
                                                bingkai: bingkaiCentangUntuk(
                                                  developer: m.isDeveloper,
                                                  admin: m.userRole == 'admin',
                                                  tag: m.tag,
                                                  devTagStyle: m.devTagStyle,
                                                  adminTagStyle:
                                                      m.adminTagStyle,
                                                ),
                                                avatarFrame: m.avatarFrame,
                                                warna: K.muted,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            LencanaPeranUser(
                                              developer: m.isDeveloper,
                                              admin: m.userRole == 'admin',
                                              tag: m.tag,
                                              devTagStyle: m.devTagStyle,
                                              adminTagStyle: m.adminTagStyle,
                                              fontSize: 8.5,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              _clock(m.createdAt),
                                              style: const TextStyle(
                                                color: K.muted,
                                                fontSize: 10,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          m.body,
                                          style: const TextStyle(
                                            color: K.text,
                                            fontSize: 12,
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      KyoraDimensScope.of(context).paddingLayar,
                      6,
                      KyoraDimensScope.of(context).paddingLayar,
                      10,
                    ),
                    child: BarInputChat(
                      controller: _chat,
                      petunjuk: 'Chat Hall…',
                      maxLength: 300,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      onKirim: _send,
                      mengirim: _sending,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Gacha Clan (emblem & warna) — cermin `ClanGacha.kt`: kartu kas, banner
// altar segi enam, tombol Tempa, kartu Riwayat, popup hasil/riwayat, dan
// katalog hadiah layar penuh. Tarik/pasang khusus Leader & Vice.
// ---------------------------------------------------------------------------

String _tierDariLevelClan(int level) => switch (level) {
  >= 200 => 'mahkota',
  >= 150 => 'kristal',
  >= 100 => 'bintang',
  >= 50 => 'perisai',
  _ => 'bulat',
};

class ClanGachaScreen extends StatefulWidget {
  const ClanGachaScreen({
    super.key,
    required this.clanId,
    required this.canManage,
    this.tertanam = false,
  });
  final String clanId;
  final bool canManage;

  /// Tertanam di hub clan (tab Gacha): tanpa Scaffold/AppBar sendiri.
  final bool tertanam;

  @override
  State<ClanGachaScreen> createState() => _ClanGachaScreenState();
}

class _ClanGachaScreenState extends State<ClanGachaScreen> {
  ClanGachaInfo? _info;
  Clan? _clan;
  String? _error, _pesanGalat;
  bool _loading = true, _sibuk = false, _mengisi = false, _meledak = false;
  int _saldoKas = 0, _maxLeg = 50;
  Color _warnaLedak = K.gold;
  final _suara = SuaraGacha();

  @override
  void dispose() {
    _suara.lepas();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    if (_info == null) setState(() => _loading = true);
    try {
      final cloud = context.read<AppState>().cloud;
      final fInfo = cloud.clanGacha(widget.clanId);
      final fKas = cloud.clanWallet(widget.clanId);
      final fPity = cloud.clanGachaPity().catchError((Object _) => (50, 100));
      final fClan = cloud
          .clanDetail(widget.clanId)
          .then<Clan?>((v) => v.clan)
          .catchError((Object _) => null);
      final info = await fInfo;
      final kas = await fKas;
      final pity = await fPity;
      final clan = await fClan;
      if (!mounted) return;
      setState(() {
        _info = info;
        _saldoKas = kas.wallet.balance;
        _maxLeg = pity.$1;
        _clan = clan ?? _clan;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _err(e);
        _loading = false;
      });
    }
  }

  ClanGachaItem? _terpasang(String kind) {
    for (final item in _info?.items ?? const <ClanGachaItem>[]) {
      if (item.kind == kind && item.equipped) return item;
    }
    return null;
  }

  String get _hexAktif {
    final warna = _terpasang('warna');
    if (warna != null && warna.colorHex.isNotEmpty) return warna.colorHex;
    return _clan?.warnaHex ?? '';
  }

  Color get _warnaAktif =>
      warnaHexClan(_hexAktif, warnaClanDariId(widget.clanId, aksen: K.accent));

  String get _bentukAktif {
    final emblem = _terpasang('emblem');
    final ikon = emblem == null
        ? ''
        : (emblem.icon.isNotEmpty ? emblem.icon : emblem.symbol);
    if (ikon.isNotEmpty) return ikon;
    if ((_clan?.emblem ?? '').isNotEmpty) return _clan!.emblem;
    return _tierDariLevelClan(_clan?.levelBadge ?? 1);
  }

  Future<void> _tarik(int jumlah) async {
    if (_sibuk || !widget.canManage) return;
    setState(() {
      _sibuk = true;
      _pesanGalat = null;
      _mengisi = true;
    });
    _suara.mulaiIsi();
    // Server dipanggil bersamaan dengan animasi; ledakan menunggu keduanya.
    final permintaan = context.read<AppState>().cloud.clanGachaPull(
      widget.clanId,
      jumlah,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1650));
    try {
      final hasil = await permintaan;
      _suara.hentikanIsi();
      if (!mounted) return;
      var teratas = 'C';
      for (final r in hasil.results) {
        if (urutanRarityClan(r.rarity) > urutanRarityClan(teratas)) {
          teratas = r.rarity;
        }
      }
      setState(() {
        _warnaLedak = warnaRarityClan(teratas);
        _meledak = true;
      });
      _suara.ledakan();
      await Future<void>.delayed(const Duration(milliseconds: 580));
      if (!mounted) return;
      setState(() {
        _saldoKas = hasil.balanceAfter;
        _mengisi = false;
        _meledak = false;
      });
      // Info/kas dimuat ulang sejajar popup seperti `muatUlang++` Kotlin.
      unawaited(_muat());
      await showDialogHalus<void>(
        context: context,
        builder: (_) => _PopupHasilClan(
          hasil: hasil,
          warnaAksen: _warnaAktif,
          suara: _suara,
        ),
      );
    } catch (e) {
      _suara.hentikanIsi();
      if (mounted) {
        setState(() {
          _pesanGalat = _err(e);
          _mengisi = false;
          _meledak = false;
        });
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  void _bukaRiwayat() {
    final info = _info;
    if (info == null) return;
    showDialogHalus<void>(
      context: context,
      builder: (d) => PopupGacha(
        judul: 'Riwayat Tempa',
        aksen: _warnaAktif,
        ikon: BentukBadgeClan(tier: 'mahkota', warna: K.gold, ukuran: 44),
        skalaAwal: .84,
        dampingRatio: .55,
        letterSpacing: 1.8,
        tinggiMaks: 430,
        jarakIkonJudul: 6,
        onTutup: () => Navigator.pop(d),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (info.history.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: KosongKelola(
                  'Belum ada riwayat tempa di clan ini.',
                  ikon: KyoraIcons.history,
                ),
              )
            else
              for (final h in info.history) _barisRiwayat(h),
            const SizedBox(height: 6),
            TombolPopupGacha(
              label: 'Tutup',
              aksen: _warnaAktif,
              paddingVertikal: 12,
              fontSize: 13,
              onClick: () => Navigator.pop(d),
            ),
          ],
        ),
      ),
    );
  }

  Widget _barisRiwayat(ClanGachaHistory h) {
    final warnaR = warnaRarityClan(h.rarity);
    final warnaVisual = h.kind == 'warna'
        ? warnaHexClan(h.colorHex, warnaR)
        : warnaR;
    final penarik = h.actorName.isEmpty ? '' : '${h.actorName} · ';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: _dekorKaca(),
      child: Row(
        children: [
          VisualItemGachaClan(
            kind: h.kind,
            hex: h.colorHex,
            icon: h.icon,
            warnaItem: warnaVisual,
            ukuran: 34,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.itemName.isEmpty ? h.itemId : h.itemName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '$penarik${_relatif(h.createdAt)}'
                  '${h.isDuplicate ? ' · Kembar +${h.refundKyrstal}' : ' · BARU'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: warnaR.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              labelRarityClan(h.rarity),
              style: TextStyle(
                color: warnaR,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _bukaHadiah() {
    final info = _info;
    if (info == null) return;
    showDialogHalus<void>(
      context: context,
      builder: (_) => _DaftarHadiahClan(
        info: info,
        tagClan: _clan?.tag ?? '',
        levelClan: _clan?.levelBadge ?? 1,
        hexAktif: _hexAktif,
        bentukAktif: _bentukAktif,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final isi = _loading && info == null
        ? const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ClanSkeletonList(rows: 3),
          )
        : info == null
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClanStateCard(
              ikon: Icons.cloud_off_rounded,
              judul: 'Gacha Clan Gagal Dimuat',
              subjudul: _error ?? 'Terjadi kesalahan.',
              aksiLabel: 'Coba Lagi',
              onAksi: _muat,
            ),
          )
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 120),
            children: [
              _kartuKas(),
              const SizedBox(height: 12),
              BannerAltarClan(
                mengisi: _mengisi,
                meledak: _meledak,
                warnaLedak: _warnaLedak,
                warnaAksen: _warnaAktif,
                pityLeg: info.pullsSinceLegendary,
                maxLeg: _maxLeg,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TombolSummonClan(
                      label: 'Tempa 1x',
                      emas: false,
                      harga: info.costSingle,
                      aktif:
                          widget.canManage &&
                          !_sibuk &&
                          _saldoKas >= info.costSingle,
                      aksen: _warnaAktif,
                      onClick: () => _tarik(1),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TombolSummonClan(
                      label: 'Tempa 10x',
                      emas: true,
                      harga: info.costTen,
                      aktif:
                          widget.canManage &&
                          !_sibuk &&
                          _saldoKas >= info.costTen,
                      aksen: _warnaAktif,
                      onClick: () => _tarik(10),
                    ),
                  ),
                ],
              ),
              if (!widget.canManage)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Hanya Leader & Vice Leader yang bisa tempa',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else if (_saldoKas < info.costSingle)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'Kas belum cukup · minimal '
                    '${formatAngkaGacha(info.costSingle)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFFD98A),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: KartuAksiGacha(
                  judul: 'Riwayat',
                  sub: '${info.history.length} tarik',
                  aksen: const Color(0xFF38BDF8),
                  onClick: _bukaRiwayat,
                ),
              ),
              if (_pesanGalat != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _pesanGalat!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFF87171),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          );
    if (widget.tertanam) return isi;
    return ScaffoldClan(
      backgroundColor: K.background,
      appBar: AppBar(title: const Text('Gacha Clan')),
      body: isi,
    );
  }

  Widget _kartuKas() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [_warnaAktif.withValues(alpha: .14), const Color(0x08FFFFFF)],
      ),
      borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const JudulKelola('KAS CLAN'),
              const SizedBox(height: 4),
              Row(
                children: [
                  const IkonKyrstal(ukuran: 32),
                  const SizedBox(width: 8),
                  Text(
                    formatAngkaGacha(_saldoKas),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        TombolHadiah(aksen: _warnaAktif, onClick: _bukaHadiah),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Popup hasil tempa: kartu terbuka satu-satu, jeda per raritas.
// ---------------------------------------------------------------------------

class _PopupHasilClan extends StatefulWidget {
  const _PopupHasilClan({
    required this.hasil,
    required this.warnaAksen,
    required this.suara,
  });
  final ClanGachaPull hasil;
  final Color warnaAksen;
  final SuaraGacha suara;

  @override
  State<_PopupHasilClan> createState() => _PopupHasilClanState();
}

class _PopupHasilClanState extends State<_PopupHasilClan> {
  int _terbuka = 0;

  @override
  void initState() {
    super.initState();
    _bukaBertahap();
  }

  Future<void> _bukaBertahap() async {
    for (var i = 0; i < widget.hasil.results.length; i++) {
      if (!mounted) return;
      setState(() => _terbuka = i + 1);
      putarBunyiKartuClan(widget.suara, widget.hasil.results[i].rarity);
      await Future<void>.delayed(
        jedaRevealClan(widget.hasil.results[i].rarity),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final kolom = widget.hasil.results.length == 1 ? 1 : 3;
    final tampil = widget.hasil.results.take(_terbuka).toList();
    return PopupGacha(
      judul: 'Hasil Tempa',
      aksen: widget.warnaAksen,
      ikon: BentukBadgeClan(tier: 'mahkota', warna: K.gold, ukuran: 44),
      skalaAwal: .84,
      dampingRatio: .55,
      letterSpacing: 1.8,
      tinggiMaks: 430,
      jarakIkonJudul: 6,
      onTutup: () => Navigator.pop(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var awal = 0; awal < tampil.length; awal += kolom)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = awal; i < awal + kolom; i++) ...[
                    if (i > awal) const SizedBox(width: 8),
                    Expanded(
                      child: i < tampil.length
                          ? _kartuHasil(tampil[i], besar: kolom == 1)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              widget.hasil.refundTotal > 0
                  ? 'Kembar +${formatAngkaGacha(widget.hasil.refundTotal)} '
                        'Kyrstal ke kas'
                  : 'Tersimpan · pasang di Kelola Clan › Badge',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFD6D2F2), fontSize: 11),
            ),
          ),
          TombolPopupGacha(
            label: 'Oke',
            aksen: widget.warnaAksen,
            paddingVertikal: 12,
            fontSize: 13,
            onClick: () {
              widget.suara.hentikanAngin();
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _kartuHasil(ClanGachaResult h, {required bool besar}) {
    final warnaR = warnaRarityClan(h.rarity);
    final warnaItem = warnaHexClan(h.colorHex, warnaR);
    return KartuHasilGacha(
      warna: warnaR,
      dampingRatio: .48,
      paddingHorizontal: 6,
      child: Column(
        children: [
          SizedBox(
            height: besar ? 120 : 58,
            child: Center(
              child: VisualItemGachaClan(
                kind: h.kind,
                hex: h.colorHex,
                icon: h.icon,
                warnaItem: warnaItem,
                ukuran: besar ? 78 : 40,
              ),
            ),
          ),
          Text(
            h.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: besar ? 16 : 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${labelRarityClan(h.rarity)} · '
            '${h.kind == 'warna' ? 'Warna' : 'Emblem'}',
            maxLines: 1,
            style: TextStyle(
              color: warnaR,
              fontSize: besar ? 12 : 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  h.isDuplicate ? '+${h.refundKyrstal}' : 'BARU',
                  style: TextStyle(
                    color: h.isDuplicate ? const Color(0xFFC9C4F0) : K.gold,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (h.isDuplicate && h.refundKyrstal > 0) ...[
                  const SizedBox(width: 3),
                  const IkonKyrstal(ukuran: 13),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Katalog hadiah gacha clan layar penuh per tingkat raritas.
// ---------------------------------------------------------------------------

class _DaftarHadiahClan extends StatefulWidget {
  const _DaftarHadiahClan({
    required this.info,
    required this.tagClan,
    required this.levelClan,
    required this.hexAktif,
    required this.bentukAktif,
  });
  final ClanGachaInfo info;
  final String tagClan, hexAktif, bentukAktif;
  final int levelClan;

  @override
  State<_DaftarHadiahClan> createState() => _DaftarHadiahClanState();
}

class _DaftarHadiahClanState extends State<_DaftarHadiahClan> {
  // Hanya tingkat yang benar-benar punya item (tertinggi dulu).
  late final List<String> _tingkatUrut =
      widget.info.items.map((i) => i.rarity).toSet().toList()
        ..sort((a, b) => urutanRarityClan(b).compareTo(urutanRarityClan(a)));
  late String _tingkat = _tingkatUrut.firstOrNull ?? 'C';

  @override
  Widget build(BuildContext context) {
    final daftar = widget.info.items
        .where((i) => i.rarity == _tingkat)
        .toList();
    return LayarHadiahGacha(
      judul: 'Hadiah Gacha Clan',
      latar: const Color(0xFF100E1A),
      warnaTutup: K.accent,
      onTutup: () => Navigator.pop(context),
      chips: [
        for (final kode in _tingkatUrut)
          ChipTingkatHadiah(
            label: labelRarityClan(kode),
            warna: warnaRarityClan(kode),
            pilih: kode == _tingkat,
            alphaBiasa: .14,
            onClick: () => setState(() => _tingkat = kode),
          ),
      ],
      subjudul: '${daftar.length} item · ketuk untuk pratinjau badge',
      isi: GridView.builder(
        key: ValueKey(_tingkat),
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          mainAxisExtent: 126,
        ),
        itemCount: daftar.length,
        itemBuilder: (_, i) {
          final item = daftar[i];
          final w = warnaRarityClan(item.rarity);
          final kartu = GestureDetector(
            onTap: () => _pratinjau(item),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              decoration: BoxDecoration(
                color: w.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  VisualItemGachaClan(
                    kind: item.kind,
                    hex: item.colorHex,
                    icon: item.icon.isNotEmpty ? item.icon : item.symbol,
                    warnaItem: warnaHexClan(item.colorHex, w),
                    ukuran: 48,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    item.kind == 'warna' ? 'Warna' : 'Emblem',
                    style: const TextStyle(color: K.muted, fontSize: 9.5),
                  ),
                  if (item.owned)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        item.equipped ? 'Dipakai' : 'Dimiliki',
                        style: TextStyle(
                          color: item.equipped ? K.success : w,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
          // Epik/Legendaris/Mythic berkilap anime, persis Kotlin.
          return const ['E', 'L', 'M'].contains(item.rarity)
              ? KilapAnime(sudut: 16, warna: w, child: kartu)
              : kartu;
        },
      ),
    );
  }

  void _pratinjau(ClanGachaItem item) {
    final w = warnaRarityClan(item.rarity);
    final hexPreview = item.kind == 'warna'
        ? (item.colorHex.isEmpty ? widget.hexAktif : item.colorHex)
        : widget.hexAktif;
    final emblemPreview = item.kind == 'emblem'
        ? ((item.icon.isNotEmpty ? item.icon : item.symbol).isEmpty
              ? widget.bentukAktif
              : (item.icon.isNotEmpty ? item.icon : item.symbol))
        : widget.bentukAktif;
    showDialogHalus<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: GestureDetector(
          onTap: () => Navigator.pop(d),
          child: KilapAnime(
            sudut: 26,
            warna: w,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
              decoration: BoxDecoration(
                color: K.sheetSurface,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VisualItemGachaClan(
                    kind: item.kind,
                    hex: item.colorHex,
                    icon: item.icon.isNotEmpty ? item.icon : item.symbol,
                    warnaItem: warnaHexClan(item.colorHex, w),
                    ukuran: 92,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Pratinjau Badge Anggota:',
                    style: TextStyle(color: K.muted, fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  if (widget.tagClan.isNotEmpty)
                    PlatClan(
                      tag: widget.tagClan,
                      emblem: emblemPreview,
                      warna: warnaHexClan(hexPreview, w),
                      warnaHex: hexPreview,
                      tier: kodeTierClanDariLevel(widget.levelClan),
                      level: widget.levelClan,
                      tinggi: 44,
                    ),
                  const SizedBox(height: 14),
                  Text(
                    item.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${labelRarityClan(item.rarity)} · '
                    '${item.kind == 'warna' ? 'Warna Badge' : 'Emblem Badge'}',
                    style: TextStyle(
                      color: w,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (item.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        item.description,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: K.muted, fontSize: 11),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Text(
                      'Ketuk untuk menutup',
                      style: TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Wallet Clan
// ---------------------------------------------------------------------------

class ClanWalletScreen extends StatefulWidget {
  const ClanWalletScreen({
    super.key,
    required this.clanId,
    this.canSpend = false,
  });
  final String clanId;
  final bool canSpend;

  @override
  State<ClanWalletScreen> createState() => _ClanWalletScreenState();
}

class _ClanWalletScreenState extends State<ClanWalletScreen> {
  ClanWalletData? _data;
  String? _error;
  bool _loading = true, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<AppState>().cloud.clanWallet(
        widget.clanId,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _err(e);
        _loading = false;
      });
    }
  }

  Future<int?> _nominal({
    required String title,
    required String label,
    String initial = '',
  }) async {
    final c = TextEditingController(text: initial);
    final ok = await showKyoraDialog<bool>(
      context,
      judul: title,
      anak: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: _kolomIsian(label),
      ),
      labelKonfirmasi: 'Lanjut',
    );
    final n = int.tryParse(c.text.trim());
    c.dispose();
    return ok == true ? n : null;
  }

  Future<void> _donate() async {
    final n = await _nominal(
      title: 'Donasi ke kas clan',
      label: 'Jumlah Kyrstal',
    );
    if (n == null || n < 1 || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().cloud.donateClan(widget.clanId, n);
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _spend() async {
    final n = await _nominal(
      title: 'Pengeluaran kas clan',
      label: 'Jumlah Kyrstal',
    );
    if (n == null || n < 1 || !mounted) return;
    final note = TextEditingController();
    final ok = await showKyoraDialog<bool>(
      context,
      judul: 'Catatan pengeluaran',
      anak: TextField(
        controller: note,
        autofocus: true,
        maxLength: 200,
        decoration: _kolomIsian('Catatan'),
      ),
      labelKonfirmasi: 'Simpan',
    );
    final text = note.text.trim();
    note.dispose();
    if (ok != true || text.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().cloud.spendClanWallet(
        widget.clanId,
        n,
        note: text,
      );
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _slots() async {
    final n = await _nominal(
      title: 'Beli slot anggota',
      label: 'Jumlah slot (5.000 Kyrstal/slot)',
      initial: '1',
    );
    if (n == null || n < 1 || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().cloud.buyClanSlots(widget.clanId, n);
      await _load();
      if (mounted) message(context, '$n slot anggota ditambahkan.');
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return ScaffoldClan(
      backgroundColor: K.background,
      appBar: AppBar(title: const Text('Kas Clan')),
      body: _loading
          ? ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              children: const [ClanSkeletonList(rows: 3)],
            )
          : _error != null
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClanStateCard(
                ikon: Icons.cloud_off_rounded,
                judul: 'Kas Clan Gagal Dimuat',
                subjudul: _error!,
                aksiLabel: 'Coba Lagi',
                onAksi: _load,
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: _dekorKaca(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const JudulKelola('SALDO KAS CLAN'),
                        const SizedBox(height: 4),
                        Text(
                          '${d!.wallet.balance} Kyrstal',
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (label, warna) in [
                              ('Masuk ${d.wallet.totalIn}', K.success),
                              ('Keluar ${d.wallet.totalOut}', K.rose),
                            ])
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: warna.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(50),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    color: warna,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _tombolPil(
                              label: 'Donasi',
                              ikon: Icons.volunteer_activism_rounded,
                              onPressed: _busy ? null : _donate,
                            ),
                            if (widget.canSpend) ...[
                              _tombolPil(
                                label: 'Pengeluaran',
                                ikon: Icons.payments_rounded,
                                lembut: true,
                                onPressed: _busy ? null : _spend,
                              ),
                              _tombolPil(
                                label: 'Beli slot',
                                ikon: Icons.group_add_rounded,
                                lembut: true,
                                onPressed: _busy ? null : _slots,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const JudulKelola('RIWAYAT TRANSAKSI'),
                  const SizedBox(height: 10),
                  if (d.items.isEmpty)
                    const KosongKelola(
                      'Belum ada transaksi kas clan.',
                      ikon: KyoraIcons.history,
                    ),
                  for (final t in d.items)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: _dekorKaca(),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: (t.amount >= 0 ? K.success : K.rose)
                                  .withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(
                                GayaClan.radiusKontrol,
                              ),
                            ),
                            child: Icon(
                              t.amount >= 0
                                  ? Icons.arrow_downward_rounded
                                  : Icons.arrow_upward_rounded,
                              color: t.amount >= 0 ? K.success : K.rose,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${t.txType} · ${t.amount >= 0 ? '+' : ''}${t.amount}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: K.text,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${t.actorName.isEmpty ? 'Sistem' : t.actorName}${t.note.isEmpty ? '' : ' · ${t.note}'} · ${_relatif(t.createdAt)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: K.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
