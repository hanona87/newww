import 'dart:async';
import 'dart:convert';

enum DeviceConnectionState { disconnected, mock, connected, error }

enum VibrationPattern { critical, warn, notify, off }

class DeviceTelemetry {
  const DeviceTelemetry({
    required this.timestampMilliseconds,
    required this.heartbeatId,
    required this.ultrasonicOk,
    this.distanceCentimeters,
    this.batteryPercent,
  });

  final int timestampMilliseconds;
  final double? distanceCentimeters;
  final int? batteryPercent;
  final int heartbeatId;
  final bool ultrasonicOk;

  Map<String, Object?> toJson() => {
    'type': 'telemetry',
    'ts_ms': timestampMilliseconds,
    'distance_cm': distanceCentimeters,
    'battery_pct': batteryPercent,
    'heartbeat_id': heartbeatId,
    'ultrasonic_ok': ultrasonicOk,
  };

  String encode() => jsonEncode(toJson());

  static DeviceTelemetry parse(String line) {
    final decoded = jsonDecode(line);
    if (decoded is! Map<String, dynamic> || decoded['type'] != 'telemetry') {
      throw const FormatException('Expected a device telemetry JSON object.');
    }
    final ts = decoded['ts_ms'];
    final distance = decoded['distance_cm'];
    final battery = decoded['battery_pct'];
    final heartbeat = decoded['heartbeat_id'];
    final ultrasonic = decoded['ultrasonic_ok'];
    if (ts is! int ||
        heartbeat is! int ||
        heartbeat < 0 ||
        ultrasonic is! bool ||
        (distance != null &&
            (distance is! num ||
                !distance.isFinite ||
                distance < 0 ||
                distance > 300)) ||
        (battery != null &&
            (battery is! int || battery < 0 || battery > 100))) {
      throw const FormatException(
        'Telemetry fields are outside supported bounds.',
      );
    }
    return DeviceTelemetry(
      timestampMilliseconds: ts,
      distanceCentimeters: (distance as num?)?.toDouble(),
      batteryPercent: battery as int?,
      heartbeatId: heartbeat,
      ultrasonicOk: ultrasonic,
    );
  }
}

class VibrationCommand {
  const VibrationCommand({
    required this.pattern,
    required this.intensity,
    required this.durationMilliseconds,
    this.commandId,
  });

  final VibrationPattern pattern;
  final int intensity;
  final int durationMilliseconds;

  /// Monotonic id echoed back by the firmware in a [DeviceAck]. Optional so
  /// existing callers keep working; a transport adapter assigns one per send.
  final int? commandId;

  Map<String, Object> toJson() => {
    'type': 'vibration_cmd',
    'pattern': pattern.name,
    'intensity': intensity,
    'duration_ms': durationMilliseconds,
    'command_id': ?commandId,
  };

  String encode() {
    if (intensity < 0 || intensity > 100) {
      throw ArgumentError.value(intensity, 'intensity', 'Must be 0–100.');
    }
    if (durationMilliseconds < 0 || durationMilliseconds > 500) {
      throw ArgumentError.value(
        durationMilliseconds,
        'durationMilliseconds',
        'Must be 0–500.',
      );
    }
    if (pattern == VibrationPattern.off && durationMilliseconds != 0) {
      throw ArgumentError('An off command must have zero duration.');
    }
    return '${jsonEncode(toJson())}\n';
  }

  VibrationCommand withCommandId(int id) => VibrationCommand(
    pattern: pattern,
    intensity: intensity,
    durationMilliseconds: durationMilliseconds,
    commandId: id,
  );
}

/// Firmware acknowledgement for a [VibrationCommand].
///
/// Only an `ok` ack proves the command was accepted; the app must not claim the
/// actuator vibrated on the basis of a sent command alone.
enum DeviceAckStatus { ok, error }

class DeviceAck {
  const DeviceAck({
    required this.commandId,
    required this.status,
    this.message,
  });

