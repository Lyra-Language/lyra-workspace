<#
.SYNOPSIS
    Bootstrap the Lyra workspace: clone (or refresh) the eight sub-project repos.

.DESCRIPTION
    The sub-projects are independent Git repos and are NOT tracked by the
    workspace repo (see .gitignore). This script reconstitutes the full tree
    from a bare clone of lyra-workspace.

    Windows counterpart to setup.sh. Requires PowerShell 5.1+ (ships with
    Windows 10/11) or PowerShell 7+ on any platform.

.PARAMETER Pull
    Also fast-forward each existing repo to its upstream.

.PARAMETER Https
    Use https:// remotes instead of git@ (no SSH key required).

.EXAMPLE
    .\setup.ps1
    Clone anything missing, fetch what's already there.

.EXAMPLE
    .\setup.ps1 -Pull -Https
#>

[CmdletBinding()]
param(
    [switch]$Pull,
    [switch]$Https
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$OrgSsh   = 'git@github.com:Lyra-Language'
$OrgHttps = 'https://github.com/Lyra-Language'

# Sub-projects, in dependency order (grammar first - the Go module replaces
# into ../tree-sitter-lyra).
$Repos = @('tree-sitter-lyra', 'lyra', 'lyra-vscode-ext', 'lyra-zed-ext', 'lyra-website', 'vega', 'sheliak', 'termina', 'squad')

# --- output helpers -------------------------------------------------------

function Write-Ok   { param($m) Write-Host '  ' -NoNewline; Write-Host '+' -ForegroundColor Green  -NoNewline; Write-Host " $m" }
function Write-Warn { param($m) Write-Host '  ' -NoNewline; Write-Host '!' -ForegroundColor Yellow -NoNewline; Write-Host " $m" }
function Write-Err  { param($m) Write-Host '  ' -NoNewline; Write-Host 'x' -ForegroundColor Red    -NoNewline; Write-Host " $m" }
function Write-Note { param($m) Write-Host "    $m" -ForegroundColor DarkGray }

$script:Failed = @()
function Add-Failure { param($name, $msg) Write-Err $msg; $script:Failed += $name }

# Run git without PowerShell treating its stderr chatter as a terminating error.
function Invoke-Git {
    param([string[]]$GitArgs)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = & git @GitArgs 2>&1
        return [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Output = ([string]($out | Out-String)).Trim() }
    } finally {
        $ErrorActionPreference = $prev
    }
}

# --- preflight ------------------------------------------------------------

Set-Location -Path $PSScriptRoot
$Workspace = (Get-Location).Path

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host 'git is required but was not found on PATH.' -ForegroundColor Red
    exit 1
}

$Base = if ($Https) { $OrgHttps } else { $OrgSsh }

Write-Host 'Lyra workspace' -ForegroundColor White -NoNewline
Write-Host " - $Workspace"
Write-Host "remote base: $Base"
Write-Host ''

# --- per-repo work --------------------------------------------------------

function Test-RepoRoot {
    # True when $Path is the top level of its own working tree (not merely
    # inside the workspace repo).
    param([string]$Path)
    $r = Invoke-Git @('-C', $Path, 'rev-parse', '--show-toplevel')
    if (-not $r.Ok) { return $false }
    $top = (Resolve-Path -LiteralPath $r.Output -ErrorAction SilentlyContinue)
    $me  = (Resolve-Path -LiteralPath $Path)
    return ($null -ne $top) -and ($top.Path -eq $me.Path)
}

function Invoke-CloneRepo {
    param([string]$Name)
    $url = "$Base/$Name.git"
    Write-Host $Name -ForegroundColor White -NoNewline
    Write-Host ' (cloning)' -ForegroundColor DarkGray

    # git-lfs used to be a hard prerequisite here: tree-sitter-lyra's generated
    # src/parser.c was 116 MB and routed through the lfs filter, so git invoked
    # git-lfs mid-checkout and the clone died without it. The parser is now 12.8 MB
    # of ordinary tracked text, so a plain clone is enough. Only a checkout of a
    # *historical* commit still needs git-lfs.

    if ((Invoke-Git @('clone', '--quiet', $url, $Name)).Ok) {
        Write-Ok "cloned from $url"
        return
    }

    # A failed clone can leave a partial directory behind (e.g. cloned but
    # checkout failed). Remove it so a re-run retries cleanly instead of
    # treating the wreckage as an existing repo.
    if (Test-Path -LiteralPath $Name) {
        Remove-Item -LiteralPath $Name -Recurse -Force -ErrorAction SilentlyContinue
        Write-Note 'removed partial clone'
    }
    Add-Failure $Name "clone failed: $url"
    if (-not $Https) { Write-Note 'no SSH key for GitHub? re-run with -Https' }
}

