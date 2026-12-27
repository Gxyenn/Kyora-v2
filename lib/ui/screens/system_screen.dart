import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';

/// Kotak masuk masukan pengguna — port `SystemScreen.kt` Kotlin.
/// Khusus Developer/Admin (dijaga pemanggil di Chat Manager + push),
/// bukan Panel Admin: panel itu sudah dicabut di Kotlin dan jalur admin
/// asli adalah panel VPS. Layar ini menyegarkan diri tiap 8 detik dan
/// menandai semua masukan terbaca pada tiap siklus, seperti Kotlin.
class SystemScreen extends StatefulWidget {
  const SystemScreen({super.key});
  @override
  State<SystemScreen> createState() => _SystemScreenState();
}

class _SystemScreenState extends State<SystemScreen> {
  List<InboxItem> _items = const [];
  bool _memuat = true;
  String? _galat;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _siklus();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _siklus());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _siklus() async {
    final cloud = context.read<AppState>().cloud;
    try {
      final list = await cloud.systemFeedback();
      if (!mounted) return;
      setState(() {
        _items = list;
        _galat = null;
      });
    } catch (e) {
      if (mounted) setState(() => _galat = friendlyError(e));
    }
    if (mounted) setState(() => _memuat = false);
    // Membuka System berarti semua masukan sudah dibaca.
    cloud.markSystemFeedbackRead().catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad - 8, 4, pad, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(KyoraIcons.arrowBack, color: K.accent),
                  ),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'System',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Pusat masukan pengguna',
                          style: TextStyle(color: K.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _memuat
                  ? const Center(
                      child: Text(
                        'Memuat…',
                        style: TextStyle(color: K.muted, fontSize: 12),
                      ),
                    )
                  : _galat != null && _items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: pad),
                        child: Text(
                          _galat!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: K.rose, fontSize: 12),
                        ),
                      ),
                    )
                  : _items.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(KyoraIcons.campaign, color: K.muted, size: 30),
                          SizedBox(height: 8),
                          Text(
                            'Belum ada masukan',
                            style: TextStyle(color: K.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _KartuSystem(_items[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuSystem extends StatelessWidget {
  const _KartuSystem(this.item);
  final InboxItem item;

  String get _peran => item.fromTag.isNotEmpty
      ? item.fromTag
      : item.fromRole == 'admin'
      ? 'Admin'
      : 'Pengguna';

  String get _tanggal {
    if (item.createdAt <= 0) return '';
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
    final t = DateTime.fromMillisecondsSinceEpoch(item.createdAt);
    String dua(int n) => n.toString().padLeft(2, '0');
    return '${dua(t.day)} ${bulan[t.month - 1]} ${dua(t.hour)}:${dua(t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final info = [
      if (item.fromEmail.isNotEmpty) item.fromEmail,
      if (item.fromId.isNotEmpty)
        'ID ${item.fromId.length > 10 ? item.fromId.substring(item.fromId.length - 10) : item.fromId}',
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Kepala pesan: selalu "System", bukan nama pengirim.
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.accent.withValues(alpha: .16),
                ),
                child: Icon(KyoraIcons.campaign, color: K.accent, size: 15),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'System',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: K.accent.withValues(alpha: .13),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            'FEEDBACK',
                            style: TextStyle(
                              color: K.accent,
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      item.title.isEmpty ? 'Masukan' : item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 9.5),
                    ),
                  ],
                ),
              ),
              Text(
                _tanggal,
                style: const TextStyle(color: K.muted, fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            item.body,
            style: TextStyle(
              color: K.text.withValues(alpha: .92),
              fontSize: 11.5,
              height: 17 / 11.5,
            ),
          ),
          const SizedBox(height: 10),
          // Informasi pengirim — bagian yang membuat Developer tahu ini
          // masukan siapa.
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: K.border.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                FramedAvatar(
                  url: item.fromAvatar,
                  size: 26,
                  frameId: item.fromAvatarFrame,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.fromName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _peran,
                            maxLines: 1,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      if (info.isNotEmpty)
                        Text(
                          info,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.muted, fontSize: 9),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
