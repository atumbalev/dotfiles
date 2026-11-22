-- Browser sign-in for leetcode.nvim: instead of pasting a cookie, open a browser on a
-- dedicated profile, let the user log in, and read the session from the profile's
-- cookie database (see login.mjs). Once logged in there, later refreshes
-- (`:Leet cookie update`, expired sessions) are silent, because the profile keeps the session.
--
-- Must be set up *before* require("leetcode").setup(): the menu pages capture
-- cmd.cookie_prompt when they're first required.

local M = {}

M.opts = {
  browser = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  profile = vim.fn.stdpath("data") .. "/leetcode/browser-profile",
  -- seconds to wait for you to log in
  timeout = 600,
}

local script = vim.fs.joinpath(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2)), "login.mjs")

---@param silent boolean
---@param on_done fun(cookie: string|nil, err: string|nil)
local function fetch(silent, on_done)
  local config = require("leetcode.config")
  local argv = {
    "node", script,
    "--browser", M.opts.browser,
    "--profile", M.opts.profile,
    "--domain", config.domain,
    "--timeout", tostring(M.opts.timeout),
  }
  if silent then
    table.insert(argv, "--silent")
  end

  vim.system(argv, { text = true }, vim.schedule_wrap(function(res)
    if res.code == 0 and res.stdout ~= "" then
      on_done(res.stdout)
    else
      on_done(nil, vim.trim(res.stderr or ""))
    end
  end))
end

function M.setup(opts)
  M.opts = vim.tbl_extend("force", M.opts, opts or {})

  local cmd = require("leetcode.command")
  local log = require("leetcode.logger")
  local paste_prompt = cmd.cookie_prompt

  -- callbacks of everyone waiting on the sign-in in flight; nil when none is running.
  -- The plugin can hit an expired session from several requests at once.
  local waiting

  local function finish(success)
    local cbs = waiting
    waiting = nil
    for _, cb in ipairs(cbs) do
      pcall(cb, success)
    end
  end

  ---@param cb? function
  local function browser_prompt(cb)
    if waiting then
      table.insert(waiting, cb or function() end)
      return
    end
    waiting = { cb or function() end }

    -- reads config.storage at require time, so only after leetcode's setup
    local cookie = require("leetcode.cache.cookie")

    local function succeed()
      log.info("Sign-in successful")
      cmd.start_user_session()
      finish(true)
    end

    local function interactive()
      log.info("Log in to LeetCode in the browser window — it closes by itself once you're signed in")
      fetch(false, function(str, err)
        local serr = str and cookie.set(str) or err
        if not serr then
          return succeed()
        end
        log.error("Browser sign-in failed: " .. serr .. " — falling back to pasting a cookie")
        paste_prompt(finish)
      end)
    end

    -- try the session already stored in the profile first, without a window
    fetch(true, function(str)
      if str and not cookie.set(str) then
        return succeed()
      end
      interactive()
    end)
  end

  cmd.cookie_prompt = browser_prompt
  cmd.commands.cookie.update = { browser_prompt }
  cmd.commands.cookie.paste = { paste_prompt }
end

return M
