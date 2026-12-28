param(
    [switch]$Quick,
    [switch]$Full
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = (Resolve-Path (Join-Path $scriptDir "..")).Path

$failures = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]

function Write-Check {
    param(
        [string]$Status,
        [string]$Message
    )
    $prefix = "[INFO]"
    if ($Status -eq "PASS") { $prefix = "[PASS]" }
    elseif ($Status -eq "WARN") { $prefix = "[WARN]" }
    elseif ($Status -eq "FAIL") { $prefix = "[FAIL]" }
    Write-Host "$prefix $Message"
}

function Add-Fail {
    param([string]$Message)
    [void]$failures.Add($Message)
    Write-Check "FAIL" $Message
}

function Add-Warn {
    param([string]$Message)
    [void]$warnings.Add($Message)
    Write-Check "WARN" $Message
}

function Test-RequiredPath {
    param(
        [string]$RelativePath,
        [string]$Label,
        [switch]$Directory
    )
    $path = Join-Path $repoRoot $RelativePath
    $exists = if ($Directory) { Test-Path -LiteralPath $path -PathType Container } else { Test-Path -LiteralPath $path -PathType Leaf }
    if ($exists) {
        if (-not $Directory -and (Get-Item -LiteralPath $path).Length -eq 0) {
            Add-Fail "$Label file is empty: $RelativePath"
            return $false
        }
        Write-Check "PASS" "$Label found: $RelativePath"
        return $true
    }
    Add-Fail "$Label missing: $RelativePath"
    return $false
}

