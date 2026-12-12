import { Plugin } from "@opencode/plugin"
import { execFile } from "node:child_process"
import { readFileSync } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"
import { promisify } from "node:util"

// Keeps Omarchy's agent panel current while Claude is used through OpenCode's
// claude-agent provider (and its web search). Port of the pi extension
// ~/.pi/agent/extensions/omarchy-claude-usage.ts.
// The panel reads limits with the Claude Code CLI's token, which lapses when
// only OpenCode is used. `claude auth status` renews it without a model request.

const run = promisify(execFile)
const CONFIG_DIR = process.env.CLAUDE_CONFIG_DIR || join(homedir(), ".claude")
const CREDENTIALS = join(CONFIG_DIR, ".credentials.json")
const RENEW_MARGIN_MS = 10 * 60 * 1000

function cliTokenExpiresAt(): number {
  try {
    const credentials = JSON.parse(readFileSync(CREDENTIALS, "utf8"))
    return Number(credentials.claudeAiOauth?.expiresAt) || 0
  } catch {
    return 0
  }
}

let updating = false

async function updatePanel() {
  if (updating) return
  updating = true
  try {
    if (cliTokenExpiresAt() < Date.now() + RENEW_MARGIN_MS) await run("claude", ["auth", "status"], { timeout: 30_000 })
    await run("omarchy", ["agent", "usage-update", "claude", "--limits-only"], { timeout: 60_000 })
  } catch {
    // The panel is a nicety; never disturb the session over it.
  } finally {
    updating = false
  }
}

export default Plugin.define({
  id: "omarchy.claude-usage",
  async setup(ctx) {
    // Sessions whose latest step ran on Claude Agent.
    const claudeSessions = new Set<string>()
    const controller = new AbortController()

    void (async () => {
      const types = ["session.step.started", "session.execution.succeeded", "session.execution.failed"] as const
      for await (const event of ctx.event.subscribe({ types: [...types], signal: controller.signal })) {
        if (event.type === "session.step.started") {
          if (event.data.model.providerID === "claude-agent") claudeSessions.add(event.data.sessionID)
          else claudeSessions.delete(event.data.sessionID)
        } else if (claudeSessions.has(event.data.sessionID)) {
          void updatePanel()
        }
      }
    })().catch(() => {})

    // Web searches through claude-agent count toward the plan from any model.
    const search = await ctx.tool.hook("execute.after", (event) => {
      if (event.tool === "websearch") void updatePanel()
    })

    return () => {
      controller.abort()
      void search.dispose()
    }
  },
})
