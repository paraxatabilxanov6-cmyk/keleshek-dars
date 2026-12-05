import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../config.dart';

class ConnectionDetails {
  final String serverUrl;
  final String token;

  ConnectionDetails(this.serverUrl, this.token);
}

/// LiveKit token serveridan ulanish ma'lumotlarini oladi.
Future<ConnectionDetails> fetchConnectionDetails({
  required String roomName,
  required String participantName,
}) async {
  final identity =
      'oquvchi-${Random().nextInt(1 << 32).toRadixString(36)}';
  final body = jsonEncode({
    // Yangi va eski formatdagi kalitlar (ikkalasini ham yuboramiz).
    'room_name': roomName,
    'participant_name': participantName,
    'participant_identity': identity,
    'roomName': roomName,
    'participantName': participantName,
  });

  final res = await http
      .post(
        Uri.parse(kTokenServerUrl),
        headers: {
          'Content-Type': 'application/json',
          'X-Sandbox-ID': kTokenServerId,
        },
        body: body,
      )
      .timeout(const Duration(seconds: 15));

  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw Exception('Server javobi: ${res.statusCode}');
  }
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final url = (data['server_url'] ?? data['serverUrl']) as String?;
  final token = (data['participant_token'] ?? data['participantToken']) as String?;
  if (url == null || token == null) {
    throw Exception("Server javobida ulanish ma'lumotlari yo'q");
  }
  return ConnectionDetails(url, token);
}
