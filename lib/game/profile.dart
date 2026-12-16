import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:shared_preferences/shared_preferences.dart';

import 'character.dart';

/// A player account stored on the device.
///
/// Besides the display name and the character, it keeps the player's coin
/// wallet, the characters they have unlocked in the store, their power-up
/// inventory and their best score. When the character is made from a picture
/// ([characterId] == [kCustomCharacterId]) the picture is kept as a base64
/// encoded image so it works on every platform (including web).
class PlayerProfile {
  const PlayerProfile({
    required this.id,
    required this.name,
    required this.characterId,
    this.customImageBase64,
    this.coins = 0,
    this.ownedCharacters = const [kDefaultCharacterId],
    this.inventory = const {},
    this.armedPowerUps = const [],
    this.bestScore = 0,
    this.syncCode,
  });

  final String id;
  final String name;
  final String characterId;
  final String? customImageBase64;

  /// Coins in the wallet, earned by playing and spent in the store.
  final int coins;

  /// Characters unlocked in the store (the free one is always included).
  final List<String> ownedCharacters;

  /// How many of each power-up the player owns, keyed by its id.
  final Map<String, int> inventory;

  /// Power-ups the player armed to be used on the next run.
  final List<String> armedPowerUps;

  /// Best score ever reached with this profile.
  final int bestScore;

  /// Shareable code that links this player to their cloud save, so their coins
  /// and unlocks follow them to any device. `null` until cloud sync is set up.
  final String? syncCode;

  /// Whether [characterId] has been unlocked.
  bool owns(String characterId) => ownedCharacters.contains(characterId);

  /// A copy with the given fields replaced. The picture is always preserved;
  /// use a fresh [PlayerProfile] to drop it.
  PlayerProfile copyWith({
    String? name,
    String? characterId,
    int? coins,
    List<String>? ownedCharacters,
    Map<String, int>? inventory,
    List<String>? armedPowerUps,
    int? bestScore,
    String? syncCode,
  }) => PlayerProfile(
    id: id,
    name: name ?? this.name,
    characterId: characterId ?? this.characterId,
    customImageBase64: customImageBase64,
    coins: coins ?? this.coins,
    ownedCharacters: ownedCharacters ?? this.ownedCharacters,
    inventory: inventory ?? this.inventory,
    armedPowerUps: armedPowerUps ?? this.armedPowerUps,
    bestScore: bestScore ?? this.bestScore,
    syncCode: syncCode ?? this.syncCode,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'character': characterId,
    'image': customImageBase64,
    'coins': coins,
    'owned': ownedCharacters,
    'inventory': inventory,
    'armed': armedPowerUps,
    'best': bestScore,
    'sync': syncCode,
  };

  factory PlayerProfile.fromJson(Map<String, dynamic> json) => PlayerProfile(
    id: (json['id'] as String?) ?? newProfileId(),
    name: (json['name'] as String?) ?? 'Player',
    characterId: (json['character'] as String?) ?? kDefaultCharacterId,
    customImageBase64: json['image'] as String?,
    coins: (json['coins'] as num?)?.toInt() ?? 0,
    ownedCharacters: _stringList(json['owned'], fallback: const [
      kDefaultCharacterId,
    ]),
    inventory: _intMap(json['inventory']),
    armedPowerUps: _stringList(json['armed']),
    bestScore: (json['best'] as num?)?.toInt() ?? 0,
    syncCode: json['sync'] as String?,
  );
}

/// Character everybody owns from the start.
const String kDefaultCharacterId = 'red';

/// A fresh, unique profile id.
String newProfileId() {
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final salt = math.Random().nextInt(1 << 31);
  return '$stamp-$salt';
}

List<String> _stringList(Object? value, {List<String> fallback = const []}) {
  if (value is List) return value.whereType<String>().toList();
  return fallback;
}

Map<String, int> _intMap(Object? value) {
  if (value is Map) {
    return {
      for (final entry in value.entries)
        if (entry.value is num) '${entry.key}': (entry.value as num).toInt(),
    };
  }
  return {};
}

/// The whole set of locally stored players.
class ProfileState {
  const ProfileState({this.profiles = const [], this.activeId});

  final List<PlayerProfile> profiles;
  final String? activeId;

  PlayerProfile? get active {
    for (final profile in profiles) {
      if (profile.id == activeId) return profile;
    }
    return profiles.isEmpty ? null : profiles.first;
  }
}

