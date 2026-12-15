"""CITrackastra download helper. Copyright 2026 Cellular Imaging, Amsterdam UMC. See Trackastra-LICENSE."""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import tempfile
import urllib.request
import zipfile
from pathlib import Path

MODELS = {
    "general_2d": {"dimensions": [2], "release": "v0.3.0"},
    "ctc": {"dimensions": [2], "release": "v0.3.0"},
    "general_2d_w_SAM2_features": {"dimensions": [2], "release": "v0.5.0"},
}
BASE_URL = "https://github.com/weigertlab/trackastra-models/releases/download"
SAM2_REPO = "facebook/sam2.1-hiera-base-plus"
SAM2_REVISION = "b7320756a13354e7530a63935656d35b2f91a290"
SAM2_FILE = "sam2.1_hiera_base_plus.pt"


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def verify_model(folder):
    folder = Path(folder)
    for name in ("config.yaml", "train_config.yaml", "model.pt"):
        if not (folder / name).is_file():
            raise FileNotFoundError(f"Incomplete local model: {folder / name}. Run tools/download_models.py.")
    manifest_path = folder / "download.json"
    if not manifest_path.is_file():
        raise FileNotFoundError(f"Missing model integrity manifest: {manifest_path}")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    for name, expected in manifest["files"].items():
        if sha256(folder / name) != expected:
            raise ValueError(f"Model checksum mismatch: {folder / name}")
    return manifest


def download_model(name, directory):
    spec = MODELS[name]
    directory = Path(directory).resolve()
    directory.mkdir(parents=True, exist_ok=True)
    destination = directory / name
    if destination.exists():
        return verify_model(destination)
    url = f"{BASE_URL}/{spec['release']}/{name}.zip"
    with tempfile.TemporaryDirectory(prefix=".download-", dir=directory) as temporary:
        temporary = Path(temporary)
        archive = temporary / "model.zip"
        with urllib.request.urlopen(url, timeout=120) as response, archive.open("wb") as target:
            shutil.copyfileobj(response, target)
        if sha256(archive)!=CHECKSUMS[name]:
            raise ValueError(f"Unexpected checkpoint archive for {name}")
        extracted = temporary / "extracted"
        with zipfile.ZipFile(archive) as source:
            for member in source.infolist():
                target = (extracted / member.filename).resolve()
                if not target.is_relative_to(extracted.resolve()) or (member.external_attr >> 16) & 0o170000 == 0o120000:
                    raise ValueError("Unsafe path in upstream model archive")
            source.extractall(extracted)
        folder = extracted / name
        files = {p.relative_to(folder).as_posix(): sha256(p) for p in sorted(folder.rglob("*")) if p.is_file()}
        manifest = {"name": name, "url": url, "archive_sha256": sha256(archive), "release": spec["release"], "files": files,
                    "license": "BSD-3-Clause (upstream Trackastra); see NOTICE.md"}
        (folder / "download.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
        verify_model(folder)
        folder.rename(destination)
    return manifest



if __name__=="__main__":
    import sys
    CHECKSUMS={"general_2d":"35cefd8634860d1dd43bcdcbdef7ae0caa24445f19bcfd35ec6b19039f2cd876",
               "ctc":"2ede08481b2e1f4ea23a41dd3001e2151ecbce7d978be9829ad230f0a60aea0e"}
    for name,digest in CHECKSUMS.items():
        if download_model(name, Path(sys.argv[1]))["archive_sha256"]!=digest:
            raise ValueError(f"Wrong archive for {name}")
        print("Verified",name)
