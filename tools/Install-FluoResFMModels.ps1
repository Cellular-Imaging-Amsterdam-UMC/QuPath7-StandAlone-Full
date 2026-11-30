$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$prefix = Join-Path $root 'PythonEnvs/qupathenv'
$python = Join-Path $prefix 'python.exe'
if (-not (Test-Path -LiteralPath $python -PathType Leaf)) {
    throw 'Install the standalone Python environment before installing FluoResFM.'
}

# Use the downloader from the CI Denoise version bundled with Standalone Full.
$revision = 'de83ec7618e2a21f4cfb9d58fd1de02dd8e09d1c'
$sha256 = 'e0d1cb6f3c4ab11255b53e679d3fbadb72f63969fabde343d20e70ab9d1ad4c7'
$download = "https://raw.githubusercontent.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-denoise/$revision/tools/fetch_fluoresfm.py"
$cache = (New-Item -ItemType Directory -Force (Join-Path $root 'dist/fluoresfm-download')).FullName
$script = Join-Path $cache 'fetch_fluoresfm.py'
if (-not (Test-Path -LiteralPath $script -PathType Leaf) -or (Get-FileHash -LiteralPath $script).Hash -ne $sha256) {
    $partial = Join-Path $cache "$([guid]::NewGuid()).partial"
    try {
        & curl.exe -fLsS --connect-timeout 20 --retry 3 $download --output $partial
        if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath $partial).Hash -ne $sha256) {
            throw 'Could not download the verified CI Denoise FluoResFM installer.'
        }
        Move-Item -LiteralPath $partial -Destination $script -Force
    } finally {
        if (Test-Path -LiteralPath $partial -PathType Leaf) { Remove-Item -LiteralPath $partial -Force }
    }
}

$previousPath = $env:PATH
try {
    $env:PATH = "$prefix;$prefix\Library\bin;$prefix\Scripts;$previousPath"
    & $python -X utf8 $script (Join-Path $root 'models/fluoresfm')
    if ($LASTEXITCODE -ne 0) { throw 'FluoResFM installation or checksum verification failed.' }
} finally {
    $env:PATH = $previousPath
}