-- fzf-url for Rex (Windows client + WSL / remote SSH / macOS)
-- Collects URLs from the focused pane's scrollback (including hidden OSC 8
-- hyperlinks) and lists them newest-first with fzf in a floating pane.
--
-- Keys inside fzf:
--   Enter   Open selected URL(s) on the client machine (auto-forwards localhost via rex open)
--   Ctrl+Y  Copy selected URL(s) to clipboard (rexclip.exe / pbcopy / clip.exe / OSC 52)
--   Tab     Toggle multi-select
--
-- MIT License. Inspired by and adapted from:
--   - devert/rex-fzf-url (Copyright (c) 2026 Dennis Evert)
--   - wfxr/tmux-fzf-url  (Copyright (c) 2018 Wenxuan Zhang)
--   - kaar/herdr-fzf-url (Copyright (c) 2026 Caspar Nettelbladt)

local M = {}

local TERMINAL = "com.superlogical.terminal"
local SHELL = "com.superlogical.terminal.shell"
local IS_WINDOWS = package.config:sub(1, 1) == "\\"

local DEFAULT_MAX_WIDTH = 0.80
local DEFAULT_MAX_HEIGHT = 0.55
local DEFAULT_MAX_SCROLLBACK = 512 * 1024
local MAX_ARGV_BYTES = 96 * 1024

local DEFAULT_PATTERNS = {
  url          = true,    -- https://, http://, ftp://, file://
  osc8         = true,    -- hidden OSC 8 terminal hyperlinks
  rex_url      = true,    -- rex:// deep links
  git          = true,    -- git@host:org/repo -> https://host/org/repo
  localhost    = true,    -- localhost:port / [::1]:port -> http://...
  www          = true,    -- bare www.domain... -> http://www....
  ip           = "smart", -- "smart" | "all" | false
  gh_shorthand = false,   -- quoted 'owner/repo' -> https://github.com/owner/repo
  bare_domain  = false,   -- bare domain.tld/path -> https://...
}

local KNOWN_TLDS = {
  com = true, org = true, net = true, io = true, dev = true, app = true,
  top = true, xyz = true, cn = true, ai = true, gg = true, sh = true,
  me = true, co = true, edu = true, gov = true, hk = true, tw = true,
  jp = true, uk = true, de = true, info = true, cloud = true, tech = true,
}

local HEADER_TEXT = "Enter: Open URL / CTRL-Y: Copy to clipboard / TAB: Multi"

-- ============================================================================
-- Path & UTF-8 Display Width Helpers
-- ============================================================================

local function to_wsl_path(win_path)
  if type(win_path) ~= "string" or win_path == "" then return nil end
  if win_path:sub(1, 1) == "/" then return win_path end
  local drive, rest = win_path:match("^([A-Za-z]):[\\/](.*)$")
  if drive then
    rest = rest:gsub("\\", "/")
    return "/mnt/" .. drive:lower() .. "/" .. rest
  end
  return nil
end

local function default_win_rex_wsl_path()
  local localapp = os.getenv("LOCALAPPDATA")
  if not localapp or localapp == "" then return "" end
  return to_wsl_path(localapp .. "\\Superlogical\\Rex\\bin\\rex.exe") or ""
end

local function default_rexclip_wsl_path()
  local appdata = os.getenv("APPDATA")
  if not appdata or appdata == "" then return "" end
  return to_wsl_path(appdata .. "\\rex\\actions\\rexclip.exe") or ""
end

-- East Asian Wide / Fullwidth & common emoji ranges for popup width estimation.
local WIDE_RANGES = {
  { 0x1100, 0x115F }, { 0x231A, 0x231B }, { 0x2329, 0x232A }, { 0x23E9, 0x23F3 },
  { 0x25FD, 0x25FE }, { 0x2614, 0x2615 }, { 0x2648, 0x2653 }, { 0x267F, 0x267F },
  { 0x2693, 0x2693 }, { 0x26A1, 0x26A1 }, { 0x26AA, 0x26AB }, { 0x26BD, 0x26BE },
  { 0x26C4, 0x26C5 }, { 0x26CE, 0x26D4 }, { 0x26EA, 0x26EA }, { 0x26F2, 0x26FD },
  { 0x2705, 0x2705 }, { 0x270A, 0x270B }, { 0x2728, 0x2728 }, { 0x274C, 0x274E },
  { 0x2753, 0x2757 }, { 0x2795, 0x2797 }, { 0x27B0, 0x27B0 }, { 0x27BF, 0x27BF },
  { 0x2B1B, 0x2B1C }, { 0x2B50, 0x2B55 }, { 0x2E80, 0x303E }, { 0x3041, 0x33FF },
  { 0x3400, 0x4DBF }, { 0x4E00, 0x9FFF }, { 0xA000, 0xA4CF }, { 0xA960, 0xA97C },
  { 0xAC00, 0xD7A3 }, { 0xF900, 0xFAFF }, { 0xFE10, 0xFE19 }, { 0xFE30, 0xFE6B },
  { 0xFF00, 0xFF60 }, { 0xFFE0, 0xFFE6 }, { 0x16FE0, 0x18DFF }, { 0x1AFF0, 0x1B2FF },
  { 0x1F004, 0x1FAFF }, { 0x20000, 0x3FFFD },
}

local function is_wide_cp(cp)
  local lo, hi = 1, #WIDE_RANGES
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    local r = WIDE_RANGES[mid]
    if cp < r[1] then
      hi = mid - 1
    elseif cp > r[2] then
      lo = mid + 1
    else
      return true
    end
  end
  return false
end

