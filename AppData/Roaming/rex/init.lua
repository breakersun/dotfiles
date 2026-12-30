local P = "ctrl+b" -- tmux-style leader/prefix

-- Unbind original defaults replaced by ctrl+b leader bindings
rex.unbind("ctrl+shift+t")    -- client.tab.new
rex.unbind("ctrl+shift+]")    -- client.tab.next
rex.unbind("ctrl+shift+[")    -- client.tab.previous
for i = 1, 9 do
  rex.unbind("ctrl+shift+" .. i) -- client.tab.goto
end
rex.unbind("ctrl+shift+m")    -- pane.copy_mode.enter
rex.unbind("ctrl+shift+enter") -- pane.zoom
rex.unbind("ctrl+shift+n")    -- session.new
for _, dir in ipairs({ "left", "down", "up", "right" }) do
  rex.unbind("alt+shift+" .. dir) -- pane.move.*
end
rex.unbind("f1")              -- client.about (free F1 for TUIs like yazi)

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

-- Shared helpers for terminal CWD detection and WSL <-> Windows path conversion.
local function foreground(ctx)
  if not (ctx.session_id and ctx.block_id) then return nil end
  local p = rex.call("com.superlogical.terminal.process", {
    session_id = ctx.session_id,
    block_id = ctx.block_id,
  })
  return p and p.foreground
end

local function pane_cwd(ctx)
  if not (ctx.session_id and ctx.block_id) then return nil end
  local ok, r = pcall(rex.call, "com.superlogical.terminal.pwd", {
    session_id = ctx.session_id,
    block_id = ctx.block_id,
  })
  local p = ok and r and r.pwd
  if p and p ~= "" then
    -- Strip file://hostname prefix if OSC 7 sent a file URL
    p = p:gsub("^file://[^/]*", "")
    if p:match("^/[A-Za-z]:") then p = p:sub(2) end
    return p
  end
  local fg = foreground(ctx)
  return fg and fg.cwd
end

-- Convert /mnt/<drive>/... -> <DRIVE>:\... (returns nil for native Linux paths like /home/leo).
local function to_win_path(dir)
  if not dir or dir == "" then return nil end
  if dir:match("^[A-Za-z]:[\\/]") then
    return dir:gsub("/", "\\")
  end
  local drive, rest = dir:match("^/mnt/([A-Za-z])(/.*)$")
  if drive then
    return drive:upper() .. ":" .. rest:gsub("/", "\\")
  end
  local drive_only = dir:match("^/mnt/([A-Za-z])$")
  if drive_only then
    return drive_only:upper() .. ":\\"
  end
  return nil
end

local function shell_options(picked, dir)
  if picked.id == "wsl" then
    if dir and (dir:sub(1, 1) == "/" or dir:sub(1, 1) == "~") then
      return { command = { "wsl.exe", "--cd", dir } }
    end
    return { command = picked.cmd, cwd = to_win_path(dir) }
  end
  local win_dir = to_win_path(dir)
  local opts = { command = picked.cmd, cwd = win_dir }
  if picked.id == "gitbash" and win_dir then
    -- Keep Git Bash login shell (-l) in cwd instead of jumping to $HOME
    opts.env = { CHERE_INVOKING = "1" }
  end
  return opts
end

