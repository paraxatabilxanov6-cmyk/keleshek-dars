import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../services/token_service.dart';
import '../theme.dart';

enum _Status { connecting, connected, reconnecting, failed, ended }

/// Dars xonasi: o'qituvchining videosi, ekrani va ovozi.
/// O'quvchining kamerasi va mikrofoni o'chiq.
class LessonRoomScreen extends StatefulWidget {
  final String studentName;
  final String lessonTitle;
  final String roomName;

  const LessonRoomScreen({
    super.key,
    required this.studentName,
    required this.lessonTitle,
    required this.roomName,
  });

  @override
  State<LessonRoomScreen> createState() => _LessonRoomScreenState();
}

class _LessonRoomScreenState extends State<LessonRoomScreen> {
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  _Status _status = _Status.connecting;
  String? _error;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _connect();
  }

  Future<void> _connect() async {
    setState(() {
      _status = _Status.connecting;
      _error = null;
    });
    try {
      final details = await fetchConnectionDetails(
        roomName: widget.roomName,
        participantName: widget.studentName,
      );
      final room = Room(
        roomOptions: const RoomOptions(adaptiveStream: true, dynacast: false),
      );
      final listener = room.createListener();
      listener.on<RoomEvent>((event) {
        if (!mounted) return;
        setState(() {
          if (event is RoomReconnectingEvent) _status = _Status.reconnecting;
          if (event is RoomReconnectedEvent) _status = _Status.connected;
          if (event is RoomDisconnectedEvent) _status = _Status.ended;
        });
      });
      await room.connect(details.serverUrl, details.token);
      try {
        await Hardware.instance.setSpeakerphoneOn(true);
      } catch (_) {}
      if (!mounted) {
        await room.disconnect();
        return;
      }
      setState(() {
        _room = room;
        _listener = listener;
        _status = _Status.connected;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _Status.failed;
        _error = e.toString();
      });
    }
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _listener?.dispose();
    final room = _room;
    if (room != null) {
      room.disconnect().then((_) => room.dispose());
    }
    super.dispose();
  }

  RemoteParticipant? get _teacher {
    final room = _room;
    if (room == null) return null;
    for (final p in room.remoteParticipants.values) {
      if (p.identity.startsWith(kTeacherIdentityPrefix)) return p;
    }
    return null;
  }

  VideoTrack? _track(RemoteParticipant p, TrackSource source) {
    for (final pub in p.videoTrackPublications) {
      final t = pub.track;
      if (pub.source == source && t != null && !pub.muted) return t;
    }
    return null;
  }

  int get _studentCount {
    final room = _room;
    if (room == null) return 0;
    return room.remoteParticipants.values
            .where((p) => !p.identity.startsWith(kTeacherIdentityPrefix))
            .length +
        1;
  }

  Widget _videoArea() {
    switch (_status) {
      case _Status.connecting:
        return const _Info(
          icon: Icons.wifi_tethering,
          text: 'Darsga ulanmoqda...',
          spinner: true,
        );
      case _Status.reconnecting:
        return const _Info(
          icon: Icons.wifi_off,
          text: 'Internet uzildi, qayta ulanmoqda...',
          spinner: true,
        );
      case _Status.failed:
        return _Info(
          icon: Icons.error_outline,
          text: "Ulanib bo'lmadi. Internetni tekshirib, qayta urinib ko'ring.",
          detail: _error,
          action: ElevatedButton(
            onPressed: _connect,
            child: const Text('Qayta urinish'),
          ),
        );
      case _Status.ended:
        return _Info(
          icon: Icons.call_end,
          text: 'Aloqa tugadi',
          action: ElevatedButton(
            onPressed: _connect,
            child: const Text('Qayta ulanish'),
          ),
        );
      case _Status.connected:
        break;
    }

    final teacher = _teacher;
    if (teacher == null) {
      return const _Info(
        icon: Icons.hourglass_empty,
        text: "O'qituvchi hali darsga kirmadi.\nBiroz kuting...",
      );
    }
    final screen = _track(teacher, TrackSource.screenShareVideo);
    final camera = _track(teacher, TrackSource.camera);
    final main = screen ?? camera;
    if (main == null) {
      return const _Info(
        icon: Icons.mic,
        text: "O'qituvchi kamerasi o'chiq.\nOvozni eshitib turing.",
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              color: Colors.black,
              child: VideoTrackRenderer(main, key: ValueKey(main.sid)),
            ),
          ),
          if (screen != null && camera != null)
            Positioned(
              right: 8,
              bottom: 8,
              width: 110,
              height: 150,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  color: Colors.black,
                  child: VideoTrackRenderer(camera, key: ValueKey(camera.sid)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = _status == _Status.connected;
    return Scaffold(
      backgroundColor: kNavy,
      appBar: AppBar(
        title: Text(widget.lessonTitle),
        actions: [
          if (live)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                children: [
                  const Icon(Icons.people_alt_outlined, size: 20),
                  const SizedBox(width: 4),
                  Text('$_studentCount'),
                ],
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: _videoArea(),
                ),
              ),
              const SizedBox(height: 10),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.mic_off, color: Colors.white54, size: 18),
                  SizedBox(width: 6),
                  Text(
                    "Mikrofoningiz o'chiq",
                    style: TextStyle(color: Colors.white54),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kGold,
                  foregroundColor: kNavy,
                ),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content:
                          Text("Qo'l ko'tarish keyingi bosqichda ishlaydi"),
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

class _Info extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? detail;
  final bool spinner;
  final Widget? action;

  const _Info({
    required this.icon,
    required this.text,
    this.detail,
    this.spinner = false,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (spinner)
              const CircularProgressIndicator(color: kGold)
            else
              Icon(icon, size: 56, color: Colors.white70),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            if (detail != null) ...[
              const SizedBox(height: 8),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              SizedBox(width: 200, child: action!),
            ],
          ],
        ),
      ),
    );
  }
}
