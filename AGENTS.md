# AGENTS.md
- IMPORTANT: when changing repo code that affects runtime behavior, update both the checked-in source and the installed desktop/runtime copy together so Codex Plus stays in sync.
- When changing repo code that affects runtime behavior, update the checked-in source and the installed desktop/runtime copy together so the deployed Codex Plus behavior stays in sync with the repo.
- When you author or modify repo code that affects runtime behavior, update the live runtime code and launch a fresh Codex Plus instance to verify the live result before reporting completion. This does not apply when you are only reviewing, testing, committing, or otherwise handling code changes authored by someone else.
- Keep reusable helper scripts under `tools/`.
- For live Codex Plus app debugging in this repo, inspect already-running debug ports with `tools/invoke-codex-devtools.ps1` before adding new launcher logic or assuming the current DOM shape.
- Treat `skills/codex-debugging/` as the repo-owned source of Codex Plus debugging guidance for this project.
- Use `scratch/` for temporary throwaway files and local experiments.
- When the use write C it mean commit.
- To avoid PowerShell command-line / background task parser errors caused by premature variable expansion (e.g., `$var` expanding to empty string in double-quoted `-Command` strings leading to `= 'path' : The term '=' is not recognized`):
  - **NEVER** use double quotes around `-Command` when variables are used (e.g., `powershell.exe -Command "$var = ..."` will always fail because the host shell expands `$var` to an empty string before execution).
  - **Preferred**: Write PowerShell logic to a script file under `scratch/` (temporary) or `tools/` (reusable, e.g., `tools/sync-runtime.ps1`) and run via `powershell.exe -NoProfile -ExecutionPolicy Bypass -File <path.ps1>`.
  - **Inline alternative**: If using inline `-Command`, wrap the entire command strictly in single quotes: `powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '...'`, or escape every `$` as `\`$var`.
- To avoid lingering background processes and tasks:
  - For quick commands (syncing files, checking status, running tests), set `WaitMsBeforeAsync` high enough (e.g., 10000ms - 30000ms) to ensure synchronous execution instead of getting pushed to background tasks.
  - If a command is sent to the background as a task and fails, errors, or hangs, immediately terminate it using `manage_task(Action: 'kill')` so it does not linger.
  - Always clean up spawned PowerShell child processes and test instances when completing or retrying tasks.
must read skills\codex-debugging\SKILL.md first before doing anything related to codex plus.
