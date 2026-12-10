param(
    [string]$OutputPath = "",
    [switch]$DryRun,
    [string]$SevenZipPath = "",
    [string]$SourceCommit = ""
)

$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$repoParent = Split-Path -Parent $repoRoot
$rootName = Split-Path -Leaf $repoRoot
$cellposeModels = & (Join-Path $repoRoot 'tools/Get-CellposeModelAssets.ps1')

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $OutputPath = Join-Path $PSScriptRoot ("{0}_portable_{1}.zip" -f $rootName, $stamp)
} elseif (-not [IO.Path]::IsPathRooted($OutputPath)) {
    $OutputPath = Join-Path (Get-Location).Path $OutputPath
}
$OutputPath = [IO.Path]::GetFullPath($OutputPath)
if ([IO.Path]::GetExtension($OutputPath) -ne ".zip") {
    throw "OutputPath must end in .zip: $OutputPath"
}
if (Test-Path -LiteralPath $OutputPath) {
    throw "Output ZIP already exists: $OutputPath"
}

$requiredPaths = @(
    "RunQuPath7.1.cmd",
    "RunDiagnostics.cmd",
    "tools\FullEnvironment.cmd",
    "PythonEnvs\requirements-models.txt",
    "tools\Get-CellposeModelAssets.ps1",
    "tools\Install-CellposeModels.ps1",
    "models\stardist\SD_Nuclei_Versatile\config.json",
    "models\instanseg\single_channel_nuclei\instanseg.pt",
    "models\microsam\vit_b_lm.pt",
    "models\microsam\vit_t_lm.pt",
    "models\fluoresfm\epoch_0_iter_700000.pt",
    "models\fluoresfm\open_clip_pytorch_model.bin",
    "models\fluoresfm\tokenizer\config.json",
    "models\fluoresfm\tokenizer\tokenizer_config.json",
    "models\fluoresfm\tokenizer\vocab.txt",
    "models\spotiflow\models\general\best.pt",
    "QuPath-v0.7.1-Windows\QuPath-0.7.1.exe",
    "QuPath-v0.7.1-Windows\QuPath-0.7.1 (console).exe",
    "QuPathPrefs\QuPathPlus.xml",
    "QuPathPrefs\BootstrapAndImportPrefs.groovy",
    "QuPathExtensions\extensions",
    "QuPathSharedScripts\README.md",
    "PythonEnvs\qupathenv\python.exe",
    "PythonEnvs\requirements-cuda.txt",
    "PythonEnvs\requirements-cpu.txt",
    "tools\Install-FluoResFMModels.ps1",
    "tools\RunDiagnostics.ps1",
    "tools\Test-SpotiflowOffline.py",
    "tools\Test-CIExtensions.groovy",
    "tools\CheckExtensionCatalog.ps1",
    "tools\BuildManifest.ps1"
)
$requiredPaths += foreach ($family in $cellposeModels.Required.Keys) {
    foreach ($asset in $cellposeModels.Required[$family]) { "models\$family\$asset" }
}
$ciDl = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'QuPathExtensions/extensions') -File |
    Where-Object Name -match '^qupath-ci-dl-segmentation-[0-9]+\.[0-9]+\.[0-9]+\.jar$')
if ($ciDl.Count -ne 1) { throw 'Install exactly one CI DL Segmentation JAR before packaging.' }
$requiredPaths += "QuPathExtensions\extensions\$($ciDl[0].Name)"
$ciDenoise = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'QuPathExtensions/extensions') -File |
    Where-Object Name -match '^qupath-ci-denoise-[0-9]+\.[0-9]+\.[0-9]+\.jar$')
if ($ciDenoise.Count -ne 1) { throw 'Install exactly one CI Denoise JAR before packaging.' }
$requiredPaths += "QuPathExtensions\extensions\$($ciDenoise[0].Name)"
$ciSpectralUnmixing = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'QuPathExtensions/extensions') -File |
    Where-Object Name -match '^qupath-ci-spectral-unmixing-[0-9]+\.[0-9]+\.[0-9]+\.jar$')
