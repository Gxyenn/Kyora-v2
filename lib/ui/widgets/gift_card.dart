import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/warna_nama.dart';
import 'common.dart';
import 'ikon_edit.dart';

/// Kartu giveaway/gift Premium — status dari `/premium/gift?ids=`, klaim, dan info.
class GiftCard extends StatefulWidget {
  const GiftCard({
    super.key,
    required this.giftId,
    this.compact = false,
    this.onChanged,
    this.onDelete,
  });
  final String giftId;
  final bool compact;
  final VoidCallback? onChanged;
  final VoidCallback? onDelete;

  @override
  State<GiftCard> createState() => _GiftCardState();
}

class _GiftCardState extends State<GiftCard> {
  GiftStatus? _status;
  bool _loading = true, _claiming = false;
  String? _error;
  Timer? _poll, _hitung;
  int _bukaPada = 0;

  int get _tunggu {
    final ms = _bukaPada - DateTime.now().millisecondsSinceEpoch;
    return ms <= 0 ? 0 : (ms + 999) ~/ 1000;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (t) {
      if (_status?.selesai == true) {
        t.cancel();
      } else {
        _load();
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _hitung?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final map = await context.read<AppState>().cloud.statusGiftBanyak([
        widget.giftId,
      ]);
      if (!mounted) return;
      final statusBaru = map[widget.giftId];
      setState(() {
        _status = statusBaru;
        _loading = false;
        _error = _status == null ? 'Giveaway tidak ditemukan.' : null;
        _bukaPada =
            DateTime.now().millisecondsSinceEpoch + (_status?.claimInMs ?? 0);
      });
      if (statusBaru != null) unawaited(_rayakanBilaDiklaim(statusBaru));
      _hitung?.cancel();
      if (_tunggu > 0) {
        _hitung = Timer.periodic(const Duration(seconds: 1), (t) {
          if (_tunggu == 0) t.cancel();
          if (mounted) setState(() {});
        });
      }
    } catch (e) {
      if (!mounted) return;
      // Penyegaran berkala yang gagal tidak mengganti kartu yang sudah tampil.
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  /// Pemberi giveaway: claimed bertambah dari catatan yang sudah
  /// dirayakan -> popup bonus (hari baru x XP/Kyrstal per hari dari
  /// server). Catatan per akun+gift disimpan lokal; pertama kali
  /// kartu dilihat, claimed saat itu jadi baseline (tidak dirayakan
  /// mundur).
  Future<void> _rayakanBilaDiklaim(GiftStatus s) async {
    if (!s.own) return;
    final app = context.read<AppState>();
    final uid = app.user?.id ?? '';
    if (uid.isEmpty) return;
    final kunci = 'gift_rayakan_${uid}_${widget.giftId}';
    final tercatat = app.preferences.getInt(kunci);
    if (tercatat == null) {
      await app.preferences.setInt(kunci, s.claimed);
      return;
    }
    if (s.claimed <= tercatat) return;
    await app.preferences.setInt(kunci, s.claimed);
    final hariBaru = (s.claimed - tercatat) * s.days;
    final gained = hariBaru * s.xpPerDay;
    final kyrstal = hariBaru * s.kyrstalPerDay;
    final total = await app.cloud.fetchXp(uid) ??
        (app.userXp ?? 0) + gained;
    app.userXp = total;
    app.rayakanBonusGift(
      gained: gained,
      kyrstal: kyrstal,
      totalBaru: total,
    );
  }

  Future<void> _claim() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    final app = context.read<AppState>();
    // Claim Premium tidak memakai popup Unlock Premium: tandai dulu
    // supaya transisi statusnya tidak disalahartikan sebagai gift.
    await app.tandaiKlaimPremiumMulai();
    try {
      final hasil = await app.cloud.klaimGift(widget.giftId);
      await app.tandaiKlaimPremiumSelesai(berhasil: true);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      message(
        context,
        AppFailure(
          'Klaim berhasil: ${hasil.hari > 0 ? '${hasil.hari} hari' : '${hasil.jam} jam'} Premium ditambahkan.',
        ),
      );
      widget.onChanged?.call();
    } catch (e) {
      await app.tandaiKlaimPremiumSelesai(berhasil: false);
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (_loading) {
      return Container(
        height: widget.compact ? 86 : 104,
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (s == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(KyoraIcons.gift, color: K.gold, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _error ?? 'Giveaway belum bisa dimuat.',
                style: const TextStyle(color: K.muted, fontSize: 11.5),
              ),
            ),
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: _load,
              icon: const Icon(KyoraIcons.refresh, size: 18),
            ),
          ],
        ),
      );
    }
    final habis = s.selesai;
    final bisaKlaim = !s.mine && !habis && !s.claimClosed;
    final kecil = widget.compact;
    final porsi = s.slots <= 0 ? 0.0 : (s.claimed / s.slots).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: habis
                ? const [Color(0xFF2A2838), Color(0xFF1B1A24)]
                : const [
                    Color(0xFF7C5CFC),
                    Color(0xFF4C2FA8),
                    Color(0xFF241A4D),
                  ],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _HiasanGift())),
            Padding(
              padding: EdgeInsets.all(kecil ? 12 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: kecil ? 46 : 56,
                        height: kecil ? 46 : 56,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFFFD766), Color(0xFFE08A0B)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: K.gold.withValues(alpha: .45),
                              blurRadius: 18,
                            ),
                          ],
                        ),
                        child: Center(
                          child: KyoraEditIcon(
                            EditIkon.hadiah,
                            size: kecil ? 28 : 34,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'GIFT PREMIUM',
                              style: TextStyle(
                                color: Color(0xFFFFD766),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.6,
                              ),
                            ),
                            Text(
                              '${s.days} hari Premium',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: kecil ? 17 : 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (s.own && s.selesai && widget.onDelete != null)
                        IconButton(
                          tooltip: 'Hapus giveaway',
                          onPressed: widget.onDelete,
                          icon: const KyoraEditIcon(
                            EditIkon.hapus,
                            size: 22,
                            warna: K.rose,
                          ),
                        ),
                    ],
                  ),
                  if (s.message.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      s.message,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(50),
                    child: LinearProgressIndicator(
                      value: porsi,
                      minHeight: 6,
                      color: const Color(0xFFFFD766),
                      backgroundColor: Colors.white.withValues(alpha: .16),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    habis
                        ? 'Selesai · ${s.claimed}/${s.slots} diklaim'
                        : 'Diklaim ${s.claimed}/${s.slots}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                    ),
                  ),
                  if (s.mine)
                    _barisStatus(
                      Icons.check_circle_rounded,
                      'Sudah kamu klaim',
                      K.success,
                    )
                  else if (s.own)
                    _barisStatus(KyoraIcons.person, 'Kamu pemberi', Colors.white)
                  else if (bisaKlaim) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _claiming || _tunggu > 0 ? null : _claim,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF241A4D),
                          disabledBackgroundColor: Colors.white.withValues(
                            alpha: .22,
                          ),
                          disabledForegroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        child: _claiming
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _tunggu > 0 ? 'Klaim · $_tunggu' : 'Klaim',
                              ),
                      ),
                    ),
                  ] else if (s.claimClosed)
                    const Tooltip(
                      message: 'Sisa Premium sudah mencapai batas klaim',
                      child: Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Icon(
                          KyoraIcons.lock,
                          color: Colors.white70,
                          size: 18,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _barisStatus(IconData ikon, String teks, Color warna) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(ikon, size: 15, color: warna),
        const SizedBox(width: 6),
        Text(
          teks,
          style: TextStyle(
            color: warna,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

/// Lingkaran cahaya dan kilau empat sudut di latar kartu gift.
class _HiasanGift extends CustomPainter {
  const _HiasanGift();

  @override
  void paint(Canvas canvas, Size size) {
    final halo = Paint()..color = Colors.white.withValues(alpha: .07);
    canvas.drawCircle(Offset(size.width - 18, 8), 58, halo);
    canvas.drawCircle(Offset(size.width - 18, 8), 34, halo);
    final kilau = Paint()..color = Colors.white.withValues(alpha: .5);
    for (final (x, y, r) in [
      (size.width - 26, 20.0, 7.0),
      (size.width - 62, 44.0, 3.5),
      (size.width * .55, 10.0, 3.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x, y, x + r, y)
          ..quadraticBezierTo(x, y, x, y + r)
          ..quadraticBezierTo(x, y, x - r, y)
          ..quadraticBezierTo(x, y, x, y - r),
        kilau,
      );
    }
  }

  @override
  bool shouldRepaint(_HiasanGift old) => false;
}

/// Dialog buat gift pribadi atau giveaway Premium.
class GiftDialog extends StatefulWidget {
  const GiftDialog({
    super.key,
    required this.contextKind,
    this.roomId = '',
    this.episodeSlug = '',
    this.animeSlug = '',
    this.fixedTarget,
  });
  final String contextKind, roomId, episodeSlug, animeSlug;
  final String? fixedTarget;

  @override
  State<GiftDialog> createState() => _GiftDialogState();
}

class _GiftDialogState extends State<GiftDialog> {
  final _message = TextEditingController();
  final _target = TextEditingController();
  int _days = 1;
  int _slots = 1;
  final _hari = TextEditingController(text: '1');
  bool _sending = false;
  String? _error;
  List<ChatPerson> _results = [];
  ChatPerson? _picked;

  @override
  void dispose() {
    _message.dispose();
    _target.dispose();
    _hari.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final bersih = q.trim();
    final angka = RegExp(r'^\d+$').hasMatch(bersih);
    if (bersih.isEmpty || (!angka && bersih.length < 2)) return;
    try {
      final list = await context.read<AppState>().cloud.searchPeople(bersih);
      if (mounted) setState(() => _results = list.take(8).toList());
    } catch (_) {}
  }

  Future<void> _send() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null || _sending) return;
    final personal = widget.contextKind == 'profil';
    final targetId = widget.fixedTarget ?? _picked?.id ?? '';
    if (personal && targetId.isEmpty) {
      setState(() => _error = 'Pilih akun penerima terlebih dahulu.');
      return;
    }
    // Pribadi tanpa batas (pagar teknis server), giveaway maks 30 hari.
    final maks = personal ? 36500 : 30;
    if (_days < 1 || _days > maks) {
      setState(() => _error = 'Jumlah hari harus 1–$maks.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await app.cloud.kirimGift(
        days: _days,
        slots: personal ? 1 : _slots,
        to: personal ? targetId : '',
        room: widget.contextKind == 'chat_global' ? widget.roomId : '',
        episodeSlug: widget.contextKind == 'komentar' ? widget.episodeSlug : '',
        animeSlug: widget.contextKind == 'komentar' ? widget.animeSlug : '',
        pesan: _message.text.trim(),
        konteks: widget.contextKind,
      );
      // Saldo Premium pengirim berkurang: samakan baseline/profil.
      // Popup hanya untuk penerima, bukan pengirim.
      unawaited(app.periksaPopupPremium());
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final personal = widget.contextKind == 'profil';
    final dibagikan = _days * (personal ? 1 : _slots);
    final biaya = dibagikan + (dibagikan + 1) ~/ 2;
    return AlertDialog(
      backgroundColor: K.sheetSurface,
      title: Text(personal ? 'Gift Premium pribadi' : 'Giveaway Premium'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Premium kamu terpotong $biaya hari (termasuk potongan 50%).',
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
              if (personal && widget.fixedTarget == null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _target,
                  onChanged: _search,
                  decoration: const InputDecoration(
                    labelText: 'Cari @username atau ID',
                    prefixIcon: Icon(KyoraIcons.search, size: 18),
                  ),
                ),
                for (final p in _results)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: ClipOval(
                      child: Poster(
                        p.avatar,
                        width: 32,
                        height: 32,
                        label: p.name,
                      ),
                    ),
                    title: NamaWarna(
p.name,
id: idWarnaNama(p.avatarFrame),
cadangan: K.text,
ukuran: 14,
),
                    subtitle: (p.handle.isNotEmpty || p.publicId.isNotEmpty)
                        ? Text(
                            [
                              if (p.handle.isNotEmpty) '@${p.handle}',
                              if (p.publicId.isNotEmpty) 'ID ${p.publicId}',
                            ].join(' · '),
                          )
                        : null,
                    trailing: _picked?.id == p.id
                        ? Icon(
                            KyoraIcons.checkCircle,
                            color: K.accent,
                            size: 18,
                          )
                        : null,
                    onTap: () => setState(() => _picked = p),
                  ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Durasi Premium',
                style: TextStyle(color: K.muted, fontSize: 11),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in const [1, 3, 7, 14, 30])
                    ChoiceChip(
                      label: Text('$d hari'),
                      selected: _days == d,
                      onSelected: (_) => setState(() {
                        _days = d;
                        _hari.text = '$d';
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _hari,
                keyboardType: TextInputType.number,
                onChanged: (v) =>
                    setState(() => _days = int.tryParse(v.trim()) ?? 0),
                decoration: InputDecoration(
                  labelText: personal ? 'Jumlah hari' : 'Jumlah hari (maks 30)',
                ),
              ),
              if (!personal) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Jumlah klaim',
                        style: TextStyle(color: K.muted, fontSize: 11),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kurangi slot',
                      onPressed: _slots > 1
                          ? () => setState(() => _slots--)
                          : null,
                      icon: const Text('−', style: TextStyle(fontSize: 20)),
                    ),
                    Text(
                      '$_slots',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    IconButton(
                      tooltip: 'Tambah slot',
                      onPressed: _slots < 100
                          ? () => setState(() => _slots++)
                          : null,
                      icon: const Icon(KyoraIcons.plus, size: 18),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _message,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Pesan (opsional)',
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: K.rose, fontSize: 11.5),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _sending ? null : _send,
          child: Text(_sending ? 'Mengirim…' : 'Kirim'),
        ),
      ],
    );
  }
}
