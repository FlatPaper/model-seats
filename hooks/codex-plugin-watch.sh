#!/bin/bash
# SessionStart hook: tell the user when openai/codex-plugin-cc changes upstream,
# and when a plugin update has wiped the local max/ultra effort patch.
# Always exits 0. Prints {"systemMessage": ...} only when there is news.
# Test overrides: CODEX_WATCH_MARKETPLACES, CODEX_WATCH_REPO, CODEX_WATCH_STATE, CODEX_WATCH_PLUGIN_DIR, CODEX_WATCH_FORCE=1

marketplaces="${CODEX_WATCH_MARKETPLACES:-$HOME/.claude/plugins/known_marketplaces.json}"
jq -es 'length == 1 and .[0]["openai-codex"].source.repo == "FlatPaper/codex-plugin-cc"' \
  "$marketplaces" >/dev/null 2>&1 || exit 0

repo="${CODEX_WATCH_REPO:-openai/codex-plugin-cc}"
state="${CODEX_WATCH_STATE:-$HOME/.claude/state/codex-plugin-watch.json}"
plugin_dir="${CODEX_WATCH_PLUGIN_DIR:-$(jq -r '.plugins["codex@openai-codex"][0].installPath // empty' ~/.claude/plugins/installed_plugins.json 2>/dev/null)}"
interval=$((6 * 3600))
now=$(date +%s)
msgs=()

if [ -n "$plugin_dir" ] && [ -f "$plugin_dir/scripts/codex-companion.mjs" ] \
   && ! grep -q '"xhigh", "max", "ultra"' "$plugin_dir/scripts/codex-companion.mjs"; then
  hooks_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
  msgs+=("Codex plugin: the local max/ultra effort patch is gone from $plugin_dir. Quick fix: \"$hooks_dir/codex-plugin-patch-effort.sh\"")
fi

mkdir -p "$(dirname "$state")"
[ -f "$state" ] || echo '{}' > "$state"
last_check=$(jq -r '.last_check // 0' "$state" 2>/dev/null || echo 0)

if [ "${CODEX_WATCH_FORCE:-0}" = 1 ] || [ $((now - last_check)) -ge $interval ]; then
  commit=$(curl -fsS --max-time 5 -H 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/$repo/commits?path=plugins/codex&per_page=1" 2>/dev/null)
  sha=$(jq -r '.[0].sha // empty' <<<"$commit" 2>/dev/null)
  if [ -n "$sha" ]; then
    seen=$(jq -r '.upstream_sha // empty' "$state")
    if [ -n "$seen" ] && [ "$sha" != "$seen" ]; then
      subject=$(jq -r '.[0].commit.message | split("\n")[0]' <<<"$commit")
      date=$(jq -r '.[0].commit.committer.date[:10]' <<<"$commit")
      line="Codex plugin changed upstream ($date, ${sha:0:7}): $subject. https://github.com/$repo/compare/${seen:0:12}...${sha:0:12}"
      upstream_js=$(curl -fsS --max-time 5 "https://raw.githubusercontent.com/$repo/$sha/plugins/codex/scripts/codex-companion.mjs" 2>/dev/null)
      if grep -q 'VALID_REASONING_EFFORTS = .*"max"' <<<"$upstream_js"; then
        line="$line Upstream now accepts --effort max, so the fork's patch commit can be dropped."
      fi
      line="$line Sync the fork: cd ~/Documents/GitHub/codex-plugin-cc && git fetch upstream && git rebase upstream/main && git push --force-with-lease, then: claude plugin marketplace update openai-codex"
      msgs+=("$line")
    fi
    jq --arg sha "$sha" --argjson now "$now" '.upstream_sha = $sha | .last_check = $now' "$state" > "$state.tmp" && mv "$state.tmp" "$state"
  fi
fi

if [ ${#msgs[@]} -gt 0 ]; then
  printf '%s\n' "${msgs[@]}" | jq -Rs '{systemMessage: (rtrimstr("\n"))}'
fi
exit 0
