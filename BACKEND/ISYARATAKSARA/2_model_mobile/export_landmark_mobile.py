"""Train and export the Android landmark-only BISINDO classifier.

The research model uses 126 landmarks plus 18 image descriptors. Android's
MediaPipe channel currently exports landmarks only, so the mobile artifact must
be trained on the same 126-column input instead of zero-padding image features.
Run with the project's virtualenv after train_export.py has produced the CSV.
"""
from __future__ import annotations

import json
import shutil
import zipfile
from pathlib import Path

import numpy as np
import pandas as pd
import sklearn
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split
from sklearn.metrics import accuracy_score
from skl2onnx import convert_sklearn
from skl2onnx.common.data_types import FloatTensorType
import onnxruntime as ort

HERE = Path(__file__).resolve().parent
OUT = HERE / "output"
PACKAGE = OUT / "mobile_package"
CSV = OUT / "dataset_fitur_bisindo.csv"
SOURCE_META = OUT / "model_metadata.json"

df = pd.read_csv(CSV)
feature_names = [c for c in df.columns if c != "label"][:126]
if len(feature_names) != 126:
    raise ValueError(f"Expected 126 landmark columns, got {len(feature_names)}")
X = df[feature_names].to_numpy(dtype=np.float32)
y = df["label"].astype(str).to_numpy()
X_train, X_test, y_train, y_test = train_test_split(
    X, y, test_size=0.2, stratify=y, random_state=42
)
model = RandomForestClassifier(
    n_estimators=100, max_depth=20, min_samples_split=2,
    random_state=42, n_jobs=-1,
).fit(X_train, y_train)
accuracy = float(accuracy_score(y_test, model.predict(X_test)))
labels = [str(c) for c in model.classes_]

PACKAGE.mkdir(parents=True, exist_ok=True)
onnx = convert_sklearn(
    model, initial_types=[("input", FloatTensorType([None, 126]))],
    options={id(model): {"zipmap": False}}, target_opset=15,
)
onnx_path = PACKAGE / "rf_bisindo_model.onnx"
onnx_path.write_bytes(onnx.SerializeToString())
session = ort.InferenceSession(str(onnx_path), providers=["CPUExecutionProvider"])
outputs = [o.name for o in session.get_outputs()]
onnx_labels, _ = session.run(outputs, {"input": X_test})
if not np.array_equal(np.asarray(onnx_labels).astype(str), model.predict(X_test)):
    raise RuntimeError("ONNX class indices differ from scikit-learn labels")

metadata = json.loads(SOURCE_META.read_text(encoding="utf-8"))
metadata.update({
    "version": "2.0.0-landmarks",
    "labels": labels,
    "n_features": 126,
    "feature_names": feature_names,
    "feature_groups": {"landmarks": feature_names},
    "feature_layout": "126 landmark [tangan-1 | tangan-2]; tangan-1 paling kiri",
    "input_name": "input",
    "probability_output": outputs[1],
    "test_accuracy_mobile_landmarks": round(accuracy, 4),
    "sklearn_version": sklearn.__version__,
    "mobile_notes": [
        "Model mobile dilatih hanya dengan 126 landmark, sesuai input MediaPipe Android.",
        "Urutkan maksimal dua tangan berdasarkan x wrist mentah kiri-ke-kanan.",
        "Kamera depan memakai buffer sensor tanpa mirror agar orientasi sama dengan citra training.",
    ],
})
for path in (OUT / "model_metadata.json", PACKAGE / "model_metadata.json"):
    path.write_text(json.dumps(metadata, indent=2), encoding="utf-8")

zip_path = OUT / "mobile_package.zip"
with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as archive:
    for path in PACKAGE.iterdir():
        if path.is_file():
            archive.write(path, path.name)
print(f"Exported {onnx_path} ({onnx_path.stat().st_size} bytes), accuracy={accuracy:.4f}")
