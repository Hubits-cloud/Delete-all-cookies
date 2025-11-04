# Force-logout users from Chrome & Edge by deleting cookies, sessions, and stored account tokens.
# WARNING: This will close browsers and remove session data. Unsaved work and “restore tabs” may be lost.
# Note: Errors are suppressed by default (see $ErrorActionPreference).

$ErrorActionPreference = 'SilentlyContinue'

# Kill Chromium-based browser processes (Chrome, Edge, Chromium).
function Stop-Chromium {
    "chrome","msedge","chromium" | ForEach-Object {
        Get-Process $_ -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }
}

# Return full paths of likely user profile folders under a given User Data root (exclude known system folders).
function Get-ChromiumProfiles {
    param([Parameter(Mandatory)][string]$UserDataRoot)
    if (-not (Test-Path $UserDataRoot)) { return @() }
    Get-ChildItem -Path $UserDataRoot -Directory |
      Where-Object { $_.Name -notin @('System Profile','Crashpad','WidevineCdm','SwReporter') } |
      Select-Object -ExpandProperty FullName
}

# Delete cookies and session data for a single profile (handles old/new layouts).
function Clear-ProfileCookiesAndSessions {
    param([string]$ProfilePath)
    # Cookies (new layout)
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'Network\Cookies') -Force
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'Network\Cookies-journal') -Force
    # Cookies (legacy layout)
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'Cookies') -Force
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'Cookies-journal') -Force
    # Sessions
    Remove-Item -Path (Join-Path $ProfilePath 'Sessions\*') -Force -Recurse
    Remove-Item -Path (Join-Path $ProfilePath 'Session Storage\*') -Force -Recurse
}

# Remove stored OAuth tokens/account data to prevent silent re-login.
function Clear-ProfileTokens {
    param([string]$ProfilePath)
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'Web Data') -Force
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'Web Data-journal') -Force
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'Login Data For Account') -Force
    Remove-Item -Path       (Join-Path $ProfilePath 'Accounts') -Force -Recurse
}

# Remove identity hints from a profile's Preferences file.
function Clear-ProfilePreferences {
    param([Parameter(Mandatory)][string]$ProfilePath)

    $prefPath = Join-Path $ProfilePath 'Preferences'
    if (-not (Test-Path $prefPath)) { return }

    try {
        $json = Get-Content -LiteralPath $prefPath -Raw | ConvertFrom-Json

        # These keys may or may not exist depending on channel/version.
        # We blank anything that could prefill/remember a previous account.
        if ($json.signin)                  { $json.signin                  = @{} }
        if ($json.google)                  { $json.google                  = @{} }
        if ($json.account_info)            { $json.account_info            = @() }
        if ($json.account_id_migration_state) { $json.account_id_migration_state = $null }
        if ($json.gaia_info_update_time)   { $json.gaia_info_update_time   = $null }
        if ($json.profile -and $json.profile.user_name) { $json.profile.user_name = "" }

        $tmp = "$prefPath.tmp"
        ($json | ConvertTo-Json -Depth 100) | Set-Content -LiteralPath $tmp -Encoding UTF8
        Move-Item -LiteralPath $tmp -Destination $prefPath -Force
    } catch {
        # Optional heavy-handed fallback:
        # Remove-Item -LiteralPath $prefPath -Force
    }
}

# Remove profile cache (name/email/avatar) from Local State so no account is suggested.
function Clear-LocalStateProfileCache {
    param([Parameter(Mandatory)][string]$UserDataRoot)

    $localState = Join-Path $UserDataRoot 'Local State'
    if (-not (Test-Path $localState)) { return }

    try {
        $json = Get-Content -LiteralPath $localState -Raw | ConvertFrom-Json

        # Nuke the info_cache that holds per-profile identity hints
        if ($json.profile -and $json.profile.info_cache) {
            $json.profile.info_cache = @{}
        }

        # Make last_used something generic that exists (prefer "Default" if present)
        if ($json.profile) {
            $defaultPath = Join-Path $UserDataRoot 'Default'
            if (Test-Path $defaultPath) {
                $json.profile.last_used = 'Default'
            } elseif ($json.profile.last_used) {
                # Leave as-is if we can't determine a safe value
            }
        }

        # Keep your account arrays wiped too (from your existing Clear-LocalStateAccounts)
        if ($json.accounts) {
            $json.accounts.account_info       = @()
            $json.accounts.unit_ids           = @()
            $json.accounts.last_seen_gaia_ids = @()
        }

        $tmp = "$localState.tmp"
        ($json | ConvertTo-Json -Depth 100) | Set-Content -LiteralPath $tmp -Encoding UTF8
        Move-Item -LiteralPath $tmp -Destination $localState -Force
    } catch {
        # Optional heavy-handed fallback:
        # Remove-Item -LiteralPath $localState -Force
    }
}

# Clear Google-account metadata in the 'Local State' JSON; preserve all other fields.
function Clear-LocalStateAccounts {
    param([Parameter(Mandatory)][string]$UserDataRoot)
    $localState = Join-Path $UserDataRoot 'Local State'
    if (-not (Test-Path $localState)) { return }
    try {
        $json = Get-Content -LiteralPath $localState -Raw | ConvertFrom-Json
        if ($json.accounts) {
            $json.accounts.account_info       = @()
            $json.accounts.unit_ids           = @()
            $json.accounts.last_seen_gaia_ids = @()
        }
        $tmp = "$localState.tmp"
        ($json | ConvertTo-Json -Depth 100) | Set-Content -LiteralPath $tmp -Encoding UTF8
        Move-Item -LiteralPath $tmp -Destination $localState -Force
    } catch {
        # Fallback (disabled by default): Remove-Item -LiteralPath $localState -Force
    }
}

Stop-Chromium

# Chrome
$chromeRoot = Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data'
$chromeProfiles = Get-ChromiumProfiles -UserDataRoot $chromeRoot
foreach ($profile in $chromeProfiles) {
    Clear-ProfileCookiesAndSessions -ProfilePath $profile
    Clear-ProfileTokens -ProfilePath $profile
    Clear-ProfilePreferences -ProfilePath $profile
}
Clear-LocalStateProfileCache -UserDataRoot $chromeRoot

# Edge
$edgeRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data'
$edgeProfiles = Get-ChromiumProfiles -UserDataRoot $edgeRoot
foreach ($profile in $edgeProfiles) {
    Clear-ProfileCookiesAndSessions -ProfilePath $profile
    Clear-ProfileTokens -ProfilePath $profile
    Clear-ProfilePreferences -ProfilePath $profile
}
Clear-LocalStateProfileCache -UserDataRoot $edgeRoot