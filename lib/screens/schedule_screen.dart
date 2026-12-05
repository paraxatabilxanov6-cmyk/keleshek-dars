import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/lessons.dart';
import '../services/focus_service.dart';
import '../services/update_service.dart';
import '../theme.dart';
import 'lesson_room_screen.dart';
import 'login_screen.dart';

class ScheduleScreen extends StatefulWidget {
  final String name;
  final String group;

  const ScheduleScreen({super.key, required this.name, required this.group});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) promptUpdateIfAvailable(context);
    });
    // Har 20 soniyada vaqtni yangilaymiz, tugma o'z vaqtida ochilishi uchun.
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Future<void> _join(LessonSlot slot) async {
    // Dars paytida xabarnomalar kelmasligi uchun ruxsat majburiy.
    if (!await FocusService.hasDndAccess()) {
      if (!mounted) return;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Bitta ruxsat kerak'),
          content: const Text(
            "Dars paytida telefoningizga xabarnomalar kelmasligi uchun "
            "ilovaga \"Bezovta qilmang\" ruxsatini bering.\n\n"
            "Ochilgan ro'yxatdan \"Keleshek Dars\"ni topib, yoqing. "
            "Keyin ilovaga qaytib, yana \"Darsga kirish\"ni bosing.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Bekor qilish'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sozlamalarni ochish'),
            ),
          ],
        ),
      );
      if (open == true) await FocusService.openDndSettings();
      return;
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LessonRoomScreen(
          studentName: widget.name,
          lessonTitle: slot.lesson.title,
          roomName: slot.lesson.roomName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slots = upcomingSlots(_now);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dars jadvali'),
        actions: [
          IconButton(
            tooltip: 'Chiqish',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Image.asset('assets/logo.png', height: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Salom, ${widget.name}!',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: kNavy,
                      ),
                    ),
                    Text(widget.group,
                        style: TextStyle(color: Colors.grey.shade700)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          for (final slot in slots) _LessonCard(
            slot: slot,
            now: _now,
            onJoin: () => _join(slot),
          ),
          const SizedBox(height: 8),
          Text(
            'Versiya: ${kBuildNumber == 0 ? '-' : kBuildNumber}',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _LessonCard extends StatelessWidget {
  final LessonSlot slot;
  final DateTime now;
  final VoidCallback onJoin;

  const _LessonCard({
    required this.slot,
    required this.now,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final canJoin = slot.canJoin(now);
    final live = slot.isLive(now);
    final String status;
    if (slot.lesson.alwaysOpen) {
      status = 'Ilovani sinash uchun';
    } else if (live) {
      status = 'Dars hozir davom etmoqda';
    } else if (canJoin) {
      status = 'Tez orada boshlanadi';
    } else {
      status = 'Boshlanishiga ${formatRemaining(slot.start.difference(now))}';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: live ? kGold : Colors.grey.shade200,
          width: live ? 2 : 1,
        ),
      ),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.calculate_outlined, color: kNavy),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    slot.lesson.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (live)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'JONLI',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            if (!slot.lesson.alwaysOpen) ...[
              const SizedBox(height: 8),
              Text(
                '${formatDay(slot.start, now)}  •  '
                '${formatTime(slot.start)} – ${formatTime(slot.end)}',
                style: TextStyle(color: Colors.grey.shade800),
              ),
            ],
            const SizedBox(height: 4),
            Text(status, style: TextStyle(color: Colors.grey.shade600)),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: canJoin ? onJoin : null,
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Darsga kirish'),
            ),
          ],
        ),
      ),
    );
  }
}