/// Reads and writes every [PlayerProfile] using the platform's local storage.
class ProfileStore {
  static const String _kList = 'profiles.list';
  static const String _kActive = 'profiles.active';

  // Keys of the older single-profile format, still read once so an existing
  // player is carried over instead of being lost.
  static const String _kLegacyName = 'profile.name';
  static const String _kLegacyCharacter = 'profile.character';
  static const String _kLegacyImage = 'profile.image';

  /// Loads every saved player, migrating the old single-profile format.
  Future<ProfileState> load() async {
    final prefs = await SharedPreferences.getInstance();

    final raw = prefs.getString(_kList);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List;
        final profiles = decoded
            .whereType<Map<String, dynamic>>()
            .map(PlayerProfile.fromJson)
            .toList();
        if (profiles.isNotEmpty) {
          return ProfileState(
            profiles: profiles,
            activeId: prefs.getString(_kActive),
          );
        }
      } catch (_) {
        // Corrupt data: fall through and start fresh.
      }
    }

    final legacyName = prefs.getString(_kLegacyName);
    if (legacyName != null && legacyName.isNotEmpty) {
      final profile = PlayerProfile(
        id: newProfileId(),
        name: legacyName,
        characterId: prefs.getString(_kLegacyCharacter) ?? kDefaultCharacterId,
        customImageBase64: prefs.getString(_kLegacyImage),
      );
      return ProfileState(profiles: [profile], activeId: profile.id);
    }

    return const ProfileState();
  }

  /// Persists every player and which one is currently active.
  Future<void> save(List<PlayerProfile> profiles, String? activeId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kList,
      jsonEncode(profiles.map((profile) => profile.toJson()).toList()),
    );
    if (activeId == null) {
      await prefs.remove(_kActive);
    } else {
      await prefs.setString(_kActive, activeId);
    }
    await prefs.remove(_kLegacyName);
    await prefs.remove(_kLegacyCharacter);
    await prefs.remove(_kLegacyImage);
  }
}

/// Encodes raw image bytes as a base64 string (used to persist pictures).
String encodeImageBytes(Uint8List bytes) => base64Encode(bytes);

/// Decodes a base64 string back into image bytes (used to show the picture).
Uint8List decodeImageBytes(String base64) => base64Decode(base64);

/// Turns an imported picture into a 2D character sprite.
///
/// The picture's background is removed (a flood fill grows inward from the
/// border, treating colours close to the average border colour as background),
/// the result is cropped to whatever is left and then downscaled so it stays
/// small enough to store on every platform (desktop pickers do not resize, and
/// web storage is limited).
///
/// The returned PNG has a transparent background, so the subject in the photo
/// really becomes the character instead of a rectangle pasted into the game.
/// Falls back to a plain downscaled copy of the original when the picture
/// cannot be processed (or when it has a busy background and nothing could be
/// removed).
Future<Uint8List> buildCharacterSpriteBytes(
  Uint8List source, {
  int maxSide = 256,
  int tolerance = 40,
}) async {
  ui.Image? work;
  try {
    // Work on a bounded copy so the per-pixel passes stay fast even for large
    // camera photos.
    work = await _decodeScaled(source, maxSide * 2);
    if (work == null) return source;
    final w = work.width;
    final h = work.height;
    final raw = await work.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (raw == null) return source;
    final pixels = raw.buffer.asUint8List();

    final removed = _removeBackground(
      pixels,
      w,
      h,
      _averageBorderColor(pixels, w, h),
      tolerance,
    );
    final subject = _subjectBounds(pixels, w, h);

    Future<Uint8List> encode(ui.Image image) async {
      final bytes = await _encodeScaled(image, maxSide);
      return bytes.isEmpty ? source : bytes;
    }

    // Nothing was removed (busy background) or nothing is left: keep the whole
    // downscaled picture so the player still gets their character.
    if (subject == null || removed < w * h * 0.02) {
      return await encode(work);
    }

    final cropped = await _imageFromRgba(pixels, w, subject);
    if (cropped == null) return await encode(work);
    final result = await encode(cropped);
    cropped.dispose();
    return result;
  } catch (_) {
    return source;
  } finally {
    work?.dispose();
  }
}

