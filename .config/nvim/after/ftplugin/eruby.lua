-- ERB-aware commenting for .html.erb files.
-- Lines with ERB tags toggle  <%  <->  <%#  (gcc's default would wrap them in
-- <%# ... %> and break at the first %>). Plain HTML lines keep the default
-- <!-- --> commenting.

local comment = require("vim._comment")

local function has_erb(line)
  return line:find("<%%[^%%]") ~= nil
end

local function erb_commented(line)
  -- every ERB tag on the line is already a <%# comment
  return not line:gsub("<%%#", ""):find("<%%[^%%]")
end

local function toggle_range(l1, l2)
  local lines = vim.api.nvim_buf_get_lines(0, l1 - 1, l2, false)

  -- one direction for the whole range: uncomment only if every ERB line is commented
  local uncomment = true
  for _, line in ipairs(lines) do
    if has_erb(line) and not erb_commented(line) then
      uncomment = false
      break
    end
  end

  for i, line in ipairs(lines) do
    local lnum = l1 + i - 1
    if has_erb(line) then
      local new
      if uncomment then
        new = line:gsub("<%%#", "<%%")
      else
        new = line:gsub("<%%([^#%%])", "<%%#%1")
      end
      vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, { new })
    elseif line:match("%S") then
      comment.toggle_lines(lnum, lnum, { lnum, 0 })
    end
  end
end

_G.ErbCommentOperator = function(mode)
  if mode == nil then
    vim.o.operatorfunc = "v:lua.ErbCommentOperator"
    return "g@"
  end
  toggle_range(vim.fn.line("'["), vim.fn.line("']"))
end

local opts = { buffer = true, expr = true, desc = "Toggle comment (ERB-aware)" }
vim.keymap.set({ "n", "x" }, "gc", _G.ErbCommentOperator, opts)
vim.keymap.set("n", "gcc", function()
  return _G.ErbCommentOperator() .. "_"
end, { buffer = true, expr = true, desc = "Toggle comment line (ERB-aware)" })