function Test-ExpectedJar {
    param(
        [string]$Stem,
        [string]$Label,
        [string]$ExtensionClass,
        [string[]]$Resources = @()
    )
    $pattern = '^{0}-\d+\.\d+\.\d+\.jar$' -f [regex]::Escape($Stem)
    $jars = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'QuPathExtensions\extensions') -Recurse `
        -Filter "$Stem-*.jar" -File -ErrorAction SilentlyContinue | Where-Object Name -Match $pattern)
    if ($jars.Count -eq 0) {
        Add-Fail "$Label JAR missing ($Stem-*.jar)"
        return
    }
    if ($ExtensionClass) {
        if ($jars.Count -ne 1) {
            Add-Fail "$Label has multiple JARs: $($jars.Name -join ', ')"
            return
        }
        try {
            $jar = [IO.Compression.ZipFile]::OpenRead($jars[0].FullName)
            try {
                $classFile = $ExtensionClass.Replace('.', '/') + '.class'
                $service = $jar.GetEntry('META-INF/services/qupath.lib.gui.extensions.QuPathExtension')
                if ($null -eq $service -or $null -eq $jar.GetEntry($classFile)) {
                    throw 'QuPath extension class or service registration missing.'
                }
                $reader = [IO.StreamReader]::new($service.Open())
                try {
                    if (($reader.ReadToEnd() -split '\r?\n').Trim() -notcontains $ExtensionClass) {
                        throw 'QuPath extension service registration is invalid.'
                    }
                } finally { $reader.Dispose() }
                foreach ($resource in $Resources) {
                    $entry = $jar.GetEntry($resource)
                    if ($null -eq $entry -or $entry.Length -eq 0) { throw "Missing resource $resource." }
                }
            } finally { $jar.Dispose() }
        } catch {
            Add-Fail "$Label JAR $($jars[0].Name): $($_.Exception.Message)"
            return
        }
    }
    Write-Check 'PASS' "$Label JAR: $($jars.Name -join ', ')"
}

Write-Host "========== QuPath standalone diagnostics =========="
Write-Host "Base: $repoRoot"
Write-Host "Mode: $(if ($Full) { 'full' } elseif ($Quick) { 'quick' } else { 'standard' })"
Write-Host ""

Write-Host "---- Core paths ----"
Test-RequiredPath "RunQuPath7.1.cmd" "Launcher" | Out-Null
Test-RequiredPath "tools\FullEnvironment.cmd" "Portable environment configuration" | Out-Null
Test-RequiredPath "QuPath-v0.7.1-Windows\QuPath-0.7.1.exe" "QuPath GUI" | Out-Null
Test-RequiredPath "QuPath-v0.7.1-Windows\QuPath-0.7.1 (console).exe" "QuPath console" | Out-Null
Test-RequiredPath "QuPathPrefs\QuPathPlus.xml" "Preferences XML" | Out-Null
Test-RequiredPath "QuPathPrefs\BootstrapAndImportPrefs.groovy" "Preference bootstrap" | Out-Null
Test-RequiredPath "QuPathExtensions\extensions" "Extension folder" -Directory | Out-Null
Test-RequiredPath "QuPathSharedScripts" "Shared scripts folder" -Directory | Out-Null
Test-RequiredPath "PythonEnvs\qupathenv\python.exe" "Portable Python" | Out-Null

Write-Host ""
Write-Host '---- Offline model assets ----'
$cellposeModels = & (Join-Path $repoRoot 'tools/Get-CellposeModelAssets.ps1')
foreach ($family in @('cellpose3', 'cellpose-sam')) {
    foreach ($asset in $cellposeModels.Required[$family]) {
        Test-RequiredPath "models\$family\$asset" 'Cellpose asset' | Out-Null
    }
    $folder = Join-Path $repoRoot "models/$family"
    if (Test-Path -LiteralPath $folder -PathType Container) {
        foreach ($pattern in $cellposeModels.Retired[$family]) {
            Get-ChildItem -LiteralPath $folder -File -Filter $pattern | Where-Object Name -Like $pattern |
                ForEach-Object { Add-Fail "Retired Cellpose asset still installed: models/$family/$($_.Name)" }
        }
    }
}
foreach ($model in @('SD_Nuclei_Versatile', 'SD_Foci_Aggregates', 'SD_Foci_Finn')) {
    foreach ($file in @("$model.pt", 'config.json', 'thresholds.json')) {
        Test-RequiredPath "models\stardist\$model\$file" 'StarDist PyTorch asset' | Out-Null
    }
}
foreach ($file in @('dsb2018_heavy_augment.pb', 'he_heavy_augment.pb', 'aggr.pb', 'NucleiFoci.pb')) {
    Test-RequiredPath "stardist_models\$file" 'StarDist-QP model' | Out-Null
}
foreach ($model in @('brightfield_nuclei', 'fluorescence_nuclei_and_cells', 'single_channel_nuclei')) {
    foreach ($file in @('instanseg.pt', 'rdf.yaml')) {
        Test-RequiredPath "models\instanseg\$model\$file" 'CI DL InstanSeg asset' | Out-Null
    }
}
foreach ($model in @('general', 'hybiss', 'synth_complex', 'synth_3d', 'smfish_3d', 'fluo_live')) {
    foreach ($file in @('best.pt', 'config.yaml', 'thresholds.yaml')) {
        Test-RequiredPath "models\spotiflow\models\$model\$file" 'Spotiflow asset' | Out-Null
    }
}
Test-RequiredPath 'models\microsam\vit_b_lm.pt' 'microSAM ViT-B checkpoint' | Out-Null
Test-RequiredPath 'models\microsam\vit_t_lm.pt' 'microSAM ViT-Tiny checkpoint' | Out-Null
$fluoresfmReady = $true
foreach ($file in @('epoch_0_iter_700000.pt', 'open_clip_pytorch_model.bin',
        'tokenizer\config.json', 'tokenizer\tokenizer_config.json', 'tokenizer\vocab.txt')) {
    if (-not (Test-RequiredPath "models\fluoresfm\$file" 'FluoResFM asset')) {
        $fluoresfmReady = $false
    }
}
if (-not $fluoresfmReady) {
    Write-Check 'INFO' 'Install FluoResFM with tools\Install-FluoResFMModels.ps1 and rerun diagnostics.'
}

Write-Host ""
Write-Host "---- Extension jars ----"
Add-Type -AssemblyName System.IO.Compression.FileSystem
Test-ExpectedJar 'qupath-ci-dl-segmentation' 'CI DL Segmentation' 'qupath.ext.cidl.CiDeepLearningExtension' `
    -Resources @('qupath/ext/cidl/backend.py', 'qupath/ext/cidl/workspace.css', 'qupath/ext/cidl/WorkflowSegmentation.class',
        'qupath/ext/cidl/ExpansionMethod.class', 'qupath/ext/cidl/PythonExpansion.class',
        'qupath/ext/cidl/IntensityMethod.class', 'qupath/ext/cidl/PythonIntensity.class')
