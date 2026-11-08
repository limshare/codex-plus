# Codex Desktop internals discovered during Codex Plus navigation work

This records the current Codex Desktop behavior investigated for reliable clicks on Codex Plus-created synthetic thread rows. These are private implementation details and can change between releases.

## Runtime and ASAR

Codex Desktop is an Electron application. Its bundled web UI normally runs at `app://-/index.html` and is stored in an `app.asar` archive under the installed WindowsApps directory.

User-launched Codex Plus windows use one shared Electron profile, a loopback port, and a window ordinal:

```text
--remote-debugging-port=<port>
--remote-debugging-address=127.0.0.1
--user-data-dir=<shared-profile>
--codex-plus-window-title-ordinal=<ordinal>
```

The port and profile must be paired because multiple Codex processes may be running. User-launched Plus windows reuse the shared process/profile and ask Codex's native `electronBridge.sendMessageFromView({ type: 'open-in-new-window', path })` bridge to create another renderer window. Codex-launched verification windows use `Launch-CodexAgentWindow`, which allocates a fresh port and an isolated `profile\agent-*` directory so the user's shared session is never reused. The repository ASAR helpers in `src/shared/asar.ps1` read archive entries without unpacking or modifying the application.

The manager watches the visible `ChatGPT hit a snag` / `Try again to continue` page. It clicks the page's `Try again` control up to three times, checking again after each click; if the snag remains, it opens one home-route window through Codex's native bridge and leaves the original window open. Recovery attempts and the replacement result are recorded in the manager log.

Important shipped assets included:

```text
sidebar-thread-navigation-<hash>.js
app-server-manager-signals-<hash>.js
use-navigate-to-local-conversation-<hash>.js
worktree-init-row-<hash>.js
development-<hash>.js
src-<hash>.js
```

Hashes are release-specific, so runtime code should resolve names from the main script using stable prefixes.

## React fibers and app scope

React attaches an internal fiber to rendered elements under a property beginning with `__reactFiber$`. Fibers expose `memoizedProps`, `memoizedState`, `return`, and `child`.

Walking `return` follows component ancestry. Walking a function component's hook list follows `memoizedState`, then `next`.

The mounted Codex app scope is held in React hook state. The useful object has this shape:

```text
candidate.node.store
candidate.get
candidate.set
```

It is accessed with `scope.get(signal, key?)` and `scope.set(signal, value)`. It is not a stable global. A real Codex-rendered sidebar row is the safest fiber starting point; synthetic rows may not own a fiber.

## Thread IDs and locations

Codex uses local thread keys such as `local:<conversation-id>`. Synthetic rows generally store the bare conversation ID. The implementation trims, lowercases, and removes a leading `local:` or `remote:` prefix before using an ID.

Sidebar location values include:

```text
project:<project-id>
flat-chats
```

These describe sidebar selection state. They are not the main conversation URL.

## Native thread navigation

The sidebar navigation module and app-server manager perform separate parts of navigation.

The app-server side was originally equivalent to:

```text
manager = scope.get(appServer.c, 'local')
appServer.Et(scope, conversationId, 'local')
manager.activateThreadSummary(conversationId)
```

The minified `Et` export is release-specific and changed from a function to an object in Codex 26.715.3651. Codex Plus therefore treats that preparation call as optional and invokes it only while it is callable. `activateThreadSummary` plus React Router navigation remains sufficient for catalog-backed conversations and must not be blocked by the optional export changing shape.

`manager.getConversation(conversationId)` can be used as a sanity check when available.

The sidebar navigation module's `navigation.t` updates the internal sidebar route/location. It does not, by itself, change the main conversation.

The native row component, found in `worktree-init-row-<hash>.js` (minified as `rr`), effectively does:

```text
dispatch/prepare navigation
onBeforeNavigate()
activateThreadSummary(conversationId)
navigateToLocalConversation(conversationId)
startTransition(() => {
  onSelect()
  onClick()
})
```

The missing operation in the first direct implementation was `navigateToLocalConversation`.

## React Router

`use-navigate-to-local-conversation-<hash>.js` wraps React Router's `useNavigate` hook. The imported route builders reduce to:

```text
Ui(value) = value
Tt(value) = '/local/' + value
```

The router was not exposed as a usable `window.__reactRouterDataRouter` in the investigated page. The mounted router provider was visible through fiber props, however. Its props contained `location` and a `navigator` with:

```text
createHref
createURL
encodeLocation
push
replace
go
listen
```

The native-equivalent main-view transition is:

```text
routerNavigator.push('/local/' + conversationId)
```

This is distinct from updating the sidebar route atom.

## Why the first attempt looked successful

The first direct path activated the thread and called the sidebar navigation function. That changed internal sidebar atoms and could leave a project collapsed, but the main conversation stayed on the previous thread because React Router had not moved.

A native click changed the main content. Therefore the reliable verification signal is rendered conversation content, not only sidebar state.

## Synthetic rows

Codex Plus-created rows use attributes including:

```text
data-codex-plus-sidebar-synthetic-row
data-codex-plus-thread-id
data-codex-plus-source-list-label
data-codex-plus-source-row-text
data-codex-plus-thread-wired
```

They can contain cloned or wrapped native row markup. Nested native attributes may therefore describe a different original row than the outer synthetic target. The outer synthetic row's thread ID is the intended target.

