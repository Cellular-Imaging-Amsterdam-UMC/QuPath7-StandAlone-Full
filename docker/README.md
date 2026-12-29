# Run CI Workflow without a desktop

This Linux x86-64 image runs one CI Workflow job and exits. It uses the official QuPath 0.7.1 Linux application libraries, a Temurin 25 runtime, the CI JARs from this checkout and Python 3.12. It runs without a display or network access. The build downloads upstream packages. No Windows installation is required.

## Build and verify

Use Docker with Linux containers, BuildKit and Compose v2. From the repository root run

```console
docker compose build qupath
docker compose run --rm qupath --check
docker compose run --rm qupath --smoke
```

`--check` verifies the Python analysis stack and launches the Java entry point. `--smoke` creates three synthetic frames in temporary storage and runs an image quality check, Measure Frames, Interactive Analysis, Save Results and Export. It checks every exported pixel, the three expected means, a PNG plot and the HTML replay. No sample data or model download is needed.

| Build target | Contents | Use |
| --- | --- | --- |
| `cpu` (default) | Core plus CPU PyTorch, Cellpose, InstanSeg, StarDist, Spotiflow, Trackastra and CI Deconvolve dependencies | CPU inference with available model files |
| `core` | QuPath, CI JARs, NumPy, OME-Zarr, NGFF, plotting and table libraries | Java-based workflows, frame measurements and Python analysis without PyTorch |

For a smaller build set `QUPATH_PROFILE=core` and `QUPATH_IMAGE=local/qupath-ci-workflow:core` in your shell before building and running. Rebuild whenever the checkout or profile changes. The default local tag is `local/qupath-ci-workflow:0.1.52`. Rebuild any dependent image and its Apptainer SIF after changing the base image.

## Run a trusted workflow

1. Put a **trusted** workflow JSON and one or more local `.ome.zarr` image directories under `docker/work/input`. Include any referenced classifier files, relative to the workflow file. Keep input separate from output. On Linux, create `docker/work/output` and set `QUPATH_UID` and `QUPATH_GID` to your numeric user and group IDs so the container can write there.
2. Run the command below. Choose a **new or empty** output directory each time.
3. Inspect the JSON status, the run summary and the explicit Export and Save Results outputs under `docker/work/output/run-01/ci-workflows`.

```console
docker compose run --rm qupath /input/workflow.json /output/run-01 /input/image.ome.zarr
```

For a plate-only workflow, use a relative plate path such as `plate.ome.zarr` in the HCS Plate step. Omit the positional image arguments.

```console
docker compose run --rm qupath /input/plate.json /output/run-02
```