Test-ExpectedJar 'qupath-ci-pixel-classifier' 'CI Pixel Classifier' 'qupath.ext.cipixel.CiPixelClassifierExtension' `
    -Resources @('qupath/ext/cipixel/WorkflowPixels.class')
Test-ExpectedJar 'qupath-ci-trackastra' 'CI Trackastra' 'qupath.ext.citrack.CITrackastraExtension' `
    -Resources @('qupath/ext/citrack/WorkflowTracking.class', 'qupath/ext/citrack/link.py', 'META-INF/qupath-ci/skills/qupath-ci-trackastra/SKILL.md')
foreach ($tracker in 'general_2d','ctc') {
    foreach ($file in 'config.yaml','train_config.yaml','model.pt','download.json') {
        Test-RequiredPath "models/trackastra/$tracker/$file" 'Trackastra asset' | Out-Null
    }
}
Test-ExpectedJar 'qupath-ci-object-classifier' 'CI Object Classifier' 'qupath.ext.ciobjects.CIObjectClassifierExtension' `
    -Resources @('qupath/ext/ciobjects/WorkflowObjects.class', 'META-INF/qupath-ci/skills/qupath-ci-object-classifier/SKILL.md')
Test-ExpectedJar 'qupath-ci-drift-correction' 'CI Drift Correction' 'qupath.ext.cidrift.CIDriftCorrectionExtension' `
    -Resources @('qupath/ext/cidrift/WorkflowDriftCorrection.class', 'META-INF/qupath-ci/skills/qupath-ci-drift-correction/SKILL.md')
Test-ExpectedJar 'qupath-ci-workflow' 'CI Workflow' 'qupath.ext.ciworkflow.CIWorkflowExtension' `
    -Resources @('qupath/ext/ciworkflow/graph/index.html', 'qupath/ext/ciworkflow/compact_ngff.py', 'qupath/ext/ciworkflow/WorkflowRunDirectory.class',
        'qupath/ext/ciworkflow/WorkflowMeasureFrames.class', 'qupath/ext/ciworkflow/WorkflowCompareSegmentations.class')
Test-ExpectedJar 'qupath-ci-hcs-ome-zarr' 'CI HCS' 'qupath.ext.cihcs.CIHcsExtension' `
    -Resources @('qupath/ext/cihcs/HcsServerBuilder.class', 'qupath/ext/cihcs/WorkflowHcsPlate.class',
        'qupath/ext/cihcs/HcsPlateProvider.class', 'qupath/ext/cihcs/hcs.css')
Test-ExpectedJar 'qupath-ci-omero' 'CI OMERO' 'qupath.ext.ciomero.CIOmeroExtension' `
    -Resources @('qupath/ext/ciomero/WorkflowOmeroResults.class', 'META-INF/services/qupath.ext.cihcs.HcsPlateProvider')
Test-ExpectedJar 'qupath-ci-analysis' 'CI Analysis' 'qupath.ext.cianalysis.CIAnalysisExtension' `
    -Resources @('qupath/ext/cianalysis/SaveResults.class', 'qupath/ext/cianalysis/results-report.py',
        'qupath/ext/cianalysis/WorkflowInteractiveAnalysis.class', 'qupath/ext/cianalysis/interactive-charts.py',
        'qupath/ext/cianalysis/WorkflowPlateAnalysis.class', 'qupath/ext/cianalysis/WorkflowTrackAnalysis.class',
        'qupath/ext/cianalysis/plate-analysis.py', 'qupath/ext/cianalysis/track-analysis.py', 'qupath/ext/cianalysis/workflow-report.py')
