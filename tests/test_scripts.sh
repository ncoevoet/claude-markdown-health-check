#!/usr/bin/env bash
# test_scripts.sh — data-driven deterministic test suite.
#
# For every evals/*.json whose grader.method == "code":
#   1. Run the declared scanners (validate-skills / scan-graph) against the
#      fixture's config tree, materialized into a temp dir literally named
#      .claude (HOME-overridden when the case needs user-tree gating). On disk
#      fixtures store it as dot-claude/ so Claude Code's lazy nested-skills
#      discovery never registers a fixture SKILL.md as a live skill in this
#      repo.
#   2. Collect the emitted TAG set + normalized finding lines.
#   3. Assert: expect_clean -> empty set; each must_detect.tag present (and, when
#      given, at the must_detect.path_substring); each must_not_flag absent.
#
# No network / API key — safe for CI. Requires jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$HERE/lib.sh"

EVALS="$REPO/evals"
VALIDATE="$REPO/plugin/commands/scripts/validate-skills.sh"
GRAPH="$REPO/plugin/commands/scripts/scan-graph.sh"

command -v jq >/dev/null 2>&1 || { echo "test_scripts.sh: jq is required" >&2; exit 2; }
[ -d "$EVALS" ] || { echo "test_scripts.sh: no evals dir at $EVALS" >&2; exit 2; }

filter="${1:-}"

