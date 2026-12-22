# Report format — domain-grouped + scorecard

How Phase 24 renders findings for humans. **Tags are the stable machine key**
(scripts emit them, the eval harness asserts on them); this layer is only the
human projection. Every finding still carries its tag — as a trailing code, not
the lead.

## Contents
- Severity badges
- Domain grouping + tag→domain map
- Scorecard
- Per-finding rendering
- Finding numbering
- Worked example

## Severity badges

The four severity tiers map to a colored badge — a dot + the tier word — that leads each
finding line (replacing the old bracketed text chip):

| Tier (internal) | Badge | Meaning |
|-----------------|-------|---------|
| Critical | 🔴 must-fix | broken; blocks correct behaviour |
| Structural | 🟠 should | works but should be reorganised |
| Hygiene | 🟡 polish | cosmetic / token efficiency |
| Discovery | 🔵 idea | additive suggestion from this session |

The colored dot is the badge; the word after it is the selector name the Phase 25 menu and the
`severityFloor` config use ("fix all must-fix", `severityFloor: "should"`).

## Domain grouping

Findings are grouped by the AREA they concern, in this fixed order (omit any
domain with zero findings):

`Skills` · `Hooks` · `Agents` · `Settings & Permissions` · `Memory` ·
`References` · `Plugins` · `Output Styles` · `CLAUDE.md` · `Rules` · `Context` · `Cross-session`

Discovery findings (`🔵 idea`) go in a trailing **Suggestions** section, not a domain.

### Tag → domain map