if ($ciSpectralUnmixing.Count -ne 1) { throw 'Install exactly one CI Spectral Unmixing JAR before packaging.' }
$requiredPaths += "QuPathExtensions\extensions\$($ciSpectralUnmixing[0].Name)"
$ciTools = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'QuPathExtensions/extensions') -File |
    Where-Object Name -match '^qupath-ci-tools-[0-9]+\.[0-9]+\.[0-9]+\.jar$')
if ($ciTools.Count -ne 1) { throw 'Install exactly one CI Tools JAR before packaging.' }
$requiredPaths += "QuPathExtensions\extensions\$($ciTools[0].Name)"
foreach ($stem in 'qupath-ci-workflow', 'qupath-ci-analysis', 'qupath-ci-mcp-server', 'qupath-ci-object-classifier',
        'qupath-ci-hcs-ome-zarr', 'qupath-ci-omero') {
    $pattern = '^' + [regex]::Escape($stem) + '-[0-9]+\.[0-9]+\.[0-9]+\.jar$'
    $bundled = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'QuPathExtensions/extensions') -File |
        Where-Object Name -match $pattern)
    if ($bundled.Count -ne 1) { throw "Install exactly one $stem JAR before packaging." }
    $requiredPaths += "QuPathExtensions\extensions\$($bundled[0].Name)"
}
$omero = 'QuPathExtensions\extensions\catalogs\QuPath catalog\QuPath OMERO extension\v0.2.6'
$requiredPaths += "$omero\main-jar\qupath-extension-omero-0.2.6.jar"
$requiredPaths += 'QuPathExtensions\extensions\catalogs\registry.json'
$iceLibs = "$omero\optional-dependencies\OMERO.java-5.6.17-ice36\libs"
foreach ($name in 'ice.jar', 'icegrid.jar', 'omero-blitz.jar', 'omero-gateway.jar', 'omero-model.jar') {
    $requiredPaths += "$iceLibs\$name"
}
$missing = foreach ($relativePath in $requiredPaths) {
    if (-not (Test-Path -LiteralPath (Join-Path $repoRoot $relativePath))) { $relativePath }
}
if ($missing) {
    throw "Cannot create portable ZIP. Required paths are missing:`n  $($missing -join "`n  ")"
}

if ([string]::IsNullOrWhiteSpace($SevenZipPath)) {
    $candidates = @(
        (Get-Command 7z.exe, 7za.exe -CommandType Application -ErrorAction SilentlyContinue).Source
        (Join-Path $repoRoot "tools\7zip\7z.exe")
        (Join-Path $repoRoot "tools\7-Zip\7z.exe")
        (Join-Path $PSScriptRoot "7z.exe")
        (Join-Path $env:ProgramFiles "7-Zip\7z.exe")
        if (${env:ProgramFiles(x86)}) { Join-Path ${env:ProgramFiles(x86)} "7-Zip\7z.exe" }
    )
    $SevenZipPath = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
}
if (-not $SevenZipPath -or -not (Test-Path -LiteralPath $SevenZipPath -PathType Leaf)) {
    throw "7-Zip was not found. Install it or pass -SevenZipPath with the path to 7z.exe."
}
$SevenZipPath = (Resolve-Path -LiteralPath $SevenZipPath).Path

# Keep the existing release exclusions. Apply bytecode exclusions at every depth.
$excludedPaths = @(
    ".git", ".gitignore", "createzip", "dist", "releases_zips", "QuPath-Course.zip", "spotiflow_cache",
    "models\spotiflow\models\*.zip",
    "manifest.local.json", "PythonEnvs\qupathenv\Scripts\.portable_prefix",
    "PythonEnvs\cellpose3_spotiflow", "QuPathExtensions\ci-dl-library.json", "QuPathExtensions\ci-dl-library.json.lock", "QuPathExtensions\ci-dl-models",
    "extensions_test\qupath-extension-smoke-project", "extensions_test\spotiflow-cli-test",
    "extensions_test\spotiflow-temp", "extensions_test\cideconvolve-smoke-test",
    "extensions_test\cideconvolve-smoke-test-trial*", "extensions_test\segmentation_extension_montage.png",
    "extensions_test\cideconvolve_extension_montage.png"
)
$excludedPaths += foreach ($family in $cellposeModels.Retired.Keys) {
    foreach ($model in $cellposeModels.Retired[$family]) { "models\$family\$model" }
}
$exclusions = @($excludedPaths | ForEach-Object { "-x!$rootName\$_" })
$exclusions += @("-xr!__pycache__", "-xr!*.pyc", "-xr!*.pyo", "-xr!$rootName\PythonEnvs\qupathenv\*.pdb")

Write-Host "[INFO] Repository : $repoRoot"
Write-Host "[INFO] Output ZIP : $OutputPath"
Write-Host "[INFO] 7-Zip      : $SevenZipPath (ZIP, Deflate, level 3)"
if ($DryRun) {
    Write-Host "[DRYRUN] Required paths and 7-Zip verified."
    exit 0
}

$outputDir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $outputDir -PathType Container)) {
    New-Item -ItemType Directory -Path $outputDir | Out-Null
}
$partial = Join-Path $outputDir (([guid]::NewGuid()).ToString("N") + ".partial.zip")
$parentPrefix = $repoParent.TrimEnd('\') + '\'
if ($partial.StartsWith($repoRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
    $exclusions += "-x!$($partial.Substring($parentPrefix.Length))"
}

$manifestArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $repoRoot "tools\BuildManifest.ps1"))
if ($SourceCommit) { $manifestArgs += @('-SourceCommit', $SourceCommit) }
& powershell.exe @manifestArgs
if ($LASTEXITCODE -ne 0) { throw "Manifest generation failed with exit code $LASTEXITCODE" }

try {
    Push-Location -LiteralPath $repoParent
    try {
        & $SevenZipPath a -tzip -mm=Deflate -mx=3 -mmt=on -bt $partial @exclusions -- $rootName
        if ($LASTEXITCODE -ne 0) { throw "7-Zip creation failed with exit code $LASTEXITCODE" }
    } finally {
        Pop-Location
    }

    Write-Host "[INFO] Testing the ZIP and verifying launcher files..."
    & $SevenZipPath t -bd -- $partial
    if ($LASTEXITCODE -ne 0) { throw "7-Zip integrity test failed with exit code $LASTEXITCODE" }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($partial)
    try {
        foreach ($relativePath in $requiredPaths) {
            $entryName = "$rootName/$($relativePath.Replace('\', '/'))"
            if ((Get-Item -LiteralPath (Join-Path $repoRoot $relativePath)).PSIsContainer) { $entryName += '/' }
            if ($null -eq $archive.GetEntry($entryName)) {
                throw "The ZIP is missing a required entry: $entryName"
            }
        }
        $cache = $archive.Entries | Where-Object { $_.FullName -match '(^|/)__pycache__(/|$)|\.(pyc|pyo)$' } | Select-Object -First 1
        if ($cache) { throw "The ZIP contains a Python cache entry: $($cache.FullName)" }
    } finally {
        $archive.Dispose()
    }

    [IO.File]::Move($partial, $OutputPath)
} finally {
    if (Test-Path -LiteralPath $partial -PathType Leaf) { Remove-Item -LiteralPath $partial -Force }
}

$zipFile = Get-Item -LiteralPath $OutputPath
Write-Host ("[PASS] Created and verified {0:N1} MB ZIP: {1}" -f ($zipFile.Length / 1MB), $OutputPath)
Write-Host "Extract the ZIP and run $rootName\RunQuPath7.1.cmd"

