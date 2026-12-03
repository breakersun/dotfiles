-- leaf for Rex (Windows host <-> WSL bridge)
-- Adapted from `leaf rex install` (leaf 0.20.1) so Windows Rex invokes WSL's
-- `leaf` binary via `wsl.exe` without clobbering Windows PATH or POSIX paths.
--
-- Usage in %APPDATA%\rex\init.lua:
--   dofile((os.getenv("APPDATA") or "") .. "\\rex\\plugins\\leaf\\init.lua").setup({
--     wsl_bin = "/home/linuxbrew/.linuxbrew/bin/leaf",
--     wsl_path = "/home/leo/.local/bin:/home/linuxbrew/.linuxbrew/bin:/home/leo/.cargo/bin:/usr/local/bin:/usr/bin:/bin",
--   })

local M = {}

local SHELL = "com.superlogical.terminal.shell"
local TERMINAL = "com.superlogical.terminal"
local RECORD = "leaf/reader"
local DIFF_RECORD = "leaf/diff"
local ASK_KEY = "ctrl+shift+a"
local WAKE = "\27[24~"

local DEFAULT_WSL_PATH = table.concat({
  "/home/leo/.local/bin",
  "/home/linuxbrew/.linuxbrew/bin",
  "/home/leo/.cargo/bin",
  "/usr/local/bin",
  "/usr/bin",
  "/bin",
}, ":")

-- Runs leaf on a remote Rex host, installing it with cargo when it isn't there.
local BOOTSTRAP = [[
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:/home/linuxbrew/.linuxbrew/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
leaf=$(command -v leaf 2>/dev/null || true)
if [ ! -x "$leaf" ]; then
  cargo=$(command -v cargo 2>/dev/null || true)
  if [ ! -x "$cargo" ]; then
    printf 'leaf isn'"'"'t on %s, and cargo isn'"'"'t either.\n' "$(uname -n)"
    printf 'Install Rust from https://rustup.rs, then: cargo install leaf-reader\n'
    printf 'Press enter to close.'; read -r _; exit 1
  fi
  printf 'leaf isn'"'"'t on %s yet. Installing it with cargo install leaf-reader…\n' "$(uname -n)"
  if ! "$cargo" install leaf-reader; then
    printf '\nleaf couldn'"'"'t be built here. The output above says why.\n'
    printf 'Press enter to close.'; read -r _; exit 1
  fi
  leaf="$HOME/.cargo/bin/leaf"
fi
exec "$leaf" "$@"
]]

local function to_wsl_path(dir)
  if type(dir) ~= "string" or dir == "" then return nil end
  if dir:sub(1, 1) == "/" or dir:sub(1, 1) == "~" then
    return dir
  end
  local drive, rest = dir:match("^([A-Za-z]):[\\/](.*)$")
  if drive then
    rest = rest:gsub("\\", "/"):gsub("/+$", "")
    if rest == "" then
      return "/mnt/" .. drive:lower()
    end
    return "/mnt/" .. drive:lower() .. "/" .. rest
  end
  local drive_only = dir:match("^([A-Za-z]):$")
  if drive_only then
    return "/mnt/" .. drive_only:lower()
  end
  return nil
end

local function strip_file_url(url)
  if type(url) ~= "string" then return nil end
  local path = url:gsub("^file://[^/]*", "")
  path = path:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
  if path:match("^/[A-Za-z]:") then
    path = path:sub(2)
  end
  return path
end

