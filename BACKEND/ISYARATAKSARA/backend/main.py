"""FastAPI model registry and mobile package distribution."""
import json
import os
from pathlib import Path

from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse

ROOT = Path(__file__).resolve().parents[1]
PACKAGE_DIR = Path(os.getenv("ISYARATAKSARA_PACKAGE_DIR", ROOT / "2_model_mobile/output/mobile_package"))
ZIP_PATH = Path(os.getenv("ISYARATAKSARA_PACKAGE_ZIP", ROOT / "2_model_mobile/output/mobile_package.zip"))
app = FastAPI(title="ISYARATAKSARA Model Registry", version="1.0.0")


@app.get("/api/v1/model/latest")
def latest_model():
    metadata_path = PACKAGE_DIR / "model_metadata.json"
    if not metadata_path.is_file():
        raise HTTPException(status_code=404, detail="Model metadata belum tersedia; jalankan training dan ekspor.")
    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    return {"version": metadata.get("version", "1.0.0"), "download_url": "/api/v1/model/download",
            "package": "mobile_package.zip", "metadata": metadata}


@app.get("/api/v1/model/download")
def download_model():
    if not ZIP_PATH.is_file():
        raise HTTPException(status_code=404, detail="Paket model belum tersedia; jalankan training dan ekspor.")
    return FileResponse(ZIP_PATH, media_type="application/zip", filename="mobile_package.zip")
