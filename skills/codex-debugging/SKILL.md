---
name: codex-debugging
description: Inspect and verify Codex Plus surfaces and debugger targets in a newly launched agent-isolated Plus window; use when checking the app, finding the correct DOM target, or validating live behavior. Never attach to a pre-existing user window unless the user explicitly identifies that window and directs inspection there.
---

# Codex Debugging

## Purpose

Use this skill when you need to inspect a running Codex process, confirm which surface is active, or verify that a UI change landed in the right document.

This repo-local copy includes a Codex Plus method for attaching to an already-running desktop instance through its loopback DevTools port.

## Window and profile semantics

### Single-window invariant

- Each agent may have at most one agent-created Codex Plus window open at a time.
- Before launching a new agent-created window, close the agent-created window currently tracked for the task using the graceful, identity-scoped close procedure below, then confirm that its profile-matching browser process, loopback port, and renderer are gone.
- When the agent is done with the current window, close it before finishing the task. Do not leave an agent-created window open for a later task.
- If a new runtime load or a second verification pass is needed, close the current agent-created window first and launch a replacement; never keep both open concurrently.
- This one-window limit applies only to windows created by the current agent. Pre-existing or user-launched Codex windows are not owned by the agent and must remain open.

- User-launched Codex Plus windows use the shared `Codex Plus\profile\shared` Electron profile and the user's shared runtime port. This preserves cross-window state and is the normal shortcut/UI path.
- Codex-launched verification windows use a distinct `codex-agent-*` manager process, manager key, named pipe, health/log pair, fresh remote-debugging port, and separate `Codex Plus\profile\agent-*` profile. They must not reuse the user's shared manager process, browser process, port, or profile.
- For live verification, use only the fresh agent-isolated Codex Plus window created for the current verification. Its port/profile pair is the authoritative identity of the test target.
- Before launch, record all existing `--remote-debugging-port` and `--user-data-dir` pairs without attaching to their DevTools targets. Treat them as user windows and exclude them from inspection.
- After launch, attach only to the new port/profile pair returned by the agent launcher, then select its exact `app://-/index.html` target.
- Reusing an existing process/profile is acceptable only when the launch created a new native window/renderer. If the launcher merely focuses or reuses an existing window, or the fresh renderer exits, stop. Do not fall back to a pre-existing window.
- Freshness is proven by the before/after port/profile delta returned by the agent launcher, plus its new renderer target. If the returned pair already existed before launch, stop instead of inspecting a user window.
- A user may override this rule only by explicitly directing inspection of a specific existing window, port, profile, or ordinal. A general request to inspect or verify the app is not an override.
- The one agent-created window launched for the current verification remains the only eligible test window until it is closed.
- Track the current agent-created window in a task-local cleanup record containing its `port`, matching `--user-data-dir`, manager key, and native window or renderer identity. Replace the record only after the old window has been closed and confirmed gone.
- As soon as an agent-created window is no longer needed—and again during the final cleanup pass before completing the task—revalidate its recorded identity and close it gracefully. Close only windows created by the agent during the current task and absent from the pre-launch inventory.
- Never close, restart, terminate, or replace a pre-existing or user-launched Codex window. If ownership or identity cannot be proven, leave the window open. If a fresh runtime load is required, close the current agent-created window first, then launch one replacement isolated agent window.
- Close an eligible agent-created window through a graceful, identity-scoped native close request. Record the browser PID, matching profile, port, and the real application HWND while the window is still visible; do not rely on a later `Get-CodexVisibleWindowHandles` call because a minimized window may return zero handles. Revalidate that the HWND belongs to the recorded browser PID/profile, restore it with `ShowWindow(hwnd, SW_RESTORE=9)`, then send `WM_SYSCOMMAND` with `SC_CLOSE=0xF060` (or `WM_CLOSE=0x0010`) to that exact HWND. If `MainWindowHandle` has become zero, use the recorded HWND; only fall back to a newly enumerated top-level handle when its process identity and application title are both verified. Wait for the profile-matching browser process and loopback port to disappear, and confirm no matching renderer remains. If the close request fails, retry once after restoring the window, then leave the window open and report it; never escalate to `Stop-Process`, broad process termination, or manager termination.
- Never manually stop, kill, or replace any Codex Plus manager process. Do not use `Stop-Process`, task termination, service/process replacement, or an equivalent direct action against a shared or agent manager.
- A normal launcher-triggered manager refresh is safe only with a runtime that does not use `KILL_ON_JOB_CLOSE` (diagnostic runtime `2026.09.10.2` or newer). The manager's Job Objects may terminate processes only after the manager has revalidated that the instance has no open window; closing a manager handle must leave live Plus windows running.
- Before a safe refresh, record the active manager key/PID/generation, Plus browser PID, debug port, user-data-dir, and manager-specific health path (`manager-health.json` for shared or `manager-health.<manager-key>.json` for agent launches). Trigger the refresh through the normal Codex Plus launcher/registration path, never by terminating the manager directly.
- After a safe refresh, verify that the new manager reports the expected runtime version and that the existing Plus browser PID/window, port, profile, CDP connection, and native visibility remain intact. Treat any PID change as a restart to investigate, not as successful refresh behavior.
- If the active manager reports a runtime older than `2026.09.10.2`, do not refresh it while Plus windows are live; tell the user that the old manager must be migrated with the documented safe path or that they must manually restart the app.

