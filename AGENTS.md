# AGENTS.md
- IMPORTANT: when changing repo code that affects runtime behavior, update both the checked-in source and the installed desktop/runtime copy together so Codex Plus stays in sync.
- When changing repo code that affects runtime behavior, update the checked-in source and the installed desktop/runtime copy together so the deployed Codex Plus behavior stays in sync with the repo.
- After changing repo code, allways update the live runtime code and launch a fresh Codex Plus instance and verify the live result before reporting completion.
- Keep reusable helper scripts under `tools/`.
- For live Codex Plus app debugging in this repo, inspect already-running debug ports with `tools/invoke-codex-devtools.ps1` before adding new launcher logic or assuming the current DOM shape.
- Treat `skills/codex-debugging/` as the repo-owned source of Codex Plus debugging guidance for this project.
- Use `scratch/` for temporary throwaway files and local experiments.
- When the use write C it mean commit.
- On Windows, run PowerShell-based tests and scripts with `powershell.exe` first; use `pwsh.exe` only if Windows PowerShell is unavailable.
- To avoid PowerShell command-line / background task parser errors caused by premature variable expansion (e.g., `$var` expanding to empty string in double-quoted `-Command` strings leading to `= 'path'`), execute multi-line PowerShell logic via script files in `scratch/` or `tools/` with `-File`, or wrap inline commands in single quotes / escape `$` as `\`$var`.
must read skills\codex-debugging\SKILL.md first before doing anything related to codex plus.
