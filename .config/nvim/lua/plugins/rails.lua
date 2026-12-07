-- Rails, on top of the lang.ruby extra (ruby-lsp, rubocop, erb-formatter/erb-lint,
-- rdbg debugger, neotest-rspec).
-- For model/route/schema awareness in the LSP, add `gem "ruby-lsp-rails", group: :development`
-- to the app's Gemfile; ruby-lsp picks it up automatically.
local has_solargraph = vim.fn.executable("solargraph") == 1

return {
  -- :A / :R alternate/related file (model <-> test, controller <-> view),
  -- :Emodel, :Econtroller, :Eview ..., `gf` on partials/associations, :Rails generate
  { "tpope/vim-rails", lazy = false },

  -- Auto-insert `end` after def/do/if/class
  { "brianhuster/treesitter-endwise.nvim" },

  -- Run the app's own rubocop (pinned version + rubocop-rails etc. from its Gemfile)
  -- instead of Mason's global one, and keep ruby-lsp from reporting the same offenses twice.
  --
  -- Completion: ruby-lsp only sees statically defined methods, so it can't complete
  -- Rails' runtime ones (column attributes like `@wishlist.name`, `Model.where/all/order`).
  -- When `solargraph` is on PATH (`gem install solargraph solargraph-rails`, plus a
  -- `.solargraph.yml` with `plugins: [solargraph-rails]` in the app), it handles completion
  -- in .rb files (see the blink.cmp filter below); in .erb files,
  -- which solargraph doesn't support, lua/rails_erb.lua does. ruby-lsp keeps hover, definition, references, rename, etc.
  --
  -- ERB: `html` (tags/attributes) and `emmet_language_server` (`ul>li*3` expansion)
  -- also attach to eruby buffers.
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        tailwindcss = {
          -- K also works on the app's own classes
          keys = {
            {
              "K",
              function()
                require("css_hover").hover()
              end,
              desc = "Hover",
            },
          },
        },
        rubocop = { cmd = { "bundle", "exec", "rubocop", "--lsp" }, mason = false },
        ruby_lsp = { init_options = { linters = {} } },
        html = { filetypes = { "html", "eruby" } },
        emmet_language_server = { filetypes = { "html", "eruby", "css" } },
        solargraph = {
          enabled = has_solargraph,
          mason = false,
          init_options = { formatting = false },
          settings = { solargraph = { diagnostics = false } },
          -- completion only, so ruby-lsp's hover/definition/etc. aren't duplicated
          on_init = function(client)
            for _, cap in ipairs({
              "hoverProvider",
              "definitionProvider",
              "referencesProvider",
              "renameProvider",
              "documentSymbolProvider",
              "workspaceSymbolProvider",
              "signatureHelpProvider",
              "documentFormattingProvider",
              "documentRangeFormattingProvider",
              "foldingRangeProvider",
            }) do
              client.server_capabilities[cap] = nil
            end
          end,
        },
      },
    },
  },

  -- In .rb files, show solargraph's completions instead of ruby-lsp's (no duplicates).
  -- In .erb files, add Rails completion inside <% %> (lua/rails_erb.lua) and hide HTML/emmet there.
  {
    "saghen/blink.cmp",
    optional = true,
    opts = {
      -- no automatic `()` in views: `link_to "Home"`, not `link_to()`
      completion = { accept = { auto_brackets = { blocked_filetypes = { "eruby" } } } },
      sources = {
        per_filetype = { eruby = { inherit_defaults = true, "rails_erb" } },
        providers = {
          rails_erb = { name = "Rails", module = "rails_erb", async = true, score_offset = 5 },
          lsp = {
            transform_items = function(ctx, items)
              local hidden = {}
              local ft = vim.bo[ctx.bufnr].filetype
              if ft == "ruby" and has_solargraph then
                hidden = { ruby_lsp = true }
              elseif ft == "eruby" and require("rails_erb").ruby_before_cursor(ctx.bufnr, ctx.cursor[1], ctx.cursor[2]) then
                hidden = { html = true, emmet_language_server = true }
              end
              return vim.tbl_filter(function(item)
                return not hidden[item.client_name]
              end, items)
            end,
          },
        },
      },
    },
  },

  -- ERB highlighting; treesitter's ruby indent is unreliable, so vim's regex indent handles ruby
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = { "embedded_template" },
      indent = { disable = { "ruby" } },
    },
  },

  -- Rails YAML files (database.yml, fixtures, config/*.yml) get filetype `eruby.yaml`,
  -- and the ruby extra's erb_format would reflow them into broken YAML. Don't format them.
  -- (A function, not `{}`: conform skips empty tables and falls back to the `eruby` formatter.)
  {
    "stevearc/conform.nvim",
    opts = {
      formatters = {
        -- npm install -g @herb-tools/formatter
        herb_format = {
          command = "herb-format",
          args = { "-", "--max-line-length", "120" },
          -- not text emails etc., where line breaks matter
          condition = function(_, ctx)
            return ctx.filename:match("%.html%.erb$") ~= nil
          end,
        },
      },
      formatters_by_ft = {
        -- Instead of the ruby extra's erb_format, which misindents Ruby arguments, splits inline
        -- text and crashes on some layouts. "never": don't fall back to the HTML language server.
        eruby = { "herb_format", lsp_format = "never" },
        ["eruby.yaml"] = function()
          return {}
        end,
      },
    },
  },

  -- Minitest is the Rails default; rspec is already covered by the ruby extra
  {
    "nvim-neotest/neotest",
    optional = true,
    dependencies = { "zidhuss/neotest-minitest" },
    opts = { adapters = { ["neotest-minitest"] = {} } },
  },
}
