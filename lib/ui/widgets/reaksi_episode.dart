import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../theme.dart';
import 'common.dart';

/// Pil gabungan like | dislike untuk satu episode.
class ReaksiEpisode extends StatefulWidget {
  const ReaksiEpisode({super.key, required this.episodeSlug});
  final String episodeSlug;
  @override
  State<ReaksiEpisode> createState() => _ReaksiEpisodeState();
}

class _ReaksiEpisodeState extends State<ReaksiEpisode> {
  int _likes = 0, _dislikes = 0;
  String _mine = '';
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    _kirim(null);
  }

  Future<void> _kirim(String? value) async {
    if (_sibuk) return;
    final app = context.read<AppState>();
    final sub = app.user?.id;
    if (value != null && sub == null) {
      message(context, 'Login dulu untuk memberi reaksi.');
      return;
    }
    _sibuk = true;
    try {
      final r = await app.cloud.reaksiEpisode(
        widget.episodeSlug,
        sub: sub,
        value: value,
      );
      if (mounted) {
        setState(() {
          _likes = r.likes;
          _dislikes = r.dislikes;
          _mine = r.mine;
        });
      }
    } catch (e) {
      // Gagal memuat awal cukup diam; gagal menekan diberi tahu.
      if (mounted && value != null) message(context, e);
    } finally {
      _sibuk = false;
    }
  }

  Widget _tombol(String jenis, IconData ikon, IconData isi, int jumlah) {
    final aktif = _mine == jenis;
    final warna = aktif ? K.accent : K.text;
    return InkWell(
      onTap: () => _kirim(aktif ? '' : jenis),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(aktif ? isi : ikon, size: 17, color: warna),
            const SizedBox(width: 6),
            Text('$jumlah', style: TextStyle(color: warna, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
    color: K.kartuTipis,
    borderRadius: BorderRadius.circular(50),
    clipBehavior: Clip.antiAlias,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _tombol('like', Icons.thumb_up_outlined, Icons.thumb_up, _likes),
        Container(width: 1, height: 20, color: K.borderFill),
        _tombol(
          'dislike',
          Icons.thumb_down_outlined,
          Icons.thumb_down,
          _dislikes,
        ),
      ],
    ),
  );
}
