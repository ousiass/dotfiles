// git / gh の事前ガード（omp 版）。
// Claude Code の PreToolUse フックと同じ判定ロジック（`.claude/hooks/guard-git.sh`）を、
// omp の `tool_call`（ツール実行前に block できるイベント）から呼ぶだけの橋渡し。
// omp は settings.json の hooks.PreToolUse（シェル形式）を解釈しないため、拡張で実装する。
//
// - bash ツールの `command` を Claude Code と同じ JSON で guard-git.sh の stdin に渡す
// - exit 2 なら `{ block: true, reason }`（reason は stderr の 1 行で、LLM にツールエラーとして返る）
// - スクリプトが無い・起動できない・時間切れ・exit 2 以外のときは止めない（ガード自体の不調で bash を
//   全面停止させないため）。ただし黙らず、UI に警告を 1 行出す
// - eval ツールの prelude（sh() など）は `tool_call` を発火しないため対象外

import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const BLOCK_EXIT_CODE = 2;
const TIMEOUT_MS = 10_000;

type ToolCallEvent = { toolName: string; input: Record<string, unknown> };
type Ctx = { ui?: { notify?: (message: string, type?: string) => void } };

function warn(ctx: Ctx | undefined, message: string): void {
    ctx?.ui?.notify?.(`git-guard: ${message}（ガードは効いていない）`, "warning");
}

export default function gitGuard(pi: { on: (event: string, handler: (event: ToolCallEvent, ctx?: Ctx) => unknown) => void }) {
    pi.on("tool_call", (event, ctx) => {
        if (event.toolName !== "bash") return;
        const command = event.input?.command;
        if (typeof command !== "string") return;

        const guard = join(homedir(), ".claude", "hooks", "guard-git.sh");
        if (!existsSync(guard)) {
            warn(ctx, `${guard} が無い`);
            return;
        }

        const result = spawnSync("bash", [guard], {
            input: JSON.stringify({ tool_input: { command } }),
            encoding: "utf8",
            timeout: TIMEOUT_MS,
        });
        if (result.status === BLOCK_EXIT_CODE) return { block: true as const, reason: result.stderr.trim() };
        if (result.status !== 0) warn(ctx, result.error?.message ?? `exit ${result.status ?? "signal"}: ${result.stderr.trim()}`);
    });
}
