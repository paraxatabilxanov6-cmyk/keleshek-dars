import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../theme.dart';

/// Ilovaning joriy versiyasi (GitHub'dagi yig'ish raqami).
const int kBuildNumber = int.fromEnvironment('BUILD_NUMBER');

const _ch = MethodChannel('keleshek/focus');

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
      abi = await _ch.invokeMethod<String>('abi') ?? '';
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
  bool _needPermission = false;
  String? _file;

  @override
  void initState() {
    super.initState();
    _download();
  }

  void _fail([String text = "Yangilab bo'lmadi. Internetni tekshirib, keyinroq qayta urinib ko'ring."]) {
    if (!mounted) return;
    setState(() {
      _text = text;
      _done = true;
    });
  }

  Future<void> _download() async {
    try {
      final path = await _ch.invokeMethod<String>('updateFilePath');
      if (path == null) return _fail();
      final client = http.Client();
      final res = await client.send(http.Request('GET', Uri.parse(widget.url)));
      if (res.statusCode != 200) {
        client.close();
        return _fail();
      }
      final total = res.contentLength ?? 0;
      final sink = File(path).openWrite();
      var got = 0;
      var lastPct = -1;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        final pct = total > 0 ? got * 100 ~/ total : -1;
        if (pct != lastPct && total > 0 && mounted) {
          lastPct = pct;
          setState(() {
            _progress = got / total;
            _text = 'Yuklab olinmoqda... ${(got * 100 / total).toStringAsFixed(0)}%';
          });
        }
      }
      await sink.close();
      client.close();
      _file = path;
      await _install();
    } catch (_) {
      _fail();
    }
  }

  Future<void> _install() async {
    final path = _file;
    if (path == null) return;
    final can = await _ch.invokeMethod<bool>('canInstall') ?? true;
    if (!can) {
      if (!mounted) return;
      setState(() {
        _progress = 1;
        _needPermission = true;
        _text = "Android bir marta ruxsat so'raydi: ochilgan oynada "
            "\"Ushbu manbadan ruxsat berish\"ni yoqing, keyin ilovaga qaytib "
            "\"O'rnatish\"ni bosing.";
      });
      await _ch.invokeMethod('openInstallSettings');
      return;
    }
    if (mounted) {
      setState(() {
        _needPermission = false;
        _progress = 1;
        _text = "O'rnatish oynasi ochilmoqda — \"Yangilash\" yoki \"O'rnatish\"ni bosing.";
      });
    }
    final ok = await _ch.invokeMethod<bool>('installApk', path) ?? false;
    if (!ok) return _fail("O'rnatib bo'lmadi. Keyinroq qayta urinib ko'ring.");
    if (mounted) setState(() => _done = true);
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
        if (_needPermission)
          FilledButton(
            onPressed: _install,
            child: const Text("O'rnatish"),
          ),
        if (_done || _needPermission)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Yopish'),
          ),
      ],
    );
  }
}
