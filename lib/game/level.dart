import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import 'game_config.dart';
import 'super_jump_game.dart';

const double _t = GameConfig.tile;

/// Kind of solid tile.
enum BlockType {
  /// Ground / step.
  ground,

  /// Brick.
  brick,

  /// Question block (contains a coin).
  question,
}

/// Definition of a single solid tile, in world coordinates.
class BlockSpec {
  const BlockSpec(this.rect, this.type, {this.hasCoin = false});

  final Rect rect;
  final BlockType type;
  final bool hasCoin;
}

/// Builds an endless, side-scrolling world.
///
/// Terrain is emitted column by column just ahead of the player and trimmed
/// once it is far behind, so the level never ends. As the run goes on, gaps
/// get wider and obstacles get denser, keeping pace with the rising run speed.
class LevelGenerator {
  LevelGenerator(this.game, {int seed = 20240607}) : _rng = math.Random(seed);

  final SuperJumpGame game;
  final math.Random _rng;

  /// Row the main ground sits on, and the total number of rows in the world.
  static const int groundRow = 10;
  static const int rows = 12;

  /// Next column whose ground has not been generated yet.
  int _col = 0;

  /// How many columns have passed since the last pit (keeps gaps apart).
  int _colsSincePit = 0;

  /// Where the player spawns.
  Vector2 get playerStart =>
      Vector2(2 * _t, groundRow * _t - GameConfig.playerSize.y);

  /// Resets the generator and lays down a safe opening stretch.
  void reset() {
    _col = 0;
    _colsSincePit = 0;
    _emitStartRun();
  }

  /// Generates terrain until it reaches well past [playerX].
  void ensureAhead(double playerX) {
    final frontier = playerX + 1600;
    while (_col * _t < frontier) {
      _emitChunk();
    }
  }

  /// Removes everything that is now far behind [playerX].
  void cullBehind(double playerX) {
    final cutoff = playerX - 900;

    game.blocks.removeWhere((block) {
      if (block.rect.right >= cutoff) return false;
      block.removeFromParent();
      return true;
    });
    game.solidRects.removeWhere((rect) => rect.right < cutoff);
    game.coins.removeWhere((coin) {
      if (coin.rect.right >= cutoff) return false;
      coin.removeFromParent();
      return true;
    });
    game.enemies.removeWhere((enemy) {
      if (enemy.rect.right >= cutoff) return false;
      enemy.removeFromParent();
      return true;
    });
  }

  // ------------------------------------------------------------ tile helpers
  void _ground(int col, int row) => game.addBlockSpec(
    BlockSpec(Rect.fromLTWH(col * _t, row * _t, _t, _t), BlockType.ground),
  );

  void _brick(int col, int row) => game.addBlockSpec(
    BlockSpec(Rect.fromLTWH(col * _t, row * _t, _t, _t), BlockType.brick),
  );

  void _question(int col, int row) => game.addBlockSpec(
    BlockSpec(
      Rect.fromLTWH(col * _t, row * _t, _t, _t),
      BlockType.question,
      hasCoin: true,
    ),
  );

  void _coin(int col, int row) =>
      game.addCoinAt(Vector2(col * _t + _t / 2, row * _t + _t / 2));

  void _enemy(int col) => game.addEnemyAt(
    Vector2(
      col * _t + (_t - GameConfig.enemySize.x) / 2,
      (groundRow - 1) * _t + (_t - GameConfig.enemySize.y),
    ),
  );

  /// A full ground column (two tiles thick).
  void _groundColumn(int col) {
    _ground(col, groundRow);
    _ground(col, groundRow + 1);
  }

  // --------------------------------------------------------------- patterns
  /// The opening stretch is always flat so the player can find their feet.
  void _emitStartRun() {
    for (var c = 0; c < 26; c++) {
      _groundColumn(c);
    }
    _coin(6, 8);
    _coin(7, 8);
    _coin(8, 8);
    _question(11, 6);
    _col = 26;
    _colsSincePit = 0;
  }

  void _emitChunk() {
    final d = game.difficulty;
    final pitChance = 0.14 + 0.34 * d;
    if (_colsSincePit >= 6 && _rng.nextDouble() < pitChance) {
      _emitPit(d);
      return;
    }

    // Only jumps and enemies are used as obstacles: an auto-runner has no way
    // to climb a vertical wall, so every pattern must be clearable by running
    // or jumping.
    final roll = _rng.nextDouble();
    if (roll < 0.28) {
      _emitPlatforms(d);
    } else if (roll < 0.62) {
      _emitEnemyRun(d);
    } else {
      _emitFlatRun();
    }
  }

  /// Plain ground, sometimes decorated with coins or a single block.
  void _emitFlatRun({
    int minLength = 4,
    int maxLength = 8,
    bool decorate = true,
  }) {
    final length = minLength + _rng.nextInt(maxLength - minLength + 1);
    final start = _col;
    for (var c = start; c < start + length; c++) {
      _groundColumn(c);
    }

    if (decorate) {
      if (_rng.nextBool()) {
        final c = start + 1 + _rng.nextInt(length - 3);
        _coin(c, groundRow - 2);
        _coin(c + 1, groundRow - 3);
        _coin(c + 2, groundRow - 2);
      }
      if (_rng.nextDouble() < 0.3) {
        final c = start + 1 + _rng.nextInt(length - 2);
        if (_rng.nextBool()) {
          _question(c, groundRow - 4);
        } else {
          _brick(c, groundRow - 4);
        }
      }
    }

    _col = start + length;
    _colsSincePit += length;
  }

  /// A gap in the ground. Wider gaps appear as the difficulty rises.
  void _emitPit(double d) {
    _emitFlatRun(minLength: 2, maxLength: 3, decorate: false);

    final width = 2 + (_rng.nextDouble() * (2 + 3 * d)).floor(); // 2..5
    for (var i = 0; i < width; i++) {
      _coin(_col + i, groundRow - 3);
    }
    _col += width;

    for (var c = _col; c < _col + 2; c++) {
      _groundColumn(c);
    }
    _col += 2;
    _colsSincePit = 2;
  }

  /// A row of floating bricks with coins to grab.
  void _emitPlatforms(double d) {
    final length = 4 + _rng.nextInt(5); // 4..8
    final start = _col;
    for (var c = start; c < start + length; c++) {
      _groundColumn(c);
    }

    // Three rows above the ground, leaving room to run underneath.
    final raised = groundRow - 3;
    for (var c = start + 1; c < start + length - 1; c++) {
      _brick(c, raised);
      if ((c - start) % 2 == 0) _coin(c, raised - 2);
    }

    if (_rng.nextDouble() < 0.3 + 0.4 * d) {
      _enemy(start + length - 1);
    }

    _col = start + length;
    _colsSincePit += length;
  }

  /// Open ground patrolled by one or more enemies.
  void _emitEnemyRun(double d) {
    final length = 6 + _rng.nextInt(5); // 6..10
    final start = _col;
    for (var c = start; c < start + length; c++) {
      _groundColumn(c);
    }

    final count = 1 + (_rng.nextDouble() * (1 + 2 * d)).floor(); // 1..3
    for (var i = 0; i < count; i++) {
      _enemy(start + 1 + _rng.nextInt(length - 2));
    }

    _col = start + length;
    _colsSincePit += length;
  }
}
