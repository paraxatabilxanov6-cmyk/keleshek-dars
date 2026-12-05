import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';

import '../theme.dart';

/// Ilovaning joriy versiyasi (GitHub'dagi yig'ish raqami).
const int kBuildNumber = int.fromEnvironment('BUILD_NUMBER');

const String _latestUrl =
    'https://api.github.com/repos/paraxatabilxanov6-cmyk/keleshek-dars/releases/latest';

class UpdateInfo {
  final int build;
  final String apkUrl;
  UpdateInfo(this.build, this.apkUrl);
}

/// GitHub Releases'da yangiroq versiya bo'lsa, uni qaytaradi.
Future<UpdateInfo?> checkForUpdate() async {
  if (kBuildNumber == 0) return null; // qo'lda yig'ilgan versiya
  try {
    final res = await http
        .get(Uri.parse(_latestUrl),
            headers: {'Accept': 'application/vnd.github+json'})
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = data['tag_name'] as String? ?? '';
    final build = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
    if (build <= kBuildNumber) return null;

    // Telefon turiga mos APK: 64-bit — keleshek-dars.apk, eski 32-bit — ...-eski-telefon.apk
    String abi = '';
    try {
      abi = await const MethodChannel('keleshek/focus').invokeMethod<String>('abi') ?? '';
    } catch (_) {}
    final wanted = abi.contains('arm64') || abi.isEmpty
        ? 'keleshek-dars.apk'
        : 'keleshek-dars-eski-telefon.apk';
    for (final a in (data['assets'] as List? ?? const [])) {
      if (a is Map && a['name'] == wanted) {
        return UpdateInfo(build, a['browser_download_url'] as String);
      }
    }
  } catch (_) {}
  return null;
}

/// Yangilanish bo'lsa, oyna ko'rsatadi; foydalanuvchi rozi bo'lsa yuklab o'rnatadi.
Future<void> promptUpdateIfAvailable(BuildContext context) async {
  final info = await checkForUpdate();
  if (info == null || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Yangi versiya chiqdi 🎉'),
      content: Text(
        'Ilovaning ${info.build}-versiyasi tayyor (sizda: $kBuildNumber).\n\n'
        'Yangilash uchun "Yangilash"ni bosing, keyin ochilgan oynada '
        'yana "Yangilash" yoki "O\'rnatish"ni bosing.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keyinroq'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Yangilash'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DownloadDialog(url: info.apkUrl),
  );
}

class _DownloadDialog extends StatefulWidget {
  final String url;
  const _DownloadDialog({required this.url});

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  double? _progress;
  String _text = 'Yuklab olinmoqda...';
  bool _done = false;

  @override
  void initState() {
    super.initState();
    try {
      OtaUpdate()
          .execute(widget.url, destinationFilename: 'keleshek-dars.apk')
          .listen(
        (event) {
          if (!mounted) return;
          setState(() {
            switch (event.status) {
              case OtaStatus.DOWNLOADING:
                final v = double.tryParse(event.value ?? '');
                _progress = v == null ? null : v / 100;
                _text = 'Yuklab olinmoqda... ${event.value ?? ''}%';
                break;
              case OtaStatus.INSTALLING:
                _progress = 1;
                _text = "O'rnatish oynasi ochildi — \"Yangilash\"ni bosing.";
                _done = true;
                break;
              default:
                _text = "Yangilab bo'lmadi. Internetni tekshirib, keyinroq qayta urinib ko'ring.";
                _done = true;
            }
          });
        },
        onError: (_) {
          if (!mounted) return;
          setState(() {
            _text = "Yangilab bo'lmadi. Keyinroq qayta urinib ko'ring.";
            _done = true;
          });
        },
      );
    } catch (_) {
      _text = "Yangilab bo'lmadi.";
      _done = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yangilanish'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(value: _progress, color: kGold),
          const SizedBox(height: 12),
          Text(_text),
        ],
      ),
      actions: [
        if (_done)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Yopish'),
          ),
      ],
    );
  }
}
