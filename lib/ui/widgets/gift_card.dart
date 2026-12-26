import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';

/// Kartu giveaway/gift Premium — status dari `/premium/gift?ids=`, klaim, dan info.
class GiftCard extends StatefulWidget {
  const GiftCard({
    super.key,
    required this.giftId,
    this.compact = false,
    this.onChanged,
    this.onDelete,
  });
  final String giftId;
  final bool compact;
  final VoidCallback? onChanged;
  final VoidCallback? onDelete;

  @override
  State<GiftCard> createState() => _GiftCardState();
}

class _GiftCardState extends State<GiftCard> {
  GiftStatus? _status;
  bool _loading = true, _claiming = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final map = await context.read<AppState>().cloud.statusGiftBanyak([
        widget.giftId,
      ]);
      if (!mounted) return;
      setState(() {
        _status = map[widget.giftId];
        _loading = false;
        _error = _status == null ? 'Giveaway tidak ditemukan.' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _claim() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      final hasil = await context.read<AppState>().cloud.klaimGift(
        widget.giftId,
      );
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      message(
        context,
        AppFailure(
          'Klaim berhasil: ${hasil.hari > 0 ? '${hasil.hari} hari' : '${hasil.jam} jam'} Premium ditambahkan.',
        ),
      );
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (_loading) {
      return Container(
        height: widget.compact ? 86 : 104,
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (s == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(KyoraIcons.gift, color: K.gold, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _error ?? 'Giveaway belum bisa dimuat.',
                style: const TextStyle(color: K.muted, fontSize: 11.5),
              ),
            ),
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: _load,
              icon: const Icon(KyoraIcons.refresh, size: 18),
            ),
          ],
        ),
      );
    }
    final habis = s.selesai;
    final bisaKlaim = !s.mine && !habis && !s.claimClosed;
    return Container(
      padding: EdgeInsets.all(widget.compact ? 10 : 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            K.accent.withValues(alpha: .34),
            K.gold.withValues(alpha: .18),
            K.surface,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${s.days} hari Premium · ${s.slots} slot',
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (s.own && s.selesai && widget.onDelete != null)
                IconButton(
                  tooltip: 'Hapus giveaway',
                  onPressed: widget.onDelete,
                  icon: const Icon(
                    KyoraIcons.deleteSweep,
                    color: K.rose,
                    size: 18,
                  ),
                ),
            ],
          ),
          if (s.message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              s.message,
              style: const TextStyle(
                color: K.text,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  habis
                      ? 'Selesai · ${s.claimed}/${s.slots} diklaim'
                      : 'Diklaim ${s.claimed}/${s.slots}',
                  style: const TextStyle(color: K.muted, fontSize: 10.5),
                ),
              ),
              if (s.mine)
                const Text(
                  'Sudah kamu klaim',
                  style: TextStyle(
                    color: K.success,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else if (s.own)
                const Text(
                  'Kamu pemberi',
                  style: TextStyle(color: K.muted, fontSize: 10.5),
                )
              else if (bisaKlaim)
                FilledButton(
                  onPressed: _claiming ? null : _claim,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: _claiming
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Klaim'),
                )
              else if (s.claimClosed)
                const Tooltip(
                  message: 'Sisa Premium sudah mencapai batas klaim',
                  child: Icon(KyoraIcons.lock, color: K.muted, size: 16),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dialog buat gift pribadi atau giveaway Premium.
class GiftDialog extends StatefulWidget {
  const GiftDialog({
    super.key,
    required this.contextKind,
    this.roomId = '',
    this.episodeSlug = '',
    this.animeSlug = '',
    this.fixedTarget,
  });
  final String contextKind, roomId, episodeSlug, animeSlug;
  final String? fixedTarget;

  @override
  State<GiftDialog> createState() => _GiftDialogState();
}

class _GiftDialogState extends State<GiftDialog> {
  final _message = TextEditingController();
  final _target = TextEditingController();
  int _days = 1;
  int _slots = 1;
  bool _sending = false;
  String? _error;
  List<ChatPerson> _results = [];
  ChatPerson? _picked;

  @override
  void dispose() {
    _message.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) return;
    try {
      final list = await context.read<AppState>().cloud.searchPeople(q.trim());
      if (mounted) setState(() => _results = list.take(8).toList());
    } catch (_) {}
  }

  Future<void> _send() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null || _sending) return;
    final personal = widget.contextKind == 'profil';
    final targetId = widget.fixedTarget ?? _picked?.id ?? '';
    if (personal && targetId.isEmpty) {
      setState(() => _error = 'Pilih akun penerima terlebih dahulu.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await app.cloud.kirimGift(
        days: _days,
        slots: personal ? 1 : _slots,
        to: personal ? targetId : '',
        room: widget.contextKind == 'chat_global' ? widget.roomId : '',
        episodeSlug: widget.contextKind == 'komentar' ? widget.episodeSlug : '',
        animeSlug: widget.contextKind == 'komentar' ? widget.animeSlug : '',
        pesan: _message.text.trim(),
        konteks: widget.contextKind,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final personal = widget.contextKind == 'profil';
    return AlertDialog(
      backgroundColor: K.sheetSurface,
      title: Text(personal ? 'Gift Premium pribadi' : 'Giveaway Premium'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Setengah hari Premium yang dibagikan dipotong dari masa aktif pemberi.',
                style: TextStyle(color: K.muted, fontSize: 11, height: 1.35),
              ),
              if (personal) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _target,
                  onChanged: _search,
                  decoration: const InputDecoration(
                    labelText: 'Cari nama atau username',
                    prefixIcon: Icon(KyoraIcons.search, size: 18),
                  ),
                ),
                for (final p in _results)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: ClipOval(
                      child: Poster(
                        p.avatar,
                        width: 32,
                        height: 32,
                        label: p.name,
                      ),
                    ),
                    title: Text(p.name),
                    subtitle: p.publicId.isEmpty ? null : Text(p.publicId),
                    trailing: _picked?.id == p.id
                        ? Icon(
                            KyoraIcons.checkCircle,
                            color: K.accent,
                            size: 18,
                          )
                        : null,
                    onTap: () => setState(() => _picked = p),
                  ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Durasi Premium',
                style: TextStyle(color: K.muted, fontSize: 11),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in const [1, 3, 7, 14, 30])
                    ChoiceChip(
                      label: Text('$d hari'),
                      selected: _days == d,
                      onSelected: (_) => setState(() => _days = d),
                    ),
                ],
              ),
              if (!personal) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Jumlah klaim',
                        style: TextStyle(color: K.muted, fontSize: 11),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kurangi slot',
                      onPressed: _slots > 1
                          ? () => setState(() => _slots--)
                          : null,
                      icon: const Icon(KyoraIcons.close, size: 16),
                    ),
                    Text(
                      '$_slots',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    IconButton(
                      tooltip: 'Tambah slot',
                      onPressed: _slots < 100
                          ? () => setState(() => _slots++)
                          : null,
                      icon: const Icon(KyoraIcons.plus, size: 18),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _message,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Pesan (opsional)',
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: K.rose, fontSize: 11.5),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _sending ? null : _send,
          child: Text(_sending ? 'Mengirim…' : 'Kirim'),
        ),
      ],
    );
  }
}