## Workflow

1. Record existing Codex Plus process identities before launch, but do not attach to or inspect their debugger targets.
2. Synchronize the installed runtime and launch the agent-isolated Codex Plus window when live verification actually requires a fresh renderer/runtime instance—most importantly after changes to the Codex payload, injected UI, or other behavior that is loaded only during startup. Do not launch a user-shared window merely because installer files, the session monitor, or another background/runtime script changed; those changes can be verified with source/runtime checks and tests. Already-open Plus windows retain their loaded code; leave them open.
   - Sync the checked-in runtime before launching:
     ```powershell
     $repoRoot = 'C:\Users\Noam\Documents\code\codex-plus'
     . (Join-Path $repoRoot 'patch.ps1') -SkipMain
     Install-CodexPlusRuntimeFiles -SourceRoot $repoRoot | Out-Null
     ```
   - Launch through the repo-owned agent helper. It creates the new port/profile pair and returns JSON; do not scan the post-launch process list to guess the target:
     ```powershell
      $launchJson = & powershell.exe -NoProfile -File (Join-Path $repoRoot 'tools\launch-codex-plus-agent.ps1') -AgentTitle 'Thread title under test'
     $launch = ($launchJson | Select-Object -Last 1) | ConvertFrom-Json
     $requestedPort = [int]$launch.port
     $requestedProfile = [string]$launch.user_data_dir
     if ($launch.manager_key -notlike 'codex-agent-*' -or $requestedPort -le 0 -or [string]::IsNullOrWhiteSpace($requestedProfile)) {
         throw 'Codex Plus agent launcher did not return a valid isolated identity.'
     }
     ```
   - After launching a fresh Plus window, wait 60 seconds before attaching to its debugger or inspecting its UI. This gives the isolated profile, manager registration, splash flow, and new renderer time to settle.
   - Do not launch raw ChatGPT.exe when the goal is to reproduce Codex Plus runtime behavior.
    - The agent helper sets up the dedicated manager process, isolated profile, fresh debug port, manager registration, minimized startup, and watchdog flow used by Codex. User-launched windows remain on the shared manager/profile/port.
    - Pass the originating thread title with `-AgentTitle`; the native window title uses it instead of generic `Codex`, and the taskbar icon keeps the user icon while adding a stable per-agent color dot shared by every window that agent opens. `CODEX_THREAD_TITLE` (then `CODEX_AGENT_TITLE`) is accepted as the helper fallback when the parameter is omitted.
   - Before launching, record the existing Codex Plus --remote-debugging-port and --user-data-dir pairs.
   - After launch, use only the returned port and profile. Never attach to a pre-existing window merely because it has a matching title or is reachable on another port.
   - If you updated a Codex payload or injected renderer behavior, do not inject the script into an already-open page; close the current agent-created window if one exists, then launch one fresh Plus window and verify the change there.
   - For installer, launcher, session-monitor, or other non-renderer runtime changes, do not launch another Plus window unless the user explicitly requests live verification. Never restart an existing window; record that existing windows retain the old loaded code and that the change will apply to the next fresh launch.
   - When verification no longer needs the agent-isolated window, immediately revalidate its recorded identity and close it with the exact-HWND restore/`SC_CLOSE` procedure above. Before reporting completion, perform a final cleanup pass for the current agent-created window and leave every pre-existing or user-launched window open.
   - A manager-only refresh does not require a new Plus window. Use the safe refresh procedure above, then verify manager health and process continuity without touching the existing renderer.
3. Resolve the debug port only for the fresh agent-launched Codex instance.
   - Check the running `ChatGPT.exe` command line for `--remote-debugging-port=...`.
   - Use the launcher-scoped port for the new instance you are inspecting.
   - Pair the port with the matching `--user-data-dir` so you stay attached to the intended Plus runtime.
   - If you just launched a fresh window, restrict attachment to the returned new port/profile pair and, when needed, a native window handle and/or CDP target ID that did not exist before launch.
   - Do not assume `18317` or use a saved state port belonging to an older window.
