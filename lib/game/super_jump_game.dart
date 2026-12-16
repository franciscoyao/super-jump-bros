import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/experimental.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'character.dart';
import 'cloud.dart';
import 'components/coin.dart';
import 'components/enemy.dart';
import 'components/player.dart';
import 'components/solid_block.dart';
import 'game_config.dart';
import 'input_state.dart';
import 'leaderboard.dart';
import 'level.dart';
import 'profile.dart';
import 'store.dart';

/// High level game state.
enum GameStatus { ready, playing, gameOver }

/// Main game class.
///
/// Uses a fixed virtual resolution plus a following camera so the
/// side-scrolling feel is identical on every device.
///
/// The world is generated endlessly by [LevelGenerator]: the character runs
/// forward by itself and both the run speed and the difficulty keep rising,
/// like Chrome's dino game or Subway Surfers.
class SuperJumpGame extends FlameGame with HasKeyboardHandlerComponents {
  SuperJumpGame({this.seed = 20240607, CloudProfiles? cloud})
    : cloud = cloud ?? CloudProfiles();

  /// World-generation seed. Changing it produces a different endless level.
  final int seed;

  /// Current input state (shared by keyboard and touch).
  final InputState input = InputState();

  final ValueNotifier<int> score = ValueNotifier<int>(0);
  final ValueNotifier<int> coinCount = ValueNotifier<int>(0);
  final ValueNotifier<int> lives = ValueNotifier<int>(3);
  final ValueNotifier<GameStatus> status = ValueNotifier<GameStatus>(
    GameStatus.ready,
  );

  /// Every solid block currently alive in the world.
  final List<SolidBlock> blocks = [];

  /// Cached collision rectangles (kept in sync with [blocks]).
  final List<Rect> solidRects = [];

  /// Coins and enemies, kept around for the per-frame checks and cleanup.
  final List<Coin> coins = [];
  final List<Enemy> enemies = [];

  late LevelGenerator level;
  late Player player;

  /// Whole-world bounds. The width is effectively endless; the height is the
  /// real world height and is used to detect falls.
  Rect levelBounds = Rect.zero;

  /// Current auto-run speed, in world pixels per second.
  double runSpeed = GameConfig.baseRunSpeed;

  /// Seconds elapsed in the current run (drives the speed ramp).
  double _elapsed = 0;

  /// Total distance travelled, used to award points for running.
  double _distance = 0;

  /// Points earned from coins / stomps / blocks (distance points add on top).
  int _eventScore = 0;

  /// Last place the player stood on solid ground, used to recover after a
  /// fall into a pit.
  final Vector2 _safeSpot = Vector2.zero();

  /// Invisible point the camera follows.
  final PositionComponent _cameraTarget = PositionComponent();

  /// Short invulnerability window after taking a hit.
  double _hitCooldown = 0;

  /// Every player saved on this device.
  final ValueNotifier<List<PlayerProfile>> profiles =
      ValueNotifier<List<PlayerProfile>>(const []);

  /// The player currently in use, or `null` before any has been created.
  final ValueNotifier<PlayerProfile?> profile = ValueNotifier<PlayerProfile?>(
    null,
  );

  /// Decoded picture used as the character sprite when the user created their
  /// character from an image. `null` for the built-in presets.
  ui.Image? characterImage;

  final ProfileStore _store = ProfileStore();

  /// A brand new player being created in the editor (not saved yet).
  PlayerProfile? _draft;

  /// Power-ups active for the current run.
  final Set<String> activePowerUps = <String>{};

  /// Whether the run's shield has already absorbed a hit.
  bool _shieldUsed = false;

  /// Shared online high-score board (Supabase).
  final Leaderboard leaderboard = Leaderboard();

  /// Cloud save for the player profiles (Supabase), keyed by sync code.
  final CloudProfiles cloud;

  /// Palette of the character the player is currently using.
  CharacterPreset get characterPreset =>
      presetById(profile.value?.characterId ?? kCharacterPresets.first.id);

  /// 0 at the start of a run, ramping to 1 at [GameConfig.maxRunSpeed].
  double get difficulty {
    const span = GameConfig.maxRunSpeed - GameConfig.baseRunSpeed;
    return ((runSpeed - GameConfig.baseRunSpeed) / span).clamp(0.0, 1.0);
  }

