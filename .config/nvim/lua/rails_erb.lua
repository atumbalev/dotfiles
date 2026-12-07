-- blink.cmp source: Rails completion inside <% %> in ERB views, where ruby-lsp only knows
-- class names. The names come from the app itself (scripts/rails_erb_dump.rb), loaded in the
-- background the first time and again after saving a model, helper, controller, route or schema.
local M = {}

local Kind = vim.lsp.protocol.CompletionItemKind
local apps = {} -- app root -> { data = ..., loading = bool, waiting = { callbacks } }

local COLLECTION = { "each", "each_with_index", "map", "any?", "none?", "empty?", "count", "size", "sum", "first", "last",
  "where", "order", "limit", "includes", "find_by", "present?", "blank?" }
local RECORD = { "id", "errors", "persisted?", "new_record?", "valid?", "to_param", "present?", "blank?", "presence" }
local ERRORS = { "any?", "include?", "full_messages", "full_messages_for", "count", "each", "empty?" }
local VALUE = { "present?", "blank?", "presence", "nil?", "to_s" }

local function load(root, done)
  local app = apps[root] or { waiting = {} }
  apps[root] = app
  if app.data and not app.stale then
    return done(app.data)
  end
  if app.data then
    done(app.data) -- show the old names while reloading
  else
    table.insert(app.waiting, done)
  end
  if app.loading or (app.failed_at and vim.uv.now() - app.failed_at < 30000) then
    return
  end
  app.loading, app.stale = true, false
  local script = vim.fn.stdpath("config") .. "/scripts/rails_erb_dump.rb"
  local function finish(result)
    local json = result.stdout and result.stdout:match("RAILS_ERB_JSON(%b{})")
    local ok, data = pcall(vim.json.decode, json or "", { luanil = { object = true } })
    app.loading = false
    if ok then
      app.data, app.failed_at = data, nil
    else
      app.failed_at = vim.uv.now()
      vim.notify_once("Rails completion: couldn't load the app\n" .. (result.stderr or ""):sub(1, 300), vim.log.levels.WARN)
    end
    local waiting = app.waiting
    app.waiting = {}
    for _, callback in ipairs(waiting) do
      callback(app.data)
    end
  end
  local ok, err = pcall(vim.system, { "bin/rails", "runner", script },
    { cwd = root, text = true, timeout = 30000, env = { RAILS_ENV = "development" } }, vim.schedule_wrap(finish))
  if not ok then
    finish({ stderr = tostring(err) })
  end
end

