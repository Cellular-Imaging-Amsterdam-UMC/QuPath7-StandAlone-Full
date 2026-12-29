# QuPath 7 Standalone Full for Windows

This repository assembles QuPath 0.7.1, the CI extensions and scripts, and a shared Python 3.12 environment on your Windows computer. Download the QuPath runtime and model files from their original publishers. The launcher uses a dedicated QuPath preferences profile.

CI Workflow uses `ngff-zarr==0.38.0` for [compact OME-Zarr storage](https://cellular-imaging-amsterdam-umc.github.io/qupath-ci-catalog/workflow.html#compact-storage). Allow temporary disk space for a second copy of the largest output during the final pass and check each step's `ngff-storage.log` for fallback messages. HCS fields use Blosc Zstandard and up to four resolutions. Automatic 96 px plate thumbnails require a separate BIOMERO importer configuration on the server.

The QuPath toolbar includes **CI Workflow** and **CI Extensions**. Use the grid button for the installed CI menus and their submenus. Choose **Open documentation** in any CI menu or the question mark on a workflow step for its guide.

For [script-free object assignment](https://cellular-imaging-amsterdam-umc.github.io/qupath-ci-catalog/workflow.html#object-assignment), connect two CI DL Segmentation steps to Extra Measurements and route Measurements to Interactive Analysis for group percentages and plate heatmaps. Each Python model is loaded once per step for multi-image runs.

## Headless CI Workflow

[Build and test the Linux container with Docker Compose](docker/README.md) to run CI Workflow on local OME-Zarr images or plates without a desktop session. The same image can serve as the runtime for a Bilayers job on a Slurm worker. Model files stay on the worker or in an approved workflow bundle.

## Install on Windows

1. Clone this repository into a folder where you can write files. Use the [Codex or Claude Code installation prompt](INSTALL_WITH_AI.md) for a guided installation from official sources, or follow its checklist in PowerShell.
2. Run `.\RunDiagnostics.cmd /quick`, then `.\RunDiagnostics.cmd` to verify Python. The model files can take several gigabytes. The setup guide identifies their publishers and explains how to check the selected backends.
3. Start **RunQuPath7.1.cmd**. Open **Extensions → CI Deep Learning Segmentation → Prediction** or **Training**. For a general introduction, see the [QuPath project](https://qupath.github.io/) and the [CI extension catalog](https://cellular-imaging-amsterdam-umc.github.io/qupath-ci-catalog/).

## Install with Codex or Claude Code

Open a chat with terminal access and paste the following prompt. [Full installation prompt and manual checklist](INSTALL_WITH_AI.md)

```text
Install QuPath 7 Standalone Full for Windows on my computer. Read INSTALL_WITH_AI.md and README.md at https://github.com/Cellular-Imaging-Amsterdam-UMC/QuPath7-StandAlone-Full and follow the installation checklist. Ask for the destination and resolve CPU or CUDA before installing. Use the original release and model sources, keep the installation separate from existing projects, and verify it with RunDiagnostics.cmd before reporting the outcome.
```

**CI Trackastra v0.1.2**, **CI Workflow v0.1.46**, **CI HCS v0.1.22**, **CI Confluence v0.1.2**, **CI OMERO v0.1.5**, **CI Analysis v0.5.15** and **CI MCP Server v0.1.4** are included, together with **CI Deconvolve v0.4.11**, **CI Pixel Classifier v0.3.5**, **CI DL Segmentation v0.4.18** and **CI Spectral Unmixing v0.1.6**. Open
**Extensions → CI Workflow → Open Workflow…** to connect steps, or
**Extensions → CI Analysis → Open Analysis…** to run a script. Use **Interactive Analysis…** or the **Interactive Analysis** workflow step to plot measurements.
In **Project images → Choose images**, assign image groups such as Control and Treatment. The **Image group** column is available in QuPath measurement tables after a run and in CI Analysis scripts. Interactive Analysis can filter groups and compare them by classification.
Use **Measurements** for native shape and intensity features across all channels. **Extra Measurements** adds mask, intensity, overlap, spatial and colocalization values to the QuPath tables using the included Python environment.
For nucleus expansion, **CI DL Segmentation** uses Python with NumPy and SciPy if either original image dimension exceeds 2048 pixels. Smaller images use QuPath. **Advanced settings → Cell expansion method** lets you override Automatic for a consistent method across images. **Intensity measurement method** uses Fast histogram from 256 eligible 16-bit objects and NumPy from 1,024 eligible 8-bit cells at full resolution. See the [measurement guide](https://cellular-imaging-amsterdam-umc.github.io/qupath-ci-catalog/measurements.html) for the calculation and units.
Connect the **Results** output to **Save Results** to export tables, plots and other results, with an optional PDF. The bundle includes CI MCP Server, CI Object Classifier,
the workflow-enabled CI extensions, and the Python packages for PDF reports.
Use the **Plates** tab to browse Incucyte archives, ImageXpress Pico experiments and local OME-Zarr 0.4 plates. For Incucyte, select the `.icarch` file beside `EssenFiles`. Click a field in the tree to preview it and choose **Calibration…** to review XY, Z and time calibration. Choose **Add to project** to keep a field in the project. **HCS Plate** uses the Incucyte plate map when available and forwards selected wells as time series. **Import segmentation labels as QuPath objects** can also supply objects from supported OME-Zarr masks.

Connect **HCS Plate → Confluence** to measure cell coverage and review well curves. Send **Confluence → Results** to **CI Analysis** to use the field and well measurements in a script, or to **Save Results** to export the report outputs.

The setup installs the official QuPath OMERO extension v0.2.6 and OMERO.java 5.6.17 with Ice. Sign in through **Extensions → OMERO → Browse server…**, then choose **Plates → Open OMERO plate…**. Use **Recent servers** to prefill the sign-in form with one of your five last-used addresses. Connect CI Analysis **Results** to **Send to OMERO** to attach PNG/SVG plots, CSV tables or logs to a plate or dataset. [CI OMERO documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-omero)

[CI Trackastra release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-trackastra/releases/tag/v0.1.2) · [CI Workflow release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-workflow/releases/tag/v0.1.46) · [CI Confluence release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-confluence/releases/tag/v0.1.2) · [CI OMERO release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-omero/releases/tag/v0.1.5) · [CI Analysis release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-analysis/releases/tag/v0.5.15)

### R for CI Analysis

Run `powershell -File .\tools\Install-AnalysisR.ps1` from the checkout to
install CRAN R 4.6.2 in `REnvs\qupath-r`. The helper installs and verifies
`jsonlite`, `readr`, `dplyr`, `ggplot2`, `ragg`, and `svglite`.
Start QuPath with the Standalone Full launcher and use
**CI Analysis → Settings → Test R**. Choose **Language → R** and click
**New** for the starter, or import an existing `.R` script.

**CI Deconvolve** uses the pinned Python CLI 3.1.4 for independent X and Y PSF sampling. Project outputs retain the source name with the _decon suffix. Open an image and choose **Extensions → CI Deconvolve → Run deconvolution**. Review [microscope metadata](https://cellular-imaging-amsterdam-umc.github.io/qupath-ci-catalog/workflow.html#deconvolution-metadata) before running and check the JSON report beside each output. The run log closes after a successful export. QuPath adds compatible results to the project, preserves channel colors and opens the first result. [CI Deconvolve documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-deconvolve)

**CI Denoise 0.4.5** preserves available optical fields in the OME XML of new OME-Zarr exports. It includes Noise2Noise-FMD and a **Denoising strength** control that starts at 100%. **FluoResFM (deconvolution)** uses separately downloaded model files and requires NVIDIA CUDA. Open a fluorescence image and choose **Extensions → CI Denoise → Run Denoising**. QuPath adds successful results to the project and opens the first result. The progress display counts processing and export tiles. For Noise2Noise-FMD, **Auto** in **Advanced settings** uses NVIDIA CUDA when the bundled PyTorch environment can initialize it, with a CPU fallback. Select the full image or annotations, choose OME-Zarr or OME-TIFF, and optionally enable **Create max-Z projection** to project the denoised slices. [CI Denoise documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-denoise)

**CI Spectral Unmixing** is bundled as v0.1.6. Open a multichannel fluorescence image and choose **Extensions → CI Spectral Unmixing → Run Unmixing**. Choose linear bleed-through correction or PICASSO-style unmixing and export an OME-TIFF plus a JSON report. The bundled JAR includes the GPL-3.0-or-later license and upstream notices. [Release and corresponding source](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-spectral-unmixing/releases/tag/v0.1.6)

**CI Tools** includes **Compare**. Select two to four project images and right-click **Compare images…**, or open **Extensions → CI Tools → Compare images…**. Use the horizontal and vertical split controls when comparing three or four images. The Calibration tab sets spatial and optional time calibration and is also available as a workflow step. [CI Tools documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-tools)

| Backend | Local checkpoints |
| --- | --- |
| Cellpose 3.x | `models/cellpose3` |
| Cellpose-SAM 4+ | `models/cellpose-sam` with Cellpose-SAM v2, Cellpose-DINO and Cellpose-DINO Compact |
| StarDist PyTorch | `models/stardist` contains the three versioned checkpoints `SD_Foci_Aggregates`, `SD_Foci_Finn` and `SD_Nuclei_Versatile` |
| StarDist-QP | `stardist_models` |
| InstanSeg (CI DL) | `models/instanseg` |
| Spotiflow | `models/spotiflow/models` with the six extracted model folders |
| µSAM | `models/microsam/vit_b_lm.pt` and `vit_t_lm.pt` |
| CI Denoise | Noise2Noise-FMD in the extension JAR. FluoResFM weights, BiomedCLIP text weights and the BiomedBERT tokenizer in `models/fluoresfm` |

The environment uses Cellpose 4 and the namespaced `cellpose3_legacy` package. It also includes DINOv3, Transformers, and the original CI-Deconvolve backend. The legacy BIOP scripts use a wrapper that selects Cellpose 3 in the shared environment. The bundled PyTorch supports CPU and CUDA.

## Build from a checkout

The repository contains configuration, scripts and the released CI extension JARs. Use the installation checklist for a fresh machine. If you already have a compatible portable QuPath installation with Python 3.12 and model folders, you can reuse it with the preparation helper. Close QuPath before running preparation.

```powershell
.\tools\Prepare-Full.ps1 -BaseStandalone '..\PortableQuPath' -CiSegmentation '..\cisegmentation'
.\RunQuPath7.1.cmd --bootstrap-only
```

Preparation installs the pinned QuPath extension updates, fills the Spotiflow cache and fetches missing CellposeDINO, µSAM and FluoResFM files. The scripts and configuration in this repository use [MIT](LICENSE). QuPath, each extension, Python dependency and model retain their respective upstream terms.

## Update CI DL Segmentation

Close QuPath and run `.\tools\Update-CIDLSegmentation.ps1` to install the latest release. Use `-Version` to select a release or `-JarPath` to install a local build. A GitHub Actions workflow checks daily and on demand for a newer public release with workflow support. Offline QuPath startup uses the bundled JAR.

## Diagnostics

- `.\RunDiagnostics.cmd /quick` checks the bundle, extension JARs and model files for each bundled model family, including FluoResFM and the six Spotiflow caches.
- `.\RunDiagnostics.cmd` also imports each Python backend, reports the PyTorch version and checks CUDA availability. CPU-only systems can pass diagnostics.
- `.\RunDiagnostics.cmd /full` validates the CI Workflow, CI Analysis, CI MCP Server, CI Object Classifier, CI Deconvolve, CI Denoise and CI Spectral Unmixing menus, generates an Interactive Analysis histogram, opens the unmixing dialog and runs Noise2Noise-FMD inference. It runs a local CI DL Spotiflow prediction in a ZIP-free cache with network access blocked. It also checks the SHA-256, size and timestamps of any existing cached ZIPs before and after inference. With PyTorch CUDA available it also runs FluoResFM deconvolution and verifies the OME-TIFF output. It trains and checks a pixel classifier, opens the CI DL windows and runs an offline Cellpose 3 CPU prediction using a preferences profile specific to this bundle's location.

A failed diagnostic returns a nonzero exit code. Check the printed summary for missing files or Python imports.

CI DL Segmentation supplies Cellpose, InstanSeg and Spotiflow through the
portable Python environment. Legacy scripts that import BIOP Cellpose or
Spotiflow classes require their corresponding native extension.

## Model documentation

- [CI DL Segmentation workflows](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-dl-segmentation)
- [Cellpose model options and license information](https://github.com/MouseLand/cellpose)
- [DINOv3 license](https://github.com/facebookresearch/dinov3/blob/main/LICENSE.md)
- [InstanSeg model and training documentation](https://instanseg.github.io/instanseg/)
- [QuPath StarDist documentation](https://qupath.readthedocs.io/en/stable/docs/deep/stardist.html)

### Time series

CI Trackastra links existing detections on calibrated 2D movies. Project stacks first. Use the tracking step after CI DL Segmentation. Interactive Analysis includes time series. CI Analysis supports animated GIF results. Install both tracking models with `tools/Install-TrackastraModels.ps1` after Python setup.

### Inspect and test

Use the workflow sidebar to inspect steps, check inputs and run on temporary copies. Run scripts only if you trust their file access. Spectral Unmixing supports global detector offsets per channel. Previously saved workflows retain raw subtraction unless you change Background in Settings.
