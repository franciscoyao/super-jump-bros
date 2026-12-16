import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../level.dart';

/// Solid tile: ground / brick / question block.
///
/// Everything is drawn in code; no image assets are required.
class SolidBlock extends PositionComponent {
  SolidBlock({required Rect rect, required this.type, this.hasCoin = false})
    : super(
        position: Vector2(rect.left, rect.top),
        size: Vector2(rect.width, rect.height),
      );

  final BlockType type;
  final bool hasCoin;

  /// Whether this question block has already been bumped.
  bool used = false;

  double _bumpTimer = 0;

  /// Collision rectangle (the bump animation does not affect it).
  Rect get rect => Rect.fromLTWH(position.x, position.y, size.x, size.y);

  /// Starts the bump animation when the player hits it from below.
  void bump() => _bumpTimer = 0.18;

  @override
  void update(double dt) {
    super.update(dt);
    if (_bumpTimer > 0) {
      _bumpTimer = (_bumpTimer - dt).clamp(0.0, 0.18);
    }
  }

  @override
  void render(Canvas canvas) {
    // Visual offset during a bump (a parabola peaking at about -7px).
    final p = _bumpTimer / 0.18;
    final dy = -7 * (p * (1 - p)) * 4;

    canvas.save();
    canvas.translate(0, dy);
    switch (type) {
      case BlockType.ground:
        _renderGround(canvas);
      case BlockType.brick:
        _renderBrick(canvas);
      case BlockType.question:
        _renderQuestion(canvas);
    }
    canvas.restore();
  }

  void _renderGround(Canvas canvas) {
    final full = Rect.fromLTWH(0, 0, size.x, size.y);
    canvas.drawRect(full, Paint()..color = const Color(0xFF9C5B2E));
    // Grass highlight on top.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.x, size.y * 0.18),
      Paint()..color = const Color(0xFF7BC043),
    );
    // Mortar lines.
    final line = Paint()
      ..color = const Color(0x33000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(full.deflate(0.75), line);
    canvas.drawLine(
      Offset(0, size.y * 0.55),
      Offset(size.x, size.y * 0.55),
      line,
    );
    canvas.drawLine(
      Offset(size.x * 0.5, size.y * 0.55),
      Offset(size.x * 0.5, size.y),
      line,
    );
  }

  void _renderBrick(Canvas canvas) {
    final full = Rect.fromLTWH(0, 0, size.x, size.y);
    canvas.drawRect(full, Paint()..color = const Color(0xFFC1663B));
    final mortar = Paint()
      ..color = const Color(0x55FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(full.deflate(1), mortar);
    // Staggered mortar lines.
    canvas.drawLine(
      Offset(0, size.y * 0.5),
      Offset(size.x, size.y * 0.5),
      mortar,
    );
    canvas.drawLine(
      Offset(size.x * 0.5, 0),
      Offset(size.x * 0.5, size.y * 0.5),
      mortar,
    );
    canvas.drawLine(
      Offset(size.x * 0.25, size.y * 0.5),
      Offset(size.x * 0.25, size.y),
      mortar,
    );
    canvas.drawLine(
      Offset(size.x * 0.75, size.y * 0.5),
      Offset(size.x * 0.75, size.y),
      mortar,
    );
  }

  void _renderQuestion(Canvas canvas) {
    final full = Rect.fromLTWH(0, 0, size.x, size.y);
    if (used) {
      canvas.drawRect(full, Paint()..color = const Color(0xFF9E7B3B));
      canvas.drawRect(
        full.deflate(2),
        Paint()..color = const Color(0xFF7A5E2C),
      );
      return;
    }

    canvas.drawRect(full, Paint()..color = const Color(0xFFF2B705));
    canvas.drawRect(
      full.deflate(2),
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // The blinking question mark.
    final text = TextPainter(
      text: TextSpan(
        text: '?',
        style: TextStyle(
          color: const Color(0xFF7A5E2C),
          fontSize: size.y * 0.62,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(
      canvas,
      Offset((size.x - text.width) / 2, (size.y - text.height) / 2),
    );
  }
}
