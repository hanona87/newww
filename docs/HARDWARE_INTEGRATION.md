# VisionAssist Hardware Integration

This document describes the hardware the system is designed around, the
contracts the Flutter app expects from it, what is actually implemented in this
repository, and precisely what still has to be verified on physical devices.

**There is no firmware in this repository.** No STM32/Arduino/ESP32 firmware,
no HC-05 configuration, and no HC-SR04 driver exist here. Everything the app
does with hardware is expressed as a contract plus an adapter. Where an adapter
is a mock or has never run against a real device, that is stated explicitly.

## 1. Components

| Component | Role | App-side code | Status |
|---|---|---|---|
| ESP32-CAM | Video source over HTTP MJPEG (`multipart/x-mixed-replace`) | `lib/features/device/camera/esp32_cam_source.dart`, `mjpeg_stream_parser.dart` | Adapter implemented and parser unit-tested; **not wired into Live Assist**; never run on hardware |
| Controller firmware (e.g. STM32) | Reads the ultrasonic sensor, drives the vibration motor, emits telemetry, consumes commands | none (firmware) | Absent from this repo |
| HC-05 (Bluetooth Classic SPP) | Serial byte link between phone and controller | `DeviceTransport` contract + `BluetoothDeviceBridge` | Contract + bridge written; **no concrete transport**; never run on hardware |
| HC-SR04 ultrasonic | Distance measurement | `DeviceTelemetry.distanceCentimeters` (`distance_cm`) | Value is produced by firmware; app only validates/uses it |
| Vibration motor | Haptic feedback | `VibrationCommand` (`vibration_cmd`) | Command schema implemented; actuator is firmware-side |

The phone camera path (`PhoneCameraSource`) is the only frame source currently
reachable from the UI. The ESP32-CAM path exists as an adapter but is not
selected by any screen yet.

## 2. Phone ↔ controller link

### Transport contract

