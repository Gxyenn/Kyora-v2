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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: K.lebarMaksPengaturan),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, 4, pad, 4),
                  child: Row(
                    children: [
                      KyoraTombolIkon(
                        ikon: KyoraIcons.arrowBack,
                        label: 'Kembali',
                        ukuran: 44,
                        ukuranIkon: 20,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Kirim masukan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KyoraTeks.headline,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Laporan masalah, saran fitur, atau masukan lain',
                              style: KyoraTeks.caption,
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
                            Text('Kategori', style: KyoraTeks.labelGrup),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final item in _kategori)
                                  KyoraChip(
                                    label: item,
                                    terpilih: item == _kategoriAktif,
                                    onTap: _sending
                                        ? null
                                        : () => setState(
                                            () => _kategoriAktif = item,
                                          ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Lampiran (opsional)',
                              style: KyoraTeks.labelGrup,
                            ),
                            const SizedBox(height: 8),
                            if (_foto != null)
                              Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      K.radiusMedia,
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
                                    child: Semantics(
                                      button: true,
                                      label: 'Hapus lampiran',
                                      child: KyoraClickable(
                                        tight: true,
                                        onTap: _sending
                                            ? null
                                            : () =>
                                                  setState(() => _foto = null),
                                        borderRadius: BorderRadius.circular(
                                          K.radiusPil,
                                        ),
                                        child: Container(
                                          width: 36,
                                          height: 36,
                                          decoration: const BoxDecoration(
                                            color: K.mediaScrim,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            KyoraIcons.close,
                                            color: Colors.white,
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Align(
                                alignment: Alignment.centerLeft,
                                child: KyoraTombol(
                                  label: 'Lampirkan foto',
                                  ikon: KyoraIcons.image,
                                  jenis: KyoraJenisTombol.sekunder,
                                  onTap: _sending ? null : _pilihFoto,
                                ),
                              ),
                            const SizedBox(height: 16),
                            KyoraKolom(
                              controller: _input,
                              enabled: !_sending,
                              hint: 'Tulis masukanmu di sini…',
                              minLines: 6,
                              maxLines: 12,
                              maxLength: 5000,
                              textCapitalization: TextCapitalization.sentences,
                              galat: _error,
                            ),
                            const SizedBox(height: 16),
                            KyoraTombol(
                              label: 'Kirim masukan',
                              ikon: KyoraIcons.send,
                              lebarPenuh: true,
                              memuat: _sending,
                              onTap: _sending ? null : _send,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Nama, ID akun, versi aplikasi, dan perangkat ikut '
                              'dikirim supaya Developer bisa menelusuri masalah.',
                              style: KyoraTeks.caption,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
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
          Icon(KyoraIcons.checkCircle, color: K.successText, size: 48),
          const SizedBox(height: 14),
          Text('Masukan terkirim', style: KyoraTeks.headline),
          const SizedBox(height: 6),
          Text(
            'Terima kasih. Developer akan membacanya di panel System.',
            textAlign: TextAlign.center,
            style: KyoraTeks.caption,
          ),
          const SizedBox(height: 20),
          KyoraTombol(
            label: 'Kirim masukan lain',
            jenis: KyoraJenisTombol.sekunder,
            onTap: () => setState(() => _terkirim = false),
          ),
        ],
      ),
    ),
  );
}
