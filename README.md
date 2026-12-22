# /markdown-health-check

[![CI](https://github.com/ncoevoet/claude-markdown-health-check/actions/workflows/ci.yml/badge.svg)](https://github.com/ncoevoet/claude-markdown-health-check/actions/workflows/ci.yml)
[![version](https://img.shields.io/badge/version-0.21.1-blue)](plugin/.claude-plugin/plugin.json)
[![license](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Claude Code plugin](https://img.shields.io/badge/Claude%20Code-plugin-8A2BE2)](https://code.claude.com/docs/en/plugins)

**Tracks the live Claude Code spec** — thresholds are fetched from the official docs and cached weekly, so the audit never drifts from the product.

A `.claude/` ecosystem auditor for [Claude Code](https://code.claude.com/docs/en/overview). One slash command scans your skills, commands, hooks, agents, settings, plugins, and auto-memory — across both the user tree (`~/.claude`) and the project tree (`./.claude`) — and prints one flat, prioritized health report. 

It finds dead references, weak or mismatched triggers, token bloat, skill-listing-budget overflow, frontmatter violations, dormant skills, failing hooks, drifted permissions, dead memory links, and per-session context bloat.

It reports first and waits. Nothing is edited, moved, or deleted until you reply naming which findings to fix — that autonomy gate is built into the command.

## Demo

![/markdown-health-check report](docs/demo.png)

A scorecard with a letter grade, an always-on per-file CLAUDE.md (or `AGENTS.md`) score, and findings grouped by area — each a plain-language line led by a colored 🔴 / 🟠 / 🟡 / 🔵 badge with the trailing machine tag. It reports first and waits — nothing is touched until you reply.

## What it checks

| Area | Examples of findings |
|---|---|
| **Skills** | missing or oversized `description`, frontmatter `name` ≠ directory, triggers that don't match real usage, oversized `SKILL.md` with no `references/`, dead internal paths, XML tags / reserved words in names, Windows paths, time-sensitive wording, vague names, skill bodies over the post-`/compact` 5,000-token cap, and (plugin trees) bundled scripts with a network surface, hidden-behaviour wording, `Server:tool_name` MCP references, or a hard directive in a path-scoped rule |
| **Context engineering** | prose that is mostly shouted absolutes (`NEVER` / `MUST` / `DO NOT`) where judgement would do, the same directive repeated verbatim across CLAUDE.md and a skill, and directives that contradict each other across files |
| **Skill-listing budget** | cumulative `description` + `when_to_use` block exceeding Claude Code's 1%-of-context budget; low-relevance and duplicate-domain skills |
| **Skill usage** | dormant skills (no fires in 30d), never-fired skills, misfiring skills (loaded but no follow-through), orphan ledger entries |
| **Skill–tool contract** | tools declared in `allowed-tools` but never called, tools called but not declared |
| **Frontmatter schema** | `description` too short, `model` that is neither a working alias nor a full model ID (`default` fails at run time), `model` pinned to a retired or deprecated version, `model` outside `availableModels`, `allowed-tools` malformed, unknown fields |
| **Hooks** | files on disk not registered in `settings.json`, duplicate logic, suspicious timeouts, matchers that match no real tool, array or lower-case matchers and a bare `mcp__server` matcher that match nothing, and per-event timeout defaults (`UserPromptSubmit` 30s, `MessageDisplay` 10s, `SessionEnd` capped at 60s) |
| **Hook reliability** | high failure-rate hooks, hooks registered but never fired, event-type mismatches (suppressed when `disableAllHooks` is set) |
| **Hook safety** | hook script with no `#!` shebang, a script that emits a block/deny decision but exits 1 (non-blocking) instead of 2, `eval` of dynamic input, an http hook leaking the whole environment (auth header, no `allowedEnvVars`), an http hook whose URL matches no `allowedHttpHookUrls` pattern (Claude Code blocks it, so it never runs) |
| **Agents** | triggers unreachable from `CLAUDE.md`, overlapping agents, agents on disk never spawned in 30d |
| **Agent frontmatter** | subagent schema violations — bad `model`/`color`/`permissionMode`/`tools` value, missing `description`, duplicate agent `name`, `permissionMode: bypassPermissions`, plugin agents declaring silently-ignored `hooks`/`mcpServers`/`permissionMode`, agent files whose YAML does not parse |
| **Settings** | malformed JSON, duplicate JSON keys, duplicate array entries, MCP servers missing from `preApprovedTools`, over-broad Bash patterns, stale reminders, risky security keys (`defaultMode: bypassPermissions`, `enableAllProjectMcpServers: true`, `sandbox.disabled: true`, a whole-tool wildcard in `autoMode.allow`), keys set in a scope that ignores them, deprecated or removed keys (also in `~/.claude.json`), dead `claudeMdExcludes` patterns, and `worktree.sparsePaths` omitting `.claude` |
| **Permission hygiene** | dead allowlist entries (zero grants), over-broad `:*` patterns, name collisions between `commands/` and `skills/`, permission rules Claude Code never consults or skips, and a `.claudeignore` file (not read) |
| **Plugins & MCP** | `installed_plugins.json` entries with missing `installPath`, missing `plugin.json` manifest, version drift between manifest and on-disk, deprecated `sse` MCP transport (only in locations Claude Code loads; misplaced MCP config is `MCP-MISPLACED`), an MCP server declaring neither `command` nor `url`, a hardcoded credential in an MCP `env`/`headers` value, a declared `dependencies` plugin that is not installed, a plugin whose marketplace is blocked or unknown under `strictKnownMarketplaces`, an MCP config in a place Claude Code never reads (`.claude/.mcp.json`, a `servers` key, `settings.json#mcpServers`), relative MCP command paths, reserved or malformed plugin and marketplace names |
| **Plugin structure** | (when auditing a plugin root) component dir misplaced inside `.claude-plugin/`, missing or non-semver `version`, component path not relative-with-`./` (across `skills`/`commands`/`agents`/`outputStyles`/`lspServers`/`workflows`/`hooks`/`mcpServers`/`experimental.*`), a hook or monitor command interpolating `${user_config.…}` where Claude Code rejects it, dangling local `marketplace.json` `source`, unknown `plugin.json` / `marketplace.json` keys (and unknown keys in strict objects, which stop the plugin loading), manifest keys that shadow a default directory, component paths escaping the plugin root |
| **Output styles** | `outputStyle` setting naming a non-existent (and non-built-in) style, case-mismatched selections, unknown or malformed style frontmatter, `force-for-plugin` outside a plugin; built-ins are `Default`/`Proactive`/`Concise`/`Explanatory`/`Learning` (case-sensitive) |
| **Plugin evals** | (when auditing a plugin root) an eval case with no grader, a suite with no skill-invocation grader, a model-invocable plugin skill with no eval cases at all |
| **Cross-references** | dead paths in `settings.json` / `CLAUDE.md` / skill `references/`, orphaned guides and patterns, missing triggers |
| **Reference graph** | cycles in `references/*.md`, depth exceeding `MAX_REF_DEPTH`, orphan reference files (in-degree 0) |
| **Memory** | `MEMORY.md` over the loaded-slice line/byte budget |
| **Memory hygiene** | dead `- [Title](file.md)` links, orphan files in memory dir, duplicate entries, stale dates (>365d), **stale body content** — a memory citing a path/script/behaviour the current tree contradicts |
| **CLAUDE.md content** | dead `npm run <script>` (not in any `package.json` from the file up to the repo root), **self-referential count drift** ("all 36 rules" when the file holds 41), stale commands/paths/versions, generic boilerplate, missing build/test/run commands, a file-tree dump the file system already shows, session facts that belong in auto-memory — plus an always-on **per-file 0–100 score** with a criteria breakdown |
| **CLAUDE.md imports** | dead `@path` imports, `@import` chains past the 4-hop limit, a `CLAUDE.local.md` not covered by `.gitignore` |
| **AGENTS.md** | an `AGENTS.md` that Claude Code reads as project instructions gets every CLAUDE.md check; one it does not read (a lone `CLAUDE.local.md`, a `CLAUDE.md` in a parent directory, or a user setting takes its place) is reported. The project needs a `.claude/` directory to be audited |
| **Context trend** (Deep depth) | low cache-hit sessions, output bloat per session |
| **Cross-session patterns** (Deep depth) | recurring tool denials, recurring user corrections, missing skill gaps (subagents repeatedly spawned with no matching skill) |

Thresholds — line counts, description caps, budget fractions, hook timeouts — are pulled live from the official Anthropic docs and cached for a week, so the audit tracks the spec instead of hardcoding it.

## Severity badges

- 🔴 **must-fix** (Critical) — broken; blocks correct behavior (dead refs, unregistered hooks, budget overflow, dormant-and-expensive skills, broken plugin refs, dead memory links, dead `npm run` scripts)
- 🟠 **should** (Structural) — works but should be reorganized (weak descriptions, orphans, trigger mismatches, never-fired skills, failing hooks, recurring denials, stale memory content)
- 🟡 **polish** (Hygiene) — cosmetic / token efficiency (over-broad patterns, stale reminders, low cache-hit, unused declared tools)
- 🔵 **idea** (Discovery) — additive suggestions surfaced from the current session (new rules, patterns, triggers)

The chat report groups findings by **area** (Skills, Hooks, Settings & Permissions, Memory, References, Plugins, CLAUDE.md, …) under a scorecard, each rendered as a plain-language line led by a colored 🔴 / 🟠 / 🟡 badge; the canonical tag stays as a trailing machine code (e.g. ` · DEAD-REF`). When a CLAUDE.md is in scope, its block also carries an always-on per-file score (`score: 88/100 (B) — …`). See [`references/report-format.md`](plugin/references/report-format.md).

Before the report prints, every **judgment** finding (the heuristic calls — weak descriptions, orphaned guides, stale CLAUDE.md commands, …) passes an **evidence-grounding gate**: 

it survives only if it can be grounded in a quoted artifact on disk (a line, a resolved-or-missing path, a metric), and 🔴 must-fix / 🟠 should findings then carry that proof as an `Evidence:` locator. 

A finding that can't be grounded is downgraded to a non-actionable `[OBSERVATION]` or dropped — so a naive false positive (flagging a guide that _is_ referenced, or a command that _does_ exist) never reaches the report. 

Deterministic scanner findings skip the gate — the script is already the proof. See [`references/finding-verification.md`](plugin/references/finding-verification.md).

## Install

### Plugin (recommended)

In Claude Code, add the marketplace and install:

```
/plugin marketplace add ncoevoet/claude-markdown-health-check
/plugin install markdown-health-check@ncoevoet-health-check
```

`/markdown-health-check` is available right away. 

Update with `/plugin update markdown-health-check@ncoevoet-health-check`, remove with `/plugin uninstall markdown-health-check@ncoevoet-health-check`. 

CLI equivalents: `claude plugin marketplace add ncoevoet/claude-markdown-health-check` then `claude plugin install markdown-health-check@ncoevoet-health-check`. 

Upgrading from <= 0.19.0: the plugin was renamed, so `claude-markdown-health-check@ncoevoet-health-check` no longer resolves; run `/plugin uninstall claude-markdown-health-check@ncoevoet-health-check` then `/plugin install markdown-health-check@ncoevoet-health-check`, and invoke `/markdown-health-check`. The old command name is gone (no alias). `make install` users: run `make uninstall` on the old checkout first.

The plugin is self-contained — the command resolves its scripts and reference docs from `${CLAUDE_PLUGIN_ROOT}`, so `make install` is **not** needed.

### Manual (`make install`)

For hacking on the command itself, install it straight into `~/.claude/`:

```bash
git clone https://github.com/ncoevoet/claude-markdown-health-check.git
cd claude-markdown-health-check
make install
```

`make install` copies five things into `~/.claude/`:

- `commands/markdown-health-check.md` → `~/.claude/commands/`
- the reference docs → `~/.claude/markdown-health-check/references/`
- `validate-skills.sh` → `~/.claude/commands/scripts/`
- `scan-graph.sh` → `~/.claude/commands/scripts/`
- `scan-history.sh` → `~/.claude/commands/scripts/`
- `lib-common.sh` → `~/.claude/commands/scripts/` (sourced by the two scripts above)

`make uninstall` removes the command and its reference tree. The bundled scripts are left in place — they live in a shared directory and other commands may depend on them.

`make smoke-scan` refreshes both scan caches and prints their `meta` blocks — useful for verifying install before running the full audit.

> **Either install works.** As a plugin, the command resolves its scripts and references from `${CLAUDE_PLUGIN_ROOT}` (the installed plugin directory), so it is self-contained — no `make install` step is needed. With `make install` it falls back to the `~/.claude/` paths the Makefile creates. Pick the plugin for a one-step install, `make install` for local development on the command.

This command works in Claude Code only — it depends on filesystem access and bash.

## Use

Inside Claude Code:

```
/markdown-health-check
```

| Argument | Effect |
|---|---|
| _(empty)_ | Audits both `~/.claude` and any `./.claude` at Standard depth, upgrading to Deep for a large ecosystem |
| `quick` | Fast pass — validator + budget audit + frontmatter / name-collision checks + spot-check 3 highest-risk skills. Opt-in only; never selected automatically |
| `deep` | Full audit including cross-session pattern mining and per-session token trend |
| `--refresh` | Re-fetch threshold values from the Anthropic docs instead of using the week-long cache |
| `--compress-bodies` | Opt-in caveman:lite rewrite of skill / rule / reference bodies that pass the filler-density gate; requires the caveman plugin |
| `--window-days=N` | Override the 30-day window used by history-driven phases (7, 9, 15, 16, 19, 22, 23) |
| _any other text_ | Treated as a focus message — that topic becomes the #1 priority, and the session is scanned for violations of it |

Examples:

```
/markdown-health-check
/markdown-health-check quick
/markdown-health-check deep
/markdown-health-check --refresh
/markdown-health-check --compress-bodies
/markdown-health-check --window-days=7
/markdown-health-check check that every skill has a Troubleshooting section
```

The report prints in chat. Reply naming the findings to fix and the command applies them; until then it touches nothing.

## Configuration (optional)

Drop a `markdown-health-check.json` in `~/.claude/` (user defaults) and/or `./.claude/` (project overrides) to make tuning persistent. All keys are optional; a CLI argument always wins over the file. Precedence is **CLI > project > user > default**.

| Key | Default | Effect |
|---|---|---|
| `windowDays` | `30` | History window for the telemetry phases (same as `--window-days=N`) |
| `depth` | `"auto"` | Depth floor — `"auto"`, `"quick"`, `"standard"`, `"deep"` (a `quick`/`deep` arg overrides it) |
| `verifyFindings` | `true` | Run the evidence-grounding gate over judgment findings; `false` emits them unverified (debug) |
| `skipPhases` | `[]` | Phase numbers to skip (Phase 5, the deterministic spine, never skips) |
| `compressBodies` | `false` | Persistent equivalent of `--compress-bodies` |
| `severityFloor` | `"polish"` | Lowest chip to report — `"should"` hides 🟡 polish; `"must-fix"` hides 🟡 polish + 🟠 should |
| `maxFindingsPerDomain` | `0` | Per-domain finding cap (`0` = unlimited); excess is summarised, never silently dropped |
| `guidanceCacheTtlDays` | `7` | TTL before the threshold cache re-fetches the Anthropic docs |

```json
{ "windowDays": 14, "severityFloor": "should", "skipPhases": [23] }
```

Full per-key rationale: [`references/config-keys.md`](plugin/references/config-keys.md).

## How it works — phases

The phase sequence runs flat from 1 to 25, renumbered from the previous 5a / 5b / 5.5 / 7a scheme — see the [Migration note](#migration-note) below. Phases 26 (Output Styles) and 27 (Context Coherence) were added later; both run in the scan band and feed the Phase 24 report like the other scanners.

| Phase | What it does | Depth |
|---|---|---|
| 1 — Load Config + Thresholds | Reads optional `markdown-health-check.json`, then fetches skill / memory / settings / hooks limits from the Anthropic docs; caches at `~/.claude/.cache/markdown-health-check-guidance.json` | All |
| 2 — Plugin + MCP Integrity | `installed_plugins.json` vs on-disk cache: broken refs, missing manifests, version drift; deprecated `sse` MCP transport in `.mcp.json` / `~/.claude.json` | Standard + Deep |
| 3 — Select Depth | Standard by default, Deep for a large ecosystem, Quick only when you ask for it | All |
| 4 — Focus + History | Reads the focus message (if any) and mines the current session for recurring bugs, corrections, uncovered patterns | Standard + Deep |
| 5 — Run validate-skills.sh | Deterministic layer: name regex, line counts, voice, TOC, description sizes, frontmatter schema, name collisions | All |
| 6 — Skill Listing Budget | Cumulative skill-listing block vs Claude Code's runtime budget | Standard + Deep |
| 7 — Skill Usage Metrics | Per-skill 30-day invocation, dormancy, misfiring, orphan detection from `~/.claude/projects/**/*.jsonl` + `~/.claude.json#skillUsage` | Standard + Deep |
| 8 — Skill Semantic Audit | Judgment-call checks the validator can't do — trigger quality, structure, resolvability | Standard + Deep |
| 9 — Skill–Tool Contract | Declared `allowed-tools` vs actually-called tools, per skill | Standard + Deep |
| 10 — Frontmatter Strict Schema | Description min length, `model` whitelist, `allowed-tools` syntax, unknown fields (runs inside Phase 5) | All |
| 11 — Reference Graph Health | Cycles, depth violations, orphan ref files | Standard + Deep |
| 12 — CLAUDE.md Content Quality | Whether each CLAUDE.md, or the `AGENTS.md` read instead, actually helps — stale commands, generic boilerplate, thin coverage | Standard + Deep |
| 13 — Body Compression | Detects high-filler bodies; `--compress-bodies` opens the opt-in caveman:lite rewrite path | Standard + Deep |
| 14 — Hooks, Agents, Settings | Registration, duplication, timeouts, broad patterns, stale reminders, risky security keys (`bypassPermissions`, `enableAllProjectMcpServers`) | Standard + Deep |
| 15 — Permission Allowlist Hygiene | Dead entries, over-broad `:*` patterns | Standard + Deep |
| 16 — Hook Latency + Reliability | Per-hook failure-rate, never-fired hooks, event-type mismatches | Standard + Deep |
| 17 — Cross-references + Orphans | Dead paths, orphaned guides/patterns, missing triggers, memory-index overflow | Standard + Deep |
| 18 — Orphan Repurposing | For each orphan, propose repurposing into an existing skill before deletion | Standard + Deep |
| 19 — Cross-Session Pattern Mining | Recurring denials, correction clusters, missing-skill gaps | Deep |
| 20 — Auto-memory Hygiene | Dead `- [Title](file.md)` links, orphan files, duplicates, stale dates | Standard + Deep |
| 21 — Name Collisions | Same basename in `commands/` and `skills/` (runs inside Phase 5) | All |
| 22 — Agents Never-Spawned | Agents on disk never invoked in window | Standard + Deep |
| 23 — Token Trend | Per-session input/output/cache tokens — low cache-hit, output bloat | Deep |
| 24 — Report | A mandatory pre-print pass first **grounds every judgment finding** (drop / downgrade / keep-with-`Evidence:`), then renders a scorecard + findings grouped by area, each a plain-language line with a must-fix / should / polish chip and a trailing tag code; optional summary blocks per active phase | All |
| 25 — Post-Report Menu | Pick a fix scope, apply, re-validate, loop until done | All |
| 26 — Output Styles | `.claude/output-styles/*.md` vs the selected `outputStyle` (built-ins `Default`/`Proactive`/`Concise`/`Explanatory`/`Learning`, case-sensitive; a style is named by frontmatter `name:` else file name; resolved from the scanned tree, the user tree, ancestor `.claude/output-styles/`, manifest `outputStyles` and installed plugins): flags a selection with no matching style, a case mismatch, unknown fields, bad YAML (runs in the scan band, feeds the Phase 24 report) | Standard + Deep |
| 27 — Context Coherence | The assembled context judged as one document: over-constrained prose, a directive repeated verbatim in two files, and directives that contradict each other | Standard + Deep |

## Migration note

If you previously referred to phases by the old letter scheme, here is the mapping to the new flat 1..25 numbering:

| Old | New |
|---|---|
| 1 (Load Thresholds) | 1 |
| 2 (Select Depth) | 3 |
| 3 (Focus + History) | 4 |
| 4 (validate-skills.sh) | 5 |
| 5a (Listing Budget) | 6 |
| 5 (Skill Semantic) | 8 |
| 5b (CLAUDE.md Quality) | 12 |
| 5.5 (Body Compression) | 13 |
| 6 (Hooks/Agents/Settings) | 14 |
| 7 (Cross-references) | 17 |
| 7a (Orphan Repurposing) | 18 |
| 8 (Report) | 24 |
| 9 (Post-Report Menu) | 25 |

## Testing

Two layers, following Anthropic's [develop-tests](https://platform.claude.com/docs/en/test-and-evaluate/develop-tests) methodology (code-grading is the fastest, most reliable tier — so the bulk is code-graded, and LLM-grading is reserved for the judgment phases):

- **Deterministic (code-graded, CI-safe, no API key).** Synthetic `dot-claude/` fixture trees (materialized as `.claude/` at test time, so a fixture's SKILL.md never registers as a live skill in this repo) under `tests/fixtures/<case>/` each plant one defect; the suite runs `validate-skills.sh` / `scan-graph.sh` against them and asserts the exact `[TAG]` set. A `clean/` fixture asserts **zero** findings — the false-positive guard. Paired guards cover both directions, e.g. cases 73/74 (a `npm run <script>` absent from `package.json` must be flagged `CLAUDEMD-DEAD-SCRIPT`, while one that resolves must **not** be) cases 75/76 (a memory body citing a missing `.claude/…` path is flagged `MEMORY-STALE-CONTENT`, while one whose path resolves is not), and cases 88/90 (a bare file-tree dump in CLAUDE.md is flagged `CLAUDEMD-OBVIOUS`, while an architecture map whose entries carry relationships is not). A third code-graded layer covers `scan-history.sh`: `synthetic-jsonl` fixtures plant `.claude/projects/*/*.jsonl` transcripts that `tests/test_history.sh` aggregates and asserts field-by-field against `history-scan.json` (e.g. hook failure rates, token sums, ledger folding, window-cutoff exclusion).
  ```bash
  make test              # bash tests/run.sh — anonymization + eval-schema gates, then the code-graded cases (1158 scanner + 51 history assertions)
  bash tests/run.sh 02   # run one case / id-prefix (deterministic suite only)
  ```
  `tests/run.sh` also runs a **tag-registration** gate last (`tests/check-tag-registration.sh`: every tag a script can emit must be listed in the command file's tier lists, `report-format.md` and `finding-verification.md`; `tests/judgment-tags.txt` holds the reviewed exceptions) and two release gates first: an **anonymization** check (no real scanned-project names in the published `plugin/`, `evals/`, `tests/fixtures/`, `README.md` — the real blocklist is gitignored, a placeholder ships) and **eval-schema validation** (`validate-evals.sh` asserts every case matches the contract before an expensive run is wasted on a malformed one).
- **Behavioural (LLM-graded, opt-in, costs tokens).** Runs the full `/markdown-health-check` headless against a fixture to exercise the judgment phases (weak descriptions, thin CLAUDE.md, autonomy-gate compliance) and the evidence-grounding gate — including paired guards (cases 36–41: a referenced guide and a live CLAUDE.md command must _not_ be flagged, while a genuinely-orphaned guide and a missing-script command must _still_ be; case 77: CLAUDE.md self-referential count drift plus the always-on per-file score), graded by an LLM rubric and scored by majority over N runs.
  ```bash
  make evals                            # needs the authenticated `claude` CLI
  HEALTH_CHECK_EVAL_RUNS=3 make evals   # majority vote to smooth LLM noise
  ```

Cases live in `evals/*.json` (264 cases: 252 `grader.method: code` + 12 `llm-rubric`; numbered 01–295 with 31 ids unused — 43, 50, 113, 138–139, 208–209, 218–219, 222–229, 233–239, 243–249); fixtures in `tests/fixtures/`. 

Tags are the stable machine contract, so the code-graded cases are immune to report-format changes. CI (`.github/workflows/ci.yml`) runs shellcheck + `bash -n` + the anonymization gate + eval-schema validation + the deterministic suite + the history aggregation suite on every push; it does **not** run the token-spending LLM evals. Every real-world miss or false positive should become a new case.

## Requirements

- [Claude Code CLI](https://code.claude.com/docs/en/overview)
- `bash`, `awk`, `grep`, `find`, `date` (defaults on macOS/Linux)
- `jq` — required for the history-aware and graph phases (plugin integrity, skill usage, hook reliability, etc.); strongly recommended for the existing skill-listing-budget check
- Optional: `nproc` for parallel JSONL scanning (falls back to 4 workers if absent)
- For development: `jq` for `make test`; the authenticated `claude` CLI for `make evals`; `shellcheck` (CI uses it at `-S warning`)

## Layout

```
plugin/                                      # the installed tree — a plugin install copies ONLY this
├── .claude-plugin/plugin.json
├── LICENSE
├── commands/
│   ├── markdown-health-check.md      # the slash command (~440 lines, orchestrator)
│   └── scripts/
│       ├── validate-skills.sh               # deterministic compliance validator (Phase 5)
│       ├── scan-graph.sh                    # static graph scanner (Phases 2, 11, 20, 26)
│       ├── scan-history.sh                  # session-log miner (Phases 7, 9, 15, 16, 19, 22, 23)
│       ├── lib-common.sh                    # sourced helpers shared by validate-skills.sh + scan-graph.sh (not run directly)
│       ├── validate-evals.sh                # eval-case schema/contract gate (CI)
│       ├── run-evals-headless.sh            # opt-in LLM-graded eval runner
│       └── run-evals.sh                     # manual eval runner
└── references/                              # kept OUT of commands/ — Claude Code walks commands/
    │                                          recursively and would register each .md as a command
    ├── config-keys.md                       # Phase 1 config schema (markdown-health-check.json)
    ├── skill-listing-budget.md              # Phase 6 audit logic
    ├── skill-usage-metrics.md               # Phase 7
    ├── skill-tool-contract.md               # Phase 9
    ├── frontmatter-schema.md                # Phase 10
    ├── agent-frontmatter.md                 # Phase 14 — subagent schema
    ├── hook-safety.md                       # Phase 14 — hook script safety
    ├── reference-graph.md                   # Phase 11
    ├── claude-md-quality.md                 # Phase 12 rubric
    ├── body-compression.md                  # Phase 13 logic
    ├── permission-hygiene.md                # Phase 15
    ├── hook-reliability.md                  # Phase 16
    ├── cross-session-patterns.md            # Phase 19 + 22
    ├── memory-hygiene.md                    # Phase 20
    ├── plugin-integrity.md                  # Phase 2
    ├── token-trend.md                       # Phase 23
    ├── output-styles.md                     # Phase 26
    ├── context-coherence.md                 # Phase 27
    ├── finding-verification.md              # Pre-print evidence-grounding gate (judgment findings)
    ├── report-format.md                     # Phase 24 report rendering — domain map + scorecard
    ├── post-report-menu.md                  # Phase 25 menu
    └── command-phase-details.md             # Phases 1, 3-23, 26, 27 detail moved out of the command file

evals/                                       # data-driven eval cases (dev-only, never installed)
├── 01-clean-zero-findings.json … 295-agentsmd-empty-claudemd.json  (264 cases: 252 code + 12 LLM; 31 ids unused)
└── README.md                                # eval schema + how to run

tests/                                       # deterministic test suite (dev-only, CI)
├── run.sh                                   # entrypoint → anonymization + eval-schema + scanners + history
├── check-anonymization.sh                   # release gate: no real names in published artifacts
├── anonymization-blocklist.example.txt      # placeholder blocklist (real one is gitignored)
├── lib.sh                                   # assert helpers + tag extractors
├── test_scripts.sh                          # data-driven tag runner over evals/*.json
├── test_history.sh                          # scan-history.sh aggregation runner (synthetic-jsonl cases)
└── fixtures/<case>/dot-claude/…             # synthetic trees, one planted defect each (named
                                              # dot-claude/ on disk, materialized as .claude/ at
                                              # test time, so a fixture SKILL.md never registers
                                              # as a live skill in this repo)

.claude-plugin/marketplace.json              # marketplace entry; source points at ./plugin
.github/workflows/ci.yml                     # shellcheck + bash -n + tests/run.sh (anon + eval-schema + scanners + history)
```

All plain Markdown and shell — read, fork, extend.

## Acknowledgements

[asgeirtj/claude-health-check](https://github.com/asgeirtj/claude-health-check), a fork of this
project by Ásgeir Thor Johnson, found four defects that are fixed here:

- skills with `disable-model-invocation: true` were charged against the skill-listing
  budget even though Claude Code keeps their description out of context entirely
  (backported as-is, so the commit carries their authorship)
- `RESERVED-NAME` matched `anthropic` and `claude` as substrings of a skill name, which
  the docs do not reserve — it now matches the one name they do, the `synced` folder; the portability concern
  (the API / claude.ai upload rejects these words) has its own Hygiene tag,
  `RESERVED-WORD-PORTABILITY`
- the 40-char `description` floor was reported as a schema violation; the docs set no
  minimum, so it is now a Hygiene advisory
- the plugin shipped its whole repository to every user cache, and `references/` nested
  under `commands/` registered 21 reference files as slash commands

Their fork also drops depth modes outright; here only the silent auto-Quick downgrade
was removed.

## License

MIT — see [LICENSE](LICENSE).
