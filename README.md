# Codex Plus

**A local enhancement and bidirectional (RTL) layout layer for Codex Desktop on Windows.**

Codex Plus brings automatic Hebrew, Arabic, Persian, and mixed-direction text rendering to Codex Desktop, with managed shortcuts, configurable Hebrew replies, and a standalone Windows installer.

It installs a small local runtime that launches Codex through `Codex Plus` shortcuts, opens a loopback-only DevTools port, and injects an idempotent runtime patch into the renderer. The Microsoft Store package under `WindowsApps` remains untouched.

Codex Plus is based on the upstream [`codex-rtl-fix`](https://github.com/Ben-Boaron0/codex-rtl-fix) repository and extends that foundation for our own Codex-enhancement workflow.

[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6.svg)](#requirements)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207-5391FE.svg)](#requirements)

---

## Features

- **Full Bidirectional (RTL) Support:**
  - Conversation-scoped automatic language detection for Hebrew, Arabic, Persian, and mixed RTL/LTR text.
  - Correct RTL table layout and text direction.
  - Preserves strict LTR for LaTeX, bare arithmetic expressions, and code blocks, while preserving the Codex chrome.
- **Managed Codex Plus Shortcuts:**
  - Launch Codex with local enhancement injection from dedicated shortcuts.
  - Reuse the shared Codex profile and open another native window on subsequent launches.
- **Configurable Reply Language:**
  - Hebrew replies enabled by default.
  - Use `-ReplyLanguage Hebrew` or `-ReplyLanguage Off`.
- **Non-Invasive Architecture:**
  - The Microsoft Store installation under `WindowsApps` remains untouched.
  - Runs through loopback-only DevTools injection and a local runtime in `%LOCALAPPDATA%\Codex Plus`.
- **Automatic Runtime Updates:**
  - Commit-pinned downloads, SHA-256 verification, and activation with a rollback copy.
  - Graphics-driver checks, process checks, and version compatibility verification.
- **Single-EXE Standalone Installer:**
  - One-click `CodexPlus-Setup.exe` deployment.
  - Both EXE and PowerShell installation paths install directly without a maintenance menu or configuration questions.

---

## Requirements

- **Windows 10 / 11** with **Codex Desktop** installed.
- **Windows PowerShell 5.1** (`powershell.exe`) or **PowerShell 7** (`pwsh`).
- **Administrator privileges: Not required** for the normal per-user installation.

---

## Installation

### Option 1: 1-Click Standalone Installer (Recommended)

1. Download **[CodexPlus-Setup.exe](https://github.com/limshare/codex-plus/raw/main/dist/CodexPlus-Setup.exe)**.
2. Double-click **`CodexPlus-Setup.exe`** to run it.
3. ✨ **Done!** A **Codex Plus** shortcut is created on your **Desktop** and **Start Menu**, and Codex Plus launches.

The EXE contains the installer and the required Codex Plus runtime files, so no PowerShell scripts or repository checkout are required on the target machine. It performs the installation directly, without the interactive Codex Plus menu or configuration questions, and launches Codex Plus through the newly created shortcut when installation completes.

Codex Desktop must already be installed. Errors are printed and the installer exits automatically.

---

### Installer Options (EXE & PowerShell)

Both installers support the same options and run without configuration questions:

| Option | Default | Effect |
| :--- | :--- | :--- |
| `-NoUpdate` | Automatic updates enabled | Saves automatic updates as disabled for subsequent shortcut launches. |
| `-ReplyLanguage Hebrew` | Hebrew | Adds the Plus instruction to reply in Hebrew unless the user explicitly requests another language. |
| `-ReplyLanguage Off` | — | Removes only the Plus language instruction; does not force English or remove your own rules. |

```powershell
.\CodexPlus-Setup.exe -NoUpdate
.\CodexPlus-Setup.exe -ReplyLanguage Off
.\CodexPlus-Setup.exe -NoUpdate -ReplyLanguage Off
powershell.exe -ExecutionPolicy Bypass -File .\install.ps1 -NoUpdate -ReplyLanguage Off
```

For a local checkout, add `-LocalDev` to `install.ps1`. The packaged EXE uses its embedded files automatically.

---

### Option 2: Download ZIP (No Git Required)

1. Open **[github.com/limshare/codex-plus](https://github.com/limshare/codex-plus)**.
2. Click the green **Code** button → **Download ZIP**.
3. Extract the downloaded folder.
4. Open the folder and double-click **`Codex Plus Install Local.bat`**.
5. ✨ **Done!** Launch from the **Codex Plus** shortcut.

---

### Option 3: Quick Install With PowerShell

Open **Windows PowerShell** and run:

```powershell
irm https://raw.githubusercontent.com/limudim972/codex-plus/main/install.ps1 | iex
```

The installer downloads `patch.ps1`, stages the required module files, installs the local runtime, and launches Codex Plus without opening the interactive maintenance menu or asking configuration questions. Elevation is not requested by default.

New installs and subsequent launches use the regular Codex settings folder, `%USERPROFILE%\.codex`. Existing settings, account, plugins, and task history are shared. Replies are set to Hebrew by default unless the user explicitly requests another language.

Use `-ReplyLanguage Hebrew` to enable the Hebrew instruction explicitly, or `-ReplyLanguage Off` to remove the Codex Plus language instruction from the shared configuration:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\install.ps1 -ReplyLanguage Hebrew
powershell.exe -ExecutionPolicy Bypass -File .\install.ps1 -ReplyLanguage Off
```

`Off` removes the Codex Plus instruction; it does not force English, so Codex uses its normal language behavior.

---

### Option 4: For Developers (Git & PowerShell)

```powershell
git clone https://github.com/limshare/codex-plus.git
cd codex-plus
powershell.exe -ExecutionPolicy Bypass -File .\install.ps1 -LocalDev
```

For the manual maintenance menu, run:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\patch.ps1
```

The local installer selects a free random DevTools port before opening the new Codex Plus window. It prints the selected port as a machine-readable line, so callers can capture it without scanning existing processes:

```powershell
$launchOutput = & .\Codex Plus Install Local.bat 2>&1
$portLine = $launchOutput | Where-Object { $_ -match '^CODEX_PLUS_LAUNCH_PORT=\d+$' } | Select-Object -Last 1
$requestedPort = [int](($portLine -split '=', 2)[1])
$requestedPort
```

The installer prints `CODEX_PLUS_LAUNCH_PORT=<port>` after launching the fresh window. An explicit `-Port <port>` remains supported when a caller needs a predetermined port; the installer stops if that loopback port is already in use.

---

## Usage

- Launch Codex through a `Codex Plus` shortcut when you want the enhanced runtime.
- Reply language defaults to Hebrew unless the user explicitly requests another language, while preserving code, commands, paths, URLs, and product names. Pass `-ReplyLanguage Off` to remove the Codex Plus instruction for that installation or launch, or `-ReplyLanguage Hebrew` to restore it.

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\patch.ps1 -Launch -ReplyLanguage Off
```

- Launching `Codex Plus` again reuses the shared Codex profile and asks the already-running Codex process to open another native window; other non-Plus Codex sessions stay open.
- Launch Codex through the normal Codex shortcut when you want the unpatched app.
- If Codex is already open during patch or restore, the tool may restart it so the runtime state is consistent.

---

## Configuration

### Reply Language

Use one of the following values:

| Value | Behavior |
| :--- | :--- |
| `Hebrew` | Adds the Codex Plus instruction to reply in Hebrew unless the user explicitly requests another language, while preserving code, commands, paths, URLs, and product names. |
| `Off` | Removes the Codex Plus language instruction and leaves Codex's normal language behavior in place. |

The same option is available during installation and launch:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\install.ps1 -ReplyLanguage Hebrew
powershell.exe -ExecutionPolicy Bypass -File .\patch.ps1 -Launch -ReplyLanguage Off
```

### Automatic & Manual Updates

Codex Plus can update its runtime automatically from GitHub when a `Codex Plus` shortcut is launched. Updates are pinned to one Git commit, downloaded into a staging directory, checked against the published SHA-256 manifest, and activated with a rollback copy. To disable this behavior for an installation or launch, use `-NoUpdate` or set `CODEX_PLUS_NO_UPDATE=1`. The maintenance menu also includes a manual update action, and `patch.ps1 -Update` forces an immediate check.

---

## How It Works

At patch time Codex Plus:

1. Copies the runtime files into the local runtime folder.
2. Creates or refreshes `Codex Plus` shortcuts in writable user-facing locations.
3. Launches Codex with:
   - `--remote-debugging-port=<port>`
   - `--remote-debugging-address=127.0.0.1`
4. Injects the remaining Codex Plus enhancements through DevTools:
   - `Page.addScriptToEvaluateOnNewDocument` for future documents
   - `Runtime.evaluate` for the currently open document

Regular shortcut launches share one `ChatGPT Codex Plus Manager.exe`. Agent/debug launches use a dedicated manager process per `codex-agent-*` port, with an isolated named pipe, mutex, health file, and log so each debug window and its manager can be inspected independently.

The payload is idempotent and reapplies itself when Codex recreates relevant DOM surfaces.

---

## Maintenance

### Menu

When you run `patch.ps1` without an action parameter, the maintenance menu offers:

```text
Codex Desktop: Found

  1. Patch Codex Plus
  2. Check for Updates / Update from GitHub
  3. Restore Codex Plus
  4. Exit
```

- `Patch Codex Plus` installs the local runtime, creates or refreshes `Codex Plus` shortcuts, and relaunches Codex with enhancements if needed.
- `Restore Codex Plus` removes the local runtime launcher artifacts and owned `Codex Plus` shortcuts.

The normal EXE and PowerShell installation paths do not open this menu or ask configuration questions. It is available only for manual maintenance.

### Updates

See [Automatic & Manual Updates](#automatic--manual-updates) for automatic update behavior, `-NoUpdate`, `CODEX_PLUS_NO_UPDATE=1`, and `patch.ps1 -Update`.

---

## Build Standalone EXE

On Windows, run:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\build-exe-installer.ps1
```

This creates `dist\CodexPlus-Setup.exe`, a self-extracting installer containing the checked-in PowerShell runtime and modules. Codex Desktop must already be installed, but the end user only needs to run the one EXE. The checked-in builder uses the PowerShell `ps2exe` module, which must be available on the build machine.

### Installer Files

| File | Needed to build the EXE? | Needed by the end user? | Purpose |
|---|---:|---:|---|
| `build-exe-installer.ps1` | Yes | No | Builds the Windows EXE with PS2EXE. |
| `install.ps1` | Yes | No | Embedded installer entry point. |
| `patch.ps1` | Yes | No | Embedded runtime setup and menu logic. |
| `src/**/*.ps1` | Yes | No | Embedded runtime modules and Codex Plus features. |
| `dist/CodexPlus-Setup.exe` | No | Yes | The only Codex Plus file the end user needs to run. |

The EXE temporarily extracts the embedded scripts during installation and removes them afterward. The original `src/`, `install.ps1`, and `patch.ps1` files are not copied beside the EXE.

---

## Troubleshooting

**Codex Desktop was not found**

Install or reopen Codex Desktop, then run Codex Plus again.

**Codex Plus enhancements are not visible**

Launch Codex through a `Codex Plus` shortcut, not the original Codex shortcut. If the shortcut is missing, run `Patch Codex Plus` again.

**Controlled Folder Access warns about Codex**

Codex Plus stores its runtime under `%LOCALAPPDATA%\Codex Plus` and launches Codex with local DevTools flags so it can inject enhancements. If Controlled Folder Access is enabled, allow Codex or keep Codex workspaces outside protected folders.

**Windows PowerShell shows `Import-Module ... AuditToString is already present`**

This is a cosmetic warning from the Appx module when running under PowerShell 7. It does not affect the tool. You can safely ignore it, or switch to Windows PowerShell (`powershell.exe`) to suppress it.

---

## Graphics And Process Safety Checks

Codex Plus checks the current Windows graphics-adapter status before launching from the desktop shortcut. If the adapter is missing or unhealthy, Plus asks whether to open the official driver-update page for the detected manufacturer. The same driver/version warning is suppressed for seven days after it is shown, and the check never installs a driver automatically.

Plus also checks for an existing Codex process whose threads remain suspended for at least five seconds while it has no visible window. In that case it stops the new launch and recommends uninstalling Codex, rebooting Windows, and reinstalling it from the Microsoft Store.

---

## Developer & Inspection Tools

### Version Compatibility Gate

After Codex Desktop updates, launch a fresh Codex Plus instance from the current Codex chat. Resolve its new debug port/profile pair, then run:

```powershell
powershell.exe -NoProfile -File tools\test-codex-version-compatibility.ps1 -Port <new-port> -ExpectedProfile "<new-profile>"
```

The runner never launches or terminates Codex. It first runs every checked-in offline test, then attaches only to the supplied live instance and verifies the injected globals, sidebar DOM, React app scope, React Router navigator, current bundled navigation modules, local app-server manager, and real synthetic-thread navigation while the source project stays closed.

A complete pass is recorded at `%LOCALAPPDATA%\Codex Plus\compatibility.json` with the installed Codex package version and a fingerprint of the checked-in Codex Plus runtime. A new Codex version or runtime change requires another live pass. Use `-Force` to repeat the live check for the same combination, or `-OfflineOnly` to run only the fast regression suite.

### Security And Verification

`install.ps1` downloads `patch.ps1` and the module files it needs, then stages them locally before running the patch. Automatic runtime updates verify the downloaded files against the published SHA-256 manifest.

The installer and launcher use `%USERPROFILE%\.codex` as `CODEX_HOME`. When enabled, Codex Plus adds a marked `developer_instructions` entry to the shared `config.toml` and a managed language block to the global `AGENTS.md`; when disabled, it removes only those managed entries. The Electron window profile remains separate. Older data in `%LOCALAPPDATA%\Codex Plus\codex-home` is preserved without being merged or deleted.

For local development, run the installer from a checkout you trust and review the files in `src/` before patching a machine you care about.

---

## Support Status

> [!CAUTION]
> This tool changes desktop app behavior in unsupported ways. Use it at your own risk.

By using it, you accept that:

1. You trust the code you are running on your machine.
2. Modifying Codex behavior may not align with vendor support expectations or terms.
3. Enhancements depend on launching Codex through Codex Plus-created shortcuts.
4. This is a stopgap until Codex provides native RTL support.

---

## Attribution And Related Projects

### Attribution

This project is derived from [`Ben-Boaron0/codex-rtl-fix`](https://github.com/Ben-Boaron0/codex-rtl-fix). We keep that upstream work as the technical foundation for Codex Plus.

### Additional RTL Codex Projects

Examples of other projects exploring RTL support for Codex Desktop:

- [`mmnaderi/codex-rtl`](https://github.com/mmnaderi/codex-rtl) — a cross-platform (Windows, macOS, Linux via `npx`) RTL patcher with mixed-script direction detection, math and LaTeX handling, RTL tables, and a custom font settings panel for Persian, Arabic, and Hebrew.
- [`Menachem138/rtl-forge`](https://github.com/Menachem138/rtl-forge) — a conservative, CSS-first RTL approach using `unicode-bidi: plaintext` that avoids mutating text nodes or inserting artificial bidi characters (macOS / Electron).
- [`Quegenx/codex-hebrew`](https://github.com/Quegenx/codex-hebrew) — full Hebrew UI localization and translation (22MB+ catalog with ICU format support) and standalone installers for macOS and Windows.

More related projects can be added here as the ecosystem grows.

---

## License

MIT
