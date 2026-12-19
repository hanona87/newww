import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/services/device_bridge.dart';

void main() {
  group('Device telemetry schema', () {
    test('parses valid mock telemetry with bounded distance and battery', () {
      final telemetry = DeviceTelemetry.parse(
        jsonEncode({
          'type': 'telemetry',
          'ts_ms': 100,
          'distance_cm': 52,
          'battery_pct': 87,
          'heartbeat_id': 4,
          'ultrasonic_ok': true,
        }),
      );

      expect(telemetry.distanceCentimeters, 52);
      expect(telemetry.batteryPercent, 87);
      expect(telemetry.heartbeatId, 4);
    });

    test('rejects invalid distance, battery and message types', () {
      for (final fields in [
        {'distance_cm': 301},
        {'battery_pct': 101},
        {'type': 'vibration_cmd'},
      ]) {
        expect(
          () => DeviceTelemetry.parse(
            jsonEncode({
              'type': 'telemetry',
              'ts_ms': 100,
              'distance_cm': 10,
              'battery_pct': 80,
              'heartbeat_id': 4,
              'ultrasonic_ok': true,
              ...fields,
            }),
          ),
          throwsFormatException,
        );
      }
    });
  });

  group('VibrationCommand', () {
    test('encodes the bounded firmware-ready schema', () {
      final command = VibrationCommand(
        pattern: VibrationPattern.critical,
        intensity: 80,
        durationMilliseconds: 300,
      );
      expect(command.encode().endsWith('\n'), isTrue);
      expect(jsonDecode(command.encode())['pattern'], 'critical');
      expect(jsonDecode(command.encode())['duration_ms'], 300);
    });

    test('rejects out-of-range values and nonzero off duration', () {
      expect(
        () => VibrationCommand(
          pattern: VibrationPattern.warn,
          intensity: 101,
          durationMilliseconds: 100,
        ).encode(),
        throwsArgumentError,
      );
      expect(
        () => VibrationCommand(
          pattern: VibrationPattern.off,
          intensity: 0,
          durationMilliseconds: 1,
        ).encode(),
        throwsArgumentError,
      );
    });
  });

  test(
    'slider distance drives telemetry and mock vibration records commands',
    () async {
      final bridge = MockDeviceBridge(
        heartbeatInterval: const Duration(seconds: 10),
      );
      final telemetry = bridge.telemetry().firstWhere(
        (sample) => sample.distanceCentimeters == 25,
      );
      await bridge.connect();
      await bridge.setMockDistanceCm(25);
      final sample = await telemetry;
      expect(sample.distanceCentimeters, 25);

      await bridge.sendVibration(
        const VibrationCommand(
          pattern: VibrationPattern.critical,
          intensity: 80,
          durationMilliseconds: 300,
        ),
      );
      expect(jsonDecode(bridge.lastVibrationCommand!)['pattern'], 'critical');
      await bridge.close();
    },
  );

  test('heartbeat timeout reports link loss once', () async {
    final bridge = MockDeviceBridge(
      heartbeatInterval: const Duration(milliseconds: 10),
      heartbeatTimeout: const Duration(milliseconds: 30),
    );
    final states = <DeviceConnectionState>[];
    final subscription = bridge.connectionStates().listen(states.add);
    await bridge.connect();
    bridge.simulateHeartbeatLoss();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(states, contains(DeviceConnectionState.mock));
    expect(states.last, DeviceConnectionState.disconnected);
    expect(
      states.where((state) => state == DeviceConnectionState.disconnected),
      hasLength(1),
    );
    await subscription.cancel();
    await bridge.close();
  });

  group('Device ack protocol', () {
    test('round-trips an ok ack', () {
      final ack = DeviceAck(commandId: 7, status: DeviceAckStatus.ok);
      final parsed = DeviceAck.parse(ack.encode());
      expect(parsed.commandId, 7);
      expect(parsed.status, DeviceAckStatus.ok);
    });

    test('rejects malformed acks', () {
      expect(
        () => DeviceAck.parse('{"type":"ack","command_id":-1,"status":"ok"}'),
        throwsFormatException,
      );
      expect(
        () => DeviceAck.parse('{"type":"ack","command_id":1,"status":"maybe"}'),
        throwsFormatException,
      );
      expect(
        () => DeviceAck.parse('{"type":"telemetry"}'),
        throwsFormatException,
      );
    });

    test('decodes inbound lines into typed messages', () {
      final telemetry = DeviceTelemetry(
        timestampMilliseconds: 100,
        heartbeatId: 1,
        ultrasonicOk: true,
        distanceCentimeters: 40,
      );
      final decodedTelemetry = parseDeviceMessage(telemetry.encode());
      expect(decodedTelemetry, isA<TelemetryMessage>());
      expect(
        (decodedTelemetry as TelemetryMessage).telemetry.distanceCentimeters,
        40,
      );

      final decodedAck = parseDeviceMessage(
        const DeviceAck(
          commandId: 2,
          status: DeviceAckStatus.error,
          message: 'busy',
        ).encode(),
      );
      expect(decodedAck, isA<AckMessage>());
      expect((decodedAck as AckMessage).ack.status, DeviceAckStatus.error);

      expect(() => parseDeviceMessage('{"type":"nope"}'), throwsFormatException);
    });

    test('withCommandId stamps an id without mutating the original', () {
      const command = VibrationCommand(
        pattern: VibrationPattern.warn,
        intensity: 50,
        durationMilliseconds: 100,
      );
      final json = jsonDecode(command.withCommandId(9).encode());
      expect(json['command_id'], 9);
      expect(command.commandId, isNull);
    });
  });

  group('TelemetrySequenceGuard', () {
    DeviceTelemetry sample(int heartbeat) => DeviceTelemetry(
      timestampMilliseconds: heartbeat * 10,
      heartbeatId: heartbeat,
      ultrasonicOk: true,
      distanceCentimeters: 30,
    );

    test('accepts strictly increasing heartbeats and rejects replays', () {
      final guard = TelemetrySequenceGuard();
      expect(guard.accept(sample(1)), isTrue);
      expect(guard.accept(sample(2)), isTrue);
      expect(guard.accept(sample(2)), isFalse);
      expect(guard.accept(sample(1)), isFalse);
      expect(guard.lastHeartbeatId, 2);
    });

    test('reports stale before the first sample and after the window', () {
      final guard = TelemetrySequenceGuard(
        staleAfter: const Duration(seconds: 3),
      );
      expect(guard.isStale(), isTrue);
      final start = DateTime.utc(2026);
      expect(guard.accept(sample(1), now: start), isTrue);
      expect(guard.isStale(now: start.add(const Duration(seconds: 2))), isFalse);
      expect(guard.isStale(now: start.add(const Duration(seconds: 4))), isTrue);
    });

    test('reset clears the sequence and freshness window', () {
      final guard = TelemetrySequenceGuard();
      guard.accept(sample(5));
      guard.reset();
      expect(guard.lastHeartbeatId, isNull);
      expect(guard.isStale(), isTrue);
      expect(guard.accept(sample(5)), isTrue);
    });
  });
}
