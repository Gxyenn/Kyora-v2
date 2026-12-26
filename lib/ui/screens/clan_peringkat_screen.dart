import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'clan_screen.dart';

/// Papan peringkat Clan — paritas dengan `ClanPeringkat.kt` di Kotlin.
class ClanPeringkatScreen extends StatefulWidget {
  const ClanPeringkatScreen({super.key});
  @override
  State<ClanPeringkatScreen> createState() => _ClanPeringkatScreenState();
}

class _ClanPeringkatScreenState extends State<ClanPeringkatScreen> {
  List<ClanLeaderEntry> _items = const [];
  bool _loading = true;
  String? _error;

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
      final list = await context.read<AppState>().cloud.leaderboardClan();
      if (!mounted) return;
      setState(() {
        _items = list;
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

  Color _warnaRank(int rank) => switch (rank) {
    1 => K.gold,
    2 => const Color(0xFFCBD5E1),
    3 => const Color(0xFFFB923C),
    _ => K.muted,
  };

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Peringkat Clan'),
        actions: [
          IconButton(
            icon: const Icon(KyoraIcons.refresh),
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const LoadingPage()
            : _error != null
            ? StatusPanel(title: _error!, onRetry: _load)
            : _items.isEmpty
            ? const StatusPanel(
                title: 'Belum ada peringkat clan',
                icon: KyoraIcons.groups,
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView.separated(
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final c = _items[i];
                    final rank = c.rank > 0 ? c.rank : i + 1;
                    return Material(
                      color: K.surface,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: c.clanId.isEmpty
                            ? null
                            : () => openPage(
                                context,
                                ClanDetailScreen(clanId: c.clanId),
                              ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 32,
                                child: Text(
                                  '#$rank',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: _warnaRank(rank),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            c.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                              color: K.text,
                                            ),
                                          ),
                                        ),
                                        if (c.tag.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: K.tagIsi,
                                              borderRadius:
                                                  BorderRadius.circular(50),
                                            ),
                                            child: Text(
                                              c.tag,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: K.tagTeks,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Level ${c.level} · ${c.memberCount} anggota · ${c.totalXp} XP',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: K.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                KyoraIcons.chevronRight,
                                size: 18,
                                color: K.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
