# QuPath 7 Standalone Full for Windows

This bundle combines QuPath 0.7.0, the existing portable extensions and scripts, CI DL Segmentation, and a shared Python 3.12 runtime. It has a dedicated QuPath preferences profile and includes the checkpoints for offline use.

Extract the ZIP and run **RunQuPath7.0.cmd**. Open **Extensions → CI Deep Learning Segmentation → Prediction** or **Training**.

**CI Deconvolve** is included and uses the shared Python runtime. Open an image and choose **Extensions → CI Deconvolve → Run deconvolution**. The run log closes after a successful export. QuPath adds compatible results to the project, preserves channel colors and opens the first result. [CI Deconvolve documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-deconvolve)

**CI Denoise** includes Noise2Noise-FMD and a **Denoising strength** control that starts at 100%. It also offers **FluoResFM (deconvolution)** on NVIDIA CUDA using optional model files. For a new installation, follow the setup in the linked CI Denoise documentation and place the files under `models/fluoresfm`. Open a fluorescence image and choose **Extensions → CI Denoise → Run Denoising**. QuPath adds successful results to the project and opens the first result. The progress display counts processing and export tiles. **Auto** in **Advanced settings** uses NVIDIA CUDA when the bundled PyTorch environment can initialize it, with a CPU fallback. Select the full image or annotations, choose OME-Zarr or OME-TIFF, and optionally enable **Create max-Z projection** to project the denoised slices. [CI Denoise documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-denoise)

**CI Spectral Unmixing** is bundled as v0.1.0. Open a multichannel fluorescence image and choose **Extensions → CI Spectral Unmixing → Run Unmixing**. Choose linear bleed-through correction or PICASSO-style unmixing and export an OME-TIFF plus a JSON report. The bundled JAR includes the GPL-3.0-or-later license and upstream notices. [Release and corresponding source](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-spectral-unmixing/releases/tag/v0.1.0)

**CI Tools** includes **Compare**. Select two project images and right-click **Compare images…**, or open **Extensions → CI Tools → Compare images…**. The comparison opens in the QuPath viewer. The image names appear above the slider. Drag the divider to reveal each image and use QuPath to pan, zoom or adjust brightness and contrast for matching channels. [CI Tools documentation](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-tools)

| Backend | Local checkpoints |
| --- | --- |
| Cellpose 3.x | `models/cellpose3` |
| Cellpose-SAM 4+ | `models/cellpose-sam` with `cpsam_v2`, `cpsam`, `cpdino`, and `cpdino-vitb` |
| StarDist PyTorch | `models/stardist` |
| StarDist-QP | `stardist_models` |
| InstanSeg | `models/instanseg` |
| Spotiflow | `spotiflow_models/models` |
| µSAM | `models/microsam/vit_b_lm.pt` and `vit_t_lm.pt` |
| CellSAM | Place your DeepCell checkpoint in `models/cellsam` or browse to it in Prediction. |

The environment uses Cellpose 4 and the namespaced `cellpose3_legacy` package. It also includes DINOv3, Transformers, and the original CI-Deconvolve backend. The legacy BIOP scripts use a wrapper that selects Cellpose 3 in the shared environment. The bundled PyTorch supports CPU and CUDA.

## Rebuild locally

The private repository contains the configuration, scripts and extension JARs. Populate the local QuPath binaries, Python environment and checkpoints before building a ZIP.

```powershell
.\tools\Prepare-Full.ps1 -BaseStandalone '..\QuPath7-StandAlone' -CiSegmentation 'C:\rahoebe\Python\cisegmentation'
.\RunQuPath7.0.cmd --bootstrap-only
.\createzip\createzip.ps1 -OutputPath .\dist\QuPath7-StandAlone-Full-Windows.zip
```

The build script uses 7-Zip, generates the manifest and verifies the archive. Preparation installs the three pinned QuPath extension updates and downloads the CellposeDINO and µSAM checkpoints if they are missing. For CellSAM, request access to the [official archive](https://huggingface.co/vanvalenlab/cellsam) on Hugging Face. After downloading, run `PythonEnvs\qupathenv\python.exe tools\Install-CellSAMModels.py <path-to-archive>`. The script verifies the official SHA-256 and installs the two checkpoints for offline use. The model weights have non-commercial terms.

## Update CI DL Segmentation

Close QuPath and run `.\tools\Update-CIDLSegmentation.ps1` to install the latest release. Use `-Version` to select a release or `-JarPath` to install a local build. A GitHub Actions workflow checks daily and on demand for a new public release and updates the bundled JAR in this private repository. Offline QuPath startup uses the JAR already included.

## Diagnostics

- `.\RunDiagnostics.cmd /quick` checks the bundle, extension JARs and local model files.
- `.\RunDiagnostics.cmd` also imports each Python backend, reports the PyTorch version and checks CUDA availability. CPU-only systems can pass diagnostics.
- `.\RunDiagnostics.cmd /full` also checks the ABBA atlas import action and both script menu items, validates the CI Deconvolve, CI Denoise and CI Spectral Unmixing menus, opens the unmixing dialog, and runs Noise2Noise-FMD inference. It trains and checks a pixel classifier, opens the CI DL windows and runs an offline Cellpose 3 CPU prediction using a preferences profile specific to this bundle's location.

The diagnostics report missing CellSAM checkpoints as warnings because they require a separate download. A failed check returns a nonzero exit code.

The bundled ABBA 0.5.0 JAR includes a resource alias for the **Code snippets** menu item. The upstream JAR ships the same script as `example_manipulate_atlas_annotations.groovy`. If you reinstall ABBA 0.5.0 from the catalog, close QuPath and run `.\tools\Repair-ABBA.ps1` to restore the alias.

## Model documentation

- [CI DL Segmentation workflows](https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-dl-segmentation)
- [Cellpose model options and license information](https://github.com/MouseLand/cellpose)
- [DINOv3 license](https://github.com/facebookresearch/dinov3/blob/main/LICENSE.md)
- [InstanSeg model and training documentation](https://instanseg.github.io/instanseg/)
- [QuPath StarDist documentation](https://qupath.readthedocs.io/en/stable/docs/deep/stardist.html)
