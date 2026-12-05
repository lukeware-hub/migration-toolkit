# install.ps1: Windows entry point of install.sh (Migration-Toolkit and the migrate-dashboard mod).
#
#   .\install.ps1 [-Target <dir>] [-WithDashboard] [-DashboardOnly] [-Ref <tag|branch>] [-DryRun] [-Force]
#
# Straight from GitHub:
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.ps1))) -Target .
#
# The toolkit runs on Git Bash (its checker is a POSIX sh script), so this wrapper finds Git Bash's sh.exe and runs
# install.sh with the same options. Exit status: the one of install.sh; 2 when Git Bash is missing.
[CmdletBinding()]
param(
    [string]$Target = '.',
    [switch]$WithDashboard,
    [switch]$DashboardOnly,
    [string]$Ref = '',
    [switch]$DryRun,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

function Find-Sh {
    $candidates = @()
    $git = Get-Command git -ErrorAction SilentlyContinue
    if ($git) {
        $gitRoot = Split-Path (Split-Path $git.Source -Parent) -Parent
        $candidates += (Join-Path $gitRoot 'bin\sh.exe'), (Join-Path $gitRoot 'usr\bin\sh.exe')
    }
    $candidates += (Join-Path $env:ProgramFiles 'Git\bin\sh.exe')
    if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\Git\bin\sh.exe') }
    foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { return $c } }
    $sh = Get-Command sh -ErrorAction SilentlyContinue
    if ($sh) { return $sh.Source }
    return $null
}

$sh = Find-Sh
if (-not $sh) {
    Write-Error 'Git Bash (sh.exe) not found. Install Git for Windows from https://git-scm.com/download/win and run again.'
    exit 2
}

$here = if ($PSScriptRoot) { $PSScriptRoot } else { $null }
$script = if ($here) { Join-Path $here 'install.sh' } else { $null }
$cleanup = $null
if (-not $script -or -not (Test-Path $script)) {
    $cleanup = Join-Path ([System.IO.Path]::GetTempPath()) ("migration-toolkit-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $cleanup | Out-Null
    $script = Join-Path $cleanup 'install.sh'
    $branch = if ($Ref) { $Ref } else { 'main' }
    Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/$branch/install.sh" -OutFile $script
}

$shArgs = @($script, '--target', ((Resolve-Path $Target).Path -replace '\\', '/'))
if ($WithDashboard) { $shArgs += '--with-dashboard' }
if ($DashboardOnly) { $shArgs += '--dashboard-only' }
if ($Ref) { $shArgs += @('--ref', $Ref) }
if ($DryRun) { $shArgs += '--dry-run' }
if ($Force) { $shArgs += '--force' }

try {
    & $sh @shArgs
    $code = $LASTEXITCODE
} finally {
    if ($cleanup) { Remove-Item -Recurse -Force $cleanup -ErrorAction SilentlyContinue }
}
exit $code
