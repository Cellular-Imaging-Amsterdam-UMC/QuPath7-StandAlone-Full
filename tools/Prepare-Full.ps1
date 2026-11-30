param(
    [Parameter(Mandatory)][string]$BaseStandalone,
    [Parameter(Mandatory)][string]$CiSegmentation
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$base = (Resolve-Path -LiteralPath $BaseStandalone).Path
$ci = (Resolve-Path -LiteralPath $CiSegmentation).Path
if ($base -eq $root) { throw 'BaseStandalone must be a separate original portable installation.' }

function Copy-Directory($source, $destination) {
    if (-not (Test-Path -LiteralPath $source -PathType Container)) { throw "Missing source folder: $source" }
    & robocopy $source $destination /E /XJ /R:1 /W:1 /MT:8 /XD __pycache__ /XF *.pyc *.pdb /NFL /NDL /NP
    if ($LASTEXITCODE -ge 8) { throw "Could not copy $source." }
}

foreach ($folder in 'QuPath-v0.7.0-Windows', 'cellpose_models', 'stardist_models', 'instanseg_models', 'spotiflow_models') {
    Copy-Directory (Join-Path $base $folder) (Join-Path $root $folder)
}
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

# Spotiflow looks up its registered ZIPs even when the model folders already exist.
$spotiflowCache = Join-Path $root 'spotiflow_models/models'
$prepareSpotiflow = @'
from pathlib import Path
import sys

from spotiflow.model.pretrained import get_pretrained_model_path, list_registered

cache = Path(sys.argv[1])
for name in list_registered():
    print(get_pretrained_model_path(name, cache_dir=cache))
'@
$prepareSpotiflow | & $python - $spotiflowCache
if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the offline Spotiflow cache.' }

foreach ($folder in 'cellpose3', 'cellpose-sam', 'stardist', 'instanseg') {
    Copy-Directory (Join-Path $ci "models/$folder") (Join-Path $root "models/$folder")
}
$expected = @{ 'cpdino' = 1213987717L; 'cpdino-vitb' = 343599997L }
foreach ($model in $expected.Keys) {
    $file = Join-Path $root "models/cellpose-sam/$model"
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        & curl.exe -fLsS --retry 3 "https://huggingface.co/mouseland/cellpose-sam/resolve/main/$model" --output "$file.partial"
        if ($LASTEXITCODE -ne 0 -or (Get-Item -LiteralPath "$file.partial").Length -ne $expected[$model]) {
            throw "Could not download the expected $model checkpoint."
        }
        Move-Item -LiteralPath "$file.partial" -Destination $file
    }
    if ((Get-Item -LiteralPath $file).Length -ne $expected[$model]) { throw "Unexpected size for $file." }
}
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
& (Join-Path $PSScriptRoot 'Update-QuPathExtensions.ps1')
Write-Host '[PASS] Runtime and local model caches prepared.'
