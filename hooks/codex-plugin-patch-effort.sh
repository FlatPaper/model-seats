#!/bin/bash
# Re-apply the local patch that lets the Codex plugin pass --effort max and ultra.
# Idempotent. Usage: codex-plugin-patch-effort.sh [plugin_dir]
set -euo pipefail

dir="${1:-$(jq -r '.plugins["codex@openai-codex"][0].installPath' ~/.claude/plugins/installed_plugins.json)}"
js="$dir/scripts/codex-companion.mjs"
[ -f "$js" ] || { echo "not found: $js" >&2; exit 1; }

if grep -q '"xhigh", "max", "ultra"' "$js"; then
  echo "already patched: $dir"
  exit 0
fi
grep -q 'new Set(\["none", "minimal", "low", "medium", "high", "xhigh"\])' "$js" \
  || { echo "allowlist line changed upstream; patch by hand: $js" >&2; exit 1; }

sed -i '' 's/new Set(\["none", "minimal", "low", "medium", "high", "xhigh"\])/new Set(["none", "minimal", "low", "medium", "high", "xhigh", "max", "ultra"])/' "$js"
sed -i '' 's/Use one of: none, minimal, low, medium, high, xhigh\./Use one of: none, minimal, low, medium, high, xhigh, max, ultra./' "$js"
for f in "$js" "$dir/commands/rescue.md"; do
  [ -f "$f" ] && sed -i '' 's/none|minimal|low|medium|high|xhigh>/none|minimal|low|medium|high|xhigh|max|ultra>/' "$f"
done
skill="$dir/skills/codex-cli-runtime/SKILL.md"
[ -f "$skill" ] && sed -i '' "s/\`none\`, \`minimal\`, \`low\`, \`medium\`, \`high\`, \`xhigh\`\./\`none\`, \`minimal\`, \`low\`, \`medium\`, \`high\`, \`xhigh\`, \`max\`, \`ultra\`./" "$skill"
echo "patched: $dir"