  @override
  Color backgroundColor() => const Color(0xFF6EC6FF);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (isLoaded) _fitViewport(size);
  }

  /// Keeps [GameConfig.viewHeight] world units on screen vertically while the
  /// visible width follows the device aspect ratio, so the level always fills
  /// the display (no letterboxing) on any screen shape.
  void _fitViewport(Vector2 canvasSize) {
    if (canvasSize.x <= 0 || canvasSize.y <= 0) return;
    camera.viewfinder.visibleGameSize = Vector2(
      GameConfig.viewHeight * (canvasSize.x / canvasSize.y),
      GameConfig.viewHeight,
    );
  }

  @override
  Future<void> onLoad() async {
    camera = CameraComponent(world: world);
    // Show a fixed vertical slice of the world and let the horizontal slice
    // grow with the screen, so the game fills the whole display instead of
    // being letterboxed by black bars on tall phone screens.
    _fitViewport(size);

    add(_KeyboardController(this));
    world.add(_cameraTarget);

    level = LevelGenerator(this, seed: seed);
    _buildLevel();

    camera.follow(_cameraTarget, snap: true);
    camera.setBounds(
      Rectangle.fromLTWH(0, 0, levelBounds.width, levelBounds.height),
      considerViewport: true,
    );

    // 'controls' is intentionally not added here: it is shown/hidden by
    // [_syncOverlays] so the on-screen buttons never cover the menu screens.
    await _loadProfiles();
    if (profile.value == null) {
      // First launch: ask the user to create a profile + character.
      overlays.add('profile');
    } else {
      overlays.addAll(['hud', 'menu']);
    }
    status.addListener(_syncOverlays);
    _syncOverlays();
  }

  /// Loads the saved players and makes one of them active.
  Future<void> _loadProfiles() async {
    ProfileState state;
    try {
      state = await _store.load();
    } catch (_) {
      // Local storage is unavailable (e.g. in a unit test): start fresh.
      state = const ProfileState();
    }
    profiles.value = state.profiles;
    await _setActive(state.active);
  }

  /// Makes [value] the current player and decodes their character picture.
  Future<void> _setActive(PlayerProfile? value) async {
    profile.value = value;
    await _decodeCharacterImage(value);
  }

  /// Writes every player back to local storage, then backs the current player
  /// up to the cloud (when they have a sync code).
  Future<void> _persist() async {
    try {
      await _store.save(profiles.value, profile.value?.id);
    } catch (_) {
      // Saving failed (no storage): keep the in-memory state anyway.
    }
    unawaited(_backupToCloud());
  }

  /// Best-effort upload of the current player to the cloud. Does nothing until
  /// a sync code has been created.
  Future<void> _backupToCloud() async {
    final current = profile.value;
    final code = current?.syncCode;
    if (current == null || code == null || code.isEmpty) return;
    if (!cloud.isConfigured) return;
    await cloud.push(current, code);
  }

  /// Swaps [updated] into the list and makes it the current player.
  void _replaceProfile(PlayerProfile updated) {
    profile.value = updated;
    profiles.value = [
      for (final player in profiles.value)
        if (player.id == updated.id) updated else player,
    ];
  }

  /// Turns the profile's stored picture into a drawable [ui.Image].
  Future<void> _decodeCharacterImage(PlayerProfile? value) async {
    characterImage?.dispose();
    characterImage = null;
    final data = value?.customImageBase64;
    if (data == null || data.isEmpty) return;
    try {
      final codec = await ui.instantiateImageCodec(base64Decode(data));
      final frame = await codec.getNextFrame();
      characterImage = frame.image;
    } catch (_) {
      characterImage = null;
    }
  }

  // ------------------------------------------------------------ player admin
  /// The player being edited: a new draft, or the current one.
  PlayerProfile? get editingProfile => _draft ?? profile.value;

  /// True while the editor is creating a player rather than editing one.
  bool get isCreatingProfile => _draft != null || profile.value == null;

  /// Opens the create/edit player screen. Pass [createNew] to add a player.
  void openProfileEditor({bool createNew = false}) {
    if (status.value == GameStatus.playing) return;
    _draft = createNew
        ? const PlayerProfile(
            id: '',
            name: '',
            characterId: kDefaultCharacterId,
          )
        : null;
    overlays.add('profile');
  }

  /// Persists the player being edited (new or existing) and returns to the
  /// main menu.
  Future<void> saveProfile({
    required String name,
    required String characterId,
    String? customImageBase64,
  }) async {
    final existing = _draft ?? profile.value;
    final PlayerProfile updated;
    if (isCreatingProfile || existing == null) {
      updated = PlayerProfile(
        id: newProfileId(),
        name: name,
        characterId: characterId,
        customImageBase64: customImageBase64,
      );
      profiles.value = [...profiles.value, updated];
    } else {
      updated = PlayerProfile(
        id: existing.id,
        name: name,
        characterId: characterId,
        customImageBase64: customImageBase64,
        coins: existing.coins,
        ownedCharacters: existing.ownedCharacters,
        inventory: existing.inventory,
        armedPowerUps: existing.armedPowerUps,
        bestScore: existing.bestScore,
      );
      _replaceProfile(updated);
    }

    _draft = null;
    await _setActive(updated);
    await _persist();
    overlays.remove('profile');
    overlays.addAll(['hud', 'menu']);
  }

  /// Makes another saved player current.
  Future<void> selectProfile(String id) async {
    final target = _profileById(id);
    if (target == null || target.id == profile.value?.id) return;
    await _setActive(target);
    await _persist();
  }

  /// Removes a player. Deletes the last one reopens the creator.
  Future<void> deleteProfile(String id) async {
    profiles.value = profiles.value
        .where((player) => player.id != id)
        .toList();
    if (profile.value?.id == id) {
      await _setActive(profiles.value.isEmpty ? null : profiles.value.first);
    }
    await _persist();
    if (profiles.value.isEmpty) {
      overlays.remove('players');
      overlays.add('profile');
    }
  }

  PlayerProfile? _profileById(String id) {
    for (final player in profiles.value) {
      if (player.id == id) return player;
    }
    return null;
  }

  // ------------------------------------------------------------------ store
  /// Buys a character with coins. Returns whether the purchase went through.
  Future<bool> buyCharacter(String characterId) async {
    final current = profile.value;
    if (current == null || current.owns(characterId)) return false;
    final price = presetById(characterId).price;
    if (current.coins < price) return false;
    _replaceProfile(
      current.copyWith(
        coins: current.coins - price,
        ownedCharacters: [...current.ownedCharacters, characterId],
      ),
    );
    await _persist();
    return true;
  }

  /// Wears an already-owned character.
  Future<void> selectCharacter(String characterId) async {
    final current = profile.value;
    if (current == null || !current.owns(characterId)) return;
    _replaceProfile(
      current.copyWith(
        characterId: characterId,
        ownedCharacters: current.ownedCharacters,
      ),
    );
    await _persist();
  }

  /// Buys one power-up with coins. Returns whether it went through.
  Future<bool> buyPowerUp(String id) async {
    final current = profile.value;
    final def = powerUpById(id);
    if (current == null || def == null || current.coins < def.price) return false;
    final inventory = Map<String, int>.from(current.inventory);
    inventory[id] = (inventory[id] ?? 0) + 1;
    _replaceProfile(
      current.copyWith(coins: current.coins - def.price, inventory: inventory),
    );
    await _persist();
    return true;
  }

  /// Arms (or disarms) an owned power-up for the next run.
  Future<void> toggleArmedPowerUp(String id) async {
    final current = profile.value;
    if (current == null || (current.inventory[id] ?? 0) <= 0) return;
    final armed = [...current.armedPowerUps];
    if (armed.contains(id)) {
      armed.remove(id);
    } else {
      armed.add(id);
    }
    _replaceProfile(current.copyWith(armedPowerUps: armed));
    await _persist();
  }

  /// Consumes the armed power-ups and applies them to the run about to start.
  void _prepareRun() {
    activePowerUps.clear();
    _shieldUsed = false;

    final current = profile.value;
    if (current != null && current.armedPowerUps.isNotEmpty) {
      activePowerUps.addAll(current.armedPowerUps);
      final inventory = Map<String, int>.from(current.inventory);
      for (final id in current.armedPowerUps) {
        final left = (inventory[id] ?? 0) - 1;
        if (left <= 0) {
          inventory.remove(id);
        } else {
          inventory[id] = left;
        }
      }
      _replaceProfile(
        current.copyWith(inventory: inventory, armedPowerUps: const []),
      );
      unawaited(_persist());
    }

    lives.value = 3 + (activePowerUps.contains(kExtraLifeId) ? 1 : 0);
  }

  /// Adds the coins picked up during the run to the wallet and records the
  /// best score.
  void _bankRun() {
    final current = profile.value;
    if (current == null) return;
    _replaceProfile(
      current.copyWith(
        coins: current.coins + coinCount.value,
        bestScore: math.max(current.bestScore, score.value),
      ),
    );
    unawaited(_persist());
  }

  // ------------------------------------------------------------------ cloud
  /// The current player's shareable sync code, creating one on first use.
  Future<String> ensureSyncCode() async {
    final current = profile.value;
    if (current == null) return '';
    final existing = current.syncCode;
    if (existing != null && existing.isNotEmpty) return existing;
    final code = newSyncCode();
    _replaceProfile(current.copyWith(syncCode: code));
    await _persist();
    return code;
  }

  /// Uploads the current player to the cloud. Returns whether it worked.
  Future<bool> pushProfileToCloud() async {
    final current = profile.value;
    final code = current?.syncCode;
    if (current == null || code == null || code.isEmpty) return false;
    return cloud.push(current, code);
  }

  /// Loads the player saved under [code] from the cloud and makes them active,
  /// so their coins and unlocks continue on this device. Replaces any local
  /// player already linked to the same code.
  Future<CloudLoadStatus> loadProfileFromCloud(String code) async {
    final clean = normaliseSyncCode(code);
    if (clean.isEmpty) return CloudLoadStatus.notFound;
    final (status, loaded) = await cloud.pull(clean);
    if (status != CloudLoadStatus.loaded || loaded == null) return status;

    final existing = _profileBySyncCode(clean);
    final PlayerProfile updated;
    if (existing == null) {
      profiles.value = [...profiles.value, loaded];
      updated = loaded;
    } else {
      // Reuse the local id so the list entry is replaced, not duplicated.
      updated = PlayerProfile(
        id: existing.id,
        name: loaded.name,
        characterId: loaded.characterId,
        customImageBase64: loaded.customImageBase64,
        coins: loaded.coins,
        ownedCharacters: loaded.ownedCharacters,
        inventory: loaded.inventory,
        armedPowerUps: loaded.armedPowerUps,
        bestScore: loaded.bestScore,
        syncCode: clean,
      );
      _replaceProfile(updated);
    }
    await _setActive(updated);
    await _persist();
    return CloudLoadStatus.loaded;
  }

  PlayerProfile? _profileBySyncCode(String code) {
    final clean = normaliseSyncCode(code);
    for (final player in profiles.value) {
      if (player.syncCode != null && normaliseSyncCode(player.syncCode!) == clean) {
        return player;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- screens
  /// Opens the shared online records board.
  void openRecords() {
    if (status.value == GameStatus.playing) return;
    overlays.add('records');
  }

  void closeRecords() => overlays.remove('records');

  /// Opens the store.
  void openStore() {
    if (status.value == GameStatus.playing) return;
    overlays.add('store');
  }

  void closeStore() => overlays.remove('store');

  /// Opens the players list.
  void openPlayers() {
    if (status.value == GameStatus.playing) return;
    overlays.add('players');
  }

  void closePlayers() => overlays.remove('players');

  /// Opens the cloud-sync screen.
  void openSync() {
    if (status.value == GameStatus.playing) return;
    overlays.add('sync');
  }

  void closeSync() => overlays.remove('sync');

  /// Opens the downloads screen: installers for every platform we ship.
  void openDownloads() {
    if (status.value == GameStatus.playing) return;
    overlays.add('download');
  }

  void closeDownloads() => overlays.remove('download');

  /// True while the pause menu is open and the run is frozen.
  bool get isPaused => _paused;
  bool _paused = false;

  /// Freezes the run and opens the pause menu.
  void pauseGame() {
    if (status.value != GameStatus.playing || _paused) return;
    _paused = true;
    input.reset();
    overlays.add('paused');
    pauseEngine();
  }

  /// Unfreezes the run and closes the pause menu.
  void resumeGame() {
    if (!_paused) return;
    _paused = false;
    overlays.remove('paused');
    resumeEngine();
  }

  /// Restarts the run from the pause menu.
  void restartFromPause() {
    _paused = false;
    overlays.remove('paused');
    resumeEngine();
    restart();
  }

  /// Leaves the run and returns to the main menu.
  void quitToMenu() {
    _paused = false;
    overlays.remove('paused');
    resumeEngine();
    backToMenu();
  }

  /// True while the main menu is the frontmost screen (used so the keyboard
  /// shortcut does not start a run from inside the store or another panel).
  bool get isMenuVisible =>
      overlays.isActive('menu') &&
      !overlays.isActive('store') &&
      !overlays.isActive('players') &&
      !overlays.isActive('records') &&
      !overlays.isActive('sync') &&
      !overlays.isActive('download') &&
      !overlays.isActive('profile');

  /// Sends the finished run to the shared board and returns the player's rank
  /// (or `null` when the score could not be published).
  Future<int?> submitScore() async {
    final entry = ScoreEntry(
      name: profile.value?.name ?? 'Player',
      score: score.value,
      coins: coinCount.value,
    );
    try {
      final board = await leaderboard.submit(entry);
      if (board == null) return null;
      return Leaderboard.rankOf(entry, board);
    } catch (_) {
      return null;
    }
  }

  /// The on-screen buttons are only shown while actually playing.
  void _syncOverlays() {
    if (status.value == GameStatus.playing) {
      overlays.add('controls');
    } else {
      overlays.remove('controls');
    }
  }

  // ------------------------------------------------------------- world setup
  /// Clears the world and generates the first slice of the endless level.
  void _buildLevel() {
    for (final child in world.children.toList()) {
      if (child == _cameraTarget) continue;
      child.removeFromParent();
    }
    blocks.clear();
    solidRects.clear();
    coins.clear();
    enemies.clear();

    levelBounds = Rect.fromLTWH(
      0,
      0,
      1e6,
      LevelGenerator.rows * GameConfig.tile,
    );

    level.reset();

    player = Player(position: level.playerStart.clone());
    world.add(player);

    level.ensureAhead(player.position.x);

    _elapsed = 0;
    _distance = 0;
    _eventScore = 0;
    runSpeed = GameConfig.baseRunSpeed;
    _safeSpot.setFrom(player.position);

    score.value = 0;
    coinCount.value = 0;
    lives.value = 3;
    _hitCooldown = 0;
  }

  /// Adds one solid block and keeps the collision cache in sync.
  void addBlockSpec(BlockSpec spec) {
    final block = SolidBlock(
      rect: spec.rect,
      type: spec.type,
      hasCoin: spec.hasCoin,
    );
    blocks.add(block);
    solidRects.add(spec.rect);
    world.add(block);
  }

  void addCoinAt(Vector2 center) {
    final coin = Coin(center: center.clone());
    coins.add(coin);
    world.add(coin);
  }

  void addEnemyAt(Vector2 position) {
    final enemy = Enemy(position: position.clone());
    enemies.add(enemy);
    world.add(enemy);
  }

  // ---------------------------------------------------------------- main loop
  @override
  void update(double dt) {
    super.update(dt);

    // Keep the invisible camera target centred on the player.
    _cameraTarget.position.setValues(
      player.position.x + player.size.x / 2,
      player.position.y + player.size.y / 2,
    );

    if (status.value != GameStatus.playing) return;

    // Speed (and therefore difficulty) ramps up the longer you survive.
    _elapsed += dt;
    runSpeed = math.min(
      GameConfig.maxRunSpeed,
      GameConfig.baseRunSpeed + _elapsed * GameConfig.runSpeedGainPerSecond,
    );

    if (_hitCooldown > 0) _hitCooldown -= dt;

    level.ensureAhead(player.position.x);
    level.cullBehind(player.position.x);

    if (player.onGround) _safeSpot.setFrom(player.position);

    _distance += runSpeed * dt;
    score.value = _eventScore + (_distance / 12).floor();

    if (activePowerUps.contains(kCoinMagnetId)) _attractCoins(dt);

    _checkCollisions();
  }

  /// Pulls nearby coins towards the player while the Coin Magnet is active.
  void _attractCoins(double dt) {
    final target = player.position + player.size / 2;
    for (final coin in coins) {
      if (coin.isRemoved) continue;
      final coinCenter = coin.position + coin.size / 2;
      final offset = target - coinCenter;
      final distance = offset.length;
      if (distance <= 1 || distance > 150) continue;
      coin.position.addScaled(offset.normalized(), 340 * dt);
    }
  }

  void _checkCollisions() {
    final playerRect = player.rect;

    // Coins.
    for (final coin in coins) {
      if (coin.isRemoved) continue;
      if (!coin.rect.overlaps(playerRect)) continue;
      coin.removeFromParent();
      coinCount.value++;
      _eventScore += 100;
    }

    // Enemies.
    for (final enemy in enemies) {
      if (enemy.dead || enemy.isRemoved || enemy.squashed) continue;
      if (!enemy.rect.overlaps(playerRect)) continue;

      // A stomp counts when the player is moving down and was above the
      // enemy's body last frame. The tolerance is generous (most of the
      // enemy's height) so a fast fall is never mistaken for a side hit.
      final stompTolerance = GameConfig.enemySize.y * 0.6;
      final stomping =
          player.velocity.y >= 0 &&
          player.prevBottom <= enemy.rect.top + stompTolerance;
      if (stomping) {
        enemy.squash();
        player.bounce();
        _eventScore += 200;
      } else {
        _loseLife();
      }
    }

    // Fell into a pit.
    if (player.position.y > levelBounds.bottom + 60) {
      _loseLife(fell: true);
    }
  }

  // ------------------------------------------------------------------ events
  void onPlayerJump() {
    // Reserved for a jump sound effect / particle burst.
  }

  void onHeadBump(SolidBlock block) {
    if (block.type == BlockType.question && !block.used) {
      block.used = true;
      block.bump();
      coinCount.value++;
      _eventScore += 100;
    } else if (block.type == BlockType.brick) {
      block.bump();
    }
  }

  void _loseLife({bool fell = false}) {
    if (_hitCooldown > 0) return;
    _hitCooldown = 1.2;

    // The Shield absorbs the first hit of the run (but not a pit fall).
    if (!fell && activePowerUps.contains(kShieldId) && !_shieldUsed) {
      _shieldUsed = true;
      return;
    }

    lives.value--;
    if (lives.value <= 0) {
      lives.value = 0;
      input.reset();
      _bankRun();
      status.value = GameStatus.gameOver;
      overlays.add('gameover');
      return;
    }
    if (fell) {
      _respawnAfterPit();
    }
  }

  /// Puts the player back on the first patch of ground ahead of the pit.
  void _respawnAfterPit() {
    final x = player.position.x;
    Rect? target;
    for (final block in blocks) {
      if (block.type != BlockType.ground) continue;
      if (block.rect.left < x - 1) continue;
      if (target == null || block.rect.left < target.left) {
        target = block.rect;
      }
    }
    if (target == null) {
      player.respawn(_safeSpot);
      return;
    }
    player.respawn(Vector2(target.left + 2, target.top - player.size.y - 1));
  }

  // -------------------------------------------------------- external control
  /// Starts a run from the main menu.
  void startGame() {
    _prepareRun();
    input.reset();
    overlays.remove('menu');
    overlays.remove('gameover');
    status.value = GameStatus.playing;
  }

  /// Restarts from scratch after a game over.
  void restart() {
    _buildLevel();
    _prepareRun();
    input.reset();
    overlays.remove('gameover');
    status.value = GameStatus.playing;
  }

  /// Returns to the main menu (from the game-over screen).
  void backToMenu() {
    _buildLevel();
    input.reset();
    overlays.remove('gameover');
    overlays.remove('records');
    overlays.add('menu');
    status.value = GameStatus.ready;
  }
}

/// Maps keyboard keys onto [InputState].
class _KeyboardController extends Component with KeyboardHandler {
  _KeyboardController(this.game);

  final SuperJumpGame game;

  @override
  bool onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    final input = game.input;
    // The character runs by itself, so the player only controls jumping.
    input.jump =
        keysPressed.contains(LogicalKeyboardKey.space) ||
        keysPressed.contains(LogicalKeyboardKey.arrowUp) ||
        keysPressed.contains(LogicalKeyboardKey.keyW);

    if (event is KeyDownEvent) {
      // Esc toggles the pause menu while a run is in progress.
      if (keysPressed.contains(LogicalKeyboardKey.escape)) {
        if (game.isPaused) {
          game.resumeGame();
        } else if (game.status.value == GameStatus.playing) {
          game.pauseGame();
        }
        return true;
      }
      final confirm =
          keysPressed.contains(LogicalKeyboardKey.enter) ||
          keysPressed.contains(LogicalKeyboardKey.space);
      if (game.status.value == GameStatus.ready && confirm) {
        // Only start from the menu itself, and only once a player exists.
        if (game.isMenuVisible && game.profile.value != null) {
          game.startGame();
        }
      } else if (game.status.value == GameStatus.gameOver && confirm) {
        game.restart();
      }
    }
    // Consume the event so the browser/OS does not also act on it
    // (e.g. space scrolling the page).
    return true;
  }
}
