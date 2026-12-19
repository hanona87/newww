import 'dart:async';
import 'dart:convert';

import '../../../services/device_bridge.dart';

/// Raw bidirectional byte link to the STM32 (over Bluetooth SPP/BLE, or a fake
/// in tests). Keeping the transport abstract lets the same decision logic run
/// against real hardware, the mock, and unit tests unchanged.
abstract interface class DeviceTransport {
  Stream<List<int>> get incoming;
  Future<void> open();
  Future<void> close();
  Future<void> write(List<int> bytes);
}

/// A real [DeviceBridge] over an HC-05-style byte transport.
///
/// Responsibilities:
/// - assemble newline-delimited JSON lines and dispatch them with
///   [parseDeviceMessage];
/// - reject out-of-order/replayed telemetry via [TelemetrySequenceGuard];
/// - declare the link lost when no heartbeat arrives within [heartbeatTimeout];
/// - correlate vibration commands with firmware [DeviceAck]s under
///   [commandTimeout];
/// - attempt bounded reconnection with a fixed delay.
///
/// This bridge is transport-agnostic. The concrete Android transport is a
/// documented follow-up (see docs/HARDWARE_INTEGRATION.md): HC-05 speaks
/// Bluetooth Classic SPP, which is *not* covered by BLE-only packages such as
/// `flutter_blue_plus`. Until a Classic-SPP package and physical hardware are
/// selected, this class is exercised against a fake transport in tests only and
/// must not be reported as hardware-verified.
class BluetoothDeviceBridge implements DeviceBridge {
  BluetoothDeviceBridge(
    this._transport, {
    this.heartbeatTimeout = const Duration(seconds: 3),
    this.commandTimeout = const Duration(milliseconds: 800),
    this.reconnectDelay = const Duration(seconds: 2),
    this.maxReconnectAttempts = 5,
  }) : _guard = TelemetrySequenceGuard(staleAfter: heartbeatTimeout);

  final DeviceTransport _transport;
  final Duration heartbeatTimeout;
  final Duration commandTimeout;
  final Duration reconnectDelay;
  final int maxReconnectAttempts;
  final TelemetrySequenceGuard _guard;

  final StreamController<DeviceTelemetry> _telemetry =
      StreamController<DeviceTelemetry>.broadcast();
  final StreamController<DeviceConnectionState> _states =
      StreamController<DeviceConnectionState>.broadcast();
  final List<int> _lineBuffer = <int>[];
  final Map<int, Completer<DeviceAck>> _pendingAcks = <int, Completer<DeviceAck>>{};

  StreamSubscription<List<int>>? _subscription;
  Timer? _staleTimer;
  DeviceConnectionState _state = DeviceConnectionState.disconnected;
  int _nextCommandId = 0;
  int _reconnectAttempts = 0;
  bool _running = false;
  String? lastError;

  @override
  DeviceConnectionState get connectionState => _state;

  @override
  Stream<DeviceTelemetry> telemetry() => _telemetry.stream;

  @override
  Stream<DeviceConnectionState> connectionStates() => _states.stream;

  /// Distance simulation is meaningful only for [MockDeviceBridge]; a real link
  /// reports the firmware's own HC-SR04 readings.
  @override
  Future<void> setMockDistanceCm(int centimeters) async {
    throw UnsupportedError(
      'Distance simulation is only available on the mock device bridge.',
    );
  }

  @override
  Future<void> connect() async {
    if (_running) return;
    _running = true;
    _reconnectAttempts = 0;
    await _open();
  }

  @override
  Future<void> disconnect() async {
    _running = false;
    _staleTimer?.cancel();
    _staleTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    _failPendingAcks(StateError('Device link closed before the command was acked.'));
    await _transport.close();
    _setState(DeviceConnectionState.disconnected);
  }

