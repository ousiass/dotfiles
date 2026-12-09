// git / gh の事前ガード（omp 版）。
// Claude Code の PreToolUse フックと同じ判定ロジック（`.claude/hooks/guard-git.sh`）を、
// omp の `tool_call`（ツール実行前に block できるイベント）から呼ぶだけの橋渡し。
// omp は settings.json の hooks.PreToolUse（シェル形式）を解釈しないため、拡張で実装する。
//
// - bash ツールの `command` を Claude Code と同じ JSON で guard-git.sh の stdin に渡す
// - exit 2 なら `{ block: true, reason }`（reason は stderr の 1 行で、LLM にツールエラーとして返る）
// - スクリプトが無い・起動できない・exit 2 以外のときは止めない（ガード自体の不調で bash を全面停止させない）
// - eval ツールの prelude（sh() など）は `tool_call` を発火しないため対象外

import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const BLOCK_EXIT_CODE = 2;

export default function gitGuard(pi: {
    on: (event: string, handler: (event: { toolName: string; input: Record<string, unknown> }) => unknown) => void;
}) {
    pi.on("tool_call", (event) => {
        if (event.toolName !== "bash") return;
        const command = event.input?.command;
        if (typeof command !== "string") return;

        const guard = join(homedir(), ".claude", "hooks", "guard-git.sh");
        if (!existsSync(guard)) return;

        const result = spawnSync("bash", [guard], {
            input: JSON.stringify({ tool_input: { command } }),
            encoding: "utf8",
        });
        if (result.status !== BLOCK_EXIT_CODE) return;

        return { block: true as const, reason: result.stderr.trim() };
    });
}
