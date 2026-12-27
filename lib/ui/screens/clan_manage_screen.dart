import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../theme.dart';
import 'clan_kelola.dart';

/// Kelola Clan (`KelolaClanTab` Kotlin): baris chip tab yang bisa digeser
/// mengikuti izin peran, isi tab di bawahnya. Di hub tampil tertanam
/// (judul di AppBar hub), mandiri memakai Scaffold sendiri.
class ClanManageScreen extends StatefulWidget {
  const ClanManageScreen({
    super.key,
    required this.clanId,
    required this.me,
    this.tertanam = false,
    this.onChanged,
    this.onLeftOrDisbanded,
    this.onOpenGacha,
  });
  final String clanId;
  final ClanMe me;
  final bool tertanam;
  final VoidCallback? onChanged, onLeftOrDisbanded, onOpenGacha;
  @override
  State<ClanManageScreen> createState() => _ClanManageScreenState();
}

class _ClanManageScreenState extends State<ClanManageScreen> {
  String _tab = 'badge';

  @override
  Widget build(BuildContext context) {
    final tabs = tabKelolaClan(
      permissions: widget.me.permissions,
      role: widget.me.role,
    );
    if (!tabs.any((t) => t.$1 == _tab)) _tab = 'badge';
    final isi = Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            spacing: 8,
            children: [
              for (final (kode, label) in tabs)
                Material(
                  color: _tab == kode
                      ? K.action
                      : Colors.white.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(50),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(50),
                    onTap: () => setState(() => _tab = kode),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: _tab == kode ? Colors.white : K.muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
            child: ClanKelola(
              clanId: widget.clanId,
              me: widget.me,
              tab: _tab,
              onChanged: widget.onChanged,
              onLeftOrDisbanded: widget.onLeftOrDisbanded,
              onOpenGacha: widget.onOpenGacha,
            ),
          ),
        ),
      ],
    );
    if (widget.tertanam) return isi;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Kelola Clan')),
      body: isi,
    );
  }
}
