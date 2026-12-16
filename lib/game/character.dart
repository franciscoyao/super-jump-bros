import 'dart:math' as math;
import 'dart:ui';

/// A built-in character, defined purely by a palette.
///
/// The character sprite is drawn in code (no image assets required), which is
/// why a preset is just a small set of colors. Users can also create their own
/// character from a picture — see [kCustomCharacterId].
class CharacterPreset {
  const CharacterPreset({
    required this.id,
    required this.label,
    required this.cap,
    required this.shirt,
    required this.overalls,
    this.skin = const Color(0xFFFFC59A),
    this.price = 0,
  });

  final String id;
  final String label;
  final Color cap;
  final Color shirt;
  final Color overalls;
  final Color skin;

  /// Coins needed to unlock this character in the store (0 = free).
  final int price;
}

/// Id used when the character is created from a user-supplied picture.
const String kCustomCharacterId = 'custom';

/// The built-in characters shown in the character creator.
const List<CharacterPreset> kCharacterPresets = [
  CharacterPreset(
    id: 'red',
    label: 'Red',
    cap: Color(0xFFE53935),
    shirt: Color(0xFFD32F2F),
    overalls: Color(0xFF1565C0),
  ),
  CharacterPreset(
    id: 'green',
    label: 'Green',
    cap: Color(0xFF2E7D32),
    shirt: Color(0xFF388E3C),
    overalls: Color(0xFF5D4037),
    price: 120,
  ),
  CharacterPreset(
    id: 'blue',
    label: 'Blue',
    cap: Color(0xFF1565C0),
    shirt: Color(0xFF1976D2),
    overalls: Color(0xFF283593),
    price: 250,
  ),
  CharacterPreset(
    id: 'purple',
    label: 'Purple',
    cap: Color(0xFF6A1B9A),
    shirt: Color(0xFF8E24AA),
    overalls: Color(0xFF4A148C),
    price: 400,
  ),
  CharacterPreset(
    id: 'ninja',
    label: 'Ninja',
    cap: Color(0xFF263238),
    shirt: Color(0xFF37474F),
    overalls: Color(0xFF1B1B1B),
    skin: Color(0xFFD7A97C),
    price: 700,
  ),
  CharacterPreset(
    id: 'sun',
    label: 'Sun',
    cap: Color(0xFFF9A825),
    shirt: Color(0xFFFBC02D),
    overalls: Color(0xFFE65100),
    price: 1100,
  ),
];

/// Looks a preset up by id, falling back to the first one.
CharacterPreset presetById(String id) => kCharacterPresets.firstWhere(
  (preset) => preset.id == id,
  orElse: () => kCharacterPresets.first,
);

/// Draws the character into [canvas] using the given palette.
///
/// Shared by the in-game player and the character-creator previews so the two
/// always look identical.
void paintCharacter(
  Canvas canvas,
  Size size, {
  required Color cap,
  required Color shirt,
  required Color overalls,
  Color skin = const Color(0xFFFFC59A),
  bool facingRight = true,
  double animTime = 0,
  bool running = false,
}) {
  final w = size.width;
  final h = size.height;

  const shoe = Color(0xFF4E342E);
  const dark = Color(0xFF3E2723);

  canvas.save();
  if (!facingRight) {
    canvas.translate(w, 0);
    canvas.scale(-1, 1);
  }

  final swing = running ? (math.sin(animTime * 16) + 1) / 2 : 0.0;

  final headH = h * 0.40;
  final bodyTop = headH;
  final bodyH = h * 0.34;
  final legTop = headH + bodyH;
  final legH = h - legTop;

  // Legs / shoes.
  final frontShift = running ? swing * w * 0.16 : 0.0;
  final backShift = running ? (1 - swing) * w * 0.16 : 0.0;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.02 + backShift, legTop, w * 0.42, legH),
      const Radius.circular(3),
    ),
    Paint()..color = shoe,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.5 - frontShift, legTop, w * 0.42, legH),
      const Radius.circular(3),
    ),
    Paint()..color = shoe,
  );

  // Body (shirt).
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.1, bodyTop, w * 0.8, bodyH + 4),
      const Radius.circular(3),
    ),
    Paint()..color = shirt,
  );

  // Overalls.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.18, bodyTop + bodyH * 0.42, w * 0.64, bodyH * 0.6),
      const Radius.circular(3),
    ),
    Paint()..color = overalls,
  );
  // The two straps.
  canvas.drawRect(
    Rect.fromLTWH(w * 0.28, bodyTop, w * 0.12, bodyH * 0.5),
    Paint()..color = overalls,
  );
  canvas.drawRect(
    Rect.fromLTWH(w * 0.6, bodyTop, w * 0.12, bodyH * 0.5),
    Paint()..color = overalls,
  );

  // Arm.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.78, bodyTop + bodyH * 0.15, w * 0.2, bodyH * 0.7),
      const Radius.circular(3),
    ),
    Paint()..color = skin,
  );

  // Head.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, 0, w * 0.76, headH),
      Radius.circular(headH * 0.35),
    ),
    Paint()..color = skin,
  );

  // Cap.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.06, -1, w * 0.88, headH * 0.5),
      Radius.circular(headH * 0.25),
    ),
    Paint()..color = cap,
  );
  // Cap brim.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.32, headH * 0.4, w * 0.68, headH * 0.16),
      const Radius.circular(2),
    ),
    Paint()..color = cap,
  );

  // Eye.
  canvas.drawRect(
    Rect.fromLTWH(w * 0.58, headH * 0.5, w * 0.09, headH * 0.22),
    Paint()..color = dark,
  );
  // Moustache.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.36, headH * 0.76, w * 0.5, headH * 0.18),
      const Radius.circular(2),
    ),
    Paint()..color = dark,
  );

  canvas.restore();
}