  final int commandId;
  final DeviceAckStatus status;
  final String? message;

  Map<String, Object?> toJson() => {
    'type': 'ack',
    'command_id': commandId,
    'status': status.name,
    if (message != null) 'message': message,
  };

  String encode() => jsonEncode(toJson());

  static DeviceAck parse(String line) {
    final decoded = jsonDecode(line);
    if (decoded is! Map<String, dynamic> || decoded['type'] != 'ack') {
      throw const FormatException('Expected a device ack JSON object.');
    }
    final commandId = decoded['command_id'];
    final status = decoded['status'];
    final message = decoded['message'];
    if (commandId is! int ||
        commandId < 0 ||
        status is! String ||
        (message != null && message is! String)) {
      throw const FormatException('Ack fields are invalid.');
    }
    final parsedStatus = switch (status) {
      'ok' => DeviceAckStatus.ok,
      'error' => DeviceAckStatus.error,
      _ => throw const FormatException('Unknown ack status.'),
    };
    return DeviceAck(
      commandId: commandId,
      status: parsedStatus,
      message: message as String?,
    );
  }
}

/// A decoded inbound device line: either telemetry or an ack.
sealed class DeviceMessage {
  const DeviceMessage();
}

class TelemetryMessage extends DeviceMessage {
  const TelemetryMessage(this.telemetry);
  final DeviceTelemetry telemetry;
}

class AckMessage extends DeviceMessage {
  const AckMessage(this.ack);
  final DeviceAck ack;
}

/// Decodes a single newline-delimited device line into a typed message.
///
/// Throws [FormatException] for unknown or malformed payloads so callers do not
/// silently drop corrupt frames.
DeviceMessage parseDeviceMessage(String line) {
  final decoded = jsonDecode(line);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Expected a device JSON object.');
  }
  return switch (decoded['type']) {
    'telemetry' => TelemetryMessage(DeviceTelemetry.parse(line)),
    'ack' => AckMessage(DeviceAck.parse(line)),
    _ => throw FormatException('Unknown device message type: ${decoded['type']}'),
  };
}

/// Validates that inbound telemetry is fresh and strictly monotonic.
///
/// A production transport feeds every parsed [DeviceTelemetry] through this
/// guard so that duplicated, replayed (out-of-order), or stale sensor frames
/// never reach the decision engine. The ultrasonic sensor is treated as a
/// sensor, never as an object detector.
class TelemetrySequenceGuard {
  TelemetrySequenceGuard({this.staleAfter = const Duration(seconds: 3)});

  final Duration staleAfter;
  int? _lastHeartbeatId;
  DateTime? _lastAcceptedAt;

  int? get lastHeartbeatId => _lastHeartbeatId;

  DateTime? get lastAcceptedAt => _lastAcceptedAt;

  /// Returns `true` when [telemetry] is newer than every previously accepted
  /// sample. Rejects non-monotonic heartbeat ids (replays / out-of-order).
  bool accept(DeviceTelemetry telemetry, {DateTime? now}) {
    final last = _lastHeartbeatId;
    if (last != null && telemetry.heartbeatId <= last) return false;
    _lastHeartbeatId = telemetry.heartbeatId;
    _lastAcceptedAt = now ?? DateTime.now();
    return true;
  }

  /// `true` when no sample has been accepted within [staleAfter].
  bool isStale({DateTime? now}) {
    final at = _lastAcceptedAt;
    if (at == null) return true;
    return (now ?? DateTime.now()).difference(at) > staleAfter;
  }

  void reset() {
    _lastHeartbeatId = null;
    _lastAcceptedAt = null;
  }
}

abstract interface class DeviceBridge {
  Stream<DeviceTelemetry> telemetry();
  Stream<DeviceConnectionState> connectionStates();
  DeviceConnectionState get connectionState;
  Future<void> connect();
  Future<void> disconnect();
  Future<void> sendVibration(VibrationCommand command);
  Future<void> setMockDistanceCm(int centimeters);
}

