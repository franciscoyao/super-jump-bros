import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'character.dart';
import 'cloud.dart';
import 'leaderboard.dart';
import 'profile.dart';
import 'store.dart';
import 'super_jump_game.dart';

/// Top status bar: score / coins / lives.
class HudOverlay extends StatelessWidget {
  const HudOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    // Must fill the whole Stack, otherwise it is aligned to the top-left
    // (a Stack gives loose constraints to non-positioned children).
    return Positioned.fill(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Chip(
                icon: Icons.star_rounded,
                color: const Color(0xFFFFD54F),
                child: ValueListenableBuilder<int>(
                  valueListenable: game.score,
                  builder: (_, value, _) => Text(
                    value.toString().padLeft(6, '0'),
                    style: _chipTextStyle,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _Chip(
                icon: Icons.monetization_on_rounded,
                color: const Color(0xFFF7C948),
                child: ValueListenableBuilder<int>(
                  valueListenable: game.coinCount,
                  builder: (_, value, _) => Text('x$value', style: _chipTextStyle),
                ),
              ),
              const Spacer(),
              _Chip(
                icon: Icons.favorite_rounded,
                color: const Color(0xFFE53935),
                child: ValueListenableBuilder<int>(
                  valueListenable: game.lives,
                  builder: (_, value, _) => Text('x$value', style: _chipTextStyle),
                ),
              ),
              // Room for the pause button, which [TouchControls] draws in the
              // top-right corner on top of this bar.
              const SizedBox(width: 52),
            ],
          ),
        ),
      ),
    );
  }

  static const TextStyle _chipTextStyle = TextStyle(
    color: Colors.white,
    fontSize: 16,
    fontWeight: FontWeight.w800,
    letterSpacing: 1,
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.color, required this.child});

  final IconData icon;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 6),
          child,
        ],
      ),
    );
  }
}

/// On-screen controls for touch devices.
///
/// The character runs by itself, so jumping is the only action. To keep it
/// comfortable on a phone the whole screen is a jump surface: tapping (or
/// holding) anywhere makes the character jump, and holding makes the jump go
/// higher. A large translucent pad shows where to tap and a pause button sits
/// in the top-right corner.
class TouchControls extends StatefulWidget {
  const TouchControls({super.key, required this.game});

  final SuperJumpGame game;

  @override
  State<TouchControls> createState() => _TouchControlsState();
}

class _TouchControlsState extends State<TouchControls> {
  /// Fingers currently on the screen. Jumping stays active while at least one
  /// finger is down, so landing a second tap never cancels the first.
  int _pointers = 0;
  bool _pressed = false;
  bool _showHint = true;

  void _onDown(PointerDownEvent _) {
    _pointers++;
    if (_pressed) return;
    HapticFeedback.lightImpact();
    setState(() {
      _pressed = true;
      _showHint = false;
    });
    widget.game.input.jump = true;
  }

  void _onUp(PointerEvent _) {
    _pointers = (_pointers - 1).clamp(0, 16);
    if (_pointers > 0) return;
    if (mounted) setState(() => _pressed = false);
    widget.game.input.jump = false;
  }

  @override
  Widget build(BuildContext context) {
    // Scale the pad with the screen so it stays thumb-sized on a phone and
    // never eats too much of the view on a tablet.
    final padSize = (MediaQuery.sizeOf(context).shortestSide * 0.34).clamp(
      92.0,
      150.0,
    );

    return Stack(
      children: [
        // The whole screen is the jump button.
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
          ),
        ),
        Positioned.fill(
          child: SafeArea(
            child: Stack(
              children: [
                Positioned(
                  right: 24,
                  bottom: 24,
                  child: IgnorePointer(
                    child: _JumpPad(size: padSize, pressed: _pressed),
                  ),
                ),
                // Fades out the first time the player jumps.
                if (_showHint)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 24 + padSize + 20,
                    child: const IgnorePointer(child: _TapHint()),
                  ),
                Positioned(
                  top: 10,
                  right: 16,
                  child: _PauseButton(onTap: widget.game.pauseGame),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The big round button that shows where to tap to jump.
class _JumpPad extends StatelessWidget {
  const _JumpPad({required this.size, required this.pressed});

  final double size;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: pressed ? 0.94 : 1,
      duration: const Duration(milliseconds: 80),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFFF7043).withValues(
            alpha: pressed ? 0.85 : 0.4,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.75),
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.keyboard_double_arrow_up_rounded,
              color: Colors.white,
              size: size * 0.34,
            ),
            Text(
              'JUMP',
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.17,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One-line hint shown until the player jumps for the first time.
class _TapHint extends StatelessWidget {
  const _TapHint();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'TAP ANYWHERE TO JUMP · HOLD TO GO HIGHER',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: Colors.white70,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        shadows: [Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1))],
      ),
    );
  }
}

/// Small round button that freezes the run and opens the pause menu.
class _PauseButton extends StatelessWidget {
  const _PauseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Pause',
      child: Material(
        color: Colors.black.withValues(alpha: 0.35),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.all(9),
            child: Icon(Icons.pause_rounded, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}

/// Shown while the run is frozen, so the player can resume, restart or leave.
class PauseOverlay extends StatelessWidget {
  const PauseOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    return _FullscreenPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'PAUSED',
            style: TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
            ),
          ),
          const SizedBox(height: 20),
          _BigButton(label: 'RESUME', onTap: game.resumeGame),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: game.restartFromPause,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Restart'),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
              ),
              TextButton.icon(
                onPressed: game.quitToMenu,
                icon: const Icon(Icons.home_rounded, size: 18),
                label: const Text('Menu'),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Main menu: the hub for playing, the store, records and players.
///
/// Landscape phones are short and wide, so on those the menu splits into two
/// columns — the hero (title, player, PLAY) on the left and the secondary
/// buttons on the right — which keeps PLAY on screen without any scrolling.
class MainMenuOverlay extends StatelessWidget {
  const MainMenuOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width >= size.height;

    return _FullscreenPanel(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: landscape
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: _MenuHero(game: game)),
                  const SizedBox(width: 28),
                  Flexible(child: _MenuActions(game: game)),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MenuHero(game: game),
                  const SizedBox(height: 22),
                  _MenuActions(game: game),
                ],
              ),
      ),
    );
  }
}

