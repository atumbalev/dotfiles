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
  -- `.solargraph.yml` with `plugins: [solargraph-rails]` in the app), it takes over
  -- completion only; ruby-lsp keeps hover, definition, references, rename, etc.
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        rubocop = { cmd = { "bundle", "exec", "rubocop", "--lsp" }, mason = false },
        ruby_lsp = {
          init_options = {
            linters = {},
            enabledFeatures = { completion = not has_solargraph },
          },
        },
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
      formatters_by_ft = {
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
