# VisionAssist Implementation Status

Last updated: 2026-12-19.

This table states what is implemented, what is covered by an automated test, and
what has actually been verified. "Verified on hardware" means run against a
physical device; nothing in this repository has reached that state.

## Verification performed

- Toolchain: Dart SDK 3.14.3 (stable), Flutter on Windows.
- `flutter pub get` — dependencies resolved.
- `flutter analyze` — **No issues found** (0 errors, 0 warnings, 0 infos).
- `flutter test` — **53 tests passed** (11 test files).

Commands:

```sh
cd app
flutter pub get
flutter analyze
flutter test
```

## Component status

| Component | Implementation | Automated test | Verified |
|---|---|---|---|
| Flutter UI / screens | Full (Live, Enroll, Library, Lab, Logs, Settings, Onboarding, shell) | `widget_test.dart` (1) | Analyzes clean; not exercised on a device/TalkBack |
| Phone camera `FrameSource` | Full (`PhoneCameraSource`, `takePicture()` per frame) | none | Not run on a device |
| Frame scheduler + overlay | Full (`DetectionOverlay`, `mapSourceRectToPreview`, every-Nth-frame setting) | `detection_overlay_test.dart` (7) | Mapping verified by unit test |
| Model loader (TFLite/LiteRT) | Full (SHA-256, tensor validation, letterbox, decode, NMS glue) | `letterbox_test.dart` (3), `ai_artifact_importer_test.dart` (2) | No model weights bundled; inference not run |
| Non-max suppression | Full (`non_max_suppression.dart`, class-aware) | `non_max_suppression_test.dart` (8) | Verified by unit test |
| Identity recognition (people/objects) | Interface only (`Embedder` / `EmbedderUnavailable`) | `gallery_matcher_test.dart` (2, cosine + dimension) | No embedder model; recognition is **disabled by omission** |
| ESP32-CAM adapter | Full (`Esp32CamSource`, real HTTP MJPEG, backoff) | `mjpeg_stream_parser_test.dart` (7, parser only) | **Not wired into Live Assist**; not run on hardware |
| MJPEG parser | Full (`mjpeg_stream_parser.dart`, pure) | `mjpeg_stream_parser_test.dart` (7) | Verified by unit test |
| Mock device bridge | Full (`MockDeviceBridge`, heartbeat + timeout) | `device_protocol_test.dart` (telemetry, heartbeat) | Verified by unit test |
| Bluetooth bridge (HC-05) | Written (`BluetoothDeviceBridge` over abstract `DeviceTransport`) | **none** | **No concrete transport**; not run on hardware |
| Device protocol + guards | Full (`DeviceTelemetry`, `VibrationCommand`, `DeviceAck`, `parseDeviceMessage`, `TelemetrySequenceGuard`) | `device_protocol_test.dart` (ack 4, sequence 3) | Verified by unit test |
| Decision engine | Full (priority, cooldown, localized decisions) | `decision_engine_test.dart` (4) | Verified by unit test |
| TTS | Full (`FlutterSpeechService` over `flutter_tts`, ar/en) | none | Not measured on a device |
| Speech scheduler | Full (debounce/queue, mirrors to device) | covered indirectly by `decision_engine_test.dart` | Timing not measured on a device |
| Activity logs & privacy | Full (schema v3, `EventCategory`, logging toggle, no image bytes) | `gallery_repository_test.dart` (2) | Verified by unit test |
| Settings | Full (typed `AppSettings`, JSON codec, all fields persisted) | `gallery_repository_test.dart` (settings round-trip) | Verified by unit test |
| Android permissions / build | Full (CAMERA, INTERNET, Bluetooth set; `minSdk = max(flutter.minSdkVersion, 21)`) | n/a (manifest inspection) | Not installed on a device |

## Fixes applied during this audit

Three compile errors and several lints were found by `flutter analyze` and fixed:

- `lib/data/gallery_repository.dart` — `_insertEmbedding` had been nested inside
  `_insertPhotos`; moved it back to a sibling static method (this was an
  `undefined_method` + `extraneous_modifier` error).
- `lib/features/device/bluetooth/bluetooth_device_bridge.dart` — `onDone` was
  bound to a callback taking `Object`; wrapped it so the link-close path passes
  an explicit `StateError`.
- `lib/features/device/bluetooth/bluetooth_device_bridge.dart` — made the
  transport a positional initializing formal (named private params are illegal).
- Lint cleanups: duplicate import in `enrollment_page.dart`, a missing `mounted`
  guard in `library_page.dart`, `prefer_is_empty`, a null-aware map element, and
  adjacent-string concatenation in a test.

## Not implemented / explicitly out of scope

- Real people/object re-identification: no on-device embedder model is bundled;
  `AppServices` defaults to `EmbedderUnavailable`. Gallery import does not enable
  identity recognition by itself.
- YOLO weights: `assets/models/` ships no weights; a model must be imported via
  the verified ZIP workflow.
- Bluetooth transport (Classic SPP): `flutter_blue_plus` is BLE-only and was not
  added; an HC-05 needs a Classic-SPP transport before the bridge can run.
- Firmware: no STM32/ESP32/HC-SR04/vibration-motor firmware exists here.
- ESP32-CAM UI selection: the adapter exists but Live Assist still says
  "ESP32-CAM FrameSource is not connected."
- Latency, TFLite runtime accuracy, and on-device speech timing have not been
  measured.

## Hardware verification checklist

See [HARDWARE_INTEGRATION.md](HARDWARE_INTEGRATION.md) for the concrete steps
required before any hardware claim can be made. This prototype is not a
certified mobility aid.
