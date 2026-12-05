/// Dars jadvali. Hozircha namunaviy ma'lumot; keyingi bosqichda
/// Firebase'dan olinadi.
class Lesson {
  final String title;

  /// LiveKit xonasining nomi: o'qituvchi ham shu xonaga kiradi.
  final String roomName;

  /// 1 = Dushanba ... 7 = Yakshanba (Dart'dagi DateTime.weekday kabi).
  final int weekday;
  final int hour;
  final int minute;
  final int durationMinutes;

  /// Sinov uchun: har doim ochiq dars.
  final bool alwaysOpen;

  const Lesson({
    required this.title,
    this.roomName = 'matematika',
    required this.weekday,
    required this.hour,
    required this.minute,
    required this.durationMinutes,
    this.alwaysOpen = false,
  });
}

/// Jadvaldagi aniq bir dars (sana bilan).
class LessonSlot {
  final Lesson lesson;
  final DateTime start;
  final DateTime end;

  LessonSlot(this.lesson, this.start, this.end);

  /// Darsga kirish dars boshlanishidan 10 daqiqa oldin ochiladi.
  static const joinEarly = Duration(minutes: 10);

  bool canJoin(DateTime now) {
    if (lesson.alwaysOpen) return true;
    return !now.isBefore(start.subtract(joinEarly)) && now.isBefore(end);
  }

  bool isLive(DateTime now) =>
      lesson.alwaysOpen || (!now.isBefore(start) && now.isBefore(end));
}

const List<String> kGroups = [
  'Ertalabki guruh',
  '6-sinf',
  '7-sinf',
  '8-sinf',
];

const List<Lesson> kLessons = [
  Lesson(
    title: 'Sinov darsi (har doim ochiq)',
    roomName: 'sinov',
    weekday: 1,
    hour: 0,
    minute: 0,
    durationMinutes: 120,
    alwaysOpen: true,
  ),
  Lesson(title: 'Matematika', weekday: 1, hour: 14, minute: 30, durationMinutes: 120),
  Lesson(title: 'Matematika', weekday: 3, hour: 14, minute: 30, durationMinutes: 120),
  Lesson(title: 'Matematika', weekday: 5, hour: 14, minute: 30, durationMinutes: 120),
];

/// Har bir dars uchun eng yaqin (yoki hozir davom etayotgan) vaqtni topadi.
List<LessonSlot> upcomingSlots(DateTime now) {
  final slots = <LessonSlot>[];
  for (final l in kLessons) {
    if (l.alwaysOpen) {
      slots.add(LessonSlot(l, now, now.add(Duration(minutes: l.durationMinutes))));
      continue;
    }
    final today = DateTime(now.year, now.month, now.day);
    var start = today
        .add(Duration(days: (l.weekday - now.weekday) % 7))
        .add(Duration(hours: l.hour, minutes: l.minute));
    var end = start.add(Duration(minutes: l.durationMinutes));
    if (!end.isAfter(now)) {
      start = start.add(const Duration(days: 7));
      end = end.add(const Duration(days: 7));
    }
    slots.add(LessonSlot(l, start, end));
  }
  slots.sort((a, b) {
    if (a.lesson.alwaysOpen != b.lesson.alwaysOpen) {
      return a.lesson.alwaysOpen ? -1 : 1;
    }
    return a.start.compareTo(b.start);
  });
  return slots;
}

const List<String> kWeekdays = [
  'Dushanba',
  'Seshanba',
  'Chorshanba',
  'Payshanba',
  'Juma',
  'Shanba',
  'Yakshanba',
];

String two(int n) => n.toString().padLeft(2, '0');

String formatTime(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

String formatDay(DateTime d, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Bugun';
  if (diff == 1) return 'Ertaga';
  return '${kWeekdays[d.weekday - 1]}, ${two(d.day)}.${two(d.month)}';
}

String formatRemaining(Duration d) {
  if (d.inDays >= 1) return '${d.inDays} kun ${d.inHours % 24} soat';
  if (d.inHours >= 1) return '${d.inHours} soat ${d.inMinutes % 60} daqiqa';
  return '${d.inMinutes + 1} daqiqa';
}