Test-ExpectedJar 'qupath-ci-mcp-server' 'CI MCP Server' 'qupath.ext.cimcp.CIMcpServer'
Test-ExpectedJar 'qupath-extension-stardist' 'StarDist'
Test-ExpectedJar 'qupath-ci-deconvolve' 'CI Deconvolve' 'qupath.ext.cideconvolve.CIDeconvolveExtension' `
    -Resources @('qupath/ext/cideconvolve/workspace.css', 'qupath/ext/cideconvolve/WorkflowDeconvolution.class')
Test-ExpectedJar 'qupath-ci-denoise' 'CI Denoise' 'qupath.ext.cidenoise.CIDenoiseExtension' `
    -Resources @('qupath/ext/cidenoise/workspace.css', 'qupath/ext/cidenoise/icon.png',
        'qupath/ext/cidenoise/noise2noise-fmd.onnx', 'qupath/ext/cidenoise/noise2noise-fmd.pt',
        'qupath/ext/cidenoise/cuda_worker.py', 'qupath/ext/cidenoise/fluoresfm_worker.py',
        'qupath/ext/cidenoise/fluoresfm_unet.py', 'qupath/ext/cidenoise/fluoresfm_attention.py',
        'qupath/ext/cidenoise/WorkflowDenoise.class')
Test-ExpectedJar 'qupath-ci-spectral-unmixing' 'CI Spectral Unmixing' 'qupath.ext.cispectralunmixing.CISpectralUnmixingExtension' `
    -Resources @('qupath/ext/cispectralunmixing/workspace.css', 'qupath/ext/cispectralunmixing/WorkflowUnmixing.class',
        'META-INF/licenses/cispectralunmixing/LICENSE', 'META-INF/licenses/cispectralunmixing/THIRD_PARTY.md')
Test-ExpectedJar 'qupath-ci-tools' 'CI Tools' 'qupath.ext.citools.CIToolsExtension' `
    -Resources @('qupath/ext/citools/workspace.css', 'qupath/ext/citools/WorkflowCalibration.class')
