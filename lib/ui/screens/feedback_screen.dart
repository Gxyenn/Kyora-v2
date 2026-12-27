import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Kirim masukan ke Developer — port `FeedbackScreen.kt` dengan lampiran gambar.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});
  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  static const _kategori = ['Masalah', 'Saran', 'Lainnya'];
  final TextEditingController _input = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  String _kategoriAktif = _kategori.first;
  Uint8List? _foto;
  String _fotoMime = 'image/jpeg';
  bool _sending = false;
  bool _terkirim = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    final app = context.read<AppState>();
    final user = app.user;
    if (body.isEmpty || user == null || _sending) return;
    if (body.length > 5000) {
      setState(() => _error = 'Masukan maksimal 5000 karakter.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final images = <String>[];
    try {
      if (_foto != null) {
        final url = await app.cloud.uploadMedia(_foto!, _fotoMime, 'feedback');
        images.add(url);
      }
      await app.cloud.sendFeedback(
        sub: user.id,
        email: user.email,
        name: user.name,
        avatar: user.avatar,
        body: body,
        category: _kategoriAktif,
        device:
            '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
        appVersion: AppConfig.appVersion,
        images: images,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _terkirim = true;
        _input.clear();
        _foto = null;
      });
    } catch (e) {
      // Foto terunggah tapi masukan gagal terkirim: bersihkan drafnya.
      if (images.isNotEmpty) app.cloud.hapusSemuaDiLatar(images);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _pilihFoto() async {
    if (_sending) return;
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        setState(() => _error = 'Ukuran foto maksimal 5 MB.');
        return;
      }
      final mime = (file.mimeType ?? '').toLowerCase();
      final ext = file.path.toLowerCase();
      final jenis = mime.isNotEmpty
          ? mime
          : ext.endsWith('.png')
          ? 'image/png'
          : ext.endsWith('.gif')
          ? 'image/gif'
          : ext.endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg';
      if (!mounted) return;
      setState(() {
        _foto = bytes;
        _fotoMime = jenis;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Foto belum bisa dipilih. Coba lagi.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final user = app.user;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kirim masukan',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Laporan masalah, saran fitur, atau masukan lain',
                          style: TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: user == null
                  ? const StatusPanel(
                      title: 'Masuk untuk mengirim masukan',
                      subtitle: 'Masukan terhubung ke akun Kyora kamu.',
                      icon: KyoraIcons.lock,
                    )
                  : _terkirim
                  ? _sukses(pad)
                  : ListView(
                      padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
                      children: [
                        const Text(
                          'Kategori',
                          style: TextStyle(
                            color: K.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in _kategori)
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _sending
                                    ? null
                                    : () =>
                                          setState(() => _kategoriAktif = item),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: item == _kategoriAktif
                                        ? K.pilihanBrush
                                        : K.surface,
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Text(
                                    item,
                                    style: TextStyle(
                                      color: item == _kategoriAktif
                                          ? K.accent
                                          : K.muted,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Lampiran (opsional)',
                          style: TextStyle(
                            color: K.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_foto != null)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.memory(
                                  _foto!,
                                  width: double.infinity,
                                  height: 160,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                right: 8,
                                top: 8,
                                child: GestureDetector(
                                  onTap: _sending
                                      ? null
                                      : () => setState(() => _foto = null),
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: .55,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      KyoraIcons.close,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: _sending ? null : _pilihFoto,
                              icon: const Icon(KyoraIcons.image, size: 17),
                              label: const Text('Lampirkan foto'),
                            ),
                          ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _input,
                          enabled: !_sending,
                          minLines: 6,
                          maxLines: 12,
                          maxLength: 5000,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'Tulis masukanmu di sini…',
                            alignLabelWithHint: true,
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _error!,
                            style: const TextStyle(
                              color: K.rose,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: K.primaryBrush,
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(50),
                                onTap: _sending ? null : _send,
                                child: Center(
                                  child: _sending
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text(
                                          'Kirim masukan',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Nama, ID akun, versi aplikasi, dan perangkat ikut '
                          'dikirim supaya Developer bisa menelusuri masalah.',
                          style: TextStyle(color: K.muted, fontSize: 11),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sukses(double pad) => Padding(
    padding: EdgeInsets.all(pad),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(KyoraIcons.checkCircle, color: K.success, size: 48),
          const SizedBox(height: 14),
          const Text(
            'Masukan terkirim',
            style: TextStyle(
              color: K.text,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Terima kasih. Developer akan membacanya di panel System.',
            textAlign: TextAlign.center,
            style: TextStyle(color: K.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () => setState(() => _terkirim = false),
            child: const Text('Kirim masukan lain'),
          ),
        ],
      ),
    ),
  );
}
