import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/afinitas_screen.dart';
import 'package:kyora/ui/screens/public_profile_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/afinitas_orbit.dart';
import 'package:kyora/ui/widgets/level.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Paritas profil publik + afinitas vs Kotlin UserProfileScreen.kt /
/// AfinitasScreen.kt / AfinitasBanner.kt.

AffinityProfile _afinitas({
  bool visible = true,
  bool canRequest = false,
  bool requestEnabled = true,
  bool isFriend = false,
  Map<String, dynamic>? pair,
  List<Map<String, dynamic>> relationships = const [],
}) => AffinityProfile.fromJson({
  'visible': visible,
  'can_request': canRequest,
  'request_enabled': requestEnabled,
  'is_friend': isFriend,
  'pair': pair,
  'relationships': relationships,
});

Map<String, dynamic> _pair({
  String status = 'pending',
  bool fromMe = false,
  String kind = 'partner',
}) => {
  'id': 'rel-1',
  'user_id': 'target',
  'name': 'Target',
  'kind': kind,
  'status': status,
  'from_me': fromMe,
  'created_at': 1700000000000,
  'updated_at': 1700000000000,
};

class _CloudPalsu extends CloudApi {
  Map<String, dynamic> profil = {};
  Map<String, dynamic> aktivitas = {
    'visible': true,
    'is_public': true,
    'comments': [],
    'history': [],
  };
  AffinityProfile afinitas = _afinitas();
  FriendProfile teman = const FriendProfile.kosong();
  AffinityState stateAfinitas = AffinityState.fromJson({});
  List<ChatPerson> daftarTeman = [];
  final List<String> panggilan = [];

  @override
  Future<PublicProfile> publicProfile(String id) async =>
      PublicProfile.fromJson(profil);

  @override
  Future<ProfileActivity> profileActivity(String id, {int? limit}) async {
    panggilan.add('activity:$limit');
    return ProfileActivity.fromJson(aktivitas);
  }

  @override
  Future<AffinityProfile> affinityProfile(String id) async => afinitas;

  @override
  Future<FriendProfile> friendProfile(String id) async => teman;

  @override
  Future<AffinityState> affinityState() async => stateAfinitas;

  @override
  Future<FriendState> friends() async => FriendState(friends: daftarTeman);

  @override
  Future<List<ChatPerson>> searchPeople(String query) async {
    panggilan.add('searchPeople:$query');
    return const [];
  }

  @override
  Future<Map<String, int>> fetchXpBanyak(List<String> userIds) async => {
    for (final id in userIds) id: 2500,
  };

  @override
  Future<void> requestAffinity(String targetId, AffinityKind kind) async =>
      panggilan.add('requestAffinity:$targetId:${kind.wire}');

  @override
  Future<void> decideAffinity(
    String id,
    AffinityKind kind,
    bool accept,
  ) async => panggilan.add('decideAffinity:$id:$accept');

  @override
  Future<void> cancelAffinity(String id) async =>
      panggilan.add('cancelAffinity:$id');

  @override
  Future<void> endAffinity(String id) async => panggilan.add('endAffinity:$id');

  @override
  Future<void> requestFriend(String userId) async =>
      panggilan.add('requestFriend:$userId');
}

