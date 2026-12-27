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
import '../widgets/profile_backdrop.dart';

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
            HeaderFoto(
              judul: 'Kirim masukan',
              subjudul: 'Laporan masalah, saran fitur, atau masukan lain',
              onKembali: () => Navigator.of(context).maybePop(),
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
                        const LabelKapitalFoto('Kategori'),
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
                                    horizontal: 20,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: item == _kategoriAktif
                                        ? null
                                        : kartuFoto,
                                    gradient: item == _kategoriAktif
                                        ? gradasiFoto
                                        : null,
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Text(
                                    item,
                                    style: TextStyle(
                                      color: item == _kategoriAktif
                                          ? Colors.white
                                          : mutedFoto,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const LabelKapitalFoto('Lampiran (opsional)'),
                        const SizedBox(height: 8),
                        if (_foto != null)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  radiusFotoDalam,
                                ),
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
                          decoration: dekorasiInputFoto(
                            petunjuk: 'Tulis masukanmu di sini…',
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
                        TombolPilFoto(
                          label: 'Kirim masukan',
                          ikon: KyoraIcons.send,
                          memuat: _sending,
                          onTap: _sending ? null : _send,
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
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: K.success.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(KyoraIcons.checkCircle, color: K.success, size: 42),
          ),
          const SizedBox(height: 14),
          const Text(
            'Masukan terkirim',
            style: TextStyle(
              color: K.text,
              fontSize: 24,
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