if (Get-ChildItem -LiteralPath (Join-Path $repoRoot 'QuPathExtensions\extensions') `
        -Filter 'qupath-extension-cideconvolve-*.jar' -File -ErrorAction SilentlyContinue) {
    Add-Fail 'A legacy CI Deconvolve JAR remains in the extensions folder. Keep only qupath-ci-deconvolve-*.jar.'
}
Test-ExpectedJar 'qupath-extension-omero' 'OMERO' 'qupath.ext.omero.gui.OmeroExtension'
$iceLibs = 'QuPathExtensions\extensions\catalogs\QuPath catalog\QuPath OMERO extension\v0.2.6\optional-dependencies\OMERO.java-5.6.17-ice36\libs'
foreach ($name in 'ice.jar', 'icegrid.jar', 'omero-blitz.jar', 'omero-gateway.jar', 'omero-model.jar') {
    Test-RequiredPath "$iceLibs\$name" 'OMERO.java Ice dependency' | Out-Null
}
Test-ExpectedJar 'qupath-extension-align' 'Align'
Test-ExpectedJar 'qupath-extension-stitching' 'Stitching'
Test-ExpectedJar 'qupath-extension-snapshots' 'Snapshots'

Write-Host ""
$smokeScript = 'tools\Test-CIExtensions.groovy'
$smokeReady = Test-RequiredPath $smokeScript 'CI extension smoke tests'

Write-Host ""
$python = Join-Path $repoRoot "PythonEnvs\qupathenv\python.exe"
$hasCuda = $false
if ((-not $Quick -or $Full) -and (Test-Path -LiteralPath $python -PathType Leaf)) {
    Write-Host '---- Python backends ----'
    $code = @'
from importlib import import_module
import sys

checks = {
    'PyTorch': ('torch',),
    'Cellpose 3': ('cellpose3_legacy.models',),
    'Cellpose-SAM and DINOv3': ('cellpose.models', 'dinov3.models.vision_transformer', 'transformers'),
    'StarDist PyTorch': ('cistardist_pytorch', 'stardist.geometry', 'onnx'),
    'InstanSeg': ('instanseg',),
    'CI DL cell expansion': ('numpy', 'scipy.ndimage'),
    'Trackastra': ('trackastra.model', 'dask.array'),
    'Spotiflow': ('spotiflow.model',),
    'microSAM': ('micro_sam.util',),
    'CI Deconvolve': ('ci_deconvolve',),
    'Compact OME-Zarr': ('ngff_zarr', 'numcodecs', 'dask.array'),
    'CI Analysis PDF reports': ('reportlab', 'resvg_py'),
}
print('Python ' + sys.version.split()[0], flush=True)
failed = False
for name, modules in checks.items():
    available = True
    for module in modules:
        try:
            imported = import_module(module)
            if module == 'torch':
                print(f'torch={imported.__version__}, CUDA available={imported.cuda.is_available()}', flush=True)
        except Exception as error:
            print(f'[FAIL] {name} ({module}): {type(error).__name__}: {error}', flush=True)
            available = False
            failed = True
    if available:
        print(f'[PASS] {name} imports', flush=True)
raise SystemExit(int(failed))
'@
    $pythonOutput = $code | & $python - | ForEach-Object { Write-Host $_; $_ }
    $hasCuda = [bool]($pythonOutput -match '^torch=.*CUDA available=True$')
    if ($LASTEXITCODE -eq 0) {
        Write-Check "PASS" "Python backend imports succeeded"
    } else {
        Add-Fail "Python backend imports failed"
    }
}

if ($Full -and (Test-Path -LiteralPath $python -PathType Leaf)) {
    Write-Host "---- Offline Spotiflow prediction ----"
    $spotiflowTest = 'tools/Test-SpotiflowOffline.py'
    if (Test-RequiredPath $spotiflowTest 'Offline Spotiflow prediction test') {
        & $python (Join-Path $repoRoot $spotiflowTest) $repoRoot
        if ($LASTEXITCODE -ne 0) { Add-Fail "Offline Spotiflow prediction or model ZIP verification failed." }
    }
}

if ($Full -and $smokeReady) {
    Write-Host ""
    Write-Host "---- Full smoke tests ----"
    $console = Join-Path $repoRoot 'QuPath-v0.7.1-Windows\QuPath-0.7.1 (console).exe'
    if (Test-Path -LiteralPath $console -PathType Leaf) {
        $env:QUPATH_BASE = $repoRoot
        $testFluoresfm = $fluoresfmReady -and $hasCuda
        $env:QUPATH_DIAGNOSTICS_TEST_FLUORESFM = if ($testFluoresfm) { '1' } else { '0' }
        if ($fluoresfmReady -and -not $hasCuda) {
            Write-Check 'INFO' 'FluoResFM inference skipped because PyTorch CUDA is unavailable.'
        }
        # The QuPath CLI loads the profile's extensions before the Groovy script starts.
        $hasher = [Security.Cryptography.SHA256]::Create()
        try {
            $pathBytes = [Text.Encoding]::UTF8.GetBytes($repoRoot.ToUpperInvariant())
            $profileId = [BitConverter]::ToString($hasher.ComputeHash($pathBytes), 0, 8).Replace('-', '').ToLowerInvariant()
        } finally { $hasher.Dispose() }
        $profile = "-Dqupath.prefs.name=io.github.qupath/standalone-full-diagnostics-$profileId"
        $output = & $console -q $profile `
            script (Join-Path $repoRoot $smokeScript) | ForEach-Object { Write-Host $_; $_ }
        $exitCode = $LASTEXITCODE
        $markers = [ordered]@{
            CI_DECONVOLVE_SMOKE_OK = 'CI Deconvolve'
            CI_DENOISE_SMOKE_OK = 'CI Denoise'
            CI_SPECTRAL_UNMIXING_SMOKE_OK = 'CI Spectral Unmixing'
            CI_TOOLS_SMOKE_OK = 'CI Tools'
            CI_PIXEL_SMOKE_OK = 'CI Pixel Classifier'
            CI_DL_SMOKE_OK = 'CI DL Segmentation'
            CI_WORKFLOW_BUNDLE_SMOKE_OK = 'CI Workflow, Analysis, Object Classifier and MCP'
        }
        if ($testFluoresfm) { $markers['FLUORESFM_SMOKE_OK'] = 'FluoResFM CUDA inference and export' }
        foreach ($marker in $markers.Keys) {
            if ($output -contains $marker) {
                Write-Check 'PASS' "$($markers[$marker]) smoke test"
            } else {
                Add-Fail "$($markers[$marker]) smoke test did not complete successfully. See the QuPath output above."
            }
        }
        if ($exitCode -ne 0) { Add-Fail "QuPath smoke tests exited with code $exitCode." }
    }
}

Write-Host ""
Write-Host "========== Summary =========="
Write-Host ("Failures: {0}" -f $failures.Count)
Write-Host ("Warnings: {0}" -f $warnings.Count)

if ($failures.Count -gt 0) {
    exit 1
}
exit 0