local function display_width(s)
  local cols = 0
  local i, len = 1, #s
  while i <= len do
    local b1 = s:byte(i)
    local cp, step = b1, 1
    if b1 >= 0xF0 and i + 3 <= len then
      cp = ((b1 - 0xF0) * 262144) + ((s:byte(i + 1) - 0x80) * 4096)
        + ((s:byte(i + 2) - 0x80) * 64) + (s:byte(i + 3) - 0x80)
      step = 4
    elseif b1 >= 0xE0 and i + 2 <= len then
      cp = ((b1 - 0xE0) * 4096) + ((s:byte(i + 1) - 0x80) * 64) + (s:byte(i + 2) - 0x80)
      step = 3
    elseif b1 >= 0xC0 and i + 1 <= len then
      cp = ((b1 - 0xC0) * 64) + (s:byte(i + 1) - 0x80)
      step = 2
    end
    if cp >= 32 and cp ~= 0x7F then
      cols = cols + (is_wide_cp(cp) and 2 or 1)
    end
    i = i + step
  end
  return cols
end

-- ============================================================================
-- URL Trimming & Extraction Engine (Pure Lua 5.1)
-- ============================================================================

local function count_byte(s, target)
  local n = 0
  for i = 1, #s do
    if s:byte(i) == target then n = n + 1 end
  end
  return n
end

