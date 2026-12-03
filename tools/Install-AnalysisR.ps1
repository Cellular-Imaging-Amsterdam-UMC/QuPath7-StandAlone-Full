param([string]$InstallerPath)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$rHome = Join-Path $root 'REnvs\qupath-r'
$rscript = Join-Path $rHome 'bin\Rscript.exe'
$version = '4.6.2'
$checksum = 'B0B0053BAA1963B6D8A28C9642D50107EF9CE2F41C8B9A90E952846C8918B38A'
if (-not (Test-Path -LiteralPath $rscript -PathType Leaf)) {
    if (Test-Path -LiteralPath $rHome) {
        throw "The R directory exists without Rscript.exe. Check the installation at $rHome."
    }
    $staging = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('qupath-r-' + [guid]::NewGuid().ToString('N')))
    if ($InstallerPath) {
        $installer = (Resolve-Path -LiteralPath $InstallerPath).Path
    } else {
        $installer = Join-Path $staging.FullName "R-$version-win.exe"
        Invoke-WebRequest -Uri "https://cran.r-project.org/bin/windows/base/R-$version-win.exe" -OutFile $installer
    }
    if ((Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash -ne $checksum) {
        throw 'The downloaded R installer does not match the pinned SHA-256.'
    }
    $log = Join-Path $staging.FullName 'install.log'
    $arguments = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CURRENTUSER /NOICONS /TASKS="" /DIR="' + $rHome + '" /LOG="' + $log + '"'
    $setup = Start-Process -FilePath $installer -ArgumentList $arguments -WindowStyle Hidden -PassThru -Wait
    if ($setup.ExitCode -ne 0) { throw "R setup failed. See $log." }
}

$installedVersion = & $rscript --version 2>&1
if ($LASTEXITCODE -ne 0 -or "$installedVersion" -notmatch "version $([regex]::Escape($version))\b") {
    throw "Expected R $version in $rHome. Found: $installedVersion"
}
$code = @'
options(timeout = 180)
packages <- c("jsonlite", "readr", "dplyr", "ggplot2", "ragg", "svglite")
installed <- rownames(installed.packages(lib.loc = .Library))
missing <- setdiff(packages, installed)
if (length(missing)) {
  install.packages(missing, repos = "https://cran.r-project.org", type = "binary", lib = .Library)
}
for (package in packages) {
  stopifnot(requireNamespace(package, quietly = TRUE))
  cat(package, as.character(packageVersion(package)), "\n")
}
'@
$code | & $rscript --vanilla -
if ($LASTEXITCODE -ne 0) { throw 'The R package check failed.' }
Write-Output "CI Analysis R runtime: $rscript"
