import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import 'public_profile_screen.dart';
import '../widgets/verified_badge.dart';

/// Lembar komentar episode — port `CommentsSection.kt`: komentar terbaru di atas,
/// balasan bertingkat bergaris penghubung, suka optimis, hapus, sematan Developer,
/// urutan Populer/Terbaru, batas komentar per episode, dan jeda kirim.
class CommentsSheet extends StatefulWidget {
  const CommentsSheet({
    super.key,
    required this.episodeSlug,
    required this.animeSlug,
    this.inline = false,
  });
  final String episodeSlug, animeSlug;

  /// true = menyatu di halaman Tonton, false = lembar bawah.
  final bool inline;

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  static const _jedaDetik = 12;
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  final GlobalKey _composerKey = GlobalKey();
  final Map<String, GlobalKey> _commentKeys = {};
  List<CommentItem> _comments = [];
  final Map<String, _Suka> _suka = {};
  final Set<String> _collapsed = {};
  final Set<String> _likeBusy = {};
  CommentItem? _replyTo;
  bool _loading = true;
  bool _sending = false;
  bool _populer = false;
  int _tab = 0;
  String? _error;
  DateTime? _lastCommentAt;
  int _cooldown = 0;
  String? _highlightId;
  Timer? _refreshTimer, _cooldownTimer, _highlightTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      if (_input.text.trim().isEmpty && !_sending) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _cooldownTimer?.cancel();
    _highlightTimer?.cancel();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String id) => _commentKeys.putIfAbsent(id, GlobalKey.new);

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final app = context.read<AppState>();
      final list = await app.cloud.comments(
        widget.episodeSlug,
        sub: app.user?.id,
      );
      if (!mounted) return;
      setState(() {
        _comments = list;
        _suka.clear();
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (silent && _comments.isNotEmpty) return;
      setState(() {
        if (!silent) _comments = [];
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  bool _isPremium(UserProfile u) =>
      u.isPremium || u.isAdmin || u.isDeveloper || AppConfig.isOwner(u.email);

  int _limitFor(UserProfile u) => _isPremium(u) ? 15 : 5;

  int _countMine(List<CommentItem> list, String userId) {
    var n = 0;
    for (final c in list) {
      if (c.userId == userId) n++;
      n += _countMine(c.replies, userId);
    }
    return n;
  }

  int _countAll(List<CommentItem> list) =>
      list.fold(0, (total, c) => total + 1 + c.replyCount);

  void _startCooldown() {
    _lastCommentAt = DateTime.now();
    _cooldownTimer?.cancel();
    setState(() => _cooldown = _jedaDetik);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final last = _lastCommentAt;
      final left = last == null
          ? 0
          : _jedaDetik - DateTime.now().difference(last).inSeconds;
      final value = left < 0 ? 0 : left;
      if (value != _cooldown) setState(() => _cooldown = value);
      if (value <= 0) timer.cancel();
    });
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    final app = context.read<AppState>();
    final user = app.user;
    if (body.isEmpty || user == null || _sending) return;
    if (_cooldown > 0) return;
    final mine = _countMine(_comments, user.id);
    if (mine >= _limitFor(user)) return;
    final target = _replyTo;
    setState(() => _sending = true);
    try {
      await app.cloud.postComment(
        episodeSlug: widget.episodeSlug,
        animeSlug: widget.animeSlug,
        body: body,
        parentId: target?.id,
        author: {
          'id': user.id,
          'email': user.email,
          'name': user.name,
          'avatar_url': user.avatar,
          'role': user.role,
          'username': user.handle,
          'tag': user.tag,
          'is_developer': user.isDeveloper,
          'is_owner': AppConfig.isOwner(user.email),
        },
      );
      if (!mounted) return;
      _input.clear();
      if (target != null) {
        _openPathTo(target.id);
      }
      setState(() {
        _sending = false;
        _replyTo = null;
      });
      _startCooldown();
      await _load(silent: true);
      if (target != null && mounted) {
        _highlight(target.id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack(friendlyError(e));
    }
  }

  _Suka _stateOf(CommentItem c) => _suka[c.id] ?? _Suka(c.liked, c.likes);

  Future<void> _toggleLike(CommentItem c) async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null) {
      _snack('Masuk untuk menyukai komentar.');
      return;
    }
    if (_likeBusy.contains(c.id)) return;
    final before = _stateOf(c);
    final next = _Suka(
      !before.liked,
      (before.likes + (before.liked ? -1 : 1)).clamp(0, 1 << 30),
    );
    setState(() {
      _suka[c.id] = next;
      _likeBusy.add(c.id);
    });
    try {
      final total = await app.cloud.likeComment(c.id, next.liked, sub: user.id);
      if (!mounted) return;
      setState(() {
        _suka[c.id] = _Suka(next.liked, total);
        _likeBusy.remove(c.id);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _suka[c.id] = before;
        _likeBusy.remove(c.id);
      });
      _snack(friendlyError(e));
    }
  }

  Future<void> _delete(CommentItem c) async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null) return;
    final total = c.replyCount;
    final snippet = c.body.length > 110
        ? '${c.body.substring(0, 110)}…'
        : c.body;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Hapus komentar ini?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '"$snippet"',
              style: const TextStyle(color: K.muted, fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 10),
            Text(
              total == 0
                  ? 'Komentar ini akan dihapus permanen.'
                  : 'Komentar ini beserta $total balasannya akan dihapus permanen.',
              style: const TextStyle(color: K.rose, fontSize: 11),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Hapus', style: TextStyle(color: K.destructive)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await app.cloud.deleteComment(c.id, sub: user.id, email: user.email);
      if (!mounted) return;
      if (_replyTo?.id == c.id) setState(() => _replyTo = null);
      await _load(silent: true);
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  static const _bulan = [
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

  String _waktu(int millis) {
    if (millis <= 0) return 'baru saja';
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'baru saja';
    if (diff.inHours < 1) return '${diff.inMinutes} menit lalu';
    if (diff.inDays < 1) return '${diff.inHours} jam lalu';
    if (diff.inDays < 30) return '${diff.inDays} hari lalu';
    return '${d.day} ${_bulan[d.month - 1]} ${d.year}';
  }

  void _openPathTo(String id) {
    final path = _pathTo(_comments, id);
    for (final ancestor in path) {
      _collapsed.remove(ancestor);
    }
  }

  List<String> _pathTo(List<CommentItem> list, String id) {
    for (final c in list) {
      if (c.id == id) return [c.id];
      final inside = _pathTo(c.replies, id);
      if (inside.isNotEmpty) return [c.id, ...inside];
    }
    return const [];
  }

  void _highlight(String id) {
    _openPathTo(id);
    _highlightTimer?.cancel();
    if (mounted) {
      setState(() => _highlightId = id);
    }
    Future<void>.delayed(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      final ctx = _keyFor(id).currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: 0.25,
        );
      }
    });
    _highlightTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _highlightId == id) setState(() => _highlightId = null);
    });
  }

  void _focusComposer(CommentItem target) {
    setState(() => _replyTo = target);
    Future<void>.delayed(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      final ctx = _composerKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
      Future<void>.delayed(const Duration(milliseconds: 240), () {
        if (mounted) _focus.requestFocus();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final tinggi = MediaQuery.sizeOf(context).height * 0.78;
    final inline = widget.inline;
    final daftarGift = _comments.where((c) => c.isGift).toList();
    final daftarKomentar = _comments.where((c) => !c.isGift).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: inline ? 0 : bottom),
      child: SizedBox(
        height: inline ? null : tinggi,
        child: Column(
          mainAxisSize: inline ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                inline ? 0 : 16,
                0,
                inline ? 0 : 8,
                10,
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: K.accent.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _tab == 1 ? KyoraIcons.gift : KyoraIcons.chatBubble,
                      color: K.accent,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _tab == 1 ? 'Gift' : 'Komentar',
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.2,
                          ),
                        ),
                        Text(
                          _tab == 1
                              ? 'Giveaway Premium di episode ini'
                              : 'Bahas episode ini bersama yang lain',
                          style: const TextStyle(color: K.muted, fontSize: 9.5),
                        ),
                      ],
                    ),
                  ),
                  if (_tab == 0 && daftarKomentar.isNotEmpty)
                    Text(
                      '${_countAll(daftarKomentar)}',
                      style: TextStyle(
                        color: K.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  if (!inline)
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(KyoraIcons.close, size: 20),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: inline ? 0 : 16),
              child: _TabKomentarGift(
                aktif: _tab,
                onPilih: (value) => setState(() => _tab = value),
              ),
            ),
            const SizedBox(height: 12),
            if (_tab == 0) _buildComposer(app, user, inline),
            if (_tab == 0) const SizedBox(height: 16),
            if (_tab == 0)
              if (inline)
                _buildList(daftarKomentar)
              else
                Expanded(child: _buildList(daftarKomentar))
            else if (inline)
              _buildGiftList(daftarGift)
            else
              Expanded(child: _buildGiftList(daftarGift)),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(AppState app, UserProfile? user, bool inline) {
    final pad = inline ? 0.0 : 16.0;
    if (user == null) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: K.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(KyoraIcons.lock, color: K.accent, size: 18),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Masuk untuk berkomentar',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Komentar disimpan di akun Google-mu.',
                      style: TextStyle(color: K.muted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              Icon(KyoraIcons.chevronRight, color: K.muted, size: 16),
            ],
          ),
        ),
      );
    }
    final premium = _isPremium(user);
    final limit = _limitFor(user);
    final mine = _countMine(_comments, user.id);
    final reached = mine >= limit;
    if (reached) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: K.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Icon(
                premium ? KyoraIcons.star : KyoraIcons.lock,
                color: premium ? K.gold : K.accent,
                size: 16,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Batas $limit komentar per episode. Premium: 15 komentar.',
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    height: 15 / 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final hint = _cooldown > 0
        ? 'Tunggu $_cooldown detik sebelum berkomentar lagi…'
        : _replyTo != null
        ? 'Tulis balasan untuk ${_replyTo!.authorName}…'
        : 'Tulis komentar untuk episode ini…';
    final canSend =
        _input.text.trim().isNotEmpty && !_sending && _cooldown <= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Container(
            key: _composerKey,
            padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
            decoration: BoxDecoration(
              color: K.surface,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_replyTo != null)
                        Container(
                          margin: const EdgeInsets.only(top: 2, bottom: 4),
                          padding: const EdgeInsets.fromLTRB(8, 3, 2, 3),
                          decoration: BoxDecoration(
                            color: K.accent.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(KyoraIcons.reply, size: 11, color: K.accent),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  'Membalas ${_replyTo!.authorName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: K.accent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() => _replyTo = null),
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    KyoraIcons.close,
                                    size: 13,
                                    color: K.rose,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: TextField(
                          controller: _input,
                          focusNode: _focus,
                          minLines: 1,
                          maxLines: 6,
                          maxLength: 2000,
                          buildCounter:
                              (
                                _, {
                                required currentLength,
                                required isFocused,
                                required maxLength,
                              }) => null,
                          textInputAction: TextInputAction.newline,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 13.5,
                            height: 19 / 13.5,
                          ),
                          decoration: InputDecoration(
                            hintText: hint,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: canSend ? _send : null,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: canSend ? K.primaryBrush : null,
                      color: canSend ? null : K.elevated,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: _sending
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : _cooldown > 0
                        ? Text(
                            '$_cooldown',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : Icon(
                            KyoraIcons.send,
                            size: 19,
                            color: canSend ? Colors.white : K.muted,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad + 6),
          child: Text(
            premium
                ? 'Premium: $mine/$limit komentar di episode ini (batas 15 per episode).'
                : '$mine/$limit komentar di episode ini. Batas 5 per episode, Premium 15 per episode.',
            style: const TextStyle(
              color: K.muted,
              fontSize: 11,
              height: 15 / 11,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildList(List<CommentItem> list) {
    final daftar = [...list]
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        if (_populer) {
          final scoreA = a.likes + a.replyCount;
          final scoreB = b.likes + b.replyCount;
          if (scoreA != scoreB) return scoreB.compareTo(scoreA);
        }
        return b.latestActivity.compareTo(a.latestActivity);
      });
    if (_error != null && _comments.isEmpty) {
      return _CommentNote(
        title: 'Komentar belum tersedia',
        subtitle: _error!,
        onRetry: _load,
      );
    }
    if (_loading && _comments.isEmpty) {
      return Column(
        children: List.generate(
          3,
          (_) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Skeleton(height: 34, width: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: K.surface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Skeleton(height: 11, width: 90),
                        SizedBox(height: 8),
                        Skeleton(height: 10),
                        SizedBox(height: 5),
                        Skeleton(height: 10, width: 160),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (daftar.isEmpty) {
      return const _CommentNote(
        title: 'Belum ada komentar',
        subtitle: 'Jadi yang pertama membahas episode ini.',
      );
    }
    final widgets = <Widget>[];
    widgets.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            for (final populer in const [false, true]) ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _populer = populer),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _populer == populer
                        ? K.accent.withValues(alpha: .28)
                        : Colors.white.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    populer ? 'Populer' : 'Terbaru',
                    style: TextStyle(
                      color: _populer == populer ? K.text : K.muted,
                      fontSize: 11.5,
                      fontWeight: _populer == populer
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
      ),
    );
    for (final comment in daftar) {
      widgets.add(_buildThread(comment));
    }
    return ListView(
      shrinkWrap: widget.inline,
      physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(
        widget.inline ? 0 : 16,
        0,
        widget.inline ? 0 : 16,
        12,
      ),
      children: widgets,
    );
  }

  Widget _buildGiftList(List<CommentItem> gift) {
    if (_loading && _comments.isEmpty) {
      return const Column(
        children: [
          Skeleton(height: 110),
          SizedBox(height: 10),
          Skeleton(height: 110),
        ],
      );
    }
    if (_error != null && _comments.isEmpty) {
      return _CommentNote(
        title: 'Komentar belum tersedia',
        subtitle: _error!,
        onRetry: _load,
      );
    }
    if (gift.isEmpty) {
      return const _CommentNote(
        title: 'Belum ada gift',
        subtitle:
            'Giveaway Premium yang dibagikan di episode ini muncul di sini.',
      );
    }
    final sorted = [...gift]
      ..sort(
        (a, b) => (b.likes + b.replyCount).compareTo(a.likes + a.replyCount),
      );
    return ListView.separated(
      shrinkWrap: widget.inline,
      physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(
        widget.inline ? 0 : 16,
        0,
        widget.inline ? 0 : 16,
        12,
      ),
      itemCount: sorted.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _GiftCommentCard(comment: sorted[i]),
    );
  }

  Widget _buildThread(CommentItem comment) {
    final viewer = context.read<AppState>().user;
    final canDelete =
        comment.userId.isNotEmpty &&
        (comment.userId == viewer?.id ||
            (viewer?.isAdmin ?? false) ||
            (viewer?.isDeveloper ?? false) ||
            (viewer != null && AppConfig.isOwner(viewer.email)));
    final expanded = !_collapsed.contains(comment.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CommentTile(
            key: _keyFor(comment.id),
            comment: comment,
            waktu: _waktu(comment.createdAt),
            depth: 0,
            suka: _stateOf(comment),
            canDelete: canDelete,
            highlighted: _highlightId == comment.id,
            onLike: () => _toggleLike(comment),
            onReply: () => _focusComposer(comment),
            onDelete: () => _delete(comment),
            onJumpTo: comment.parentId.isEmpty
                ? null
                : () => _highlight(comment.parentId),
          ),
          if (comment.replies.isNotEmpty) ...[
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(left: 44),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _ReplyToggle(
                  expanded: expanded,
                  count: comment.replyCount,
                  onTap: () => setState(() {
                    if (expanded) {
                      _collapsed.add(comment.id);
                    } else {
                      _collapsed.remove(comment.id);
                    }
                  }),
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _buildReplies(comment, 0),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildReplies(CommentItem parent, int depth) {
    final viewer = context.read<AppState>().user;
    final menjorok = depth < 2;
    final color = depth.isEven ? K.accent : K.action;
    final alpha = (0.42 - depth * 0.09).clamp(0.2, 0.42);
    final rows = <Widget>[];
    for (var i = 0; i < parent.replies.length; i++) {
      final reply = parent.replies[i];
      final last = i == parent.replies.length - 1;
      final expanded = !_collapsed.contains(reply.id);
      final canDelete =
          reply.userId.isNotEmpty &&
          (reply.userId == viewer?.id ||
              (viewer?.isAdmin ?? false) ||
              (viewer?.isDeveloper ?? false) ||
              (viewer != null && AppConfig.isOwner(viewer.email)));
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CommentTile(
            key: _keyFor(reply.id),
            comment: reply,
            waktu: _waktu(reply.createdAt),
            depth: depth + 1,
            replyToName: parent.authorName,
            suka: _stateOf(reply),
            canDelete: canDelete,
            highlighted: _highlightId == reply.id,
            onLike: () => _toggleLike(reply),
            onReply: () => _focusComposer(reply),
            onDelete: () => _delete(reply),
            onJumpTo: reply.parentId.isEmpty
                ? null
                : () => _highlight(reply.parentId),
          ),
          if (reply.replies.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(left: menjorok ? 16 : 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _ReplyToggle(
                  expanded: expanded,
                  count: reply.replyCount,
                  onTap: () => setState(() {
                    if (expanded) {
                      _collapsed.add(reply.id);
                    } else {
                      _collapsed.remove(reply.id);
                    }
                  }),
                ),
              ),
            ),
          if (expanded && reply.replies.isNotEmpty)
            _buildReplies(reply, depth + 1),
          const SizedBox(height: 4),
        ],
      );
      rows.add(
        Padding(
          padding: EdgeInsets.only(left: menjorok ? 17 : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (menjorok)
                  SizedBox(
                    width: 17,
                    child: CustomPaint(
                      painter: _SikuPainter(
                        color: color.withValues(alpha: alpha),
                        last: last,
                      ),
                    ),
                  ),
                Expanded(child: content),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _SikuPainter extends CustomPainter {
  _SikuPainter({required this.color, required this.last});
  final Color color;
  final bool last;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final x = 1.0;
    final y = 14.0;
    final r = 6.0;
    final path = Path()
      ..moveTo(x, 0)
      ..lineTo(x, y - r)
      ..quadraticBezierTo(x, y, x + r, y)
      ..lineTo(size.width, y);
    canvas.drawPath(path, paint);
    canvas.drawCircle(
      Offset(size.width, y),
      2.2,
      Paint()..color = color.withValues(alpha: (color.a + .25).clamp(0.0, 0.9)),
    );
    if (!last) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, size.height),
        Paint()
          ..color = color.withValues(alpha: color.a * .7)
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_SikuPainter old) =>
      old.color != color || old.last != last;
}

class _TabKomentarGift extends StatelessWidget {
  const _TabKomentarGift({required this.aktif, required this.onPilih});
  final int aktif;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) => Container(
    height: 42,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      children: [
        for (var i = 0; i < 2; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPilih(i),
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: aktif == i
                      ? K.accent.withValues(alpha: .28)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  i == 0 ? 'Komentar' : 'Gift',
                  style: TextStyle(
                    color: aktif == i ? K.text : K.muted,
                    fontSize: 12,
                    fontWeight: aktif == i ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ReplyToggle extends StatelessWidget {
  const _ReplyToggle({
    required this.expanded,
    required this.count,
    required this.onTap,
  });
  final bool expanded;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: K.accent.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedRotation(
            turns: expanded ? .25 : 0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: Icon(KyoraIcons.chevronRight, size: 13, color: K.accent),
          ),
          const SizedBox(width: 5),
          Text(
            expanded ? 'Sembunyikan $count balasan' : 'Lihat $count balasan',
            style: TextStyle(
              color: K.accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

class _CommentNote extends StatelessWidget {
  const _CommentNote({
    required this.title,
    required this.subtitle,
    this.onRetry,
  });
  final String title, subtitle;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      children: [
        Text(
          title,
          style: const TextStyle(
            color: K.text,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.muted, fontSize: 11, height: 16 / 11),
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ],
    ),
  );
}

class _Suka {
  const _Suka(this.liked, this.likes);
  final bool liked;
  final int likes;
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    super.key,
    required this.comment,
    required this.waktu,
    required this.depth,
    required this.suka,
    required this.canDelete,
    required this.highlighted,
    required this.onLike,
    required this.onReply,
    required this.onDelete,
    this.replyToName,
    this.onJumpTo,
  });
  final CommentItem comment;
  final String waktu;
  final int depth;
  final String? replyToName;
  final _Suka suka;
  final bool canDelete, highlighted;
  final VoidCallback onLike, onReply, onDelete;
  final VoidCallback? onJumpTo;

  @override
  Widget build(BuildContext context) {
    final compact = depth > 0;
    final avatarSize = compact ? 30.0 : 34.0;
    final roleLabel = comment.authorOwner || comment.authorDeveloper
        ? 'Developer'
        : comment.authorAdmin
        ? 'Admin'
        : comment.authorTag.isNotEmpty
        ? comment.authorTag
        : '';
    final tagStyle = comment.authorDeveloper || comment.authorOwner
        ? comment.authorDevTagStyle
        : comment.authorAdminTagStyle;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? K.accent.withValues(alpha: .16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: comment.userId.isEmpty
                ? null
                : () => openPage(
                    context,
                    PublicProfileScreen(userId: comment.userId),
                  ),
            child: FramedAvatar(
              url: comment.authorAvatar,
              size: avatarSize,
              frameId: comment.authorAvatarFrame,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: comment.userId.isEmpty
                      ? null
                      : () => openPage(
                          context,
                          PublicProfileScreen(userId: comment.userId),
                        ),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 5,
                    runSpacing: 2,
                    children: [
                      Text(
                        comment.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: comment.authorAdmin ? K.admin : K.text,
                          fontSize: compact ? 12 : 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (warnaCentang(
                            developer:
                                comment.authorDeveloper || comment.authorOwner,
                            admin: comment.authorAdmin,
                            tag: comment.authorTag,
                            devTagStyle: comment.authorDevTagStyle,
                            adminTagStyle: comment.authorAdminTagStyle,
                          )
                          case final centang?)
                        Icon(Icons.verified_rounded, size: 13, color: centang),
                      if (roleLabel.isNotEmpty)
                        RoleTag(label: roleLabel, styleCode: tagStyle),
                      LencanaLevelUser(
                        cloud: context.read<AppState>().cloud,
                        userId: comment.userId,
                        developer: comment.authorDeveloper,
                      ),
                    ],
                  ),
                ),
                if (comment.pinned) ...[
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        KyoraIcons.person,
                        size: 9,
                        color: K.accent.withValues(alpha: .85),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Disematkan',
                        style: TextStyle(
                          color: K.accent.withValues(alpha: .85),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .2,
                        ),
                      ),
                    ],
                  ),
                ],
                if (replyToName != null) ...[
                  const SizedBox(height: 3),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onJumpTo,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(KyoraIcons.reply, size: 10, color: K.accent),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'ke $replyToName',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: K.accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  waktu + (comment.edited ? ' · diedit' : ''),
                  style: const TextStyle(color: K.muted, fontSize: 11),
                ),
                const SizedBox(height: 4),
                if (comment.isGift)
                  _GiftCommentCard(comment: comment)
                else
                  Text(
                    comment.body,
                    style: TextStyle(
                      color: K.text,
                      fontSize: compact ? 14 : 15,
                      height: 21 / 15,
                    ),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _ActionLabel(
                      label: suka.likes > 0 ? '${suka.likes}' : 'Suka',
                      icon: suka.liked
                          ? KyoraIcons.favorite
                          : KyoraIcons.favoriteBorder,
                      danger: suka.liked,
                      onTap: onLike,
                    ),
                    _ActionLabel(
                      label: 'Balas',
                      icon: KyoraIcons.reply,
                      onTap: onReply,
                    ),
                    if (canDelete && !comment.isGift)
                      _ActionLabel(
                        label: 'Hapus',
                        icon: KyoraIcons.deleteSweep,
                        danger: true,
                        onTap: onDelete,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionLabel extends StatelessWidget {
  const _ActionLabel({
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? K.rose : K.accent;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GiftCommentCard extends StatelessWidget {
  const _GiftCommentCard({required this.comment});
  final CommentItem comment;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: LinearGradient(
        colors: [
          K.accent.withValues(alpha: .34),
          K.gold.withValues(alpha: .20),
          K.accent.withValues(alpha: .10),
        ],
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: K.accent.withValues(alpha: .22),
            shape: BoxShape.circle,
          ),
          child: const Icon(KyoraIcons.gift, color: K.gold, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'GIFT PREMIUM',
                style: TextStyle(
                  color: K.gold,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Giveaway dari ${comment.authorName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Giveaway Premium di episode ini',
                style: TextStyle(color: K.muted, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
