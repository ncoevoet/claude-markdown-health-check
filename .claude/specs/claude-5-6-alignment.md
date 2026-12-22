# Align the auditor with the Claude 5.6 models and the current docs

## Context

Opus 5.6 and Sonnet 5.6 shipped on 2026-12-21. The request is to keep this plugin current with Anthropic's new models, using the news, docs and help pages as sources.

The scanners hard-code model names, context sizes and settings lists. Some of those are now wrong, so the auditor reports valid configurations as Critical and misses broken ones. After this change, its model rules and hard-coded lists match the docs as fetched on 2026-12-22.

Baseline before any edit: 941 deterministic, 48 history and 5 docs-snippet checks pass; shellcheck is clean.

### What is wrong today

| # | Problem | Evidence |
|---|---|---|
| 1 | `model: best`, `default`, Bedrock-style IDs and `claude-mythos-*` are reported as errors | Reproduced |
| 2 | The typo `model: opuss` passes, because the pattern has no end anchor | Reproduced |
| 3 | A skill pinned to `claude-sonnet-4-5` (retired 2026-11-30) gets no finding | Reproduced |
| 4 | `availableModels` is ignored unless `enforceAvailableModels` is on. Even then, `claude-opus-5-6` passes a list that only allows `claude-opus-4-8` | Reproduced |
| 5 | The skill-listing budget assumes a 200K context, giving 8,000 characters. Current models have 1M, which gives 40,000. The result can be a false Critical `SKILL-BUDGET-OVERFLOW` | Reproduced |
| 6 | The script reads `maxSkillDescriptionChars`; the real key is `skillListingMaxDescChars` | Old name: 0 matches in the installed CLI and the fetched docs |
| 7 | Agent `permissionMode: manual` is reported as an error, but it is a documented alias of `default` | Reproduced |
| 8 | `engines` and `network` in `plugin.json` are missing from the known-key lists | List compared with docs |
| 9 | The `Interrupt` hook has a 30s default timeout; the script assumes 600s | Code compared with docs |
| 10 | Settings scopes: 10 managed-only and 7 user-or-managed keys are missing, and `forceLoginGatewayUrl` is in the wrong list | List compared with docs |
| 11 | `subagentStatusLine` (removed) and `advisorModel` (deprecated, off from January 2027) are not reported | Changelog and settings reference |

The launch announcement and the help-center articles I read (custom skills, using skills, model configuration) led to no additional rule. Skill limits there are unchanged: 64-character names, 1,024-character descriptions.

## Approach

Main files: `plugin/commands/scripts/validate-skills.sh` (most changes) and `plugin/commands/scripts/scan-graph.sh` (item 8 only).

0. **Prepare.** Update `main`, create branch `feat/claude-5-6-alignment`, and copy this plan to `.claude/specs/claude-5-6-alignment.md` without the personal figures.
   → verify: `git status` shows only the spec and the existing `.claude/.scratch/`.

1. **Model values (1, 2).** Replace `MODEL_WHITELIST_RE` with one fully anchored check shared by the skill and agent call sites.
   - Skills accept `default`, `best`, `opus`, `sonnet`, `haiku`, `fable`, `opusplan`, `inherit`, and any `claude-…` ID. An ID may carry a provider prefix, a date or version suffix, or `[1m]`. Bedrock ARNs are accepted too.
   - Agents accept the four family aliases, `inherit` and full IDs, as documented. The docs don't list `best`, `default` or `opusplan` for agents. I will check the installed CLI first and accept them if it does.
   → verify: new evals for the valid forms and for the typo; the existing `gpt-4` case still fails.

2. **New tag `MODEL-RETIRED` (3), Structural, warning.** One table in `validate-skills.sh` holds ID, state, date and replacement.
   - It covers `model:` in skills, commands and agents, and `model` in settings files.
   - The message says either "retired on <date>" or "deprecated, retires <date>". No comparison with today's date, so tests stay stable.
   - Provider-prefixed IDs are skipped, because Bedrock and Google set their own dates.
   → verify: evals for a retired skill model, a deprecated agent model and a settings model; no finding for `claude-opus-4-6` or a Bedrock ID.

3. **`availableModels` (4).** Rework `model_in_available()` to follow the docs.
   - The check no longer depends on `enforceAvailableModels`.
   - User, project and local lists are combined.
   - An entry can be a family, a version prefix or a full ID. A specific entry turns off its family's wildcard.
   - `[1m]` is ignored. `inherit` and `default` are never flagged.
   → verify: evals 81 and 82 still pass; new evals for no-enforce, version pin and merged lists.

4. **Listing budget (5, 6).** The default context becomes 1,000,000 tokens.
   - It drops to 200,000 when `CLAUDE_CODE_DISABLE_1M_CONTEXT=1`, or when the settings `model` is a 200K one: Haiku 4.5, Opus 4.5, or Opus/Sonnet 4.6 without `[1m]`.
   - `CLAUDE_CONTEXT_TOKENS` still overrides both.
   - Read `skillListingMaxDescChars` and drop the old name.
   → verify: new `tests/test_scripts.sh` cases for 40,000, for 8,000 in each fallback, and for the description cap.

