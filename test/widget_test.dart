import 'package:flutter_test/flutter_test.dart';
import 'package:keleshek_dars/data/lessons.dart';

void main() {
  test('Jadvalda sinov darsi va 3 ta dars bor', () {
    final slots = upcomingSlots(DateTime(2026, 12, 7, 14, 0)); // Dushanba
    expect(slots.length, 4);
    expect(slots.first.lesson.alwaysOpen, isTrue);
    // 14:30 dars 14:20 dan ochiladi.
    final monday = slots[1];
    expect(monday.canJoin(DateTime(2026, 12, 7, 14, 19)), isFalse);
    expect(monday.canJoin(DateTime(2026, 12, 7, 14, 20)), isTrue);
  });
}
