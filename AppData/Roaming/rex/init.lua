local P = "ctrl+b" -- tmux-style leader/prefix

-- Unbind original defaults replaced by ctrl+b leader bindings
rex.unbind("ctrl+/")          -- client.sidebar.toggle
rex.unbind("ctrl+p")          -- pane.go_to
rex.unbind("ctrl+shift+t")    -- client.tab.new
rex.unbind("ctrl+shift+]")    -- client.tab.next
rex.unbind("ctrl+shift+[")    -- client.tab.previous
rex.unbind("f2")              -- client.tab.rename
for i = 1, 9 do
  rex.unbind("ctrl+shift+" .. i) -- client.tab.goto
end
rex.unbind("ctrl+d")          -- pane.split.right
rex.unbind("ctrl+shift+d")    -- pane.split.down
rex.unbind("ctrl+]")          -- pane.focus_next
rex.unbind("ctrl+shift+m")    -- pane.copy_mode.enter

-- ============================================================================
-- Custom actions
-- ============================================================================

-- Find the immediate parent split direction of `block_id` in a tiled layout tree.
local function parent_split_dir(node, block_id, parent_dir)
  if not node then return nil end
  if not node.split then
    return node.block_id == block_id and (parent_dir or "none") or nil
  end
  return parent_split_dir(node.split.before, block_id, node.split.direction)
      or parent_split_dir(node.split.after, block_id, node.split.direction)
end

-- Dwindle/spiral auto-split: right -> down -> right -> down based on parent split.
rex.action({
  name = "pane_split_auto",
  title = "Split Pane (auto: right/down)",
  run = function(ctx)
    local dir = "right"
    if ctx.session_id and ctx.block_id then
      local view = rex.call("session.view", { session_id = ctx.session_id })
      for _, w in ipairs((view and view.windows) or {}) do
        for _, layer in ipairs(w.layers or {}) do
          if layer.kind == "tiled" and layer.layout then
            local pdir = parent_split_dir(layer.layout, ctx.block_id, nil)
            if pdir then
              dir = (pdir == "horizontal") and "down" or "right"
              break
            end
          end
        end
      end
    end
    rex.client.queue("pane.split", { direction = dir })
  end,
})

-- New tab with shell picker (ctrl+b -> C).
local SHELLS = {
  { id = "wsl",        title = "󰕈  WSL",                subtitle = "wsl.exe",        icon = "terminal", cmd = { "wsl.exe" } },
  { id = "pwsh",       title = "󰨊  PowerShell 7",       subtitle = "pwsh.exe",       icon = "terminal", cmd = { "pwsh.exe" } },
  { id = "powershell", title = "󰍲  Windows PowerShell", subtitle = "powershell.exe", icon = "terminal", cmd = { "powershell.exe" } },
  { id = "cmd",        title = "󰆍  Command Prompt",     subtitle = "cmd.exe",        icon = "terminal", cmd = { "cmd.exe" } },
  { id = "gitbash",    title = "󰊢  Git Bash",           subtitle = "bash.exe -l",    icon = "terminal", cmd = { "C:\\Program Files\\Git\\bin\\bash.exe", "-l" } },
}

rex.action({
  name = "new_tab_shell",
  title = "New Tab (choose shell)...",
  keywords = "tab window shell wsl pwsh powershell cmd bash",
  run = function(ctx)
    if not ctx.session_id then return end
    local items = {}
    for _, s in ipairs(SHELLS) do
      table.insert(items, { id = s.id, title = s.title, subtitle = s.subtitle, icon = s.icon })
    end
    local choice = rex.ui.pick({
      title = "New Tab - Choose Shell",
      placeholder = "Filter shell...",
      confirm = "Open",
      items = items,
    })
    if type(choice) ~= "string" then return end
    local picked
    for _, s in ipairs(SHELLS) do
      if s.id == choice then picked = s; break end
    end
    if not picked then return end
    rex.call("session.new_window", {
      session_id = ctx.session_id,
      window_label = picked.title,
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          options = { command = picked.cmd },
        },
      },
    })
    rex.client.queue("client.tab.goto", { index = -1 })
  end,
})

-- ============================================================================
-- Prefix (ctrl+b) bindings
-- ============================================================================

-- Send literal ctrl+b to programs that use it (tmux: bind C-b send-prefix)
rex.bind(P .. ">ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- Config & UI
rex.bind(P .. ">r", "client.config.reload")
rex.bind(P .. ">b", "client.sidebar.toggle")

-- Tabs (tmux windows)
rex.bind(P .. ">c", "client.tab.new")                                -- new-window (default: WSL)
rex.bind(P .. ">shift+c", "new_tab_shell")                           -- new-window (choose shell)
rex.bind(P .. ">]", "client.tab.next")                               -- next-window
rex.bind(P .. ">[", "client.tab.previous")                           -- previous-window
rex.bind(P .. ">,", "client.tab.rename")                             -- rename-window
rex.bind(P .. ">shift+7", "client.tab.close")                        -- &  kill-window
for i = 1, 9 do
  rex.bind(P .. ">" .. i, "client.tab.goto", { index = i })          -- 1..9 -> tab 1..9
end
rex.bind(P .. ">0", "client.tab.goto", { index = 10 })               -- 0 -> tab 10

-- Panes
rex.bind(P .. ">enter", "pane_split_auto")                           -- dwindle auto-split (right/down)
rex.bind(P .. ">o", "pane.focus_next")                               -- o  select-pane -t :.+
rex.bind(P .. ">v", "pane.copy_mode.enter")                          -- v  copy-mode
rex.bind(P .. ">h", "pane.focus", { direction = "left" })
rex.bind(P .. ">j", "pane.focus", { direction = "down" })
rex.bind(P .. ">k", "pane.focus", { direction = "up" })
rex.bind(P .. ">l", "pane.focus", { direction = "right" })
rex.bind(P .. ">shift+h", "pane.resize", { direction = "left" })
rex.bind(P .. ">shift+j", "pane.resize", { direction = "down" })
rex.bind(P .. ">shift+k", "pane.resize", { direction = "up" })
rex.bind(P .. ">shift+l", "pane.resize", { direction = "right" })

-- Sessions & navigation
rex.bind(P .. ">s", "pane.go_to")                                    -- Go to Anything
rex.bind(P .. ">w", "pane.go_to")                                    -- choose-tree
rex.bind(P .. ">shift+s", "session.switch")                          -- session switcher
rex.bind(P .. ">shift+9", "session.previous")                        -- (  switch-client -p
rex.bind(P .. ">shift+0", "session.next")                            -- )  switch-client -n
