$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$jar = Join-Path $root 'QuPathExtensions/extensions/catalogs/QuPath-BIOP catalog/QuPath ABBA extension/v0.5.0/main-jar/qupath-extension-abba-0.5.0.jar'
$example = 'scripts/example_manipulate_atlas_annotations.groovy'
$alias = 'scripts/Code_snippets.groovy'

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($jar)
try {
    $entry = $archive.GetEntry($alias)
    if ($null -ne $entry -and $entry.Length -gt 0) {
        Write-Host '[PASS] ABBA already contains the Code snippets resource.'
        return
    }
} finally { $archive.Dispose() }

# Limit this repair to the official ABBA 0.5.0 release asset.
$officialHash = '0e27fc8486bfb20b917c787c4bd5d8463aefd4f3ec0bf5bb160436af7a53b1d3'
if ((Get-FileHash -LiteralPath $jar -Algorithm SHA256).Hash -ne $officialHash) {
    throw 'The ABBA JAR differs from the official 0.5.0 release.'
}
if (Get-Process -Name 'QuPath*' -ErrorAction SilentlyContinue) {
    throw 'Close QuPath before repairing the ABBA JAR.'
}

$staged = "$jar.$([guid]::NewGuid().ToString('N')).partial"
$backupDirectory = New-Item -ItemType Directory -Force (Join-Path $root 'dist/abba')
$backup = Join-Path $backupDirectory.FullName "qupath-extension-abba-0.5.0-$([guid]::NewGuid().ToString('N')).jar"
try {
    Copy-Item -LiteralPath $jar -Destination $staged
    $archive = [IO.Compression.ZipFile]::Open($staged, 'Update')
    try {
        $original = $archive.GetEntry($example)
        $replacement = $archive.CreateEntry($alias)
        $replacement.LastWriteTime = $original.LastWriteTime
        $source = $original.Open()
        try {
            $target = $replacement.Open()
            try { $source.CopyTo($target) } finally { $target.Dispose() }
        } finally { $source.Dispose() }
    } finally { $archive.Dispose() }
    [IO.File]::Replace($staged, $jar, $backup)
    Write-Host "[PASS] Restored the ABBA Code snippets resource. Original release backed up to $backup"
} finally {
    if (Test-Path -LiteralPath $staged -PathType Leaf) { [IO.File]::Delete($staged) }
}
