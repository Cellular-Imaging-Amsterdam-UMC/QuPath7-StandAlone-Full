"""Make an isolated Docker context from a checked-out or published CI release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import urllib.request
from zipfile import ZipFile

EXTENSIONS = {"analysis", "confluence", "deconvolve", "dl-segmentation", "drift-correction",
              "hcs-ome-zarr", "object-classifier", "pixel-classifier", "spectral-unmixing",
              "tools", "trackastra", "workflow"}
JAR = re.compile(r"qupath-ci-([a-z-]+)-([0-9]+\.[0-9]+\.[0-9]+)\.jar")
HERE = Path(__file__).resolve().parent
ORG = "https://github.com/Cellular-Imaging-Amsterdam-UMC"


def stage(manifest, overrides, fetch, dest):
    files = json.loads(manifest.read_text(encoding="utf-8-sig"))["extensions"]["jars"]
    jars = {}
    for item in files:
        path = Path(item["path"])
        match = JAR.fullmatch(path.name)
        if not match or match[1] not in EXTENSIONS or path.parent != Path("QuPathExtensions/extensions"):
            continue
        if match[1] in jars:
            raise ValueError(f"Duplicate JAR in manifest for {match[1]}")
        jars[match[1]] = (path, item)
    for jar in overrides:
        match = JAR.fullmatch(jar.name)
        if not match or match[1] not in EXTENSIONS or not jar.is_file():
            raise ValueError(f"Expected a local CI extension JAR, received {jar}")
        jars[match[1]] = (jar, None)
    if EXTENSIONS - jars.keys():
        raise ValueError(f"Missing extensions: {sorted(EXTENSIONS - jars.keys())}")
    dest.mkdir(parents=True, exist_ok=False)
    target = dest / "QuPathExtensions/extensions"
    target.mkdir(parents=True)
    for name, (path, item) in sorted(jars.items()):
        version = JAR.fullmatch(path.name)[2]
        out = target / path.name
        if item is None:
            shutil.copyfile(path, out)
        elif fetch:
            url = f"{ORG}/qupath-ci-{name}/releases/download/v{version}/{path.name}"
            with urllib.request.urlopen(url, timeout=90) as stream, out.open("xb") as file:
                shutil.copyfileobj(stream, file)
        else:
            shutil.copyfile(manifest.parent / path, out)
        sha = hashlib.sha256(out.read_bytes()).hexdigest()
        if item and (sha.lower() != item["sha256"].lower() or out.stat().st_size != item["bytes"]):
            raise ValueError(f"{path.name} differs from manifest. Use an explicit --jar for a trusted development build.")
        with ZipFile(out) as archive:
            if bad := archive.testzip():
                raise ValueError(f"Damaged entry in {path.name}: {bad}")
        print(out.name, sha, "(local override)" if item is None else "(verified)")
    (dest / "docker").mkdir()
    for name in ("Dockerfile", "Dockerfile.dockerignore", "qupath-ci", "smoke.py", "requirements.lock", "models.lock"):
        shutil.copyfile(HERE / name, dest / "docker" / name)
    shutil.copyfile(HERE.parent / "compose.yaml", dest / "compose.yaml")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, help="New directory for the build context")
    parser.add_argument("--manifest", type=Path, default=HERE.parent / "manifest.json")
    parser.add_argument("--fetch", action="store_true", help="Download the manifest versions from GitHub Releases")
    parser.add_argument("--jar", type=Path, action="append", default=[], help="Use this trusted development JAR instead")
    args = parser.parse_args()
    stage(args.manifest, args.jar, args.fetch, args.destination)
