import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../theme.dart';
import '../widgets/kyora_logo.dart';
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

const _ikonTab = <String, IconData>{
  'badge': Icons.shield_rounded,
  'aktivitas': Icons.timeline_rounded,
  'profil': Icons.edit_rounded,
  'join': Icons.login_rounded,
  'persetujuan': Icons.how_to_reg_rounded,
  'role': Icons.workspace_premium_rounded,
  'slot': Icons.group_add_rounded,
  'tinjauan': Icons.fact_check_rounded,
  'undang': Icons.person_add_rounded,
  'blacklist': Icons.block_rounded,
  'lainnya': Icons.more_horiz_rounded,
};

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
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Row(
            spacing: 8,
            children: [
              for (final (kode, label) in tabs)
                Semantics(
                  button: true,
                  selected: _tab == kode,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    constraints: const BoxConstraints(minWidth: 76),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: _tab == kode ? null : K.kartuTipis,
                      gradient: _tab == kode
                          ? const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [kBilahAwal, kBilahAkhir],
                            )
                          : null,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => setState(() => _tab = kode),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
                          child: Column(
                            spacing: 5,
                            children: [
                              Icon(
                                _ikonTab[kode] ?? Icons.tune_rounded,
                                size: 20,
                                color: _tab == kode ? Colors.white : K.accent,
                              ),
                              Text(
                                label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: _tab == kode ? Colors.white : K.muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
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