-- New tab with shell picker (follows focused pane's CWD across WSL & Windows shells)
local SHELLS = {
  { id = "wsl",        title = "󰕈  WSL",                subtitle = "wsl.exe",        icon = "terminal", cmd = { "wsl.exe" } },
  { id = "cmd",        title = "󰆍  Command Prompt",     subtitle = "cmd.exe",        icon = "terminal", cmd = { "cmd.exe" } },
  { id = "pwsh",       title = "󰨊  PowerShell 7",       subtitle = "pwsh.exe",       icon = "terminal", cmd = { "pwsh.exe" } },
  { id = "powershell", title = "󰍲  Windows PowerShell", subtitle = "powershell.exe", icon = "terminal", cmd = { "powershell.exe" } },
  { id = "gitbash",    title = "󰊢  Git Bash",           subtitle = "bash.exe -l",    icon = "terminal", cmd = { "C:\\Program Files\\Git\\bin\\bash.exe", "-l" } },
}

-- Helper: build native Linux options for remote Rex hosts (e.g. wsl, tencent-cloud).
local REMOTE_TOOL_PATH = "/opt/homebrew/bin:/home/linuxbrew/.linuxbrew/bin:$HOME/.linuxbrew/bin:$HOME/.local/bin:$HOME/.cargo/bin:/usr/local/bin:/usr/bin:/bin"

local TOOL_INSTALL_META = {
  lazygit = {
    brew = "lazygit",
    hint = "brew install lazygit  # or: sudo apt install lazygit / https://github.com/jesseduffield/lazygit",
  },
  yazi = {
    brew = "yazi",
    hint = "brew install yazi  # or: cargo install --locked yazi-fm yazi-cli",
  },
  lazydocker = {
    brew = "lazydocker",
    hint = "brew install lazydocker  # or: https://github.com/jesseduffield/lazydocker",
  },
  ["cc-switch"] = {
    hint = "brew install cc-switch-cli  # or: https://github.com/SaladDay/cc-switch-cli",
  },
  ok = {
    hint = "brew install openkeyring/oak-keyring/ok  # or: https://github.com/OpenKeyring/oak-keyring",
  },
}

local function sh_quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function remote_shell_options(dir)
  local opts = {}
  if dir and dir ~= "" then opts.cwd = dir end
  return opts
end

-- Build a bash script that sets PATH (with $HOME expanded and $PATH quoted so
-- Windows entries with spaces are never word-split), applies optional hooks,
-- and guards against missing binaries instead of flashing the pane shut.
local function wsl_tool_script(bin, extra)
  local meta = TOOL_INSTALL_META[bin] or {}
  local qbin = sh_quote(bin)
  local parts = {
    'export PATH="' .. REMOTE_TOOL_PATH .. ':$PATH"',
  }
  if extra and extra.x11_clipboard then
    table.insert(parts, "[ -S /tmp/.X11-unix/X0 ] && export DISPLAY=${DISPLAY:-:0}")
  end
  table.insert(parts, "if ! command -v " .. qbin .. " >/dev/null 2>&1; then")
  table.insert(parts, "  host=$(hostname 2>/dev/null || echo remote)")
  table.insert(parts, '  printf "\'%s\' is not installed on %s.\\n" ' .. qbin .. ' "$host"')
  if meta.hint then
    table.insert(parts, '  printf "Install: %s\\n\\n" ' .. sh_quote(meta.hint))
  else
    table.insert(parts, '  printf "\\n"')
  end
  table.insert(parts, "  read -r -t 0.05 -n 1000 -s _ 2>/dev/null || true")
  if meta.brew then
    local qpkg = sh_quote(meta.brew)
    table.insert(parts, "  if command -v brew >/dev/null 2>&1; then")
    table.insert(parts, '    printf "Install now with Homebrew (brew install %s)? [y/N] (or [s] for shell): " ' .. qpkg)
    table.insert(parts, "    read -r -n 1 ans || true")
    table.insert(parts, '    printf "\\n"')
    table.insert(parts, '    case "$ans" in')
    table.insert(parts, "      y|Y)")
    table.insert(parts, "        if brew install " .. qpkg .. " && command -v " .. qbin .. " >/dev/null 2>&1; then")
    table.insert(parts, "          exec " .. qbin)
    table.insert(parts, "        fi")
    table.insert(parts, '        printf "\\nInstall failed or binary not in PATH. Press any key to close..."')
    table.insert(parts, "        read -r -t 0.05 -n 1000 -s _ 2>/dev/null || true")
    table.insert(parts, "        read -r -s -n 1 _ || true")
    table.insert(parts, "        ;;")
    table.insert(parts, "      s|S)")
    table.insert(parts, '        exec "${SHELL:-bash}" -l')
    table.insert(parts, "        ;;")
    table.insert(parts, "    esac")
    table.insert(parts, "    exit 1")
    table.insert(parts, "  fi")
  end
  table.insert(parts, '  printf "Press [s] to open shell, or any other key to close..."')
  table.insert(parts, "  read -r -n 1 ans || true")
  table.insert(parts, '  printf "\\n"')
  table.insert(parts, '  case "$ans" in s|S) exec "${SHELL:-bash}" -l ;; esac')
  table.insert(parts, "  exit 1")
  table.insert(parts, "fi")
  table.insert(parts, "exec " .. qbin)
  return table.concat(parts, "\n")
end

local function remote_tool_options(bin, dir)
  local opts = {
    command = { "bash", "-lc", wsl_tool_script(bin) },
  }
  if dir and dir ~= "" then opts.cwd = dir end
  return opts
end

rex.action({
  name = "new_tab_shell",
  title = "New Tab (choose shell)...",
  keywords = "tab window shell wsl pwsh powershell cmd bash",
  run = function(ctx)
    if not ctx.session_id then return end
    local dir = pane_cwd(ctx)
    local opts
    if ctx.server ~= nil then
      opts = remote_shell_options(dir)
    else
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
      opts = shell_options(picked, dir)
    end
    local name = rex.ui.input({
      title = "New Tab Name",
      placeholder = "Tab name (empty for default)",
      confirm = "Create",
    })
    if name == nil then return end
    name = name:match("^%s*(.-)%s*$")
    local req = {
      session_id = ctx.session_id,
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          options = opts,
        },
      },
    }
    if name ~= "" then req.window_label = name end
    rex.call("session.new_window", req)
    rex.client.queue("client.tab.goto", { index = -1 })
  end,
})

-- Close current session with confirmation (undoable via ctrl+alt+t).
rex.action({
  name = "session_close_current",
  title = "Close Current Session...",
  keywords = "session close destroy kill",
  run = function(ctx)
    if not ctx.session_id then return end
    local view = rex.call("session.view", { session_id = ctx.session_id })
    local label = (view and view.label) or ctx.session_id
    local choice = rex.ui.pick({
      title = 'Close session "' .. label .. '"?',
      placeholder = "Enter to confirm, Esc to cancel",
      confirm = "Choose",
      items = {
        { id = "yes", title = "Yes, close session", subtitle = "Undoable with ctrl+alt+t" },
        { id = "no",  title = "No, keep it" },
      },
    })
    if choice ~= "yes" then return end
    local list = rex.call("session.list", {})
    for _, s in ipairs((list and list.sessions) or {}) do
      if s.session_id ~= ctx.session_id then
        rex.client.queue("session.select", { session_id = s.session_id })
        break
      end
    end
    rex.call("session.destroy", { session_id = ctx.session_id, undoable = true })
  end,
})

