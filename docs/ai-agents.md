# AI Agents

## Pi Coding Agent (`dot_pi/`)

Runtime state, caches, `npm/`, `sessions/`, and third-party extensions are excluded by `.chezmoiignore`.

### Settings & Instructions
- `dot_pi/private_agent/settings.json.tmpl`: default provider `zai-coding-cn`, model `glm-5.3-flash`, `hideThinkingBlock: true`, `codemode.mode: "only"`, packages `pi-web-access`, `pi-subagents`, `pi-tool-display`.
- `dot_pi/settings.json`: retry policy (`maxRetries: 7`, `2s` base delay, `60s` max delay).
- `dot_pi/private_agent/keybindings.json`: binds `app.clipboard.pasteImage` to `["ctrl+v", "alt+v"]`.
- `dot_pi/private_agent/AGENTS.md`: global memory rules for `brain` MCP (`remember` / `recall` / `append`).
- `dot_pi/private_agent/APPEND_SYSTEM.md`: "Skeptical Senior Engineer" response style + ASD-STE100 rule for client-facing deliverables.

### Custom Extensions (`dot_pi/private_agent/extensions/`)
- `brain.js`: Tier-1 ambient memory integration — session-start health check, silent per-turn `recall` injection (budgeted & deduped), and zero-LLM `/remember` / `/recall` commands. Uses `curl` so proxy env vars are always respected.
- `borderless-tables.ts`: strips outer box borders from Markdown tables; toggle via `/tables [on|off|status]`.
- `compact-codemode.ts`: collapses `codemode` tool calls/results into one-line summaries; toggle via `/codemode-view [compact|full|status]`.
- `pi-tool-display/config.json`: hides raw read/search/MCP output, summarizes bash (5 collapsed lines), bar-style auto diffs.
- `subagent/config.json`: `forceTopLevelAsync: true`, `maxActiveAsyncRunsPerSession: 4`.

### MCP Servers (`dot_pi/private_agent/mcp.json`)
- `brain` (`https://brain.888521.top/mcp`, direct, `SECOND_BRAIN_TOKEN`)
- `zai-mcp-server` (`@z_ai/mcp-server@latest`, deferred, vision/OCR/video tools)
- `web-search-prime`, `web-reader`, `zread` (Zhipu/BigModel MCP endpoints, key read from `~/.pi/agent/auth.json`)
- `atuin` (local `atuin mcp`)
- `thunderbird-mail` (WSL → Windows `node.exe` bridge to local Thunderbird MCP)

## Claude Code (`dot_claude/`, `dot_config/ccstatusline/`)

- **Keybindings** (`dot_claude/keybindings.json`): unbinds `alt+p`, adds `ctrl+x n/p/h` (prompt rail), `ctrl+x j/k` (half-page scroll), `ctrl+alt+g` (`orca-agent-view`).
- **Output style** (`dot_claude/output-styles/skeptical-senior-dev.md`): same Skeptical Senior Engineer review stance as Pi.
- **Status line** (`dot_config/ccstatusline/settings.json`): `context-bar | cwd | git-branch | git-changes`, compact threshold `60`, managed via `bun`.

## OpenCode & Gemini

- **OpenCode** (`dot_config/opencode/opencode.json`): enables `2nd-brain` (remote) and `atuin` (local MCP).
- **Antigravity / Gemini** (`dot_gemini/config/private_mcp_config.json`): configures `firecrawl` (`npx -y mcp-remote`), `thunderbird-mail` (Windows `node.exe` bridge), and `warden` (`@icoretech/warden-mcp`, loads `BW_*` secrets from `~/.secrets.env` at runtime).
