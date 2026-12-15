[CmdletBinding()]
param([string]$CygwinRoot = 'C:/cygwin64')
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'Windows/Cygwin required. Do not use WSL.' }
$envProgram = Join-Path $CygwinRoot 'bin/env.exe'
$cygpath = Join-Path $CygwinRoot 'bin/cygpath.exe'
foreach ($required in @($envProgram, $cygpath, (Join-Path $CygwinRoot 'bin/python3.9.exe'))) {
    if (!(Test-Path -LiteralPath $required)) { throw "Cygwin prerequisite missing: $required" }
}
$venvRoot = if ($env:NOVAX_AP_PYTHON_ROOT) { $env:NOVAX_AP_PYTHON_ROOT } else { Join-Path $env:LOCALAPPDATA 'novaX/venvs/ardupilot-cygwin39' }
$venvPath = & $cygpath -au $venvRoot
if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve the Windows Python cache.' }
$requirements = & $cygpath -au (Join-Path $PSScriptRoot 'requirements-windows.txt')
if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve the Windows requirements file.' }
# Missing Cygwin development files are isolated in our cache, never overlaid on
# an existing Cygwin installation. Fixed hashes are from the official mirror's setup.ini.
function Get-CachedCygwinPackage([string]$Name, [string]$RelativeUrl, [string]$Sha512) {
    $packageRoot = Join-Path $env:LOCALAPPDATA "novaX/toolchains/$Name"
    New-Item -ItemType Directory -Path $packageRoot -Force | Out-Null
    $archiveName = Split-Path $RelativeUrl -Leaf
    $archive = Join-Path $packageRoot $archiveName
    if (!(Test-Path -LiteralPath $archive)) {
        Invoke-WebRequest -Uri "https://mirrors.kernel.org/sourceware/cygwin/$RelativeUrl" -OutFile $archive -UseBasicParsing
    }
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA512).Hash -ne $Sha512) { throw "Cygwin package checksum mismatch: $archive" }
    $unixRoot = & $cygpath -au $packageRoot
    if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve development cache.' }
    & $envProgram PATH=/usr/bin:/bin /bin/tar -xf "$unixRoot/$archiveName" -C $unixRoot
    if ($LASTEXITCODE -ne 0) { throw "Cygwin package extraction failed: $archive" }
    return $unixRoot
}
$pipEnvironment = @('PATH=/usr/bin:/bin')
if (!(Test-Path -LiteralPath (Join-Path $CygwinRoot 'usr/include/python3.9/Python.h'))) {
    $pythonVersion = & $envProgram PATH=/usr/bin:/bin /bin/python3.9 --version
    if ($pythonVersion.Trim() -ne 'Python 3.9.16') { throw 'Install matching Cygwin python39-devel for this Python version.' }
    $pythonHeaders = Get-CachedCygwinPackage 'cygwin-python39-devel-3.9.16' 'x86_64/release/python39/python39-devel/python39-devel-3.9.16-1.tar.xz' 'c5728c22819dff38941c254f57047c3234900b599e0bde33e5ccf2aad45a0c7932f6d09e0d6c2b35d236f8fa44656518ac106ac1251a7ad5003cf25d0db69efa'
    $pipEnvironment += "CFLAGS=-I`"$pythonHeaders/usr/include/python3.9`""
    $libraryFlags = "-L`"$pythonHeaders/usr/lib`""
} else { $libraryFlags = '' }
if (!(Test-Path -LiteralPath (Join-Path $CygwinRoot 'lib/libz.dll.a'))) {
    $zlibHeaders = Get-CachedCygwinPackage 'cygwin-zlib-devel-1.3.1' 'x86_64/release/zlib/zlib-devel/zlib-devel-1.3.1-1.tar.zst' '659ae77733809d26c9c9088c7bec40a5b0174d03baff7fb82617fe997967c12fa15f9a84f0afe71a52aa6ffd15271d7dee833e7b04292d23180c67b06d1fbeac'
    $libraryFlags += " -L`"$zlibHeaders/usr/lib`""
}
if ($libraryFlags) { $pipEnvironment += "LDFLAGS=$($libraryFlags.Trim())" }
if (!(Test-Path -LiteralPath (Join-Path $venvRoot 'pyvenv.cfg'))) {
    # Cygwin's ensurepip may lack its distro wheels. Bootstrap via the existing pip below.
    & $envProgram PATH=/usr/bin:/bin /bin/python3.9 -m venv --without-pip $venvPath
    if ($LASTEXITCODE -ne 0) { throw 'Cygwin virtual environment creation failed.' }
}
& $envProgram @pipEnvironment /bin/python3.9 -m pip --python "$venvPath/bin/python3.9.exe" install -r $requirements
if ($LASTEXITCODE -ne 0) { throw 'ArduPilot dependency installation failed; no firmware was built.' }
Write-Output "ArduPilot Windows Python cache ready: $venvRoot"