- **Skills** — `MISSING-DESC` `WEAK-DESC` `UNDER-TRIGGER` `OVER-TRIGGER` `NEEDS-REFERENCES` `BURIED-CRITICAL` `BAD-NAME` `NAME-MISMATCH` `BAD-FRONTMATTER-SCHEMA` `DESC-TOO-SHORT` `MODEL-NOT-AVAILABLE` `MODEL-RETIRED` `UNKNOWN-FRONTMATTER-FIELD` `THIRD-PERSON` `DESCRIPTION-TOO-LONG` `SKILL-BUDGET-OVERFLOW` `SKILL-LOW-RELEVANCE` `SKILL-DUPLICATE-DOMAIN` `SKILL-NEVER-FIRED` `SKILL-DORMANT` `SKILL-MISFIRING` `SKILL-ORPHAN` `SKILL-TOOL-UNUSED` `SKILL-TOOL-UNDECLARED` `NAME-COLLISION` `EMBEDDED-SECRET` `UNFLAGGED-DESTRUCTIVE` `BODY-FILLER-HIGH` `BODY-COMPRESSED` `BODY-COMPRESSION-REJECTED` `RESERVED-NAME` `OVER-500-LINES` `NO-PROGRESSIVE-DISCLOSURE` `DESCRIPTION-TOO-LONG` `DESCRIPTION-TRUNCATED` `NO-UNIQUE-ANCHOR` `ANCHOR-COLLISION` `ANCHOR-NOT-STATED` `SKILL-LOW-OBSERVED-RECALL` `DESC-XML-TAG` `WINDOWS-PATH` `TIME-SENSITIVE` `VAGUE-NAME` `RESERVED-WORD-PORTABILITY` + a `DEAD-REF` whose path is a skill's own `references/` `SKILL-COMPACTION-TRUNCATED`
- **Hooks** — `UNREGISTERED-HOOK` `SUSPICIOUS-TIMEOUT` `DUPLICATE-LOGIC` `MISSING-ENFORCEMENT` `DEAD-MATCHER` `HOOK-FAILING` `HOOK-NEVER-FIRED` `HOOK-EVENT-MISMATCH` `HOOK-EXIT-NONBLOCKING` `HOOK-UNSAFE-SHELL` `HOOK-ENV-LEAK` `HOOK-NO-SHEBANG` `HOOK-HTTP-BLOCKED` `HOOK-MATCHER-ARRAY` `HOOK-MATCHER-CASE` `HOOK-MATCHER-BARE-MCP`
- **Agents** — `MISSING-AGENT-TRIGGER` `OVERLAPPING-AGENT` `AGENT-NEVER-SPAWNED` `AGENT-BAD-SCHEMA` `AGENT-BYPASS-PERMS` `AGENT-DUP-NAME` `AGENT-PLUGIN-FORBIDDEN-FIELD` `AGENT-YAML-UNPARSED`
- **Settings & Permissions** — `INVALID-JSON` `DUPLICATE-KEY` `DUPLICATE-ENTRY` `MISSING-PRE-APPROVED` `BROAD-PATTERN` `STALE-REMINDER` `PERM-DEAD-ENTRY` `PERM-OVERBROAD` `SETTINGS-BYPASS-MODE` `SETTINGS-MCP-AUTOAPPROVE` `SETTINGS-SANDBOX-OFF` `SETTINGS-AUTOMODE-BROAD` `SETTINGS-SCOPE-IGNORED` `SETTINGS-DEPRECATED-KEY` `PERM-INERT-RULE` `CLAUDEIGNORE-NO-EFFECT` `WORKTREE-SPARSE-NO-CLAUDE`
- **Memory** — `MEMORY-OVERFLOW` `MEMORY-DEAD-LINK` `MEMORY-ORPHAN-FILE` `MEMORY-DUP-ENTRY` `MEMORY-STALE-DATE` `MEMORY-STALE-CONTENT`
- **References** — `REF-CIRCULAR` `REF-TOO-DEEP` `REF-ORPHAN` `CHAINED-REF` `MISSING-TOC` `ORPHAN-GUIDE` `ORPHAN-PATTERN` `REPURPOSE` `MISSING-TRIGGER` + a `DEAD-REF` to a guide/settings path
- **Plugins** — `PLUGIN-BROKEN-REF` `PLUGIN-MISSING-MANIFEST` `PLUGIN-VERSION-DRIFT` `MCP-DEPRECATED-TRANSPORT` `MCP-BAD-DEF` `MCP-PLAINTEXT-SECRET` `PLUGIN-MISPLACED-DIR` `PLUGIN-BAD-VERSION` `PLUGIN-ABS-PATH` `MARKETPLACE-DEAD-SOURCE` `PLUGIN-USERCONFIG-IN-SHELL` `PLUGIN-MISSING-DEPENDENCY` `MARKETPLACE-BLOCKED` `PLUGIN-DISABLED` `MCP-MISPLACED` `MCP-RELATIVE-PATH` `PLUGIN-RESERVED-NAME` `PLUGIN-NAME-LOOKALIKE` `PLUGIN-NAME-FORMAT` `PLUGIN-NAME-NOT-KEBAB` `MARKETPLACE-NAME-FORMAT` `MARKETPLACE-NAME-RESERVED` `PLUGIN-UNKNOWN-KEY` `PLUGIN-STRICT-OBJECT-UNKNOWN-KEY` `PLUGIN-DEFAULT-DIR-SHADOWED` `PLUGIN-PATH-ESCAPE` `MARKETPLACE-UNKNOWN-KEY` `EVAL-CASE-NO-GRADER` `EVAL-NO-SKILL-GRADER`
- **Output Styles** — `OUTPUTSTYLE-MISSING` `OUTPUTSTYLE-CASE` `OUTPUTSTYLE-UNKNOWN-FIELD` `OUTPUTSTYLE-BAD-YAML` `OUTPUTSTYLE-FORCE-OUTSIDE-PLUGIN`
- **CLAUDE.md** — `CLAUDEMD-STALE` `CLAUDEMD-GENERIC` `CLAUDEMD-THIN` `CLAUDEMD-DEAD-IMPORT` `CLAUDEMD-DEAD-SCRIPT` `IMPORT-TOO-DEEP` `LOCAL-MD-TRACKED` `CLAUDEMD-OBVIOUS` `CLAUDEMD-MEMORY-DRIFT` `CLAUDEMD-EXCLUDE-DEAD` `AGENTSMD-NOT-READ`
- **Rules** — `BAD-RULE-FRONTMATTER` `RULE-OVERSIZED`
- **Context** — `LOW-CACHE-HIT` `CONTEXT-BLOAT` `OVER-CONSTRAINED` `INSTRUCTION-DUPLICATED` `RULE-CONFLICT`
- **Cross-session** — `RECURRING-DENIAL` `RECURRING-CORRECTION` `MISSING-SKILL-GAP`
- **Suggestions** (Discovery) — `NEW-RULE` `NEW-PATTERN` `NEW-TRIGGER` `NEW-REFERENCE` `SKILL-UPDATE` `SKILL-NETWORK-SURFACE` `SKILL-HIDDEN-BEHAVIOR` `SKILL-MCP-REFERENCE` `RULE-PATH-LOST-ON-COMPACT` `PLUGIN-NO-EVALS`

