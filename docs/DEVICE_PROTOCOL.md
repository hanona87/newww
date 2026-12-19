# VisionAssist DeviceBridge protocol

The Flutter code defines and tests this message contract through `DeviceTelemetry`,
`VibrationCommand`, `DeviceAck`, `TelemetrySequenceGuard`, and `MockDeviceBridge`,
all in `lib/services/device_bridge.dart`. There is no STM32, ESP32, ultrasonic,
or Bluetooth firmware in this repository.

Two adapters implement `DeviceBridge`/`FrameSource` against this contract:

- `BluetoothDeviceBridge` (`lib/features/device/bluetooth/bluetooth_device_bridge.dart`)
  speaks the newline-delimited messages below over an abstract `DeviceTransport`.
  It is written and transport-agnostic but has no concrete transport yet and has
  not run on hardware (an HC-05 speaks Bluetooth Classic SPP; see
  [HARDWARE_INTEGRATION.md](HARDWARE_INTEGRATION.md)).
- `Esp32CamSource` (`lib/features/device/camera/esp32_cam_source.dart`) consumes
  the JPEG video stream described at the end of this document.

A future adapter can implement the `DeviceBridge` interface without changes to
the accessibility decision layer.

## Telemetry message

UTF-8 JSON, one message per newline when sent over a serial/Bluetooth stream:

```json
{
  "type": "telemetry",
  "ts_ms": 1790000000000,
  "distance_cm": 42,
  "battery_pct": 87,
  "heartbeat_id": 1044,
  "ultrasonic_ok": true
}
```

- `ts_ms`: non-negative UTC Unix epoch milliseconds.
- `distance_cm`: nullable numeric value from 0 to 300 for the exhibition simulator.
- `battery_pct`: nullable integer 0–100.
- `heartbeat_id`: non-negative integer, incremented by the sender.
- `ultrasonic_ok`: Boolean health flag; the app never infers this value from vision.

The UI shows Disconnected / Mock / Connected / Error. On the first link loss,
speak one localized warning; do not repeat until the link recovers. The mock
emits telemetry once per second and can simulate a timeout in tests.

## Sequence & freshness validation

`TelemetrySequenceGuard` (in `device_bridge.dart`) is the single place that
decides whether a telemetry sample is usable:

- **Monotonic sequence** — `accept()` returns `false` for any `heartbeat_id`
  less than or equal to the last accepted one, so duplicated, replayed, or
  out-of-order samples never reach the decision engine.
- **Freshness** — `isStale()` is `true` when no sample has been accepted within
  `staleAfter` (default 3 s), and also before the first sample.

`BluetoothDeviceBridge` feeds every parsed telemetry line through the guard and
runs a timer at `heartbeatTimeout ~/ 2` that moves the link to `disconnected`
once the guard reports stale. A production adapter must declare the link lost
when no heartbeat arrives for more than 3 seconds; the ultrasonic sensor is
treated as a sensor, never as an object detector.

## Vibration command

```json
{
  "type": "vibration_cmd",
  "pattern": "critical",
  "intensity": 80,
  "duration_ms": 300,
  "command_id": 7
}
```

`pattern` is one of `critical`, `warn`, `notify`, `off`. Intensity is 0–100 and
duration is 0–500 ms; `off` requires zero duration. `command_id` is optional in
the model but assigned by a transport adapter before sending: `BluetoothDeviceBridge`
stamps a monotonic id and awaits the matching `ack`. The app maps critical and
warning distance decisions to bounded commands.

## Acknowledgement (`ack`)

The firmware echoes the `command_id` once it has processed a `vibration_cmd`:

```json
{ "type": "ack", "command_id": 7, "status": "ok", "message": "applied" }
```

- `command_id`: non-negative integer matching the command.
- `status`: `ok` or `error`.
- `message`: optional human-readable detail.

Only an `ok` ack proves the command was accepted; the app must not claim the
actuator vibrated on the basis of a sent command alone. `BluetoothDeviceBridge`
fails the send if the ack status is `error` or if no ack arrives within
`commandTimeout` (default 800 ms).

## Mock behavior

- `connect()` changes status to Mock and emits initial telemetry.
- Test Lab's 0–300 cm slider calls `setMockDistanceCm(int)` on the same bridge
  consumed by Live Assist.
- Heartbeats update `heartbeat_id`; telemetry and vibration schemas share the
  same validation path as a future transport.
- No pairing screen can connect to real Bluetooth; it remains clearly disabled
  until physical hardware, firmware behavior, permissions, and a transport adapter
  have been reviewed.

## ESP32-CAM video stream

Video is a separate channel from the message protocol above. `Esp32CamSource`
consumes an HTTP MJPEG stream (`multipart/x-mixed-replace`) from an
AI-Thinker-style endpoint such as `http://<ip>/stream` and exposes it as a
`StreamingFrameSource`. It makes real HTTP requests, checks the response status,
times out the connect and first-frame waits, and splits frames with
`MjpegStreamParser` (JPEG `FF D8`/`FF D9` markers, 8 MiB partial-buffer cap).
Reconnect uses exponential backoff capped at 15 s.

This adapter is implemented and the parser is unit-tested, but it is **not wired
into Live Assist** and has **not** run against physical hardware. The endpoint,
stream authentication/TLS, resolution, and frame rate must be fixed with the real
firmware before use (`PhoneCameraSource` remains the UI's frame source).

Distance warnings always outrank visual results. Keep camera inference and
ultrasonic telemetry independent. This prototype is not a certified mobility aid
and must not be the sole source of navigation or road-crossing decisions.