The app talks to the controller through
[DeviceTransport](file:///d:/cap/app/lib/features/device/bluetooth/bluetooth_device_bridge.dart):

```dart
abstract interface class DeviceTransport {
  Stream<List<int>> get incoming;
  Future<void> open();
  Future<void> close();
  Future<void> write(List<int> bytes);
}
```

Keeping the transport abstract means the decision logic runs unchanged against
real hardware, a fake, or unit tests.

### Why there is no Bluetooth transport yet

The intended module is an **HC-05**, which speaks **Bluetooth Classic SPP**. The
common Flutter Bluetooth package (`flutter_blue_plus`) is **BLE-only** and does
not cover Classic SPP, so it was deliberately **not** added to `pubspec.yaml`.
A Classic-SPP-capable package (or a platform channel over the Android
`BluetoothSocket` API) must be chosen before a concrete `DeviceTransport` can be
written. Until then `BluetoothDeviceBridge` is constructed with a fake transport
in tests only and must not be reported as hardware-verified.

### [BluetoothDeviceBridge](file:///d:/cap/app/lib/features/device/bluetooth/bluetooth_device_bridge.dart) behavior

Written and transport-agnostic:

- **Framing** — assembles newline-delimited UTF-8 lines from raw bytes and
  decodes each with `parseDeviceMessage`; a malformed line is dropped without
  killing the link.
- **Sequence + freshness** — every accepted telemetry sample must pass
  `TelemetrySequenceGuard` (strictly increasing `heartbeat_id`).
- **Stale detection** — a timer at `heartbeatTimeout ~/ 2` (default
  `heartbeatTimeout` = 3 s) moves the link to `disconnected` when
  `TelemetrySequenceGuard.isStale()` becomes true.
- **Command acknowledgement** — each `VibrationCommand` is stamped with a
  monotonic `command_id`; the bridge waits for the matching `DeviceAck` under
  `commandTimeout` (default 800 ms) and fails if the ack is `error` or absent.
- **Bounded reconnection** — `reconnectDelay` (default 2 s) with
  `maxReconnectAttempts` (default 5), after which the state is `disconnected`.

Default constructor values: `heartbeatTimeout = 3 s`,
`commandTimeout = 800 ms`, `reconnectDelay = 2 s`, `maxReconnectAttempts = 5`.

## 3. ESP32-CAM (HTTP MJPEG)

[Esp32CamSource](file:///d:/cap/app/lib/features/device/camera/esp32_cam_source.dart)
implements `StreamingFrameSource` against the common AI-Thinker-style endpoint
`http://<ip>/stream`.

Behavior actually implemented:

- Real `HTTP GET` request; a non-200 response fails the connection.
- `connectionTimeout` (default 5 s) on the request; `frameTimeout` (default 5 s)
  to receive the first frame.
- Frames are extracted by
  [MjpegStreamParser](file:///d:/cap/app/lib/features/device/camera/mjpeg_stream_parser.dart),
  which scans for JPEG start-of-image (`FF D8`) / end-of-image (`FF D9`) markers
  rather than relying on the multipart boundary. It caps the retained partial
  buffer at 8 MiB and throws `FormatException` if a partial frame exceeds it.
- Reconnect uses exponential backoff `min(250 * 2^attempt, maxReconnectDelay)`
  ms, capped at `maxReconnectDelay` (default 15 s).
- Lifecycle states: `idle → connecting → streaming`, with `reconnecting`,
  `error`, and `stopped`.

Integration status:

- The adapter is **not** selected by any screen. Live Assist shows the text
  "Phone camera preview. ESP32-CAM FrameSource is not connected." and uses the
  phone camera only.
- `MjpegStreamParser` has unit tests
  ([mjpeg_stream_parser_test.dart](file:///d:/cap/app/test/mjpeg_stream_parser_test.dart)).
- The adapter has **never** run against a physical ESP32-CAM.

The exact endpoint, HTTP auth/TLS policy, resolution, and frame rate must be
fixed against the real firmware before this is treated as production-ready.

## 4. Device protocol

The message schemas shared with firmware are in
[DEVICE_PROTOCOL.md](file:///d:/cap/docs/DEVICE_PROTOCOL.md): `telemetry`,
`vibration_cmd` (with `command_id`), and `ack`, plus the sequence/freshness
rules enforced by `TelemetrySequenceGuard`.

## 5. What must be verified on real hardware

Nothing below has been done; each item is required before the corresponding
claim can be made.

**ESP32-CAM**

- Confirm the stream URL and `Content-Type` on the actual firmware build.
- Confirm frames decode as valid JPEG and arrive at the expected rate.
- Decide and implement stream authentication/TLS if frames leave a trusted LAN.
- Verify reconnection after Wi-Fi drop, power cycle, and long-run (memory) use.

**Bluetooth link (HC-05)**

- Select a Classic-SPP transport and implement `DeviceTransport`.
- Verify pairing, baud rate, and newline framing with real telemetry bytes.
- Measure ACK round-trip latency against the 800 ms `commandTimeout`.
- Confirm stale detection triggers on a real heartbeat gap (pull the module).
- Confirm reconnect behavior across link loss and module power cycle.

**Controller firmware**

- Implement `telemetry`, `vibration_cmd`, and `ack` exactly as specified,
  including strictly increasing `heartbeat_id` and echo of `command_id`.
- Reject/ignore malformed commands instead of actuating on them.

**HC-SR04 ultrasonic**

- Calibrate `distance_cm` across the 0–300 cm demo range; define `ultrasonic_ok`
  semantics for the real sensor.
- Confirm the app never derives a detection label from sensor distance.

**Vibration motor**

- Verify the intensity/duration → motor mapping is safe and bounded.
- Confirm the app reports "vibrated" only after an `ok` ack.

**End-to-end latency**

- Measure capture → inference → speech → actuation on target devices. Do not
  claim any latency target before measuring it.

## 6. Explicit non-claims

This is an educational prototype, not a certified mobility aid. Distance
warnings always outrank visual results, camera inference and ultrasonic
telemetry stay independent, and the system must not be the sole source of
navigation or road-crossing decisions. Users must retain their established
mobility aids.
