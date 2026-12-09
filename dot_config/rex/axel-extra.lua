-- Custom Axel extensions for Rex (not overwritten by `axel rex setup`).

local AXEL = "/home/leo/.local/bin/axel"
local WINDOWS_DIR = "/home/leo/.axel/windows"
local TERMINAL = "com.superlogical.terminal.shell"

local function env_for(ctx)
  local path = os.getenv("PATH") or "/home/leo/.local/bin:/usr/local/bin:/usr/bin:/bin"
  if not path:find("/home/leo/.local/bin", 1, true) then
    path = "/home/leo/.local/bin:" .. path
  end
  return {
    PATH = path,
    REX_SESSION = ctx.session_id,
    REX_BLOCK = ctx.block_id,
  }
end

local function read_thread_for_window(window_id)
  if not window_id or window_id == "" then
    return nil
  end
  local f = io.open(WINDOWS_DIR .. "/" .. window_id, "r")
  if not f then
    return nil
  end
  local content = f:read("*a")
  f:close()
  if not content then
    return nil
  end
  local tid = content:match("^%s*(%S+)%s*$")
  return (tid and tid ~= "") and tid or nil
end

local function pick_thread(ctx)
  local r, err = rex.exec({ AXEL, "thread", "ls", "--json" }, { env = env_for(ctx), timeout = 20 })
  if r == nil then
    error("axel: " .. tostring(err))
  end
  if not r.ok then
    error("axel: " .. (r.stderr ~= "" and r.stderr or ("exit " .. tostring(r.code))))
  end
  local threads, json_err = rex.json.decode(r.stdout)
  if threads == nil then
    error("axel: " .. tostring(json_err))
  end
  local items = {}
  for _, entry in ipairs(threads) do
    local t = entry.thread
    if t and t.state == "open" then
      items[#items + 1] = { id = t.id, title = t.title, icon = "terminal" }
    end
  end
  if #items == 0 then
    error("No open Axel thread")
  end
  return rex.ui.pick { title = "Axel: Diff pane", placeholder = "Filter threads", items = items }
end

rex.action {
  name = "axel_diff",
  title = "Axel: Diff pane",
  category = "Axel",
  keywords = "diff review undo turn changes",
  run = function(ctx)
    local thread_id = nil
    if ctx.block_id then
      local described = rex.session.describe_block { block_id = ctx.block_id }
      local window_id = described and described.block and described.block.window_id
      thread_id = read_thread_for_window(window_id)
    end
    if not thread_id then
      thread_id = pick_thread(ctx)
    end
    if not thread_id then
      return
    end
    local _, err = rex.session.new_layer {
      bounds = { 0.06, 0.06, 0.88, 0.88 },
      focus = true,
      layout = {
        block = {
          flavor = TERMINAL,
          label = "Axel Diff",
          options = {
            command = {
              "bash",
              "-c",
              [[if ! err=$("$1" thread diff "$2" --stat 2>&1); then printf '%s\n' "$err"; read -r -t 0.05 -n 1000 -s _ 2>/dev/null || true; printf '\nPress any key to close...'; read -r -s -n 1 _ || true; exit 0; fi; if ! "$1" thread diff "$2" --pane; then printf '\nPress any key to close...'; read -r -s -n 1 _ || true; fi]],
              "axel-diff",
              AXEL,
              thread_id,
            },
          },
        },
      },
    }
    if err ~= nil then
      error("axel_diff: " .. tostring(err))
    end
  end,
}