function Invoke-RefreshRepo {
    param([string]$Name)
    $br = Invoke-Git @('-C', $Name, 'rev-parse', '--abbrev-ref', 'HEAD')
    $branch = if ($br.Ok) { $br.Output } else { '?' }
    Write-Host $Name -ForegroundColor White -NoNewline
    Write-Host " (on $branch)" -ForegroundColor DarkGray

    if (-not (Invoke-Git @('-C', $Name, 'fetch', '--quiet', '--prune')).Ok) {
        Add-Failure $Name 'fetch failed'
        return
    }

    $status = Invoke-Git @('-C', $Name, 'status', '--porcelain')
    $dirty = if ($status.Ok -and $status.Output) { ' (working tree dirty)' } else { '' }

    $up = Invoke-Git @('-C', $Name, 'rev-parse', '--abbrev-ref', '@{u}')
    if (-not $up.Ok) {
        Write-Warn "no upstream for $branch - fetched only$dirty"
        return
    }
    $upstream = $up.Output

    $counts = Invoke-Git @('-C', $Name, 'rev-list', '--left-right', '--count', "$upstream...HEAD")
    $behind = 0; $ahead = 0
    if ($counts.Ok) {
        $parts = $counts.Output -split '\s+'
        if ($parts.Count -ge 2) { $behind = [int]$parts[0]; $ahead = [int]$parts[1] }
    }

    if ($behind -eq 0 -and $ahead -eq 0) {
        Write-Ok "up to date with $upstream$dirty"
        return
    }

    if ($Pull -and $behind -gt 0 -and $ahead -eq 0 -and -not $dirty) {
        if ((Invoke-Git @('-C', $Name, 'merge', '--quiet', '--ff-only', $upstream)).Ok) {
            Write-Ok "fast-forwarded $behind commit(s) from $upstream"
        } else {
            Add-Failure $Name 'fast-forward failed'
        }
        return
    }

    $msg = "$ahead ahead, $behind behind $upstream$dirty"
    if ($Pull) {
        Write-Warn "$msg - not fast-forwardable, left alone"
    } else {
        Write-Warn $msg
        if ($behind -gt 0) { Write-Note 'run with -Pull to fast-forward' }
    }
}

function Install-Hooks {
    # A repo that ships hooks (lyra's tools/hooks/pre-push runs CI's format check on what a
    # push carries) gets them through core.hooksPath, so an update to a hook arrives with a
    # pull. A hooksPath already set elsewhere is the owner's choice and is left alone. Git for
    # Windows runs the hook with its own sh.
    param([string]$Name)
    if (-not (Test-Path -LiteralPath (Join-Path $Name 'tools/hooks') -PathType Container)) { return }
    $have = (Invoke-Git @('-C', $Name, 'config', '--get', 'core.hooksPath')).Output
    if (-not $have) {
        [void](Invoke-Git @('-C', $Name, 'config', 'core.hooksPath', 'tools/hooks'))
        Write-Ok 'hooks from tools/hooks'
    } elseif ($have -ne 'tools/hooks') {
        Write-Warn "core.hooksPath is $have - tools/hooks not installed"
    }
}

foreach ($name in $Repos) {
    if (-not (Test-Path -LiteralPath $name)) {
        Invoke-CloneRepo $name
    } elseif (-not (Test-Path -LiteralPath $name -PathType Container)) {
        Add-Failure $name 'exists but is not a directory'
    } elseif (Test-RepoRoot $name) {
        Invoke-RefreshRepo $name
    } else {
        Add-Failure $name 'directory exists but is not a Git repo - move it aside and re-run'
    }
    if ((Test-Path -LiteralPath $name -PathType Container) -and (Test-RepoRoot $name)) {
        Install-Hooks $name
    }
    Write-Host ''
}

# --- test data ------------------------------------------------------------

# Suites too large to track in a repo, fetched pinned by the repo that tests against them
# (lyra/tools/resvg-tests.sh, run with Git for Windows' bash). Each does nothing when what
# it pins is already there.
if (Test-Path -LiteralPath 'lyra/tools/resvg-tests.sh') {
    Write-Host "resvg's SVG tests" -NoNewline
    Write-Host ' (lyra/cmd/lyrac/testdata/svg)' -ForegroundColor DarkGray
    $bash = Get-Command bash -ErrorAction SilentlyContinue
    if (-not $bash) {
        Write-Warn 'bash not found (Git for Windows has it) - not fetched; run lyra/tools/resvg-tests.sh'
    } else {
        $out = & $bash.Source 'lyra/tools/resvg-tests.sh' 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0) {
            Write-Ok (($out.Trim() -split "`n")[-1] -replace '^resvg tests: ', '')
        } else {
            Add-Failure 'resvg-tests' 'fetch failed'
            Write-Note $out.Trim()
        }
    }
    Write-Host ''
}

# --- summary --------------------------------------------------------------

if ($script:Failed.Count -gt 0) {
    Write-Err "problems with: $($script:Failed -join ' ')"
    exit 1
}

Write-Host 'Workspace ready.' -ForegroundColor Green
Write-Host 'Next: cd lyra; go test ./...' -ForegroundColor DarkGray
