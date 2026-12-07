-- `K` on one of the project's own CSS classes (`.btn { ... }`) shows its rule: the Tailwind
-- language server only knows utilities. Anything else gets the normal LSP hover.
local M = {}

local function class_under_cursor()
  local line, col = vim.api.nvim_get_current_line(), vim.api.nvim_win_get_cursor(0)[2] + 1
  local from = 1
  while true do
    local s, e = line:find("[%w_-]+", from)
    if not s or s > col then
      return nil
    end
    if col <= e then
      -- only inside quotes, where class lists are
      local _, quotes = line:sub(1, s - 1):gsub("[\"']", "")
      return quotes % 2 == 1 and line:sub(s, e) or nil
    end
    from = e + 1
  end
end

-- Every rule whose selector mentions .class
local function rules(text, class)
  local found = {}
  local lines = vim.split(text, "\n")
  local i = 1
  while i <= #lines do
    local selector = lines[i]:match("^%s*([^@{}/*][^{}]*){")
    if selector and (selector .. " "):find("%." .. vim.pesc(class) .. "[^%w_-]") then
      local indent, depth = lines[i]:match("^%s*"), 0
      repeat
        local line = lines[i]
        depth = depth + select(2, line:gsub("{", "")) - select(2, line:gsub("}", ""))
        -- one utility per line inside @apply is easier to read
        local pad, apply = line:match("^(%s*)@apply%s+(.-);%s*$")
        if apply then
          pad = pad:sub(#indent + 1)
          found[#found + 1] = pad .. "@apply"
          for _, utility in ipairs(vim.split(apply, "%s+")) do
            found[#found + 1] = pad .. "  " .. utility
          end
          found[#found] = found[#found] .. ";"
        else
          found[#found + 1] = line:sub(#indent + 1)
        end
        i = i + 1
      until depth <= 0 or i > #lines
    else
      i = i + 1
    end
  end
  return found
end

function M.hover()
  local class, root = class_under_cursor(), vim.fs.root(0, { "Gemfile", ".git" })
  if class and root then
    for _, file in ipairs(vim.fn.globpath(root .. "/app/assets", "{tailwind,stylesheets}/**/*.css", true, true)) do
      local found = rules(table.concat(vim.fn.readfile(file), "\n"), class)
      if #found > 0 then
        local text = vim.list_extend({ "```css" }, found)
        vim.list_extend(text, { "```", vim.fs.basename(file) })
        vim.lsp.util.open_floating_preview(text, "markdown", { border = "rounded", focus_id = "css_hover" })
        return
      end
    end
  end
  vim.lsp.buf.hover()
end

return M
