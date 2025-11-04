# Force-Logout Chrome & Edge (Chromium) — README

This script force-logs out users from **Google Chrome** and **Microsoft Edge** by deleting cookies, sessions, and stored account tokens, and removing identity hints so the browser shows a clean **“Sign in”** prompt instead of “Verify it’s you”.

> ⚠️ **Destructive action**: This will close running browsers and permanently delete session data. Unsaved work and “restore tabs” history may be lost.

---

## What the script does

- **Stops browser processes** (`chrome`, `msedge`, `chromium`) to avoid file locks.
- **Enumerates user profiles** under each browser’s *User Data* root (e.g., `Default`, `Profile 1`, `Profile 2`) and skips known system folders.
- **Clears authentication state** per profile by deleting:
  - Cookie databases (new and legacy locations).
  - Session and session storage folders.
  - OAuth refresh tokens and account state (`Web Data`, `Login Data For Account`, and the `Accounts` folder) to prevent silent re‑login.
- **Scrubs account hints** from the browser’s `Local State` file so no prior account is suggested. Only account-related arrays are cleared; other settings are preserved.
- Errors are **suppressed** globally via `$ErrorActionPreference = 'SilentlyContinue'` (you can remove this for diagnostics).

> Result: After running, browsers should not remember prior accounts and will prompt to sign in normally.

---

## What it does **not** do

- It does **not** delete entire user profiles or bookmarks, extensions, history, or passwords by design.
- It works for the **current Windows user profile**. It does not iterate all Windows users.
- It does not remove roaming/cloud policies or MDM assignments (if your org manages the browser, those persist).

---

## Requirements

- **OS:** Windows 10/11.
- **Shell:** PowerShell 5.1+ or PowerShell 7+.
- **Permissions:** Run as the **target user** (recommended) so `%LOCALAPPDATA%` resolves correctly. Admin rights are not required unless organizational policies restrict file access.
- **Browsers supported:** Google Chrome (stable) and Microsoft Edge (Chromium-based). Other Chromium variants may work if their *User Data* path follows the same structure.
- **Execution policy:** If needed, allow running local scripts:
  ```powershell
  Set-ExecutionPolicy -Scope Process RemoteSigned
  ```

---

## Folder locations (per current user)

- **Chrome User Data:** `%LOCALAPPDATA%\Google\Chrome\User Data`
- **Edge User Data:** `%LOCALAPPDATA%\Microsoft\Edge\User Data`

Inside each *User Data* folder, profiles are subfolders such as `Default`, `Profile 1`, etc.

---

## Files & folders removed

Per **profile** (e.g., `Default`):
- `Network\Cookies`
- `Network\Cookies-journal`
- `Cookies`
- `Cookies-journal`
- `Sessions\*` (recursive)
- `Session Storage\*` (recursive)
- `Web Data`
- `Web Data-journal`
- `Login Data For Account`
- `Accounts\` (entire folder)

Per **User Data root**:
- `Local State` — JSON fields under `accounts` are **emptied** (arrays cleared) and written back atomically (temp file then move). Other fields are preserved.

> Note: If the browser changes where tokens/cookies live in future builds, you may need to extend this list.

---

## How it works (flow)

1. **`Stop-Chromium`** — Force-terminates Chromium-based browser processes.
2. **`Get-ChromiumProfiles`** — Enumerates profile folders, excluding known system folders (`System Profile`, `Crashpad`, `WidevineCdm`, `SwReporter`).
3. For each profile:
   - **`Clear-ProfileCookiesAndSessions`** — Deletes cookie DBs (new/legacy) and session data.
   - **`Clear-ProfileTokens`** — Removes OAuth token stores and the `Accounts` folder to prevent re-auth.
4. After each browser’s profiles are processed:
   - **`Clear-LocalStateAccounts`** — Loads `Local State` JSON, clears `accounts.account_info`, `unit_ids`, `last_seen_gaia_ids`, and writes back atomically.

---

## Usage

1. Close Chrome/Edge if possible (the script also kills them).
2. Open **PowerShell** as the **target user**.
3. Run the script file (example):
   ```powershell
   .\ForceLogout-Chromium.ps1
   ```
4. Launch Chrome/Edge. You should see a standard **Sign in** prompt with no pre-filled “Verify it’s you”.

> Tip: Test on a non-production machine or a single account first.

---

## Troubleshooting

- **Still shows “Verify it’s you”.**  
  Identity hints can also live in per-profile `Preferences`. If this persists, consider also clearing or editing `Preferences` within each profile to remove GAIA hints. The heavy-handed fallback is to delete `Preferences` (resets a lot of UI settings).

- **“File in use” / deletions fail.**  
  Ensure the browsers are fully closed. Some antivirus or EDR tools hold locks; add a temporary exclusion or rerun after they release.

- **No profiles found.**  
  Make sure you’re running as the correct Windows user and that the browser has been launched at least once (which creates `Default`).

- **Silent failures.**  
  Remove or override the global error suppression to see errors:
  ```powershell
  $ErrorActionPreference = 'Continue'  # or 'Stop' for strict testing
  ```

---

## Safety notes

- The script permanently deletes cookies and sessions. Bookmarks and extensions are left intact.
- Back up profile folders if you need a rollback: copy the entire *User Data* folder beforehand.

---

## Customization

- **Target another Chromium browser**: adjust the *User Data* root to the app’s path (e.g., `%LOCALAPPDATA%\Chromium\User Data`).  
- **Organization-wide use**: to process multiple Windows users, iterate `C:\Users\*\AppData\Local\…` with appropriate permissions and user hive handling.

---

## Quick verification checklist

After running:
- `Local State` no longer lists previous accounts under `.accounts.*`.
- `Web Data`, `Login Data For Account`, and `Accounts\` are removed per profile.
- Starting Chrome/Edge shows **Sign in** without preselecting a previous account.

---

*Maintainer note:* This script uses a conservative JSON edit (atomic write) to avoid corrupting `Local State`. If you modify keys, keep depth high in `ConvertTo-Json` and always write to a temp file then move.
