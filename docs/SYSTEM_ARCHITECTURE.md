# VisionAssist System Architecture

This document describes the structure of the Flutter application under `app/`.
It reflects the code as it exists in this repository. Where a capability depends
on hardware, model artifacts, or an SDK that is not present, that is stated
explicitly rather than implied.

## 1. Layering

```
app/lib/
├── main.dart                 Bootstrap: builds ServiceLocator, then the app.
├── app/
│   └── service_locator.dart   Assembles AppServices once at startup.
├── core/                      (reserved; shared primitives)
├── ai/                        Model-agnostic AI contracts
│   ├── frame_source.dart       FrameSource + StreamingFrameSource + PhoneCameraSource
│   ├── gallery_matcher.dart    Embedder contract + cosine matcher
│   └── letterbox.dart          Letterbox contract/transform
├── data/
│   └── gallery_repository.dart GalleryRepository + Sqflite/InMemory impls
├── models/
│   ├── app_settings.dart       Typed, validated settings + JSON codec
│   └── gallery_entry.dart      GalleryEvent/EventCategory/TestRun/Embedding
├── services/
│   ├── app_services.dart       The dependency graph (plain constructor)
│   ├── decision_engine.dart    Priority + cooldown + localized decisions
│   ├── device_bridge.dart      DeviceBridge contract, Mock, protocol + guard
│   ├── model_loader.dart       TFLite/LiteRT detector load + decode + NMS glue
│   ├── non_max_suppression.dart Pure IoU + NMS
│   ├── speech_service.dart     FlutterTts wrapper (ar/en)
│   ├── speech_scheduler.dart   Debounce/queue around speech + device
│   └── phrase_catalog.dart     Localized phrase rendering
├── features/
│   ├── recognition/detection/detection_overlay.dart  Box overlay + mapping
│   └── device/
│       ├── camera/esp32_cam_source.dart       HTTP MJPEG StreamingFrameSource
│       ├── camera/mjpeg_stream_parser.dart    Pure JPEG-marker frame splitter
│       └── bluetooth/bluetooth_device_bridge.dart  DeviceBridge over a transport
└── ui/                        Screens + AppStrings
```

## 2. Dependency injection

There is intentionally **no third-party DI package**. The graph is small and is
modelled explicitly by `AppServices`:

`ServiceLocator.initialize()` opens the database, loads `AppSettings`, loads the
phrase catalog, builds `FlutterSpeechService`, and constructs `AppServices`. It
is awaited by `VisionAssistBootstrap` in `main.dart` via a `FutureBuilder`, which
shows an explicit loading and error state (with retry) instead of constructing
services inline. Widgets receive services through constructors.

`scheduler` is derived inside `AppServices` from `speech` + `deviceBridge`, so
the two feedback channels stay consistent.

## 3. Screens (organization)

| Screen | File | Purpose |
|---|---|---|
| Onboarding | `ui/onboarding_page.dart` | First-run privacy + camera-permission context |
| Live Assist | `ui/live_assist_page.dart` | Camera preview, detections, overlay, live decisions |
| Enrollment | `ui/enrollment_page.dart` | Add a person/object with consent, build embedding |
| Library | `ui/library_page.dart` | Browse/search enrolled entities |
| Test Lab | `ui/test_lab_page.dart` | Mock-device + model evaluation harness |
| Activity / Logs | `ui/logs_page.dart` | Event history + test runs, export, filter |
| Settings | `ui/settings_page.dart` | Accessibility, AI thresholds, device, privacy |

All user-visible strings are in `ui/app_strings.dart` (Arabic/English); the shell
applies `Directionality` from the active language.

## 4. Frame pipeline

1. A `FrameSource` produces a JPEG-encoded frame. `PhoneCameraSource` uses the
   `camera` plugin (`takePicture()`); `Esp32CamSource` implements the same
   interface over HTTP MJPEG (`StreamingFrameSource.frames`).
2. `ModelLoader`/`LoadedDetector.detect()` decodes the JPEG, letterboxes it to
   the model contract (`imgsz=640`, `stride=32`, `pad=114`, NHWC float32 [0,1]),
   runs the interpreter, decodes candidate boxes, and applies pure NMS.
3. Detections are translated into `OverlayBox`es; `mapSourceRectToPreview`
   converts source-image coordinates to preview-widget coordinates (rotation and
   mirroring are parameters that must be verified per platform).
4. The `DecisionEngine` combines sensor distance and detections into a single
   prioritized, cooldown-limited, localized decision.

## 5. Decision + feedback

- Sensor (ultrasonic) warnings outrank vision results.
- `SpeechScheduler` debounces announcements and mirrors critical/warning
  decisions to the `DeviceBridge` as bounded `VibrationCommand`s.
- The phone never claims the external actuator fired without a firmware `ack`.

## 6. Persistence & privacy

`SqfliteGalleryRepository` (schema v3) stores: enrolled entities, enrollment
images, gallery embeddings, settings KV, `event_logs` (with `distance_cm` and
`status`), test runs, and the single installed AI artifact. Foreign keys cascade
on entity deletion. Activity rows never contain images, face crops, embeddings,
or enrolled names. `InMemoryGalleryRepository` mirrors the contract for tests.

## 7. Verification status

See `docs/IMPLEMENTATION_STATUS.md` for a per-component status and the list of
things that are written but not yet executed or verified on hardware.
