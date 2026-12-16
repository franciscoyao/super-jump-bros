import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../game_config.dart';
import '../super_jump_game.dart';

/// Enemy (a mushroom): patrols left and right, turning around at walls or
/// ledges. Squashed and removed when stomped.
class Enemy extends PositionComponent with HasGameReference<SuperJumpGame> {
  Enemy({required Vector2 position, this.speed = 62})
    : super(position: position, size: GameConfig.enemySize.clone()) {
    velocity.x = -speed;
  }

  final double speed;
  final Vector2 velocity = Vector2.zero();

  bool squashed = false;
  bool dead = false;

  double _squashTimer = 0;

  Rect get rect => Rect.fromLTWH(position.x, position.y, size.x, size.y);

  void squash() {
    if (squashed || dead) return;
    squashed = true;
    velocity.setZero();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dead) return;
    if (game.status.value != GameStatus.playing) return;

    if (squashed) {
      _squashTimer += dt;
      if (_squashTimer > 0.45) {
        dead = true;
        removeFromParent();
      }
      return;
    }

    final solids = game.solidRects;

    // Gravity.
    velocity.y = math.min(
      velocity.y + GameConfig.gravity * dt,
      GameConfig.maxFallSpeed,
    );

    // Horizontal movement: turn around at a wall or a ledge.
    final dir = velocity.x < 0 ? -1.0 : 1.0;
    final nextX = position.x + velocity.x * dt;
    const skin = GameConfig.collisionSkin;
    final wallProbe = Rect.fromLTWH(
      dir > 0 ? nextX + size.x : nextX - 1,
      // Inset vertically by the skin so the ground underfoot is not mistaken
      // for a wall ahead.
      position.y + skin,
      1,
      size.y - 2 * skin,
    );
    final footProbe = Rect.fromLTWH(
      dir > 0 ? nextX + size.x : nextX - 1,
      position.y + size.y + 1,
      1,
      2,
    );

    final hitWall = solids.any(wallProbe.overlaps);
    final hasGround = solids.any(footProbe.overlaps);
    if (hitWall || !hasGround) {
      velocity.x = -velocity.x;
    } else {
      position.x = nextX;
    }

    // Vertical movement and landing.
    position.y += velocity.y * dt;
    for (final solid in solids) {
      if (!solid.overlaps(rect)) continue;
      if (velocity.y > 0) {
        position.y = solid.top - size.y;
        velocity.y = 0;
      } else if (velocity.y < 0) {
        position.y = solid.bottom;
        velocity.y = 0;
      }
    }

    // Remove once it falls out of the world.
    if (position.y > game.levelBounds.bottom + 200) {
      dead = true;
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final w = size.x;
    final h = squashed ? size.y * 0.35 : size.y;
    final body = Paint()..color = const Color(0xFF9B5B2A);
    final dark = Paint()..color = const Color(0xFF6B3D1A);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    final black = Paint()..color = const Color(0xFF1B1B1B);

    // Mushroom cap.
    final capRect = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        capRect,
        topLeft: Radius.circular(w * 0.5),
        topRight: Radius.circular(w * 0.5),
        bottomLeft: Radius.circular(w * 0.12),
        bottomRight: Radius.circular(w * 0.12),
      ),
      body,
    );

    if (!squashed) {
      // Feet.
      final footY = h - h * 0.16;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.06, footY, w * 0.34, h * 0.16),
          Radius.circular(h * 0.08),
        ),
        dark,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.6, footY, w * 0.34, h * 0.16),
          Radius.circular(h * 0.08),
        ),
        dark,
      );

      // Eyes.
      final eyeY = h * 0.3;
      canvas.drawOval(
        Rect.fromLTWH(w * 0.24, eyeY, w * 0.2, h * 0.26),
        white,
      );
      canvas.drawOval(
        Rect.fromLTWH(w * 0.56, eyeY, w * 0.2, h * 0.26),
        white,
      );
      // Pupils (shift with the facing direction for a bit of life).
      final look = velocity.x < 0 ? -w * 0.03 : w * 0.03;
      canvas.drawOval(
        Rect.fromLTWH(w * 0.29 + look, eyeY + h * 0.06, w * 0.09, h * 0.14),
        black,
      );
      canvas.drawOval(
        Rect.fromLTWH(w * 0.61 + look, eyeY + h * 0.06, w * 0.09, h * 0.14),
        black,
      );

      // Eyebrows (make it look a little meaner).
      canvas.drawLine(
        Offset(w * 0.22, eyeY - h * 0.04),
        Offset(w * 0.42, eyeY + h * 0.02),
        Paint()
          ..color = const Color(0xFF3E2410)
          ..strokeWidth = 2,
      );
      canvas.drawLine(
        Offset(w * 0.78, eyeY - h * 0.04),
        Offset(w * 0.58, eyeY + h * 0.02),
        Paint()
          ..color = const Color(0xFF3E2410)
          ..strokeWidth = 2,
      );
    }
  }
}