/// The left (or top) half of the menu: branding, the active player and PLAY.
class _MenuHero extends StatelessWidget {
  const _MenuHero({required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'SUPER JUMP BROS',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
            height: 1.05,
            shadows: [
              Shadow(color: Color(0xFFE53935), offset: Offset(3, 3)),
              Shadow(color: Colors.black45, offset: Offset(5, 5)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<PlayerProfile?>(
          valueListenable: game.profile,
          builder: (_, profile, _) {
            if (profile == null) return const SizedBox.shrink();
            return Column(
              children: [
                _CharacterAvatar(
                  preset: presetById(profile.characterId),
                  customBase64: profile.customImageBase64,
                  size: 44,
                ),
                const SizedBox(height: 6),
                Text(
                  'Playing as ${profile.name}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                _CoinBalance(
                  coins: profile.coins,
                  bestScore: profile.bestScore,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _BigButton(label: 'PLAY', onTap: game.startGame),
      ],
    );
  }
}

/// The right (or bottom) half of the menu: the secondary screens.
class _MenuActions extends StatelessWidget {
  const _MenuActions({required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            _MenuButton(
              icon: Icons.storefront_rounded,
              label: 'Store',
              onTap: game.openStore,
            ),
            _MenuButton(
              icon: Icons.emoji_events_rounded,
              label: 'Records',
              onTap: game.openRecords,
            ),
            _MenuButton(
              icon: Icons.group_rounded,
              label: 'Players',
              onTap: game.openPlayers,
            ),
            _MenuButton(
              icon: Icons.cloud_upload_rounded,
              label: 'Cloud',
              onTap: game.openSync,
            ),
            _MenuButton(
              icon: Icons.download_rounded,
              label: 'Download',
              onTap: game.openDownloads,
            ),
            _MenuButton(
              icon: Icons.face_retouching_natural,
              label: 'Character',
              onTap: () => game.openProfileEditor(),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _LoadoutStrip(game: game),
        const SizedBox(height: 10),
        const _HintText(),
      ],
    );
  }
}

/// Coin wallet + best score, shown on the menu and in the store.
class _CoinBalance extends StatelessWidget {
  const _CoinBalance({required this.coins, required this.bestScore});

  final int coins;
  final int bestScore;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Pill(
          icon: Icons.monetization_on_rounded,
          color: const Color(0xFFF7C948),
          text: '$coins',
        ),
        const SizedBox(width: 8),
        _Pill(
          icon: Icons.military_tech_rounded,
          color: const Color(0xFF90CAF9),
          text: 'Best $bestScore',
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// A compact secondary menu button: icon above a label, like a phone app tile.
///
/// The fixed width keeps the tiles lined up in a neat grid so the whole menu
/// stays short enough to fit a landscape phone screen.
class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 116,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lets the player arm the power-ups they own for the next run.
class _LoadoutStrip extends StatelessWidget {
  const _LoadoutStrip({required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PlayerProfile?>(
      valueListenable: game.profile,
      builder: (_, profile, _) {
        if (profile == null) return const SizedBox.shrink();
        final owned = [
          for (final def in kPowerUps)
            if ((profile.inventory[def.id] ?? 0) > 0) def,
        ];
        if (owned.isEmpty) {
          return const Text(
            'Buy power-ups in the Store.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white38, fontSize: 12),
          );
        }
        return Column(
          children: [
            const Text(
              'POWER-UPS FOR THE NEXT RUN',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final def in owned)
                  _PowerUpChip(
                    def: def,
                    count: profile.inventory[def.id] ?? 0,
                    armed: profile.armedPowerUps.contains(def.id),
                    onTap: () => game.toggleArmedPowerUp(def.id),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _PowerUpChip extends StatelessWidget {
  const _PowerUpChip({
    required this.def,
    required this.count,
    required this.armed,
    required this.onTap,
  });

  final PowerUpDef def;
  final int count;
  final bool armed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: armed ? 0.22 : 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: armed ? const Color(0xFF81C784) : Colors.white24,
            width: armed ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              armed ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              size: 16,
              color: armed ? const Color(0xFF81C784) : Colors.white54,
            ),
            const SizedBox(width: 6),
            Text(
              '${def.label} x$count',
              style: TextStyle(
                color: armed ? Colors.white : Colors.white70,
                fontSize: 13,
                fontWeight: armed ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Create / edit the user profile and their character.
class ProfileOverlay extends StatefulWidget {
  const ProfileOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  State<ProfileOverlay> createState() => _ProfileOverlayState();
}

class _ProfileOverlayState extends State<ProfileOverlay> {
  late final TextEditingController _name;
  late String _selected;
  Uint8List? _pickedBytes;
  bool _saving = false;

  /// Set when the player taps a character that is still locked.
  String? _hint;

  @override
  void initState() {
    super.initState();
    final existing = widget.game.editingProfile;
    _name = TextEditingController(text: existing?.name ?? '');
    _selected = existing?.characterId ?? kDefaultCharacterId;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// True while a new player is being created rather than an existing one
  /// edited.
  bool get _isCreating => widget.game.isCreatingProfile;

  /// Characters unlocked for the player being edited.
  List<String> get _owned =>
      widget.game.editingProfile?.ownedCharacters ?? const [kDefaultCharacterId];

  bool get _hasCustomImage =>
      _pickedBytes != null ||
      widget.game.editingProfile?.customImageBase64 != null;

  Future<void> _pickImage() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (file == null) return;
      // Turn the picture into a 2D character: drop the background, crop to the
      // subject and downscale it (desktop pickers ignore maxWidth/maxHeight and
      // web storage is small).
      final bytes = await buildCharacterSpriteBytes(await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _pickedBytes = bytes;
        _selected = kCustomCharacterId;
        _hint = null;
      });
    } catch (_) {
      // Picking is unavailable on this platform: keep the presets.
    }
  }

  /// Selects a preset, or explains how to unlock it.
  void _choosePreset(CharacterPreset preset) {
    if (_owned.contains(preset.id)) {
      setState(() {
        _selected = preset.id;
        _hint = null;
      });
      return;
    }
    setState(() {
      _hint = '${preset.label} is locked — unlock it in the Store '
          'for ${preset.price} coins.';
    });
  }

  Future<void> _save() async {
    var characterId = _selected;
    String? customImage;

    if (characterId == kCustomCharacterId) {
      if (_pickedBytes != null) {
        customImage = encodeImageBytes(_pickedBytes!);
      } else {
        customImage = widget.game.editingProfile?.customImageBase64;
      }
      // No picture after all: fall back to the first preset.
      if (customImage == null) characterId = kDefaultCharacterId;
    } else if (!_owned.contains(characterId)) {
      characterId = kDefaultCharacterId;
    }

    final name = _name.text.trim();
    setState(() => _saving = true);
    await widget.game.saveProfile(
      name: name.isEmpty ? 'Player' : name,
      characterId: characterId,
      customImageBase64: customImage,
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return _FullscreenPanel(
      absorbTaps: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isCreating ? 'CREATE YOUR PLAYER' : 'EDIT PLAYER',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _name,
                maxLength: 14,
                textInputAction: TextInputAction.done,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Your name',
                  labelStyle: const TextStyle(color: Colors.white70),
                  hintText: 'Player',
                  hintStyle: const TextStyle(color: Colors.white38),
                  counterStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.08),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Choose a character',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  for (final preset in kCharacterPresets)
                    _CharacterTile(
                      label: preset.label,
                      selected: _selected == preset.id,
                      locked: !_owned.contains(preset.id),
                      badge: _owned.contains(preset.id)
                          ? null
                          : '${preset.price}',
                      onTap: () => _choosePreset(preset),
                      child: _CharacterAvatar(
                        preset: preset,
                        customBase64: null,
                        size: 40,
                      ),
                    ),
                  _CharacterTile(
                    label: 'My picture',
                    selected: _selected == kCustomCharacterId,
                    onTap: _hasCustomImage
                        ? () => setState(() => _selected = kCustomCharacterId)
                        : _pickImage,
                    child: _pickedBytes != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.memory(
                              _pickedBytes!,
                              width: 40,
                              height: 40,
                              fit: BoxFit.contain,
                            ),
                          )
                        : const Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 30,
                            color: Colors.white70,
                          ),
                  ),
                ],
              ),
              if (_hint != null) ...[
                const SizedBox(height: 12),
                Text(
                  _hint!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 13),
                ),
              ],
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _pickImage,
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('Use a picture from my device'),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
              ),
              const SizedBox(height: 16),
              _BigButton(
                label: _saving
                    ? 'SAVING…'
                    : (_isCreating ? 'START PLAYING' : 'SAVE'),
                onTap: _saving ? () {} : _save,
              ),
              const SizedBox(height: 10),
              const Text(
                'Your profile is saved on this device.',
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A selectable character option.
class _CharacterTile extends StatelessWidget {
  const _CharacterTile({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.locked = false,
    this.badge,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  /// Dims the tile and shows a lock, used for characters that are not unlocked.
  final bool locked;

  /// Small text under the label (e.g. the price of a locked character).
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 76,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: selected ? 0.22 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFFFFD54F) : Colors.white24,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 44,
              width: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(opacity: locked ? 0.45 : 1, child: child),
                  if (locked)
                    const Icon(
                      Icons.lock_rounded,
                      size: 20,
                      color: Colors.white70,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.monetization_on_rounded,
                    size: 11,
                    color: Color(0xFFF7C948),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    badge!,
                    style: const TextStyle(
                      color: Color(0xFFF7C948),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small character preview (preset sprite or the user's picture).
class _CharacterAvatar extends StatelessWidget {
  const _CharacterAvatar({
    required this.preset,
    required this.customBase64,
    required this.size,
  });

  final CharacterPreset preset;
  final String? customBase64;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (customBase64 != null) {
      return Image.memory(
        decodeImageBytes(customBase64!),
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    }
    return SizedBox(
      width: size * 0.72,
      height: size,
      child: CustomPaint(painter: _CharacterPainter(preset)),
    );
  }
}

class _CharacterPainter extends CustomPainter {
  _CharacterPainter(this.preset);

  final CharacterPreset preset;

  @override
  void paint(Canvas canvas, Size size) {
    paintCharacter(
      canvas,
      size,
      cap: preset.cap,
      shirt: preset.shirt,
      overalls: preset.overalls,
      skin: preset.skin,
    );
  }

  @override
  bool shouldRepaint(covariant _CharacterPainter oldDelegate) =>
      oldDelegate.preset != preset;
}

/// The store: spend coins on characters and power-ups.
class StoreOverlay extends StatefulWidget {
  const StoreOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  State<StoreOverlay> createState() => _StoreOverlayState();
}

class _StoreOverlayState extends State<StoreOverlay> {
  String? _notice;
  Timer? _noticeTimer;

  @override
  void dispose() {
    _noticeTimer?.cancel();
    super.dispose();
  }

  void _notify(String message) {
    _noticeTimer?.cancel();
    setState(() => _notice = message);
    _noticeTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  Future<void> _buyCharacter(CharacterPreset preset) async {
    final ok = await widget.game.buyCharacter(preset.id);
    if (!mounted) return;
    _notify(
      ok
          ? '${preset.label} unlocked!'
          : 'Not enough coins for ${preset.label}.',
    );
  }

  Future<void> _buyPowerUp(PowerUpDef def) async {
    final ok = await widget.game.buyPowerUp(def.id);
    if (!mounted) return;
    _notify(
      ok ? '${def.label} added to your bag.' : 'Not enough coins for ${def.label}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return _FullscreenPanel(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: ValueListenableBuilder<PlayerProfile?>(
            valueListenable: widget.game.profile,
            builder: (context, profile, _) {
              if (profile == null) return const SizedBox.shrink();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'STORE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _CoinBalance(coins: profile.coins, bestScore: profile.bestScore),
                  const SizedBox(height: 14),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        const _StoreSectionTitle('CHARACTERS'),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final preset in kCharacterPresets)
                              _StoreCharacterCard(
                                preset: preset,
                                ownsCharacter: profile.owns(preset.id),
                                onCharacter: profile.characterId == preset.id,
                                affordable: profile.coins >= preset.price,
                                onBuy: () => _buyCharacter(preset),
                                onWear: () =>
                                    widget.game.selectCharacter(preset.id),
                              ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const _StoreSectionTitle('POWER-UPS'),
                        for (final def in kPowerUps)
                          _PowerUpRow(
                            def: def,
                            owned: profile.inventory[def.id] ?? 0,
                            affordable: profile.coins >= def.price,
                            onBuy: () => _buyPowerUp(def),
                          ),
                      ],
                    ),
                  ),
                  if (_notice != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _notice!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFFFD54F),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: widget.game.closeStore,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back'),
                    style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StoreSectionTitle extends StatelessWidget {
  const _StoreSectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }
}

/// A character on sale, with a buy / wear action.
class _StoreCharacterCard extends StatelessWidget {
  const _StoreCharacterCard({
    required this.preset,
    required this.ownsCharacter,
    required this.onCharacter,
    required this.affordable,
    required this.onBuy,
    required this.onWear,
  });

  final CharacterPreset preset;
  final bool ownsCharacter;
  final bool onCharacter;
  final bool affordable;
  final VoidCallback onBuy;
  final VoidCallback onWear;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 104,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: onCharacter ? 0.20 : 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: onCharacter ? const Color(0xFFFFD54F) : Colors.white12,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 46,
            width: 46,
            child: Center(
              child: _CharacterAvatar(
                preset: preset,
                customBase64: null,
                size: 42,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            preset.label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          _action(),
        ],
      ),
    );
  }

  Widget _action() {
    if (onCharacter) {
      return const Text(
        'WEARING',
        style: TextStyle(
          color: Color(0xFF81C784),
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      );
    }
    if (ownsCharacter) {
      return _MiniButton(label: 'WEAR', onTap: onWear);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.monetization_on_rounded,
              size: 13,
              color: Color(0xFFF7C948),
            ),
            const SizedBox(width: 3),
            Text(
              '${preset.price}',
              style: const TextStyle(
                color: Color(0xFFF7C948),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _MiniButton(label: 'BUY', onTap: affordable ? onBuy : null),
      ],
    );
  }
}

/// One power-up on sale.
class _PowerUpRow extends StatelessWidget {
  const _PowerUpRow({
    required this.def,
    required this.owned,
    required this.affordable,
    required this.onBuy,
  });

  final PowerUpDef def;
  final int owned;
  final bool affordable;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      def.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (owned > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        'x$owned',
                        style: const TextStyle(
                          color: Color(0xFF81C784),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  def.description,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Row(
            children: [
              const Icon(
                Icons.monetization_on_rounded,
                size: 14,
                color: Color(0xFFF7C948),
              ),
              const SizedBox(width: 3),
              Text(
                '${def.price}',
                style: const TextStyle(
                  color: Color(0xFFF7C948),
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              _MiniButton(label: 'BUY', onTap: affordable ? onBuy : null),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: enabled
              ? const Color(0xFFE53935).withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: enabled ? Colors.white : Colors.white38,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

/// The list of players saved on this device: switch, add or delete.
class PlayersOverlay extends StatelessWidget {
  const PlayersOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    return _FullscreenPanel(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          child: ValueListenableBuilder<List<PlayerProfile>>(
            valueListenable: game.profiles,
            builder: (context, players, _) {
              final activeId = game.profile.value?.id;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'PLAYERS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Each player keeps their own coins and unlocks.',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Flexible(
                    child: players.isEmpty
                        ? const _RecordsMessage(
                            'No players yet — add one to start playing.',
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: players.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final player = players[index];
                              return _PlayerRow(
                                profile: player,
                                active: player.id == activeId,
                                onSelect: () => game.selectProfile(player.id),
                                onDelete: () =>
                                    _confirmDelete(context, player),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            game.openProfileEditor(createNew: true),
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('Add player'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: game.openSync,
                        icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                        label: const Text('Cloud sync'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: game.closePlayers,
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Back'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    PlayerProfile profile,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete player?'),
        content: Text(
          'Remove ${profile.name} and their coins and unlocks from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await game.deleteProfile(profile.id);
  }
}

/// A single player in the players list.
class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.profile,
    required this.active,
    required this.onSelect,
    required this.onDelete,
  });

  final PlayerProfile profile;
  final bool active;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onSelect,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: active ? 0.20 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? const Color(0xFFFFD54F) : Colors.white12,
          ),
        ),
        child: Row(
          children: [
            _CharacterAvatar(
              preset: presetById(profile.characterId),
              customBase64: profile.customImageBase64,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          profile.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (active) ...[
                        const SizedBox(width: 6),
                        const Text(
                          'ACTIVE',
                          style: TextStyle(
                            color: Color(0xFFFFD54F),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${profile.coins} coins · best ${profile.bestScore}',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              color: Colors.white38,
              tooltip: 'Delete player',
            ),
          ],
        ),
      ),
    );
  }
}

/// Cloud sync: save the current player to the cloud and load them on another
/// device with a shareable code.
class SyncOverlay extends StatefulWidget {
  const SyncOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  State<SyncOverlay> createState() => _SyncOverlayState();
}

class _SyncOverlayState extends State<SyncOverlay> {
  final TextEditingController _codeInput = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _messageOk = true;

  @override
  void dispose() {
    _codeInput.dispose();
    super.dispose();
  }

  void _notify(String message, {bool ok = true}) {
    setState(() {
      _message = message;
      _messageOk = ok;
    });
  }

  /// Creates a code for the current player (if needed) and uploads them.
  Future<void> _saveToCloud() async {
    setState(() => _busy = true);
    final code = await widget.game.ensureSyncCode();
    final ok = await widget.game.pushProfileToCloud();
    if (!mounted) return;
    setState(() => _busy = false);
    _notify(
      ok ? 'Saved! Use this code to play on any device.' : 'Cloud is offline — try again later.',
      ok: ok,
    );
    if (code.isEmpty && mounted) {
      _notify('Create a player first.', ok: false);
    }
  }

  /// Re-uploads the current player (e.g. after a newer change).
  Future<void> _syncNow() async {
    setState(() => _busy = true);
    final ok = await widget.game.pushProfileToCloud();
    if (!mounted) return;
    setState(() => _busy = false);
    _notify(ok ? 'Up to date.' : 'Could not reach the cloud.', ok: ok);
  }

  /// Loads a player saved under the entered code.
  Future<void> _load() async {
    final code = _codeInput.text.trim();
    if (code.isEmpty) {
      _notify('Enter the code from your other device.', ok: false);
      return;
    }
    setState(() => _busy = true);
    final status = await widget.game.loadProfileFromCloud(code);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (status) {
      case CloudLoadStatus.loaded:
        _notify('Player loaded — coins and unlocks are back!');
      case CloudLoadStatus.notFound:
        _notify('No player found with that code.', ok: false);
      case CloudLoadStatus.offline:
        _notify('Cloud is offline — check your connection.', ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = widget.game.cloud.isConfigured;
    return _FullscreenPanel(
      absorbTaps: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'CLOUD SYNC',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Play the same player — with the same coins and unlocks — on '
                'every device.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 18),
              if (!configured)
                const _RecordsMessage(
                  'Cloud sync is not set up yet.\n'
                  'Add your Supabase URL and anon key to enable it.',
                )
              else ...[
                ValueListenableBuilder<PlayerProfile?>(
                  valueListenable: widget.game.profile,
                  builder: (_, profile, _) {
                    if (profile == null) {
                      return const _RecordsMessage('Create a player first.');
                    }
                    final code = profile.syncCode;
                    if (code == null || code.isEmpty) {
                      return Column(
                        children: [
                          Text(
                            'Save ${profile.name} to the cloud to get a code.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _BigButton(
                            label: 'GET MY CODE',
                            onTap: _busy ? null : _saveToCloud,
                          ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        const Text(
                          'YOUR CODE',
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _CodeChip(code: formatSyncCode(code)),
                        const SizedBox(height: 8),
                        const Text(
                          'Type this code on another device to load your coins '
                          'and unlocks.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        _BigButton(
                          label: 'SYNC NOW',
                          onTap: _busy ? null : _syncNow,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                const _SectionLabel('OR LOAD FROM ANOTHER DEVICE'),
                const SizedBox(height: 10),
                TextField(
                  controller: _codeInput,
                  textCapitalization: TextCapitalization.characters,
                  keyboardType: TextInputType.visiblePassword,
                  onSubmitted: (_) => _busy ? null : _load(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    letterSpacing: 3,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: 'XXXX-XXXX',
                    hintStyle: const TextStyle(
                      color: Colors.white30,
                      letterSpacing: 3,
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _BigButton(label: 'LOAD PLAYER', onTap: _busy ? null : _load),
                if (_message != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _messageOk
                          ? const Color(0xFF81C784)
                          : const Color(0xFFFF8A80),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 20),
              TextButton.icon(
                onPressed: widget.game.closeSync,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Back'),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The big, copyable sync code shown on the cloud screen.
class _CodeChip extends StatelessWidget {
  const _CodeChip({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD54F), width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableText(
            code,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Code copied')),
                );
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 20),
            color: Colors.white70,
            tooltip: 'Copy code',
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: Colors.white38,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
      ),
    );
  }
}

/// Game-over screen. Also publishes the score to the shared online board.
class ResultOverlay extends StatefulWidget {
  const ResultOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  State<ResultOverlay> createState() => _ResultOverlayState();
}

class _ResultOverlayState extends State<ResultOverlay> {
  int? _rank;
  bool _sending = true;

  @override
  void initState() {
    super.initState();
    _publish();
  }

  Future<void> _publish() async {
    final rank = await widget.game.submitScore();
    if (!mounted) return;
    setState(() {
      _rank = rank;
      _sending = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return _FullscreenPanel(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'GAME OVER',
            style: TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 18),
          ValueListenableBuilder<int>(
            valueListenable: widget.game.score,
            builder: (_, value, _) => Text(
              'FINAL SCORE: $value',
              style: const TextStyle(
                color: Color(0xFFFFD54F),
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<int>(
            valueListenable: widget.game.coinCount,
            builder: (_, value, _) => Text(
              'COINS: $value',
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
          ),
          const SizedBox(height: 4),
          ValueListenableBuilder<PlayerProfile?>(
            valueListenable: widget.game.profile,
            builder: (_, profile, _) {
              if (profile == null) return const SizedBox.shrink();
              return Text(
                'Wallet: ${profile.coins} coins · best ${profile.bestScore}',
                style: const TextStyle(
                  color: Color(0xFF81C784),
                  fontSize: 13,
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          _rankLine(),
          const SizedBox(height: 24),
          _BigButton(label: 'TRY AGAIN', onTap: widget.game.restart),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: widget.game.backToMenu,
                icon: const Icon(Icons.home_rounded, size: 18),
                label: const Text('Menu'),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
              ),
              TextButton.icon(
                onPressed: widget.game.openRecords,
                icon: const Icon(Icons.emoji_events_rounded, size: 18),
                label: const Text('Records'),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rankLine() {
    if (_sending) {
      return const Text(
        'Sending your score…',
        style: TextStyle(color: Colors.white60, fontSize: 14),
      );
    }
    if (_rank != null) {
      return Text(
        _rank == 1
            ? 'New online record — you are #1!'
            : 'You are #$_rank on the online board',
        style: const TextStyle(
          color: Color(0xFF81C784),
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      );
    }
    return const Text(
      'Score not published (offline or no records set up)',
      style: TextStyle(color: Colors.white38, fontSize: 13),
    );
  }
}

/// The shared online high-score board.
class RecordsOverlay extends StatefulWidget {
  const RecordsOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  State<RecordsOverlay> createState() => _RecordsOverlayState();
}

class _RecordsOverlayState extends State<RecordsOverlay> {
  late Future<List<ScoreEntry>> _records;
  StreamSubscription<void>? _live;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _records = widget.game.leaderboard.fetchTop();
    // Live board: re-read the shared records as soon as anyone posts one.
    _live = widget.game.leaderboard.watch().listen((_) => _reloadSoon());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _live?.cancel();
    super.dispose();
  }

  /// Coalesces a burst of changes into a single refresh.
  void _reloadSoon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _reload();
    });
  }

  void _reload() {
    final pending = widget.game.leaderboard.fetchTop();
    setState(() {
      _records = pending;
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.game.profile.value?.name;
    return _FullscreenPanel(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'TOP RECORDS',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Shared online with every player',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                  if (widget.game.leaderboard.isLive) ...[
                    const SizedBox(width: 8),
                    const _LiveBadge(),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Flexible(child: _body(me)),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Refresh'),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: widget.game.closeRecords,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back'),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(String? me) {
    if (!widget.game.leaderboard.isConfigured) {
      return const _RecordsMessage(
        'Online records are not set up yet.\n'
        'Add your Supabase URL and anon key to enable them.',
      );
    }
    return FutureBuilder<List<ScoreEntry>>(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          );
        }
        if (snapshot.hasError) {
          return _RecordsMessage('${snapshot.error}\n\nTap Refresh to retry.');
        }
        final records = snapshot.data ?? const <ScoreEntry>[];
        if (records.isEmpty) {
          return const _RecordsMessage(
            'No records yet — finish a run to be the first!',
          );
        }
        return ListView.separated(
          shrinkWrap: true,
          itemCount: records.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (context, index) => _RecordRow(
            rank: index + 1,
            entry: records[index],
            highlight: records[index].name == me,
          ),
        );
      },
    );
  }
}

/// One line of the records board.
class _RecordRow extends StatelessWidget {
  const _RecordRow({
    required this.rank,
    required this.entry,
    required this.highlight,
  });

  final int rank;
  final ScoreEntry entry;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: highlight ? 0.20 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? const Color(0xFFFFD54F) : Colors.white12,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '$rank',
              style: TextStyle(
                color: rank <= 3
                    ? const Color(0xFFFFD54F)
                    : Colors.white70,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: Text(
              entry.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: highlight ? const Color(0xFFFFD54F) : Colors.white,
                fontSize: 16,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${entry.score}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small indicator shown while the board is streaming live updates.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF2E7D32).withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF81C784)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFF81C784),
                shape: BoxShape.circle,
              ),
            ),
          ),
          SizedBox(width: 5),
          Text(
            'LIVE',
            style: TextStyle(
              color: Color(0xFF81C784),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordsMessage extends StatelessWidget {
  const _RecordsMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white60,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  }
}

class _HintText extends StatelessWidget {
  const _HintText();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Tap anywhere to jump · hold for higher (Space / ↑ on keyboard)',
      textAlign: TextAlign.center,
      style: TextStyle(color: Colors.white60, fontSize: 13, height: 1.5),
    );
  }
}

class _FullscreenPanel extends StatelessWidget {
  const _FullscreenPanel({required this.child, this.absorbTaps = true});

  final Widget child;

  /// When true a transparent gesture detector swallows taps so they do not
  /// reach the game behind the panel. Disable it for screens with text fields.
  final bool absorbTaps;

  @override
  Widget build(BuildContext context) {
    final content = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF2101B3A), Color(0xF20B1020)],
        ),
      ),
      // SafeArea keeps the UI clear of the notch and rounded corners, which
      // matters now that the game runs landscape full-screen on phones.
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Center the panel when it fits, but let it scroll instead of
            // overflowing when a phone screen is too short to show everything.
            final maxHeight = constraints.maxHeight;
            final minHeight = maxHeight.isFinite && maxHeight > 32
                ? maxHeight - 32
                : 0.0;
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Center(child: child),
              ),
            );
          },
        ),
      ),
    );
    return Positioned.fill(
      child: absorbTaps
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: content,
            )
          : content,
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFE53935),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 42, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        textStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
        ),
      ),
      child: Text(label),
    );
  }
}

// ---------------------------------------------------------------- downloads

/// Rolling GitHub release that holds every platform's installer.
const String _kReleasesUrl =
    'https://github.com/franciscoyao/super-jump-bros/releases/latest';
const String _kAssetsUrl = '$_kReleasesUrl/download/';
const String _kPlayOnlineUrl =
    'https://franciscoyao.github.io/super-jump-bros/';

/// One downloadable build of the game.
class _DownloadItem {
  const _DownloadItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.url,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String url;
}

const List<_DownloadItem> _kDownloads = <_DownloadItem>[
  _DownloadItem(
    icon: Icons.android,
    title: 'Android',
    subtitle: 'APK · install straight onto your phone',
    url: '${_kAssetsUrl}super-jump-bros-android.apk',
  ),
  _DownloadItem(
    icon: Icons.phone_iphone_rounded,
    title: 'iPhone / iPad',
    subtitle: 'Unsigned app · sideload with Xcode or AltStore',
    url: '${_kAssetsUrl}super-jump-bros-ios-unsigned.zip',
  ),
  _DownloadItem(
    icon: Icons.desktop_windows_rounded,
    title: 'Windows',
    subtitle: 'ZIP · 64-bit, unzip and run the .exe',
    url: '${_kAssetsUrl}super-jump-bros-windows-x64.zip',
  ),
  _DownloadItem(
    icon: Icons.laptop_mac_rounded,
    title: 'macOS',
    subtitle: 'ZIP · unzip and open the app',
    url: '${_kAssetsUrl}super-jump-bros-macos.zip',
  ),
  _DownloadItem(
    icon: Icons.computer_rounded,
    title: 'Linux',
    subtitle: 'tar.gz · 64-bit build, extract and run',
    url: '${_kAssetsUrl}super-jump-bros-linux-x64.tar.gz',
  ),
  _DownloadItem(
    icon: Icons.public_rounded,
    title: 'Play in the browser',
    subtitle: 'Nothing to install — open and play',
    url: _kPlayOnlineUrl,
  ),
];

/// Opens [url] in the platform browser (which handles the download).
Future<void> _openDownload(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    if (await launchUrl(Uri.parse(url))) return;
    throw StateError('launchUrl returned false');
  } catch (_) {
    messenger?.showSnackBar(SnackBar(content: Text('Could not open $url')));
  }
}

/// One-click installers for every platform the game ships on.
class DownloadOverlay extends StatelessWidget {
  const DownloadOverlay({super.key, required this.game});

  final SuperJumpGame game;

  @override
  Widget build(BuildContext context) {
    return _FullscreenPanel(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'GET THE GAME',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tap a platform to download. Every version shares the same '
                'online leaderboard and cloud saves.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              for (final item in _kDownloads) ...[
                _DownloadRow(
                  item: item,
                  onTap: () => _openDownload(context, item.url),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _MiniButton(
                    label: 'ALL DOWNLOADS',
                    onTap: () => _openDownload(context, _kReleasesUrl),
                  ),
                  const SizedBox(width: 10),
                  _MiniButton(label: 'Back', onTap: game.closeDownloads),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single platform row with a GET button.
class _DownloadRow extends StatelessWidget {
  const _DownloadRow({required this.item, required this.onTap});

  final _DownloadItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Row(
          children: [
            Icon(item.icon, color: Colors.white70, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _MiniButton(label: 'GET', onTap: onTap),
          ],
        ),
      ),
    );
  }
}
