[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ProductRoot,
    [string]$Board = 'AF-F4_nano',
    [string]$Vehicle = 'copter',
    [switch]$CheckEnvironment,
    [string]$BuildDirectory,
    [string]$ReleaseDirectory,
    [string]$CygwinRoot = 'C:/cygwin64'
)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'Local novaX builds require Windows.' }
$bin = Join-Path $CygwinRoot 'bin'
$envProgram = Join-Path $bin 'env.exe'
$cygpath = Join-Path $bin 'cygpath.exe'
if (!(Test-Path -LiteralPath $envProgram) -or !(Test-Path -LiteralPath $cygpath)) {
    throw "Cygwin not found at $CygwinRoot. Install the ArduPilot Windows/Cygwin prerequisites."
}
$product = (Resolve-Path -LiteralPath $ProductRoot).Path
$entry = & $cygpath -au (Join-Path $PSScriptRoot 'windows_entry.sh')
if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve the Windows build entry point.' }
# Native ARM executables cannot follow Cygwin-emulated symlink files.
$environment = @("NOVAX_PRODUCT_ROOT=$product", "CYGWIN=$($env:CYGWIN) winsymlinks:nativestrict")
if ($BuildDirectory) { $environment += "NOVAX_AP_BUILD_DIR=$([IO.Path]::GetFullPath($BuildDirectory))" }
if ($ReleaseDirectory) { $environment += "NOVAX_RELEASE_DIR=$([IO.Path]::GetFullPath($ReleaseDirectory))" }
$buildArguments = @($Board, $Vehicle)
if ($CheckEnvironment) { $buildArguments = @('--check-environment') }
& $envProgram @environment /bin/bash --noprofile --norc $entry @buildArguments
exit $LASTEXITCODE