function M.setup(opts)
  opts = opts or {}
  local wsl_exe = opts.wsl_exe or "wsl.exe"
  local wsl_bin = opts.wsl_bin or "/home/linuxbrew/.linuxbrew/bin/leaf"
  local wsl_path = opts.wsl_path or DEFAULT_WSL_PATH

  local function exec_argv(...)
    local out = { wsl_exe, "--", "env", "PATH=" .. wsl_path, wsl_bin }
    for _, part in ipairs({ ... }) do out[#out + 1] = part end
    return out
  end

  local function wsl_pane_argv(wsl_dir, ...)
    local out = { wsl_exe }
    if wsl_dir ~= nil and wsl_dir ~= "" then
      out[#out + 1] = "--cd"
      out[#out + 1] = wsl_dir
    end
    out[#out + 1] = "--"
    out[#out + 1] = "env"
    out[#out + 1] = "PATH=" .. wsl_path
    out[#out + 1] = wsl_bin
    for _, part in ipairs({ ... }) do out[#out + 1] = part end
    return out
  end

  local function remote_pane_argv(...)
    local out = { "sh", "-c", BOOTSTRAP, "leaf" }
    for _, part in ipairs({ ... }) do out[#out + 1] = part end
    return out
  end

  local function raw_cwd(ctx)
    if ctx.block_id == nil then return nil end
    local ok_pwd, pwd = pcall(rex.block.call, TERMINAL, "pwd", { block_id = ctx.block_id })
    if ok_pwd and type(pwd) == "table" and type(pwd.pwd) == "string" and pwd.pwd ~= "" then
      local p = strip_file_url(pwd.pwd)
      if p ~= nil and p ~= "" then return p end
    end
    local ok_proc, info = pcall(rex.block.call, TERMINAL, "process", { block_id = ctx.block_id })
    if ok_proc and type(info) == "table" and type(info.foreground) == "table"
      and type(info.foreground.cwd) == "string" and info.foreground.cwd ~= "" then
      return info.foreground.cwd
    end
    return nil
  end

  local function wsl_cwd(ctx)
    return to_wsl_path(raw_cwd(ctx))
  end

  local function open_pane(ctx, label, command, dir)
    local options = { command = command }
    if dir ~= nil and dir ~= "" then options.cwd = dir end
    local layout = { block = { flavor = SHELL, label = label, options = options } }
    if ctx.block_id == nil then
      local _, err = rex.session.new_window{ label = label, layout = layout, focus = true }
      if err ~= nil then error("leaf: couldn't open a tab: " .. tostring(err), 0) end
      return
    end
    local _, err = rex.session.new_split{
      anchor_id = ctx.block_id,
      direction = "horizontal",
      side = "after",
      focus = true,
      layout = layout,
    }
    if err ~= nil then error("leaf: couldn't open a pane: " .. tostring(err), 0) end
  end

  local function place(ctx, label, ...)
    if ctx.server ~= nil then
      open_pane(ctx, label, remote_pane_argv(...), raw_cwd(ctx))
    else
      open_pane(ctx, label, wsl_pane_argv(wsl_cwd(ctx), ...), nil)
    end
  end

  local function popover(ctx, label, command, dir)
    local options = { command = command }
    if dir ~= nil and dir ~= "" then options.cwd = dir end
    local _, err = rex.session.new_layer{
      bounds = { 0.22, 0.1, 0.56, 0.62 },
      focus = true,
      layout = { block = { flavor = SHELL, label = label, options = options } },
    }
    if err ~= nil then error("leaf: couldn't open the picker: " .. tostring(err), 0) end
  end

  -- Asking in Rex's palette -------------------------------------------------

  local FALL_BACK = { unsupported = true, failed = true }

  local function can_ask()
    return type(rex.ui) == "table" and type(rex.ui.pick) == "function"
  end

  local function ask(spec)
    if not can_ask() then return nil, "fallback" end
    local answer, reason, detail = rex.ui.pick(spec)
    if answer ~= nil then return answer end
    if FALL_BACK[reason] then
      if detail ~= nil then rex.log("warn", "leaf: palette prompt failed: " .. tostring(detail)) end
      return nil, "fallback"
    end
    if reason == "busy" then
      error("leaf: Rex is already asking something else. Answer or close that, then try again.", 0)
    end
    return nil, reason
  end

  local function leaf_json(...)
    local result = rex.exec(exec_argv(...), { timeout = 15 })
    if result == nil then return nil, "leaf didn't start" end
    if not result.ok then
      local why = (result.stderr or ""):gsub("^%s+", ""):gsub("%s+$", "")
      return nil, why ~= "" and why or "leaf exited with an error"
    end
    local ok, value = pcall(rex.json.decode, result.stdout or "")
    if not ok or type(value) ~= "table" then
      return nil, "leaf printed something that isn't a list (" .. tostring(value) .. ")"
    end
    return value
  end

  local function ask_from(command, spec)
    if not can_ask() then return nil, "fallback" end
    local items, err = leaf_json(command, "--list")
    if items == nil then
      rex.log("warn", "leaf: couldn't list " .. command .. ": " .. tostring(err))
      return nil, "fallback"
    end
    spec.items = items
    return ask(spec)
  end

  local function pick_document(dir)
    if not can_ask() then return nil, "fallback" end
    local listing, err = leaf_json("open", "--list", dir, "--recent")
    if listing == nil then
      rex.log("warn", "leaf: couldn't list " .. tostring(dir) .. ": " .. tostring(err))
      return nil, "fallback"
    end
    local title = listing.title
    while true do
      if listing.kind == "document" then return listing.target end
      local answer, reason = ask{
        title = title,
        placeholder = "Filter, or type a path or a link",
        items = listing.items,
        allow_other = true,
      }
      if answer == nil then return nil, reason end
      local next_path
      if type(answer) == "table" then
        local text = (answer.text or ""):match("^%s*(.-)%s*$")
        if text:match("^[Hh][Tt][Tt][Pp][Ss]?://") then return text end
        if text == "" then return nil, "cancelled" end
        local converted = to_wsl_path(text) or text
        local first = converted:sub(1, 1)
        next_path = (first == "/" or first == "~") and converted or (listing.dir .. "/" .. converted)
      elseif answer:sub(1, 4) == "dir:" then
        next_path = answer:sub(5)
      else
        return (answer:gsub("^open:", ""))
      end
      local next_listing, next_err = leaf_json("open", "--list", next_path)
      if next_listing == nil then
        title = tostring(next_err):gsub("^leaf: ", "")
      else
        listing, title = next_listing, next_listing.title
      end
    end
  end

  -- Readers -----------------------------------------------------------------

  local function reader_in(block_id, diffs)
    local ok, status = pcall(rex.block.call, TERMINAL, "program_status", { block_id = block_id })
    if not ok or type(status) ~= "table" or type(status.records) ~= "table" then return nil end
    local record
    for _, r in ipairs(status.records) do
      if r.id == RECORD or (diffs and r.id == DIFF_RECORD) then record = r end
    end
    if record == nil then return nil end
    return { block_id = block_id }
  end

  local function find_reader(ctx, diffs)
    if ctx.block_id ~= nil then
      local here = reader_in(ctx.block_id, diffs)
      if here ~= nil then return here end
    end
    local listed = rex.session.list_blocks{ session_id = ctx.session_id }
    if type(listed) ~= "table" or type(listed.blocks) ~= "table" then return nil end
    for _, block in ipairs(listed.blocks) do
      if block.block_id ~= nil and block.block_id ~= ctx.block_id then
        local found = reader_in(block.block_id, diffs)
        if found ~= nil then return found end
      end
    end
    return nil
  end

  local NO_READER = "leaf: no document is open in a Leaf pane in this session."
    .. " Open one with Leaf: Open Document, then try again."

  local function tell(reader, line)
    local _, err = rex.block.call(TERMINAL, "write", {
      block_id = reader.block_id,
      data = WAKE .. line:gsub("[%c]", " ") .. "\r",
    })
    if err ~= nil then
      error("leaf: couldn't reach the Leaf pane (" .. tostring(err) .. "). The document is unchanged.", 0)
    end
  end

  local function focus(block_id)
    rex.session.focus_block{ block_id = block_id }
  end

  -- Opening -----------------------------------------------------------------

  rex.action{
    name = "leaf_open",
    title = "Leaf: Open Document…",
    description = "Browse and open PDFs, EPUBs, Markdown, Office files, images, or URLs in a Leaf pane (WSL).",
    category = "Leaf",
    keywords = "leaf pdf markdown epub word powerpoint excel slides spreadsheet read document article book file picker",
    args = { target = "string?" },
    run = function(ctx, args)
      local target = (args and args.target) or ""
      if target == "" then
        if ctx.server == nil then
          local picked, reason = pick_document(wsl_cwd(ctx) or "~")
          if picked == nil and reason ~= "fallback" then return end
          target = picked or ""
        end
        if target == "" then
          place(ctx, "leaf", "open")
          return
        end
      elseif ctx.server == nil then
        target = to_wsl_path(target) or target
      end
      place(ctx, target:match("([^/]+)$") or "leaf", "open", target)
    end,
  }

  rex.action{
    name = "leaf_board",
    title = "Leaf: Open Whiteboard",
    description = "Start a new Excalidraw whiteboard in a Leaf pane beside this one. Press @ to ask your agent to draw.",
    category = "Leaf",
    keywords = "leaf whiteboard board excalidraw sketch draw diagram canvas",
    run = function(ctx)
      place(ctx, "board", "board")
    end,
  }

  rex.action{
    name = "leaf_diff",
    title = "Leaf: Review Diff",
    description = "Review the working tree, a revision, a patch, or a GitHub link in a Leaf pane.",
    category = "Leaf",
    keywords = "leaf diff review pull request patch git changes",
    args = { target = "string?" },
    run = function(ctx, args)
      local target = args and args.target
      if target ~= nil and target ~= "" then
        place(ctx, "diff", "diff", target)
      else
        place(ctx, "diff", "diff")
      end
    end,
  }

  rex.action{
    name = "leaf_review_staged",
    title = "Leaf: Review Staged Changes",
    description = "Review what's staged for the next commit in a Leaf pane.",
    category = "Leaf",
    keywords = "leaf diff staged index commit review",
    run = function(ctx) place(ctx, "staged", "diff", "--staged") end,
  }

  rex.action{
    name = "leaf_review_branch",
    title = "Leaf: Review This Branch",
    description = "Review this branch against its base branch in a Leaf pane.",
    category = "Leaf",
    keywords = "leaf diff branch pull request pr review",
    run = function(ctx) place(ctx, "branch", "diff", "--branch") end,
  }

  rex.action{
    name = "leaf_review_plan",
    title = "Leaf: Review Plan…",
    description = "Review a Markdown plan block by block and send one verdict to the agent pane.",
    category = "Leaf",
    keywords = "leaf plan review margin spec design agent approve request changes",
    args = { target = "string" },
    run = function(ctx, args)
      local target = ctx.server == nil and (to_wsl_path(args.target) or args.target) or args.target
      place(ctx, target:match("([^/]+)$") or "plan", "plan", target)
    end,
  }

  rex.action{
    name = "leaf_review_changes",
    title = "Leaf: Review Changes",
    description = "Review the working tree file by file and send notes to the agent pane.",
    category = "Leaf",
    keywords = "leaf review margin changes files agent approve request changes overview",
    args = { target = "string?" },
    run = function(ctx, args)
      local target = args and args.target
      if target ~= nil and target ~= "" then
        place(ctx, "review", "review", target)
      else
        place(ctx, "review", "review")
      end
    end,
  }

  rex.action{
    name = "leaf_pr",
    title = "Leaf: Pull Requests & Issues",
    description = "Your open pull requests and issues across GitHub, newest first, in a Leaf pane.",
    category = "Leaf",
    keywords = "leaf pr pull request issue issues github review merge squash rebase checks timeline branch",
    args = { target = "string?" },
    run = function(ctx, args)
      local target = args and args.target
      if target ~= nil and target ~= "" then
        place(ctx, "pr", "pr", target)
      else
        place(ctx, "pull requests & issues", "pr")
      end
    end,
  }

  rex.action{
    name = "leaf_agent",
    title = "Leaf: Choose Agent…",
    description = "Pick which installed agent CLI gets questions about a selection in a Leaf document or diff.",
    category = "Leaf",
    keywords = "leaf agent claude codex opencode gemini grok pi cursor default send ask picker",
    run = function(ctx)
      if ctx.server == nil then
        local picked, reason = ask_from("agents", {
          title = "Send questions to",
          placeholder = "Search installed agents",
        })
        if picked ~= nil then
          local result = rex.exec(exec_argv("agents", "--set", picked), { timeout = 10 })
          if result == nil or not result.ok then
            error("leaf: couldn't save the agent (" .. tostring(result and result.stderr) .. ").", 0)
          end
          return
        end
        if reason ~= "fallback" then return end
        popover(ctx, "Agent", wsl_pane_argv(wsl_cwd(ctx), "agents"), nil)
      else
        popover(ctx, "Agent", remote_pane_argv("agents"), raw_cwd(ctx))
      end
    end,
  }

  rex.action{
    name = "leaf_reader_font",
    title = "Leaf: Reader Font…",
    description = "Choose an installed font for reading documents in Leaf.",
    category = "Leaf",
    keywords = "leaf reader font typeface typography terminal",
    run = function(ctx)
      if ctx.server == nil then
        local picked, reason = ask_from("font", {
          title = "Reader font",
          placeholder = "Search installed fonts",
        })
        if picked ~= nil then
          local result = rex.exec(exec_argv("font", "select", picked), { timeout = 15 })
          if result == nil or not result.ok then
            error((result and result.stderr) or "leaf: couldn't save the reader font", 0)
          end
          return
        end
        if reason ~= "fallback" then return end
        popover(ctx, "Reader font", wsl_pane_argv(wsl_cwd(ctx), "font", "--pick"), nil)
      else
        popover(ctx, "Reader font", remote_pane_argv("font", "--pick"), raw_cwd(ctx))
      end
    end,
  }

  -- Reader & selection actions ----------------------------------------------

  rex.action{
    name = "leaf_ask",
    title = "Leaf: Ask Agent About Selection",
    description = "Ask the agent pane about the selection in an open Leaf document or diff.",
    category = "Leaf",
    keywords = "leaf agent claude codex grok pi selection ask quote explain diff",
    args = { question = "string?" },
    run = function(ctx, args)
      local question = (args and args.question) or ""
      local reader = find_reader(ctx, true)
      if reader == nil then
        error("leaf: no document or diff is open in a Leaf pane in this session.", 0)
      end
      tell(reader, "ask " .. question)
      if question == "" then focus(reader.block_id) end
    end,
  }

  local function reader_action(spec)
    rex.action{
      name = spec.name,
      title = spec.title,
      description = spec.description .. " Needs a document open in a Leaf pane.",
      category = "Leaf",
      keywords = "leaf read aloud speech tts voice " .. (spec.keywords or ""),
      run = function(ctx)
        local reader = find_reader(ctx)
        if reader == nil then error(NO_READER, 0) end
        tell(reader, spec.command)
        if spec.focus then focus(reader.block_id) end
      end,
    }
  end

  reader_action{ name = "leaf_play", title = "Leaf: Read Aloud / Pause", command = "play",
    keywords = "play pause resume listen",
    description = "Read the document aloud from the selection or the top of the screen; run again to pause or carry on." }
  reader_action{ name = "leaf_stop", title = "Leaf: Stop Reading Aloud", command = "stop",
    keywords = "stop silence quiet", description = "Stop reading aloud, remembering where." }
  reader_action{ name = "leaf_faster", title = "Leaf: Read Faster", command = "faster",
    keywords = "speed rate", description = "Read aloud a step faster." }
  reader_action{ name = "leaf_slower", title = "Leaf: Read Slower", command = "slower",
    keywords = "speed rate", description = "Read aloud a step slower." }
  reader_action{ name = "leaf_next_sentence", title = "Leaf: Next Sentence", command = "next",
    keywords = "skip forward", description = "Skip ahead a sentence while reading aloud." }
  reader_action{ name = "leaf_previous_sentence", title = "Leaf: Previous Sentence", command = "previous",
    keywords = "back rewind", description = "Go back a sentence while reading aloud." }

  rex.action{
    name = "leaf_voice",
    title = "Leaf: Change Voice…",
    description = "Pick who reads aloud from available voices.",
    category = "Leaf",
    keywords = "leaf voice speech tts language accent picker",
    run = function(ctx)
      local reader = find_reader(ctx)
      if reader == nil then error(NO_READER, 0) end
      if ctx.server == nil then
        local picked, reason = ask_from("voices", {
          title = "Read aloud in",
          placeholder = "Search by name, language or gender",
        })
        if picked ~= nil then tell(reader, "voice " .. picked) return end
        if reason ~= "fallback" then return end
        popover(ctx, "Voice", wsl_pane_argv(wsl_cwd(ctx), "voices", "--reader", reader.block_id), nil)
      else
        popover(ctx, "Voice", remote_pane_argv("voices", "--reader", reader.block_id), raw_cwd(ctx))
      end
    end,
  }

  -- The look ----------------------------------------------------------------

  rex.action{
    name = "leaf_ui",
    title = "Leaf: Toggle Dither UI",
    description = "Switch Leaf between dithered and classic look.",
    category = "Leaf",
    keywords = "leaf dither ui look style classic toggle appearance theme",
    run = function()
      local _, err = rex.exec.start(exec_argv("ui", "toggle"), { detach = true })
      if err ~= nil then
        error("leaf: couldn't switch the look (" .. tostring(err) .. "). It is unchanged.", 0)
      end
    end,
  }

  for short, key in pairs(opts.keys or {}) do
    rex.bind(key, "leaf_" .. short)
  end
  if opts.bind_ask then
    rex.bind(opts.ask_key or ASK_KEY, "leaf_ask")
  end
end

return M