The handler stops the synthetic event from being treated as a click on the nested native row, starts conversation hydration through Codex's mounted manager, and performs direct Codex navigation immediately. History hydration completes in the background and wakes the mounted view when the canonical turns arrive. It does not fall back to clicking the source row, because that changes the project UI and defeats the purpose of Recents.

## Current direct algorithm

```text
1. Read the synthetic row conversation ID.
2. Find a real sidebar React fiber.
3. Find the app scope from React hooks.
4. Find the mounted React Router navigator in fiber props.
5. Get the local app-server manager.
6. Start `hydrateBackgroundThreads(..., { includeTurns: true })` when the conversation is not already in the store.
7. Push /local/<conversation-id> through React Router without awaiting full history.
8. Wake the mounted view after background history materializes.
9. Update Codex sidebar route/location state.
```

The implementation is in `src/codex/sidebar-paging.ps1`. The installed copy must stay synchronized at `C:\Users\Noam\AppData\Local\Codex Plus\runtime\src\codex\sidebar-paging.ps1`.

## Verification rules

- Inspect existing debug ports and profile pairs before restarting.
- Use repository DevTools helpers for read-only inspection.
- Use real mouse input for UI clicks.
- Do not use a live script-injection helper as a test mechanism.
- After runtime changes, launch a fresh Plus instance through the installed launcher Desktop\Codex Plus.lnk
- Verify the exact synthetic row and its initial state.
- Verify the main conversation title/content after clicking.
- Verify the project remains collapsed/hidden when that is part of the test.

The decisive check is: before, the main view shows conversation A; after a real click on the synthetic row for B, the main view shows conversation B.

## Version compatibility gate

`tools/test-codex-version-compatibility.ps1` is the version-aware release gate. It is attach-only: the user launches a fresh Codex Plus instance from the active Codex chat, then supplies that instance's exact debug port and optional profile path. The runner never launches or terminates Codex.

The gate runs all checked-in offline tests, validates the live injected globals and DOM, resolves the current React app scope and Router navigator, imports the release-specific `sidebar-thread-navigation` and `app-server-manager-signals` assets, verifies the local manager contract, and performs a real mouse click on a synthetic thread whose source project is closed. It records `%LOCALAPPDATA%\Codex Plus\compatibility.json` only after the target row becomes active, the main conversation changes to the intended title, and the source project remains closed.

The record includes both the installed Codex package version and a fingerprint of the checked-in runtime sources. Either changing invalidates the previous result and requires a new live pass.

## Working-thread spinner

Native thread rows expose their React `statusState` through the live row fibers. A thread that is currently working has `statusState.type === "loading"`; this is independent of whether that thread is the currently selected route. The native row may therefore be working while `isActive` is false.

Synthetic rows still mirror selection with `data-app-action-sidebar-thread-active="true"` and `aria-current="page"`, but `syncSyntheticThreadActiveState()` builds a separate working-thread set from native sidebar rows and their React fibers. Native `.animate-spin` indicators remain in their source rows; cloned native status rails are removed from Recents, which then gets at most one Plus-owned fallback spinner. Runtime status records are resolved by source priority so a terminal update can clear an older `loading` record; the same working ID drives the synthetic mirror, so changing the selected synthetic thread does not move the spinner.

While the selected conversation is responding, the injected context-badge payload keeps the chat title and appends a Plus-owned rotating circle followed by the elapsed time read from the latest native `Working for ...` label. The time retains the chat's format and updates on the session-monitor tick. If the native timer is not mounted, the time stays empty rather than starting a different clock. The native title is restored when the response settles.

Synthetic Recents check project ownership before falling back to Tasks: a thread is a project thread when Codex places its normalized key in `projectGroups`, when its native row belongs to a `Scheduled tasks in <project>` list or project row, or when it is in a uniquely matched Codex-managed worktree. A matching working directory alone is not ownership: projectless tasks may intentionally run from a project's checkout and must remain under Tasks.

Archived threads can remain hydrated in Codex's conversation cache after their native sidebar row and summary are removed. Synthetic Recents therefore consult the live managers' canonical archive-suppression state (`getSuppressedArchivedConversationIds`, with the backing archive map and suppression predicates as compatibility fallbacks) and exclude those normalized thread IDs. The empty-catalog grace path also removes known archived rows before preserving any remaining rows, so archiving the final visible recent cannot leave a stale synthetic entry behind.

Native project child lists also mirror the rendered visibility of their owning project row. If paging or Codex hydration hides the row (through `hidden`, `aria-hidden`, or CSS on a wrapper), Plus hides the complete child list so a task cannot appear as an orphan directly beneath the Projects heading.

Both indicators are attached to the inner thread button, not the outer drag/list wrapper. The Plus fallback uses the native `52px` right-side indicator geometry and remains visible while the row is hovered. Synthetic labels prefer the matching native row's rendered title by thread ID, with the live Codex conversation title used only as a fallback.

## Fragility notes

React fiber names, hook layouts, minified names, ASAR hashes, app-scope signal shapes, router nesting, local/remote route formats, and synthetic row markup can all change. Feature-detect methods and keep direct navigation bounded. Never treat a sidebar route update alone as proof that the main conversation opened.
