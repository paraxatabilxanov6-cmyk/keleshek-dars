import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/login_screen.dart';
import 'services/focus_service.dart';
import 'screens/schedule_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Ilova dars paytida yopilib qolgan bo'lsa, telefon sozlamalarini tiklaymiz.
  await FocusService.disableDnd();
  final prefs = await SharedPreferences.getInstance();
  final name = prefs.getString('student_name');
  final group = prefs.getString('student_group');
  runApp(KeleshekDarsApp(
    initialName: name,
    initialGroup: group,
  ));
}

class KeleshekDarsApp extends StatelessWidget {
  final String? initialName;
  final String? initialGroup;

  const KeleshekDarsApp({super.key, this.initialName, this.initialGroup});

  @override
  Widget build(BuildContext context) {
    final loggedIn = initialName != null && initialGroup != null;
    return MaterialApp(
      title: 'Keleshek Dars',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: loggedIn
          ? ScheduleScreen(name: initialName!, group: initialGroup!)
          : const LoginScreen(),
    );
  }
}
