import 'package:flame/components.dart';

/// Global game constants.
///
/// Every physical quantity is measured in "world pixels / second". The game
/// uses a fixed virtual resolution and Flame scales it to any screen
/// (phone / tablet / desktop / web), so the feel is identical on every device.
class GameConfig {
  const GameConfig._();

  /// Size of a single tile (world pixels).
  static const double tile = 32;

  /// Fixed virtual resolution (16:9).
  static const double viewWidth = 640;
  static const double viewHeight = 360;

  // ---------------- Physics ----------------
  /// Gravity acceleration.
  static const double gravity = 2100;

  /// Gravity multiplier while rising with the jump key held
  /// (lets a held jump go higher).
  static const double jumpGravityScale = 0.55;

  /// Maximum fall speed.
  static const double maxFallSpeed = 900;

  /// Auto-run speed when a run begins. The character never stops; like
  /// Chrome's dino or Subway Surfers, the only action is jumping.
  static const double baseRunSpeed = 220;

  /// Run speed once the difficulty has fully ramped up.
  static const double maxRunSpeed = 560;

  /// How much the run speed grows every second (world pixels / second²).
  static const double runSpeedGainPerSecond = 5.5;

  /// Thickness of the collision "skin".
  ///
  /// [Vector2] stores values as float32, so when two boxes rest exactly
  /// against each other a rounding error of about 1e-5 appears (for example,
  /// standing on the ground actually "sinks" ~1e-5 into it). Each axis pass
  /// insets the box by this much along the other axis to ignore such
  /// phantom overlaps.
  static const double collisionSkin = 0.05;

  /// Initial jump velocity (negative is up).
  static const double jumpSpeed = 700;

  /// Bounce velocity after stomping an enemy.
  static const double stompBounce = 430;

  /// Grace period after leaving the ground during which a jump is still
  /// allowed (coyote time).
  static const double coyoteTime = 0.09;

  /// Buffer time for pressing jump slightly before landing.
  static const double jumpBuffer = 0.12;

  // ---------------- Sizes ----------------
  static final Vector2 playerSize = Vector2(tile * 0.72, tile * 0.95);
  static final Vector2 enemySize = Vector2(tile * 0.8, tile * 0.82);
  static const double coinRadius = tile * 0.3;
}
