import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'game/overlays.dart';
import 'game/super_jump_game.dart';

void main() {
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
            'download': (context, game) => DownloadOverlay(game: game),
            'records': (context, game) => RecordsOverlay(game: game),
            'gameover': (context, game) => ResultOverlay(game: game),
          },
        ),
      ),
    );
  }
}