The local CLI creates a normal QuPath project in the target directory. In automated jobs this project belongs in disposable scratch space. Use the [Bilayers adapter](https://github.com/Cellular-Imaging-Amsterdam-UMC/bilayers_QuPath_CI_Workflow) for portable `.ciworkflow.zip` bundles, OMERO input binding and delivery of final results. The adapter handles extraction, trust checks and cleanup. The direct JSON entry point can execute code and is for trusted inputs only.

| Compose setting | Default | Purpose |
| --- | --- | --- |
| `QUPATH_INPUT` | `./docker/work/input` | Host folder mounted read-only at `/input` |
| `QUPATH_OUTPUT` | `./docker/work/output` | Host folder mounted writable at `/output` |
| `QUPATH_MODELS` | `./models` | Model root mounted read-only at `/opt/qupath-ci/models` |
| `QUPATH_UID` and `QUPATH_GID` | `10001` each | Linux process identity |
| `QUPATH_TMP_SIZE` | `2g` | Temporary filesystem capacity, increase for larger jobs or use writable disk scratch |
| `QUPATH_CI_STATUS` | unset | Optional absolute status JSON filename inside the container |
| `QUPATH_CI_ANIMATION` | unset | Optional absolute HTML filename inside the container |
| `SLURM_CPUS_PER_TASK` | up to 4 available CPUs | Java processor count |

To enable the replay and status file for an image run use

```console
docker compose run --rm -e QUPATH_CI_STATUS=/output/run-03.json -e QUPATH_CI_ANIMATION=/output/run-03.html qupath /input/workflow.json /output/run-03 /input/image.ome.zarr
```

### Models and limitations

Model weights are not copied from the build machine. Supply a model root laid out as in the standalone installation, for example `cellpose3/cyto3`, `instanseg/`, `stardist/` or `trackastra/`. Check each model's distribution terms. Only load trusted models and scripts. Select CPU execution for prediction. GPU-only models, graphical tools, R scripts and desktop OMERO/MCP services are outside this image. BIOMERO handles data transfer.

Use `docker compose run --rm qupath --check-models` to import the CPU backends and verify CPU-only PyTorch. This checks package loading. Run a small representative workflow to verify the mounted weights and model settings. Trackastra installs Motile with a Gurobi dependency. Check upstream licensing before redistributing a built image or selecting a solver.

## Run on a worker

The executable is `/opt/qupath-ci/bin/qupath-ci`. Its arguments are `<workflow.json> <new-or-empty-project-directory> [image.ome.zarr ...]`. It returns zero on success and a nonzero exit code on failure. The Java runner receives `QUPATH_CI_BILAYERS`, `QUPATH_CI_ANIMATION` and `QUPATH_CI_STATUS` unchanged. Set `QUPATH_CI_BILAYERS=1` only in the adapter after it prepares the job. `QUPATH_BASE` is `/opt/qupath-ci` and `QUPATH_FULL_PYTHON` points to `/usr/local/bin/python3`.

The image supports an arbitrary UID, a read-only container filesystem and a per-job temporary home. Provide **writable, executable scratch** for native libraries and caches. A Slurm job can use a local SIF built from the same Docker image. Example on a Linux build host with access to the Docker daemon and Apptainer

```sh
apptainer build qupath-ci.sif docker-daemon://local/qupath-ci-workflow:0.1.52
apptainer exec --cleanenv --containall qupath-ci.sif /opt/qupath-ci/bin/qupath-ci --smoke
```

Bind data and model paths read-only. Bind an output directory and private scratch writable. With `--cleanenv`, pass job settings explicitly via `--env` or `APPTAINERENV_`. Size memory, scratch and CPU allocation for the most demanding step.

## Build outside the installed checkout

Keep `docker/`, `compose.yaml` and the trusted `manifest.json` from the same Standalone release together. The helper requires Python 3.10+ and creates a new, isolated context. From the directory containing those files run

```console
python docker/stage.py ../qupath-job --fetch
docker compose -f ../qupath-job/compose.yaml build qupath
docker compose -f ../qupath-job/compose.yaml run --rm qupath --smoke
```

With `--fetch`, the helper downloads the 12 relevant CI extension JARs directly from their GitHub releases. Without it, the helper reads the installed JARs relative to the manifest. Each JAR is checked against the manifest's byte count and SHA-256 and read to check its ZIP entries. CI Denoise is downloaded separately during the image build at a pinned SHA-256. The MCP and OMERO desktop extensions are excluded. Verify that the workflow release in this manifest supports the Bilayers bundle format before using it with that adapter.

### Test a development JAR

Use `--jar` once per trusted local replacement. Each replacement takes the place of one manifest entry and prints its own SHA-256. This lets you test a local build without changing the installed extension. Example from the repository root

```console
python docker/stage.py ../qupath-dev --jar ../qupath-ci-workflow/build/libs/qupath-ci-workflow-0.1.52.jar
docker build --platform linux/amd64 --target core -f ../qupath-dev/docker/Dockerfile -t local/qupath-ci-workflow:dev ../qupath-dev
docker run --rm --read-only --network none --tmpfs /tmp:rw,exec,nosuid --user 29721:4513 local/qupath-ci-workflow:dev --smoke
```

The Dockerfile-specific ignore file limits build inputs to runtime files and CI JARs. Keep patient data, local settings, credentials and model weights outside the context.

### Updating Python dependencies

Keep the `.in` files and generated `.lock` files together. Regenerate on a machine with uv from the `docker` directory and rerun both smoke tests. The CPU profile shares the exact package versions of the core build.

```sh
uv pip compile --no-header --no-annotate --python-platform x86_64-manylinux_2_36 --python-version 3.12 --only-binary=:all: --output-file requirements.lock requirements.in
SETUPTOOLS_SCM_PRETEND_VERSION_FOR_CELLPOSE3_LEGACY=1.1.0 uv pip compile --no-header --no-annotate --python-platform x86_64-manylinux_2_36 --python-version 3.12 --output-file models.lock models.in
```
