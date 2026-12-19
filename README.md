# VisionAssist

VisionAssist is a local-first accessibility prototype with a YOLO training/export notebook and a Flutter application for Android and web.

## Run the Flutter app

```sh
cd app
flutter pub get
dart run sqflite_common_ffi_web:setup
flutter test
flutter build web
```

For Android, install the Android SDK and run `flutter build apk`.

The app includes local SQLite enrollment storage, consent-gated image enrollment, Arabic/English TTS, camera preview, a TFLite model loader, local consented gallery ZIP import, and a protocol-tested `MockDeviceBridge`. It does not contain model weights or connect to physical hardware yet. The Live Assist screen reports missing artifacts rather than generating placeholder detections.

To install a final notebook package after its TFLite export passes independent parity:

```sh
python3 tools/import_ai_artifacts.py /path/to/VisionAssist_AI_Artifacts_v4.zip
```

The importer verifies the package hashes, class map, input metadata, and TFLite parity result before writing the model and manifest into `app/assets/models/`.

Private version-2 gallery packs are imported separately from the Library screen;
see [app/README.md](./app/README.md#import-a-private-gallery-pack) for the local
consent and compatibility requirements.

## Current evidence boundary

- The notebook contains recorded COCO experiments, but its source data and weights are stored outside this repository in a Colab Drive path.
- No consented recognition images or test identities are supplied.
- No ESP32-CAM, STM32F411, HC-SR04, or HC-05 hardware is attached.
- Notebook export/runtime parity, recognition accuracy, hardware calibration, and end-to-end response time must be rerun or measured before claiming completion.
- This prototype is not a certified mobility aid and must not be used as the sole navigation or road-crossing safety mechanism.

See [app/README.md](./app/README.md) and [docs/DEVICE_PROTOCOL.md](./docs/DEVICE_PROTOCOL.md) for implementation and integration details.
