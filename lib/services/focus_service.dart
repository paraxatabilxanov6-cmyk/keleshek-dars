import 'package:flutter/services.dart';

/// Android'dagi "fokus rejimi" bilan ishlash (MainActivity.kt).
class FocusService {
  static const _ch = MethodChannel('keleshek/focus');

  static Future<bool> hasDndAccess() async {
    try {
      return await _ch.invokeMethod<bool>('hasDndAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openDndSettings() async {
    try {
      await _ch.invokeMethod('openDndSettings');
    } catch (_) {}
  }

  /// "Bezovta qilmang"ni yoqadi. Muvaffaqiyatli bo'lsa true.
  static Future<bool> enableDnd() async {
    try {
      return await _ch.invokeMethod<bool>('enableDnd') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Avvalgi sozlamalarni tiklaydi (yoqilmagan bo'lsa hech narsa qilmaydi).
  static Future<void> disableDnd() async {
    try {
      await _ch.invokeMethod('disableDnd');
    } catch (_) {}
  }

  static Future<void> startPin() async {
    try {
      await _ch.invokeMethod('startPin');
    } catch (_) {}
  }

  static Future<void> stopPin() async {
    try {
      await _ch.invokeMethod('stopPin');
    } catch (_) {}
  }

  static Future<bool> isPinned() async {
    try {
      return await _ch.invokeMethod<bool>('isPinned') ?? false;
    } catch (_) {
      return false;
    }
  }
}