class MockDeviceBridge implements DeviceBridge {
  MockDeviceBridge({
    this.heartbeatInterval = const Duration(seconds: 1),
    this.heartbeatTimeout = const Duration(seconds: 3),
  });

  final Duration heartbeatInterval;
  final Duration heartbeatTimeout;
  final StreamController<DeviceTelemetry> _telemetryController =
      StreamController<DeviceTelemetry>.broadcast();
  final StreamController<DeviceConnectionState> _stateController =
      StreamController<DeviceConnectionState>.broadcast();
  Timer? _heartbeatTimer;
  Timer? _timeoutTimer;
  DeviceConnectionState _connectionState = DeviceConnectionState.disconnected;
  int _heartbeatId = 0;
  int _distanceCentimeters = 300;
  DateTime? _lastHeartbeat;
  String? lastVibrationCommand;
  DeviceTelemetry? latestTelemetry;

  @override
  DeviceConnectionState get connectionState => _connectionState;

  @override
  Stream<DeviceTelemetry> telemetry() => _telemetryController.stream;

  @override
  Stream<DeviceConnectionState> connectionStates() => _stateController.stream;

  @override
  Future<void> connect() async {
    if (_connectionState == DeviceConnectionState.mock) return;
    _setConnectionState(DeviceConnectionState.mock);
    _emitHeartbeat();
    _heartbeatTimer = Timer.periodic(
      heartbeatInterval,
      (_) => _emitHeartbeat(),
    );
  }

  @override
  Future<void> disconnect() async {
    _heartbeatTimer?.cancel();
    _timeoutTimer?.cancel();
    _setConnectionState(DeviceConnectionState.disconnected);
  }

  @override
  Future<void> sendVibration(VibrationCommand command) async {
    if (_connectionState != DeviceConnectionState.mock) {
      throw StateError(
        'Connect the mock bridge before sending vibration commands.',
      );
    }
    lastVibrationCommand = command.encode();
  }

  @override
  Future<void> setMockDistanceCm(int centimeters) async {
    if (_connectionState != DeviceConnectionState.mock) {
      throw StateError(
        'Connect the mock bridge before changing simulated distance.',
      );
    }
    if (centimeters < 0 || centimeters > 300) {
      throw ArgumentError.value(centimeters, 'centimeters', 'Must be 0–300.');
    }
    _distanceCentimeters = centimeters;
    _emitTelemetry();
  }

  void simulateHeartbeatLoss() {
    _heartbeatTimer?.cancel();
  }

  void _emitHeartbeat() {
    if (_connectionState != DeviceConnectionState.mock) return;
    _heartbeatId++;
    _lastHeartbeat = DateTime.now();
    _emitTelemetry();
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(heartbeatTimeout, () {
      final last = _lastHeartbeat;
      if (last != null &&
          DateTime.now().difference(last) >= heartbeatTimeout &&
          _connectionState == DeviceConnectionState.mock) {
        _setConnectionState(DeviceConnectionState.disconnected);
      }
    });
  }

  void _emitTelemetry() {
    final telemetry = DeviceTelemetry(
      timestampMilliseconds: DateTime.now().millisecondsSinceEpoch,
      distanceCentimeters: _distanceCentimeters.toDouble(),
      batteryPercent: 87,
      heartbeatId: _heartbeatId,
      ultrasonicOk: true,
    );
    latestTelemetry = telemetry;
    _telemetryController.add(telemetry);
  }

  void _setConnectionState(DeviceConnectionState state) {
    if (_connectionState == state) return;
    _connectionState = state;
    _stateController.add(state);
  }

  Future<void> close() async {
    _heartbeatTimer?.cancel();
    _timeoutTimer?.cancel();
    await _telemetryController.close();
    await _stateController.close();
  }
}
