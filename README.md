# QuPath 7 Standalone Full for Windows

This bundle combines QuPath 0.7.0, the existing portable extensions and scripts, CI DL Segmentation, and a shared Python 3.12 runtime. It has a dedicated QuPath preferences profile and includes the checkpoints for offline use.

## Install on Windows

1. Download every `QuPath7-StandAlone-Full-Windows-*.zip.*` part from the [Standalone Full release](https://github.com/Cellular-Imaging-Amsterdam-UMC/QuPath7-StandAlone-Full/releases/tag/v0.7.0-standalone.2) into one folder. Open the `.zip.001` part in 7-Zip and extract it. See `SHA256SUMS.txt` for download checksums. For a Git checkout, follow [Build from a checkout](#build-from-a-checkout) to install the runtime and model files.
2. Run `.\RunDiagnostics.cmd /quick` from the extracted folder. ZIPs built with the current preparation script include FluoResFM and its text encoder files. To add them to an existing installation that has the current scripts, run `.\tools\Install-FluoResFMModels.ps1` from PowerShell in the standalone folder. This downloads about 3.5 GB and verifies the files against the CI Denoise checksums.
3. Start **RunQuPath7.0.cmd**. Open **Extensions → CI Deep Learning Segmentation → Prediction** or **Training**.

**CI Workflow v0.1.8**, **CI HCS v0.1.11**, **CI OMERO v0.1.0** and **CI Analysis v0.5.4** are included. Open
**Extensions → CI Workflow → Open Workflow…** to connect steps, or
**Extensions → CI Analysis → Open Analysis…** to run a script.
Connect the **Results** output to **Save Results** to save script output and
optionally one PDF. The bundle includes CI MCP Server, CI Object Classifier,
the workflow-enabled CI extensions, and the Python packages for PDF reports.
Use the **Plates** tab to browse ImageXpress Pico experiments and local OME-Zarr 0.4 screens in color. Pico indexes and companion pixel files are read directly. Preview fields in the main viewer and use the controls beneath the field thumbnails. Open plates as needed and use **Close plate** to close the selected plate view. Choose **Add to project** when a field belongs in the project. In CI Workflow, **HCS Plate** selects wells on a plate map or from a CSV template and forwards their fields as Images. **Import QuPath cells** also supplies an Objects output for fields with imported cell objects.

The ZIP includes the official QuPath OMERO extension v0.2.6 and OMERO.java 5.6.17 with Ice. Sign in through **Extensions → OMERO → Browse server…**, then choose **Plates → Open OMERO plate…**. CI Workflow can send script results, ROIs and labelled OME-Zarr to OMERO. Publishing OME-Zarr uses a BIOMERO shared folder and importer. [CI OMERO documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-omero)

[CI Workflow release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-workflow/releases/tag/v0.1.8) · [CI HCS release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-hcs-ome-zarr/releases/tag/v0.1.11) · [CI Analysis release](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-analysis/releases/tag/v0.5.4)

**CI Deconvolve** is included and uses the shared Python runtime. Open an image and choose **Extensions → CI Deconvolve → Run deconvolution**. The run log closes after a successful export. QuPath adds compatible results to the project, preserves channel colors and opens the first result. [CI Deconvolve documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-deconvolve)

**CI Denoise** includes Noise2Noise-FMD and a **Denoising strength** control that starts at 100%. **FluoResFM (deconvolution)** uses the bundled model files and requires NVIDIA CUDA. Open a fluorescence image and choose **Extensions → CI Denoise → Run Denoising**. QuPath adds successful results to the project and opens the first result. The progress display counts processing and export tiles. For Noise2Noise-FMD, **Auto** in **Advanced settings** uses NVIDIA CUDA when the bundled PyTorch environment can initialize it, with a CPU fallback. Select the full image or annotations, choose OME-Zarr or OME-TIFF, and optionally enable **Create max-Z projection** to project the denoised slices. [CI Denoise documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-denoise)

**CI Spectral Unmixing** is bundled as v0.1.1. Open a multichannel fluorescence image and choose **Extensions → CI Spectral Unmixing → Run Unmixing**. Choose linear bleed-through correction or PICASSO-style unmixing and export an OME-TIFF plus a JSON report. The bundled JAR includes the GPL-3.0-or-later license and upstream notices. [Release and corresponding source](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-spectral-unmixing/releases/tag/v0.1.1)

**CI Tools** includes **Compare**. Select two to four project images and right-click **Compare images…**, or open **Extensions → CI Tools → Compare images…**. Use the horizontal and vertical split controls when comparing three or four images. The Calibration tab sets spatial and optional time calibration and is also available as a workflow step. [CI Tools documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-tools)

| Backend | Local checkpoints |
| --- | --- |
| Cellpose 3.x | `models/cellpose3` |
| Cellpose-SAM 4+ | `models/cellpose-sam` with `cpsam_v2`, `cpsam`, `cpdino`, and `cpdino-vitb` |
| StarDist PyTorch | `models/stardist` |
| StarDist-QP | `stardist_models` |
| InstanSeg | `models/instanseg` |
| Spotiflow | `spotiflow_models/models` with all six registered model folders and their ZIPs |
| µSAM | `models/microsam/vit_b_lm.pt` and `vit_t_lm.pt` |
| CellSAM | `models/cellsam/cellsam_general.pt` and `cellsam_extra.pt` from the access-controlled archive |
| CI Denoise | Noise2Noise-FMD in the extension JAR. FluoResFM weights, BiomedCLIP text weights and the BiomedBERT tokenizer in `models/fluoresfm` |

The environment uses Cellpose 4 and the namespaced `cellpose3_legacy` package. It also includes DINOv3, Transformers, and the original CI-Deconvolve backend. The legacy BIOP scripts use a wrapper that selects Cellpose 3 in the shared environment. The bundled PyTorch supports CPU and CUDA.

## Build from a checkout

The private repository contains the configuration, scripts and CI extension JARs. Run the preparation script for each fresh checkout. It installs the pinned official OMERO and Ice files. Supply a separate Windows portable QuPath installation and a CI Segmentation checkout with its offline model cache. Close QuPath before running preparation.

```powershell
.\tools\Prepare-Full.ps1 -BaseStandalone '..\QuPath7-StandAlone' -CiSegmentation 'C:\rahoebe\Python\cisegmentation'
.\RunQuPath7.0.cmd --bootstrap-only
.\createzip\createzip.ps1 -OutputPath .\dist\QuPath7-StandAlone-Full-Windows.zip
```

The checkout already contains the pinned CI Workflow and CI Analysis JARs and
the versions of their CI dependencies that support workflow steps. Preparation
installs the Python packages for PDF reports. The build script uses 7-Zip,
generates the manifest and verifies the extension JARs in the archive. Preparation installs the pinned QuPath extension updates, fills the Spotiflow cache and downloads missing CellposeDINO, µSAM and FluoResFM files. The ZIP includes the FluoResFM files and keeps the Spotiflow ZIPs for offline model lookup. For CellSAM, request access to the [official archive](https://huggingface.co/vanvalenlab/cellsam) on Hugging Face. After downloading, run `PythonEnvs\qupathenv\python.exe tools\Install-CellSAMModels.py <path-to-archive>`. With an existing Hugging Face login that has access, you can pass `--download` to the same script instead of the archive path. The script verifies the official SHA-256 and installs both checkpoints for offline use. The model weights have non-commercial terms.

## Update CI DL Segmentation

Close QuPath and run `.\tools\Update-CIDLSegmentation.ps1` to install the latest release. Use `-Version` to select a release or `-JarPath` to install a local build. A GitHub Actions workflow checks daily and on demand for a newer public release with workflow support. Offline QuPath startup uses the bundled JAR.

## Diagnostics

- `.\RunDiagnostics.cmd /quick` checks the bundle, extension JARs and model files for each bundled model family, including FluoResFM and the six Spotiflow caches.
- `.\RunDiagnostics.cmd` also imports each Python backend, reports the PyTorch version and checks CUDA availability. CPU-only systems can pass diagnostics.
- `.\RunDiagnostics.cmd /full` also checks the ABBA atlas import action and both script menu items, validates the CI Workflow, CI Analysis, CI MCP Server, CI Object Classifier, CI Deconvolve, CI Denoise and CI Spectral Unmixing menus, opens the unmixing dialog, and runs Noise2Noise-FMD inference. With PyTorch CUDA available it also runs FluoResFM deconvolution and verifies the OME-TIFF output. It trains and checks a pixel classifier, opens the CI DL windows and runs an offline Cellpose 3 CPU prediction using a preferences profile specific to this bundle's location.

The diagnostics report missing CellSAM checkpoints as warnings because they require a separate download. A failed check returns a nonzero exit code.

The bundled ABBA 0.5.0 JAR includes a resource alias for the **Code snippets** menu item. The upstream JAR ships the same script as `example_manipulate_atlas_annotations.groovy`. If you reinstall ABBA 0.5.0 from the catalog, close QuPath and run `.\tools\Repair-ABBA.ps1` to restore the alias.

## Model documentation

- [CI DL Segmentation workflows](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-dl-segmentation)
- [Cellpose model options and license information](https://github.com/MouseLand/cellpose)
- [DINOv3 license](https://github.com/facebookresearch/dinov3/blob/main/LICENSE.md)
- [InstanSeg model and training documentation](https://instanseg.github.io/instanseg/)
- [QuPath StarDist documentation](https://qupath.readthedocs.io/en/stable/docs/deep/stardist.html)
