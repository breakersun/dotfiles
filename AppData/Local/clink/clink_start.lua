os.setenv("CLAUDE_CODE_NEW_INIT", "1")

os.setenv("MCP_OCR_PROVIDER", "custom")

-- Load secrets from separate file (not versioned)
local script_dir = debug.getinfo(1, "S").source:match("^@(.*)[\\/]")
local secrets_path = script_dir .. "\\secrets.lua"
local secrets = dofile(secrets_path) or {}

os.setenv("MCP_OCR_API_KEY", secrets.ocr)
os.setenv("MCP_OCR_BASE_URL", "https://api.lkeap.cloud.tencent.com/plan/v3")
os.setenv("MCP_OCR_MODEL", "kimi-k2.5")

-- onfilterinput (not onendedit): returned string replaces the input line, so
-- cmd.exe never tries to execute the pseudo-command itself.
clink.onfilterinput(function(line)
    local superclaude_args = line:match("^%s*superclaude%s*(.*)$")
    if superclaude_args then
        print("[+] Starting superclaude...")
        return 'claude --dangerously-skip-permissions ' .. superclaude_args, false
    end
end)
