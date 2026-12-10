$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$cellposeModels = & (Join-Path $PSScriptRoot 'Get-CellposeModelAssets.ps1')
$sources = @{
    'cellpose3' = 'https://www.cellpose.org/models'
    'cellpose-sam' = 'https://huggingface.co/mouseland/cellpose-sam/resolve/main'
}
$expectedSize = @{ 'cpsam_v2' = 1233586851L; 'cpdino' = 1213987717L; 'cpdino-vitb' = 343599997L }

function Test-ModelFile([string]$Path, [string]$Model) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $length = (Get-Item -LiteralPath $Path).Length
    return $length -gt 0 -and (!$expectedSize.ContainsKey($Model) -or $length -eq $expectedSize[$Model])
}

foreach ($family in @('cellpose3', 'cellpose-sam')) {
    $directory = Join-Path $root "models/$family"
    New-Item -ItemType Directory -Force -Path $directory | Out-Null
    foreach ($model in $cellposeModels.Required[$family]) {
        $file = Join-Path $directory $model
        if (Test-ModelFile $file $model) { continue }
        $partial = "$file.partial"
        $url = "$($sources[$family])/$model"
        & curl.exe -fLsS --retry 3 $url --output $partial
        if ($LASTEXITCODE -ne 0 -or !(Test-ModelFile $partial $model)) {
            throw "Cannot install the expected checkpoint asset $model from $url."
        }
        Move-Item -LiteralPath $partial -Destination $file -Force
        Write-Host "[PASS] Installed $family/$model"
    }
}
Write-Host '[PASS] Required local Cellpose model assets verified.'