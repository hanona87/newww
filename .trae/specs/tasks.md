# VisionAssist 2.0 - Implementation Plan

## Task 1: Technical Audit Report
- **Status**: `pending`
- **Priority**: high
- **Depends On**: None
- **Description**:
  - Create `docs/TECHNICAL_AUDIT.md` with the audit table covering all components (Flutter UI, Camera, YOLO, People/Object Recognition, Device Communication, Sensors, Vibration, TTS, Activity Logs, Testing).
  - Verify each claim against actual source code.
  - Document all 18 known issues with current status, file references, root cause, and proposed solution.
- **Acceptance Criteria Addressed**: AC-9
- **Test Requirements**:
  - `rule` TR-1.1: `docs/TECHNICAL_AUDIT.md` exists and contains a table with all 12 component rows and evidence columns.
  - `rule` TR-1.2: All 18 known issues from the prompt are addressed in the audit with file references.

## Task 2: Android Permissions & Manifest
- **Status**: `pending`
- **Priority**: high
- **Depends On**: None
- **Description**:
  - Update `android/app/src/main/AndroidManifest.xml` to add INTERNET, ACCESS_NETWORK_STATE, BLUETOOTH, BLUETOOTH_ADMIN, BLUETOOTH_CONNECT, BLUETOOTH_SCAN, BLUETOOTH_ADVERTISE permissions.
  - Add `uses-feature` for Bluetooth (not required).
  - Ensure `minSdkVersion` is 21+ in `build.gradle.kts` for `flutter_blue_plus`.
- **Acceptance Criteria Addressed**: AC-3
- **Test Requirements**:
  - `rule` TR-2.1: AndroidManifest.xml contains INTERNET, BLUETOOTH_CONNECT, BLUETOOTH_SCAN, BLUETOOTH_ADVERTISE, and CAMERA permissions.
  - `rule` TR-2.2: `minSdk` is >= 21 in `android/app/build.gradle.kts`.

## Task 3: Dependencies Update
- **Status**: `pending`
- **Priority**: high
- **Depends On**: Task 2
- **Description**:
  - Add `flutter_blue_plus` to `pubspec.yaml` for Bluetooth communication.
  - Add `http` package for ESP32-CAM HTTP requests (if not already transitively available).
  - Run `flutter pub get` (document that it requires Flutter SDK).
- **Acceptance Criteria Addressed**: AC-2, AC-1
- **Test Requirements**:
  - `rule` TR-3.1: `pubspec.yaml` contains `flutter_blue_plus` and `http` dependencies.

## Task 4: ESP32-CAM HTTP MJPEG Adapter
- **Status**: `pending`
- **Priority**: high
- **Depends On**: Task 3
- **Description**:
  - Create `lib/features/device/camera/esp32_cam_source.dart` implementing `FrameSource`.
  - Implement HTTP MJPEG stream parsing (multipart/x-mixed-replace boundary detection).
  - Add connection timeout, reconnection with exponential backoff.
  - Add frame buffering and `captureFrame()` returning the latest JPEG bytes.
  - Add a configurable endpoint via settings.
- **Acceptance Criteria Addressed**: AC-1
- **Test Requirements**:
  - `rule` TR-4.1: `Esp32CamSource` does not throw `UnimplementedError`; it makes real HTTP requests.
  - `rule` TR-4.2: MJPEG parser correctly extracts JPEG frames from a multipart stream (unit test with sample bytes).

## Task 5: Bluetooth HC-05 Adapter
- **Status**: `pending`
- **Priority**: high
- **Depends On**: Task 3
- **Description**:
  - Create `lib/features/device/bluetooth/bluetooth_device_bridge.dart` implementing `DeviceBridge`.
  - Use `flutter_blue_plus` for scanning, connecting, reading, and writing.
  - Parse incoming lines with `DeviceTelemetry.parse`.
  - Implement ACK handling for vibration commands with timeout.
  - Implement stale-telemetry detection (3 s timeout → disconnected).
  - Implement sequence-order validation for heartbeat IDs.
- **Acceptance Criteria Addressed**: AC-2, AC-8
- **Test Requirements**:
  - `rule` TR-5.1: `BluetoothDeviceBridge` implements all `DeviceBridge` methods.
  - `rule` TR-5.2: Vibration command sends JSON and waits for ACK with configurable timeout.
  - `rule` TR-5.3: Stale telemetry (no heartbeat for 3 s) transitions state to disconnected.

## Task 6: Protocol Parser Hardening
- **Status**: `pending`
- **Priority**: high
- **Depends On**: Task 5
- **Description**:
  - Add sequence-number validation to the telemetry parsing pipeline (reject non-monotonic heartbeat IDs).
  - Add stale-reading protection at the bridge layer.
  - Add ACK message type to the protocol.
  - Update `docs/DEVICE_PROTOCOL.md` with ACK and sequence validation.
- **Acceptance Criteria Addressed**: AC-8
- **Test Requirements**:
  - `rule` TR-6.1: Parser rejects telemetry with a heartbeat ID less than or equal to the previous one.
  - `rule` TR-6.2: ACK message format is documented and parseable.

## Task 7: Frame Stream Pipeline
- **Status**: `pending`
- **Priority**: high
- **Depends On**: None
- **Description**:
  - Extend `FrameSource` with `Stream<CameraFrame> frames` (optional, backward-compatible).
  - Update `PhoneCameraSource` to use `controller.startImageStream()` and convert YUV420 to RGB.
  - Add frame throttling (process every Nth frame) and a busy guard.
  - Update `live_assist_page.dart` to consume the stream instead of `takePicture()`.
