import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/media_upload.dart';
import '../../data/clan.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/level.dart';
import '../widgets/warna_nama.dart';
import '../widgets/chat_ui.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/chat_extras.dart';
import '../widgets/clan_ui.dart';
import '../widgets/gacha_banner.dart';
import '../widgets/gacha_ui.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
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

String _relatif(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return iso;
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'baru saja';
  if (d.inHours < 1) return '${d.inMinutes} menit lalu';
  if (d.inDays < 1) return '${d.inHours} jam lalu';
  return '${d.inDays} hari lalu';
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
      color: tint.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      label,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(color: tint, fontSize: 11, fontWeight: FontWeight.w700),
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
  final List<ClanChatMessage> _messages = [];

  /// Anggota yang dibisukan dari sesi ini (userId → akhir bisu). Server tidak
  /// menyediakan daftar mute, jadi indikator hanya untuk yang diketahui sesi
  /// ini; aksi "Buka bisu" tetap selalu ada di menu moderator.
  final Map<String, DateTime> _mutedUntil = {};
  Timer? _timer;
  bool _loading = true, _sending = false;
  String? _error;
  int _online = 0;
  ClanChatMessage? _reply, _edit;

  bool _isMuted(String userId) {
    final until = _mutedUntil[userId];
    return until != null && until.isAfter(DateTime.now());
  }

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await context.read<AppState>().cloud.clanChat(widget.clanId);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(page.items.reversed);
        _online = page.onlineCount;
        _loading = false;
      });
      _scrollBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _err(e);
        _loading = false;
      });
    }
  }

  Future<void> _poll() async {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    try {
      // Muat ulang penuh seperti Kotlin: edit/hapus pesan orang lain ikut
      // terlihat, bukan hanya pesan baru.
      final page = await context.read<AppState>().cloud.clanChat(widget.clanId);
      if (!mounted) return;
      final fresh = page.items.reversed.toList();
      final same =
          fresh.length == _messages.length &&
          List.generate(fresh.length, (i) => i).every(
            (i) =>
                fresh[i].id == _messages[i].id &&
                fresh[i].body == _messages[i].body &&
                fresh[i].edited == _messages[i].edited,
          );
      final lastChanged =
          fresh.isNotEmpty &&
          (_messages.isEmpty || fresh.last.id != _messages.last.id);
      if (same && page.onlineCount == _online) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(fresh);
        _online = page.onlineCount;
        if (_edit != null && fresh.every((m) => m.id != _edit!.id)) {
          _edit = null;
          _input.clear();
        }
      });
      if (lastChanged) _scrollBottom();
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
    if (text.isEmpty || _sending) return;
    final edit = _edit;
    if (edit != null && text == edit.caption.trim()) {
      // Tidak ada yang berubah: cukup tutup mode edit (persis Kotlin).
      _input.clear();
      setState(() => _edit = null);
      return;
    }
    setState(() => _sending = true);
    try {
      final cloud = context.read<AppState>().cloud;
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
        await cloud.sendClanChat(
          widget.clanId,
          text,
          replyId: _reply?.id ?? '',
        );
        if (!mounted) return;
        _input.clear();
        setState(() => _reply = null);
      }
      await _poll();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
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
    // Tanpa maxWidth/imageQuality: pemilih yang me-resize akan membekukan
    // GIF jadi gambar diam. Kompresi statis dilakukan saat unggah.
    final pick = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pick == null || !mounted) return;
    final bytes = await pick.readAsBytes();
    if (!mounted) return;
    if (adalahGif(mime: pick.mimeType, nama: pick.name, bytes: bytes)) {
      message(context, const AppFailure('GIF tidak didukung di chat clan.'));
      return;
    }
    final cloud = context.read<AppState>().cloud;
    String? fotoTerunggah;
    try {
      final url = await uploadChatPhoto(
        context: context,
        file: pick,
        jenis: 'chat_clan',
      );
      fotoTerunggah = url;
      await cloud.sendClanChat(
        widget.clanId,
        '#imgs $url',
        replyId: _reply?.id ?? '',
      );
      if (!mounted) return;
      setState(() => _reply = null);
      await _poll();
    } catch (e) {
      cloud.hapusDiLatar(fotoTerunggah);
      if (mounted) message(context, e);
    }
  }

  Future<void> _menu(ClanChatMessage m) async {
    final me = context.read<AppState>().user?.id;
    final mine = m.userId == me;
    final choice = await showKyoraSheet<String>(
      context,
      builder: (sheet) => KyoraListGroup(
        jarakBawah: 0,
        baris: [
          KyoraListRow(
            ikon: KyoraIcons.reply,
            warnaIkon: K.accent,
            judul: 'Balas',
            jenis: KyoraJenisBaris.aksi,
            onTap: () => Navigator.pop(sheet, 'reply'),
          ),
          KyoraListRow(
            ikon: KyoraIcons.person,
            warnaIkon: K.accent,
            judul: 'Lihat profil ${m.name}',
            jenis: KyoraJenisBaris.aksi,
            onTap: () => Navigator.pop(sheet, 'profile'),
          ),
          if (m.canEditBy(me))
            KyoraListRow(
              ikon: KyoraIcons.edit,
              warnaIkon: K.accent,
              judul: 'Edit',
              jenis: KyoraJenisBaris.aksi,
              onTap: () => Navigator.pop(sheet, 'edit'),
            ),
          if (mine)
            KyoraListRow(
              ikon: KyoraIcons.deleteSweep,
              warnaIkon: K.dangerText,
              judul: 'Hapus pesan',
              jenis: KyoraJenisBaris.merusak,
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
          if (!mine && widget.canModerate) ...[
            KyoraListRow(
              ikon: KyoraIcons.deleteSweep,
              warnaIkon: K.dangerText,
              judul: 'Hapus (moderasi)',
              jenis: KyoraJenisBaris.merusak,
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
            KyoraListRow(
              ikon: KyoraIcons.volumeOff,
              warnaIkon: K.dangerText,
              judul: 'Bisukan 30 menit',
              jenis: KyoraJenisBaris.merusak,
              onTap: () => Navigator.pop(sheet, 'mute'),
            ),
            KyoraListRow(
              ikon: KyoraIcons.volumeUp,
              warnaIkon: K.accent,
              judul: _isMuted(m.userId)
                  ? 'Buka bisu (sedang dibisukan)'
                  : 'Buka bisu',
              jenis: KyoraJenisBaris.aksi,
              onTap: () => Navigator.pop(sheet, 'unmute'),
            ),
          ],
        ],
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
          _edit = m;
          _reply = null;
          _input.text = m.caption;
          _input.selection = TextSelection.collapsed(
            offset: _input.text.length,
          );
        });
        _focus.requestFocus();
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
      } else if (choice == 'mute') {
        await cloud.muteClanMember(widget.clanId, m.userId);
        if (!mounted) return;
        setState(
          () => _mutedUntil[m.userId] = DateTime.now().add(
            const Duration(minutes: 30),
          ),
        );
        message(context, 'Anggota dibisukan 30 menit.');
      } else if (choice == 'unmute') {
        await cloud.unmuteClanMember(widget.clanId, m.userId);
        if (!mounted) return;
        setState(() => _mutedUntil.remove(m.userId));
        message(context, 'Bisu anggota dibuka.');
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
      borderRadius: BorderRadius.circular(K.radiusMedia),
      child: Image.network(
        resolveMediaUrl(url),
        width: sisi,
        height: sisi,
        fit: fit,
        errorBuilder: (_, _, _) => SizedBox(
          width: sisi,
          height: sisi,
          child: Icon(KyoraIcons.brokenImage, color: K.textMuted),
        ),
      ),
    );

    final dimens = KyoraDimensScope.of(context);
    final warnaIsi = mine ? K.onAccent : K.textPrimary;
    final warnaRedup = mine ? K.onAccent : K.textMuted;
    final card = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * .72,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: dimens.chatGelembungPadH,
        vertical: dimens.chatGelembungPadV,
      ),
      // §11: sendiri accent/onAccent, lain surface1, tanpa blur per pesan.
      decoration: dekorasiGelembung(dariAku: mine),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m.replyId.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: mine ? K.onAccent.withValues(alpha: .16) : K.surface2,
                borderRadius: BorderRadius.circular(K.radiusInput),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.replyName.isEmpty ? 'Balasan' : m.replyName,
                    style: TextStyle(
                      color: mine ? K.onAccent : K.accentText,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    m.replyPreview.isEmpty ? 'Pesan' : m.replyPreview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: warnaRedup, fontSize: 12),
                  ),
                ],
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
                      cadangan: warnaIsi,
                      ukuran: dimens.chatUsernameSp,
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
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: K.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  if (_isMuted(m.userId)) ...[
                    const SizedBox(width: 6),
                    Icon(
                      KyoraIcons.volumeOff,
                      size: 12,
                      color: mine ? K.onAccent : K.dangerText,
                      semanticLabel: 'Dibisukan',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 5),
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
            const SizedBox(height: 7),
          ],
          if (isSticker)
            gambar(m.body.substring(5).trim(), dimens.chatStiker, BoxFit.cover)
          else ...[
            if (isPhoto) gambar(photoUrl, dimens.chatFotoMaks, BoxFit.cover),
            if (caption.isNotEmpty || !isPhoto)
              Padding(
                padding: EdgeInsets.only(top: isPhoto ? 6 : 0),
                child: Text(
                  isPhoto ? caption : m.body,
                  style: TextStyle(
                    color: warnaIsi,
                    fontSize: dimens.chatBodySp,
                    height: dimens.chatBodyLineHeight / dimens.chatBodySp,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: Text(
              '${m.edited ? 'diedit · ' : ''}${_clock(m.createdAt)}',
              style: TextStyle(color: warnaRedup, fontSize: 11),
            ),
          ),
        ],
      ),
    );
    final avatar = SizedBox(
      width: dimens.chatAvatar,
      child: showAuthor
          ? GestureDetector(
              onTap: profil,
              child: FramedAvatar(
                url: m.avatarUrl,
                size: dimens.chatAvatar,
                frameId: m.avatarFrame,
                userId: m.userId,
              ),
            )
          : null,
    );
    // Geser ke kanan untuk membalas, sama seperti chat global.
    return Dismissible(
      key: ValueKey(m.id),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: .25},
      confirmDismiss: (_) async {
        setState(() {
          _reply = m;
          _edit = null;
        });
        return false;
      },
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
              child: GestureDetector(onLongPress: () => _menu(m), child: card),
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
              ? const LoadingPage()
              : _error != null
              ? StatusPanel(title: _error!, onRetry: _load)
              : _messages.isEmpty
              ? const StatusPanel(
                  title: 'Belum ada pesan',
                  subtitle: 'Mulai percakapan dengan anggota clan.',
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
                  itemCount: _messages.length,
                  itemBuilder: (_, i) =>
                      AnimasiHemat(child: _bubble(_messages[i])),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
            child: BarInputChat(
              controller: _input,
              focusNode: _focus,
              petunjuk: 'Tulis pesan clan…',
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              onKirim: _send,
              mengirim: _sending,
              atas: [
                if (_edit != null)
                  ChatBalasBar(
                    ikon: KyoraIcons.edit,
                    judul: 'Edit pesan',
                    cuplikan: _edit!.caption.isEmpty ? 'Foto' : _edit!.caption,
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
                  TombolTambahChat(
                    aktif: !_sending,
                    aksi: [
                      (
                        ikon: KyoraIcons.sticker,
                        label: 'Stiker',
                        onTap: () => showKyoraSheet<void>(
                          context,
                          builder: (_) => StickerGifSheet(
                            jenisUpload: 'chat_clan',
                            tanpaGif: true,
                            onSend: _sendSticker,
                          ),
                        ),
                      ),
                      (ikon: KyoraIcons.image, label: 'Foto', onTap: _photo),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    if (widget.tertanam) return isi;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chat ${widget.clanName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            if (_online > 0)
              Text(
                '$_online online',
                style: TextStyle(color: K.textMuted, fontSize: 11),
              ),
          ],
        ),
      ),
      // Chat clan: glow aksen maks 8% (K.glowMaks).
      body: LatarClan(child: isi),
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
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: K.modalScrim,
      builder: (d) => StatefulBuilder(
        builder: (context, atur) => KyoraAlertDialog(
          judul: 'Atur tayangan Hall',
          labelKonfirmasi: 'Simpan',
          onKonfirmasi: () => Navigator.pop(d, true),
          anak: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  KyoraKolom(controller: animeTitle, label: 'Judul anime'),
                  KyoraKolom(controller: animeSlug, label: 'Slug anime'),
                  KyoraKolom(controller: episodeTitle, label: 'Judul episode'),
                  KyoraKolom(controller: episodeSlug, label: 'Slug episode'),
                  KyoraKolom(
                    controller: pos,
                    label: 'Posisi (detik)',
                    keyboardType: TextInputType.number,
                  ),
                  KyoraListGroup(
                    jarakBawah: 0,
                    baris: [
                      KyoraListRow(
                        judul: 'Sedang diputar',
                        ikon: KyoraIcons.playArrow,
                        jenis: KyoraJenisBaris.sakelar,
                        sakelar: play,
                        onSakelar: (v) => atur(() => play = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text('Clan Hall · ${widget.clanName}'),
        actions: [
          if (widget.canHost)
            IconButton(
              tooltip: 'Atur tayangan',
              onPressed: _atur,
              icon: Icon(
                KyoraIcons.settings,
                size: K.ikonAksi,
                color: K.textPrimary,
              ),
            ),
        ],
      ),
      body: LatarClan(
        child: _loading
            ? const LoadingPage()
            : _error != null
            ? StatusPanel(title: _error!, onRetry: _load)
            : Column(
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: K.surface1,
                      borderRadius: BorderRadius.circular(K.radiusKartu),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              KyoraIcons.liveTv,
                              color: K.accentText,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                r == null || r.animeTitle.isEmpty
                                    ? 'Belum ada tayangan'
                                    : r.animeTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: K.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (r != null && r.isPlaying)
                              Text(
                                'Live',
                                style: TextStyle(
                                  color: K.dangerText,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                          ],
                        ),
                        if (r != null && r.episodeTitle.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${r.episodeTitle} · ${(r.positionSeconds).round()} dtk',
                              style: TextStyle(
                                color: K.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (r != null && r.episodeSlug.isNotEmpty)
                              KyoraTombol(
                                label: 'Tonton',
                                ikon: KyoraIcons.playArrow,
                                onTap: () => openEpisodeSlug(
                                  context,
                                  r.episodeSlug,
                                  animeSlug: r.animeSlug,
                                  animeTitle: r.animeTitle,
                                ),
                              ),
                            const Spacer(),
                            Text(
                              '${d?.viewers.length ?? 0} penonton',
                              style: TextStyle(
                                color: K.textMuted,
                                fontSize: 11.5,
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
                        ? const StatusPanel(
                            title: 'Chat Hall kosong',
                            subtitle: 'Sapa penonton lain saat nobar.',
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
                                    FramedAvatar(
                                      url: m.avatarUrl,
                                      size: 32,
                                      frameId: m.avatarFrame,
                                      userId: m.userId,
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
                                                    admin:
                                                        m.userRole == 'admin',
                                                    tag: m.tag,
                                                    devTagStyle: m.devTagStyle,
                                                    adminTagStyle:
                                                        m.adminTagStyle,
                                                  ),
                                                  bingkai: bingkaiCentangUntuk(
                                                    developer: m.isDeveloper,
                                                    admin:
                                                        m.userRole == 'admin',
                                                    tag: m.tag,
                                                    devTagStyle: m.devTagStyle,
                                                    adminTagStyle:
                                                        m.adminTagStyle,
                                                  ),
                                                  avatarFrame: m.avatarFrame,
                                                  warna: K.textSecondary,
                                                  fontSize: 11,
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
                                                fontSize: 11,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                _clock(m.createdAt),
                                                style: TextStyle(
                                                  color: K.textMuted,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Text(
                                            m.body,
                                            style: TextStyle(
                                              color: K.textPrimary,
                                              fontSize: 13,
                                              height: 18 / 13,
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
  });
  final String clanId;
  final bool canManage;

  @override
  State<ClanGachaScreen> createState() => _ClanGachaScreenState();
}

class _ClanGachaScreenState extends State<ClanGachaScreen> {
  ClanGachaInfo? _info;
  Clan? _clan;
  String? _error, _pesanGalat;
  bool _loading = true, _sibuk = false, _mengisi = false, _meledak = false;
  int _saldoKas = 0, _maxLeg = 50, _maxMyth = 100;
  Color _warnaLedak = K.premium;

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
        _maxMyth = pity.$2;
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

  Color get _warnaAktif => warnaHexClan(_hexAktif, K.accent);

  String get _bentukAktif {
    final emblem = _terpasang('emblem');
    final ikon = emblem == null
        ? ''
        : (emblem.icon.isNotEmpty ? emblem.icon : emblem.symbol);
    if (ikon.isNotEmpty) return ikon;
    if ((_clan?.emblem ?? '').isNotEmpty) return _clan!.emblem;
    return _tierDariLevelClan(_clan?.level ?? 1);
  }

  Future<void> _tarik(int jumlah) async {
    if (_sibuk || !widget.canManage) return;
    setState(() {
      _sibuk = true;
      _pesanGalat = null;
      _mengisi = true;
    });
    // Server dipanggil bersamaan dengan animasi; ledakan menunggu keduanya.
    final permintaan = context.read<AppState>().cloud.clanGachaPull(
      widget.clanId,
      jumlah,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1650));
    try {
      final hasil = await permintaan;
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
      await Future<void>.delayed(const Duration(milliseconds: 580));
      if (!mounted) return;
      setState(() {
        _saldoKas = hasil.balanceAfter;
        _mengisi = false;
        _meledak = false;
      });
      await showDialog<void>(
        context: context,
        barrierColor: K.modalScrim,
        builder: (_) => _PopupHasilClan(hasil: hasil, warnaAksen: _warnaAktif),
      );
      await _muat();
    } catch (e) {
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

  Future<void> _pasang(ClanGachaItem item) async {
    if (_sibuk || !widget.canManage || item.equipped) return;
    setState(() => _sibuk = true);
    try {
      await context.read<AppState>().cloud.clanGachaEquip(
        widget.clanId,
        item.id,
      );
      await _muat();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  void _bukaRiwayat() {
    final info = _info;
    if (info == null) return;
    showDialog<void>(
      context: context,
      barrierColor: K.modalScrim,
      builder: (d) => PopupGacha(
        judul: 'Riwayat Tempa',
        aksen: _warnaAktif,
        ikon: BentukBadgeClan(tier: 'mahkota', warna: K.premium, ukuran: 44),
        skalaAwal: .84,
        dampingRatio: .55,
        tinggiMaks: 430,
        jarakIkonJudul: 6,
        onTutup: () => Navigator.pop(d),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (info.history.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'Belum ada riwayat tempa di clan ini.',
                  style: TextStyle(color: K.textMuted, fontSize: 12.5),
                ),
              )
            else
              for (final h in info.history) _barisRiwayat(h),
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
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: K.surface1,
        borderRadius: BorderRadius.circular(K.radiusBaris),
      ),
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
                  style: KyoraTeks.judulBaris,
                ),
                Text(
                  '$penarik${_relatif(h.createdAt)}'
                  '${h.isDuplicate ? ' · Kembar +${h.refundKyrstal}' : ' · Baru'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KyoraTeks.caption,
                ),
              ],
            ),
          ),
          Text(
            labelRarityClan(h.rarity),
            style: TextStyle(
              color: K.teksMakna(warnaR),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  void _bukaHadiah() {
    final info = _info;
    if (info == null) return;
    showDialog<void>(
      context: context,
      barrierColor: K.modalScrim,
      builder: (_) => _DaftarHadiahClan(
        info: info,
        tagClan: _clan?.tag ?? '',
        levelClan: _clan?.level ?? 1,
        hexAktif: _hexAktif,
        bentukAktif: _bentukAktif,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Gacha Clan')),
      body: LatarClan(
        child: _loading && info == null
            ? const LoadingPage()
            : info == null
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: StatusPanel(
                  title: 'Gacha Clan Gagal Dimuat',
                  subtitle: _error ?? 'Terjadi kesalahan.',
                  onRetry: _muat,
                ),
              )
            : RefreshIndicator(
                onRefresh: _muat,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    2,
                    16,
                    K.ruangBawahAman,
                  ),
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
                      pityMyth: info.pullsSinceMythic,
                      maxMyth: _maxMyth,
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
                      Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text(
                          'Hanya Leader & Vice Leader yang bisa tempa',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: K.textMuted,
                            fontSize: 11.5,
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
                            color: K.premium,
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
                        aksen: K.info,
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
                            color: K.danger,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    _koleksi(info),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _kartuKas() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      // Banner kas: glow warna clan maks 8% di atas surface1.
      gradient: LinearGradient(
        colors: [
          _warnaAktif.withValues(alpha: K.glowMaks),
          K.surface1,
        ],
      ),
      borderRadius: BorderRadius.circular(K.radiusKartu),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kas clan',
                style: TextStyle(
                  color: K.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const IkonKyrstal(ukuran: 32),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      formatAngkaGacha(_saldoKas),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: K.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        fontFeatures: KyoraTeks.fiturAngkaTabular,
                      ),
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

  /// Koleksi dimiliki + pasang (di Kotlin ada di Kelola › Badge; jalur pasang
  /// Flutter di Kelola hanya daftar, jadi grid setara `KartuKoleksiClan`
  /// dipertahankan di sini).
  Widget _koleksi(ClanGachaInfo info) {
    final punya = info.items.where((i) => i.owned).toList()
      ..sort(
        (a, b) =>
            urutanRarityClan(b.rarity).compareTo(urutanRarityClan(a.rarity)),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeaderKoleksi(
          judul: 'Koleksi',
          jumlah: punya.length,
          total: info.items.length,
          aksen: _warnaAktif,
          onRefresh: _muat,
        ),
        if (punya.isEmpty)
          Text(
            'Belum punya item dari gacha.',
            style: TextStyle(color: K.textMuted, fontSize: 12),
          )
        else
          for (var awal = 0; awal < punya.length; awal += 3)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = awal; i < awal + 3; i++) ...[
                    if (i > awal) const SizedBox(width: 8),
                    Expanded(
                      child: i < punya.length
                          ? _kartuKoleksi(punya[i])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
      ],
    );
  }

  Widget _kartuKoleksi(ClanGachaItem item) {
    final warnaR = warnaRarityClan(item.rarity);
    final warnaItem = warnaHexClan(item.colorHex, warnaR);
    final bisaPasang = widget.canManage && !item.equipped && !_sibuk;
    return GestureDetector(
      onTap: bisaPasang ? () => _pasang(item) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          // Blok raritas: tint warna raritas di atas surface1.
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              warnaR.withValues(alpha: item.equipped ? .18 : .12),
              K.surface1,
            ],
          ),
          borderRadius: BorderRadius.circular(K.radiusBaris),
        ),
        child: Column(
          children: [
            VisualItemGachaClan(
              kind: item.kind,
              hex: item.colorHex,
              icon: item.icon.isNotEmpty ? item.icon : item.symbol,
              warnaItem: warnaItem,
              ukuran: 44,
            ),
            const SizedBox(height: 8),
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: K.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${labelRarityClan(item.rarity)} · '
              '${item.kind == 'warna' ? 'Warna' : 'Emblem'}',
              maxLines: 1,
              style: TextStyle(
                color: K.teksMakna(warnaR),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            if (item.equipped)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: K.success.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Text(
                  'Dipakai',
                  style: TextStyle(
                    color: K.success,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            else if (widget.canManage)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: K.accent,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  _sibuk ? '...' : 'Pasang',
                  style: TextStyle(
                    color: K.onAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              Text(
                'Dimiliki',
                style: TextStyle(
                  color: K.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Popup hasil tempa: kartu terbuka satu-satu, jeda per raritas.
// ---------------------------------------------------------------------------

class _PopupHasilClan extends StatefulWidget {
  const _PopupHasilClan({required this.hasil, required this.warnaAksen});
  final ClanGachaPull hasil;
  final Color warnaAksen;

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
      ikon: BentukBadgeClan(tier: 'mahkota', warna: K.premium, ukuran: 44),
      skalaAwal: .84,
      dampingRatio: .55,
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
              style: TextStyle(color: K.textMuted, fontSize: 11),
            ),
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
              color: K.textPrimary,
              fontSize: besar ? 16 : 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${labelRarityClan(h.rarity)} · '
            '${h.kind == 'warna' ? 'Warna' : 'Emblem'}',
            maxLines: 1,
            style: TextStyle(
              color: K.teksMakna(warnaR),
              fontSize: besar ? 12 : 11,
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
                    color: h.isDuplicate ? K.textMuted : K.premiumText,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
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
      latar: K.backgroundBottom,
      warnaTutup: K.accentText,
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
          childAspectRatio: .8,
        ),
        itemCount: daftar.length,
        itemBuilder: (_, i) {
          final item = daftar[i];
          final w = warnaRarityClan(item.rarity);
          return GestureDetector(
            onTap: () => _pratinjau(item),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              decoration: BoxDecoration(
                color: w.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(16),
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
                    style: TextStyle(
                      color: K.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    item.kind == 'warna' ? 'Warna' : 'Emblem',
                    style: KyoraTeks.caption,
                  ),
                  if (item.owned)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        item.equipped ? 'Dipakai' : 'Dimiliki',
                        style: TextStyle(
                          color: item.equipped ? K.successText : K.teksMakna(w),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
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
    showDialog<void>(
      context: context,
      barrierColor: K.modalScrim,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: GestureDetector(
          onTap: () => Navigator.pop(d),
          child: KyoraSurface(
            level: KyoraSurfaceLevel.modal,
            borderRadius: BorderRadius.circular(K.radiusPopup),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Blok raritas solid di kepala popup (§2.3/§7.3).
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: w,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(K.radiusPopup),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                VisualItemGachaClan(
                  kind: item.kind,
                  hex: item.colorHex,
                  icon: item.icon.isNotEmpty ? item.icon : item.symbol,
                  warnaItem: warnaHexClan(item.colorHex, w),
                  ukuran: 92,
                ),
                const SizedBox(height: 14),
                Text(
                  'Pratinjau Badge Anggota:',
                  style: TextStyle(color: K.textMuted, fontSize: 11),
                ),
                const SizedBox(height: 6),
                if (widget.tagClan.isNotEmpty)
                  PlatClan(
                    tag: widget.tagClan,
                    emblem: emblemPreview,
                    warna: warnaHexClan(hexPreview, w),
                    level: widget.levelClan,
                    tinggi: 44,
                  ),
                const SizedBox(height: 14),
                Text(
                  item.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: K.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  '${labelRarityClan(item.rarity)} · '
                  '${item.kind == 'warna' ? 'Warna Badge' : 'Emblem Badge'}',
                  style: TextStyle(
                    color: K.teksMakna(w),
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
                      style: TextStyle(color: K.textMuted, fontSize: 11.5),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(18, 14, 18, 20),
                  child: Text(
                    'Ketuk untuk menutup',
                    style: TextStyle(color: K.textMuted, fontSize: 11),
                  ),
                ),
              ],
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
      anak: KyoraKolom(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        label: label,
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
      anak: KyoraKolom(controller: note, autofocus: true, label: 'Catatan'),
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Kas Clan')),
      body: LatarClan(
        child: _loading
            ? const LoadingPage()
            : _error != null
            ? StatusPanel(title: _error!, onRetry: _load)
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    K.ruangBawahAman,
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: K.surface1,
                        borderRadius: BorderRadius.circular(K.radiusKartu),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Saldo kas clan',
                            style: TextStyle(
                              color: K.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${d!.wallet.balance} Kyrstal',
                            style: TextStyle(
                              color: K.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              fontFeatures: KyoraTeks.fiturAngkaTabular,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Masuk ${d.wallet.totalIn} · Keluar ${d.wallet.totalOut}',
                            style: TextStyle(color: K.textMuted, fontSize: 11),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              KyoraTombol(
                                label: 'Donasi',
                                ikon: KyoraIcons.gift,
                                onTap: _busy ? null : _donate,
                              ),
                              if (widget.canSpend) ...[
                                KyoraTombol(
                                  label: 'Pengeluaran',
                                  ikon: KyoraIcons.shop,
                                  jenis: KyoraJenisTombol.sekunder,
                                  onTap: _busy ? null : _spend,
                                ),
                                KyoraTombol(
                                  label: 'Beli slot',
                                  ikon: KyoraIcons.groups,
                                  jenis: KyoraJenisTombol.sekunder,
                                  onTap: _busy ? null : _slots,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Riwayat transaksi',
                      style: TextStyle(
                        color: K.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (d.items.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(
                              KyoraIcons.history,
                              color: K.textMuted,
                              size: 32,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Belum ada transaksi kas clan.',
                              style: TextStyle(
                                color: K.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    for (final t in d.items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          KyoraIcons.tukar,
                          color: t.amount >= 0 ? K.success : K.danger,
                          size: 18,
                        ),
                        title: Text(
                          '${t.txType} · ${t.amount >= 0 ? '+' : ''}${t.amount}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        subtitle: Text(
                          '${t.actorName.isEmpty ? 'Sistem' : t.actorName}${t.note.isEmpty ? '' : ' · ${t.note}'} · ${_relatif(t.createdAt)}',
                          style: TextStyle(color: K.textMuted, fontSize: 10.5),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
