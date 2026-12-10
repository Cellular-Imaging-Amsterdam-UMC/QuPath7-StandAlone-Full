"""Run the bundled CI DL Spotiflow backend without fetching model assets."""

import hashlib
import importlib.util
import os
from pathlib import Path
import shutil
import sys
import tempfile
from zipfile import ZipFile

import numpy as np


def zip_inventory(folders):
    results = {}
    for folder in folders:
        for path in sorted(folder.glob("*.zip")):
            stat = path.stat()
            with path.open("rb") as stream:
                checksum = hashlib.file_digest(stream, "sha256").hexdigest()
            results[path.resolve()] = (stat.st_size, stat.st_mtime_ns, checksum)
    return results


def main(root):
    cache = root / "models" / "spotiflow"
    model = cache / "models" / "general"
    folders = {cache, cache / "models", Path.home() / ".spotiflow" / "models"}
    for key in ("SPOTIFLOW_LOCAL_MODELS_PATH", "SPOTIFLOW_CACHE_DIR"):
        if os.environ.get(key):
            reported = Path(os.environ[key])
            folders.update((reported, reported / "models"))
    before = zip_inventory(folders)
    bundles = list((root / "QuPathExtensions" / "extensions").glob("qupath-ci-dl-segmentation-*.jar"))
    if len(bundles) != 1:
        raise RuntimeError("Expected one installed CI DL Segmentation JAR.")

    attempted = []

    def offline(event, args):
        if event in {"socket.connect", "socket.getaddrinfo", "http.client.connect"}:
            attempted.append(event)
            raise RuntimeError(f"Spotiflow tried to access the network during the offline test ({event}).")

    sys.addaudithook(offline)
    try:
        with tempfile.TemporaryDirectory(prefix="qupath-spotiflow-diagnostics-") as directory, ZipFile(bundles[0]) as bundle:
            work = Path(directory)
            script = work / "backend.py"
            script.write_bytes(bundle.read("qupath/ext/cidl/backend.py"))
            module = importlib.util.spec_from_file_location("ci_spotiflow_diagnostics", script)
            backend = importlib.util.module_from_spec(module)
            module.loader.exec_module(backend)
            test_cache = cache
            if any(cache.rglob("*.zip")):
                test_cache = work / "zip-free-model-cache"
                shutil.copytree(model, test_cache / "models" / "general", ignore=shutil.ignore_patterns("*.zip"))
            test_model = test_cache / "models" / "general"
            os.environ["SPOTIFLOW_LOCAL_MODELS_PATH"] = str(test_cache)
            os.environ["SPOTIFLOW_CACHE_DIR"] = str(test_cache)
            selected = backend.local_spotiflow_model("general")
            if selected is None or selected.resolve() != test_model.resolve():
                raise RuntimeError(f"Spotiflow resolved {selected}; expected {test_model}.")
            try:
                backend.spotiflow_model({"model": "qupath-diagnostics-nonexistent-local-model", "task": "predict"}, "cpu")
            except FileNotFoundError:
                pass
            else:
                raise RuntimeError("Spotiflow did not reject a missing local model.")

            side = 192
            y, x = np.indices((side, side), dtype=np.float32)
            image = np.full((side, side), 20, dtype="<f4")
            for xx, yy in [(36, 45), (116, 35), (70, 95), (140, 124), (46, 147)]:
                image += 600 * np.exp(-((x - xx) ** 2 + (y - yy) ** 2) / 8)
            pixels = work / "patch.f32"
            image.tofile(pixels)
            output = work / "spots.tsv"
            config = {"task": "predict", "model": "general", "min_distance": 3, "exclude_border": False,
                      "patches": [{"image": str(pixels), "target": str(output), "width": side,
                                   "height": side, "channels": 1}]}
            device = backend.select_device("auto")
            backend.predict_spotiflow(config, device)
            spots = [line for line in output.read_text(encoding="utf-8").splitlines() if line.strip()]
            if any(test_cache.rglob("*.zip")):
                raise RuntimeError("Spotiflow created a ZIP in the tested model cache.")
            tested_installed_cache = test_cache == cache
    finally:
        after = zip_inventory(folders)
        differences = sorted(str(path) for path in before.keys() | after.keys()
                             if before.get(path) != after.get(path))
        if differences:
            raise RuntimeError("Spotiflow ZIPs changed during prediction:\n" + "\n".join(differences))
        if attempted:
            raise RuntimeError("Spotiflow attempted network access: " + ", ".join(sorted(set(attempted))))

    location = "the installed" if tested_installed_cache else "a temporary"
    print(f"[PASS] CI DL Spotiflow predicted {len(spots)} spot(s) on {device} in {location} model cache with zero ZIPs.")
    print("[PASS] A missing local model failed without a download attempt.")
    print(f"[PASS] No network calls. Verified {len(before)} model ZIP(s) unchanged.")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
