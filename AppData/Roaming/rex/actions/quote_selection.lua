-- Quote selected text (or current clipboard as fallback) into the focused pane's
-- input as a Markdown blockquote + optional comment, without submitting.
--
-- Adapted for Windows Rex client (rexapp.exe) + WSL / remote SSH sessions from:
--   - boundsj Custom UI citation gist (rex.ui.input)
--   - Entwining/rex-plugins quote_selection.lua (smart cursor separator)

local terminal = "com.superlogical.terminal"
local shells = {
  sh = true,
  bash = true,
  zsh = true,
  fish = true,
  pwsh = true,
  ["pwsh.exe"] = true,
  powershell = true,
  ["powershell.exe"] = true,
  cmd = true,
  ["cmd.exe"] = true,
}

-- Resolve windowless GUI-subsystem clipboard helper (rexclip.exe, built with /target:winexe)
-- so rex.exec never flashes a Windows console window.
local function resolve_rexclip()
  local info = debug and debug.getinfo and debug.getinfo(1, "S")
  local src = info and info.source and info.source:gsub("^@", "")
  local dir = src and src:match("^(.*)[\\/][^\\/]+$")
  if dir and dir ~= "" then
    return dir .. "\\rexclip.exe"
  end
  local appdata = os.getenv("APPDATA")
  if not appdata or appdata == "" then
    local profile = os.getenv("USERPROFILE")
    if profile and profile ~= "" then
      appdata = profile .. "\\AppData\\Roaming"
    end
  end
  return assert(appdata, "cannot locate rexclip.exe: APPDATA and USERPROFILE are unset")
    .. "\\rex\\actions\\rexclip.exe"
end

local CLIP = resolve_rexclip()

local function clip_read()
  local res = rex.exec({ CLIP, "get" })
  if res and res.ok and type(res.stdout) == "string" then
    return res.stdout
  end
  return nil
end

local function clip_write(text)
  if type(text) ~= "string" then return end
  rex.exec({ CLIP, "set" }, { stdin = text })
end

-- Route server RPCs to the remote server when focused on an SSH/WSL remote session.
local function server_api(ctx)
  if ctx.server and rex.server then
    local ok, api = pcall(rex.server, ctx.server)
    if ok and api then return api end
  end
  return rex
end

local function term_call(api, ctx, method, params)
  local req = {
    session_id = ctx.session_id,
    block_id = ctx.block_id,
  }
  if params then
    req.args = params
  end
  return api.call(terminal .. "." .. method, req)
end

local function foreground_name(api, ctx)
  local ok, info = pcall(term_call, api, ctx, "process")
  local proc = ok and info and info.foreground
  local name = proc and (proc.argv0 or proc.name or ""):match("[^/\\]*$") or ""
  return name:gsub("^%-", ""):lower()
end

local function bracketed_paste_enabled(api, ctx)
  local ok, res = pcall(term_call, api, ctx, "modes")
  for _, mode in ipairs((ok and res and res.modes) or {}) do
    if mode.name == "bracketed_paste" then return mode.set == true end
  end
  return false
end

local function write_paste(api, ctx, text, bracketed)
  if text == "" then return end
  local data = text
  if bracketed then
    data = "\027[200~"
      .. data:gsub("\027%[20[01]~", ""):gsub("\r\n", "\r"):gsub("\n", "\r")
      .. "\027[201~"
  end
  assert(term_call(api, ctx, "write", { data = data }))
end

