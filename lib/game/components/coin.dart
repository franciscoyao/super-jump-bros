import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../game_config.dart';

/// A collectible coin. Drawn in code; the spin is faked by squashing the
/// ellipse width.
class Coin extends PositionComponent {
  Coin({required Vector2 center, double radius = GameConfig.coinRadius})
    : _radius = radius,
      super(
        position: center - Vector2.all(radius),
        size: Vector2.all(radius * 2),
      );

  final double _radius;
  double _time = 0;

  /// Collision rectangle.
  Rect get rect => Rect.fromLTWH(position.x, position.y, size.x, size.y);

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final center = Offset(_radius, _radius);
    // Oscillates 0..1 to fake the coin spinning.
    final spin = (math.sin(_time * 5) + 1) / 2;
    final width = _radius * (0.28 + 0.72 * spin);

    final outer = Paint()..color = const Color(0xFFF7C948);
    final inner = Paint()..color = const Color(0xFFFFE9A3);

    canvas.drawOval(
      Rect.fromCenter(center: center, width: width * 2, height: _radius * 2),
      outer,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: width * 1.15,
        height: _radius * 1.15,
      ),
      inner,
    );
  }
}
