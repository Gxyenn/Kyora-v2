import 'package:flutter/material.dart';

import 'clan_ui.dart';

/// Gaya badge clan per pengguna, mengikuti `LencanaClanStore` Kotlin.
final ValueNotifier<Map<String, ({String tag, String warna, String emblem})>> lencanaClan =
    ValueNotifier({});

/// Baca `clan_tag` / `clan_color` dari balasan server mana pun.
void catatLencanaClan(Object? json) {
  final temuan = <String, ({String tag, String warna, String emblem})?>{};
  void telusuri(Object? v) {
    if (v is List) {
      v.forEach(telusuri);
    } else if (v is Map) {
      final id = '${v['user_id'] ?? v['id'] ?? ''}';
      if (id.isNotEmpty && v.containsKey('clan_tag')) {
        final tag = '${v['clan_tag'] ?? ''}'.trim();
        temuan[id] = tag.isEmpty
            ? null
            : (
                tag: tag,
                warna: '${v['clan_color'] ?? ''}',
                emblem: '${v['clan_emblem'] ?? v['clan_tier'] ?? ''}',
              );
      }
      v.values.forEach(telusuri);
    }
  }

  telusuri(json);
  final baru = {...lencanaClan.value};
  var berubah = false;
  temuan.forEach((id, l) {
    if (baru[id] == l) return;
    l == null ? baru.remove(id) : baru[id] = l;
    berubah = true;
  });
  if (berubah) lencanaClan.value = baru;
}

/// Plat clan (emblem + tag), dipasang di samping badge level.
class LencanaClanUser extends StatelessWidget {
  const LencanaClanUser(this.userId, {super.key});
  final String userId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: lencanaClan,
    builder: (_, peta, _) {
      final l = peta[userId];
      if (l == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: PlatClan(
          tag: l.tag,
          emblem: l.emblem,
          warna: warnaHexClan(l.warna, const Color(0xFF64748B)),
          level: 1,
          tinggi: 28,
        ),
      );
    },
  );
}
