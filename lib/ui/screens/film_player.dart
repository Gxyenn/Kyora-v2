import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Pilih server lalu putar di WebView native (server film hanya embed).
Future<void> putarFilm(BuildContext context, String slug, String judul) async {
  final api = context.read<AppState>().catalog;
  try {
    final servers = await api.serverFilm(slug);
    if (!context.mounted) return;
    if (servers.isEmpty) {
      message(context, 'Belum ada server untuk film ini.');
      return;
    }
    final pilih = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: K.sheetSurface,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final s in servers)
              ListTile(
                title: Text('${s['name'] ?? 'Server'}'),
                subtitle: Text(
                  '${s['provider'] ?? ''}'
                  '${s['sub_indo'] == true ? ' · Sub Indo' : ''}',
                ),
                onTap: () => Navigator.pop(sheet, s),
              ),
          ],
        ),
      ),
    );
    if (pilih == null) return;
    final headers = pilih['headers'];
    await const MethodChannel('kyora/system').invokeMethod('putarFilm', {
      'url': '${pilih['url'] ?? ''}',
      'referer': headers is Map ? '${headers['Referer'] ?? ''}' : '',
      'judul': judul,
    });
  } catch (_) {
    if (context.mounted) {
      message(context, 'Film belum bisa diputar. Coba lagi.');
    }
  }
}
