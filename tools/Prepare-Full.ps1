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
Write-Host '[PASS] Runtime and local model caches prepared.'
