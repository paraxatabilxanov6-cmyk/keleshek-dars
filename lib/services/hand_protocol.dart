import 'dart:convert';

/// O'quvchi va o'qituvchi o'rtasidagi "qo'l ko'tarish" xabarlari.
/// LiveKit data xabarlari orqali "hand" mavzusida yuboriladi.
///
/// O'quvchi → o'qituvchi: {"type":"raise"} yoki {"type":"lower"}
/// O'qituvchi → o'quvchi: {"type":"allow"} yoki {"type":"revoke"}
const String kHandTopic = 'hand';

List<int> handMessage(String type) => utf8.encode(jsonEncode({'type': type}));

String? parseHandMessage(List<int> data) {
  try {
    final m = jsonDecode(utf8.decode(data));
    if (m is Map && m['type'] is String) return m['type'] as String;
  } catch (_) {}
  return null;
}
