import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_jump_bros/game/cloud.dart';
import 'package:super_jump_bros/game/leaderboard.dart';
import 'package:super_jump_bros/game/profile.dart';
import 'package:super_jump_bros/game/store.dart';
import 'package:super_jump_bros/game/super_jump_game.dart';
import 'package:super_jump_bros/main.dart';

/// Advances a few frames without waiting for every animation to settle (the
/// game runs a continuous ticker, so `pumpAndSettle` would time out).
Future<void> pumpFrames(WidgetTester tester, [int frames = 6]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Registers placeholder overlay builders so methods that toggle overlays
/// (`saveProfile`, `openProfileEditor`) can run without a `GameWidget`
/// (normally the widget registers the real builders from `overlayBuilderMap`).
void registerOverlays(SuperJumpGame game) {
  for (final name in const [
    'hud',
    'menu',
    'profile',
    'players',
    'store',
    'records',
    'gameover',
    'controls',
    'sync',
    'paused',
  ]) {
    game.overlays.addEntry(name, (_, _) => const SizedBox.shrink());
  }
}

void main() {
  testWidgets('first launch asks the user to create a player', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const SuperJumpBrosApp());
    await pumpFrames(tester);

    expect(find.text('CREATE YOUR PLAYER'), findsOneWidget);
    expect(find.text('Your name'), findsOneWidget);
  });

  testWidgets('a saved profile boots to the main menu', (tester) async {
    SharedPreferences.setMockInitialValues({
      'profile.name': 'Alex',
      'profile.character': 'blue',
    });

    await tester.pumpWidget(const SuperJumpBrosApp());
    await pumpFrames(tester);

    expect(find.text('SUPER JUMP BROS'), findsOneWidget);
    expect(find.text('Playing as Alex'), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
    // The main menu links to the store and the player manager.
    expect(find.text('Store'), findsOneWidget);
    expect(find.text('Players'), findsOneWidget);
  });

  test('initial status is ready', () {
    final game = SuperJumpGame();
    expect(game.status.value, GameStatus.ready);
  });

  testWidgets('a picture becomes a cut-out character sprite', (tester) async {
    // A picture with a plain background and a subject in the middle.
    final source = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, 120, 120),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.drawCircle(
        const ui.Offset(60, 60),
        30,
        ui.Paint()..color = const ui.Color(0xFFE53935),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(120, 120);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      image.dispose();
      return data!.buffer.asUint8List();
    });

    final sprite = await tester.runAsync(
      () => buildCharacterSpriteBytes(source!),
    );

    final decoded = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(sprite!);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final pixels = raw!.buffer.asUint8List();
      final w = image.width;
      final h = image.height;
      final cornerAlpha = pixels[3];
      final centerAlpha = pixels[((h ~/ 2) * w + w ~/ 2) * 4 + 3];
      image.dispose();
      return (w, h, cornerAlpha, centerAlpha);
    });

    expect(decoded!.$3, 0, reason: 'the background is removed');
    expect(decoded.$4, 255, reason: 'the subject is kept');
    expect(decoded.$1, lessThan(120), reason: 'the picture is cropped');
    expect(decoded.$2, lessThan(120), reason: 'the picture is cropped');
  });

  test('the old single-profile data migrates into the new format', () async {
    SharedPreferences.setMockInitialValues({
      'profile.name': 'Alex',
      'profile.character': 'blue',
    });

    final state = await ProfileStore().load();
    expect(state.profiles.length, 1);
    expect(state.profiles.first.name, 'Alex');
    expect(state.profiles.first.characterId, 'blue');
    expect(state.activeId, state.profiles.first.id);
  });

  test('profiles round-trip through local storage with their wallets', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ProfileStore();

    const alex = PlayerProfile(
      id: 'p1',
      name: 'Alex',
      characterId: 'red',
      coins: 120,
      ownedCharacters: ['red', 'green'],
      inventory: {'shield': 2},
      armedPowerUps: ['shield'],
      bestScore: 900,
    );
    const bea = PlayerProfile(id: 'p2', name: 'Bea', characterId: 'blue');

    await store.save(const [alex, bea], 'p2');
    final state = await store.load();

    expect(state.profiles.length, 2);
    expect(state.activeId, 'p2');
    expect(state.active!.name, 'Bea');

    final loadedAlex = state.profiles.firstWhere((p) => p.id == 'p1');
    expect(loadedAlex.coins, 120);
    expect(loadedAlex.ownedCharacters, ['red', 'green']);
    expect(loadedAlex.inventory['shield'], 2);
    expect(loadedAlex.armedPowerUps, ['shield']);
    expect(loadedAlex.bestScore, 900);
  });

  test('players can be added, switched and deleted', () async {
    SharedPreferences.setMockInitialValues({});
    final game = SuperJumpGame();
    registerOverlays(game);

    await game.saveProfile(name: 'Alex', characterId: 'red');
    expect(game.profiles.value.length, 1);
    expect(game.profile.value!.name, 'Alex');

    game.openProfileEditor(createNew: true);
    await game.saveProfile(name: 'Bea', characterId: 'red');
    expect(game.profiles.value.length, 2);

    final alex = game.profiles.value.firstWhere((p) => p.name == 'Alex');
    final bea = game.profiles.value.firstWhere((p) => p.name == 'Bea');
    expect(game.profile.value!.id, bea.id);

    await game.selectProfile(alex.id);
    expect(game.profile.value!.id, alex.id);

    await game.deleteProfile(alex.id);
    expect(game.profiles.value.length, 1);
    expect(game.profile.value!.id, bea.id);
  });

  test('characters can be bought with coins', () async {
    SharedPreferences.setMockInitialValues({});
    final game = SuperJumpGame();
    game.profile.value = const PlayerProfile(
      id: 'p1',
      name: 'Alex',
      characterId: 'red',
      coins: 300,
    );
    game.profiles.value = [game.profile.value!];

    // A brand new player only owns the free character.
    expect(game.profile.value!.owns('green'), isFalse);
    expect(game.profile.value!.owns('red'), isTrue);

    expect(await game.buyCharacter('green'), isTrue);
    expect(game.profile.value!.owns('green'), isTrue);
    expect(game.profile.value!.coins, 180);

    // Buying what is already owned, or something unaffordable, fails.
    expect(await game.buyCharacter('green'), isFalse);
    expect(await game.buyCharacter('sun'), isFalse);
    expect(game.profile.value!.coins, 180);

    // Wearing an owned character sticks.
    await game.selectCharacter('green');
    expect(game.profile.value!.characterId, 'green');
  });

  test('power-ups are bought, armed and consumed on the run', () async {
    SharedPreferences.setMockInitialValues({});
    final game = SuperJumpGame();
    game.profile.value = const PlayerProfile(
      id: 'p1',
      name: 'Alex',
      characterId: 'red',
      coins: 500,
    );
    game.profiles.value = [game.profile.value!];

    expect(await game.buyPowerUp(kExtraLifeId), isTrue);
    expect(game.profile.value!.inventory[kExtraLifeId], 1);
    expect(game.profile.value!.coins, 400);

    // Arming toggles, but only for an owned power-up.
    await game.toggleArmedPowerUp(kShieldId);
    expect(game.profile.value!.armedPowerUps, isEmpty);
    await game.toggleArmedPowerUp(kExtraLifeId);
    expect(game.profile.value!.armedPowerUps, contains(kExtraLifeId));

    // Starting a run consumes the armed power-up and grants the extra life.
    game.startGame();
    expect(game.activePowerUps, contains(kExtraLifeId));
    expect(game.profile.value!.armedPowerUps, isEmpty);
    expect(game.profile.value!.inventory.containsKey(kExtraLifeId), isFalse);
    expect(game.lives.value, 4);
  });

  test('sync codes are generated, normalised and formatted', () {
    expect(newSyncCode().length, 8);
    expect(normaliseSyncCode('k7qm-3fta'), 'K7QM3FTA');
    expect(normaliseSyncCode(' K7QM 3FTA '), 'K7QM3FTA');
    expect(formatSyncCode('k7qm3fta'), 'K7QM-3FTA');
  });

  test('cloud profiles push and pull through Supabase', () async {
    Map<String, dynamic>? stored;
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        // Upserts target the code column.
        expect(request.url.queryParameters['on_conflict'], 'code');
        stored = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('', 201);
      }
      if (request.method == 'GET') {
        expect(request.url.queryParameters['code'], 'eq.K7QM3FTA');
        if (stored == null) return http.Response('[]', 200);
        return http.Response(jsonEncode([stored]), 200);
      }
      return http.Response('', 404);
    });
    final cloud = CloudProfiles(
      client: client,
      url: 'https://example.supabase.co',
      anonKey: 'anon',
    );

    const profile = PlayerProfile(
      id: 'p1',
      name: 'Alex',
      characterId: 'green',
      coins: 320,
      ownedCharacters: ['red', 'green'],
      inventory: {'shield': 1},
      armedPowerUps: ['shield'],
      bestScore: 1500,
    );

    // The typed code is normalised before it reaches the cloud.
    expect(await cloud.push(profile, 'k7qm-3fta'), isTrue);

    final (status, loaded) = await cloud.pull('K7QM-3FTA');
    expect(status, CloudLoadStatus.loaded);
    expect(loaded!.name, 'Alex');
    expect(loaded.characterId, 'green');
    expect(loaded.coins, 320);
    expect(loaded.ownedCharacters, ['red', 'green']);
    expect(loaded.inventory['shield'], 1);
    expect(loaded.bestScore, 1500);
    expect(loaded.syncCode, 'K7QM3FTA');
  });

  test('pulling an unknown code reports notFound', () async {
    final client = MockClient((request) async => http.Response('[]', 200));
    final cloud = CloudProfiles(
      client: client,
      url: 'https://example.supabase.co',
      anonKey: 'anon',
    );
    final (status, loaded) = await cloud.pull('ZZZZZZZZ');
    expect(status, CloudLoadStatus.notFound);
    expect(loaded, isNull);
  });

  test('a player can be saved to the cloud and loaded on another device', () async {
    SharedPreferences.setMockInitialValues({});
    Map<String, dynamic>? row;
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        row = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('', 201);
      }
      if (row == null) return http.Response('[]', 200);
      return http.Response(jsonEncode([row]), 200);
    });
    CloudProfiles cloud() => CloudProfiles(
      client: client,
      url: 'https://example.supabase.co',
      anonKey: 'anon',
    );

    // Device 1: play, earn coins, then get a sync code.
    final device1 = SuperJumpGame(cloud: cloud());
    registerOverlays(device1);
    await device1.saveProfile(name: 'Alex', characterId: 'red');
    final code = await device1.ensureSyncCode();
    expect(code.length, 8);
    expect(device1.profile.value!.syncCode, code);
    expect(await device1.pushProfileToCloud(), isTrue);

    // Device 2: fresh install, load the same player with the code.
    final device2 = SuperJumpGame(cloud: cloud());
    registerOverlays(device2);
    final status = await device2.loadProfileFromCloud(code);
    expect(status, CloudLoadStatus.loaded);
    expect(device2.profile.value!.name, 'Alex');
    expect(device2.profile.value!.syncCode, code);
    expect(device2.profiles.value.length, 1);
  });

  test('leaderboard keeps the best score per name and ranks the player', () async {
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode([
            {'name': 'Alex', 'score': 900, 'coins': 3},
            {'name': 'Alex', 'score': 400, 'coins': 1},
            {'name': 'Bea', 'score': 1200, 'coins': 5},
          ]),
          200,
        );
      }
      return http.Response('', 201);
    });
    final board = Leaderboard(
      client: client,
      url: 'https://example.supabase.co',
      anonKey: 'anon',
    );

    final rows = await board.fetchTop();
    expect(rows.map((row) => row.name).toList(), ['Bea', 'Alex']);
    expect(rows.first.score, 1200);

    const entry = ScoreEntry(name: 'Alex', score: 900);
    final updated = await board.submit(entry);
    expect(Leaderboard.rankOf(entry, updated!), 2);
  });
}