- **Acceptance Criteria Addressed**: AC-4
- **Test Requirements**:
  - `rule` TR-7.1: `PhoneCameraSource` exposes a frame stream and does not call `takePicture()` during normal assist.
  - `rule` TR-7.2: A busy guard prevents overlapping inference calls.

## Task 8: Bounding-Box Overlay
- **Status**: `pending`
- **Priority**: high
- **Depends On**: Task 7
- **Description**:
  - Create `lib/features/recognition/detection/detection_overlay.dart` with a `CustomPainter`.
  - Map letterboxed model coordinates (0..640) to preview widget coordinates.
  - Color-code: generic detection (blue), person recognized (green), object recognized (orange), obstacle (red).
  - Integrate into `live_assist_page.dart` camera preview.
- **Acceptance Criteria Addressed**: AC-5
- **Test Requirements**:
  - `rule` TR-8.1: Coordinate mapping function correctly transforms a known letterboxed box to preview coordinates (unit test).
  - `rule` TR-8.2: Overlay widget renders boxes without throwing.

## Task 9: Architecture - Service Locator
- **Status**: `pending`
- **Priority**: medium
- **Depends On**: None
- **Description**:
  - Create `lib/app/service_locator.dart` with a lightweight `ServiceLocator` singleton.
  - Register `GalleryRepository`, `DeviceBridge`, `SpeechService`, `ModelLoader`, `PhraseCatalog`, `Embedder`, `SpeechScheduler`.
  - Update `main.dart` to use the locator instead of inline construction.
  - Keep `AppServices` as a facade for backward compatibility.
- **Acceptance Criteria Addressed**: AC-6, AC-10
- **Test Requirements**:
  - `rule` TR-9.1: `ServiceLocator` registers and resolves all core services.
  - `rule` TR-9.2: Existing `AppServices` class remains functional and backward-compatible.

## Task 10: Activity Logs & Privacy
- **Status**: `pending`
- **Priority**: medium
- **Depends On**: None
- **Description**:
  - Extend `EventLogRecord` model with all required event categories and fields.
  - Add DB migration to support new fields (or use a detail_json column already present).
  - Add "clear history" and "disable logging" toggles in `settings_page.dart`.
  - Ensure no image bytes are stored in event logs.
- **Acceptance Criteria Addressed**: AC-7
- **Test Requirements**:
  - `rule` TR-10.1: `EventLogRecord` supports all 8 event categories with timestamp, label, confidence, distance.
  - `rule` TR-10.2: Settings page exposes clear-history and disable-logging controls.

## Task 11: Decision Engine & Alert Improvements
- **Status**: `pending`
- **Priority**: medium
- **Depends On**: None
- **Description**:
  - Review current `DecisionEngine` priority logic and add structured alert output (Arabic message, English message, confidence, distance, timestamp, haptic command).
  - Add duplicate alert suppression and event expiration.
  - Ensure ultrasonic sensor is not treated as an object detector.
- **Acceptance Criteria Addressed**: AC-10
- **Test Requirements**:
  - `rule` TR-11.1: Decision output includes both Arabic and English messages.
  - `rule` TR-11.2: Ultrasonic distance does not produce a generic object-detection label.

## Task 12: Tests for New Components
- **Status**: `pending`
- **Priority**: high
- **Depends On**: Tasks 4, 5, 6, 8
- **Description**:
  - Add unit tests for ESP32-CAM MJPEG parser.
  - Add unit tests for Bluetooth adapter (with mock `flutter_blue_plus`).
  - Add unit tests for protocol sequence validation.
  - Add unit tests for bounding-box coordinate mapping.
  - Add unit tests for NMS edge cases (empty, invalid boxes, class-aware).
- **Acceptance Criteria Addressed**: AC-1, AC-2, AC-5, AC-8
- **Test Requirements**:
  - `rule` TR-12.1: All new test files exist under `test/` and are syntactically valid Dart.
  - `rule` TR-12.2: At least one test covers each new component.

## Task 13: Documentation
- **Status**: `pending`
- **Priority**: medium
- **Depends On**: Tasks 1, 4, 5, 6
- **Description**:
  - Create `docs/SYSTEM_ARCHITECTURE.md` with diagrams (text-based) of the full system.
  - Create `docs/HARDWARE_INTEGRATION.md` covering ESP32-CAM, STM32, HC-05, HC-SR04, vibration motor.
  - Create `docs/IMPLEMENTATION_STATUS.md` with the final status table.
  - Update `docs/DEVICE_PROTOCOL.md` with ACK and sequence validation.
- **Acceptance Criteria Addressed**: AC-9
- **Test Requirements**:
  - `rule` TR-13.1: All five documentation files exist in `docs/`.
  - `rule` TR-13.2: Each file has substantive content (not stubs).

## Task 14: Final Integration & Review
- **Status**: `pending`
- **Priority**: high
- **Depends On**: Tasks 1-13
- **Description**:
  - Verify all changes compile (document that `flutter analyze` requires Flutter SDK).
  - Run `flutter analyze` and `flutter test` if SDK becomes available.
  - Fix any analysis errors.
  - Update `docs/IMPLEMENTATION_STATUS.md` with final status.
- **Acceptance Criteria Addressed**: AC-10, AC-9
- **Test Requirements**:
  - `rule` TR-14.1: `flutter analyze` produces no errors (when SDK available; otherwise documented).
  - `rule` TR-14.2: All existing tests still pass (when SDK available; otherwise documented).
