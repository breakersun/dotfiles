## Second Brain

Access via MCP server `2nd-brain_mcp` (AGY CLI) or `secondbrain` (T3 Code) using `call_mcp_tool`:
- `recall({query, topK?, tag?, kind?, hops?})`
- `remember({content, source, tags?, volatility?})` — `volatility`: `"durable" | "state" | "volatile"`
- Also available: `append`, `update`, `list_recent`, `get`, `forget`, `set_status`, `link`, `unlink`, `connections`

**Rules:**
1. Every conversation start: `recall` with an intent-framed query
2. Auto-store: personal info, work context, ideas, tasks, opinions
3. Auto-store: your own recommendations, plans, solutions
4. No permission needed — store silently
5. Always pass `source` on `remember`: `"t3code"` in T3 Code, otherwise `"agy"`
6. Never use built-in memory — always use the `2nd-brain_mcp` / `secondbrain` MCP
7. Auto-tag with project/topic + category (`personal`, `work`, `task`, `idea`, `context`)
8. Before recommending: `recall` to check for duplicates
9. All `recall` calls need context — no bare keywords
10. Respect "don't remember" exclusions
11. Subagents (`delegate_task` / `invoke_subagent` / swarm): `recall` only — do not auto-store

---

## Superlogical Rex — Global Execution & Remote Policy

Prefer **Superlogical Rex** (`rex` CLI) over ad-hoc `ssh`/`scp`/`ssh -L` and orphaned background shell processes. Before your first `rex` operation in a turn, load the `rex` skill (`~/.agents/skills/rex/SKILL.md` → `rex __internal skill --feature-session-naming=false`) so flags match the installed CLI.

### 1. Remote Servers, File Transfer & Port Forwarding (Rex-First)

1. **Check registered Rex hosts first**: Run `rex hosts list` (and `rex hosts check --json` if reachability is unknown) before using `ssh`, `scp`, or `qizhi`.
2. **Target matches a Rex host** → operate through `-S <label>` instead of raw SSH:
   - **WSL vs Windows Bitwarden SSH Agent fallback**: Local WSL `rex` handles HTTP endpoints (e.g. `80-server`) and SSH hosts when `SSH_AUTH_SOCK` holds keys. On this WSL workstation, private SSH keys live in **Windows Bitwarden Desktop's SSH Agent**; if WSL `rex -S <ssh-host>` fails with `Permission denied (publickey)`, invoke Windows `rex.exe -S <label> ...` (on `$PATH`), which authenticates via Bitwarden SSH Agent directly.
   - **Commands & jobs**: Reuse or create a named remote session (`rex -S <label> ls --json`, `rex -S <label> new <name> --json`), execute via `run -s <session> --focus=false [--keep-open] [--wait] --json -- sh -c '...'`, and inspect via `capture -s <session> -b <block> --trim` and `block call -s <session> -b <block> process`.
   - **File transfer**: Use `rex cp [-r] <src> <label>:<dst>` (atomic transfer; ensure the remote host has an active session first). When invoking `rex.exe cp` from WSL, convert local WSL paths with `wslpath -w`.
   - **Port / socket forwarding**: Use `rex -S <label> forward open --url-only <block|port>` or `forward new -L ...` (supports TCP ports and remote Unix sockets).
3. **Unregistered host with direct `~/.ssh/config` alias** (not rewritten to Qizhi bastion `10.0.1.115`): Try `rex -S ssh://<alias>` (or `rex.exe -S ssh://<alias>`). If Rex is not installed on that Linux host, fall back to `ssh <alias>` (ask the user before running `rex server install`).
4. **Qizhi bastion fallback**: Only when no Rex host reaches a server behind `10.0.1.115`, fall back to `qizhi <ip> [command]`.

### 2. Local Tool Invocation & Long-Running / Interactive Work

- Short, synchronous one-shot commands (`git`, `rg`, `jq`, quick checks) stay in the native shell tool.
- Do **not** launch **dev servers, file watchers, builds/tests >30s, log tails, multi-service debugging, or interactive CLIs/TUIs** (`lazygit`, REPLs, DB shells) as detached `nohup ... &` jobs in an ephemeral shell.
- When `$REX_BLOCK` is unset (such as inside T3 Code), route them to a persistent session on the local WSL `rex` server named after the repo (`<repo-slug>`) or `t3-workbench` (check `rex ls --json`; create once with `rex new <name> -c "$PWD" --json` if absent):
  - Start in a background tab: `rex window new <Task> -s <session> -c "$PWD" --focus=false --json ...` (or `rex run -s <session> --label <Task> --focus=false ...`).
  - Read output and exit status with `rex capture -s <session> -b <block> --trim` and `rex block call -s <session> -b <block> process`; steer or stop with `rex send` / `rex send-key -b <block> ctrl+c`.

### 3. Opening Links & Files on the Host Desktop

- To open a URL, local file, or CLI OAuth login on the user's desktop from WSL or a remote terminal, prefer `rex open <target>` (or `BROWSER='rex open'`) over `xdg-open`. If the client reports *Remote Control* is off, relay that message verbatim without modifying client settings.
