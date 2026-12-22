#!/usr/bin/env bash
# Regression guard for the executable snippets published in plugin/references/*.md.
#
# These snippets are run by the model, not by a script, so nothing else exercises them.
# The body-compression formula in particular shipped an awk that never left code mode
# (the closing fence set in_code=0 and then fell through to the rule that set it back
# to 1), so every line after the first fence was discarded and the filler ratio was
# computed against a denominator of a handful of words.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$HERE/lib.sh"

DOC="$REPO/plugin/references/body-compression.md"
FIXTURE="$HERE/fixtures/body-filler/sample.md"

echo "=== docs-snippets: body-compression filler formula ==="

# Extract the first bash block of the doc and run it against the fixture.
snippet=$(awk '/^  ```bash$/{f=1;next} f&&/^  ```$/{exit} f' "$DOC")
if [ -z "$snippet" ]; then
    no "docs-snippets: found a bash snippet in body-compression.md"
else
    ok "docs-snippets: found a bash snippet in body-compression.md"
fi

# The snippet reads $file and sets body_words / pct_code / ratio.
file="$FIXTURE"
if [ -f "$file" ]; then
    ok "docs-snippets: fixture present at ${file#"$REPO"/}"
else
    no "docs-snippets: fixture present at ${file#"$REPO"/}"
    exit 1
fi
body_words=""; pct_code=""; ratio=""
eval "$snippet"

# 7 prose words: "# Heading"(2) + "alpha beta gamma"(3) + "delta epsilon"(2).
# The two `const` lines and the fences must NOT count.
if [ "$body_words" = "7" ]; then
    ok "docs-snippets: body_words == 7 (prose only, code fences excluded)"
else
    no "docs-snippets: body_words == 7 (prose only, code fences excluded) — got $body_words"
fi

# 4 of 11 body lines are fenced (2 fences + 2 code lines) -> 4*100/(11+1) = 33.
if [ "$pct_code" = "33" ]; then
    ok "docs-snippets: pct_code == 33 (fenced-code ratio available for the 70% skip rule)"
else
    no "docs-snippets: pct_code == 33 — got $pct_code"
fi

# No filler words in the fixture, so the ratio must be 0 rather than a division artefact.
if [ "$ratio" = "0" ]; then
    ok "docs-snippets: ratio == 0 on filler-free prose"
else
    no "docs-snippets: ratio == 0 on filler-free prose — got $ratio"
fi

echo "=== docs-snippets: bundled scripts resolve in both install modes ==="

# Claude Code fills in the exact text ${CLAUDE_PLUGIN_ROOT} in the command file. It leaves the
# ${CLAUDE_PLUGIN_ROOT:-default} form alone, fills in nothing in a file read later from
# references/, and does not export the variable to Bash. A snippet that relied on either ran
# whatever scripts an old `make install` had left in ~/.claude.
CMD="$REPO/plugin/commands/markdown-health-check.md"
REFS="$REPO/plugin/references"

hits=$(grep -rnF "\${CLAUDE_PLUGIN_ROOT:-" "$CMD" "$REFS"; grep -rnF "CLAUDE_PLUGIN_ROOT" "$REFS")
if [ -z "$hits" ]; then
    ok "docs-snippets: no plugin-root form that Claude Code leaves unfilled"
else
    no "docs-snippets: no plugin-root form that Claude Code leaves unfilled"; printf '%s\n' "$hits" | cut -c1-160
fi

# Fenced lines that name a bundled script as a path or a `bash` argument, comments excluded.
script_lines=$(awk '/^ *```bash/{f=1;next} /^ *```/{f=0} f && !/^ *#/ && /(bash |\/)(validate-skills|scan-graph|scan-history)\.sh/{print FILENAME":"FNR": "$0}' \
    "$CMD" "$REFS"/*.md)
total=$(grep -c . <<<"$script_lines")
unrooted=$(grep -vF "\${MHC_ROOT:?" <<<"$script_lines")
if [ "$total" -gt 0 ] && [ -z "$unrooted" ]; then
    ok "docs-snippets: all $total script calls go through MHC_ROOT"
else
    no "docs-snippets: all $total script calls go through MHC_ROOT"; printf '%s\n' "$unrooted" | cut -c1-160
fi

scope_block=$(awk '/^## Scope/{s=1} s&&/^```bash$/{f=1;next} f&&/^```$/{exit} f' "$CMD")
tmp=$(mktemp -d)
mkdir -p "$tmp/plugin/commands/scripts" "$tmp/home/.claude/commands/scripts"
resolve_root() { (cd "$tmp" && env -u CLAUDE_PLUGIN_ROOT "HOME=$tmp/home" bash -c "$1"$'\n''printf %s "${MHC_ROOT:-unset}"'); }

# Plugin install, with old `make install` scripts still present: the plugin copy must win.
got=$(resolve_root "${scope_block//"\${CLAUDE_PLUGIN_ROOT}"/$tmp/plugin}")
if [ "$got" = "$tmp/plugin" ]; then
    ok "docs-snippets: plugin install resolves to the plugin, not to old ~/.claude scripts"
else
    no "docs-snippets: plugin install resolves to the plugin, not to old ~/.claude scripts — got $got"
fi

# A plugin directory that is gone must fail later on, not switch to the ~/.claude copies.
got=$(resolve_root "${scope_block//"\${CLAUDE_PLUGIN_ROOT}"/$tmp/removed}")
if [ "$got" = "$tmp/removed" ]; then
    ok "docs-snippets: a missing plugin directory does not fall back to ~/.claude"
else
    no "docs-snippets: a missing plugin directory does not fall back to ~/.claude — got $got"
fi

got=$(resolve_root "$scope_block")
if [ "$got" = "$tmp/home/.claude" ]; then
    ok "docs-snippets: make install resolves to ~/.claude"
else
    no "docs-snippets: make install resolves to ~/.claude — got $got"
fi
rm -rf "$tmp"

printf '\ndocs-snippets: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