-- Rename current session via command palette input.
rex.action({
  name = "session_rename_current",
  title = "Rename Current Session...",
  keywords = "session rename label",
  run = function(ctx)
    if not ctx.session_id then return end
    local view = rex.call("session.view", { session_id = ctx.session_id })
    local current = (view and view.label) or ""
    local name = rex.ui.input({
      title = "Rename Session",
      placeholder = "New session name (empty restores default)",
      value = current,
      confirm = "Rename",
    })
    if name == nil then return end
    rex.call("session.set_label", { session_id = ctx.session_id, label = name })
  end,
})

-- Create a new session with an optional name via command palette input.
rex.action({
  name = "session_new_named",
  title = "New Session (named)...",
  keywords = "session new create name",
  run = function(ctx)
    local name = rex.ui.input({
      title = "New Session",
      placeholder = "Session name (empty for auto-name)",
      confirm = "Create",
    })
    if name == nil then return end
    name = name:match("^%s*(.-)%s*$")
    local opts = (ctx and ctx.server ~= nil) and {} or { command = { "wsl.exe" } }
    local req = {
      initial_windows = {
        {
          layout = {
            block = {
              flavor = "com.superlogical.terminal.shell",
              options = opts,
            },
          },
        },
      },
    }
    if name ~= "" then req.label = name end
    local r = rex.call("session.create", req)
    if r and r.session_id then
      rex.client.queue("session.select", { session_id = r.session_id })
    end
  end,
})

-- Scratch terminal: one persistent floating WSL shell per session.
-- First press opens it in the focused pane's CWD; pressing again minimizes it
-- (keeping the shell running) and returns focus; pressing again shows it.
local SCRATCH = "scratch"
local scratch_return = {}

local function first_block(node)
  while node and node.split do
    node = node.split.before
  end
  return node and node.block_id
end

local function find_scratch(session_id)
  local view = rex.call("session.view", { session_id = session_id })
  for _, w in ipairs((view and view.windows) or {}) do
    for _, layer in ipairs(w.layers or {}) do
      if layer.kind == "floating" then
        for _, b in ipairs(layer.blocks or {}) do
          if b.label == SCRATCH then
            return layer, b.block_id, w
          end
        end
      end
    end
  end
end

rex.action({
  name = "scratch",
  title = "Scratch Terminal (toggle)",
  keywords = "scratch floating popup terminal shell",
  run = function(ctx)
    local sid = ctx.session_id
    if not sid then return end
    local layer, block, window = find_scratch(sid)
    if not layer then
      local dir = pane_cwd(ctx)
      local opts
      if ctx.server ~= nil then
        opts = remote_shell_options(dir)
      else
        local items = {}
        for _, s in ipairs(SHELLS) do
          table.insert(items, { id = s.id, title = s.title, subtitle = s.subtitle, icon = s.icon })
        end
        local choice = rex.ui.pick({
          title = "Scratch Terminal - Choose Shell",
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
        opts = shell_options(picked, dir)
      end
      scratch_return[sid] = ctx.block_id
      return rex.call("session.new_layer", {
        session_id = sid,
        bounds = { 0.1, 0.1, 0.8, 0.8 },
        focus = true,
        layout = {
          block = {
            flavor = "com.superlogical.terminal.shell",
            label = SCRATCH,
            options = opts,
          },
        },
      })
    end
    if layer.state == "minimized" or ctx.block_id ~= block then
      if ctx.block_id ~= block then scratch_return[sid] = ctx.block_id end
      return rex.call("session.set_layer_state", {
        session_id = sid,
        layer_id = layer.layer_id,
        state = "normal",
        focus = true,
      })
    end
    rex.call("session.set_layer_state", {
      session_id = sid,
      layer_id = layer.layer_id,
      state = "minimized",
    })
    local back = scratch_return[sid]
    if not back then
      local tiled = window and window.layers and window.layers[1]
      back = tiled and tiled.layout and first_block(tiled.layout)
    end
    if back then
      rex.call("session.focus_block", { session_id = sid, block_id = back })
    end
  end,
})

-- Floating lazygit in the focused pane's directory (WSL or Windows).
-- Closes automatically when lazygit quits.
rex.action({
  name = "lazygit",
  title = "Lazygit",
  keywords = "git lazygit floating popup",
  args = { cwd = "string?" },
  run = function(ctx, args)
    if not ctx.session_id then return end
    local dir = args.cwd or pane_cwd(ctx)
    local opts
    if ctx.server ~= nil then
      opts = remote_tool_options("lazygit", dir)
    elseif dir and (dir:sub(1, 1) == "/" or dir:sub(1, 1) == "~") then
      opts = { command = { "wsl.exe", "--cd", dir, "--", "/home/linuxbrew/.linuxbrew/bin/lazygit" } }
    else
      opts = { command = { "lazygit.exe" }, cwd = dir }
    end
    return rex.call("session.new_layer", {
      session_id = ctx.session_id,
      bounds = { 0.05, 0.05, 0.9, 0.9 },
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = "lazygit",
          options = opts,
        },
      },
    })
  end,
})