Audit-meta tags `STALE-THRESHOLD` and `GUIDANCE-FETCH-FAILED` print once at the top under `> audit note:` (they describe the audit run, not the user's tree).

## Scorecard

First line, per scope: an overall letter grade + per-domain issue counts (only
domains with ≥1 finding). Grade from the must-fix (M) and should (S) counts:

| Grade | Condition |
|-------|-----------|
| A | M = 0 and S ≤ 2 |
| B | M = 0 and S > 2 |
| C | 1 ≤ M ≤ 4 |
| D | M ≥ 5 |

```
.claude health (user) — grade B
issues: Skills 3 · Hooks 1 · Settings 1 · Memory 0 · Plugins 0
```

## Per-file CLAUDE.md score (always-on)

Whenever a CLAUDE.md is in scope, render a one-line per-file scorecard directly under the
`## CLAUDE.md` domain header (before its findings) — the 0–100 score + grade from
`claude-md-quality.md`, with the per-criterion breakdown. It is a summary of that file's surviving
findings, not a finding itself. With two scopes, print one per CLAUDE.md, attributed by scope.

```
## CLAUDE.md
score: 72/100 (B) — Commands 9/15 · Architecture 15/15 · Patterns 20/30 · Conciseness 15/15 · Currency 3/15 · Actionability 10/10
 7. 🔴 must-fix CLAUDE.md tells users to run `npm run zod:install`, which no package.json defines
               Evidence: `npm run zod:install` ∉ package.json scripts — CLAUDE.md   · CLAUDEMD-DEAD-SCRIPT
```

A CLAUDE.md with zero findings still prints its scorecard (`score: 96/100 (A) — …`) so the user sees
the file was assessed and is healthy. An `AGENTS.md` that Claude Code reads as
project instructions (`claude-md-quality.md` § "AGENTS.md") gets the same scorecard under the same
header, labelled `AGENTS.md`. Omit only when the scope has neither.

## Per-finding rendering

Two lines per finding: a plain-language sentence (chip first), then the locator
indented, with the tag trailing after ` · `:

```
 🔴 must-fix <plain sentence describing the problem in human terms>
            <path/locator>                                    · TAG
```

- Lead with what's wrong in plain words; the reader should understand without
  knowing the tag vocabulary.
- Within a domain, order findings `🔴 must-fix` → `🟠 should` → `🟡 polish`.
- Keep the tag — it is the stable machine code (and what the eval harness checks).

For `🔴 must-fix` and `🟠 should` findings, the indented second line is an
**`Evidence:`** locator — the concrete artifact the Pre-print grounding gate
verified the finding against (`finding-verification.md`), then the path + trailing
tag. A kept top-tier finding shows what proved it; the locator is the evidence, not
a restatement of the problem. `🟡 polish` findings keep the plain one-line locator —
they are cosmetic and do not warrant the extra grounding.

```
 🔴 must-fix <plain sentence describing the problem in human terms>
            Evidence: <quoted token | resolved/missing path | metric> — <path>  · TAG
```

Evidence locator forms (pick the one the tag was grounded on):
- quoted token — `"write clean code"` (boilerplate), `Bash(cat:*)` (broad pattern)
- resolved/missing path — `→ references/api.md (missing)`, `← 0 inbound refs`
- metric — `0 invocations / 30d · 4.2k chars/session`, `284/304 runs failed (93%)`

Deterministic fast-path findings still show an Evidence locator, but it cites the
script signal (the missing path the validator resolved, the metric from a scan
cache) — no re-verification, just surfacing the proof the tool already produced.

## Config-driven filtering

Two optional config keys (`config-keys.md`) shape what the report shows — apply them
AFTER numbering is computed so hidden items don't leave gaps:

- `severityFloor` (default `"polish"`) — drop chips below the floor. `"should"` hides
  `🟡 polish`; `"must-fix"` hides `🟡 polish` and `🟠 should`. Discovery `🔵 idea` items
  are never filtered.
- `maxFindingsPerDomain` (default `0` = unlimited) — within a domain, show the N
  highest-severity findings and collapse the rest into a trailing
  `… + K more 🟡 polish in <Domain> (raise maxFindingsPerDomain to see all)` line, so
  truncation is never silent.

Both default to showing everything; a scope with nothing left after filtering prints
its normal clean-tree line.

## Finding numbering

Number findings **1..N globally**, in reading order (domains in the fixed order
above; within a domain, by chip severity). The Phase 25 menu references these
numbers ("fix finding 4") and chips ("fix all must-fix"), so numbering must be
continuous across the whole report, not per-domain.

## Worked example

```
## .claude health (user) — grade B
issues: Skills 3 · Hooks 1 · Settings & Permissions 1

## Skills
 1. 🔴 must-fix atlassian links to a missing file (skills/atlassian/references/api.md)
               Evidence: → skills/atlassian/references/api.md (missing) — skills/atlassian/SKILL.md   · DEAD-REF
 2. 🟠 should   atlassian body is 412 lines with no references/ split
               Evidence: 412 lines · no references/ dir — skills/atlassian/SKILL.md   · NEEDS-REFERENCES
 3. 🟠 should   atlassian is unused in the last 30 days but loads 4.2k chars each session
               Evidence: 0 invocations / 30d · 4.2k chars/session — skills/atlassian   · SKILL-DORMANT

## Hooks
 4. 🔴 must-fix the Edit hook fails on almost every run (284/304, 93%)
               Evidence: 284/304 runs failed (93%) — PreToolUse:Edit   · HOOK-FAILING

## Settings & Permissions
 5. 🟡 polish   Bash(cat:*) lets any file be read — scope it to ~/.claude
               settings.json                                   · BROAD-PATTERN
```

When two scopes are present, print one scorecard + grouped block per scope,
prefixed `(user)` / `(project)`.
