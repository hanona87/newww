# VisionAssist Technical Audit Report

**Audit date**: 2026-12-19
**Repository**: `d:\cap`
**Toolchain**: Dart SDK 3.14.3 (stable), Flutter on Windows

## 0. Verification performed this audit

- `flutter pub get` — dependencies resolved.
- `flutter analyze` — **No issues found** (0 errors / warnings / infos).
- `flutter test` — **53 tests passed** across 11 files.

Three real compile errors and several lints were found by the analyzer and fixed
(details in [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md#fixes-applied-during-this-audit)).
The audit below reflects the post-fix state.

## 1. Component audit table

| Component | Status | Evidence | Required action |
|---|---|---|---|
| Flutter UI | Implemented | `lib/ui/` (shell + Live, Enroll, Library, Lab, Logs, Settings, Onboarding) | On-device accessibility (TalkBack/VoiceOver, RTL) review |
| Camera integration | Partial | `PhoneCameraSource` works via `takePicture()`; `Esp32CamSource` implemented (real HTTP MJPEG) but not selected by any screen | Wire ESP32-CAM into Live Assist; move phone camera to an image stream |
| YOLO inference | Implemented, no weights | `lib/services/model_loader.dart` (SHA-256, tensor validation, letterbox, pure NMS) | Bundle/import a verified model; not run here |
| People recognition | Contract only | `lib/ai/gallery_matcher.dart` (`Embedder` + `EmbedderUnavailable`); `AppServices` defaults to unavailable | Provide a compatible embedder model; do not fabricate embeddings |
| Object recognition | Contract only | Same as people | Same as people |
| Device communication | Mock + adapter written | `MockDeviceBridge` works; `BluetoothDeviceBridge` written over abstract `DeviceTransport` (no concrete transport) | Implement a Classic-SPP `DeviceTransport`; verify on hardware |
| Ultrasonic sensor | Mock only | `MockDeviceBridge.setMockDistanceCm()`; `DeviceTelemetry` validated in the protocol layer | Real telemetry from firmware; keep the mock |
| Vibration feedback | Mock + command/ack path | `VibrationCommand` (+`command_id`), `DeviceAck`, `BluetoothDeviceBridge` correlation; `DecisionEngine` routes through `DeviceBridge` | Real actuator; verify ack round-trip |
| TTS | Implemented | `lib/services/speech_service.dart` (`FlutterSpeechService`, ar/en, rate/pitch) | Measure on-device timing; priority interruption |
| Activity logs | Implemented | `event_logs` (schema v3) with categories, `distance_cm`, `status`; `activityLoggingEnabled` toggle; no image bytes stored | None required for the prototype |
| Automated testing | Implemented & runnable | 11 test files, **53 tests pass**; `flutter analyze` clean | Keep green; add hardware/model tests when available |
| Architecture | Implemented | `lib/features/` for new work; `ServiceLocator` + `AppServices` explicit DI | None required |

## 2. Known issues recheck

| # | Issue | Still exists? | File & class | Root cause | Resolution | Done? | Evidence |
|---|---|---|---|---|---|---|---|
| 1 | `Esp32CamSource` unimplemented | No | `lib/features/device/camera/esp32_cam_source.dart` | Was `UnimplementedError` | Implemented real HTTP MJPEG adapter | Yes (adapter) | `mjpeg_stream_parser_test.dart` (7); not hardware-verified |
| 2 | Live Assist uses phone camera only | Yes | `lib/ui/live_assist_page.dart` | Always uses `availableCameras()` | ESP32-CAM selection not wired into UI | No | UI still shows "ESP32-CAM FrameSource is not connected" |
| 3 | `AppServices` defaults to `EmbedderUnavailable` | Yes (by design) | `lib/services/app_services.dart` | No on-device embedder model | Keep; document; import does not enable recognition | N/A (needs model) | `gallery_matcher_test.dart` |
| 4 | InsightFace loads without real embedding | Yes | `lib/ai/gallery_matcher.dart` | No verified model | Defer until a verified artifact exists | No (needs model) | N/A |
| 5 | OpenCLIP image embeddings disabled | Yes | Same as #4 | No OpenCLIP model | Defer | No (needs model) | N/A |
| 6 | Galleries empty by default | Yes (by design) | `lib/data/gallery_repository.dart` | No seed data; user enrolls | Correct behavior | N/A | `gallery_repository_test.dart` |
| 7 | YOLO weights/manifest missing | Yes (by design) | `assets/models/README.txt` | No weights bundled | Documented import workflow | N/A | `ai_artifact_importer_test.dart` |
| 8 | Model export same-file copy error | N/A | `tools/import_ai_artifacts.py` | Not present in current tools | None | N/A | N/A |
| 9 | Numerical parity validation incomplete | Partial | `tools/import_ai_artifacts.py` | Parity depends on the notebook | Documented requirement; importer refuses unverified packages | N/A | `ai_artifact_importer_test.dart` |
| 10 | Bounding-box overlay missing | No | `lib/features/recognition/detection/detection_overlay.dart` | Detections shown as list, not overlaid | Implemented `CustomPainter` + mapping | Yes | `detection_overlay_test.dart` (7) |
| 11 | External vibration uses phone haptics/mock | Partial | `lib/services/decision_engine.dart`, `DeviceBridge` | No real hardware path | Command + ack path implemented; no transport | Partial | `device_protocol_test.dart` (ack) |
| 12 | Bluetooth communication lacks real adapter | Partial | `lib/features/device/bluetooth/bluetooth_device_bridge.dart` | Only `MockDeviceBridge` + abstract transport | Bridge written; concrete Classic-SPP transport still required | Partial | No transport test |
| 13 | STM32 firmware absent | Yes | No firmware directory | No firmware in repo | Documented integration plan | Partial (docs) | `HARDWARE_INTEGRATION.md` |
| 14 | Device protocol lacks sequence ordering | No | `lib/services/device_bridge.dart` `TelemetrySequenceGuard` | No sequence validation before | Strictly increasing `heartbeat_id` enforced | Yes | `device_protocol_test.dart` (sequence) |
| 15 | Telemetry lacks stale-read protection | No | `device_bridge.dart` / `BluetoothDeviceBridge` | No stale detection before | Guard `isStale()` + bridge stale timer → `disconnected` | Yes | `device_protocol_test.dart` (stale) |
| 16 | Flutter tests not executed | No | `test/` | SDK was unavailable previously | SDK now available; tests run | Yes | **53 tests pass** |
| 17 | Android permissions incomplete | No | `android/app/src/main/AndroidManifest.xml` | Only `CAMERA` before | Bluetooth + Internet permissions added; `minSdk ≥ 21` | Yes | Manifest + `build.gradle.kts` inspection |
| 18 | Cloud event logging absent | N/A | — | Not required | None | N/A | N/A |

## 3. Architecture summary

### Structure

```
lib/
├── ai/          frame_source, gallery_matcher, letterbox
├── data/        gallery_repository (SQLite v3 + in-memory)
├── models/      app_settings, gallery_entry
├── services/    app_services, decision_engine, device_bridge,
│                model_loader, non_max_suppression, speech_*, phrase_catalog
├── features/    device/{camera,bluetooth}, recognition/detection
└── ui/          shell + screens + app_strings
```

### Strengths

- `ModelLoader` performs SHA-256 + tensor-shape validation and the letterbox
  contract is unit-tested.
- NMS extracted to a pure, class-aware module with edge-case tests.
- `SqliteGalleryRepository` has migrations (v1→v3), foreign-key cascades, and
  consent tracking; activity rows never contain images or names.
- `DecisionEngine` prioritizes sensor over vision with cooldown; the ultrasonic
  sensor is never treated as an object detector.
- Device protocol now has sequence + freshness guards and a command/ack path.

### Remaining gaps

- ESP32-CAM adapter is not wired into Live Assist; phone camera still uses
  `takePicture()` per frame instead of a frame stream.
- No concrete Bluetooth transport (HC-05 Classic SPP) and no test for the bridge.
- No embedder model, so identity recognition is disabled by omission.
- No model weights bundled; inference has not run here.
- No on-device latency/accuracy measurement.

## 4. Environment

- **Flutter/Dart SDK**: **Available** (Dart 3.14.3). `flutter analyze` clean;
  `flutter test` = 53 passing.
- **Hardware**: none (no ESP32-CAM, STM32, HC-05, or HC-SR04).
- **Model artifacts**: none bundled.
- **Python**: not required for the audited code paths (only the offline artifact
  importer).

All code changes are verified by static analysis and the automated test suite.
Hardware behavior remains unverified; see
[HARDWARE_INTEGRATION.md](HARDWARE_INTEGRATION.md).
