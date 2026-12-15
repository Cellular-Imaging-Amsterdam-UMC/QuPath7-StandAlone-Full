$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$python = Join-Path $root 'PythonEnvs/qupathenv/python.exe'
if (!(Test-Path -LiteralPath $python)) { throw "Install the portable Python environment first." }
& $python -X utf8 (Join-Path $PSScriptRoot 'install_trackastra.py') (Join-Path $root 'models/trackastra')
if ($LASTEXITCODE) {throw 'Could not verify the Trackastra models.'}
