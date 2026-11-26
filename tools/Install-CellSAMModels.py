"""Install the official CellSAM 1.2 archive into the portable model directory."""

import argparse
import hashlib
from pathlib import Path
import shutil
import tarfile
import tempfile

REPO = "vanvalenlab/cellsam"
REVISION = "3a2e42cab75a0eb50b9d3c04889a8ea1cdd73904"
ARCHIVE = "cellsam-models_v1.2.tar.gz"
ARCHIVE_SHA256 = "e934da767123e4508c09e3233aad440af4c650f29565196ff6b59f1e49dd08c5"
CHECKPOINTS = {"cellsam_general.pt", "cellsam_extra.pt"}


def install(archive: Path, destination: Path) -> None:
    with archive.open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != ARCHIVE_SHA256:
            raise ValueError(f"{archive} does not match the official CellSAM 1.2 archive checksum.")
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".cellsam-", dir=destination) as temporary:
        staging = Path(temporary)
        with tarfile.open(archive, "r|gz") as model_archive:
            for member in model_archive:
                name = Path(member.name).name
                if name not in CHECKPOINTS:
                    continue
                target = staging / name
                if not member.isfile() or target.exists() or member.size < 10_000_000:
                    raise ValueError(f"Invalid checkpoint in archive: {member.name}")
                source = model_archive.extractfile(member)
                if source is None:
                    raise ValueError(f"Could not read checkpoint: {member.name}")
                with source, target.open("xb") as output:
                    shutil.copyfileobj(source, output, 1024 * 1024)
                if target.stat().st_size != member.size:
                    raise ValueError(f"Incomplete checkpoint: {member.name}")
        if {item.name for item in staging.iterdir()} != CHECKPOINTS:
            raise ValueError("The archive must contain both the general and extra checkpoints.")
        for name in sorted(CHECKPOINTS):
            path = destination / name
            replacement = staging / name
            if path.exists():
                with path.open("rb") as current, replacement.open("rb") as new:
                    if hashlib.file_digest(current, "sha256").digest() != hashlib.file_digest(new, "sha256").digest():
                        raise FileExistsError(f"Existing checkpoint differs: {path}. Move it aside and rerun.")
            else:
                replacement.replace(path)
            print(f"[PASS] {path} ({path.stat().st_size:,} bytes)", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", nargs="?", type=Path, help="The downloaded official 1.2 archive")
    parser.add_argument("--download", action="store_true", help="Download using the existing Hugging Face login")
    args = parser.parse_args()
    if args.download == (args.archive is not None):
        parser.error("Supply an archive path or select --download.")
    archive = args.archive
    if args.download:
        from huggingface_hub import hf_hub_download

        archive = Path(hf_hub_download(REPO, ARCHIVE, revision=REVISION, token=True))
    install(archive.resolve(strict=True), Path(__file__).resolve().parents[1] / "models" / "cellsam")


if __name__ == "__main__":
    main()