4. Open the debugger list from `http://127.0.0.1:<port>/json/list` or the IPv6 loopback equivalent when needed.
5. Identify the active surface:
   - main chat surface
   - tabpanel or other app panel
   - browser/resource panel
   - separate frame or target, if present
6. Verify the exact node or state source before changing behavior.
   - Use stable selectors for the relevant surface.
   - Do not assume a browser-like panel is an iframe or webview.
   - Do not trust a window title, launcher result, or saved state file by itself; verify the fresh session by matching the live process, port/profile runtime, a newly appeared native window or CDP target, and the visible window title together before you inspect the DOM.
7. Verify live results in DevTools.
   - Check computed `direction`, `text-align`, and `unicode-bidi` when relevant.
   - Confirm the target surface exists and is the one you expect.
8. If the UI does not visibly expose the data you need, inspect client-side state separately from the rendered DOM.
9. Use the live probe script or the PowerShell helper for a quick read-only check of the current debugger target. Close the current agent-created window before launching any replacement window.

## Codex Plus Method

When working inside this repo, prefer the checked-in helper at `tools/invoke-codex-devtools.ps1`.

Use it only after selecting the exact fresh Codex Plus window launched for the current verification.

Examples:

```powershell
powershell -NoProfile -File tools\invoke-codex-devtools.ps1 -Port 18320 -Expression "document.title"
```

```powershell
powershell -NoProfile -File tools\invoke-codex-devtools.ps1 -Port 18320 -Expression "JSON.stringify(Array.from(document.querySelectorAll('div[data-app-action-sidebar-project-row]')).map((row) => ({ text: row.innerText, id: row.getAttribute('data-app-action-sidebar-project-id') })))"
```

Use this method before adding new launcher logic when the goal is inspection only.

### Port resolution

When resolving the fresh launch port:

- diff the pre-launch and post-launch `ChatGPT.exe` process sets and read `--remote-debugging-port=...` from the launcher-scoped process when one is created
- require the matching new `--user-data-dir` returned by the agent launcher; it must not be the shared user profile or any pre-launch profile
- infer the live port from the visible browser-process command line before trusting `Codex Plus\state.json`
- if a saved state port and the live process port disagree, use the live process port
- when launching a new window for debugging, use the returned new port/profile pair and, when necessary, diff the before/after native-window handles and CDP target IDs. Select only the new runtime and its exact main page target.
- if multiple Codex Plus windows are open, exclude every pair that existed before the current launch
- if no new port/profile pair or renderer target exists, stop instead of attaching to an older window.

### Inspection order

1. Check the DevTools target list for the chosen port.
2. Confirm the active `page` target is the Codex app page, usually `app://-/index.html`.
3. Query the DOM for the surface you care about.
4. If the DOM is insufficient, inspect client-side state or global stores next.
5. Only after that should you decide whether launcher/runtime changes are needed.

### Avatar overlay and duplicate page targets

Fresh Codex Plus profiles can expose more than one `page` target on the same debug port. A common pair is:

- `app://-/index.html?initialRoute=/avatar-overlay` — the transient avatar/splash overlay.
- `app://-/index.html` — the real Codex renderer containing the sidebar and conversation surface.

Both targets can have the title `Codex`, so never select the first page by title or list order. Query `/json/list`, then select the target whose URL is exactly `app://-/index.html` (without `initialRoute` or another query string). Preserve its exact target `id` and use that ID with the helpers:

```powershell
$targets = Invoke-RestMethod -Uri 'http://127.0.0.1:<port>/json/list' -UseBasicParsing
$targets | Where-Object { $_.type -eq 'page' } | Select-Object id,title,url

powershell.exe -NoProfile -File tools\invoke-codex-devtools.ps1 `
  -Port <port> -Id <main-page-id> -Expression "location.href"

powershell.exe -NoProfile -File tools\invoke-codex-devtools-mouse.ps1 `
  -Port <port> -Id <main-page-id> -X 260 -Y 399
```

If only the avatar-overlay page exists, wait and re-query `/json/list` on the same port. If the exact main page appears, attach to that new target. If the overlay remains after the launcher settling window, record the fresh live verification as incomplete; do not silently attach to an older Codex Plus window. Do not use computer-use to click or dismiss the overlay: Codex desktop automation is outside that skill's allowed scope.

