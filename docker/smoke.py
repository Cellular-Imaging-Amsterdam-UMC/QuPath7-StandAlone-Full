"""Smoke-test a real, small, synthetic workflow entirely in scratch space."""
import csv
import json
import os
from pathlib import Path
import subprocess
import tempfile

import numpy as np
import zarr


def step(name, kind, **settings):
    return {"id": name, "kind": kind, "x": 20, "y": 20, "settings": settings}


def link(source, target, port="IMAGES"):
    return {"source": source, "target": target, "port": port}


def exercise(work):
    source = work / "input.ome.zarr"
    pixels = np.arange(1, 4, dtype="uint16")[:, None, None, None, None] * np.ones((3, 1, 1, 128, 128), dtype="uint16")
    data = zarr.open_group(source, mode="w", zarr_format=2)
    data.create_array("0", data=pixels, chunks=(1, 1, 1, 128, 128), compressor=None)
    data.attrs["multiscales"] = [{"name": "sample", "version": "0.4", "axes": [
        {"name": "t", "type": "time", "unit": "second"},
        {"name": "c", "type": "channel"},
        *({"name": a, "type": "space", "unit": "micrometer"} for a in "zyx")],
        "datasets": [{"path": "0", "coordinateTransformations": [
            {"type": "scale", "scale": [60, 1, 1, 0.5, 0.5]}]}]}]
    graph = {"version": 1, "steps": [
        step("input", "INPUT"),
        step("check", "IMAGE_CHECK", calibration=True, channels=[], saturation=False, maxPercent=1, onFailure="STOP"),
        step("frames", "MEASURE_FRAMES", names=["Signal"], thresholds=[1], times=[0, 60, 120], timeUnit="s"),
        step("analysis", "INTERACTIVE_ANALYSIS", python="", plots=[{
            "plot": "TIME", "annotations": True, "x": "Signal mean", "summary": "MEAN",
            "group": "NONE", "title": "Signal", "z": 1, "t": 1, "bins": 20}]),
        step("save", "SAVE_RESULTS", text=False, tables=True, plots=True, images=False, pdf=False),
        step("export", "EXPORT", images=True, annotationMeasurements=True)],
        "links": [link("input", "check"), link("check", "frames"),
                  link("frames", "analysis", "MEASUREMENTS"), link("analysis", "save", "RESULTS"),
                  link("check", "export"), link("frames", "export", "MEASUREMENTS")]}
    recipe = work / "smoke.json"
    recipe.write_text(json.dumps(graph), encoding="utf-8")
    status = work / "status.json"
    env = dict(os.environ, QUPATH_CI_BILAYERS="0", QUPATH_CI_ANIMATION=str(work / "animation.html"), QUPATH_CI_STATUS=str(status))
    subprocess.run(["/opt/qupath-ci/bin/qupath-ci", recipe, work / "project", source], env=env, check=True)
    result = json.loads(status.read_text(encoding="utf-8"))
    assert result["state"] == "Finished"
    folder = Path(result["output"])
    exported = next((folder / "export").rglob("image.ome.zarr"))
    np.testing.assert_array_equal(zarr.open_group(exported, mode="r")["0"][:].squeeze(), pixels.squeeze())
    with (exported.parent / "annotation-measurements.csv").open(encoding="utf-8-sig") as file:
        assert sorted(float(row["Signal mean"]) for row in csv.DictReader(file)) == [1, 2, 3]
    assert next((folder / "save").rglob("*.png")).read_bytes().startswith(b"\x89PNG")
    assert (work / "animation.html").stat().st_size > 10000
    print("OME-Zarr, frame measurements, plot and HTML OK")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temporary:
        exercise(Path(temporary))
