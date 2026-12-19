#!/usr/bin/env python3
"""Import a parity-verified notebook TFLite artifact into the Flutter app."""

from __future__ import annotations

import argparse
import hashlib
import json
import zipfile
from pathlib import Path
from typing import Any


MODEL_MEMBER = "models/yolo/best.tflite"
CLASSES_MEMBER = "configs/classes.json"
DECISION_MEMBER = "configs/decision_engine.json"
LETTERBOX_MEMBER = "configs/letterbox_contract.json"
PHRASES_MEMBER = "configs/phrases_ar_en.json"
MAX_MODEL_BYTES = 512 * 1024 * 1024


def _read_json(archive: zipfile.ZipFile, member: str) -> Any:
    try:
        return json.loads(archive.read(member))
    except KeyError as error:
        raise ValueError(f"AI package is missing {member}") from error
    except json.JSONDecodeError as error:
        raise ValueError(f"AI package contains invalid JSON in {member}") from error


def load_verified_tflite(package_path: Path) -> tuple[bytes, dict[str, Any]]:
    with zipfile.ZipFile(package_path) as archive:
        package_manifest = _read_json(archive, "package_manifest.json")
        tflite_records = [
            item
            for item in package_manifest.get("model_files", [])
            if item.get("archive_path") == MODEL_MEMBER
        ]
        if len(tflite_records) != 1:
            raise ValueError("AI package must list exactly one versioned TFLite detector.")
        expected_hash = tflite_records[0].get("sha256")
        if not isinstance(expected_hash, str) or len(expected_hash) != 64:
            raise ValueError("AI package has no valid SHA-256 for the TFLite model.")

        model_info = archive.getinfo(MODEL_MEMBER)
        if model_info.file_size <= 0 or model_info.file_size > MAX_MODEL_BYTES:
            raise ValueError("TFLite model size is empty or exceeds the 512 MiB import limit.")
        model_bytes = archive.read(MODEL_MEMBER)
        actual_hash = hashlib.sha256(model_bytes).hexdigest()
        if actual_hash != expected_hash:
            raise ValueError("TFLite model SHA-256 does not match package_manifest.json.")

        parity = package_manifest.get("export_parity", {}).get("tflite", {})
        if parity.get("status") != "PASS":
            raise ValueError("TFLite export must pass independent runtime parity before app import.")
        input_details = parity.get("runtime_metadata", {}).get("inputs", [])
        if len(input_details) != 1:
            raise ValueError("TFLite parity metadata must contain exactly one input.")
        input_shape = input_details[0].get("shape")
        input_dtype = input_details[0].get("dtype", "")
        layout = parity.get("layout")
        if (
            not isinstance(input_shape, list)
            or len(input_shape) != 4
            or input_shape[0] != 1
            or not isinstance(input_dtype, str)
            or "float32" not in input_dtype.lower()
            or layout != "NHWC"
            or input_shape[-1] != 3
            or input_shape[1] != input_shape[2]
        ):
            raise ValueError(
                "The Flutter build requires a batch-1, float32, square NHWC RGB TFLite input."
            )

        records = {
            entry.get("archive_path"): entry.get("sha256")
            for entry in package_manifest.get("files", [])
        }
        for member in (
            CLASSES_MEMBER,
            DECISION_MEMBER,
            LETTERBOX_MEMBER,
            PHRASES_MEMBER,
        ):
            expected = records.get(member)
            if not isinstance(expected, str) or hashlib.sha256(archive.read(member)).hexdigest() != expected:
                raise ValueError(f"AI package is missing or has a hash mismatch for {member}.")

        classes = _read_json(archive, CLASSES_MEMBER)
        if not isinstance(classes, list) or not classes:
            raise ValueError("Class configuration must be a non-empty list.")
        ordered_classes = sorted(classes, key=lambda item: item.get("class_id", -1))
        if [item.get("class_id") for item in ordered_classes] != list(range(len(ordered_classes))):
            raise ValueError("Class IDs must be contiguous and begin at zero.")
        class_names = [item.get("name") for item in ordered_classes]
        class_names_en = [item.get("name_en", name) for item, name in zip(ordered_classes, class_names)]
        class_names_ar = [item.get("name_ar") for item in ordered_classes]
        if any(not isinstance(name, str) or not name.strip() for name in class_names):
            raise ValueError("Every class must have a non-empty name.")
        if any(not isinstance(name, str) or not name.strip() for name in class_names_en + class_names_ar):
            raise ValueError("Every class must have English and Arabic names.")
        if len(set(class_names)) != len(class_names):
            raise ValueError("Class names must be unique.")

        decision = _read_json(archive, DECISION_MEMBER)
        letterbox = _read_json(archive, LETTERBOX_MEMBER)
        phrases = _read_json(archive, PHRASES_MEMBER)
        confidence = decision.get("confidence_min")
        max_detections = decision.get("max_detections", 20)
        nms_iou = letterbox.get("nms", {}).get("app_iou_threshold")
        input_size = input_shape[1]
        if (
            not isinstance(confidence, (int, float))
            or not 0 <= confidence <= 1
            or not isinstance(nms_iou, (int, float))
            or not 0 <= nms_iou <= 1
            or not isinstance(max_detections, int)
            or not 1 <= max_detections <= 300
            or letterbox.get("imgsz") != input_size
        ):
            raise ValueError("Model thresholds or letterbox size do not match the TFLite input.")
        if (
            letterbox.get("stride") != 32
            or letterbox.get("pad_value") != 114
            or letterbox.get("scaleup") is not True
            or letterbox.get("auto") is not False
            or letterbox.get("center") is not True
            or letterbox.get("color_order") != "RGB"
        ):
            raise ValueError("Letterbox contract does not match the app's RGB/stride/pad contract.")
        phrase_events = phrases.get("events")
        if not isinstance(phrase_events, dict) or not phrase_events:
            raise ValueError("Phrase configuration must contain bilingual events.")
        for event, translations in phrase_events.items():
            if (
                not isinstance(translations, dict)
                or not isinstance(translations.get("en"), str)
                or not isinstance(translations.get("ar"), str)
            ):
                raise ValueError(f"Phrase event {event!r} must include English and Arabic.")
        phrase_events.setdefault(
            "class_detected",
            {"en": "{label} ahead.", "ar": "{label_ar} أمامك."},
        )
        phrase_classes = {
            name.lower(): {"en": name_en, "ar": name_ar}
            for name, name_en, name_ar in zip(class_names, class_names_en, class_names_ar)
        }

        app_manifest = {
            "schema_version": 1,
            "status": "ready",
            "model_asset": "assets/models/best.tflite",
            "sha256": actual_hash,
            "input_size": input_size,
            "layout": layout,
            "class_names": class_names_en,
            "class_names_ar": class_names_ar,
            "confidence_threshold": float(confidence),
            "nms_iou": float(nms_iou),
            "max_detections": max_detections,
            "letterbox_contract": letterbox,
            "phrases": {"events": phrase_events, "classes": phrase_classes},
            "source_model_version": package_manifest.get("model_version_id"),
            "source_parity": "PASS",
        }
        return model_bytes, app_manifest


