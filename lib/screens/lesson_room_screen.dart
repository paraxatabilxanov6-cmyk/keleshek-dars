import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../services/focus_service.dart';
import '../services/hand_protocol.dart';
import '../services/token_service.dart';
import '../theme.dart';

enum _Status { connecting, connected, reconnecting, failed, ended }

/// O'quvchining "qo'l ko'tarish" holati.
enum _Hand { down, up, speaking }

/// Dars xonasi: o'qituvchining videosi, ekrani va ovozi.
/// O'quvchining kamerasi o'chiq; mikrofon faqat o'qituvchi so'z berganda yoqiladi.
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

class _LessonRoomScreenState extends State<LessonRoomScreen>
    with WidgetsBindingObserver {
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  _Status _status = _Status.connecting;
  String? _error;
  _Hand _hand = _Hand.down;
  bool _fullscreen = false;
  final _zoom = TransformationController();
  bool _dnd = false;
  bool _pinned = false;
  Timer? _pinTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();
    _connect();
  }

  Future<void> _connect() async {
    setState(() {
      _status = _Status.connecting;
      _error = null;
      _hand = _Hand.down;
    });
    try {
      // Mikrofon ruxsatini oldindan so'raymiz (so'z berilganda kerak bo'ladi).
      await Permission.microphone.request();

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
          if (event is RoomDisconnectedEvent) {
            _status = _Status.ended;
            _hand = _Hand.down;
          }
        });
      });
      listener.on<ParticipantConnectedEvent>((event) {
        if (event.participant.identity.startsWith(kTeacherIdentityPrefix)) {
          // O'qituvchi keyinroq kirsa ham holatimizni ko'rsin.
          Future.delayed(const Duration(seconds: 1), () {
            _sendStatus();
            if (_hand == _Hand.up) _send('raise');
          });
        }
      });
      listener.on<DataReceivedEvent>((event) {
        if (event.topic != kHandTopic) return;
        final from = event.participant?.identity ?? '';
        if (!from.startsWith(kTeacherIdentityPrefix)) return;
        final type = parseHandMessage(event.data);
        if (type == 'allow') _startSpeaking();
        if (type == 'revoke') _stopSpeaking(notifyTeacher: false);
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
      await _enterFocus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _Status.failed;
        _error = e.toString();
      });
    }
  }

  Future<void> _send(String type, [Map<String, Object?> extra = const {}]) async {
    final lp = _room?.localParticipant;
    if (lp == null) return;
    try {
      await lp.publishData(handMessage(type, extra),
          reliable: true, topic: kHandTopic);
    } catch (_) {}
  }

  Future<void> _sendStatus() => _send('status', {'dnd': _dnd, 'pin': _pinned});

  /// "Bezovta qilmang"ni yoqadi va ekranni ilovaga qulflaydi.
  Future<void> _enterFocus() async {
    _dnd = await FocusService.enableDnd();
    await FocusService.startPin();
    _pinTimer?.cancel();
    _pinTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      final pinned = await FocusService.isPinned();
      if (pinned != _pinned) {
        if (mounted) setState(() => _pinned = pinned);
        _sendStatus();
      }
    });
    if (mounted) setState(() {});
    await _sendStatus();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_status != _Status.connected) return;
    if (state == AppLifecycleState.paused) {
      _send('away');
    } else if (state == AppLifecycleState.resumed) {
      _send('back');
      _sendStatus();
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _onHandPressed() async {
    if (_status != _Status.connected) return;
    switch (_hand) {
      case _Hand.down:
        final mic = await Permission.microphone.request();
        if (!mic.isGranted) {
          _toast("Savol berish uchun mikrofonga ruxsat bering (Sozlamalar → Ilovalar → Keleshek Dars)");
          return;
        }
        setState(() => _hand = _Hand.up);
        await _send('raise');
        _toast("Qo'lingiz ko'tarildi. O'qituvchi so'z berishini kuting.");
        break;
      case _Hand.up:
        setState(() => _hand = _Hand.down);
        await _send('lower');
        break;
      case _Hand.speaking:
        await _stopSpeaking(notifyTeacher: true);
        break;
    }
  }

  Future<void> _startSpeaking() async {
    final lp = _room?.localParticipant;
    if (lp == null) return;
    try {
      await lp.setMicrophoneEnabled(true);
      if (mounted) setState(() => _hand = _Hand.speaking);
      _toast("🎤 O'qituvchi sizga so'z berdi. Savolingizni bering!");
    } catch (e) {
      _toast("Mikrofonni yoqib bo'lmadi");
      await _send('lower');
      if (mounted) setState(() => _hand = _Hand.down);
    }
  }

  Future<void> _stopSpeaking({required bool notifyTeacher}) async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(false);
    } catch (_) {}
    if (notifyTeacher) await _send('lower');
    if (mounted) setState(() => _hand = _Hand.down);
  }

  Future<void> _setFullscreen(bool value) async {
    _zoom.value = Matrix4.identity();
    setState(() => _fullscreen = value);
    if (value) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(
          [DeviceOrientation.portraitUp]);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinTimer?.cancel();
    FocusService.disableDnd();
    FocusService.stopPin();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _zoom.dispose();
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

  /// Video bo'lmasa — holat haqida yozuv; bo'lsa — null.
  Widget? _infoWidget() {
    switch (_status) {
      case _Status.connecting:
        return const _Info(
            icon: Icons.wifi_tethering,
            text: 'Darsga ulanmoqda...',
            spinner: true);
      case _Status.reconnecting:
        return const _Info(
            icon: Icons.wifi_off,
            text: 'Internet uzildi, qayta ulanmoqda...',
            spinner: true);
      case _Status.failed:
        return _Info(
          icon: Icons.error_outline,
          text: "Ulanib bo'lmadi. Internetni tekshirib, qayta urinib ko'ring.",
          detail: _error,
          action: ElevatedButton(
              onPressed: _connect, child: const Text('Qayta urinish')),
        );
      case _Status.ended:
        return _Info(
          icon: Icons.call_end,
          text: 'Aloqa tugadi',
          action: ElevatedButton(
              onPressed: _connect, child: const Text('Qayta ulanish')),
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
    final t = _track(teacher, TrackSource.screenShareVideo) ??
        _track(teacher, TrackSource.camera);
    if (t == null) {
      return const _Info(
        icon: Icons.mic,
        text: "O'qituvchi kamerasi o'chiq.\nOvozni eshitib turing.",
      );
    }
    return null;
  }

  /// Kattalashtirsa bo'ladigan video (ikki barmoq bilan).
  Widget _zoomableVideo() {
    final teacher = _teacher!;
    final screen = _track(teacher, TrackSource.screenShareVideo);
    final camera = _track(teacher, TrackSource.camera);
    final main = (screen ?? camera)!;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onDoubleTap: () => _zoom.value = Matrix4.identity(),
            child: InteractiveViewer(
              transformationController: _zoom,
              minScale: 1,
              maxScale: 6,
              child: Container(
                color: Colors.black,
                child: VideoTrackRenderer(main, key: ValueKey(main.sid)),
              ),
            ),
          ),
        ),
        if (screen != null && camera != null)
          Positioned(
            right: 8,
            bottom: 8,
            width: _fullscreen ? 150 : 100,
            height: _fullscreen ? 110 : 140,
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  color: Colors.black,
                  child: VideoTrackRenderer(camera, key: ValueKey(camera.sid)),
                ),
              ),
            ),
          ),
        Positioned(
          top: 8,
          right: 8,
          child: Material(
            color: Colors.black45,
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: _fullscreen ? 'Kichraytirish' : "To'liq ekran",
              color: Colors.white,
              icon: Icon(
                  _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
              onPressed: () => _setFullscreen(!_fullscreen),
            ),
          ),
        ),
      ],
    );
  }

  Widget _handButton({bool compact = false}) {
    final String label;
    final Widget icon;
    final Color bg;
    final Color fg;
    switch (_hand) {
      case _Hand.down:
        label = compact ? "Savol" : "Savol berish (qo'l ko'tarish)";
        icon = const Text('✋', style: TextStyle(fontSize: 20));
        bg = kGold;
        fg = kNavy;
        break;
      case _Hand.up:
        label = compact ? 'Kutyapman...' : "Qo'lni tushirish (kutyapman...)";
        icon = const Text('✋', style: TextStyle(fontSize: 20));
        bg = Colors.white;
        fg = kNavy;
        break;
      case _Hand.speaking:
        label = compact ? 'Tugatdim' : "🎤 Gapiryapsiz — Tugatdim";
        icon = const Icon(Icons.mic);
        bg = Colors.green.shade600;
        fg = Colors.white;
        break;
    }
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: compact ? const Size(0, 44) : const Size.fromHeight(52),
      ),
      onPressed: _status == _Status.connected ? _onHandPressed : null,
      icon: icon,
      label: Text(label),
    );
  }

  Widget _micLine() {
    final speaking = _hand == _Hand.speaking;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(speaking ? Icons.mic : Icons.mic_off,
            color: speaking ? Colors.greenAccent : Colors.white54, size: 18),
        const SizedBox(width: 6),
        Text(
          speaking
              ? 'Mikrofoningiz yoqiq — hamma sizni eshityapti'
              : _hand == _Hand.up
                  ? "Qo'lingiz ko'tarilgan, navbatingizni kuting"
                  : "Mikrofoningiz o'chiq",
          style: TextStyle(
              color: speaking ? Colors.greenAccent : Colors.white54),
        ),
      ],
    );
  }

  Widget _focusLine() {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        [
          _dnd ? "🔕 Xabarnomalar o'chirilgan" : "⚠️ Xabarnomalar o'chirilmadi",
          if (_pinned) '📌 Ekran qulflangan',
        ].join('   '),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
    );
  }

  Widget _buildFullscreen() {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _zoomableVideo()),
          Positioned(
            left: 12,
            bottom: 12,
            child: SafeArea(child: _handButton(compact: true)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _infoWidget();
    if (_fullscreen && info == null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _setFullscreen(false);
        },
        child: _buildFullscreen(),
      );
    }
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
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    color: Colors.black26,
                    child: info ?? _zoomableVideo(),
                  ),
                ),
              ),
              if (info == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    "Kattalashtirish: ikki barmoq bilan • Qaytarish: ikki marta bosing",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 10),
              _micLine(),
              if (live) _focusLine(),
              const SizedBox(height: 10),
              _handButton(),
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
