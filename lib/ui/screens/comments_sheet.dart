import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';

/// Lembar komentar episode — port ringkas `CommentsSection.kt`.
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
  List<CommentItem> _comments = [];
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
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<AppState>().cloud.comments(
        widget.episodeSlug,
      );
      if (!mounted) return;
      setState(() {
        _comments = list;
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
        author: {
          'id': user.id,
          'email': user.email,
          'name': user.name,
          'avatar_url': user.avatar,
          'role': textOf(user.data['role'], 'member'),
        },
      );
      _input.clear();
      if (mounted) setState(() => _sending = false);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    }
  }

  String _waktu(int millis) {
    if (millis <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    final jam = d.hour.toString().padLeft(2, '0');
    final menit = d.minute.toString().padLeft(2, '0');
    final now = DateTime.now();
    final samaHari =
        d.year == now.year && d.month == now.month && d.day == now.day;
    return samaHari ? '$jam:$menit' : '${d.day}/${d.month} $jam:$menit';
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
              padding: EdgeInsets.fromLTRB(inline ? 0 : 16, 0, inline ? 0 : 8, 8),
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
            else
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
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Tulis komentar…',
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
      ..sort(
        (a, b) => _populer
            ? b.likes.compareTo(a.likes)
            : b.createdAt.compareTo(a.createdAt),
      );
    return ListView(
      shrinkWrap: widget.inline,
      physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(
        widget.inline ? 0 : 16,
        0,
        widget.inline ? 0 : 16,
        12,
      ),
      children: [
        for (final comment in daftar) ...[
          _CommentTile(
            comment: comment,
            waktu: _waktu(comment.createdAt),
          ),
          for (final reply in comment.replies)
            Padding(
              padding: const EdgeInsets.only(left: 40, bottom: 10),
              child: _CommentTile(
                comment: reply,
                waktu: _waktu(reply.createdAt),
              ),
            ),
        ],
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment, required this.waktu});
  final CommentItem comment;
  final String waktu;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Poster(
          comment.authorAvatar,
          width: 34,
          height: 34,
          label: comment.authorName,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                    if (comment.authorAdmin) ...[
                      const SizedBox(width: 4),
                      Icon(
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
                    Text(
                      waktu,
                      style: const TextStyle(color: K.muted, fontSize: 10),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  comment.body,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                if (comment.likes > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        comment.liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 13,
                        color: K.rose,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${comment.likes}',
                        style: const TextStyle(
                          color: K.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
