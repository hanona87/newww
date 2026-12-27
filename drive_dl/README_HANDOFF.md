# VisionAssist Flutter/Android Handoff — V4

## Status boundary
This file is an AI integration contract, not a Flutter application implementation. No Android app, live camera transport, HC-05 link, OS TTS execution, or haptic test is delivered by this notebook.

## Fixed architecture
ESP32-CAM → Wi-Fi image frame → Android app → detector and optional enrolled recognition → Android OS TTS.
Independently, HC-SR04 → STM32F411CEU6 → HC-05 → Android; the STM32 also controls the coin vibration motor. HC-05 carries control/sensor messages, never video. The STM32 does not run YOLO.

## Model, tracking and preprocessing
Load only artifacts listed in `package_manifest.json`, whose `model_version_id` equals the model version in the handoff contract. For ONNX/TFLite, use actual tensor metadata and `configs/letterbox_contract.json`; do not assume equal layout/normalization. Detector output uses the class IDs in `configs/classes.json`; map boxes to original frame coordinates before cropping.
Use Android-side temporal tracking to assign stable per-track IDs, then pass the same detection crop/person box to the corresponding embedding matcher. A single still-image track invocation is not evidence of stable tracking.

## Recognition and deletion
People recognition requires one face associated with the selected person box; ambiguous/multiple faces are rejected. Object matching requires a user-provided bounding crop. Unknown or low-similarity identities are not accepted. Galleries/metadata/photos remain local and are excluded from this package.

Real-user enrollment (consented face/object capture, names and gallery creation) happens in the mobile app. The notebook only evaluates separately consented team research images; no raw user photos or identity embeddings are published in this ZIP.

Identity deletion removes the local gallery vector, metadata row and source files within the configured enrollment directory when the caller explicitly requests it. Drive/cloud deletion is not guaranteed secure physical erasure; use provider-approved retention/deletion procedures and encryption. Do not promise secure erasure on flash storage.

## Error, safety and performance
Surface missing camera/model/Bluetooth/sensor failures explicitly; never fabricate detections. Independent distance alerts outrank AI output. The detector is not a certified mobility aid and must not be used as the sole navigation or road-crossing safety mechanism. Android/device and end-to-end latency are NOT TESTED.
