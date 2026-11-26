# Keep the BIOP Cellpose 3 scripts working in the shared CP3 + CP4 environment.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$prefix = Join-Path $root "PythonEnvs\qupathenv"
$env:PATH = "$prefix;$prefix\Library\bin;$prefix\Scripts;$env:PATH"
$env:CELLPOSE3_LEGACY_LOCAL_MODELS_PATH = Join-Path $root "models\cellpose3"
$env:PYTHONNOUSERSITE = "1"
$arguments = @($args)
$module = [Array]::IndexOf($arguments, "-m")
if ($module -ge 0 -and $module + 1 -lt $arguments.Count -and $arguments[$module + 1] -eq "cellpose") {
    $arguments[$module + 1] = "cellpose3_legacy"
}
& (Join-Path $prefix "python.exe") @arguments
exit $LASTEXITCODE