### Verification method

Use a consistent live-verification loop when checking UI behavior:

1. Verify in the repo first when a local automated test exists.
2. Launch or attach to the real desktop surface that users run.
3. Resolve the live debug port from the running process command line, not from an assumed default.
4. Inspect the exact DOM node or state source that drives the behavior before interacting with it.
5. Record the initial state using stable facts such as attributes, visibility, text, counts, or computed styles.
6. Trigger the real interaction on the exact control you inspected.
7. Record the resulting state using the same measurements so the before and after comparison is explicit.
8. If runtime-installed files are involved, close the current agent-created window first, then launch one replacement isolated desktop instance and repeat the live check there without closing or restarting any pre-existing or user-launched window.
   - Prefer a fresh launcher-scoped Plus copy over hot script injection whenever you need to verify a local runtime change. After the check, gracefully close the single isolated window created for the current task.

When writing down verification results, prefer concrete observations over impressions:

- which process and debug port were used
- which surface or list was inspected
- what the initial state was
- what interaction was triggered
- what changed afterward
- whether the result still held in an additionally launched fresh instance

### Codex Plus UI-specific checks

- Do not treat `data-app-action-sidebar-thread-active` as the only proof that a synthetic thread opened. Confirm the URL, conversation id, composer content, project label, and other live composer markers as well.
- Preserve the full identity of every inspected window as a tuple of `port`, matching `--user-data-dir`, and window ordinal. When comparing old and new windows, attach only to the port/profile pair introduced by the fresh launch.
- A fresh Plus profile may initially show `avatar-overlay`; follow the duplicate-target procedure above and verify the exact main page target before inspecting the composer.
- For visual comparisons, measure the actual UI as well as its text: use `getBoundingClientRect()`, computed height and width, classes, icon presence, `pointer-events`, and `tabindex`. Compare the same composer row in the old and new windows.
- Persistent composer snapshots are session state. When their structure changes, bump the storage key version so stale serialized markup cannot make a new runtime appear unchanged.
- Distinguish the live composer controls from the persistent informational copy. A persistent control with `pointer-events: none` is not an interactive source of truth and must not be clicked during verification.
- When testing a synthetic-row click, target the real descendant with `role="button"` when present, rather than assuming the outer `role="listitem"` wrapper owns the click handler.
- Context that must survive the native new-chat navigation cannot rely only on `window` globals. Persist it in `sessionStorage`, and clear it only after the live composer itself reflects the restored project and other settings.

## Practical Rules

- Prefer debugger verification in a fresh agent-launched Codex Plus window; never reuse a user window for convenience.
- Never directly stop or restart the Codex Plus global manager. If a manager-only reload is required, use only the safe launcher-triggered refresh procedure and verify PID/profile/CDP continuity afterward.
- Never run manager contract tests against the live shared profile. Use a distinct test `user_data_dir`, and ensure diagnostics, process matching, Job Object assignment, and cleanup are scoped to that registered profile so test teardown cannot adopt or terminate a live Plus process.
- Keep the scope limited to inspection and validation.
- If a marker or title is used for debugging, treat it as a diagnostic aid rather than the actual fix.
- Distinguish these three questions clearly:
  - is the app running with a live debug port
  - is the data present in client state
  - is the data rendered in the DOM
- When verifying sidebar or pager behavior, identify the exact list container first:
  - confirm the section `role="list"` and its `aria-label`
  - distinguish real pager controls from ordinary row buttons with the same text
  - check the current loaded-state attribute before and after interaction
- A UI control can look correct but still be wired to the wrong surface or wrong row:
  - do not assume a visible `Show more` label belongs to the section you care about
  - verify the pager node is the one inside the intended list, not a row action elsewhere
  - use a real mouse click or direct element click on the exact control you identified
- If a click appears to do nothing, inspect the live DOM for:
  - duplicate lists or duplicate pager rows
  - hidden buttons with the same text
  - stale state attributes that never change after the interaction
- For open/close controls, verify both directions explicitly:
  - capture the expanded state and visible list before clicking
  - click the exact control you inspected
  - confirm `aria-expanded`, hidden state, and list visibility after collapse
  - click again and confirm the state returns to the original open form
- When validating data-bearing surfaces:
  - do not assume visible text is the full source of truth
  - confirm whether the required value lives in attributes, adjacent nodes, or client state
  - record whether your conclusion came from DOM inspection or state inspection

## References

- See [Probe Script](scripts/codex_live_probe.js) for the read-only debugger probe.
- See `tools/invoke-codex-devtools.ps1` for the Codex Plus live DevTools helper.
