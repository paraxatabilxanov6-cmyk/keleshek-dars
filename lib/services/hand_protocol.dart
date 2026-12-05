import 'dart:convert';

/// O'quvchi va o'qituvchi o'rtasidagi "qo'l ko'tarish" xabarlari.
/// LiveKit data xabarlari orqali "hand" mavzusida yuboriladi.
///
/// O'quvchi → o'qituvchi: {"type":"raise"} yoki {"type":"lower"}
/// O'quvchi → o'qituvchi (holat): {"type":"status","dnd":true,"pin":true},
///   {"type":"away"} (ilovadan chiqdi), {"type":"back"} (qaytdi)
/// O'qituvchi → o'quvchi: {"type":"allow"} yoki {"type":"revoke"}
const String kHandTopic = 'hand';

List<int> handMessage(String type, [Map<String, Object?> extra = const {}]) =>
    utf8.encode(jsonEncode({'type': type, ...extra}));

String? parseHandMessage(List<int> data) {
  try {
    final m = jsonDecode(utf8.decode(data));
    if (m is Map && m['type'] is String) return m['type'] as String;
  } catch (_) {}
  return null;
}
