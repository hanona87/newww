# VisionAssist 2.0 - Audit, Architecture Improvement & Implementation

## Overview
- **Summary**: Comprehensive technical audit and incremental improvement of the VisionAssist Flutter application, transforming the prototype into a well-structured, testable, and integration-ready system with real hardware adapter scaffolds.
- **Purpose**: Close the gap between the existing prototype (mock device bridge, unimplemented ESP32-CAM, missing bounding-box overlay, takePicture-per-frame pipeline) and a production-ready architecture, while preserving all working functionality.
- **Target Users**: Visually impaired users (end users), capstone evaluators, Flutter maintainers, hardware integration engineers.

## Goals
- Implement a real `Esp32CamSource` HTTP MJPEG stream adapter with connection validation, timeout, and reconnection.
- Implement a real Bluetooth HC-05 adapter (`BluetoothDeviceBridge`) using `flutter_blue_plus`, with ACK, timeout, and reconnection logic.
- Add missing Android permissions (Bluetooth, Internet) and SDK-level configuration.
- Replace the `takePicture()`-per-frame pipeline with a camera image-stream pipeline with throttling and backpressure.
- Implement a bounding-box overlay on the camera preview that correctly maps letterboxed model coordinates to the displayed preview.
- Improve the application architecture with a lightweight dependency-injection container and feature-oriented organization without breaking existing imports.
- Add a real activity-log event model with full event categories and a privacy-aware deletion flow.
- Implement a device-protocol parser with sequence-order validation and stale-telemetry protection.
- Add comprehensive unit tests for new components (ESP32 parser, Bluetooth adapter, protocol parser, NMS, bounding-box mapping).
- Produce a technical audit report and architecture documentation.

## Non-Goals
- Do NOT invent model weights, manifests, or test metrics.
- Do NOT claim physical hardware integration passes without physical hardware.
- Do NOT replace the working `MockDeviceBridge` (keep it for tests and fallback).
- Do NOT introduce a new state-management framework.
- Do NOT upload facial images or embeddings anywhere.
- Do NOT implement InsightFace/OpenCLIP embedding extraction on-device (the embedder interface stays; real embedding requires verified model artifacts that are absent).

## Background & Context
The repository (`d:\cap`) contains a Flutter app at `d:\cap\app` with:
- `lib/services/model_loader.dart`: well-implemented TFLite loader with SHA-256, tensor validation, letterbox, NMS. **No model weights are bundled.**
- `lib/ai/frame_source.dart`: `PhoneCameraSource` works; `Esp32CamSource` throws `UnimplementedError`.
- `lib/services/device_bridge.dart`: `MockDeviceBridge` only; no Bluetooth transport.
- `lib/services/app_services.dart`: defaults `embedder` to `EmbedderUnavailable()`.
- `lib/ui/live_assist_page.dart`: uses `controller.takePicture()` every 200 ms; no bounding-box overlay.
- `lib/data/gallery_repository.dart`: solid SQLite schema with migrations, foreign keys, consent field.
- `lib/services/decision_engine.dart`: priority logic with cooldown; sensor outranks vision.
- `AndroidManifest.xml`: only `CAMERA` permission; missing Bluetooth and Internet.
- Environment: **Flutter/Dart SDK not installed**; Python broken (missing DLL); Node.js available. Tests cannot be executed locally in this session; they will be written for later execution.

## Functional Requirements

### FR-1: ESP32-CAM HTTP MJPEG Adapter
- Implement `Esp32CamSource` that connects to a configurable HTTP MJPEG endpoint.
- Validate the connection with a timeout.
- Parse multipart/x-mixed-replace streams to extract JPEG frames.
- Handle reconnection with exponential backoff.
- Emit frames as `Uint8List` through the existing `FrameSource.captureFrame()` contract (or a stream-based extension).
- Report clear errors for connection failures, timeouts, and malformed streams.

### FR-2: Bluetooth HC-05 Adapter
- Implement `BluetoothDeviceBridge` implementing `DeviceBridge`.
- Use `flutter_blue_plus` for BLE/Classic Bluetooth communication.
- Support device scanning, connection, disconnection, and reconnection.
- Parse incoming JSON telemetry lines using the existing `DeviceTelemetry.parse`.
- Send `VibrationCommand` JSON and wait for ACK with timeout.
- Implement stale-telemetry detection (no heartbeat within 3 s → link lost).
- Implement sequence-order validation for heartbeat IDs.