Map<String, dynamic> _profilDasar({Map<String, dynamic> lebih = const {}}) => {
  'id': 'target',
  'name': 'Target',
  'username': 'Target',
  'handle': 'target_handle',
  'public_id': '12345',
  'bio': 'Halo @teman semua',
  'role': 'member',
  'friends': 7,
  'comments': 42,
  'created_at': DateTime(2024, 1, 2).millisecondsSinceEpoch,
  'last_seen_at': DateTime.now()
      .subtract(const Duration(hours: 3))
      .millisecondsSinceEpoch,
  'online': false,
  ...lebih,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('model & logika murni', () {
    test('request_enabled (tunggal) dibaca, requests_enabled diabaikan', () {
      expect(_afinitas(requestEnabled: false).requestEnabled, isFalse);
      final lama = AffinityProfile.fromJson({'requests_enabled': false});
      expect(lama.requestEnabled, isTrue);
    });

    test('tombol minta tampil saat berteman + can_request (bug lama)', () {
      final a = _afinitas(canRequest: true, isFriend: true);
      expect(aksiAfinitasPair(a, isSelf: false), AksiAfinitasPair.bisaMinta);
    });

    test('semua keadaan pair afinitas', () {
      expect(
        aksiAfinitasPair(
          _afinitas(pair: _pair(status: 'accepted'), isFriend: true),
          isSelf: false,
        ),
        AksiAfinitasPair.terhubung,
      );
      expect(
        aksiAfinitasPair(_afinitas(pair: _pair()), isSelf: false),
        AksiAfinitasPair.pendingBukanTeman,
      );
      expect(
        aksiAfinitasPair(
          _afinitas(pair: _pair(fromMe: true), isFriend: true),
          isSelf: false,
        ),
        AksiAfinitasPair.pendingKeluar,
      );
      expect(
        aksiAfinitasPair(
          _afinitas(pair: _pair(), isFriend: true),
          isSelf: false,
        ),
        AksiAfinitasPair.pendingMasuk,
      );
      for (final s in ['ended', 'declined']) {
        expect(
          aksiAfinitasPair(
            _afinitas(pair: _pair(status: s), isFriend: true),
            isSelf: false,
          ),
          AksiAfinitasPair.jeda,
        );
      }
      expect(
        aksiAfinitasPair(
          _afinitas(requestEnabled: false, isFriend: true),
          isSelf: false,
        ),
        AksiAfinitasPair.permintaanDimatikan,
      );
      expect(
        aksiAfinitasPair(_afinitas(), isSelf: false),
        AksiAfinitasPair.belumTeman,
      );
      expect(
        aksiAfinitasPair(_afinitas(canRequest: true), isSelf: true),
        AksiAfinitasPair.sembunyi,
      );
      expect(aksiAfinitasPair(null, isSelf: false), AksiAfinitasPair.sembunyi);
    });

    test('FriendProfile parse pair + can_request', () {
      final masuk = FriendProfile.fromJson({
        'is_friend': false,
        'can_request': false,
        'pair': {
          'id': 'req-1',
          'user_id': 'target',
          'name': 'Target',
          'status': 'pending',
          'from_me': false,
        },
      });
      expect(masuk.pendingMasuk, isTrue);
      expect(masuk.pair!.requestId, 'req-1');
      final bisa = FriendProfile.fromJson({
        'is_friend': false,
        'can_request': true,
        'pair': null,
      });
      expect(bisa.canRequest, isTrue);
      expect(bisa.pair, isNull);
    });

    test('PublicProfile parse leader_*_rank + teks tag peringkat', () {
      final p = PublicProfile.fromJson(
        _profilDasar(
          lebih: {
            'leader_level_rank': 1,
            'leader_donor_rank': 2,
            'leader_giveaway_rank': 3,
          },
        ),
      );
      expect(p.levelRank, 1);
      expect(p.donorRank, 2);
      expect(p.giveawayRank, 3);
      expect(teksTagPeringkatProfil(1, 0), 'TOP LEVEL 1');
      expect(teksTagPeringkatProfil(0, 2), 'TOP GIVEAWAY 2');
      expect(teksTagPeringkatProfil(1, 2), 'TOP LV1/GV2');
      expect(teksTagPeringkatProfil(4, 0), '');
      expect(teksTagPeringkatProfil(0, 0), '');
    });

    test('saring teman afinitas hanya dari daftar teman', () {
      final teman = [
        const ChatPerson(id: '1', name: 'Sakura', publicId: '111'),
        const ChatPerson(id: '2', name: 'Naruto', publicId: '222'),
      ];
      expect(saringTemanAfinitas(teman, '').length, 2);
      expect(saringTemanAfinitas(teman, 'saku').single.id, '1');
      expect(saringTemanAfinitas(teman, '222').single.id, '2');
      expect(saringTemanAfinitas(teman, 'orang-asing'), isEmpty);
    });

    test('warna jenis afinitas persis Kotlin AfinitasBanner', () {
      expect(gayaAfinitas(AffinityKind.partner).$1, const Color(0xFFFF6B9D));
      expect(gayaAfinitas(AffinityKind.friend).$1, const Color(0xFFFFB347));
      expect(gayaAfinitas(AffinityKind.sibling).$1, const Color(0xFF6BA8FF));
      expect(gayaAfinitas(AffinityKind.trusted).$1, const Color(0xFF9AA6FF));
      expect(
        gayaAfinitas(AffinityKind.partner).$2,
        Icons.local_florist_rounded,
      );
      expect(gayaAfinitas(AffinityKind.trusted).$2, Icons.shield_rounded);
    });

    test('util waktu/tanggal/komentar profil', () {
      final kini = DateTime(2026, 1, 10, 12).millisecondsSinceEpoch;
      expect(waktuRingkasProfil(kini - 30000, sekarangMs: kini), 'baru saja');
      expect(laluProfil(kini - 5 * 60000, sekarangMs: kini), '5 mnt lalu');
      expect(laluProfil(kini - 3 * 3600000, sekarangMs: kini), '3 jam lalu');
      expect(laluProfil(0, sekarangMs: kini), '');
      expect(
        hitungHariSejakProfil(
          DateTime(2026, 1, 9, 23).millisecondsSinceEpoch,
          sekarangMs: kini,
        ),
        2,
      );
      expect(
        tanggalRingkasProfil(DateTime(2024, 1, 2).millisecondsSinceEpoch),
        '2 Jan 2024',
      );
      expect(isiKomentarProfil('#gift abc'), '🎁 Gift Premium');
      expect(
        isiKomentarProfil('#stk https://x.test/stiker.png'),
        'Mengirim stiker',
      );
      expect(
        isiKomentarProfil('lihat https://x.test/a.png keren'),
        'lihat [gambar] keren',
      );
      expect(labelEpisodeProfil('anime-episode-4-sub'), 'Episode 4');
    });
  });

  group('widget profil publik', () {
    late _CloudPalsu cloud;
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      cloud = _CloudPalsu();
      app = AppState(prefs, cloud: cloud);
      app.user = UserProfile.fromJson({'id': 'aku', 'username': 'Aku'});
      XpStore.data.value = {};
    });
    tearDown(() => app.dispose());

    Future<void> mount(WidgetTester tester, Widget child) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: app,
          child: MaterialApp(
            theme: K.theme,
            builder: (context, inner) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: KyoraDimensScope(
                dimens: KyoraDimens.hitung(420),
                child: inner!,
              ),
            ),
            home: child,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
    }

    testWidgets('stat, badge peringkat, handle/id, bergabung, last-seen', (
      tester,
    ) async {
      cloud.profil = _profilDasar(
        lebih: {'leader_level_rank': 1, 'clan_tag': 'KYR', 'clan_id': 'c1'},
      );
      cloud.afinitas = _afinitas(
        isFriend: true,
        relationships: [
          {
            'id': 'r1',
            'user_id': 'lain',
            'name': 'Lain',
            'kind': 'friend',
            'status': 'accepted',
          },
        ],
      );
      cloud.teman = FriendProfile.fromJson({'is_friend': true});
      await mount(tester, const PublicProfileScreen(userId: 'target'));

      expect(find.text('@target_handle'), findsOneWidget);
      expect(find.text('#12345'), findsOneWidget);
      expect(find.text('TOP LEVEL 1'), findsOneWidget);
      expect(find.text('MEMBER'), findsNothing);
      for (final label in ['TEMAN', 'HUBUNGAN', 'KOMENTAR', 'LEVEL', 'EXP']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('7'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(find.text('2500'), findsOneWidget);
      expect(find.textContaining('Bergabung 2 Jan 2024'), findsOneWidget);
      expect(
        find.textContaining('Terakhir dilihat 3 jam lalu'),
        findsOneWidget,
      );
      expect(find.text('Chat dengan Target'), findsOneWidget);
      expect(cloud.panggilan, contains('activity:100'));
    });

    testWidgets('MEMBER fallback + online tanpa pil last-seen', (tester) async {
      cloud.profil = _profilDasar(lebih: {'online': true});
      await mount(tester, const PublicProfileScreen(userId: 'target'));
      expect(find.text('MEMBER'), findsOneWidget);
      expect(find.textContaining('Terakhir dilihat'), findsNothing);
      expect(find.text('Online'), findsNothing);
    });

    testWidgets('minta afinitas: tombol tampil, dialog jenis, kirim', (
      tester,
    ) async {
      cloud.profil = _profilDasar();
      cloud.afinitas = _afinitas(canRequest: true, isFriend: true);
      cloud.teman = FriendProfile.fromJson({'is_friend': true});
      await mount(tester, const PublicProfileScreen(userId: 'target'));

      final tombol = find.text('Minta afinitas dengan Target');
      expect(tombol, findsOneWidget);
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(find.text('Minta afinitas'), findsOneWidget);
      // 'Partner' juga ada di list afinitas Overview; yang diketuk
      // pilihan di dialog (terakhir).
      await tester.tap(find.text('Partner').last);
      await tester.pumpAndSettle();
      expect(cloud.panggilan, contains('requestAffinity:target:partner'));
    });

    testWidgets('belum teman + permintaan dimatikan: teks penjelasan', (
      tester,
    ) async {
      cloud.profil = _profilDasar();
      cloud.afinitas = _afinitas();
      cloud.teman = FriendProfile.fromJson({'can_request': false});
      await mount(tester, const PublicProfileScreen(userId: 'target'));
      expect(
        find.text('Berteman dulu untuk meminta Afinitas.'),
        findsOneWidget,
      );
      expect(
        find.text('Kalian harus berteman untuk memulai chat pribadi.'),
        findsOneWidget,
      );

      cloud.afinitas = _afinitas(requestEnabled: false, isFriend: true);
      cloud.teman = FriendProfile.fromJson({'is_friend': true});
      await mount(
        tester,
        PublicProfileScreen(key: UniqueKey(), userId: 'target'),
      );
      expect(
        find.text('Pengguna ini sedang tidak menerima permintaan afinitas.'),
        findsOneWidget,
      );
    });

    testWidgets('pair pending masuk: terima/tolak; keluar: batalkan', (
      tester,
    ) async {
      cloud.profil = _profilDasar();
      cloud.afinitas = _afinitas(pair: _pair(), isFriend: true);
      cloud.teman = FriendProfile.fromJson({'is_friend': true});
      await mount(tester, const PublicProfileScreen(userId: 'target'));
      expect(find.text('Target mengajak partner.'), findsOneWidget);
      await tester.ensureVisible(find.text('Terima'));
      await tester.tap(find.text('Terima'));
      await tester.pumpAndSettle();
      expect(cloud.panggilan, contains('decideAffinity:rel-1:true'));

      cloud.panggilan.clear();
      cloud.afinitas = _afinitas(pair: _pair(fromMe: true), isFriend: true);
      await mount(
        tester,
        PublicProfileScreen(key: UniqueKey(), userId: 'target'),
      );
      expect(find.text('Permintaan partner sudah dikirim.'), findsOneWidget);
      await tester.ensureVisible(find.text('Batalkan'));
      await tester.tap(find.text('Batalkan'));
      await tester.pumpAndSettle();
      expect(cloud.panggilan, contains('cancelAffinity:rel-1'));
    });

    testWidgets('kartu pasangan + akhiri dengan konfirmasi jeda 24 jam', (
      tester,
    ) async {
      final sejak = DateTime.now()
          .subtract(const Duration(days: 10))
          .millisecondsSinceEpoch;
      cloud.profil = _profilDasar();
      cloud.afinitas = _afinitas(
        pair: _pair(status: 'accepted'),
        isFriend: true,
        relationships: [
          {
            'id': 'rel-1',
            'user_id': 'pasangan',
            'name': 'Pasanganku',
            'kind': 'partner',
            'status': 'accepted',
            'created_at': sejak,
            'updated_at': sejak,
          },
        ],
      );
      cloud.teman = FriendProfile.fromJson({'is_friend': true});
      await mount(tester, const PublicProfileScreen(userId: 'target'));

      expect(find.text('PASANGAN'), findsOneWidget);
      // Nama pasangan tampil di kartu pasangan + list afinitas Overview.
      expect(find.text('Pasanganku'), findsNWidgets(2));
      expect(find.text('HARI'), findsOneWidget);
      expect(find.textContaining('Sejak '), findsOneWidget);
      // Tidak ada chip pair duplikat bentuk lama.
      expect(find.textContaining('Partner · Pasanganku'), findsNothing);
      expect(find.text('Kalian terhubung sebagai partner.'), findsOneWidget);

      await tester.ensureVisible(find.text('Akhiri'));
      await tester.tap(find.text('Akhiri'));
      await tester.pumpAndSettle();
      expect(find.text('Akhiri hubungan?'), findsOneWidget);
      expect(find.textContaining('setelah 24 jam'), findsOneWidget);
      await tester.tap(find.text('Akhiri').last);
      await tester.pumpAndSettle();
      expect(cloud.panggilan, contains('endAffinity:rel-1'));
    });

    testWidgets('jeda 24 jam tampil sebagai teks', (tester) async {
      cloud.profil = _profilDasar();
      cloud.afinitas = _afinitas(pair: _pair(status: 'ended'), isFriend: true);
      cloud.teman = FriendProfile.fromJson({'is_friend': true});
      await mount(tester, const PublicProfileScreen(userId: 'target'));
      expect(
        find.text('Permintaan baru ke orang ini tersedia setelah jeda 24 jam.'),
        findsOneWidget,
      );
    });

    testWidgets('tab komentar/riwayat + load-more 8 lalu +10', (tester) async {
      cloud.profil = _profilDasar();
      cloud.aktivitas = {
        'visible': true,
        'is_public': true,
        'comments': [
          for (var i = 0; i < 20; i++)
            {
              'id': 'k$i',
              'episode_slug': 'anime-$i-episode-2',
              'anime_slug': 'anime-$i',
              'anime_title': 'Anime $i',
              'poster': '',
              'body': i == 0
                  ? '#gift x'
                  : 'isi https://x.test/a.png komentar $i',
              'is_reply': i == 1,
              'created_at': DateTime.now()
                  .subtract(const Duration(hours: 2))
                  .millisecondsSinceEpoch,
            },
        ],
        'history': [
          {
            'anime_slug': 'anime-0',
            'anime_title': 'Anime 0',
            'episode_slug': 'anime-0-episode-3',
            'episode_title': 'Episode 3',
            'poster': '',
            'position_ms': 500,
            'duration_ms': 1000,
            'updated_at': DateTime.now()
                .subtract(const Duration(hours: 1))
                .millisecondsSinceEpoch,
          },
        ],
      };
      await mount(tester, const PublicProfileScreen(userId: 'target'));
      // Kartu terakhir ditonton di atas tab.
      expect(find.text('TERAKHIR DITONTON'), findsOneWidget);

      await tester.tap(find.text('Komentar'));
      await tester.pumpAndSettle();
      expect(find.text('Anime 7'), findsOneWidget);
      expect(find.text('Anime 8'), findsNothing);
      expect(find.text('🎁 Gift Premium'), findsOneWidget);
      expect(find.textContaining('[gambar]'), findsWidgets);
      expect(find.textContaining('Episode 2'), findsWidgets);
      expect(find.textContaining('Membalas'), findsOneWidget);

      await tester.ensureVisible(find.text('Tampilkan lebih banyak'));
      await tester.tap(find.text('Tampilkan lebih banyak'));
      await tester.pumpAndSettle();
      expect(find.text('Anime 17'), findsOneWidget);
      expect(find.text('Anime 18'), findsNothing);

      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('50% ditonton'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
    });

    testWidgets('profil sendiri: Pengaturan, afinitas ajakan, email, bio', (
      tester,
    ) async {
      app.user = UserProfile.fromJson({'id': 'target', 'username': 'Target'});
      cloud.profil = _profilDasar(lebih: {'bio': '', 'email': 'aku@x.test'});
      cloud.afinitas = _afinitas();
      await mount(tester, const PublicProfileScreen(userId: 'target'));
      expect(find.text('Pengaturan'), findsOneWidget);
      expect(find.text('Belum ada bio — ketuk untuk menambahkan'), findsOne);
      expect(find.text('AFINITAS'), findsOneWidget);
      expect(
        find.text('Ajak pasangan, sahabat, dan lainnya lewat tab Explore'),
        findsOneWidget,
      );
      expect(find.text('aku@x.test'), findsOneWidget);
      expect(find.textContaining('Minta afinitas'), findsNothing);
    });

    testWidgets('tambah teman dari can_request', (tester) async {
      cloud.profil = _profilDasar();
      cloud.teman = FriendProfile.fromJson({'can_request': true});
      await mount(tester, const PublicProfileScreen(userId: 'target'));
      await tester.tap(find.text('Tambah Teman'));
      await tester.pumpAndSettle();
      expect(cloud.panggilan, contains('requestFriend:target'));
    });
  });

  group('widget layar afinitas', () {
    late _CloudPalsu cloud;
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      cloud = _CloudPalsu();
      app = AppState(prefs, cloud: cloud);
      app.user = UserProfile.fromJson({'id': 'aku', 'username': 'Aku'});
    });
    tearDown(() => app.dispose());

    Future<void> mount(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: app,
          child: MaterialApp(
            theme: K.theme,
            builder: (context, inner) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: KyoraDimensScope(
                dimens: KyoraDimens.hitung(420),
                child: inner!,
              ),
            ),
            home: const AfinitasScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
    }

    testWidgets('tambah afinitas hanya menyaring teman lokal', (tester) async {
      cloud.daftarTeman = [
        const ChatPerson(id: '1', name: 'Sakura', publicId: '111'),
        const ChatPerson(id: '2', name: 'Naruto', publicId: '222'),
      ];
      await mount(tester);
      await tester.tap(find.byTooltip('Tambah afinitas'));
      await tester.pumpAndSettle();
      expect(find.text('Sakura'), findsOneWidget);
      expect(find.text('Naruto'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'saku');
      await tester.pumpAndSettle();
      expect(find.text('Sakura'), findsOneWidget);
      expect(find.text('Naruto'), findsNothing);
      expect(
        cloud.panggilan.where((e) => e.startsWith('searchPeople')),
        isEmpty,
      );
      await tester.tap(find.text('Sakura'));
      await tester.pumpAndSettle();
      expect(cloud.panggilan, contains('requestAffinity:1:friend'));
    });

    testWidgets('akhiri hubungan aktif lewat dialog konfirmasi', (
      tester,
    ) async {
      cloud.stateAfinitas = AffinityState.fromJson({
        'active': [
          {
            'id': 'rel-9',
            'user_id': 'lain',
            'name': 'Lain',
            'kind': 'sibling',
            'status': 'accepted',
          },
        ],
      });
      await mount(tester);
      await tester.ensureVisible(find.byTooltip('Akhiri afinitas'));
      await tester.tap(find.byTooltip('Akhiri afinitas'));
      await tester.pumpAndSettle();
      expect(find.text('Akhiri hubungan?'), findsOneWidget);
      expect(cloud.panggilan, isNot(contains('endAffinity:rel-9')));
      await tester.tap(find.text('Akhiri'));
      await tester.pumpAndSettle();
      expect(cloud.panggilan, contains('endAffinity:rel-9'));
    });
  });
}
