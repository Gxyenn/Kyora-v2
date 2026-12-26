import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/chat_extras.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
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
  final List<ClanChatMessage> _messages = [];
  Timer? _timer;
  bool _loading = true, _sending = false;
  String? _error;
  int _online = 0;
  ClanChatMessage? _reply;
  String _lastAt = '';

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
        _lastAt = _messages.isEmpty ? '' : _messages.last.createdAt;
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
    if (!mounted || _lastAt.isEmpty) return;
    try {
      final page = await context.read<AppState>().cloud.clanChat(
        widget.clanId,
        after: _lastAt,
      );
      if (!mounted) return;
      final fresh = page.items.reversed
          .where((m) => _messages.every((x) => x.id != m.id))
          .toList();
      if (fresh.isNotEmpty) {
        setState(() {
          _messages.addAll(fresh);
          _lastAt = fresh.last.createdAt;
          _online = page.onlineCount;
        });
        _scrollBottom();
      } else if (page.onlineCount != _online) {
        setState(() => _online = page.onlineCount);
      }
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
    setState(() => _sending = true);
    try {
      await context.read<AppState>().cloud.sendClanChat(
        widget.clanId,
        text,
        replyId: _reply?.id ?? '',
      );
      if (!mounted) return;
      _input.clear();
      setState(() => _reply = null);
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
            ],
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    try {
      if (choice == 'reply') {
        setState(() => _reply = m);
      } else if (choice == 'profile') {
        await openPage(context, PublicProfileScreen(userId: m.userId));
      } else if (choice == 'delete') {
        await cloud.deleteClanChat(widget.clanId, m.id);
        if (!mounted) return;
        setState(() => _messages.removeWhere((x) => x.id == m.id));
      } else if (choice == 'mute') {
        await cloud.muteClanMember(widget.clanId, m.userId);
        if (mounted) message(context, 'Anggota dibisukan 30 menit.');
      }
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Widget _bubble(ClanChatMessage m) {
    final mine = m.userId == context.read<AppState>().user?.id;
    final isSticker = m.body.startsWith('#stk ');
    final isPhoto = m.body.startsWith('#imgs ');
    final photoUrl = isPhoto
        ? m.body.split('\n').first.substring(6).split('|').first.trim()
        : '';
    final caption = isPhoto
        ? m.body.split('\n').skip(1).join('\n').trim()
        : m.body;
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
                        child: Text(
                          m.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (m.online)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(Icons.circle, size: 6, color: K.success),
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
                        border: Border(
                          left: BorderSide(color: K.accent, width: 2),
                        ),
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
                          _reply!.body,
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
                    onPressed: () => showModalBottomSheet<void>(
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
                    onPressed: _sending ? null : _photo,
                    icon: Icon(KyoraIcons.image, color: K.accent, size: 22),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Tulis pesan…',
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
                                        Text(
                                          '${m.name} · ${_clock(m.createdAt)}',
                                          style: const TextStyle(
                                            color: K.muted,
                                            fontSize: 10,
                                          ),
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
// Gacha Clan (emblem & warna)
// ---------------------------------------------------------------------------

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
  String? _error;
  bool _loading = true, _busy = false;
  List<ClanGachaResult> _hasil = [];
  String _jenis = 'emblem';
  int _saldo = 0;
  Map<String, int> _peluang = {}, _jaminan = {};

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
      final info = await context.read<AppState>().cloud.clanGacha(
        widget.clanId,
      );
      if (!mounted) return;
      final cloud = context.read<AppState>().cloud;
      final kas = await cloud.clanWallet(widget.clanId);
      final mentah = objectOf(
        (await cloud.call('GET', '/clan/${widget.clanId}/gacha'))['data'],
      );
      final aturan = objectOf(
        (await cloud.call('GET', '/clan/config'))['data'],
      );
      if (!mounted) return;
      setState(() {
        _saldo = kas.wallet.balance;
        _peluang = {
          for (final e in objectOf(mentah['rates']).entries)
            e.key: intOf(e.value),
        };
        _jaminan = {
          'L': intOf(aturan['pity_legendary'], 50),
          'M': intOf(aturan['pity_mythic'], 100),
        };
        _info = info;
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

  Future<void> _pull(int count) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await context.read<AppState>().cloud.clanGachaPull(
        widget.clanId,
        count,
      );
      if (!mounted) return;
      setState(() => _hasil = res.results);
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _equip(ClanGachaItem item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().cloud.clanGachaEquip(
        widget.clanId,
        item.id,
      );
      await _load();
      if (mounted) message(context, '${item.name} dipasang.');
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Color _hex(String s) {
    final clean = s.replaceAll('#', '');
    final v = int.tryParse(clean, radix: 16);
    if (v == null) return K.accent;
    return Color(clean.length <= 6 ? 0xFF000000 | v : v);
  }

  static const _langka = [
    ('C', 'Common', Color(0xFFAAB4C8)),
    ('R', 'Rare', Color(0xFF4FA8FF)),
    ('E', 'Epic', Color(0xFFB794F6)),
    ('L', 'Legendary', Color(0xFFF5B301)),
    ('M', 'Mythic', Color(0xFFFF4D6D)),
  ];

  Widget _pity(String nama, int n, int maks, Color warna) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(nama)),
            Text(
              '${ribuan(n)} / ${ribuan(maks)}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 6),
        BarClan(maks > 0 ? n / maks : 0, warna: warna),
      ],
    ),
  );

  Widget _gambar(String kind, String icon, Color warna, double ukuran) =>
      kind == 'warna'
      ? CircleAvatar(radius: ukuran / 2, backgroundColor: warna)
      : MedaliEmblem(emblem: icon, warna: warna, ukuran: ukuran);

  /// Panggung: hasil tarikan terakhir, atau pamer item terlangka.
  Widget _panggung(ClanGachaInfo info) {
    final pamer =
        info.items
            .where((e) => (e.kind == 'warna') == (_jenis == 'warna'))
            .toList()
          ..sort((a, b) => a.weight.compareTo(b.weight));
    return Container(
      constraints: const BoxConstraints(minHeight: 220),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const RadialGradient(
          colors: [Color(0xFF33407A), Color(0xFF131A36)],
          radius: 1,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      alignment: Alignment.center,
      child: _busy
          ? const CircularProgressIndicator()
          : TweenAnimationBuilder<double>(
              key: ObjectKey(_hasil),
              tween: Tween(begin: .6, end: 1),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 14,
                runSpacing: 14,
                children: _hasil.isEmpty
                    ? [
                        for (final it in pamer.take(8))
                          _gambar(it.kind, it.icon, _hex(it.colorHex), 54),
                      ]
                    : [
                        for (final h in _hasil)
                          SizedBox(
                            width: 62,
                            child: Column(
                              children: [
                                _gambar(h.kind, h.icon, _hex(h.colorHex), 52),
                                Text(
                                  h.isDuplicate
                                      ? '+${h.refundKyrstal}'
                                      : h.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                      ],
              ),
            ),
    );
  }

  Widget _ubin(ClanGachaItem it) {
    final warna = _hex(it.colorHex);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: it.equipped ? warna : warna.withValues(alpha: .25),
          width: it.equipped ? 2 : 1,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Opacity(
            opacity: it.owned ? 1 : .35,
            child: _gambar(it.kind, it.icon, warna, 48),
          ),
          const SizedBox(height: 4),
          Text(
            it.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
          Text(
            it.equipped
                ? 'Terpasang'
                : it.owned
                ? 'Pasang'
                : 'Terkunci',
            style: TextStyle(
              fontSize: 10,
              color: it.equipped ? K.success : K.muted,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      backgroundColor: K.background,
      appBar: AppBar(title: const Text('Gacha Clan')),
      body: _loading
          ? const LoadingPage()
          : _error != null
          ? StatusPanel(title: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  KartuClan(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Treasury clan\nDipakai untuk pull gacha',
                          ),
                        ),
                        Text(
                          '💎 ${ribuan(_saldo)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'emblem', label: Text('Emblem')),
                      ButtonSegment(value: 'warna', label: Text('Warna')),
                    ],
                    selected: {_jenis},
                    onSelectionChanged: (v) => setState(() => _jenis = v.first),
                  ),
                  const SizedBox(height: 12),
                  _panggung(info!),
                  const SizedBox(height: 12),
                  KartuClan(
                    child: Column(
                      children: [
                        for (final r in _langka)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    r.$2,
                                    style: TextStyle(
                                      color: r.$3,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text('${_peluang[r.$1] ?? 0}%'),
                              ],
                            ),
                          ),
                        _pity(
                          'Jaminan legendary',
                          info.pullsSinceLegendary,
                          _jaminan['L'] ?? 50,
                          emasClan,
                        ),
                        _pity(
                          'Jaminan mythic',
                          info.pullsSinceMythic,
                          _jaminan['M'] ?? 100,
                          const Color(0xFFFF4D6D),
                        ),
                      ],
                    ),
                  ),
                  if (widget.canManage)
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: _busy ? null : () => _pull(1),
                            child: Text('Pull 1× · ${ribuan(info.costSingle)}'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: biruClan,
                            ),
                            onPressed: _busy ? null : () => _pull(10),
                            child: Text('Pull 10× · ${ribuan(info.costTen)}'),
                          ),
                        ),
                      ],
                    )
                  else
                    const Text(
                      'Hanya Leader atau Vice yang bisa menarik gacha.',
                      style: TextStyle(color: K.muted),
                    ),
                  const SizedBox(height: 16),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 3,
                    childAspectRatio: .72,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    children: [
                      for (final it in info.items.where(
                        (e) => (e.kind == 'warna') == (_jenis == 'warna'),
                      ))
                        InkWell(
                          onTap: widget.canManage && it.owned && !it.equipped
                              ? () => _equip(it)
                              : null,
                          child: _ubin(it),
                        ),
                    ],
                  ),
                  if (info.history.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Riwayat tarikan',
                      style: TextStyle(
                        color: K.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    for (final h in info.history.take(15))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          h.kind == 'warna'
                              ? Icons.palette_rounded
                              : Icons.shield_rounded,
                          color: _hex(h.colorHex),
                        ),
                        title: Text(
                          '${h.rarity} · ${h.itemName}${h.isDuplicate ? ' · duplikat +${h.refundKyrstal}' : ''}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        subtitle: Text(
                          '${h.actorName.isEmpty ? 'Anggota' : h.actorName} · ${_relatif(h.createdAt)}',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                  ],
                ],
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
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _spend,
                                icon: const Icon(
                                  Icons.payments_rounded,
                                  size: 17,
                                ),
                                label: const Text('Pengeluaran'),
                              ),
                              OutlinedButton.icon(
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
