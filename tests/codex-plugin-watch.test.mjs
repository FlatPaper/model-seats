import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const hooks = fileURLToPath(new URL("../hooks/", import.meta.url));
const fork = "FlatPaper/codex-plugin-cc";

function runWatch(t, { repo, patched = false, malformed = false }) {
  const dir = mkdtempSync(join(tmpdir(), "codex-plugin-watch-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const companion = join(dir, "scripts/codex-companion.mjs");
  const marketplaces = join(dir, "known_marketplaces.json");
  const state = join(dir, "state.json");
  mkdirSync(dirname(companion));
  writeFileSync(companion, patched ? 'new Set(["xhigh", "max", "ultra"])\n' : 'new Set(["xhigh"])\n');
  if (repo) {
    writeFileSync(marketplaces, JSON.stringify({ "openai-codex": { source: { repo } } }) + (malformed ? "\n{" : ""));
  }
  writeFileSync(state, JSON.stringify({ last_check: Math.floor(Date.now() / 1000) }));
  const result = spawnSync(join(hooks, "codex-plugin-watch.sh"), [], {
    cwd: dir,
    env: {
      ...process.env,
      CODEX_WATCH_FORCE: "0",
      CODEX_WATCH_MARKETPLACES: marketplaces,
      CODEX_WATCH_PLUGIN_DIR: dir,
      CODEX_WATCH_STATE: state,
    },
    encoding: "utf8",
    timeout: 2000,
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stderr, "");
  return result.stdout;
}

test("is silent for a marketplace outside the FlatPaper fork", (t) => {
  assert.equal(runWatch(t, { repo: "openai/codex-plugin-cc" }), "");
});

test("warns when the fork is missing the effort patch and names the bundled helper", (t) => {
  const { systemMessage } = JSON.parse(runWatch(t, { repo: fork }));
  assert.match(systemMessage, /max\/ultra effort patch is gone/);
  assert.ok(systemMessage.includes(join(hooks, "codex-plugin-patch-effort.sh")), systemMessage);
});

test("is silent when the fork has the effort patch and a recent check", (t) => {
  assert.equal(runWatch(t, { repo: fork, patched: true }), "");
});

test("is silent when the marketplaces file is missing", (t) => {
  assert.equal(runWatch(t, {}), "");
});

test("is silent when the marketplaces file contains malformed JSON", (t) => {
  assert.equal(runWatch(t, { repo: fork, malformed: true }), "");
});