  @override
  Future<void> sendVibration(VibrationCommand command) async {
    if (_state != DeviceConnectionState.connected) {
      throw StateError('Connect the device bridge before sending commands.');
    }
    final id = _nextCommandId++;
    final completer = Completer<DeviceAck>();
    _pendingAcks[id] = completer;
    await _transport.write(utf8.encode(command.withCommandId(id).encode()));
    try {
      final ack = await completer.future.timeout(commandTimeout);
      if (ack.status != DeviceAckStatus.ok) {
        throw StateError(
          'Device rejected the command: ${ack.message ?? ack.status.name}.',
        );
      }
    } on TimeoutException {
      throw TimeoutException(
        'The device did not acknowledge the command within '
        '${commandTimeout.inMilliseconds} ms.',
      );
    } finally {
      _pendingAcks.remove(id);
    }
  }

  /// Releases streams. Call after [disconnect].
  Future<void> dispose() async {
    await disconnect();
    await _telemetry.close();
    await _states.close();
  }

  Future<void> _open() async {
    _guard.reset();
    _lineBuffer.clear();
    try {
      await _transport.open();
      _subscription = _transport.incoming.listen(
        _onBytes,
        onError: _onLinkFailure,
        onDone: () => _onLinkFailure(
          StateError('Device link closed by the peer.'),
        ),
        cancelOnError: true,
      );
      _reconnectAttempts = 0;
      _setState(DeviceConnectionState.connected);
      _startStaleTimer();
    } on Object catch (error) {
      lastError = error.toString();
      _onLinkFailure(error);
    }
  }

  void _startStaleTimer() {
    _staleTimer?.cancel();
    final interval = heartbeatTimeout ~/ 2;
    _staleTimer = Timer.periodic(
      interval > Duration.zero ? interval : heartbeatTimeout,
      (_) {
        if (_state == DeviceConnectionState.connected && _guard.isStale()) {
          lastError = 'No heartbeat received within ${heartbeatTimeout.inSeconds}s.';
          _setState(DeviceConnectionState.disconnected);
        }
      },
    );
  }

  void _onBytes(List<int> chunk) {
    _lineBuffer.addAll(chunk);
    while (true) {
      final newline = _lineBuffer.indexOf(0x0A);
      if (newline < 0) break;
      final lineBytes = _lineBuffer.sublist(0, newline);
      _lineBuffer.removeRange(0, newline + 1);
      if (lineBytes.isEmpty) continue;
      _handleLine(utf8.decode(lineBytes, allowMalformed: true).trim());
    }
  }

  void _handleLine(String line) {
    if (line.isEmpty) return;
    final DeviceMessage message;
    try {
      message = parseDeviceMessage(line);
    } on FormatException {
      // A malformed frame is ignored rather than crashing the link; the next
      // valid line still updates freshness.
      return;
    }
    switch (message) {
      case TelemetryMessage(:final telemetry):
        if (_guard.accept(telemetry) && !_telemetry.isClosed) {
          _telemetry.add(telemetry);
        }
      case AckMessage(:final ack):
        final completer = _pendingAcks[ack.commandId];
        if (completer != null && !completer.isCompleted) {
          completer.complete(ack);
        }
    }
  }

  void _onLinkFailure(Object error) {
    if (!_running) return;
    lastError = error.toString();
    _subscription?.cancel();
    _subscription = null;
    _staleTimer?.cancel();
    _staleTimer = null;
    _failPendingAcks(StateError('Device link failed: $error'));
    _setState(DeviceConnectionState.error);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_running) return;
    if (_reconnectAttempts >= maxReconnectAttempts) {
      _running = false;
      _setState(DeviceConnectionState.disconnected);
      return;
    }
    _reconnectAttempts++;
    Timer(reconnectDelay, () {
      if (_running) unawaited(_open());
    });
  }

  void _failPendingAcks(Object error) {
    for (final completer in _pendingAcks.values) {
      if (!completer.isCompleted) completer.completeError(error);
    }
    _pendingAcks.clear();
  }

  void _setState(DeviceConnectionState state) {
    if (_state == state) return;
    _state = state;
    if (!_states.isClosed) _states.add(state);
  }
}
