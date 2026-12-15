import 'package:flutter_test/flutter_test.dart';
import 'package:food_app/reel_system/widgets/reel_item.dart';

void main() {
  const length = Duration(seconds: 12);

  test('back 5 seconds stops at the start', () {
    expect(
      reelSeekTarget(
        position: const Duration(seconds: 3),
        duration: length,
        delta: const Duration(seconds: -5),
      ),
      Duration.zero,
    );
  });

  test('forward 5 seconds moves ahead', () {
    expect(
      reelSeekTarget(
        position: const Duration(seconds: 3),
        duration: length,
        delta: const Duration(seconds: 5),
      ),
      const Duration(seconds: 8),
    );
  });

  test('two skips add together', () {
    final once = reelSeekTarget(
      position: const Duration(seconds: 4),
      duration: length,
      delta: const Duration(seconds: -5),
    );
    expect(
      reelSeekTarget(
        position: once,
        duration: length,
        delta: const Duration(seconds: -5),
      ),
      Duration.zero,
    );
    final forward = reelSeekTarget(
      position: const Duration(seconds: 1),
      duration: length,
      delta: const Duration(seconds: 5),
    );
    expect(
      reelSeekTarget(
        position: forward,
        duration: length,
        delta: const Duration(seconds: 5),
      ),
      const Duration(seconds: 11),
    );
  });

  test('forward skip does not pass the end of a looping clip', () {
    expect(
      reelSeekTarget(
        position: const Duration(seconds: 10),
        duration: length,
        delta: const Duration(seconds: 5),
      ),
      const Duration(milliseconds: 11800),
    );
  });

  test('a clip with no length stays at zero', () {
    expect(
      reelSeekTarget(
        position: const Duration(seconds: 1),
        duration: Duration.zero,
        delta: const Duration(seconds: 5),
      ),
      Duration.zero,
    );
  });
}