5. **Smaller lists (7–11).** Add `manual`; add `engines` and `network` to `PJ_KEYS` and `ENTRY_KEYS`; add `Interrupt` to the 30s events; correct the two settings-scope arrays and their counts; add the two deprecated keys.
   → verify: one eval per item, each failing on the old script and passing on the new one; rerun the list comparison and expect no unexplained difference.

6. **Docs and version.**
   - Register `MODEL-RETIRED` in the command's Tag Set, `report-format.md` and `finding-verification.md`.
   - Update `frontmatter-schema.md` (including how to refresh the model table), `agent-frontmatter.md` (`autoCompactWindow`, `experimental`), `skill-listing-budget.md`, `hook-reliability.md` (new events and matcher values), `permission-hygiene.md`, `command-phase-details.md` and `README.md`.
   - Bump 0.20.0 to 0.21.0 in `plugin.json`, `marketplace.json` and the README badge.
   → verify: tag-registration and docs-snippet gates pass.

7. **Independent review.** One `workflow-kit:refuter` (opus) reviews the full diff; I fix real findings.
   → verify: static gates rerun after the fixes.

## Not changing

- Existing evals and assertions, unless one encodes a rule shown wrong above. Any such change will be listed with its reason.
- The LLM eval judge: it uses the `haiku` alias, which follows new releases.
- No commit or push until you ask.

## Left out, for a later decision

Investigated on 2026-12-22 with CLI 2.1.355; neither is implemented.

- **Prompts that ask for written-out reasoning.** Real: a prompt asking for a `<thinking>` section before the answer was refused 3 times out of 3 on Opus 5.6 (`reasoning_extraction`), while a JSON `reasoning` field passed 3 out of 3. A wording pattern is a poor detector: in 4,066 skill, command and agent files it hit almost only API documentation, code and ordinary prose. Recommended: a judged item in Phase 8, no scanner tag. Claude Code's own `/doctor prompt-audit` already covers this pattern.
- **Frontmatter over 64 KB.** Real: skills, commands and agents load at 65,536 bytes and are dropped at 65,537. The largest of 1,984 real frontmatters is 3,652 bytes. Recommended: skip.

## Verification

1. Each new eval is run against the old script (must fail) and the new one (must pass), with `bash tests/run.sh <prefix>`; independent cases run in parallel.
2. Full `bash tests/run.sh` at the end: 0 failures, with counts compared to 941 / 48 / 5.
3. `shellcheck -S warning plugin/commands/scripts/*.sh tests/*.sh` and `bash -n` on each script.
4. False-positive check: old and new scripts on `~/.claude` and the locally installed plugins. Every finding that appears or disappears must trace to an item above. No scanned project names go into the repo.
5. `claude plugin validate` on `plugin/`.

## Review outcome

One independent review of the full diff: no critical finding, 4 important, 7 minor. All were fixed, the last one (Google Cloud IDs) in the follow-up below. Changes to the plan that came out of it:

- The listing budget also follows `ANTHROPIC_MODEL`, `ANTHROPIC_DEFAULT_MODEL` and `ANTHROPIC_DEFAULT_<FAMILY>_MODEL`, and the project run decides the session budget.
- With `CLAUDE_CODE_USE_FOUNDRY` set, any model value passes, because it is a deployment name.
- `availableModels: []` blocks every named model; an `@`-dated ID needs its own entry; `opusplan` passes when Sonnet is permitted.
- The test harness runs every case with an isolated HOME.

## Follow-up: gaps closed after the review

- **Alias values.** Running each value on CLI 2.1.355 replaced the two alias lists with one: `best` and `opusplan` work in subagents, letter case is ignored, and `default` fails with a 404 in skills, commands and subagents. This overrides steps 1 and 3 on `default`.
- **Google Cloud.** `@`-dated IDs are checked against Google's own shutdown dates. Opus 4.1, Opus 4 and Sonnet 4 are reported as deprecated without a date. Bedrock IDs are still skipped. This overrides step 2 on provider-prefixed IDs.
- **Second review, of this follow-up.** No critical finding, 3 important, 6 minor, all fixed: letter case in `availableModels`, in on/off environment values and in the budget's model; the three undated Google models; `null` values; weak evals; stale docs.

## Follow-up: AGENTS.md support

- **Reading rule.** Taken from the docs and checked with 20 short runs of CLI 2.1.355. `AGENTS.md` and `.claude/AGENTS.md` are audited like a CLAUDE.md when Claude Code reads them. Undocumented and observed: a blank `CLAUDE.md`, or one that `claudeMdExcludes` matches, does not count.
- **New tag `AGENTSMD-NOT-READ`**, Structural, warning. Reported only when the project has no CLAUDE.md of its own. A repository that carries both files is the documented default and stays silent.
- **Not covered.** `AGENTS.md` in subdirectories and parent directories, managed settings, and `--settings` files.
- **Review.** One critical finding, 4 important, 6 minor. Fixed test-first: a gitignored `CLAUDE.local.md` ended the scan (already in 0.20.0), slow import search, an imported `AGENTS.md` left unchecked, `claudeMdExcludes` ignored, `managed-only`, wrong import path in the advice. Documented only: a project without `.claude/` is not audited. Not changed: path comparison needs `readlink -f`. Found on the way: import cycles across two directories never ended (already in 0.20.0). A second pass over these fixes found one more important point (a `CLAUDE.local.md` symlinked to `AGENTS.md` was checked twice) and 3 minor ones, all fixed or documented.