### FR-3: Android Permissions & Manifest
- Add `INTERNET`, `ACCESS_NETWORK_STATE` permissions.
- Add Bluetooth permissions appropriate for the target SDK: `BLUETOOTH`, `BLUETOOTH_ADMIN`, `BLUETOOTH_CONNECT`, `BLUETOOTH_SCAN`, `BLUETOOTH_ADVERTISE` (with `usesPermission` for SDK 31+).
- Add `uses-feature` for Bluetooth (not required).
- Set `minSdkVersion` appropriately for `flutter_blue_plus` (21+).

### FR-4: Frame Stream Pipeline
- Add a `Stream<CameraFrame>` to the `FrameSource` interface (backward-compatible extension).
- Implement `PhoneCameraSource` using `controller.startImageStream()` instead of `takePicture()`.
- Implement frame throttling (process every Nth frame) and a busy guard to prevent overlapping inference.
- Convert YUV420 to RGB efficiently for the model input.
- Keep capture and inference in separate zones.

### FR-5: Bounding-Box Overlay
- Implement a `CustomPainter` that draws detection boxes on top of the camera preview.
- Correctly map letterboxed model coordinates (0..640) to the preview widget coordinates, accounting for aspect ratio, letterbox padding, and rotation.
- Distinguish generic detections from enrolled-person/object recognitions by color.

### FR-6: Architecture & Dependency Injection
- Introduce a lightweight `ServiceLocator` (no external DI package) to centralize service instantiation.
- Move service creation out of `main.dart` into `app/app_services.dart`.
- Organize new files under `lib/features/` (device/camera, device/bluetooth, recognition/detection) while keeping existing files in place to avoid breaking imports.
- Add a feature-based router stub for future navigation.

### FR-7: Activity Logs & Privacy
- Extend `EventLogRecord` with all required categories: object_detected, obstacle_warning, person_recognized, object_recognized, camera_disconnected, bluetooth_disconnected, sensor_unavailable, ai_error.
- Add timestamp, label, confidence, distance, and system-status fields.
- Add a "clear history" and "disable logging" setting in the settings page.
- Ensure no camera frames or facial images are stored in logs.

### FR-8: Device Protocol Parser Hardening
- Add sequence-number validation (reject out-of-order or stale heartbeats).
- Add stale-telemetry protection in the bridge layer.
- Add ACK handling for vibration commands.
- Add command timeout and reconnection behavior.

### FR-9: Documentation
- Create `docs/TECHNICAL_AUDIT.md` with the audit table.
- Create `docs/SYSTEM_ARCHITECTURE.md`.
- Create `docs/HARDWARE_INTEGRATION.md` covering ESP32-CAM, STM32, HC-05, HC-SR04.
- Update `docs/DEVICE_PROTOCOL.md` with ACK and sequence validation.
- Create `docs/IMPLEMENTATION_STATUS.md`.

## Non-Functional Requirements
- **NFR-1 (Backward Compatibility)**: All existing tests continue to pass; no existing public API is removed.
- **NFR-2 (Privacy)**: No facial images or embeddings leave the device; logs store only metadata.
- **NFR-3 (Testability)**: Every new service has an interface and a mock/fake for testing.
- **NFR-4 (Error Handling)**: No silent exception swallowing; all errors are logged and surfaced.
- **NFR-5 (Honesty)**: All unimplemented hardware paths are clearly labeled; no fabricated test results.

## Constraints
- **Technical**: Flutter/Dart SDK is not installed in this environment; tests can be written but not executed. Python is broken; cannot run model export. No physical hardware available.
- **Business**: Must preserve working features; must not introduce mock implementations that look like production.
- **Dependencies**: Adding `flutter_blue_plus` for Bluetooth; `http` for ESP32-CAM stream (already transitive via `camera`).

## Assumptions
- ESP32-CAM firmware exposes an HTTP MJPEG stream at `http://<ip>:<port>/stream` (the most common AI-Thinker firmware output). The adapter will be configurable.
- HC-05 uses Serial Port Profile (SPP) over Bluetooth Classic; `flutter_blue_plus` supports BLE but Classic SPP may require `flutter_bluetooth_serial` on Android. The adapter will target `flutter_blue_plus` for BLE and document the SPP caveat.
- The existing `MockDeviceBridge` remains the default until a real device is paired.

## Acceptance Criteria

### AC-1: ESP32-CAM Adapter Implements HTTP MJPEG
- **Type**: `rule`
- **Given**: An ESP32-CAM MJPEG stream endpoint is configured.
- **When**: `Esp32CamSource.start()` is called.
- **Then**: The source connects, parses multipart frames, and `captureFrame()` returns non-empty JPEG bytes.
- **Pass Condition**: `Esp32CamSource` no longer throws `UnimplementedError`; it performs real HTTP requests and parses MJPEG frames.
- **Evidence**: Source code in `lib/features/device/camera/esp32_cam_source.dart`; unit test for MJPEG frame parsing.

