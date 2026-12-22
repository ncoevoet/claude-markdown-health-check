# Hook Latency + Reliability — Phase 16

Per-hook reliability mined from `attachment.type == "hook_success"` and `attachment.type == "hook_non_blocking_error"` events in JSONL. Runs at Standard + Deep depth.

## Source

`history-scan.json` → `.hookEvents[<hookName>]` = `{total, failures, events}`.

Telemetry-side latency data (`waiting_for_user_permission_ms`) is NOT captured by the local Claude Code telemetry stream observed on this install — the planned `HOOK-SLOW` heuristic is parked until that data path is reinstated.

## Tags

| Tag | Condition | Tier |
|---|---|---|
| `HOOK-FAILING` | `total>=10 AND failures/total > 0.25` | Structural; **Critical** at `failures/total == 1.0 AND total >= 5` |
| `HOOK-NEVER-FIRED` | hook registered in `settings.json` but `total == 0` in window | Hygiene |
| `HOOK-EVENT-MISMATCH` | hook's registered events differ from observed `events[]` set | Structural |
| `HOOK-SLOW` | parked (no latency data) | — |

`HOOK-FAILING` is owned by this phase (not phase 19) so it fires at Standard depth too.

## Global disable guard

When `settings.json` (or `settings.local.json`) sets `"disableAllHooks": true`, every
hook is globally off, so a registered hook that never fires is EXPECTED, not a defect.
Suppress `HOOK-NEVER-FIRED` and `HOOK-EVENT-MISMATCH` for that scope (`HOOK-FAILING`
cannot arise either — nothing executes); emit at most one `[OBSERVATION]` that hooks are
globally disabled. The static safety tags (`HOOK-NO-SHEBANG`, `HOOK-UNSAFE-SHELL`,
`HOOK-EXIT-NONBLOCKING`, `HOOK-ENV-LEAK`) STILL apply — they audit the script on disk,
which a future re-enable would run.

The same reasoning covers a hook already flagged `HOOK-HTTP-BLOCKED`: Claude Code refuses to run
it, so `HOOK-NEVER-FIRED` and `HOOK-EVENT-MISMATCH` are expected for that hook and are suppressed
— report the blocked allowlist, not the idle hook.

## Hook events and their matchers (canonical)

A hook `matcher` matches a TOOL NAME only for tool-events. For every other event
the matcher is an event-specific keyword, so judging it against the tool list
(Phase 14 `DEAD-MATCHER`, or `HOOK-EVENT-MISMATCH` here) would mis-flag valid
hooks. Per the [hooks doc](https://code.claude.com/docs/en/hooks):

| Event | Matcher matches |
|---|---|
| `PreToolUse` `PostToolUse` `PostToolUseFailure` `PermissionRequest` `PermissionDenied` | a tool name (`Bash`, `Edit\|Write`, `mcp__server__.*`) |
| `SessionStart` | `startup` `resume` `clear` `compact` `fork` |
| `SessionEnd` | `clear` `resume` `logout` `prompt_input_exit` `other` |
| `Setup` | `init` `maintenance` |
| `Interrupt` | the interrupt source: `user` `session` `system` (default timeout 30s) |
| `PreSkillShellCommand` | the tool that runs a skill's injected command: `Bash` `PowerShell` (can block it) |
| `InstructionsLoaded` | `session_start` `nested_traversal` `path_glob_match` `include` `compact` |
| `UserPromptExpansion` | a skill or command name |
| `FileChanged` | literal filenames to watch (`.envrc\|.env`) |
| `StopFailure` | error type (`rate_limit`, `server_error`, …) |
| `Elicitation` `ElicitationResult` | an MCP server name |
| `PreCompact` `PostCompact` | `manual` `auto` |
| `Notification` | notification type (`permission_prompt`, `idle_prompt`, …) |
| `SubagentStart` `SubagentStop` | agent type (`Explore`, `Plan`, custom) |
| `ConfigChange` | config source (`user_settings`, `project_settings`, …) |
| `PreModelSwitch` `PostModelSwitch` | the canonical model name (`claude-opus-5`, `.*opus.*`) |
| `DirectoryAdded` | the add source (`slash_command`, `register_repo_root`) |
| `UserPromptSubmit` `Stop` `PostToolBatch` `SessionEnd`-less events | no matcher (always fires) |

Other current events that take no/elsewhere-defined matchers: `TaskCreated`,
`TaskCompleted`, `CwdChanged`, `WorktreeCreate`, `WorktreeRemove`, `MessageDisplay`
(no matcher; default timeout 10s), `TeammateIdle`. Treat any of these event NAMES as valid — do not flag an
unfamiliar event as an error.

## Matcher validity

- A matcher must be ONE string. An array is invalid (`HOOK-MATCHER-ARRAY`); under `PreToolUse` or `PermissionRequest` none of that file's other hooks load either.
- Matching is case-sensitive and tool names are capitalised: `bash` matches nothing (`HOOK-MATCHER-CASE`).
- A matcher of only letters, digits, `_`, `-`, spaces, `,` and `|` is an exact-string list (`|` or `,` both separate, from v2.1.191); anything else is a JavaScript regex.
- A bare `mcp__server` is compared as an exact string and matches no tool; `.*` is required, as in `mcp__server__.*` (`HOOK-MATCHER-BARE-MCP`).

## Report block

```
### Hook Health
Hooks: N total · Failing: A · Never-fired: B · Event-mismatch: C
Worst: <hookName>(F/T failed)
```

## Remediation order

1. `HOOK-FAILING` (Critical) → investigate the hook script; the audit cannot fix script logic.
2. `HOOK-EVENT-MISMATCH` → reconcile the registration in `settings.json` with where the hook actually fires.
3. `HOOK-NEVER-FIRED` → unregister or document why it's idle.