def import_artifacts(package_path: Path, app_dir: Path, replace: bool = False) -> Path:
    model_bytes, app_manifest = load_verified_tflite(package_path)
    assets_dir = app_dir / "assets" / "models"
    model_path = assets_dir / "best.tflite"
    manifest_path = assets_dir / "model_manifest.json"
    if model_path.exists() and not replace:
        existing_hash = hashlib.sha256(model_path.read_bytes()).hexdigest()
        if existing_hash != app_manifest["sha256"]:
            raise FileExistsError(
                f"{model_path} already contains a different model; pass --replace to replace it."
            )
    assets_dir.mkdir(parents=True, exist_ok=True)
    if not model_path.exists() or hashlib.sha256(model_path.read_bytes()).hexdigest() != app_manifest["sha256"]:
        temporary_model = model_path.with_suffix(".tflite.tmp")
        temporary_model.write_bytes(model_bytes)
        temporary_model.replace(model_path)
    temporary_manifest = manifest_path.with_suffix(".json.tmp")
    temporary_manifest.write_text(json.dumps(app_manifest, indent=2) + "\n", encoding="utf-8")
    temporary_manifest.replace(manifest_path)
    return manifest_path


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path, help="Parity-verified VisionAssist AI artifact ZIP.")
    parser.add_argument(
        "--app-dir",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "app",
        help="Flutter application directory (default: repository app/).",
    )
    parser.add_argument(
        "--replace",
        action="store_true",
        help="Replace a different detector already installed in app/assets/models/.",
    )
    args = parser.parse_args()
    result = import_artifacts(args.package, args.app_dir, replace=args.replace)
    print(f"Imported verified model and manifest: {result}")


if __name__ == "__main__":
    main()