--- The Ruby code between the last `<%` and the cursor, or nil when the cursor isn't in a tag.
function M.ruby_before_cursor(buf, row, col)
  local lines = vim.api.nvim_buf_get_lines(buf, math.max(0, row - 40), row, false)
  if #lines == 0 then
    return nil
  end
  lines[#lines] = lines[#lines]:sub(1, col)
  local code = table.concat(lines, "\n"):match(".*<%%(.*)$")
  if not code or code:find("%>", 1, true) or code:match("^#") then
    return nil
  end
  return (code:gsub("^[=-]+", ""))
end

local function in_string(code)
  local rest = code:gsub('\\.', ""):gsub('"[^"]*"', ""):gsub("'[^']*'", "")
  if rest:match("#{[^}]*$") then
    return false
  end
  return rest:find("[\"']") ~= nil
end

local function camelize(word)
  return (("_" .. word):gsub("_(%w)", string.upper))
end

local function singular(word)
  return (word:gsub("ies$", "y"):gsub("([sxz])es$", "%1"):gsub("([^s])s$", "%1"))
end

-- What `a.b.c` is: { model = "Item", many = bool }, or { list = { names } }
local function resolve(chain, data)
  local current
  for part in chain:gmatch("[^.]+") do
    local word = part:gsub("^@", "")
    local next_type
    if current and current.model and not current.many then
      for _, a in ipairs(data.models[current.model].associations) do
        if a.name == word and a.type and data.models[a.type] then
          next_type = { model = a.type, many = a.many }
        end
      end
      if word == "errors" then
        next_type = { list = ERRORS }
      end
    elseif not current and word == "Current" then
      next_type = { list = data.current }
    elseif not current and (word == "f" or word:match("form$")) then
      next_type = { list = data.form }
    end
    if not next_type and (not current or current.list == data.current) then
      if data.models[camelize(word)] then
        next_type = { model = camelize(word) }
      elseif data.models[camelize(singular(word))] then
        next_type = { model = camelize(singular(word)), many = true }
      end
    end
    current = next_type or { list = VALUE }
  end
  return current or { list = VALUE }
end

local function items_for(code, data, buf)
  local items, seen = {}, {}
  local function add(name, kind, detail, insert)
    if seen[name] then
      return
    end
    seen[name] = true
    items[#items + 1] = { label = name, filterText = insert or name, insertText = insert or name, kind = kind,
      insertTextFormat = vim.lsp.protocol.InsertTextFormat.PlainText,
      labelDetails = detail and { description = tostring(detail) } or nil }
  end
  local function add_list(names, kind)
    for _, name in ipairs(names) do
      add(name, kind)
    end
  end
  local view = vim.api.nvim_buf_get_name(buf):match("/app/views/(.+)/[^/]+$") or ""

  if code:match("@[%w_]*$") then -- @variables: from this view's controller, then from this file
    local root = vim.fs.root(buf, "config.ru")
    for _, file in ipairs({ root .. "/app/controllers/" .. view .. "_controller.rb", vim.api.nvim_buf_get_name(buf) }) do
      local f = io.open(file)
      for name in (f and f:read("a") or ""):gmatch("@([%a_][%w_]*)") do
        add("@" .. name, Kind.Variable, vim.fs.basename(file), name)
      end
      if f then
        f:close()
      end
    end
    return items
  end

  local chain = code:match("([@%w_.?]+)&?%.[%w_]*$")
  if chain then -- something.
    local type = resolve(chain, data)
    if type.list then
      add_list(type.list, Kind.Method)
    elseif type.many then
      add_list(COLLECTION, Kind.Method)
    else
      local model = data.models[type.model]
      for _, group in ipairs({ { model.columns, Kind.Field }, { model.associations, Kind.Reference }, { model.methods, Kind.Method } }) do
        for _, m in ipairs(group[1]) do
          add(m.name, group[2], m.detail)
        end
      end
      add_list(RECORD, Kind.Method)
    end
    return items
  end
  if code:match("%.[%w_]*$") then
    add_list(VALUE, Kind.Method)
    return items
  end

  if code:match("[^:%w]:[%w_]*$") then -- :symbol, e.g. form.text_field :name
    local model = data.models[camelize(singular(vim.fs.basename(view)))]
    for _, c in ipairs(model and model.columns or {}) do
      add(c.name, Kind.Field, c.detail)
    end
    return items
  end

  for args in table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):gmatch("|([%w_, ]+)|") do
    for name in args:gmatch("[%w_]+") do
      add(name, Kind.Variable, "block")
    end
  end
  for _, h in ipairs(data.helpers) do
    add(h.name, h.detail == "route" and Kind.Constant or Kind.Function, h.detail)
  end
  return items
end

function M.new()
  local self = setmetatable({}, { __index = M })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = vim.api.nvim_create_augroup("rails_erb", { clear = true }),
    pattern = { "*/app/models/*.rb", "*/app/helpers/*.rb", "*/app/controllers/*.rb", "*/config/routes.rb", "*/db/*schema.rb" },
    callback = function(event)
      local root = vim.fs.root(event.buf, "config.ru")
      if root and apps[root] then
        apps[root].stale = true
      end
    end,
  })
  return self
end

function M:enabled()
  return vim.bo.filetype == "eruby" and vim.fs.root(0, "config.ru") ~= nil
end

function M:get_trigger_characters()
  return { ".", "@", ":" }
end

function M:get_completions(ctx, callback)
  local none = { items = {}, is_incomplete_forward = true, is_incomplete_backward = true }
  local code = M.ruby_before_cursor(ctx.bufnr, ctx.cursor[1], ctx.cursor[2])
  local root = vim.fs.root(ctx.bufnr, "config.ru")
  if not code or not root or in_string(code) then
    callback(none)
    return
  end
  local called = false
  load(root, function(data)
    if called then
      return
    end
    called = true
    if not data or not vim.api.nvim_buf_is_valid(ctx.bufnr) then
      return callback(none)
    end
    callback({ items = items_for(code, data, ctx.bufnr), is_incomplete_forward = false, is_incomplete_backward = false })
  end)
end

return M