-- Floating yazi file manager in the focused pane's directory (WSL or Windows).
-- Closes automatically when yazi quits.
rex.action({
  name = "yazi",
  title = "Yazi",
  keywords = "yazi file manager explorer floating popup",
  args = { cwd = "string?" },
  run = function(ctx, args)
    if not ctx.session_id then return end
    local dir = args.cwd or pane_cwd(ctx)
    local opts
    if ctx.server ~= nil then
      opts = remote_tool_options("yazi", dir)
    elseif dir and (dir:sub(1, 1) == "/" or dir:sub(1, 1) == "~") then
      opts = { command = { "wsl.exe", "--cd", dir, "--", "/home/linuxbrew/.linuxbrew/bin/yazi" } }
    else
      opts = { command = { "yazi.exe" }, cwd = dir }
    end
    return rex.call("session.new_layer", {
      session_id = ctx.session_id,
      bounds = { 0.05, 0.05, 0.9, 0.9 },
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = "yazi",
          options = opts,
        },
      },
    })
  end,
})

-- Floating WSL tools reachable from the Command Palette only (no keybindings).
-- Each closes automatically when the tool quits. lazydocker follows the focused
-- pane's directory; cc-switch and ok start in the WSL home directory.
-- In a WSL-server session the tool runs on that server; in a local Windows
-- session it runs through wsl.exe (Docker is native to WSL here, so lazydocker
-- has no Windows fallback).
local FLOATING_TOOLS = {
  {
    name = "lazydocker",
    title = "Lazydocker",
    label = "lazydocker",
    bin = "lazydocker",
    keywords = "docker compose container lazydocker floating popup",
    args = { cwd = "string?" },
    inherit_cwd = true,
  },
  {
    name = "cc_switch",
    title = "CC-Switch",
    label = "cc-switch",
    bin = "cc-switch",
    keywords = "cc-switch provider claude codex gemini opencode mcp quota floating popup",
    inherit_cwd = false,
  },
  {
    name = "oak_keyring",
    title = "Oak Keyring / ok",
    label = "ok",
    bin = "ok",
    keywords = "ok oak keyring password secret vault manager floating popup",
    inherit_cwd = false,
    x11_clipboard = true,
  },
}

for _, tool in ipairs(FLOATING_TOOLS) do
  rex.action({
    name = tool.name,
    title = tool.title,
    keywords = tool.keywords,
    args = tool.args,
    run = function(ctx, args)
      if not ctx.session_id then return end
      local dir
      if tool.inherit_cwd then
        dir = (args and args.cwd) or pane_cwd(ctx)
      end
      -- wsl.exe -e hands the script over as one argument. With `--` WSL's
      -- default shell re-parses it and word-splits $PATH entries with spaces.
      local script = wsl_tool_script(tool.bin, tool)
      local command
      if ctx.server ~= nil then
        command = { "bash", "-lc", script }
      elseif dir and dir ~= "" then
        command = { "wsl.exe", "--cd", dir, "-e", "bash", "-lc", script }
      else
        command = { "wsl.exe", "-e", "bash", "-lc", script }
      end
      local opts = { command = command }
      if ctx.server ~= nil and dir and dir ~= "" then opts.cwd = dir end
      return rex.call("session.new_layer", {
        session_id = ctx.session_id,
        bounds = { 0.05, 0.05, 0.9, 0.9 },
        focus = true,
        layout = {
          block = {
            flavor = "com.superlogical.terminal.shell",
            label = tool.label,
            options = opts,
          },
        },
      })
    end,
  })
end

-- Tiled/floating pane minimize (`leader->m`) and current-tab pane picker (`ctrl+;`):
-- Minimize on a tiled pane saves its split slot in `minimized_dock`, floats it,
-- and minimizes its layer (native minimized-pane indicator; keeps process running).
-- Minimize on a non-scratch floating pane minimizes it without setting `minimized_dock`.
-- Pane Picker (`ctrl+;`) lists all panes in the current tab (excluding `scratch`):
--   - tiled / visible float -> focus
--   - minimized from tiled  -> re-dock to previous slot (or dwindle) & focus
--   - minimized from float  -> unminimize as float & focus
local minimized_dock = {} -- [block_id] = { anchor, direction, side, ratio }

