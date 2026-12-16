import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../character.dart';
import '../game_config.dart';
import '../level.dart';
import '../super_jump_game.dart';

/// The player: auto-runs forward, variable-height jump, AABB collision.
class Player extends PositionComponent with HasGameReference<SuperJumpGame> {
  Player({required Vector2 position})
    : super(position: position, size: GameConfig.playerSize.clone());

  final Vector2 velocity = Vector2.zero();

  bool onGround = false;
  bool facingRight = true;

  /// Previous frame's bottom edge, used to tell whether an enemy was stomped
  /// from above.
  double prevBottom = 0;

  double _animTime = 0;
  double _coyote = 0;
  double _jumpBuffer = 0;
  bool _jumpHeld = false;

  Rect get rect => Rect.fromLTWH(position.x, position.y, size.x, size.y);
  double get bottom => position.y + size.y;

  @override
  void update(double dt) {
    super.update(dt);
    if (game.status.value != GameStatus.playing) return;

    prevBottom = bottom;
    _animTime += dt;

    final input = game.input;

    // ---------------- Auto-run forward ----------------
    // The character never stops and only ever runs to the right (like Chrome's
    // dino). The speed is driven by the game so it can ramp up over time.
    velocity.x = game.runSpeed;
    facingRight = true;

    // ---------------- Jump (with coyote time + input buffer) ----------------
    if (input.jump && !_jumpHeld) {
      _jumpBuffer = GameConfig.jumpBuffer;
    } else {
      _jumpBuffer = math.max(0, _jumpBuffer - dt);
    }
    _jumpHeld = input.jump;

    _coyote = onGround ? GameConfig.coyoteTime : math.max(0, _coyote - dt);

    if (_jumpBuffer > 0 && _coyote > 0) {
      velocity.y = -GameConfig.jumpSpeed;
      onGround = false;
      _jumpBuffer = 0;
      _coyote = 0;
      game.onPlayerJump();
    }

    // ---------------- Gravity ----------------
    final rising = velocity.y < 0;
    final g = (rising && input.jump)
        ? GameConfig.gravity * GameConfig.jumpGravityScale
        : GameConfig.gravity;
    velocity.y = math.min(velocity.y + g * dt, GameConfig.maxFallSpeed);

    _moveAndCollide(dt);
  }

  void _moveAndCollide(double dt) {
    const skin = GameConfig.collisionSkin;

    // ---- X axis ----
    // Only the ground blocks the player horizontally. The floating bricks and
    // question blocks are landable/head-bumpable but must never stop forward
    // motion, otherwise jumping into the side of a platform would leave the
    // auto-runner stuck in mid-air.
    position.x += velocity.x * dt;
    for (final block in game.blocks) {
      if (block.type != BlockType.ground) continue;
      final solid = block.rect;
      // Inset vertically by the skin so "standing on the ground" is not
      // mistaken for a horizontal collision (float32 rounding leaves the feet
      // about 1e-5 above the ground, which reads as a phantom overlap).
      final probe = Rect.fromLTWH(
        position.x,
        position.y + skin,
        size.x,
        size.y - 2 * skin,
      );
      if (!probe.overlaps(solid)) continue;
      if (velocity.x > 0) {
        position.x = solid.left - size.x;
      } else if (velocity.x < 0) {
        position.x = solid.right;
      }
      velocity.x = 0;
    }
    if (position.x < 0) {
      position.x = 0;
      velocity.x = 0;
    }

    // ---- Y axis ----
    onGround = false;
    position.y += velocity.y * dt;
    for (final block in game.blocks) {
      final solid = block.rect;
      // Inset horizontally by the skin so "touching a wall" is not mistaken
      // for landing on it.
      final probe = Rect.fromLTWH(
        position.x + skin,
        position.y,
        size.x - 2 * skin,
        size.y,
      );
      if (!probe.overlaps(solid)) continue;
      if (velocity.y > 0) {
        position.y = solid.top - size.y;
        velocity.y = 0;
        onGround = true;
      } else if (velocity.y < 0) {
        position.y = solid.bottom;
        velocity.y = 0;
        game.onHeadBump(block);
      }
    }

    // Right edge of the world.
    final right = game.levelBounds.right;
    if (position.x + size.x > right) {
      position.x = right - size.x;
      velocity.x = 0;
    }
  }

  /// Small bounce after stomping an enemy.
  void bounce() {
    velocity.y = -GameConfig.stompBounce;
    onGround = false;
  }

  /// Puts the player back at [start].
  void respawn(Vector2 start) {
    position.setFrom(start);
    velocity.setZero();
    onGround = false;
    facingRight = true;
    _coyote = 0;
    _jumpBuffer = 0;
  }

  /// Diagonal outline offsets used to give a player-made character a readable
  /// edge against the sky.
  static const List<Offset> _outlineOffsets = [
    Offset(-1.2, 0),
    Offset(1.2, 0),
    Offset(0, -1.2),
    Offset(0, 1.2),
    Offset(-0.9, -0.9),
    Offset(0.9, -0.9),
    Offset(-0.9, 0.9),
    Offset(0.9, 0.9),
  ];

  @override
  void render(Canvas canvas) {
    final w = size.x;
    final h = size.y;

    // A character created from a picture is drawn as a real character: its
    // aspect ratio is kept and its feet rest on the ground, instead of the
    // photo being stretched across the whole player box.
    final image = game.characterImage;
    if (image != null) {
      final iw = image.width.toDouble();
      final ih = image.height.toDouble();
      final scale = math.min(w / iw, h / ih);
      final dw = iw * scale;
      final dh = ih * scale;
      final left = (w - dw) / 2;
      final top = h - dh;
      final src = Rect.fromLTWH(0, 0, iw, ih);

      // Outline (drawn from the picture's own silhouette) so the cut-out
      // character stays readable no matter what is behind it.
      final outline = Paint()
        ..colorFilter = const ColorFilter.mode(
          Color(0xFF14213D),
          BlendMode.srcIn,
        )
        ..filterQuality = FilterQuality.medium;
      for (final offset in _outlineOffsets) {
        canvas.drawImageRect(
          image,
          src,
          Rect.fromLTWH(left + offset.dx, top + offset.dy, dw, dh),
          outline,
        );
      }
      canvas.drawImageRect(
        image,
        src,
        Rect.fromLTWH(left, top, dw, dh),
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }

    final preset = game.characterPreset;
    paintCharacter(
      canvas,
      Size(w, h),
      cap: preset.cap,
      shirt: preset.shirt,
      overalls: preset.overalls,
      skin: preset.skin,
      facingRight: facingRight,
      animTime: _animTime,
      running: onGround && velocity.x.abs() > 20,
    );
  }
}
