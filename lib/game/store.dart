/// Catalogue of the consumable power-ups sold in the store.
///
/// Prices and descriptions live here; the buying / arming logic lives in
/// `SuperJumpGame` so the store screen stays a thin view.
class PowerUpDef {
  const PowerUpDef({
    required this.id,
    required this.label,
    required this.description,
    required this.price,
  });

  final String id;
  final String label;
  final String description;
  final int price;
}

/// Start the next run with one extra life.
const String kExtraLifeId = 'extra_life';

/// Absorb the first hit of the next run.
const String kShieldId = 'shield';

/// Pull nearby coins towards the player for the next run.
const String kCoinMagnetId = 'coin_magnet';

const List<PowerUpDef> kPowerUps = [
  PowerUpDef(
    id: kExtraLifeId,
    label: 'Extra Life',
    description: 'Start the next run with one more life.',
    price: 100,
  ),
  PowerUpDef(
    id: kShieldId,
    label: 'Shield',
    description: 'Absorb the first hit of the next run.',
    price: 150,
  ),
  PowerUpDef(
    id: kCoinMagnetId,
    label: 'Coin Magnet',
    description: 'Pull nearby coins in during the next run.',
    price: 200,
  ),
];

/// Looks a power-up up by id, or `null` when it does not exist.
PowerUpDef? powerUpById(String id) {
  for (final powerUp in kPowerUps) {
    if (powerUp.id == id) return powerUp;
  }
  return null;
}
