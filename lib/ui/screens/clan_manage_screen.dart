import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart' show Foto, FotoTekan;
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
                FotoTekan(
                  onTap: () => setState(() => _tab = kode),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _tab == kode ? K.action : Foto.kartu,
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(
                        color: _tab == kode ? Colors.transparent : Foto.garis,
                      ),
                      boxShadow: _tab == kode
                          ? [
                              BoxShadow(
                                color: K.action.withValues(alpha: .35),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: _tab == kode ? Colors.white : K.secondaryText,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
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
      appBar: AppBar(title: Text('Kelola Clan', style: Foto.judul(26))),
      body: isi,
    );
  }
}
