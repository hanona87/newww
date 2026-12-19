import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../ai/frame_source.dart';
import 'mjpeg_stream_parser.dart';

/// Connection lifecycle for [Esp32CamSource].
enum Esp32CamState { idle, connecting, streaming, reconnecting, error, stopped }

/// Receives an MJPEG (`multipart/x-mixed-replace`) stream from an ESP32-CAM and
/// exposes it as a [StreamingFrameSource].
///
/// Contract verified against the device firmware is still **pending**: this
/// adapter targets the common AI-Thinker-style HTTP MJPEG endpoint
/// (`http://<ip>/stream`). It makes real HTTP requests, validates the response
/// status, times out the connection, extracts JPEG frames with
/// [MjpegStreamParser], and reconnects with exponential backoff. It has not
/// been run against physical hardware in this environment, so the endpoint and
/// stream format must be confirmed on a real device before it is treated as
/// production-ready.
class Esp32CamSource implements StreamingFrameSource {
  Esp32CamSource(
    this.streamUri, {
    http.Client? client,
    this.connectionTimeout = const Duration(seconds: 5),
    this.frameTimeout = const Duration(seconds: 5),
    this.maxReconnectDelay = const Duration(seconds: 15),
    this.onStateChanged,
  }) : _client = client ?? http.Client();

  /// Full MJPEG endpoint, for example `http://192.168.1.50/stream`.
  final Uri streamUri;
  final Duration connectionTimeout;
  final Duration frameTimeout;
  final Duration maxReconnectDelay;
  final void Function(Esp32CamState state)? onStateChanged;
  final http.Client _client;
  final MjpegStreamParser _parser = MjpegStreamParser();
  final StreamController<Uint8List> _frames =
      StreamController<Uint8List>.broadcast();

  StreamSubscription<List<int>>? _subscription;
  Timer? _reconnectTimer;
  Uint8List? _latest;
  Completer<void>? _firstFrame;
  Esp32CamState _state = Esp32CamState.idle;
  String? _lastError;
  bool _running = false;
  int _reconnectAttempt = 0;

  Esp32CamState get state => _state;
  String? get lastError => _lastError;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;
    _reconnectAttempt = 0;
    await _open();
  }

  @override
  Future<Uint8List> captureFrame() async {
    final latest = _latest;
    if (latest != null) return latest;
    final completer = _firstFrame;
    if (completer != null) {
      await completer.future.timeout(frameTimeout);
      final frame = _latest;
      if (frame != null) return frame;
    }
    throw StateError('No frame is available from the ESP32-CAM stream.');
  }

  @override
  Future<void> stop() async {
    _running = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    _latest = null;
    _setState(Esp32CamState.stopped);
  }

  Future<void> dispose() async {
    await stop();
    await _frames.close();
    _client.close();
  }

  Future<void> _open() async {
    _setState(
      _reconnectAttempt == 0
          ? Esp32CamState.connecting
          : Esp32CamState.reconnecting,
    );
    _parser.reset();
    _firstFrame = Completer<void>();
    try {
      final request = http.Request('GET', streamUri);
      final response = await _client.send(request).timeout(connectionTimeout);
      if (response.statusCode != 200) {
        throw http.ClientException(
          'ESP32-CAM returned HTTP ${response.statusCode}.',
          streamUri,
        );
      }
      _reconnectAttempt = 0;
      _setState(Esp32CamState.streaming);
      _subscription = response.stream.listen(
        _onData,
        onError: _onError,
        onDone: _onDone,
        cancelOnError: true,
      );
    } on Object catch (error) {
      _onError(error);
      return;
    }
    try {
      await _firstFrame!.future.timeout(frameTimeout);
    } on TimeoutException {
      _lastError =
          'No MJPEG frame arrived within ${frameTimeout.inSeconds}s.';
      _scheduleReconnect();
    }
  }

  void _onData(List<int> chunk) {
    final List<Uint8List> decoded;
    try {
      decoded = _parser.add(chunk);
    } on FormatException catch (error) {
      _lastError = error.message;
      _scheduleReconnect();
      return;
    }
    for (final frame in decoded) {
      _latest = frame;
      final completer = _firstFrame;
      if (completer != null && !completer.isCompleted) completer.complete();
      if (!_frames.isClosed) _frames.add(frame);
    }
  }

  void _onError(Object error) {
    _lastError = error.toString();
    _scheduleReconnect();
  }

  void _onDone() => _scheduleReconnect();

  void _scheduleReconnect() {
    if (!_running) return;
    _subscription?.cancel();
    _subscription = null;
    _setState(Esp32CamState.reconnecting);
    _reconnectAttempt++;
    final backoffMs = math.min(
      250 * math.pow(2, _reconnectAttempt).toInt(),
      maxReconnectDelay.inMilliseconds,
    );
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(milliseconds: backoffMs), () {
      if (_running) unawaited(_open());
    });
  }

  void _setState(Esp32CamState state) {
    if (_state == state) return;
    _state = state;
    onStateChanged?.call(state);
  }
}