### AC-2: Bluetooth Adapter Implements DeviceBridge
- **Type**: `rule`
- **Given**: A paired HC-05 device is available.
- **When**: `BluetoothDeviceBridge.connect()` is called.
- **Then**: The bridge connects, receives telemetry, and can send vibration commands.
- **Pass Condition**: `BluetoothDeviceBridge` implements `DeviceBridge` and uses `flutter_blue_plus`.
- **Evidence**: Source code in `lib/features/device/bluetooth/bluetooth_device_bridge.dart`.

### AC-3: Android Permissions Complete
- **Type**: `rule`
- **Given**: The Android manifest.
- **When**: Inspected.
- **Then**: It contains INTERNET, BLUETOOTH_CONNECT, BLUETOOTH_SCAN, and CAMERA permissions with correct SDK-level attributes.
- **Pass Condition**: All required permissions present with `android:minSdkVersion`/`maxSdkVersion` where applicable.
- **Evidence**: `android/app/src/main/AndroidManifest.xml`.

### AC-4: Frame Stream Uses Image Stream
- **Type**: `rule`
- **Given**: The Live Assist page is active.
- **When**: Assistance starts.
- **Then**: Frames are delivered via `startImageStream()`, not `takePicture()`, with throttling and a busy guard.
- **Pass Condition**: `PhoneCameraSource` exposes a `Stream<CameraFrame>` and `live_assist_page.dart` consumes it without calling `takePicture()` per frame.
- **Evidence**: Source code changes in `frame_source.dart` and `live_assist_page.dart`.

### AC-5: Bounding-Box Overlay Maps Correctly
- **Type**: `rule`
- **Given**: A detection with model coordinates.
- **When**: Rendered on the camera preview.
- **Then**: The box is positioned correctly accounting for letterbox padding and aspect ratio.
- **Pass Condition**: A `CustomPainter` overlays boxes on the preview; mapping logic tested with known letterbox transforms.
- **Evidence**: `lib/features/recognition/detection/detection_overlay.dart`; unit test for coordinate mapping.

### AC-6: Architecture Has Service Locator
- **Type**: `rule`
- **Given**: The application starts.
- **When**: Services are needed.
- **Then**: They are obtained from a central `ServiceLocator` rather than constructed inline.
- **Pass Condition**: `lib/app/service_locator.dart` exists and `main.dart` uses it.
- **Evidence**: Source code.

### AC-7: Activity Logs Support All Categories
- **Type**: `rule`
- **Given**: An event occurs.
- **When**: It is recorded.
- **Then**: The log contains the correct category, timestamp, label, confidence, and distance.
- **Pass Condition**: `EventLogRecord` and DB schema support all required categories; settings page has clear-history and disable-logging toggles.
- **Evidence**: Source code in `gallery_repository.dart` and `settings_page.dart`.

### AC-8: Protocol Parser Validates Sequence and Staleness
- **Type**: `rule`
- **Given**: Telemetry messages arrive.
- **When**: A message has an out-of-order heartbeat or is stale.
- **Then**: It is rejected or marked as stale.
- **Pass Condition**: Protocol parser rejects non-monotonic heartbeat IDs; bridge marks stale telemetry after 3 s.
- **Evidence**: Unit test in `device_protocol_test.dart`.

### AC-9: Documentation Delivered
- **Type**: `rule`
- **Given**: The docs directory.
- **When**: Inspected.
- **Then**: It contains TECHNICAL_AUDIT.md, SYSTEM_ARCHITECTURE.md, HARDWARE_INTEGRATION.md, IMPLEMENTATION_STATUS.md, and updated DEVICE_PROTOCOL.md.
- **Pass Condition**: All five files exist with substantive content.
- **Evidence**: File listing.

### AC-10: Backward Compatibility Preserved
- **Type**: `rubric`
- **Dimension**: Backward compatibility of existing public APIs
- **Scale**: 1-5
- **Anchors**: 1 = multiple breaking changes to existing imports; 3 = minor adjustments needed in existing tests; 5 = all existing tests and imports work unchanged
- **Pass Threshold**: >= 4
- **Evidence**: Existing test files still reference the same symbols.

## Open Questions
- [ ] Should `flutter_blue_plus` (BLE) or `flutter_bluetooth_serial` (Classic SPP) be used for HC-05? HC-05 is Classic SPP; `flutter_blue_plus` may not support it on all Android versions. **Decision pending user input.**
- [ ] What is the exact ESP32-CAM firmware endpoint (MJPEG stream vs. snapshot vs. WebSocket)? The adapter will default to MJPEG but should be configurable.
- [ ] Is there a target `minSdkVersion` constraint from the capstone requirements? Defaulting to 21 for `flutter_blue_plus`.
