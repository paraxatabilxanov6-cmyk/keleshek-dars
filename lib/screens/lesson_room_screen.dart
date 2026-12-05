import 'package:flutter/material.dart';

import '../theme.dart';

/// Dars xonasi. Hozircha bo'sh oyna: video, ✋ qo'l ko'tarish va
/// "Bezovta qilmang" keyingi bosqichlarda qo'shiladi.
class LessonRoomScreen extends StatelessWidget {
  final String studentName;
  final String lessonTitle;

  const LessonRoomScreen({
    super.key,
    required this.studentName,
    required this.lessonTitle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kNavy,
      appBar: AppBar(title: Text(lessonTitle)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.videocam_outlined,
                          size: 64, color: Colors.white70),
                      SizedBox(height: 12),
                      Text(
                        "Bu yerda o'qituvchining videosi bo'ladi",
                        style: TextStyle(color: Colors.white70, fontSize: 16),
                      ),
                      SizedBox(height: 4),
                      Text(
                        "(keyingi bosqichda qo'shiladi)",
                        style: TextStyle(color: Colors.white54),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kGold,
                  foregroundColor: kNavy,
                ),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          "Qo'l ko'tarish keyingi bosqichda ishlaydi"),
                    ),
                  );
                },
                icon: const Text('✋', style: TextStyle(fontSize: 20)),
                label: const Text("Savol berish (qo'l ko'tarish)"),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Darsdan chiqish'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