-- Strip trailing prose punctuation while keeping balanced (...), [...], {...}
-- so Wikipedia/Markdown links like https://en.wikipedia.org/wiki/Lua_(lang)
-- stay intact while outer prose parens like (see https://example.com) drop.
local B_LPAREN, B_RPAREN = ("("):byte(), (")"):byte()
local B_LBRACK, B_RBRACK = ("["):byte(), ("]"):byte()
local B_LBRACE, B_RBRACE = ("{"):byte(), ("}"):byte()

local ALWAYS_TRIM = {
  [("."):byte()] = true, [(","):byte()] = true, [(";"):byte()] = true,
  [(":"):byte()] = true, [("!"):byte()] = true, [("?"):byte()] = true,
  [("'"):byte()] = true, [('"'):byte()] = true, [96] = true, -- backtick
  [(">"):byte()] = true,
}

local function trim_url(s)
  while #s > 0 do
    local last = s:byte(#s)
    if ALWAYS_TRIM[last] then
      s = s:sub(1, #s - 1)
    elseif last == B_RPAREN and count_byte(s, B_RPAREN) > count_byte(s, B_LPAREN) then
      s = s:sub(1, #s - 1)
    elseif last == B_RBRACK and count_byte(s, B_RBRACK) > count_byte(s, B_LBRACK) then
      s = s:sub(1, #s - 1)
    elseif last == B_RBRACE and count_byte(s, B_RBRACE) > count_byte(s, B_LBRACE) then
      s = s:sub(1, #s - 1)
    else
      break
    end
  end
  return s
end

-- Translate PCRE shorthand regexes (e.g. [[BUG-(\d+)]], [[TOK-[A-Z0-9]+]])
-- into Lua 5.1 patterns when extra_patterns uses `regex = ...`.
-- (Outside [...], PCRE `-` and `%` are literal whereas Lua treats them as magic.)
-- Use `pattern = ...` for raw Lua patterns without translation.
local PCRE_OUTSIDE = {
  d = "%d", D = "%D", w = "[%w_]", W = "[^%w_]", s = "%s", S = "%S", ["/"] = "/",
}
local PCRE_INSIDE = {
  d = "%d", D = "%D", w = "%w_", s = "%s", S = "%S", ["/"] = "/",
}

local function pcre_to_lua(rx)
  local buf = {}
  local i, len = 1, #rx
  local in_class = false
  while i <= len do
    local ch = rx:sub(i, i)
    if ch == "\\" and i < len then
      local nx = rx:sub(i + 1, i + 1)
      local map = in_class and PCRE_INSIDE or PCRE_OUTSIDE
      buf[#buf + 1] = map[nx] or ("%" .. nx)
      i = i + 2
    elseif not in_class then
      if ch == "[" then
        in_class = true
        buf[#buf + 1] = "["
        if rx:sub(i + 1, i + 1) == "^" then
          buf[#buf + 1] = "^"
          i = i + 1
        end
        if rx:sub(i + 1, i + 1) == "]" then
          buf[#buf + 1] = "%]"
          i = i + 1
        end
      elseif ch == "-" then
        buf[#buf + 1] = "%-"
      elseif ch == "%" then
        buf[#buf + 1] = "%%"
      else
        buf[#buf + 1] = ch
      end
      i = i + 1
    else
      if ch == "]" then
        in_class = false
        buf[#buf + 1] = "]"
      elseif ch == "%" then
        buf[#buf + 1] = "%%"
      else
        buf[#buf + 1] = ch
      end
      i = i + 1
    end
  end
  return table.concat(buf)
end

local function compile_extra_patterns(list)
  local out = {}
  if list == nil then return out end
  if type(list) ~= "table" then
    error("fzf-url: extra_patterns must be a table", 0)
  end
  for i, entry in ipairs(list) do
    if type(entry) ~= "table" then
      error("fzf-url: extra_patterns[" .. i .. "] must be a table", 0)
    end
    local pat = entry.pattern
    if pat == nil and type(entry.regex) == "string" then
      pat = pcre_to_lua(entry.regex)
    end
    if type(pat) ~= "string" or pat == "" then
      error("fzf-url: extra_patterns[" .. i .. "] needs a non-empty pattern or regex string", 0)
    end
    if entry.url ~= nil and type(entry.url) ~= "string" then
      error("fzf-url: extra_patterns[" .. i .. "].url must be a string", 0)
    end
    local ok, err = pcall(string.find, "", pat)
    if not ok then
      error("fzf-url: invalid pattern in extra_patterns[" .. i .. "]: " .. tostring(err), 0)
    end
    out[#out + 1] = { pattern = pat, url = entry.url or "" }
  end
  return out
end

local function valid_port(p)
  local n = tonumber(p)
  return n ~= nil and n >= 1 and n <= 65535
end

local function is_word_or_dot(b)
  if not b then return false end
  return (b >= 48 and b <= 57)
      or (b >= 65 and b <= 90)
      or (b >= 97 and b <= 122)
      or b == 95 or b == 46
end

local function is_host_boundary(b)
  if not b then return true end
  return not (is_word_or_dot(b) or b == 45 or b == 47 or b == 64 or b == 58)
end

-- Extract OSC 8 hyperlink targets from a VT or raw string.
local function extract_osc8_from_vt(vt_text, out)
  out = out or {}
  if type(vt_text) ~= "string" or not vt_text:find("\027]8;", 1, true) then
    return out
  end
  local pos, len = 1, #vt_text
  while pos <= len do
    local s, e = vt_text:find("\027]8;", pos, true)
    if not s then break end
    local semi = vt_text:find(";", e + 1, true)
    if not semi then break end
    local bel = vt_text:find("\007", semi + 1, true)
    local st = vt_text:find("\027\\", semi + 1, true)
    local term_start, term_end
    if bel and (not st or bel < st) then
      term_start, term_end = bel, bel
    elseif st then
      term_start, term_end = st, st + 1
    else
      break
    end
    if not vt_text:sub(e + 1, semi - 1):find("[\007\027]") then
      local uri = vt_text:sub(semi + 1, term_start - 1)
      if uri ~= "" and (uri:match("^[A-Za-z][A-Za-z0-9+.-]*://") or uri:match("^mailto:%S+")) then
        out[#out + 1] = { uri = uri, vt_pos = s }
      end
    end
    pos = term_end + 1
  end
  return out
end

-- Strip ANSI CSI and OSC escapes from a line; if keep_osc8 is true, inline
-- OSC 8 targets are expanded into spaces so the line scanner sees them too.
local function clean_line(line, keep_osc8)
  line = line:gsub("\r$", "")
  if line:find("\027", 1, true) then
    line = line:gsub("\027%[[0-9;%?]*[A-Za-z]", "")
    if line:find("\027]8;", 1, true) then
      local repl = keep_osc8 and " %1 " or ""
      line = line:gsub("\027%]8;[^;\007\027]*;([^\007\027]*)\007", repl)
      line = line:gsub("\027%]8;[^;\007\027]*;([^\007\027]*)\027\\", repl)
    end
    line = line:gsub("\027%][^\007\027]*\007", "")
    line = line:gsub("\027%][^\007\027]*\027\\", "")
    line = line:gsub("\027%][^\007\027]*$", "")
  end
  return line
end

local URL_BODY = "[-%w+&@#/%?=~_|!:,.;()*%[%]]+"

local function make_matchers(pats)
  local list = {}

  if pats.url then
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s, e, scheme = line:find("(%a[%w+.-]*:///?)" .. URL_BODY, pos)
        if not s then return nil end
        local low = scheme:lower()
        if low == "http://" or low == "https://" or low == "ftp://"
          or low == "file://" or low == "file:///" then
          local prev = s > 1 and line:byte(s - 1) or nil
          if not (prev and ((prev >= 65 and prev <= 90) or (prev >= 97 and prev <= 122) or (prev >= 48 and prev <= 57))) then
            local raw = trim_url(line:sub(s, e))
            if #raw > #scheme then
              return s, s + #raw - 1, raw
            end
          end
        end
        pos = s + #scheme
      end
      return nil
    end
  end

  if pats.rex_url then
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s, e = line:find("rex://" .. URL_BODY, pos)
        if not s then return nil end
        local prev = s > 1 and line:byte(s - 1) or nil
        if not is_word_or_dot(prev) then
          local raw = trim_url(line:sub(s, e))
          if #raw > 6 then
            return s, s + #raw - 1, raw
          end
        end
        pos = s + 6
      end
      return nil
    end
  end

  if pats.git then
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s1, e1, h1, p1 = line:find("ssh://git@([-%w._]+)[:/]([-%w._/~]+)", pos)
        local s2, e2, h2, p2 = line:find("git@([-%w._]+):([-%w._/~]+)", pos)
        local s, e, host, path
        if s1 and (not s2 or s1 <= s2) then
          s, e, host, path = s1, e1, h1, p1
        elseif s2 then
          s, e, host, path = s2, e2, h2, p2
        else
          return nil
        end
        local prev = s > 1 and line:byte(s - 1) or nil
        if not is_word_or_dot(prev) and prev ~= 64 then
          path = trim_url(path)
          if host ~= "" and path ~= "" then
            return s, e, "https://" .. host .. "/" .. path
          end
        end
        pos = s + 4
      end
      return nil
    end
  end

  if pats.localhost then
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s1, e1, port1 = line:find("localhost:(%d+)", pos)
        local s2, e2, port2 = line:find("%[::1%]:(%d+)", pos)
        local s, e, host, port
        if s1 and (not s2 or s1 <= s2) then
          s, e, host, port = s1, e1, "localhost", port1
        elseif s2 then
          s, e, host, port = s2, e2, "[::1]", port2
        else
          return nil
        end
        local prev = s > 1 and line:byte(s - 1) or nil
        if is_host_boundary(prev) and valid_port(port) then
          local rest = ""
          if line:sub(e + 1, e + 1) == "/" then
            local _, pe = line:find("^/" .. URL_BODY, e + 1)
            if pe then
              rest = line:sub(e + 1, pe)
              e = pe
            else
              rest = "/"
              e = e + 1
            end
          end
          local built = trim_url("http://" .. host .. ":" .. port .. rest)
          return s, e, built
        end
        pos = e + 1
      end
      return nil
    end
  end

  if pats.www then
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s, e, dom = line:find("(www%.[A-Za-z0-9][-A-Za-z0-9.]*%.[A-Za-z][A-Za-z]+)", pos)
        if not s then return nil end
        local prev = s > 1 and line:byte(s - 1) or nil
        if is_host_boundary(prev) then
          local rest = ""
          if line:sub(e + 1, e + 1) == "/" then
            local _, pe = line:find("^/" .. URL_BODY, e + 1)
            if pe then
              rest = line:sub(e + 1, pe)
              e = pe
            else
              rest = "/"
              e = e + 1
            end
          end
          local built = trim_url("http://" .. dom .. rest)
          return s, e, built
        end
        pos = s + 4
      end
      return nil
    end
  end

  if pats.ip and pats.ip ~= false then
    local mode = pats.ip
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s, e, a, b, c, d = line:find("(%d+)%.(%d+)%.(%d+)%.(%d+)", pos)
        if not s then return nil end
        local prev = s > 1 and line:byte(s - 1) or nil
        local next_b = line:byte(e + 1)
        local na, nb, nc, nd = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
        local valid_quad = (not is_word_or_dot(prev))
          and prev ~= 47
          and not is_word_or_dot(next_b)
          and #a <= 3 and #b <= 3 and #c <= 3 and #d <= 3
          and na <= 255 and nb <= 255 and nc <= 255 and nd <= 255

        if valid_quad then
          local end_idx = e
          local port, path = nil, ""
          if line:sub(end_idx + 1, end_idx + 1) == ":" then
            local _, pe, p = line:find("^:(%d+)", end_idx + 1)
            if pe then
              if valid_port(p) then
                port = p
                end_idx = pe
              else
                valid_quad = false
              end
            end
          end
          if valid_quad and line:sub(end_idx + 1, end_idx + 1) == "/" then
            local _, pe = line:find("^/" .. URL_BODY, end_idx + 1)
            if pe then
              path = line:sub(end_idx + 1, pe)
              end_idx = pe
            else
              path = "/"
              end_idx = end_idx + 1
            end
          end

          -- Skip CIDR notation like 10.0.0.0/8 or 192.168.1.0/24 when no port is present.
          if valid_quad and not port and path ~= "" then
            local cidr = path:match("^/(%d+)$")
            if cidr and tonumber(cidr) <= 32 then
              valid_quad = false
            end
          end

          if valid_quad and mode == "smart" then
            local has_endpoint = (port ~= nil) or (#path > 1)
            local is_lan = (na == 10)
              or (na == 127)
              or (na == 192 and nb == 168)
              or (na == 172 and nb >= 16 and nb <= 31)
            if not has_endpoint then
              if not (is_lan and nd ~= 0 and nd ~= 255) then
                valid_quad = false
              end
            end
          end

          if valid_quad then
            local raw = a .. "." .. b .. "." .. c .. "." .. d
              .. (port and (":" .. port) or "")
              .. path
            return s, end_idx, trim_url("http://" .. raw)
          end
        end
        pos = e + 1
      end
      return nil
    end
  end

  if pats.bare_domain then
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s, e, dom, tld = line:find("([A-Za-z0-9][-A-Za-z0-9.]*%.([A-Za-z][A-Za-z]+))", pos)
        if not s then return nil end
        local prev = s > 1 and line:byte(s - 1) or nil
        local next_b = line:byte(e + 1)
        if is_host_boundary(prev) and not is_word_or_dot(next_b) and KNOWN_TLDS[tld:lower()] then
          local end_idx = e
          local rest = ""
          if line:sub(end_idx + 1, end_idx + 1) == ":" then
            local _, pe, p = line:find("^:(%d+)", end_idx + 1)
            if pe and valid_port(p) then
              rest = ":" .. p
              end_idx = pe
            end
          end
          if line:sub(end_idx + 1, end_idx + 1) == "/" then
            local _, pe = line:find("^/" .. URL_BODY, end_idx + 1)
            if pe then
              rest = rest .. line:sub(end_idx + 1, pe)
              end_idx = pe
            else
              rest = rest .. "/"
              end_idx = end_idx + 1
            end
          end
          return s, end_idx, trim_url("https://" .. dom .. rest)
        end
        pos = e + 1
      end
      return nil
    end
  end

  if pats.gh_shorthand then
    list[#list + 1] = function(line, pos)
      while pos <= #line do
        local s1, e1, r1 = line:find("'([%w_-]+/[%w_.-]+)'", pos)
        local s2, e2, r2 = line:find('"([%w_-]+/[%w_.-]+)"', pos)
        local s, e, repo
        if s1 and (not s2 or s1 <= s2) then
          s, e, repo = s1, e1, r1
        elseif s2 then
          s, e, repo = s2, e2, r2
        else
          return nil
        end
        return s, e, "https://github.com/" .. repo
      end
      return nil
    end
  end

  return list
end

local function expand_extra_template(tpl, full, caps)
  if tpl == "" then return full end
  return (tpl:gsub("%$(%d)", function(d)
    local idx = tonumber(d)
    if idx == 0 then return full end
    return caps[idx] or ""
  end))
end

local function last_vt_offset(vt_text, u)
  local probe = #u > 28 and u:sub(1, 28) or u
  local alt = probe:gsub("^https?://", "")
  local best = nil
  for _, p in ipairs(alt ~= probe and { probe, alt } or { probe }) do
    if #p >= 4 then
      local pos = 1
      while true do
        local s = vt_text:find(p, pos, true)
        if not s then break end
        if not best or s > best then best = s end
        pos = s + 1
      end
    end
  end
  return best
end

local function extract_urls(text, vt_text, pats, extras)
  local merged_pats = {}
  for k, v in pairs(DEFAULT_PATTERNS) do merged_pats[k] = v end
  for k, v in pairs(pats or {}) do merged_pats[k] = v end

  local matchers = make_matchers(merged_pats)
  local compiled_extras = extras or {}
  local raw_hits = {}

  if type(text) == "string" and text ~= "" then
    for line in (text .. "\n"):gmatch("(.-)\n") do
      line = clean_line(line, merged_pats.osc8)
      if line ~= "" then
        local pos, len = 1, #line
        local cache = {}
        while pos <= len do
          local best_s, best_e, best_url
          for idx, fn in ipairs(matchers) do
            local c = cache[idx]
            if c == nil or (c ~= false and c[1] < pos) then
              local ms, me, murl = fn(line, pos)
              c = ms and { ms, me, murl } or false
              cache[idx] = c
            end
            if c and (not best_s or c[1] < best_s) then
              best_s, best_e, best_url = c[1], c[2], c[3]
            end
          end
          if not best_s then break end
          raw_hits[#raw_hits + 1] = best_url
          pos = math.max(best_e + 1, best_s + 1)
        end

        for _, ex in ipairs(compiled_extras) do
          local epos = 1
          while epos <= len do
            local results = { line:find(ex.pattern, epos) }
            local s, e = results[1], results[2]
            if not s then break end
            local full = line:sub(s, e)
            local caps = {}
            for ci = 3, #results do caps[ci - 2] = results[ci] end
            local built = expand_extra_template(ex.url, full, caps)
            if built ~= "" then
              raw_hits[#raw_hits + 1] = built
            end
            epos = math.max(e + 1, s + 1)
          end
        end
      end
    end
  end

  local osc_hits = {}
  if merged_pats.osc8 and type(vt_text) == "string" and vt_text ~= "" then
    extract_osc8_from_vt(vt_text, osc_hits)
  end

  if #osc_hits == 0 then
    local urls, seen = {}, {}
    for i = #raw_hits, 1, -1 do
      local u = raw_hits[i]
      if not seen[u] then
        seen[u] = true
        urls[#urls + 1] = u
      end
    end
    return urls
  end

  local osc_pos = {}
  for _, h in ipairs(osc_hits) do
    raw_hits[#raw_hits + 1] = h.uri
    osc_pos[h.uri] = h.vt_pos
  end

  local urls, seen = {}, {}
  for i = #raw_hits, 1, -1 do
    local u = raw_hits[i]
    if not seen[u] then
      seen[u] = true
      urls[#urls + 1] = u
    end
  end

  local rank = {}
  local total = #urls
  for idx, u in ipairs(urls) do
    local vpos = osc_pos[u]
    local tpos = last_vt_offset(vt_text, u)
    if tpos and (not vpos or tpos > vpos) then vpos = tpos end
    rank[u] = { vpos = vpos or -1, fallback = total - idx }
  end

  table.sort(urls, function(a, b)
    local ra, rb = rank[a], rank[b]
    if ra.vpos ~= rb.vpos then return ra.vpos > rb.vpos end
    return ra.fallback > rb.fallback
  end)
  return urls
end

-- ============================================================================
-- Rex Scrollback & Window Sizing (RPC)
-- ============================================================================

local function read_stream(block_id, limit, fmt, unwrap_lines)
  local first = math.min(64 * 1024, limit)
  local chunk = 960 * 1024
  local req = {
    block_id = block_id,
    format = fmt,
    max_bytes = first,
  }
  if unwrap_lines then
    req.trim = true
    req.unwrap = true
  end
  local r, err = rex.block.call(TERMINAL, "format", req)
  if r == nil then return nil, err end

  local parts = { r.content or "" }
  local offset = #parts[1]
  local tail = false

  if r.id ~= nil and not r.eof and r.total ~= nil and r.total > limit then
    parts, tail = {}, true
    offset = r.total - limit - 1
    for _ = 1, 4 do
      local next_r
      next_r, err = rex.block.call(TERMINAL, "blob_read", {
        block_id = block_id, id = r.id, offset = offset, max_bytes = chunk,
      })
      if next_r == nil then return nil, err end
      r = next_r
      if (r.data or ""):sub(1, 3) ~= "\239\191\189" then break end
      offset = offset + 1
    end
    parts[1] = r.data or ""
    offset = offset + #parts[1]
  end

  while r.id ~= nil and not r.eof do
    r, err = rex.block.call(TERMINAL, "blob_read", {
      block_id = block_id, id = r.id, offset = offset, max_bytes = chunk,
    })
    if r == nil then return nil, err end
    if r.data == nil or r.data == "" then break end
    parts[#parts + 1] = r.data
    offset = offset + #r.data
  end

  local text = table.concat(parts)
  if tail then
    local nl = text:find("\n", 1, true)
    if nl ~= nil then
      text = text:sub(nl + 1)
    else
      if #text > limit then text = text:sub(-limit) end
      text = (text:gsub("^[\128-\191]+", ""))
    end
  end
  return text
end

local function collect_leaves(node, out)
  out = out or {}
  if node == nil then return out end
  if node.block_id ~= nil then out[#out + 1] = node end
  if node.split ~= nil then
    collect_leaves(node.split.before, out)
    collect_leaves(node.split.after, out)
  end
  return out
end

local function block_cells(block_id)
  local ok, s = pcall(rex.block.call, TERMINAL, "size", { block_id = block_id })
  if not ok or type(s) ~= "table" then return nil end
  for _, d in ipairs(s.desired or {}) do
    if s.owner == nil or d.client_id == s.owner then return d end
  end
  return s
end

local function estimate_window(block_id)
  local info = { window_id = nil, cols = 150, rows = 40 }
  local ok, view = pcall(rex.session.view, {})
  if not ok or type(view) ~= "table" then return info end

  local target_win
  for _, w in ipairs(view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then
          target_win = w
          break
        end
      end
      if not target_win then
        for _, leaf in ipairs(collect_leaves(layer.layout)) do
          if leaf.block_id == block_id then
            target_win = w
            break
          end
        end
      end
      if target_win then break end
    end
    if target_win then break end
  end

  if not target_win and view.active_window_id then
    for _, w in ipairs(view.windows or {}) do
      if w.window_id == view.active_window_id then
        target_win = w
        break
      end
    end
  end
  if not target_win then return info end

  info.window_id = target_win.window_id
  for _, layer in ipairs(target_win.layers or {}) do
    if layer.kind == "tiled" and layer.layout then
      for _, leaf in ipairs(collect_leaves(layer.layout)) do
        local rect = leaf.rect
        local sz = block_cells(leaf.block_id)
        if sz and sz.columns and sz.rows and type(rect) == "table"
          and rect[3] and rect[3] > 0.1 and rect[4] and rect[4] > 0.1 then
          info.cols = math.max(60, math.floor((sz.columns + 2) / rect[3]))
          info.rows = math.max(18, math.floor((sz.rows + 2) / rect[4]))
          return info
        end
      end
    end
  end
  return info
end

local function compute_picker_bounds(win, urls, max_w, max_h)
  local max_line = display_width(HEADER_TEXT)
  local widths = {}
  for i, u in ipairs(urls) do
    local w = display_width(u)
    widths[i] = w
    if w > max_line then max_line = w end
  end

  local want_cols = max_line + 8
  local w_frac = math.min(max_w, math.max(0.32, want_cols / win.cols))
  local inner_cols = math.max(20, math.floor(w_frac * win.cols) - 6)

  local list_rows = 0
  for _, uw in ipairs(widths) do
    if uw <= inner_cols then
      list_rows = list_rows + 1
    else
      list_rows = list_rows + 1 + math.ceil((uw - inner_cols) / math.max(1, inner_cols - 2))
    end
  end

  local want_rows = math.max(7, list_rows + 6)
  local h_frac = math.min(max_h, math.max(math.min(max_h, 7 / win.rows), want_rows / win.rows))
  return { (1 - w_frac) / 2, (1 - h_frac) / 2, w_frac, h_frac }
end

local function compute_toast_bounds(win, message)
  local w_frac = math.min(0.6, math.max(0.18, (display_width(message) + 6) / win.cols))
  local h_frac = math.min(0.2, math.max(0.08, 3 / win.rows))
  return { (1 - w_frac) / 2, (1 - h_frac) / 2, w_frac, h_frac }
end

-- ============================================================================
-- Embedded Bash Scripts (Toast & FZF Picker)
-- ============================================================================

local TOAST_SH = [=[
set -u
msg="${1:-No URLs found.}"
src="${2:-}"
rex_bin="${3:-}"
refocus() {
  if [[ -n "$src" ]]; then
    if [[ -n "$rex_bin" && -x "$rex_bin" ]]; then
      "$rex_bin" focus "$src" >/dev/null 2>&1 || true
    elif [[ -n "${REX_BIN_DIR:-}" && -x "${REX_BIN_DIR}/rex" ]]; then
      "${REX_BIN_DIR}/rex" focus "$src" >/dev/null 2>&1 || true
    elif command -v rex >/dev/null 2>&1; then
      rex focus "$src" >/dev/null 2>&1 || true
    fi
  fi
}
trap refocus EXIT
printf '\033[?25l %s' "$msg"
read -r -s -n 1 -t 1.1 _ 2>/dev/null || true
exit 0
]=]

local PICKER_SH = [=[
set -u

mode="${1:-inline}"
payload="${2:-}"
src_block="${3:-}"
open_override="${4:-}"
copy_override="${5:-}"
fzf_override="${6:-}"
fzf_extra_opts="${7:-}"
rex_bin_override="${8:-}"
rexclip_path="${9:-}"
local_win="${10:-0}"

export HOME="${HOME:-$(cd ~ 2>/dev/null && pwd)}"
extra_path="/home/linuxbrew/.linuxbrew/bin:$HOME/.linuxbrew/bin:/opt/homebrew/bin:$HOME/.local/bin:$HOME/.fzf/bin:$HOME/.cargo/bin:$HOME/.nix-profile/bin:/etc/profiles/per-user/${USER:-$(id -un 2>/dev/null || echo user)}/bin:/run/current-system/sw/bin:$HOME/.local/share/mise/shims:/usr/local/bin:/usr/bin:/bin"
export PATH="$extra_path${PATH:+:$PATH}"

find_rex() {
  if [[ -n "$rex_bin_override" && -x "$rex_bin_override" ]]; then
    printf '%s' "$rex_bin_override"
  elif [[ -n "${REX_BIN_DIR:-}" && -x "${REX_BIN_DIR}/rex" ]]; then
    printf '%s' "${REX_BIN_DIR}/rex"
  elif command -v rex >/dev/null 2>&1; then
    command -v rex
  fi
}

refocus() {
  if [[ -n "$src_block" ]]; then
    local rb
    rb=$(find_rex)
    [[ -n "$rb" ]] && "$rb" focus "$src_block" >/dev/null 2>&1 || true
  fi
}
trap refocus EXIT

fail() {
  printf 'fzf-url: %s\n\nPress any key to close...' "$1" >&2
  read -r -t 0.05 -n 1000 -s _ 2>/dev/null || true
  read -r -s -n 1 _ 2>/dev/null || true
  exit 1
}

urls=""
if [[ "$mode" == "--file" ]]; then
  [[ -n "$payload" && -f "$payload" ]] || fail "URL temp file missing: $payload"
  urls=$(<"$payload")
  rm -f "$payload" 2>/dev/null || true
else
  urls="$payload"
fi
[[ -z "$urls" ]] && exit 0

if [[ -n "$fzf_override" ]]; then
  fzf_bin="$fzf_override"
  case "$fzf_bin" in '~' | '~/'*) fzf_bin="$HOME${fzf_bin#\~}" ;; esac
  if [[ "$fzf_bin" == */* ]]; then
    [[ -f "$fzf_bin" && -x "$fzf_bin" ]] || fail "fzf_path is not executable: $fzf_override"
  else
    fzf_bin=$(type -P "$fzf_bin" 2>/dev/null) || fail "fzf_path not found in PATH: $fzf_override"
  fi
else
  fzf_bin=$(type -P fzf 2>/dev/null) || fail "fzf not found in PATH. Install fzf (e.g. brew install fzf) or set fzf_path in setup()."
fi

fzf_knows() {
  "$fzf_bin" "$@" --filter '' --version </dev/null >/dev/null 2>&1
}

opt_flags=()
if fzf_knows --no-height --wrap --style default --highlight-line --header-border top --no-gap --no-footer; then
  opt_flags=(--no-height --wrap --style default --highlight-line --header-border top --no-gap --no-footer)
else
  for fl in --no-height --wrap --highlight-line --no-gap --no-footer; do
    fzf_knows "$fl" && opt_flags+=("$fl")
  done
  fzf_knows --style default && opt_flags+=(--style default)
  fzf_knows --header-border top && opt_flags+=(--header-border top)
fi

# shellcheck disable=SC2086
selection=$(printf '%s\n' "$urls" | "$fzf_bin" \
  --multi --no-margin --no-border \
  --no-preview --no-header-lines \
  "${opt_flags[@]}" \
  --expect ctrl-y \
  --header "Enter: Open URL / CTRL-Y: Copy to clipboard / TAB: Multi" \
  --header-first \
  --info inline-right \
  --padding 0,1,0,1 \
  ${fzf_extra_opts:-})
fzf_status=$?
if [[ "$fzf_status" -ne 0 ]]; then
  [[ "$fzf_status" -eq 1 || "$fzf_status" -eq 130 ]] && exit 0
  fail "fzf exited with status $fzf_status"
fi

pressed_key="${selection%%$'\n'*}"
chosen=""
[[ "$selection" == *$'\n'* ]] && chosen="${selection#*$'\n'}"
[[ -z "$chosen" ]] && exit 0

copy_text() {
  local text="$1"
  if [[ -n "$copy_override" ]]; then
    printf '%s' "$text" | eval "$copy_override"
    return $?
  fi
  if [[ -n "$rexclip_path" && -x "$rexclip_path" ]]; then
    printf '%s' "$text" | "$rexclip_path" set
    return $?
  fi
  if command -v pbcopy >/dev/null 2>&1; then
    printf '%s' "$text" | pbcopy
    return $?
  fi
  if [[ -x /mnt/c/WINDOWS/system32/clip.exe ]]; then
    printf '%s' "$text" | /mnt/c/WINDOWS/system32/clip.exe
    return $?
  fi
  if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-copy >/dev/null 2>&1; then
    printf '%s' "$text" | wl-copy
    return $?
  fi
  if [[ -n "${DISPLAY:-}" ]] && command -v xclip >/dev/null 2>&1; then
    printf '%s' "$text" | xclip -selection clipboard
    return $?
  fi
  if [[ -n "${DISPLAY:-}" ]] && command -v xsel >/dev/null 2>&1; then
    printf '%s' "$text" | xsel --clipboard --input
    return $?
  fi
  if command -v base64 >/dev/null 2>&1 && [[ -w /dev/tty ]]; then
    local b64
    b64=$(printf '%s' "$text" | base64 | tr -d '\r\n')
    printf '\033]52;c;%s\a' "$b64" > /dev/tty
    return 0
  fi
  fail "no clipboard helper found (rexclip.exe / pbcopy / clip.exe / wl-copy / xclip / OSC 52)"
}

open_one() {
  local target="$1"
  if [[ "$target" =~ ^(https?://)0\.0\.0\.0(:[0-9]+)?(/.*)?$ ]]; then
    target="${BASH_REMATCH[1]}localhost${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
  fi

  if [[ -n "$open_override" ]]; then
    nohup $open_override "$target" >/dev/null 2>&1 &
    return 0
  fi

  if [[ "$local_win" != "1" && -n "${REX_BLOCK:-}" ]]; then
    local rb
    rb=$(find_rex)
    if [[ -n "$rb" ]] && "$rb" open "$target" >/dev/null 2>&1; then
      return 0
    fi
  fi

  if [[ -x /mnt/c/WINDOWS/system32/rundll32.exe ]]; then
    /mnt/c/WINDOWS/system32/rundll32.exe url.dll,FileProtocolHandler "$target" >/dev/null 2>&1
    return 0
  fi
  if command -v open >/dev/null 2>&1; then
    open "$target" >/dev/null 2>&1
    return 0
  fi
  if command -v xdg-open >/dev/null 2>&1; then
    nohup xdg-open "$target" >/dev/null 2>&1 &
    return 0
  fi
  if [[ -n "${BROWSER:-}" ]]; then
    nohup "$BROWSER" "$target" >/dev/null 2>&1 &
    return 0
  fi
  fail "no URL opener found (rex open / rundll32.exe / open / xdg-open / $BROWSER)"
}

if [[ "$pressed_key" == "ctrl-y" ]]; then
  copy_text "$chosen"
else
  while IFS= read -r u; do
    [[ -n "$u" ]] && open_one "$u"
  done <<< "$chosen"
  wait
fi
]=]

-- ============================================================================
-- Setup & Action Registration
-- ============================================================================

local function clamp_fraction(v, default)
  if type(v) == "number" and v > 0 and v <= 1 then return v end
  return default
end

local function write_win_temp_urls(urls)
  local tmp_dir = os.getenv("TEMP") or os.getenv("TMP")
  if not tmp_dir or tmp_dir == "" then return nil, nil end
  local name = string.format("rex-fzf-url-%d-%d.txt", os.time(), math.random(100000, 999999))
  local win_path = tmp_dir:gsub("[\\/]+$", "") .. "\\" .. name
  local f = io.open(win_path, "wb")
  if not f then return nil, nil end
  f:write(table.concat(urls, "\n"), "\n")
  f:close()
  return win_path, to_wsl_path(win_path)
end

local function cap_urls_payload(urls, max_bytes)
  local kept, total = {}, 0
  for _, u in ipairs(urls) do
    local add = #u + 1
    if total + add > max_bytes and #kept > 0 then break end
    kept[#kept + 1] = u
    total = total + add
  end
  return table.concat(kept, "\n")
end

function M.setup(opts)
  opts = opts or {}
  for _, k in ipairs({ "open_cmd", "copy_cmd", "fzf_path", "fzf_options", "wsl_exe", "rexclip_path" }) do
    if opts[k] ~= nil and type(opts[k]) ~= "string" then
      error("fzf-url: " .. k .. " must be a string", 0)
    end
  end

  local max_width = clamp_fraction(opts.max_width, DEFAULT_MAX_WIDTH)
  local max_height = clamp_fraction(opts.max_height, DEFAULT_MAX_HEIGHT)
  local max_scrollback = (type(opts.max_scrollback) == "number" and opts.max_scrollback >= 1024)
    and math.floor(opts.max_scrollback) or DEFAULT_MAX_SCROLLBACK
  local patterns = {}
  for k, v in pairs(DEFAULT_PATTERNS) do patterns[k] = v end
  for k, v in pairs(opts.patterns or {}) do patterns[k] = v end
  local compiled_extras = compile_extra_patterns(opts.extra_patterns)

  local wsl_exe = opts.wsl_exe or "wsl.exe"
  local rexclip_wsl = opts.rexclip_path or default_rexclip_wsl_path()
  local win_rex_wsl = default_win_rex_wsl_path()

  rex.action({
    name = "fzf_url",
    title = "Find URLs in Pane",
    description = "Pick a URL from the focused pane's scrollback with fzf, then open (Enter) or copy (Ctrl+Y) it.",
    keywords = "url link fzf browser open copy pane scrollback osc8",
    run = function(ctx)
      if not ctx.block_id then
        error("fzf-url: no focused pane", 0)
      end

      local text, err = read_stream(ctx.block_id, max_scrollback, "text", true)
      if text == nil then
        error("fzf-url: " .. tostring(err), 0)
      end

      local vt_text = nil
      if patterns.osc8 then
        vt_text = read_stream(ctx.block_id, max_scrollback, "vt", false)
      end

      local urls = extract_urls(text, vt_text, patterns, compiled_extras)
      local win = estimate_window(ctx.block_id)
      local use_local_wsl = IS_WINDOWS and (ctx.server == nil)

      if #urls == 0 then
        local toast_bounds = compute_toast_bounds(win, "No URLs found.")
        local toast_cmd
        if use_local_wsl then
          toast_cmd = { wsl_exe, "-e", "bash", "-c", TOAST_SH, "fzf-url-toast", "No URLs found.", ctx.block_id, win_rex_wsl }
        else
          toast_cmd = { "bash", "-c", TOAST_SH, "fzf-url-toast", "No URLs found.", ctx.block_id, "" }
        end
        rex.session.new_layer({
          window_id = win.window_id,
          bounds = toast_bounds,
          focus = true,
          layout = {
            block = {
              flavor = SHELL,
              label = "fzf-url",
              options = { command = toast_cmd },
            },
          },
        })
        return
      end

      local bounds = compute_picker_bounds(win, urls, max_width, max_height)
      local cmd
      local win_tmp = nil

      if use_local_wsl then
        local wsl_tmp
        win_tmp, wsl_tmp = write_win_temp_urls(urls)
        local mode_arg = wsl_tmp and "--file" or "inline"
        local payload_arg = wsl_tmp or cap_urls_payload(urls, 20 * 1024)
        cmd = {
          wsl_exe, "-e", "bash", "-c", PICKER_SH, "fzf-url",
          mode_arg,
          payload_arg,
          ctx.block_id,
          opts.open_cmd or "",
          opts.copy_cmd or "",
          opts.fzf_path or "",
          opts.fzf_options or "",
          win_rex_wsl,
          rexclip_wsl,
          "1",
        }
      else
        cmd = {
          "bash", "-c", PICKER_SH, "fzf-url",
          "inline",
          cap_urls_payload(urls, MAX_ARGV_BYTES),
          ctx.block_id,
          opts.open_cmd or "",
          opts.copy_cmd or "",
          opts.fzf_path or "",
          opts.fzf_options or "",
          "",
          rexclip_wsl,
          "0",
        }
      end

      local _, layer_err = rex.session.new_layer({
        window_id = win.window_id,
        bounds = bounds,
        focus = true,
        layout = {
          block = {
            flavor = SHELL,
            label = "fzf-url",
            options = { command = cmd },
          },
        },
      })
      if layer_err ~= nil then
        if win_tmp then os.remove(win_tmp) end
        error("fzf-url: " .. tostring(layer_err), 0)
      end
    end,
  })

  if opts.key ~= nil then
    rex.bind(opts.key, "fzf_url")
  end
end

-- Exported internals for unit testing
M._extract_urls = extract_urls
M._trim_url = trim_url
M._compile_extra_patterns = compile_extra_patterns
M._extract_osc8_from_vt = extract_osc8_from_vt
M._display_width = display_width
M._compute_picker_bounds = compute_picker_bounds
M._to_wsl_path = to_wsl_path
M._PICKER_SH = PICKER_SH
M._TOAST_SH = TOAST_SH

return M
