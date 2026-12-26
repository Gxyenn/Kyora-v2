import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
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
  });
  final String clanId, clanName;
  final bool canModerate;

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
    if (!mounted) return;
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
    final pick = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 88,
    );
    if (pick == null || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    try {
      final url = await uploadChatPhoto(
        context: context,
        file: pick,
        jenis: 'chat_clan',
      );
      await cloud.sendClanChat(
        widget.clanId,
        '#imgs $url',
        replyId: _reply?.id ?? '',
      );
      if (!mounted) return;
      setState(() => _reply = null);
      await _poll();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Future<void> _menu(ClanChatMessage m) async {
    final me = context.read<AppState>().user?.id;
    final mine = m.userId == me;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: K.sheetSurface,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Balas'),
              onTap: () => Navigator.pop(sheet, 'reply'),
            ),
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text('Lihat profil ${m.name}'),
              onTap: () => Navigator.pop(sheet, 'profile'),
            ),
            if (m.canEditBy(me))
              ListTile(
                leading: Icon(KyoraIcons.edit, color: K.accent),
                title: const Text('Edit'),
                onTap: () => Navigator.pop(sheet, 'edit'),
              ),
            if (mine)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: K.rose,
                ),
                title: const Text('Hapus pesan'),
                onTap: () => Navigator.pop(sheet, 'delete'),
              ),
            if (!mine && widget.canModerate) ...[
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: K.rose,
                ),
                title: const Text('Hapus (moderasi)'),
                onTap: () => Navigator.pop(sheet, 'delete'),
              ),
              ListTile(
                leading: const Icon(Icons.volume_off_rounded),
                title: const Text('Bisukan 30 menit'),
                onTap: () => Navigator.pop(sheet, 'mute'),
              ),
              ListTile(
                leading: Icon(KyoraIcons.volumeUp, color: K.accent),
                title: Text(
                  _isMuted(m.userId)
                      ? 'Buka bisu (sedang dibisukan)'
                      : 'Buka bisu',
                ),
                onTap: () => Navigator.pop(sheet, 'unmute'),
              ),
            ],
          ],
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
    final frameId = m.avatarFrame;
    return GestureDetector(
      onLongPress: () => _menu(m),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          textDirection: mine ? TextDirection.rtl : TextDirection.ltr,
          children: [
            GestureDetector(
              onTap: () =>
                  openPage(context, PublicProfileScreen(userId: m.userId)),
              child: FramedAvatar(url: m.avatarUrl, size: 34, frameId: frameId),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: mine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    children: [
                      Flexible(
                        child: NamaBercentangUser(
                          nama: m.name,
                          centang: warnaCentang(
                            developer: m.isDeveloper,
                            admin: m.userRole == 'admin',
                            tag: m.userTag,
                            devTagStyle: m.devTagStyle,
                            adminTagStyle: m.adminTagStyle,
                          ),
                          bingkai: bingkaiCentangUntuk(
                            developer: m.isDeveloper,
                            admin: m.userRole == 'admin',
                            tag: m.userTag,
                            devTagStyle: m.devTagStyle,
                            adminTagStyle: m.adminTagStyle,
                          ),
                          avatarFrame: m.avatarFrame,
                          warna: K.muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 5),
                      LencanaPeranUser(
                        developer: m.isDeveloper,
                        admin: m.userRole == 'admin',
                        tag: m.userTag,
                        devTagStyle: m.devTagStyle,
                        adminTagStyle: m.adminTagStyle,
                        fontSize: 8.5,
                      ),
                      if (_clanRoleChip(m.role) != null) ...[
                        const SizedBox(width: 5),
                        _clanRoleChip(m.role)!,
                      ],
                      if (m.online)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(Icons.circle, size: 6, color: K.success),
                        ),
                      if (_isMuted(m.userId))
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.volume_off_rounded,
                            size: 11,
                            color: K.rose,
                            semanticLabel: 'Dibisukan',
                          ),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        _clock(m.createdAt),
                        style: const TextStyle(color: K.muted, fontSize: 9.5),
                      ),
                      if (m.edited)
                        const Text(
                          ' · diedit',
                          style: TextStyle(color: K.muted, fontSize: 9.5),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  if (m.replyId.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: K.surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.replyName.isEmpty ? 'Balasan' : m.replyName,
                            style: TextStyle(
                              color: K.accent,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            m.replyPreview.isEmpty ? 'Pesan' : m.replyPreview,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (isSticker)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        resolveMediaUrl(m.body.substring(5).trim()),
                        width: 110,
                        height: 110,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox(
                          width: 90,
                          height: 60,
                          child: Center(
                            child: Icon(
                              Icons.broken_image_rounded,
                              color: K.muted,
                            ),
                          ),
                        ),
                      ),
                    )
                  else if (isPhoto)
                    Column(
                      crossAxisAlignment: mine
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            resolveMediaUrl(photoUrl),
                            width: 190,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox(
                              width: 160,
                              height: 110,
                              child: Center(
                                child: Icon(
                                  Icons.broken_image_rounded,
                                  color: K.muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (caption.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              caption,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ),
                      ],
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: mine
                            ? K.action.withValues(alpha: .22)
                            : K.surface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        m.body,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 13,
                          height: 1.35,
                        ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: K.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Chat ${widget.clanName}'),
            if (_online > 0)
              Text(
                '$_online online',
                style: const TextStyle(color: K.muted, fontSize: 11),
              ),
          ],
        ),
      ),
      body: Column(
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
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) => _bubble(_messages[i]),
                  ),
          ),
          if (_edit != null)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(KyoraIcons.edit, size: 16, color: K.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mengedit pesan',
                          style: TextStyle(
                            color: K.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _edit!.caption.isEmpty ? 'Foto' : _edit!.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() {
                      _edit = null;
                      _input.clear();
                    }),
                  ),
                ],
              ),
            ),
          if (_reply != null)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Membalas ${_reply!.name}',
                          style: TextStyle(
                            color: K.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _reply!.isSticker
                              ? 'Stiker'
                              : _reply!.caption.isEmpty
                              ? 'Foto'
                              : _reply!.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _reply = null),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Stiker & GIF',
                    onPressed: _edit != null
                        ? null
                        : () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: K.sheetSurface,
                            builder: (_) => StickerGifSheet(
                              jenisUpload: 'chat_clan',
                              onSend: _sendSticker,
                            ),
                          ),
                    icon: Icon(KyoraIcons.sticker, color: K.accent, size: 22),
                  ),
                  IconButton(
                    tooltip: 'Foto',
                    onPressed: _sending || _edit != null ? null : _photo,
                    icon: Icon(KyoraIcons.image, color: K.accent, size: 22),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: dekorasiChat('Tulis pesan clan…'),
                    ),
                  ),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: Icon(Icons.send_rounded, color: K.accent),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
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
      builder: (d) => StatefulBuilder(
        builder: (context, atur) => AlertDialog(
          backgroundColor: K.sheetSurface,
          title: const Text('Atur tayangan Hall'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: animeTitle,
                  decoration: const InputDecoration(labelText: 'Judul anime'),
                ),
                TextField(
                  controller: animeSlug,
                  decoration: const InputDecoration(labelText: 'Slug anime'),
                ),
                TextField(
                  controller: episodeTitle,
                  decoration: const InputDecoration(labelText: 'Judul episode'),
                ),
                TextField(
                  controller: episodeSlug,
                  decoration: const InputDecoration(labelText: 'Slug episode'),
                ),
                TextField(
                  controller: pos,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Posisi (detik)',
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sedang diputar'),
                  value: play,
                  onChanged: (v) => atur(() => play = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Simpan'),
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
    return Scaffold(
      backgroundColor: K.background,
      appBar: AppBar(
        title: Text('Clan Hall · ${widget.clanName}'),
        actions: [
          if (widget.canHost)
            IconButton(
              tooltip: 'Atur tayangan',
              onPressed: _atur,
              icon: const Icon(Icons.tune_rounded),
            ),
        ],
      ),
      body: _loading
          ? const LoadingPage()
          : _error != null
          ? StatusPanel(title: _error!, onRetry: _load)
          : Column(
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: K.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.live_tv_rounded,
                            color: K.accent,
                            size: 18,
                          ),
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
                            const Text(
                              'LIVE',
                              style: TextStyle(
                                color: K.rose,
                                fontSize: 10,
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
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (r != null && r.episodeSlug.isNotEmpty)
                            FilledButton.icon(
                              onPressed: () => openEpisodeSlug(
                                context,
                                r.episodeSlug,
                                animeSlug: r.animeSlug,
                                animeTitle: r.animeTitle,
                              ),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: const Text('Tonton'),
                            ),
                          const Spacer(),
                          Text(
                            '${d?.viewers.length ?? 0} penonton',
                            style: const TextStyle(
                              color: K.muted,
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
                                            fontSize: 12.5,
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
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _chat,
                            maxLength: 300,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: const InputDecoration(
                              hintText: 'Chat Hall…',
                              counterText: '',
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _sending ? null : _send,
                          icon: Icon(Icons.send_rounded, color: K.accent),
                        ),
                      ],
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
  Color _warnaLedak = K.gold;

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
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'Belum ada riwayat tempa di clan ini.',
                  style: TextStyle(color: K.muted, fontSize: 12.5),
                ),
              )
            else
              for (final h in info.history) _barisRiwayat(h),
            const SizedBox(height: 6),
            TombolPopupGacha(
              label: 'Tutup',
              aksen: _warnaAktif,
              paddingVertikal: 12,
              fontSize: 13.5,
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
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0x0FFFFFFF),
        borderRadius: BorderRadius.circular(14),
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
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '$penarik${_relatif(h.createdAt)}'
                  '${h.isDuplicate ? ' · Kembar +${h.refundKyrstal}' : ' · BARU'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          Text(
            labelRarityClan(h.rarity),
            style: TextStyle(
              color: warnaR,
              fontSize: 10.5,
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
      backgroundColor: K.background,
      appBar: AppBar(title: const Text('Gacha Clan')),
      body: _loading && info == null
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
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text(
                        'Hanya Leader & Vice Leader yang bisa tempa',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: K.muted,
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
                  const SizedBox(height: 20),
                  _koleksi(info),
                ],
              ),
            ),
    );
  }

  Widget _kartuKas() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [_warnaAktif.withValues(alpha: .16), const Color(0x08FFFFFF)],
      ),
      borderRadius: BorderRadius.circular(22),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Kas clan',
                style: TextStyle(
                  color: K.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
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
                      fontWeight: FontWeight.w900,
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
          const Text(
            'Belum punya item dari gacha.',
            style: TextStyle(color: K.muted, fontSize: 12),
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
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              warnaR.withValues(alpha: item.equipped ? .22 : .10),
              const Color(0x08FFFFFF),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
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
              style: const TextStyle(
                color: K.text,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${labelRarityClan(item.rarity)} · '
              '${item.kind == 'warna' ? 'Warna' : 'Emblem'}',
              maxLines: 1,
              style: TextStyle(
                color: warnaR,
                fontSize: 9.5,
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
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              const Text(
                'Dimiliki',
                style: TextStyle(
                  color: K.muted,
                  fontSize: 9.5,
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
            fontSize: 13.5,
            onClick: () => Navigator.pop(context),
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
                    fontSize: 10.5,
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
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: GestureDetector(
          onTap: () => Navigator.pop(d),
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
                    level: widget.levelClan,
                    tinggi: 44,
                  ),
                const SizedBox(height: 14),
                Text(
                  item.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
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
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Lanjut'),
          ),
        ],
      ),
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Catatan pengeluaran'),
        content: TextField(
          controller: note,
          autofocus: true,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Catatan'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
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
      backgroundColor: K.background,
      appBar: AppBar(title: const Text('Kas Clan')),
      body: _loading
          ? const LoadingPage()
          : _error != null
          ? StatusPanel(title: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: K.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Saldo kas clan',
                          style: TextStyle(color: K.muted, fontSize: 11.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${d!.wallet.balance} Kyrstal',
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Masuk ${d.wallet.totalIn} · Keluar ${d.wallet.totalOut}',
                          style: const TextStyle(color: K.muted, fontSize: 11),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: _busy ? null : _donate,
                              icon: const Icon(
                                Icons.volunteer_activism_rounded,
                                size: 17,
                              ),
                              label: const Text('Donasi'),
                            ),
                            if (widget.canSpend) ...[
                              FilledButton.icon(
                                style: tombolLembut,
                                onPressed: _busy ? null : _spend,
                                icon: const Icon(
                                  Icons.payments_rounded,
                                  size: 17,
                                ),
                                label: const Text('Pengeluaran'),
                              ),
                              FilledButton.icon(
                                style: tombolLembut,
                                onPressed: _busy ? null : _slots,
                                icon: const Icon(
                                  Icons.group_add_rounded,
                                  size: 17,
                                ),
                                label: const Text('Beli slot'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Riwayat transaksi',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (d.items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Belum ada transaksi kas clan.',
                        style: TextStyle(color: K.muted, fontSize: 12),
                      ),
                    ),
                  for (final t in d.items)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        t.amount >= 0
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        color: t.amount >= 0 ? K.success : K.rose,
                        size: 18,
                      ),
                      title: Text(
                        '${t.txType} · ${t.amount >= 0 ? '+' : ''}${t.amount}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      subtitle: Text(
                        '${t.actorName.isEmpty ? 'Sistem' : t.actorName}${t.note.isEmpty ? '' : ' · ${t.note}'} · ${_relatif(t.createdAt)}',
                        style: const TextStyle(color: K.muted, fontSize: 10.5),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