local function find_active_window(view, block_id)
  if not (view and view.windows) then return nil end
  if view.active_window_id then
    for _, w in ipairs(view.windows) do
      if w.window_id == view.active_window_id then
        return w
      end
    end
  end
  if block_id then
    for _, w in ipairs(view.windows) do
      for _, layer in ipairs(w.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == block_id then
            return w
          end
        end
      end
    end
  end
  return view.windows[1]
end

local function find_tiled_layer(window)
  if not window then return nil end
  for _, layer in ipairs(window.layers or {}) do
    if layer.kind == "tiled" then
      return layer
    end
  end
  return nil
end

local function find_split_slot(node, block_id)
  if not (node and node.split) then return nil end
  local s = node.split
  if s.before and s.before.block_id == block_id then
    return {
      anchor = first_block(s.after),
      direction = s.direction,
      side = "before",
      ratio = s.ratio,
    }
  end
  if s.after and s.after.block_id == block_id then
    return {
      anchor = first_block(s.before),
      direction = s.direction,
      side = "after",
      ratio = s.ratio,
    }
  end
  return find_split_slot(s.before, block_id) or find_split_slot(s.after, block_id)
end

local function layer_has_block(layer, block_id)
  if not (layer and block_id) then return false end
  for _, b in ipairs(layer.blocks or {}) do
    if b.block_id == block_id then return true end
  end
  return false
end

local function redock_block(session_id, window, target_id, focus_block_id)
  local tiled = find_tiled_layer(window)
  if not tiled then return false end

  local saved = minimized_dock[target_id]
  local anchor, dir, side, ratio
  if saved and saved.anchor and layer_has_block(tiled, saved.anchor) then
    anchor = saved.anchor
    dir = saved.direction or "horizontal"
    side = saved.side or "after"
    ratio = saved.ratio
  else
    if focus_block_id and layer_has_block(tiled, focus_block_id) then
      anchor = focus_block_id
    else
      anchor = tiled.layout and first_block(tiled.layout)
    end
    local pdir = anchor and tiled.layout and parent_split_dir(tiled.layout, anchor, nil)
    dir = (pdir == "horizontal") and "vertical" or "horizontal"
    side = "after"
  end

  if not anchor then return false end

  local req = {
    session_id = session_id,
    block_id = target_id,
    anchor_block_id = anchor,
    direction = dir,
    side = side,
  }
  if type(ratio) == "number" and ratio > 0 and ratio < 1 then
    req.ratio = ratio
  end
  rex.call("session.move_block", req)
  minimized_dock[target_id] = nil
  rex.call("session.focus_block", {
    session_id = session_id,
    block_id = target_id,
  })
  return true
end

rex.action({
  name = "pane_minimize",
  title = "Minimize Pane (native indicator)",
  keywords = "pane minimize hide float background",
  run = function(ctx)
    if not (ctx.session_id and ctx.block_id) then return end
    local view = rex.call("session.view", { session_id = ctx.session_id })
    local w = find_active_window(view, ctx.block_id)
    if not w then return end

    for _, layer in ipairs(w.layers or {}) do
      local blocks = layer.blocks or {}
      local found = false
      local found_block
      local fallback
      for _, b in ipairs(blocks) do
        if b.block_id == ctx.block_id then
          found = true
          found_block = b
        elseif not fallback then
          fallback = b.block_id
        end
      end

      if found then
        if layer.kind == "tiled" then
          if #blocks <= 1 then return end
          local slot = layer.layout and find_split_slot(layer.layout, ctx.block_id)
          minimized_dock[ctx.block_id] = slot or { direction = "horizontal", side = "after" }
          local f = rex.call("session.float_block", {
            session_id = ctx.session_id,
            block_id = ctx.block_id,
            bounds = { 0.1, 0.1, 0.8, 0.8 },
          })
          if f and f.layer_id then
            rex.call("session.set_layer_state", {
              session_id = ctx.session_id,
              layer_id = f.layer_id,
              state = "minimized",
            })
          end
          if fallback then
            rex.call("session.focus_block", {
              session_id = ctx.session_id,
              block_id = fallback,
            })
          end
          return
        elseif layer.kind == "floating" then
          if found_block and found_block.label == SCRATCH then return end
          minimized_dock[ctx.block_id] = nil
          rex.call("session.set_layer_state", {
            session_id = ctx.session_id,
            layer_id = layer.layer_id,
            state = "minimized",
          })
          local tiled = find_tiled_layer(w)
          local back = tiled and tiled.layout and first_block(tiled.layout)
          if back then
            rex.call("session.focus_block", {
              session_id = ctx.session_id,
              block_id = back,
            })
          end
          return
        end
      end
    end
  end,
})

rex.action({
  name = "pane_picker",
  title = "Pick Pane (current tab)...",
  keywords = "pane block picker switch restore focus minimize dock float",
  run = function(ctx)
    if not ctx.session_id then return end
    local view = rex.call("session.view", { session_id = ctx.session_id })
    local w = find_active_window(view, ctx.block_id)
    if not w then return end

    local active_id = ctx.block_id or w.focused_block_id
    local entries = {}
    local by_id = {}

    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if not (layer.kind == "floating" and b.label == SCRATCH) then
          local is_active = (b.block_id == active_id)
          local is_min = (layer.kind == "floating" and layer.state == "minimized")
          local will_dock = is_min and (minimized_dock[b.block_id] ~= nil)

          local badge
          if is_min then
            badge = will_dock and "[min -> dock]" or "[min -> float]"
          elseif layer.kind == "floating" then
            badge = is_active and "[float · active]" or "[float]"
          else
            badge = is_active and "[active]" or "[tiled]"
          end

          local ok_t, tr = pcall(rex.call, "com.superlogical.terminal.title", {
            session_id = ctx.session_id,
            block_id = b.block_id,
          })
          local ok_p, pr = pcall(rex.call, "com.superlogical.terminal.pwd", {
            session_id = ctx.session_id,
            block_id = b.block_id,
          })
          local name = (b.label and b.label ~= "" and b.label)
            or (ok_t and tr and tr.title and tr.title ~= "" and tr.title)
            or b.block_id
          local sub = ok_p and pr and pr.pwd
          if sub then sub = sub:gsub("^file://[^/]*", "") end

          local entry = {
            block_id = b.block_id,
            layer_id = layer.layer_id,
            is_active = is_active,
            is_min = is_min,
            will_dock = will_dock,
            item = {
              id = b.block_id,
              title = name .. "  " .. badge,
              subtitle = sub,
              icon = "terminal",
            },
          }
          table.insert(entries, entry)
          by_id[b.block_id] = entry
        end
      end
    end
    if #entries == 0 then return end

    -- Put non-active panes first and the currently active pane last
    local items = {}
    for _, e in ipairs(entries) do
      if not e.is_active then table.insert(items, e.item) end
    end
    for _, e in ipairs(entries) do
      if e.is_active then table.insert(items, e.item) end
    end

    local choice = rex.ui.pick({
      title = "Pick Pane",
      placeholder = "Filter pane in current tab...",
      confirm = "Select",
      items = items,
    })
    if type(choice) ~= "string" then return end

    local target = by_id[choice]
    if not target then return end

    if target.is_min then
      if target.will_dock then
        redock_block(ctx.session_id, w, target.block_id, active_id)
      else
        rex.call("session.set_layer_state", {
          session_id = ctx.session_id,
          layer_id = target.layer_id,
          state = "normal",
          focus = true,
        })
      end
    else
      rex.call("session.focus_block", {
        session_id = ctx.session_id,
        block_id = target.block_id,
      })
    end
  end,
})

-- Agent Quick-Open Palette (ctrl+b -> a):
-- Pick an installed coding agent, choose where to open it (split / tab / float),
-- and launch it in a WSL login shell in the focused pane's CWD.
local AGENTS = {
  { id = "agy",      name = "Antigravity", title = "󰚩  Antigravity", subtitle = "agy --dangerously-skip-permissions",    cmd = "agy --dangerously-skip-permissions" },
  { id = "claude",   name = "Claude Code", title = "󰧑  Claude Code", subtitle = "claude --dangerously-skip-permissions", cmd = "claude --dangerously-skip-permissions" },
  { id = "codex",    name = "Codex",       title = "󰘦  Codex",       subtitle = "codex --yolo",                          cmd = "codex --yolo" },
  { id = "pi",       name = "Pi",          title = "󰏿  Pi",          subtitle = "pi --approve",                          cmd = "pi --approve" },
  { id = "opencode", name = "OpenCode",    title = "󰆍  OpenCode",    subtitle = "opencode --auto",                       cmd = "opencode --auto" },
  { id = "copilot",  name = "Copilot",     title = "  Copilot",     subtitle = "copilot --yolo",                        cmd = "copilot --yolo" },
  { id = "gemini",   name = "Gemini CLI",  title = "󰫢  Gemini CLI",  subtitle = "gemini --yolo --skip-trust",            cmd = "gemini --yolo --skip-trust" },
}

rex.action({
  name = "agent_palette",
  title = "Launch Agent...",
  keywords = "agent ai claude codex agy pi opencode copilot gemini launch",
  run = function(ctx)
    if not ctx.session_id then return end
    local dir = pane_cwd(ctx)

    local agent_items = {}
    for _, a in ipairs(AGENTS) do
      table.insert(agent_items, { id = a.id, title = a.title, subtitle = a.subtitle, icon = "terminal" })
    end
    local agent_id = rex.ui.pick({
      title = "Launch Agent",
      placeholder = "Filter agent...",
      confirm = "Select",
      items = agent_items,
    })
    if type(agent_id) ~= "string" then return end

    local picked
    for _, a in ipairs(AGENTS) do
      if a.id == agent_id then picked = a; break end
    end
    if not picked then return end

    local where = rex.ui.pick({
      title = "Open " .. picked.name .. " in...",
      placeholder = "Enter for split, or pick tab / float",
      confirm = "Open",
      items = {
        { id = "split", title = "Split pane",     subtitle = "dwindle auto-split beside current pane" },
        { id = "tab",   title = "New tab",        subtitle = "dedicated tab in current session" },
        { id = "float", title = "Floating popup", subtitle = "90% centered floating layer" },
      },
    })
    if type(where) ~= "string" then return end

    local opts
    if ctx.server ~= nil then
      opts = remote_shell_options(dir)
    else
      opts = shell_options({ id = "wsl", cmd = { "wsl.exe" } }, dir)
    end
    -- Leading space keeps the launch command out of shell history
    opts.initial_input = " " .. picked.cmd .. "\n"

    if where == "tab" then
      rex.call("session.new_window", {
        session_id = ctx.session_id,
        window_label = picked.name,
        focus = true,
        layout = {
          block = {
            flavor = "com.superlogical.terminal.shell",
            label = picked.id,
            options = opts,
          },
        },
      })
      rex.client.queue("client.tab.goto", { index = -1 })
    elseif where == "float" then
      rex.call("session.new_layer", {
        session_id = ctx.session_id,
        bounds = { 0.05, 0.05, 0.9, 0.9 },
        focus = true,
        layout = {
          block = {
            flavor = "com.superlogical.terminal.shell",
            label = picked.id,
            options = opts,
          },
        },
      })
    else
      if not ctx.block_id then return end
      local dir_split = "horizontal"
      local view = rex.call("session.view", { session_id = ctx.session_id })
      for _, w in ipairs((view and view.windows) or {}) do
        for _, layer in ipairs(w.layers or {}) do
          if layer.kind == "tiled" and layer.layout then
            local pdir = parent_split_dir(layer.layout, ctx.block_id, nil)
            if pdir then
              dir_split = (pdir == "horizontal") and "vertical" or "horizontal"
              break
            end
          end
        end
      end
      local b = rex.call("session.new_block", {
        session_id = ctx.session_id,
        flavor = "com.superlogical.terminal.shell",
        label = picked.id,
        options = opts,
      })
      if b and b.block_id then
        rex.call("session.move_block", {
          session_id = ctx.session_id,
          block_id = b.block_id,
          anchor_block_id = ctx.block_id,
          direction = dir_split,
          side = "after",
        })
        rex.call("session.focus_block", {
          session_id = ctx.session_id,
          block_id = b.block_id,
        })
      end
    end
  end,
})

-- Toggle between the two most recently used tabs in the current session (ctrl+tab).
-- Keeps a per-session pair in memory so repeated presses cleanly flip A <-> B;
-- switching to any other tab starts a new pair via Rex's focus_history.reverse.
local tab_mru_pair = {} -- [session_id] = { window_a, window_b }

local function tab_server_api(ctx)
  if ctx.server and rex.server then
    local ok, api = pcall(rex.server, ctx.server)
    if ok and api then return api end
  end
  return rex
end

local function window_index(view, window_id)
  if not (view and window_id) then return nil end
  for i, w in ipairs(view.windows or {}) do
    if w.window_id == window_id then return i end
  end
  return nil
end

rex.action({
  name = "tab_last",
  title = "Switch to Last Tab (current session)",
  keywords = "tab window last recent mru alternate toggle previous",
  run = function(ctx)
    if not ctx.session_id then return end
    local api = tab_server_api(ctx)
    local view = api.call("session.view", { session_id = ctx.session_id })
    local cur = view and view.active_window_id
    if not cur then return end

    local pair = tab_mru_pair[ctx.session_id]
    local target
    if pair then
      if cur == pair[1] and window_index(view, pair[2]) then
        target = pair[2]
      elseif cur == pair[2] and window_index(view, pair[1]) then
        target = pair[1]
      end
    end

    if target then
      local idx = window_index(view, target)
      api.call("session.focus_window", {
        session_id = ctx.session_id,
        window_id = target,
      })
      if idx then rex.client.queue("client.tab.goto", { index = idx }) end
      return
    end

    local res = api.call("focus_history.reverse", {
      session_id = ctx.session_id,
      not_window_id = cur,
    })
    if res and res.reversed and res.window_id then
      tab_mru_pair[ctx.session_id] = { cur, res.window_id }
      local idx = window_index(view, res.window_id)
      if idx then rex.client.queue("client.tab.goto", { index = idx }) end
    end
  end,
})

-- ============================================================================
-- Prefix (ctrl+b) bindings
-- ============================================================================

-- Send literal ctrl+b to programs that use it (tmux: bind C-b send-prefix)
rex.bind(P .. ">ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- Config & UI
-- rex.bind(P .. ">shift+r", "client.config.reload")
rex.bind(P .. ">b", "client.sidebar.toggle")

-- Tabs (tmux windows)
rex.bind("ctrl+tab", "tab_last")                                     -- toggle last two tabs in current session
rex.bind(P .. ">c", "new_tab_shell")                                 -- new-window (pick shell + name)
rex.bind(P .. ">]", "client.tab.next")                               -- next-window
rex.bind(P .. ">[", "client.tab.previous")                           -- previous-window
rex.bind(P .. ">r", "client.tab.rename")                             -- rename-window
-- rex.bind(P .. ">shift+7", "client.tab.close")                     -- &  kill-window
for i = 1, 9 do
  rex.bind(P .. ">" .. i, "client.tab.goto", { index = i })          -- 1..9 -> tab 1..9
end
rex.bind(P .. ">0", "client.tab.goto", { index = 10 })               -- 0 -> tab 10

-- Panes
rex.bind(P .. ">enter", "pane_split_auto")                           -- dwindle auto-split (right/down)
rex.bind(P .. ">x", "pane.close")                                    -- close current pane
rex.bind("ctrl+/", "scratch")                                        -- toggle floating scratch shell (no leader)
rex.bind(P .. ">g", "lazygit")                                       -- floating lazygit in pane CWD
rex.bind(P .. ">y", "yazi")                                          -- floating yazi in pane CWD
rex.bind(P .. ">a", "agent_palette")                                 -- agent quick-open palette
rex.bind(P .. ">d", "axel_diff")                                     -- Axel diff pane for current thread
rex.bind(P .. ">m", "pane_minimize")                                 -- minimize pane to background (tiled or floating)
rex.bind("ctrl+;", "pane_picker")                                    -- pick pane in current tab (focus / restore)
rex.bind(P .. ">f", "pane.zoom")                                     -- toggle tiled / maximized pane
-- rex.bind(P .. ">o", "pane.focus_next")                               -- o  select-pane -t :.+
rex.bind(P .. ">v", "pane.copy_mode.enter")                          -- v  copy-mode
rex.bind(P .. ">q", "quote_selection")                               -- q  quote selection/clipboard + comment into prompt
rex.bind("copy/q", "quote_selection", { copy_mode = true })          -- q  in copy-mode: yank selection + quote + comment (use Esc to exit)
-- ctrl+b > u  ->  fzf_url (bound in plugins/fzf-url setup below)
rex.bind(P .. ">h", "pane.focus", { direction = "left" })
rex.bind(P .. ">j", "pane.focus", { direction = "down" })
rex.bind(P .. ">k", "pane.focus", { direction = "up" })
rex.bind(P .. ">l", "pane.focus", { direction = "right" })
rex.bind(P .. ">shift+h", "pane.move.left")                          -- swap/move pane left
rex.bind(P .. ">shift+j", "pane.move.down")                          -- swap/move pane down
rex.bind(P .. ">shift+k", "pane.move.up")                            -- swap/move pane up
rex.bind(P .. ">shift+l", "pane.move.right")                         -- swap/move pane right

-- Sessions & navigation
-- rex.bind("ctrl+,", "pane.go_to")                                  -- replaced by tab_picker = super+, (and session_picker = super+') in config.ini

-- Session mode: ctrl+b -> s (one-shot, exclusive; Esc / q / ctrl+c to exit)
rex.mode("session", { exclusive = true })
rex.bind(P .. ">s", "client.mode.enter", { name = "session", once = true })
rex.bind("session/c", "session_new_named")                           -- create new session (prompt name)
rex.bind("session/x", "session_close_current")                       -- close current (confirm)
rex.bind("session/r", "session_rename_current")                      -- rename current
rex.bind("session/s", "session.switch")                              -- session switcher
rex.bind("session/[", "session.previous")                            -- previous session
rex.bind("session/]", "session.next")                                -- next session
rex.bind("session/q", "client.mode.exit")                            -- cancel
rex.bind("session/ctrl+c", "client.mode.exit")                       -- cancel

-- ============================================================================
-- Axel (WSL bridge)
-- ============================================================================
rex.action({
  name = "axel_diff",
  title = "Axel: Diff pane",
  category = "Axel",
  keywords = "axel diff review undo turn changes",
  run = function(ctx)
    if ctx.server == nil then
      error("Axel: switch to a WSL session first", 0)
    end
    local window_id = ""
    if ctx.block_id then
      local ok, described = pcall(rex.call, "session.describe_block", {
        session_id = ctx.session_id,
        block_id = ctx.block_id,
      })
      if ok and described and described.block and described.block.window_id then
        window_id = described.block.window_id
      end
    end
    local script = [[
export PATH="/home/leo/.local/bin:/home/linuxbrew/.linuxbrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
wid="$1"
pause() {
  read -r -t 0.05 -n 1000 -s _ 2>/dev/null || true
  printf '\nPress any key to close...'
  read -r -s -n 1 _ || true
}
tid=""
if [ -n "$wid" ] && [ -f "$HOME/.axel/windows/$wid" ]; then
  tid=$(tr -d '[:space:]' < "$HOME/.axel/windows/$wid")
fi
if [ -z "$tid" ]; then
  tid=$(axel thread ls --json 2>/dev/null | python3 -c 'import sys,json; ts=[x["thread"]["id"] for x in json.load(sys.stdin) if x.get("thread",{}).get("state")=="open"]; print(ts[0] if ts else "")' 2>/dev/null)
fi
if [ -z "$tid" ]; then
  echo "No open Axel thread found."
  pause
  exit 0
fi
if ! err=$(axel thread diff "$tid" --stat 2>&1); then
  printf '%s\n' "$err"
  pause
  exit 0
fi
if ! axel thread diff "$tid" --pane; then
  pause
fi
]]
    local _, err = rex.session.new_layer({
      bounds = { 0.06, 0.06, 0.88, 0.88 },
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = "Axel Diff",
          options = {
            command = { "bash", "-c", script, "axel-diff", window_id },
          },
        },
      },
    })
    if err ~= nil then
      error("axel_diff: " .. tostring(err), 0)
    end
  end,
})

-- ============================================================================
-- Remote Hosts
-- ============================================================================
dofile((os.getenv("APPDATA") or "C:\\Users\\leosu\\AppData\\Roaming") .. "\\rex\\hosts.lua")

-- ============================================================================
-- Quote Selection / Citation Action
-- ============================================================================
dofile((os.getenv("APPDATA") or "C:\\Users\\leosu\\AppData\\Roaming") .. "\\rex\\actions\\quote_selection.lua")

-- ============================================================================
-- Leaf (WSL bridge)
-- ============================================================================
dofile((os.getenv("APPDATA") or "C:\\Users\\leosu\\AppData\\Roaming") .. "\\rex\\plugins\\leaf\\init.lua").setup({
  wsl_bin = "/home/linuxbrew/.linuxbrew/bin/leaf",
  wsl_path = "/home/leo/.local/bin:/home/linuxbrew/.linuxbrew/bin:/home/leo/.cargo/bin:/usr/local/bin:/usr/bin:/bin",
})

-- ============================================================================
-- FZF URL Picker (Windows + WSL / Remote SSH)
-- ============================================================================
dofile((os.getenv("APPDATA") or "C:\\Users\\leosu\\AppData\\Roaming") .. "\\rex\\plugins\\fzf-url\\init.lua").setup({
  key = P .. ">u",
  patterns = {
    url          = true,    -- https/http/ftp/file
    osc8         = true,    -- hidden OSC 8 terminal hyperlinks
    rex_url      = true,    -- rex:// deep links
    git          = true,    -- git@host:org/repo -> https://...
    localhost    = true,    -- localhost:port / [::1]:port
    www          = true,    -- bare www.domain...
    ip           = "smart", -- "smart" | "all" | false
    gh_shorthand = false,   -- quoted 'owner/repo'
    bare_domain  = false,   -- bare domain.tld/path
  },
  extra_patterns = {
    -- { regex = [[BUG-(\d+)]], url = "http://10.84.4.67:8081/bug-view-$1.html" },
  },
})
