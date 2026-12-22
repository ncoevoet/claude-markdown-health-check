# Frontmatter Strict Schema — Phase 10

Validates the YAML frontmatter of every SKILL.md and command `.md` against a documented field set. Runs at every depth — cheap deterministic check inside `validate-skills.sh`.

Subagent files (`.claude/agents/*.md`) use a **distinct schema** (`tools`/`disallowedTools` instead of `allowed-tools`, plus `permissionMode`, `color`, `maxTurns`, …) and are validated by a separate pass — see [`agent-frontmatter.md`](agent-frontmatter.md). The agent pass emits its own tags (`AGENT-BAD-SCHEMA`, `AGENT-BYPASS-PERMS`, `AGENT-DUP-NAME`, `AGENT-PLUGIN-FORBIDDEN-FIELD`).

## Source

This phase is fully deterministic. `validate-skills.sh` emits the findings directly during its Skills + Commands passes. No separate script call. No JSON cache file.

## Tags

| Tag | Condition | Tier |
|---|---|---|
| `BAD-FRONTMATTER-SCHEMA` | `model` value is not an alias (`best`, `opus`, `sonnet`, `haiku`, `fable`, `opusplan`, any letter case), `inherit`, a full `claude-…` ID or a Bedrock ARN. `default` is reported, see "Model values". An ID may carry a provider prefix (`us.anthropic.`, `anthropic/`), an `@date` or `-v1:0` suffix; `[1m]` is accepted on aliases and IDs. With `CLAUDE_CODE_USE_FOUNDRY` set in the environment or a settings `env` block any value passes, because it is a deployment name. OR `allowed-tools` has unparseable residue after stripping `Name` / `Name(args)` tokens | Critical |
| `MODEL-RETIRED` | `model` in a skill, command, agent or settings file is an Anthropic API model ID that is retired or has been deprecated, or an `@`-dated Google Cloud ID that is shut down or deprecated there. Bedrock IDs are skipped (Bedrock sets its own dates). See "Model lifecycle table" | Structural |
| `MODEL-NOT-AVAILABLE` | `model` is not permitted by `availableModels`, combined from the user, project and local settings files. `enforceAvailableModels` is not required. An entry is a family, a version prefix (`claude-opus-5` also permits `claude-opus-5-6`) or a full ID; an entry naming a version turns off its family's wildcard. A provider-form or `@`-dated ID needs its own entry, and an empty list blocks every named model. `inherit` never fires. A managed list, which replaces these files, is not visible to the script | Structural |
| `DESC-TOO-SHORT` | SKILL.md `description` under 40 chars — advisory only; the docs mark `description` "Recommended" and set no floor, so this is a trigger-reliability nudge, not a schema violation. Command files are exempt (user types `/name`) | Hygiene |
| `DESC-XML-TAG` | SKILL.md `description` contains an XML-style tag (`<b>`, `</x>`, `<br />`, `<example name="a">`, `<iid>`) or a generic type with a comma list (`Map<K,V>`); the docs forbid it because the description is injected into the system prompt. Bare tags only: `x<y and y>z` does not match. Command files are exempt | Critical |
| `WINDOWS-PATH` | backslash file path with an extension (`scripts\helper.py`) in a SKILL.md or skill reference, outside fenced code (``` and ~~~) | Structural |
| `TIME-SENSITIVE` | `before`/`after`/`until`/`as of`/`since` + month + year (`before August 2025`, `until 5 Mar 2026`) in a SKILL.md or skill reference, outside fenced code, `<details>` and Old patterns / legacy / deprecated sections | Hygiene |
| `VAGUE-NAME` | skill name is a bare generic word (`helper`, `utils`, `tools`, `document`, `data`, `files`), or a skill reference file is `doc<N>.md` / `file<N>.md` | Hygiene |
| `RESERVED-WORD-PORTABILITY` | skill name contains `anthropic` or `claude` (case-insensitive substring, so `claudette` also fires) | Hygiene |
| `UNKNOWN-FRONTMATTER-FIELD` | top-level key in frontmatter not in `{name, description, when_to_use, allowed-tools, disallowed-tools, argument-hint, arguments, model, color, user-invocable, disable-model-invocation, effort, context, agent, hooks, paths, shell, hide-from-slash-command-tool, background, metadata, license, compatibility}` — the last four are Agent Skills spec / `context: fork` fields Claude Code accepts | Hygiene |

Existing tags `MISSING-DESC`, `DESCRIPTION-TOO-LONG`, `BAD-NAME`, `NAME-MISMATCH` continue to fire from `validate-skills.sh` per their original rules.

`RESERVED-NAME` fires on the one name the docs reserve: a skill **directory** called `synced`, in any capitalization, in the enterprise, personal or project skills location. It is the folder that is reserved, not the frontmatter `name`. `RESERVED-NAME` is unchanged, and Claude Code itself accepts `claude-api`, but the Agent Skills API / claude.ai upload rejects names containing `anthropic` or `claude`, so a name containing `anthropic`/`claude` (case-insensitive substring) emits the Hygiene hint `RESERVED-WORD-PORTABILITY` (never an error).

## Model values

Skills, commands and subagents share one set of accepted values, `MODEL_VALUE_RE`. It follows what CLI 2.1.355 did when each value was run, because the docs are not enough on their own:

- `best` and `opusplan` are not in the subagent docs, but a subagent with `best` ran on Opus 5.6 and one with `opusplan` on Sonnet 5.6.
- `default` is a `/model` value, and the skill docs accept those. In frontmatter the CLI sent the word `default` to the API as a model ID and got a 404, for `/skill-name`, `/command-name` and subagents. To keep the session's model, use `inherit` or drop the field. Re-test on newer CLI versions before relying on this.
- `Sonnet`, `OpusPlan`, `INHERIT` and `Claude-Sonnet-5-6` all resolved, so letter case is ignored. `availableModels` entries match in any letter case too.
- `null`, `~`, an empty string and a comment alone mean the field is unset.

## Model lifecycle table

`MODEL_LIFECYCLE` (Anthropic API) and `MODEL_LIFECYCLE_GOOGLE` (`@`-dated Google Cloud IDs) in `validate-skills.sh` hold the model IDs, dates and replacements; evals 271 and 285 repeat a few of them and need the same update. The message states the documented date and never compares it with today's date.

Refresh when Anthropic releases or deprecates a model: read the status table and the deprecation history at <https://platform.claude.com/docs/en/about-claude/model-deprecations>, then add one row per ID whose state is Deprecated or Retired (ID without its date, state with the date, replacement). Do the same for `MODEL_LIFECYCLE_GOOGLE` from "Partner model deprecations" in the Google Cloud docs and the Google-managed model table at <https://platform.claude.com/docs/en/build-with-claude/claude-models-on-google-cloud/google-managed>. Claude Opus 4.1, Opus 4 and Sonnet 4 are deprecated without a published date. Claude 3 Sonnet is in neither list, so `claude-3-sonnet@20240229` is not reported. In the same pass check `MODEL_VALUE_RE` against the alias table and `MODEL_200K_RE` against "Extended context" at <https://code.claude.com/docs/en/model-config>.

## Report block

None — findings flow directly into the flat tier list.

## Remediation order

1. `BAD-FRONTMATTER-SCHEMA` (`model` invalid) → drop the field (inherits) or set to one of the allowed values. `MODEL-RETIRED` → use the replacement named in the message, or a family alias, which follows new releases. `MODEL-NOT-AVAILABLE` → pick a permitted model or extend `availableModels`.
2. `BAD-FRONTMATTER-SCHEMA` (`allowed-tools` malformed) → fix to space-separated `Name` or `Name(args)` tokens; nested parens are not allowed.
3. `UNKNOWN-FRONTMATTER-FIELD` → either remove the field or add it to the known set (the field may be a real Claude Code addition not yet listed).
4. `DESC-TOO-SHORT` → optional. If the skill is meant to be model-picked, rewrite to ≥40 chars with `[What] + [When to use] + [Key capabilities]`; a deliberately terse description is not a defect.
5. `DESC-XML-TAG` → remove or replace the tag in the description (write the placeholder as plain words).
6. `WINDOWS-PATH` → use forward slashes (`scripts/helper.py`).
7. `TIME-SENSITIVE` → move the legacy behaviour under an "Old patterns" section, or drop the date.
8. `VAGUE-NAME` → rename the skill or reference file descriptively (`processing-pdfs`, `form_validation_rules.md`).
9. `RESERVED-WORD-PORTABILITY` → rename only if the skill will be uploaded to the API or claude.ai.
