param(
    [Parameter(Mandatory)][string]$BaseStandalone,
    [Parameter(Mandatory)][string]$CiSegmentation
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$base = (Resolve-Path -LiteralPath $BaseStandalone).Path
$ci = (Resolve-Path -LiteralPath $CiSegmentation).Path
if ($base -eq $root) { throw 'BaseStandalone must be a separate original portable installation.' }

function Copy-Directory($source, $destination, [string[]]$excludedFiles = @()) {
    if (-not (Test-Path -LiteralPath $source -PathType Container)) { throw "Missing source folder: $source" }
    & robocopy $source $destination /E /XJ /R:1 /W:1 /MT:8 /XD __pycache__ /XF *.pyc *.pdb @excludedFiles /NFL /NDL /NP
    if ($LASTEXITCODE -ge 8) { throw "Could not copy $source." }
}

$runtime = 'QuPath-v0.7.1-Windows'
if (-not (Test-Path -LiteralPath (Join-Path $root "$runtime/QuPath-0.7.1.exe") -PathType Leaf)) {
    Copy-Directory (Join-Path $base $runtime) (Join-Path $root $runtime)
}
Copy-Directory (Join-Path $base 'stardist_models') (Join-Path $root 'stardist_models')
$prefix = Join-Path $root 'PythonEnvs/qupathenv'
if (-not (Test-Path -LiteralPath (Join-Path $prefix 'python.exe'))) {
    Copy-Directory (Join-Path $base 'PythonEnvs/qupathenv') $prefix
}
$python = Join-Path $prefix 'python.exe'
& $python -c "import sys; assert sys.version_info[:2] == (3, 12), sys.version"
if ($LASTEXITCODE -ne 0) { throw 'Use a QuPath portable source with Python 3.12 for the shared environment.' }
$env:PATH = "$prefix;$prefix\Library\bin;$prefix\Scripts;$env:PATH"
& $python -m pip install -r (Join-Path $root 'PythonEnvs/requirements-models.txt')
if ($LASTEXITCODE -ne 0) { throw 'Dependency installation failed.' }
& $python -m pip check
if ($LASTEXITCODE -ne 0) { throw 'The shared Python environment has inconsistent dependencies.' }

# CI DL reads extracted Spotiflow model folders directly.
$spotiflow = Join-Path $root 'models/spotiflow'
if (-not (Test-Path -LiteralPath (Join-Path $spotiflow 'models') -PathType Container)) {
    $source = @('models/spotiflow', 'spotiflow_models') | ForEach-Object { Join-Path $base $_ } |
        Where-Object { Test-Path -LiteralPath (Join-Path $_ 'models') -PathType Container } | Select-Object -First 1
    if ($source) { Copy-Directory $source $spotiflow @('*.zip') }
}
$spotiflowCache = Join-Path $spotiflow 'models'
foreach ($name in 'general', 'hybiss', 'synth_complex', 'synth_3d', 'smfish_3d', 'fluo_live') {
    foreach ($asset in 'config.yaml', 'best.pt', 'thresholds.yaml') {
        $path = Join-Path $spotiflowCache "$name/$asset"
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Missing extracted Spotiflow model file: $path. Supply the unpacked model folder."
        }
    }
}

$cellposeModels = & (Join-Path $PSScriptRoot 'Get-CellposeModelAssets.ps1')
foreach ($family in $cellposeModels.Required.Keys) {
    $source = Join-Path $ci "models/$family"
    $destination = Join-Path $root "models/$family"
    if (Test-Path -LiteralPath $source -PathType Container) {
        & robocopy $source $destination @($cellposeModels.Required[$family]) /R:1 /W:1 /NFL /NDL /NP
        if ($LASTEXITCODE -ge 8) { throw "Could not copy $source." }
    }
}
Copy-Directory (Join-Path $ci 'models/instanseg') (Join-Path $root 'models/instanseg')
& (Join-Path $PSScriptRoot 'Install-CellposeModels.ps1')
$microDirectory = (New-Item -ItemType Directory -Force (Join-Path $root 'models/microsam')).FullName
function Install-MicroSamModel([string]$FileName, [string]$Hash, [string[]]$Urls) {
    $file = Join-Path $microDirectory $FileName
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        foreach ($url in $Urls) {
            & curl.exe -fLsS --connect-timeout 15 --max-time 180 $url --output "$file.partial"
            if ($LASTEXITCODE -eq 0 -and (Get-FileHash -LiteralPath "$file.partial").Hash -eq $Hash) {
                Move-Item -LiteralPath "$file.partial" -Destination $file
                break
            }
        }
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "Could not download the verified µSAM checkpoint $FileName."
        }
    }
    if ((Get-FileHash -LiteralPath $file).Hash -ne $Hash) {
        throw "Unexpected checkpoint checksum for $FileName."
    }
}
Install-MicroSamModel 'vit_b_lm.pt' 'ffe862fa5b58d78375506041faf0eb3927ced5b5391e8be383e6d7ac07aed924' @(
    'https://uk1s3.embassy.ebi.ac.uk/public-datasets/bioimage.io/diplomatic-bug/1.2/files/vit_b.pt'
    'https://huggingface.co/amorsi/micro-sam-vit-b-lm/resolve/main/model.pt'
)
Install-MicroSamModel 'vit_t_lm.pt' '32b92ab64959088878a1cc3e52b9b64aaa0ba4b24c98e9959746d7390bec7b7a' @(
    'https://uk1s3.embassy.ebi.ac.uk/public-datasets/bioimage.io/faithful-chicken/1.1/files/vit_t.pt'
    'https://huggingface.co/amorsi/micro-sam-vit-t-lm/resolve/main/model.pt'
)
& (Join-Path $PSScriptRoot 'Install-FluoResFMModels.ps1')
& (Join-Path $PSScriptRoot 'Install-TrackastraModels.ps1')
& (Join-Path $PSScriptRoot 'Update-QuPathExtensions.ps1')
Write-Host '[PASS] Runtime and local model caches prepared.'
