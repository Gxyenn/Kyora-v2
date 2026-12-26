import 'package:flutter/material.dart';

/// Gaya badge clan per pengguna, mengikuti `LencanaClanStore` Kotlin.
final ValueNotifier<Map<String, ({String tag, String warna})>> lencanaClan =
    ValueNotifier({});

/// Baca `clan_tag` / `clan_color` dari balasan server mana pun.
void catatLencanaClan(Object? json) {
  final temuan = <String, ({String tag, String warna})?>{};
  void telusuri(Object? v) {
    if (v is List) {
      v.forEach(telusuri);
    } else if (v is Map) {
      final id = '${v['user_id'] ?? v['id'] ?? ''}';
      if (id.isNotEmpty && v.containsKey('clan_tag')) {
        final tag = '${v['clan_tag'] ?? ''}'.trim();
        temuan[id] = tag.isEmpty
            ? null
            : (tag: tag, warna: '${v['clan_color'] ?? ''}');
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

/// Tag clan ringkas, dipasang di samping badge level.
class LencanaClanUser extends StatelessWidget {
  const LencanaClanUser(this.userId, {super.key});
  final String userId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: lencanaClan,
    builder: (_, peta, _) {
      final l = peta[userId];
      if (l == null) return const SizedBox.shrink();
      final hex = int.tryParse(l.warna.replaceFirst('#', ''), radix: 16);
      final warna = hex == null || l.warna.length != 7
          ? const Color(0xFF64748B)
          : Color(0xFF000000 | hex);
      return Container(
        margin: const EdgeInsets.only(left: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_rounded, size: 11, color: warna),
            const SizedBox(width: 3),
            Text(
              l.tag.toUpperCase(),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      );
    },
  );
}
