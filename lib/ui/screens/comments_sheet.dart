import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import 'public_profile_screen.dart';

/// Lembar komentar episode — port `CommentsSection.kt`: balasan bertingkat,
/// suka optimis, hapus (pemilik/admin), sematan Developer, dan urutan Populer/Terbaru.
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
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  List<CommentItem> _comments = [];
  final Map<String, _Suka> _suka = {};
  final Set<String> _collapsed = {};
  final Set<String> _likeBusy = {};
  CommentItem? _replyTo;
  bool _loading = true;
  bool _sending = false;
  bool _populer = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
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
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    final app = context.read<AppState>();
    final user = app.user;
    if (body.isEmpty || user == null || _sending) return;
    setState(() => _sending = true);
    try {
      await app.cloud.postComment(
        episodeSlug: widget.episodeSlug,
        animeSlug: widget.animeSlug,
        body: body,
        parentId: _replyTo?.id,
        author: {
          'id': user.id,
          'email': user.email,
          'name': user.name,
          'avatar_url': user.avatar,
          'role': textOf(user.data['role'], 'member'),
        },
      );
      if (_replyTo != null) _collapsed.remove(_replyTo!.id);
      _input.clear();
      if (!mounted) return;
      setState(() {
        _sending = false;
        _replyTo = null;
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyError(e))));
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
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Hapus komentar ini?'),
        content: Text(
          total == 0
              ? 'Komentar ini akan dihapus permanen.'
              : 'Komentar ini beserta $total balasannya akan dihapus permanen.',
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
      await _load();
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _waktu(int millis) {
    if (millis <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    final diff = DateTime.now().difference(d);
    if (diff.inSeconds < 60) return 'baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    final jam = d.hour.toString().padLeft(2, '0');
    final menit = d.minute.toString().padLeft(2, '0');
    return '${d.day}/${d.month} $jam:$menit';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final tinggi = MediaQuery.sizeOf(context).height * 0.72;
    final inline = widget.inline;
    return Padding(
      padding: EdgeInsets.only(bottom: inline ? 0 : bottom),
      child: SizedBox(
        height: inline ? null : tinggi,
        child: Column(
          mainAxisSize: inline ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                inline ? 0 : 16,
                0,
                inline ? 0 : 8,
                8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Komentar',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  for (final populer in const [false, true]) ...[
                    ChoiceChip(
                      label: Text(populer ? 'Populer' : 'Terbaru'),
                      selected: _populer == populer,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _populer = populer),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (!inline)
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(KyoraIcons.close, size: 20),
                    ),
                ],
              ),
            ),
            if (inline) _buildList() else Expanded(child: _buildList()),
            if (app.user == null)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Masuk untuk menulis komentar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: K.muted, fontSize: 12.5),
                ),
              )
            else ...[
              if (_replyTo != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    inline ? 0 : 16,
                    4,
                    inline ? 0 : 16,
                    0,
                  ),
                  child: Row(
                    children: [
                      Icon(KyoraIcons.reply, size: 14, color: K.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Membalas ${_replyTo!.authorName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _replyTo = null),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            KyoraIcons.close,
                            size: 15,
                            color: K.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  inline ? 0 : 16,
                  8,
                  inline ? 0 : 16,
                  16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 2000,
                        buildCounter:
                            (
                              _, {
                              required currentLength,
                              required isFocused,
                              required maxLength,
                            }) => null,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: _replyTo == null
                              ? 'Tulis komentar…'
                              : 'Tulis balasan untuk ${_replyTo!.authorName}…',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _sending ? null : _send,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: K.primaryBrush,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: _sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                KyoraIcons.send,
                                size: 19,
                                color: Colors.white,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return StatusPanel(title: _error!, onRetry: _load);
    }
    if (_comments.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada komentar',
        subtitle: 'Jadilah yang pertama berkomentar di episode ini.',
        icon: KyoraIcons.chatBubble,
      );
    }
    final daftar = [..._comments]
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        if (_populer) {
          final scoreA = a.likes + a.replyCount;
          final scoreB = b.likes + b.replyCount;
          if (scoreA != scoreB) return scoreB.compareTo(scoreA);
        }
        return b.latestActivity.compareTo(a.latestActivity);
      });
    final widgets = <Widget>[];
    for (final comment in daftar) {
      _appendThread(widgets, comment, 0, null);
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

  void _appendThread(
    List<Widget> out,
    CommentItem comment,
    int depth,
    String? parentName,
  ) {
    out.add(
      _CommentTile(
        key: ValueKey('comment-${comment.id}'),
        comment: comment,
        waktu: _waktu(comment.createdAt),
        depth: depth,
        replyToName: parentName,
        suka: _stateOf(comment),
        canDelete:
            comment.userId.isNotEmpty &&
            (comment.userId == context.read<AppState>().user?.id ||
                (context.read<AppState>().user?.isAdmin ?? false) ||
                (context.read<AppState>().user?.isDeveloper ?? false)),
        onLike: () => _toggleLike(comment),
        onReply: () {
          setState(() => _replyTo = comment);
          _focus.requestFocus();
        },
        onDelete: () => _delete(comment),
      ),
    );
    if (comment.replies.isEmpty) return;
    final collapsed = _collapsed.contains(comment.id);
    out.add(
      Padding(
        padding: EdgeInsets.only(left: 44 + depth * 30.0, bottom: 6),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
            if (collapsed) {
              _collapsed.remove(comment.id);
            } else {
              _collapsed.add(comment.id);
            }
          }),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                collapsed
                    ? KyoraIcons.keyboardArrowDown
                    : KyoraIcons.keyboardArrowDown,
                size: 16,
                color: K.accent,
              ),
              const SizedBox(width: 4),
              Text(
                collapsed
                    ? 'Lihat ${comment.replyCount} balasan'
                    : 'Sembunyikan ${comment.replyCount} balasan',
                style: TextStyle(
                  color: K.accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (collapsed) return;
    for (final reply in comment.replies) {
      _appendThread(out, reply, depth + 1, comment.authorName);
    }
  }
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
    required this.replyToName,
    required this.suka,
    required this.canDelete,
    required this.onLike,
    required this.onReply,
    required this.onDelete,
  });
  final CommentItem comment;
  final String waktu;
  final int depth;
  final String? replyToName;
  final _Suka suka;
  final bool canDelete;
  final VoidCallback onLike, onReply, onDelete;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: depth * 30.0, bottom: 10),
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
          child: Poster(
            comment.authorAvatar,
            width: depth == 0 ? 34 : 30,
            height: depth == 0 ? 34 : 30,
            label: comment.authorName,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
            decoration: BoxDecoration(
              color: K.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: comment.userId.isEmpty
                            ? null
                            : () => openPage(
                                context,
                                PublicProfileScreen(userId: comment.userId),
                              ),
                        child: Text(
                          comment.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: comment.authorAdmin ? K.admin : K.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (comment.authorAdmin) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified_rounded,
                        size: 13,
                        color: K.admin,
                      ),
                    ],
                    const SizedBox(width: 6),
                    LencanaLevelUser(
                      cloud: context.read<AppState>().cloud,
                      userId: comment.userId,
                      developer: comment.authorDeveloper,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        waktu + (comment.edited ? ' · diedit' : ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.muted, fontSize: 10),
                      ),
                    ),
                  ],
                ),
                if (comment.pinned) ...[
                  const SizedBox(height: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: K.gold.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.push_pin_rounded, size: 11, color: K.gold),
                        SizedBox(width: 3),
                        Text(
                          'Disematkan',
                          style: TextStyle(
                            color: K.gold,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (replyToName != null && depth > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    'ke $replyToName',
                    style: const TextStyle(
                      color: K.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 3),
                Text(
                  comment.body,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _Aksi(
                      icon: suka.liked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      label: suka.likes > 0 ? '${suka.likes}' : 'Suka',
                      color: suka.liked ? K.rose : K.muted,
                      onTap: onLike,
                    ),
                    const SizedBox(width: 14),
                    _Aksi(
                      icon: KyoraIcons.reply,
                      label: 'Balas',
                      color: K.muted,
                      onTap: onReply,
                    ),
                    if (canDelete) ...[
                      const SizedBox(width: 14),
                      _Aksi(
                        icon: KyoraIcons.deleteSweep,
                        label: 'Hapus',
                        color: K.rose,
                        onTap: onDelete,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Aksi extends StatelessWidget {
  const _Aksi({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}
