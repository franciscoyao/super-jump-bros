import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/overlays.dart';
import 'game/super_jump_game.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The game is a side-scrolling runner built around a 16:9 view, so it is
  // meant to be played in landscape on a phone or tablet.
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  // Hide the status and navigation bars so the game fills the whole screen.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const SuperJumpBrosApp());
}

class SuperJumpBrosApp extends StatelessWidget {
  const SuperJumpBrosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Super Jump Bros',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE53935)),
      ),
      // Cap the OS font scaling: the HUD and the menus use fixed-size game
      // text, and a very large accessibility scale would overflow them.
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(maxScaleFactor: 1.2),
          ),
          child: child!,
        );
      },
      home: const GamePage(),
    );
  }
}

class GamePage extends StatefulWidget {
  const GamePage({super.key});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  final SuperJumpGame _game = SuperJumpGame();

  /// Shared with [GameWidget] so keyboard focus can be handed back to the
  /// game after the user taps a menu button or the on-screen controls.
  /// Without this, tapping a button moves focus to the button and the
  /// arrow/space keys stop reaching the game.
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    _game.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerUp: (_) => _focusNode.requestFocus(),
        child: GameWidget<SuperJumpGame>(
          game: _game,
          focusNode: _focusNode,
          autofocus: true,
          overlayBuilderMap: {
            'hud': (context, game) => HudOverlay(game: game),
            'controls': (context, game) => TouchControls(game: game),
            'menu': (context, game) => MainMenuOverlay(game: game),
            'profile': (context, game) => ProfileOverlay(game: game),
            'players': (context, game) => PlayersOverlay(game: game),
            'store': (context, game) => StoreOverlay(game: game),
            'sync': (context, game) => SyncOverlay(game: game),
            'paused': (context, game) => PauseOverlay(game: game),
            'download': (context, game) => DownloadOverlay(game: game),
            'records': (context, game) => RecordsOverlay(game: game),
            'gameover': (context, game) => ResultOverlay(game: game),
          },
        ),
      ),
    );
  }
}
