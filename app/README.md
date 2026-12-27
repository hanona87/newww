# VisionAssist Flutter app

Cross-platform Android/web shell for the VisionAssist prototype.

## Setup

```sh
flutter pub get
dart run sqflite_common_ffi_web:setup
flutter test
flutter build web
```

`sqflite_common_ffi_web:setup` generates the SQLite WASM runtime and worker required by browsers. Keep those generated files with the application.

## Implemented here

- SQLite-backed local gallery for Android and web.
- Person enrollment requires an explicit local-use consent checkbox. Photos are kept as SQLite BLOBs; there is no upload path.
- Library imports consented gallery ZIPs locally, including the notebook's version-2 people/object indexes and float32 NumPy embeddings. A matching embedder is still required before those vectors can be used for recognition.
- Arabic/English UI phrases and OS text-to-speech.
- Local camera preview and a bounded TFLite YOLO loader/inference path using the 640-pixel letterbox contract.
- `MockDeviceBridge`, HC-05 line framing/parser, sensor warning decision logic, and a clearly marked simulation Test Lab.
- Android/web packaging scaffold.

## Required external artifacts

There are no model weights in this repository. Add a notebook artifact package only after TFLite runtime parity passes:

```sh
python3 ../tools/import_ai_artifacts.py /path/to/VisionAssist_AI_Artifacts_v4.zip
```

The importer requires a current `models/yolo/best.tflite`, class list, decision thresholds, letterbox configuration, SHA-256 metadata, and an independent `PASS` parity record. The resulting `assets/models/model_manifest.json` is checked by the app at load time.

InsightFace/OpenCLIP embeddings and recognition thresholds also require consented images and held-out session splits. Until those models and galleries are delivered, the app stores enrollment photos locally but does not claim or fabricate recognition.

## Import a private gallery pack

The notebook deliberately excludes private gallery files from the public AI-model
ZIP. Create a separate ZIP containing `gallery/people/` and/or
`gallery/objects/`, including each version-2 `gallery_index.json` and referenced
`.npy` vectors. In Library choose **Import consented gallery ZIP** and confirm
permission. The app validates paths, dimensions, finite float32 values, and
cosine metadata, then stores vectors and any included thumbnails locally without
extracting archive paths. Existing identities are never overwritten.

The imported `embedding_model` ID must exactly match a future on-device embedder
before matching is enabled. No compatible embedder currently ships with this
repository; import therefore stores private gallery data but does not claim
recognition is operational.

## Hardware boundary

The deployed composition root uses `MockDeviceBridge`. The ESP32-CAM MJPEG
adapter is implemented and selectable in Live Assist under Settings → Camera
source, but has not been run against hardware. A real HC-05 transport, STM32
vibration commands, and device latency measurements are not implemented or
tested without the physical boards. Web builds remain in mock mode because
browsers do not provide the HC-05 Bluetooth SPP transport.

See [../docs/DEVICE_PROTOCOL.md](../docs/DEVICE_PROTOCOL.md) for the mock protocol contract.