for f in "$EVALS"/*.json; do
    [ -e "$f" ] || continue
    id=$(jq -r '.id' "$f")
    method=$(jq -r '.grader.method // "code"' "$f")
    [ "$method" = "code" ] || continue
    # synthetic-jsonl cases assert on history-scan.json, not on a tag set — they
    # are owned by tests/test_history.sh, not this tag-based runner.
    [ "$(jq -r '.fixture.kind // "claude-tree"' "$f")" = "synthetic-jsonl" ] && continue
    [ -n "$filter" ] && [[ "$id" != "$filter"* ]] && continue

    dir=$(jq -r '.fixture.dir' "$f")
    needs_home=$(jq -r '.fixture.needs_home_override // false' "$f")
    git_init=$(jq -r '.fixture.git_init // false' "$f")
    scan_subdir=$(jq -r '.fixture.scan_subdir // ""' "$f")
    home_project_tree=$(jq -r '.fixture.home_project_tree // false' "$f")
    mapfile -t scanners < <(jq -r '.fixture.scanners[]?' "$f")
    expect_clean=$(jq -r '.success_criteria.expect_clean // false' "$f")

    echo "=== $id ($dir) ==="

    tmp=$(mktemp -d)
    cache="$tmp/cache"; mkdir -p "$cache"
    # Fixtures store their config tree on disk as dot-claude/ (not .claude/) so
    # Claude Code's lazy nested-skills discovery never registers a fixture's
    # deliberately-bad SKILL.md as a live skill while this repo is open. Every
    # case — home-overridden or not — materializes the WHOLE fixture (dot-claude/
    # renamed to .claude/, plus any root-level sibling such as .mcp.json that a
    # scanner resolves via CLAUDE_DIR/../…) into a temp copy before scanning, so
    # no scanner behavior depends on the on-disk rename.
    mkdir -p "$tmp/target"
    cp -r "$REPO/$dir/." "$tmp/target/"
    mv "$tmp/target/dot-claude" "$tmp/target/.claude"
    if [ "$needs_home" = "true" ]; then
        mkdir -p "$tmp/home"
        if [ "$home_project_tree" = "true" ]; then
            # home_project_tree: dot-claude/ is a PROJECT tree scanned in place at
            # $tmp/target/.claude (repo marker planted so ancestor walks stop there);
            # home/ holds the fake HOME's contents (home/dot-claude/ -> ~/.claude,
            # home/dot-claude.json -> ~/.claude.json, home/dot-claudeignore -> ~/.claudeignore).
            mkdir -p "$tmp/target/.git"
            cp -r "$tmp/target/home/." "$tmp/home/"
            rm -rf "$tmp/target/home"
            mv "$tmp/home/dot-claude" "$tmp/home/.claude"
            [ -f "$tmp/home/dot-claude.json" ] && mv "$tmp/home/dot-claude.json" "$tmp/home/.claude.json"
            [ -f "$tmp/home/dot-claudeignore" ] && mv "$tmp/home/dot-claudeignore" "$tmp/home/.claudeignore"
        else
            mv "$tmp/target/.claude" "$tmp/home/.claude"
        fi
        # installed_plugins.json carries absolute installPaths, which a fixture cannot
        # know ahead of the temp copy. Fixtures write the literal token __HOME__ and we
        # expand it here so a case can point at a real directory inside the fake HOME.
        [ -f "$tmp/home/.claude/plugins/installed_plugins.json" ] &&
            sed -i "s|__HOME__|$tmp/home|g" "$tmp/home/.claude/plugins/installed_plugins.json"
        # Opt-in home siblings: dot-claude.json -> ~/.claude.json, dot-claudeignore -> ~/.claudeignore.
        [ -f "$tmp/target/dot-claude.json" ] && mv "$tmp/target/dot-claude.json" "$tmp/home/.claude.json"
        [ -f "$tmp/target/dot-claudeignore" ] && mv "$tmp/target/dot-claudeignore" "$tmp/home/.claudeignore"
        target="$tmp/home/.claude"
        [ "$home_project_tree" = "true" ] && target="$tmp/target/.claude"
        run_env=(env "HOME=$tmp/home" "CLAUDE_PLUGIN_DATA=$cache")
    else
        # check_local_md_tracked (validate-skills.sh) walks up from CLAUDE_DIR
        # looking for a .git dir to decide whether an ungitignored CLAUDE.local.md
        # is worth flagging. Fixtures used to be scanned in place inside this
        # repo's own git tree, so plant a marker here to keep that check exercised
        # the same way now that the scan runs against a temp copy instead.
        if [ "$git_init" = "true" ]; then
            # Opt-in real repo (index only, no commit): rev-parse / ls-files work.
            GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$tmp/target" init -q
            GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$tmp/target" "add" -A
        else
            mkdir -p "$tmp/target/.git"
        fi
        target="$tmp/target/.claude"
        if [ -n "$scan_subdir" ]; then
            # Opt-in nested scan: .claude lives under <rel>; the repo root stays at $tmp/target.
            mkdir -p "$tmp/target/$scan_subdir"
            mv "$tmp/target/.claude" "$tmp/target/$scan_subdir/.claude"
            target="$tmp/target/$scan_subdir/.claude"
        fi
        # validate-skills.sh also reads ~/.claude/settings.json (model, availableModels), so
        # an empty HOME keeps the developer's own settings out of the result.
        mkdir -p "$tmp/home"
        run_env=(env -u CLAUDE_CODE_USE_FOUNDRY "HOME=$tmp/home" "CLAUDE_PLUGIN_DATA=$cache")
    fi

    tags=""; findings=""
    for s in "${scanners[@]}"; do
        case "$s" in
            validate-skills)
                out=$("${run_env[@]}" bash "$VALIDATE" "$target" 2>&1 || true)
                assert_validator_completed "$out" "$id: validate-skills ran to completion"
                tags+=$'\n'$(printf '%s' "$out" | extract_validator_tags)
                findings+=$'\n'$(printf '%s' "$out" | normalize_validator_findings)
                ;;
            scan-graph)
                out=$("${run_env[@]}" bash "$GRAPH" --no-cache "$target" 2>/dev/null || true)
                tags+=$'\n'$(printf '%s' "$out" | extract_graph_tags)
                findings+=$'\n'$(printf '%s' "$out" | normalize_graph_findings)
                ;;
            *) echo "  (unknown scanner '$s' — skipped)";;
        esac
    done
    tags=$(printf '%s\n' "$tags" | grep -E '^[A-Z0-9-]+$' | sort -u || true)

    if [ "$expect_clean" = "true" ]; then
        assert_empty_tagset "$tags" "$id: clean tree -> zero findings"
    fi

    while IFS= read -r tag; do
        [ -z "$tag" ] && continue
        assert_tag_present "$tags" "$tag" "$id: detects $tag"
    done < <(jq -r '.success_criteria.must_detect[]?.tag' "$f")

    # locator checks (only entries carrying path_substring)
    while IFS=$'\t' read -r tag sub; do
        [ -z "$tag" ] && continue
        assert_finding_at "$findings" "$tag" "$sub" "$id: $tag at $sub"
    done < <(jq -r '.success_criteria.must_detect[]? | select(.path_substring != null) | [.tag, .path_substring] | @tsv' "$f")

    while IFS= read -r tag; do
        [ -z "$tag" ] && continue
        assert_tag_absent "$tags" "$tag" "$id: no false positive $tag"
    done < <(jq -r '.success_criteria.must_not_flag[]?' "$f")

    rm -rf "$tmp"
done

# Materialize into a temp dir literally named .claude — same reason as the
# per-case loop above.
tmp_lc=$(mktemp -d)
mkdir -p "$tmp_lc/clean/.claude" "$tmp_lc/grounded/.claude"
cp -r "$REPO/tests/fixtures/clean/dot-claude/." "$tmp_lc/clean/.claude/"
cp -r "$REPO/tests/fixtures/grounded-claudemd/dot-claude/." "$tmp_lc/grounded/.claude/"

# --listing-cost excludes disable-model-invocation skills: the clean fixture's
# only skill (welltuned) sets the flag, so total and count must both be 0.
lc=$(bash "$VALIDATE" --listing-cost "$tmp_lc/clean/.claude" | awk '{print $1, $2}')
if [ "$lc" = "0 0" ]; then
    ok "listing-cost: disable-model-invocation skill excluded"
else
    no "listing-cost: expected '0 0' for clean fixture, got '$lc'"
fi

# The counting path must still work: grounded-claudemd's single skill sets no
# disable-model-invocation, so it has to contribute a non-zero cost. Without this,
# the assertion above would pass even if compute_listing_cost always returned 0.
read -r lc_total lc_count _ < <(bash "$VALIDATE" --listing-cost "$tmp_lc/grounded/.claude")
if [ "$lc_count" = "1" ] && [ "$lc_total" -gt 0 ]; then
    ok "listing-cost: model-invocable skill still counted ($lc_total chars)"
else
    no "listing-cost: expected 1 entry with non-zero chars, got '$lc_total $lc_count'"
fi

# --listing-cost budget: 1% of the context window at 4 chars per token. The window is 1M
# unless 1M is turned off or the configured model has no 1M window by default.
# lc_field <column> <settings.json content> [env assignment...]
lc_field() {
    local col="$1" json="$2"
    shift 2
    printf '%s\n' "$json" > "$tmp_lc/grounded/.claude/settings.json"
    env -u CLAUDE_CONTEXT_TOKENS -u CLAUDE_CODE_DISABLE_1M_CONTEXT -u SLASH_COMMAND_TOOL_CHAR_BUDGET \
        -u ANTHROPIC_MODEL -u ANTHROPIC_DEFAULT_MODEL -u ANTHROPIC_DEFAULT_OPUS_MODEL \
        -u ANTHROPIC_DEFAULT_SONNET_MODEL -u ANTHROPIC_DEFAULT_HAIKU_MODEL -u ANTHROPIC_DEFAULT_FABLE_MODEL \
        "HOME=$tmp_lc/home" "$@" bash "$VALIDATE" --listing-cost "$tmp_lc/grounded/.claude" | awk -v c="$col" '{print $c}'
}
assert_budget() { # <expected> <label> <settings.json content> [env assignment...]
    local want="$1" label="$2" got
    shift 2
    got=$(lc_field 3 "$@")
    if [ "$got" = "$want" ]; then ok "listing-cost: budget $want, $label"
    else no "listing-cost: budget for $label expected $want, got '$got'"; fi
}
assert_budget 40000 "no model configured" '{}'
assert_budget 40000 "family alias" '{"model":"opus"}'
assert_budget 40000 "Opus 4.8" '{"model":"claude-opus-4-8"}'
assert_budget 40000 "Haiku 5.5" '{"model":"claude-haiku-5-5"}'
assert_budget 40000 "Opus 4.6 with [1m]" '{"model":"claude-opus-4-6[1m]"}'
assert_budget 8000 "Opus 4.6 without [1m]" '{"model":"claude-opus-4-6"}'
assert_budget 8000 "Opus 4.6 in mixed case" '{"model":"Claude-Opus-4-6"}'
assert_budget 8000 "Haiku 4.5" '{"model":"claude-haiku-4-5-20251001"}'
assert_budget 8000 "provider-form Opus 4.5" '{"model":"us.anthropic.claude-opus-4-5-20251101-v1:0"}'
assert_budget 8000 "1M turned off in settings env" '{"env":{"CLAUDE_CODE_DISABLE_1M_CONTEXT":"1"}}'
assert_budget 8000 "1M turned off with TRUE" '{"env":{"CLAUDE_CODE_DISABLE_1M_CONTEXT":"TRUE"}}'
assert_budget 8000 "1M turned off in the environment" '{"model":"opus[1m]"}' CLAUDE_CODE_DISABLE_1M_CONTEXT=1
assert_budget 40000 "gateway ID with a dotted version" '{"model":"anthropic/claude-opus-4.8"}'
assert_budget 8000 "ANTHROPIC_MODEL in settings env, above the model key" '{"model":"opus","env":{"ANTHROPIC_MODEL":"us.anthropic.claude-opus-4-6-v1"}}'
assert_budget 8000 "ANTHROPIC_MODEL in the environment" '{}' ANTHROPIC_MODEL=claude-sonnet-4-6
assert_budget 8000 "alias pinned to an older model" '{"model":"opus","env":{"ANTHROPIC_DEFAULT_OPUS_MODEL":"claude-opus-4-6"}}'
assert_budget 40000 "alias with [1m] pinned to an older model" '{"model":"opus[1m]","env":{"ANTHROPIC_DEFAULT_OPUS_MODEL":"claude-opus-4-6"}}'
mkdir -p "$tmp_lc/home/.claude"
printf '{"skillListingBudgetFraction":0.02}\n' > "$tmp_lc/home/.claude/settings.json"
assert_budget 80000 "user budget fraction applied to a project tree" '{}'
assert_budget 16000 "user budget fraction with an older project model" '{"model":"claude-opus-4-6"}'
rm -rf "${tmp_lc:?}/home"
if env -u HOME bash "$VALIDATE" --listing-cost "$tmp_lc/grounded/.claude" >/dev/null 2>&1; then ok "listing-cost: runs with HOME unset"
else no "listing-cost: aborts with HOME unset"; fi
assert_budget 8000 "CLAUDE_CONTEXT_TOKENS override" '{}' CLAUDE_CONTEXT_TOKENS=200000
lc_cap=$(lc_field 1 '{"skillListingMaxDescChars":20}')
if [ "$lc_cap" -lt "$lc_total" ]; then
    ok "listing-cost: skillListingMaxDescChars caps each entry ($lc_total -> $lc_cap chars)"
else
    no "listing-cost: skillListingMaxDescChars ignored, still $lc_cap chars"
fi
rm -rf "$tmp_lc"

# AGENTS.md read as project instructions: what the tag-based evals cannot express (untagged
# lines, a HOME above the project, a scanned directory that is not named .claude).
tmp_ag=$(mktemp -d)
mkdir -p "$tmp_ag/.claude" "$tmp_ag/long/.claude" "$tmp_ag/two/.claude" "$tmp_ag/link/.claude" "$tmp_ag/repo"
printf 'Use tabs.\n' > "$tmp_ag/.claude/CLAUDE.md"
printf '# Personal\n\n@docs/missing.md\n' > "$tmp_ag/.claude/AGENTS.md"
{ echo '# Project'; for i in $(seq 1 204); do echo "- Module $i owns its own tables."; done; } > "$tmp_ag/long/AGENTS.md"
printf 'Always run the database migrations before the integration tests.\n' | tee "$tmp_ag/two/AGENTS.md" > "$tmp_ag/two/.claude/AGENTS.md"
printf '# Project\n\n@docs/missing.md\n' | tee "$tmp_ag/link/AGENTS.md" > "$tmp_ag/repo/AGENTS.md"
ln -s AGENTS.md "$tmp_ag/link/CLAUDE.local.md"
ag_scan() { env "HOME=$tmp_ag" bash "$VALIDATE" "$tmp_ag/$1" 2>&1 || true; }
assert_ag() { # <has|lacks> <output> <text> <label>
    local found=lacks
    case "$2" in *"$3"*) found=has ;; esac
    if [ "$found" = "$1" ]; then ok "AGENTS.md: $4"; else no "AGENTS.md: $4 (expected output $1 '$3')"; fi
}
ag_out=$(ag_scan long/.claude)
assert_ag has "$ag_out" "AGENTS.md is 205 lines (target: <200)" "over-long file reported, ~/.claude/CLAUDE.md above it does not count"
assert_ag has "$ag_out" "AGENTS.md lines:          205" "line count in the summary"
assert_ag lacks "$ag_out" "No CLAUDE.md found" "no missing CLAUDE.md warning when it is read"
ag_out=$(ag_scan two/.claude)
assert_ag has "$ag_out" "same directive stated in 2 files" "directive repeated in AGENTS.md and .claude/AGENTS.md reported"
assert_ag has "$ag_out" ".claude/AGENTS.md: 1 lines" "both files audited"
ag_out=$(ag_scan link/.claude)
assert_ag lacks "$ag_out" "AGENTSMD-NOT-READ" "CLAUDE.local.md symlinked to it is not reported as hiding it"
ag_out=$(ag_scan repo)
assert_ag has "$ag_out" "AGENTS.md: import @docs/missing.md" "audited at the root of a scanned repository"
ag_out=$(ag_scan .claude)
assert_ag lacks "$ag_out" "AGENTS.md" "the user tree is not treated as a project"
# ag_tree <dir> <path> <content>: one more file in a project of its own.
ag_tree() { mkdir -p "$tmp_ag/$1/.claude" "$(dirname "$tmp_ag/$1/$2")"; printf '%b' "$3" > "$tmp_ag/$1/$2"; }
ag_bad='# Project\n\nSee `.claude/docs/gone.md`.\n\n@docs/missing.md\n'
# A CLAUDE.local.md that .gitignore covers must not end the run.
ag_tree ignored .gitignore 'CLAUDE.local.md\n'; ag_tree ignored CLAUDE.local.md 'Use tabs.\n'; ag_tree ignored AGENTS.md "$ag_bad"
mkdir -p "$tmp_ag/ignored/.git"
ag_out=$(ag_scan ignored/.claude)
assert_validator_completed "$ag_out" "AGENTS.md: scan with a gitignored CLAUDE.local.md ran to completion"
# An imported AGENTS.md is loaded: full checks, each finding once.
ag_tree imported CLAUDE.md '@AGENTS.md\n'; ag_tree imported AGENTS.md "$ag_bad"
ag_out=$(ag_scan imported/.claude)
assert_ag has "$ag_out" "[DEAD-REF] AGENTS.md: references .claude/docs/gone.md" "checked when CLAUDE.md imports it"
ag_n=$(grep -c 'import @docs/missing.md does not resolve' <<< "$ag_out" || true)
if [ "$ag_n" = 1 ]; then ok "AGENTS.md: dead import of an imported file reported once"; else no "AGENTS.md: dead import reported $ag_n times"; fi
ag_tree hops CLAUDE.local.md '@docs/a.md\n'; ag_tree hops docs/a.md '@b.md\n'; ag_tree hops docs/b.md '@../AGENTS.md\n'; ag_tree hops AGENTS.md '# Project\n'
assert_ag lacks "$(ag_scan hops/.claude)" "AGENTSMD-NOT-READ" "import through other files recognised"
# Documents that link each other from two directories: every form of a path is one file.
ag_tree cycle CLAUDE.local.md '@a/x.md\n'; ag_tree cycle AGENTS.md '# Project\n'
for i in x y z; do ag_tree cycle "a/$i.md" '@../b/x.md\n@../b/y.md\n@../b/z.md\n'; ag_tree cycle "b/$i.md" '@../a/x.md\n@../a/y.md\n@../a/z.md\n'; done
ag_out=$(HOME="$tmp_ag" timeout 20 bash "$VALIDATE" "$tmp_ag/cycle/.claude" 2>&1 || true)
assert_validator_completed "$ag_out" "AGENTS.md: scan with cross-linked imports ran to completion"
ag_tree parent .claude/CLAUDE.md 'Use tabs.\n'; ag_tree parent/app AGENTS.md "$ag_bad"
assert_ag has "$(ag_scan parent/app/.claude)" "parent/.claude/CLAUDE.md takes its place" "a .claude/CLAUDE.md above the project hides it"
ag_tree nested CLAUDE.local.md 'Use tabs.\n'; ag_tree nested .claude/AGENTS.md "$ag_bad"
assert_ag has "$(ag_scan nested/.claude)" "import it with @.claude/AGENTS.md from a CLAUDE.md at the project root" "import path in the advice fits the file"
# claudeMdExcludes covers AGENTS.md too.
ag_tree excluded AGENTS.md "$ag_bad"; ag_tree excluded .claude/settings.json '{"claudeMdExcludes":["**/excluded/AGENTS.md"]}'
assert_ag lacks "$(ag_scan excluded/.claude)" "missing.md" "an excluded file is not audited"
ag_tree exowner CLAUDE.local.md 'Use tabs.\n'; ag_tree exowner AGENTS.md "$ag_bad"
ag_tree exowner .claude/settings.json '{"claudeMdExcludes":["**/exowner/CLAUDE.local.md"]}'
assert_ag has "$(ag_scan exowner/.claude)" "[DEAD-REF] AGENTS.md:" "an excluded CLAUDE.local.md does not hide it"
ag_tree symlinked AGENTS.md "$ag_bad"; ln -s AGENTS.md "$tmp_ag/symlinked/CLAUDE.md"
ag_out=$(ag_scan symlinked/.claude)
assert_ag has "$ag_out" "[DEAD-REF] CLAUDE.md:" "content of a CLAUDE.md symlinked to it checked"
assert_ag lacks "$ag_out" "[DEAD-REF] AGENTS.md:" "one file under two names checked once"
ag_tree locallink AGENTS.md 'Always run the database migrations before the integration tests.\n\n@docs/missing.md\n'; ln -s AGENTS.md "$tmp_ag/locallink/CLAUDE.local.md"
ag_out=$(ag_scan locallink/.claude)
assert_ag has "$ag_out" "AGENTS.md: import @docs/missing.md" "content of a CLAUDE.local.md symlinked to it checked"
assert_ag lacks "$ag_out" "CLAUDE.local.md: import" "CLAUDE.local.md symlinked to it not checked a second time"
assert_ag lacks "$ag_out" "INSTRUCTION-DUPLICATED" "CLAUDE.local.md symlinked to it is no duplicate"
ag_tree back AGENTS.md '# Project\n\n@docs/a.md\n@docs/missing.md\n'; ag_tree back docs/a.md '@../AGENTS.md\n'
ag_n=$(ag_scan back/.claude | grep -c 'import @docs/missing.md does not resolve' || true)
if [ "$ag_n" = 1 ]; then ok "AGENTS.md: dead import reported once when an import leads back to it"; else no "AGENTS.md: dead import reported $ag_n times when an import leads back to it"; fi
# A symlinked document resolves its imports from its own directory, not the target's.
ag_tree symdoc CLAUDE.md '@shared/a.md\n@docs/a.md\n'; ag_tree symdoc shared/a.md '@x.md\n'; ag_tree symdoc shared/x.md 'Use tabs.\n'
mkdir -p "$tmp_ag/symdoc/docs"; ln -s ../shared/a.md "$tmp_ag/symdoc/docs/a.md"
assert_ag has "$(ag_scan symdoc/.claude)" "@docs/a.md: import @x.md does not resolve" "imports of a symlinked document checked from its own directory"
# managed-only leaves out CLAUDE.local.md and what it imports.
ag_tree managed CLAUDE.local.md '@AGENTS.md\n'; ag_tree managed AGENTS.md '# Project\n'
printf '{"pluginConfigs":{"cc-plugin-agents-md@builtin":{"options":{"instructionFiles":"managed-only"}}}}\n' > "$tmp_ag/.claude/settings.json"
assert_ag has "$(ag_scan managed/.claude)" "instructionFiles is 'managed-only'" "managed-only ignores the import"
rm -rf "$tmp_ag"

# The scan-graph cache must not answer for a different tree of the same scope:
# two project scans within the TTL, sharing one cache dir, each report their own dir.
tmp_gc=$(mktemp -d)
mkdir -p "$tmp_gc/a/.claude" "$tmp_gc/b/.claude" "$tmp_gc/cache"
CLAUDE_PLUGIN_DATA="$tmp_gc/cache" bash "$GRAPH" "$tmp_gc/a/.claude" >/dev/null 2>&1
gc_dir=$(CLAUDE_PLUGIN_DATA="$tmp_gc/cache" bash "$GRAPH" "$tmp_gc/b/.claude" 2>/dev/null | jq -r '.meta.claude_dir')
if [ "$gc_dir" = "$tmp_gc/b/.claude" ]; then
    ok "scan-graph cache: keyed on the scanned dir"
else
    no "scan-graph cache: scanning b returned the cached result for '$gc_dir'"
fi
rm -rf "$tmp_gc"

echo
echo "deterministic: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