/// Decodes [bytes], shrinking the longest side to at most [maxSide].
Future<ui.Image?> _decodeScaled(Uint8List bytes, int maxSide) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final longest = math.max(image.width, image.height).toDouble();
  if (longest <= maxSide) return image;

  final scale = maxSide / longest;
  final w = math.max(1, (image.width * scale).round());
  final h = math.max(1, (image.height * scale).round());
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    image,
    ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final scaled = await picture.toImage(w, h);
  image.dispose();
  picture.dispose();
  return scaled;
}

/// Encodes [image] to PNG, shrinking the longest side to at most [maxSide].
Future<Uint8List> _encodeScaled(ui.Image image, int maxSide) async {
  final longest = math.max(image.width, image.height).toDouble();
  final scale = math.min(1.0, maxSide / longest);
  final w = math.max(1, (image.width * scale).round());
  final h = math.max(1, (image.height * scale).round());

  final sameSize = w == image.width && h == image.height;
  if (sameSize) {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List() ?? Uint8List(0);
  }

  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    image,
    ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final resized = await picture.toImage(w, h);
  final png = await resized.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  resized.dispose();
  return png?.buffer.asUint8List() ?? Uint8List(0);
}

/// Average colour of the four image borders, used as the background reference.
List<int> _averageBorderColor(Uint8List pixels, int w, int h) {
  var r = 0, g = 0, b = 0, n = 0;
  void sample(int x, int y) {
    final i = (y * w + x) * 4;
    r += pixels[i];
    g += pixels[i + 1];
    b += pixels[i + 2];
    n++;
  }

  for (var x = 0; x < w; x++) {
    sample(x, 0);
    sample(x, h - 1);
  }
  for (var y = 0; y < h; y++) {
    sample(0, y);
    sample(w - 1, y);
  }
  return [r ~/ n, g ~/ n, b ~/ n];
}

/// Clears the alpha of every pixel connected to the border whose colour is
/// within [tolerance] of [backdrop]. Returns how many pixels were removed.
int _removeBackground(
  Uint8List pixels,
  int w,
  int h,
  List<int> backdrop,
  int tolerance,
) {
  final threshold = tolerance * tolerance * 3;
  final seen = Uint8List(w * h);
  final stack = <int>[];

  void seed(int index) {
    if (seen[index] != 0) return;
    seen[index] = 1;
    stack.add(index);
  }

  for (var x = 0; x < w; x++) {
    seed(x);
    seed((h - 1) * w + x);
  }
  for (var y = 0; y < h; y++) {
    seed(y * w);
    seed(y * w + w - 1);
  }

  bool isBackdrop(int index) {
    final o = index * 4;
    final dr = pixels[o] - backdrop[0];
    final dg = pixels[o + 1] - backdrop[1];
    final db = pixels[o + 2] - backdrop[2];
    return dr * dr + dg * dg + db * db <= threshold;
  }

  var removed = 0;
  while (stack.isNotEmpty) {
    final index = stack.removeLast();
    if (!isBackdrop(index)) continue;
    pixels[index * 4 + 3] = 0;
    removed++;
    final x = index % w;
    final y = index ~/ w;
    if (x > 0) seed(index - 1);
    if (x < w - 1) seed(index + 1);
    if (y > 0) seed(index - w);
    if (y < h - 1) seed(index + w);
  }
  return removed;
}

/// Bounding box of the still-opaque pixels, or `null` when everything is
/// transparent.
ui.Rect? _subjectBounds(Uint8List pixels, int w, int h) {
  var minX = w, minY = h, maxX = -1, maxY = -1;
  for (var y = 0; y < h; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      if (pixels[(row + x) * 4 + 3] == 0) continue;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
  if (maxX < 0) return null;
  return ui.Rect.fromLTWH(
    minX.toDouble(),
    minY.toDouble(),
    (maxX - minX + 1).toDouble(),
    (maxY - minY + 1).toDouble(),
  );
}

/// Builds an image out of the [rect] part of a raw RGBA [pixels] buffer.
Future<ui.Image?> _imageFromRgba(Uint8List pixels, int srcWidth, ui.Rect rect) {
  final left = rect.left.round();
  final top = rect.top.round();
  final cw = rect.width.round();
  final ch = rect.height.round();
  final out = Uint8List(cw * ch * 4);
  for (var y = 0; y < ch; y++) {
    final src = ((top + y) * srcWidth + left) * 4;
    out.setRange(y * cw * 4, y * cw * 4 + cw * 4, pixels, src);
  }
  return () async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(out);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: cw,
      height: ch,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    return frame.image;
  }();
}
