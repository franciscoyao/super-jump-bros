/// Device independent input state.
///
/// The character runs forward by itself (like Chrome's dino), so "jump" is
/// the only action the player has. The keyboard (Space / ↑ / W) and the
/// on-screen button both write to this single state.
class InputState {
  bool jump = false;

  void reset() {
    jump = false;
  }
}
