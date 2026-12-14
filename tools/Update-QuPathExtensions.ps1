# Installs the QuPath 0.7 extension updates used by the portable build.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$app = Join-Path $root 'QuPath-v0.7.1-Windows/app'
$catalogs = Join-Path $root 'QuPathExtensions/extensions/catalogs'
$omero = Join-Path $catalogs 'QuPath catalog/QuPath OMERO extension'
$cache = (New-Item -ItemType Directory -Force (Join-Path $root 'dist/extension-updates')).FullName
if (Get-Process -Name 'QuPath*' -ErrorAction SilentlyContinue) {
    throw 'Close QuPath before updating the portable extensions.'
}

$checksums = @{
    'qupath-extension-djl-0.4.3.jar'                = '7d4c58186a605f5cc65c16b2644b14fac6556c3a427e75f118a09c8ff80de683'
    'qupath-extension-djl-0.4.3-javadoc.jar'        = '99995a63b1ce3da808d4b54b015a3e8132bb80833d5d6dc2bffc9ec759a62ea6'
    'qupath-extension-training-0.1.1.jar'           = '4a78e62fb92de3e5c5c65c46f4f385b45d4358fa9e143fe1c0670368451aec94'
    'qupath-extension-training-0.1.1-javadoc.jar'   = '4c82f1f774207cbecd4d213310fc8bc70d72feea7e3542cf581f3bc3f34a0d9a'
    'qupath-extension-omero-0.2.6.jar'               = '561dcd2382a492544fa35782d048395d320a92dda52505dfa5412e702aad6321'
    'qupath-extension-omero-0.2.6-javadoc.jar'      = 'ce5af67db64e9537da15e7ad9d50ab4486f299f92225cae23a3114b3cec62fa0'
    'OMERO.java-5.6.17-ice36.zip'                  = '7a3f0b973cf0d5e22a52342def681277384a6df356665fae3b71027af1b60ae7'
    'qupath-ci-denoise-0.4.5.jar'                  = 'c70da84781d6c13d21c8c8ad00c58b51636981cea66208e8654ce7801a1ba11c'
}

function Test-Asset([string]$Path, [string]$Name) {
    (Test-Path -LiteralPath $Path -PathType Leaf) -and (Get-FileHash -LiteralPath $Path).Hash -eq $checksums[$Name]
}

function Get-Asset([string]$Download, [string]$Name) {
    $path = Join-Path $cache $Name
    if (-not (Test-Asset $path $Name)) {
        $partial = "$path.partial"
        Invoke-WebRequest -Uri "$Download/$Name" -OutFile $partial
        if (-not (Test-Asset $partial $Name)) {
            throw "Unexpected checksum for $Name."
        }
        Move-Item -LiteralPath $partial -Destination $path -Force
    }
    return $path
}

function Install-Asset([string]$Download, [string]$Name, [string]$Target) {
    $path = Join-Path $Target $Name
    if (-not (Test-Asset $path $Name)) {
        New-Item -ItemType Directory -Force $Target | Out-Null
        Copy-Item -LiteralPath (Get-Asset $Download $Name) -Destination $Target
    }
}

$retired = Join-Path $cache ('retired-' + [guid]::NewGuid().ToString('N'))
$releases = @(
    @{ Slug = 'djl'; Before = '0.4.2'; After = '0.4.3' },
    @{ Slug = 'training'; Before = '0.1.0'; After = '0.1.1' }
)
foreach ($release in $releases) {
    $slug = $release.Slug
    $next = $release.After
    $download = "https://github.com/qupath/qupath-extension-$slug/releases/download/v$next"
    Install-Asset $download "qupath-extension-$slug-$next.jar" $app
    Install-Asset $download "qupath-extension-$slug-$next-javadoc.jar" (Join-Path $app 'docs')
}
$version = Join-Path $omero 'v0.2.6'
$download = 'https://github.com/qupath/qupath-extension-omero/releases/download/v0.2.6'
Install-Asset $download 'qupath-extension-omero-0.2.6.jar' (Join-Path $version 'main-jar')
Install-Asset $download 'qupath-extension-omero-0.2.6-javadoc.jar' (Join-Path $version 'javadocs-dependencies')
Install-Asset 'https://github.com/Cellular-Imaging-Amsterdam-UMC/qupath-ci-denoise/releases/download/v0.4.5' 'qupath-ci-denoise-0.4.5.jar' (Join-Path $root 'QuPathExtensions/extensions')
foreach ($oldVersion in '0.4.1','0.4.2','0.4.3','0.4.4') {
    $previousDenoise = Join-Path $root "QuPathExtensions/extensions/qupath-ci-denoise-$oldVersion.jar"
    if (Test-Path -LiteralPath $previousDenoise -PathType Leaf) {
        New-Item -ItemType Directory -Force -Path $retired | Out-Null
        Move-Item -LiteralPath $previousDenoise -Destination $retired
    }
}
$dependencies = Join-Path $version 'optional-dependencies'
$libs = Join-Path $dependencies 'OMERO.java-5.6.17-ice36/libs'
$requiredIce = 'ice.jar', 'icegrid.jar', 'omero-blitz.jar', 'omero-gateway.jar', 'omero-model.jar'
function Test-IceDependencies {
    foreach ($name in $requiredIce) {
        $file = Get-Item -LiteralPath (Join-Path $libs $name) -ErrorAction SilentlyContinue
        if (-not $file -or $file.PSIsContainer -or $file.Length -eq 0) { return $false }
    }
    return $true
}
if (-not (Test-IceDependencies)) {
    $archive = Get-Asset 'https://github.com/ome/openmicroscopy/releases/download/v5.6.17' 'OMERO.java-5.6.17-ice36.zip'
    Expand-Archive -LiteralPath $archive -DestinationPath $dependencies -Force
    if (-not (Test-IceDependencies)) { throw 'The OMERO.java Ice dependencies are incomplete.' }
}

foreach ($config in Get-ChildItem -LiteralPath $app -Filter '*.cfg' -File) {
    $original = [IO.File]::ReadAllText($config.FullName)
    $updated = $original
    foreach ($release in $releases) {
        $prefix = "qupath-extension-$($release.Slug)-"
        $updated = $updated.Replace($prefix + $release.Before, $prefix + $release.After)
    }
    if ($original -cne $updated) {
        New-Item -ItemType Directory -Force $retired | Out-Null
        Copy-Item -LiteralPath $config.FullName -Destination $retired
        [IO.File]::WriteAllText($config.FullName, $updated)
    }
}
$registry = Join-Path $catalogs 'registry.json'
$json = Get-Content -LiteralPath $registry -Raw | ConvertFrom-Json
$entry = $json.catalogs.extensions | Where-Object name -eq 'QuPath OMERO extension'
if ($null -eq $entry) { throw 'The QuPath catalog has no OMERO entry.' }
if ($entry.installedVersion -ne 'v0.2.6' -or -not $entry.optionalDependenciesInstalled) {
    $entry.installedVersion = 'v0.2.6'
    $entry.optionalDependenciesInstalled = $true
    $json | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $registry -Encoding UTF8
}
foreach ($release in $releases) {
    $stem = "qupath-extension-$($release.Slug)-$($release.Before)"
    foreach ($path in @( (Join-Path $app "$stem.jar"), (Join-Path $app "docs/$stem-javadoc.jar") )) {
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            New-Item -ItemType Directory -Force $retired | Out-Null
            Move-Item -LiteralPath $path -Destination $retired
        }
    }
}
Write-Host '[PASS] OMERO 0.2.6, DJL 0.4.3, QuPath Training 0.1.1 and CI Denoise 0.4.5 are installed.'