local function paste_parts(api, ctx, parts)
  local ok, res_or_err = pcall(term_call, api, ctx, "input", { parts = parts })
  if ok and res_or_err ~= nil then return end
  if not ok and not tostring(res_or_err):find("method not found", 1, true) then
    error(res_or_err, 0)
  end

  -- Fallback for Rex servers without com.superlogical.terminal.input:
  local bracketed = bracketed_paste_enabled(api, ctx)
  if shells[foreground_name(api, ctx)] then
    local joined = {}
    for _, part in ipairs(parts) do joined[#joined + 1] = part.paste end
    write_paste(api, ctx, table.concat(joined), bracketed)
    return
  end

  -- In agent TUIs (Claude Code, Codex, Pi, agy), standalone newlines inside
  -- bracketed paste can be stripped, while raw LF inserts a newline without submitting.
  for _, part in ipairs(parts) do
    local s = part.paste:gsub("\r\n", "\n")
    local pos = 1
    while pos <= #s do
      local nl = s:find("\n", pos, true)
      if nl then
        if nl > pos then write_paste(api, ctx, s:sub(pos, nl - 1), bracketed) end
        assert(term_call(api, ctx, "write", { data = "\n" }))
        pos = nl + 1
      else
        write_paste(api, ctx, s:sub(pos), bracketed)
        break
      end
    end
  end
end

-- Determine blank-line separator before the quote by inspecting screen text up to cursor.
local function separator(api, ctx)
  local function read(from)
    local ok, screen = pcall(term_call, api, ctx, "format", {
      area = { from = from, to = "cursor" },
    })
    return (ok and screen and screen.content) or ""
  end
  local function has_text(line)
    line = line:gsub("\194\160", " "):gsub("^%s*❯", ""):gsub("^%s*›", ""):gsub("^%s*∙", "")
    return line:find("%S") ~= nil
  end

  local screen = read({ tag = "active", x = 0, y = 0 })
  local line = screen:match("[^\n]*$") or ""
  local above = #line < #screen and screen:sub(1, -#line - 2):match("[^\n]*$") or nil
  local cell = read("cursor")
  if cell ~= "" and line:sub(-#cell) == cell then
    line = line:sub(1, -#cell - 1)
  end
  if has_text(line) then return "\n\n" end
  if not above or line:find("^%s*❯") or line:find("^%s*›") or above:find("^%s*─") or not has_text(above) then
    return ""
  end
  return "\n"
end

local function quote(text)
  if type(text) ~= "string" or text == "" then return nil end
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = (line:gsub("%s+$", ""))
  end
  while lines[1] == "" do table.remove(lines, 1) end
  while #lines > 0 and lines[#lines] == "" do table.remove(lines) end
  if #lines == 0 then return nil end

  local margin
  for _, line in ipairs(lines) do
    local lead = line ~= "" and line:match("^%s*")
    if lead and (not margin or #lead < #margin) then margin = lead end
  end
  margin = margin or ""
  for i, line in ipairs(lines) do
    lines[i] = line == "" and ">" or "> " .. line:sub(#margin + 1)
  end
  return lines
end

local function preview_text(lines)
  local first = (lines[1] or ""):gsub("^>%s*", "")
  if #first > 48 then first = first:sub(1, 48) .. "…" end
  if #lines > 1 then first = first .. " (+" .. (#lines - 1) .. " lines)" end
  return first
end

rex.action({
  name = "quote_selection",
  title = "Citation: Quote Selection into Prompt",
  keywords = "quote cite citation annotate comment reply feedback selection clipboard",
  args = { copy_mode = "boolean?" },
  run = function(ctx, args)
    if not (ctx.session_id and ctx.block_id) then return end

    local prev = clip_read()
    -- Copy active selection synchronously (Windows rexapp.exe's rex.client.queue
    -- only dispatches built-in actions, not custom Lua actions).
    if rex.client and rex.client.perform then
      local copy_action = (args and args.copy_mode) and "pane.copy_mode.yank" or "pane.copy"
      pcall(rex.client.perform, { action = copy_action })
    end

    local text = clip_read()
    local from_selection = (text ~= nil and text ~= "" and text ~= prev)
    if from_selection and prev ~= nil and prev ~= "" then
      -- Restore previous plain-text clipboard so selection-quoting doesn't clobber it.
      clip_write(prev)
    end

    local lines = quote(text)
    if not lines then return end

    local comment = rex.ui.input({
      title = from_selection and "Citation" or "Citation (from clipboard)",
      placeholder = 'Comment on "' .. preview_text(lines) .. '" (or leave blank)',
      confirm = "Insert citation",
    })
    if comment == nil then return end
    comment = comment:match("^%s*(.-)%s*$")

    local api = server_api(ctx)
    local before = separator(api, ctx)
    local parts = before ~= "" and { { paste = before } } or {}
    -- Paste one line at a time so Claude Code does not collapse >=3 lines into a chip.
    for _, line in ipairs(lines) do
      parts[#parts + 1] = { paste = line .. "\n" }
    end
    parts[#parts + 1] = { paste = "\n" }
    if comment ~= "" then
      parts[#parts + 1] = { paste = comment }
    end
    paste_parts(api, ctx, parts)
  end,
})
