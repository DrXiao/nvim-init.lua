-- == Bootstrap lazy.nvim ======================================================

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end

vim.opt.rtp:prepend(lazypath)

-- == Plugins ==================================================================

require("lazy").setup({
  {
    "nvim-tree/nvim-tree.lua",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      -- herdr (terminal workspace manager) sets HERDR_ENV=1 in its panes.
      -- Its sidebar occupies the left side of the screen; the terminal sits
      -- to the right. We query herdr's layout API to get exact dimensions and
      -- adjust nvim-tree so the editor always occupies 65% of the full screen.
      --
      -- Layout: |<-- herdr H -->|<-- nvim-tree N -->|<-- editor E -->|
      --         |<-------------- full screen S = H + T ------------->|
      --         |<--------- terminal T (vim.o.columns) ------------->|
      --
      -- Goal: E = 0.65 * S  ->  N = T - 0.65 * S

      local MIN_TREE_WIDTH = 10
      local _herdr_H = nil  -- cached herdr sidebar width (columns)

      local function is_in_herdr()
        return os.getenv("HERDR_ENV") == "1"
      end

      -- Query herdr API for the sidebar width (area.x) of the current workspace.
      -- Returns nil on any error so callers can fall back gracefully.
      local function fetch_herdr_sidebar_width()
        local out = vim.fn.system("herdr api snapshot 2>/dev/null")
        if vim.v.shell_error ~= 0 then return nil end
        local ok, data = pcall(vim.json.decode, out)
        if not ok or type(data) ~= "table" then return nil end
        local layouts = vim.tbl_get(data, "result", "snapshot", "layouts")
        if not layouts then return nil end
        local ws = os.getenv("HERDR_WORKSPACE_ID")
        for _, layout in ipairs(layouts) do
          if layout.workspace_id == ws and layout.area then
            return layout.area.x
          end
        end
        if layouts[1] and layouts[1].area then  -- fallback: first layout
          return layouts[1].area.x
        end
        return nil
      end

      -- Width is evaluated lazily (as a function) so nvim-tree calls it at
      -- open time, after vim is fully initialised and herdr API is available.
      local function get_tree_width()
        local T = vim.o.columns
        if not is_in_herdr() then
          return math.floor(T * 0.35)
        end
        if _herdr_H == nil then
          _herdr_H = fetch_herdr_sidebar_width() or 0
        end
        local H = _herdr_H
        if H <= 0 then
          H = 26
        end
        local S = T + H
        local tree_width = math.floor(T - 0.65 * S)
        return math.max(MIN_TREE_WIDTH, math.min(tree_width, math.floor(T * 0.5)))
      end

      require('nvim-tree').setup {
        view = {
          width = function() return get_tree_width() end,
          side   = "left",
        },
        git = {
          enable = true,
          ignore = false,
        },
        update_focused_file = {
          enable      = true,
          update_root = true,
        },
        respect_buf_cwd  = true,
        sync_root_with_cwd = true,
      }

      -- Auto-open on startup; skip when herdr mode yields a too-narrow tree.
      vim.api.nvim_create_autocmd("VimEnter", {
        callback = function()
          if is_in_herdr() and get_tree_width() <= MIN_TREE_WIDTH then return end
          require("nvim-tree.api").tree.open()
        end,
      })

      -- Re-apply width on terminal resize; invalidate the cached sidebar width
      -- so the next get_tree_width() re-queries herdr if the layout changed.
      vim.api.nvim_create_autocmd("VimResized", {
        callback = function()
          _herdr_H = nil
          local view = require("nvim-tree.view")
          if view.is_visible() then
            view.close()
            if not (is_in_herdr() and get_tree_width() <= MIN_TREE_WIDTH) then
              require("nvim-tree.api").tree.open()
            end
          end
        end,
      })
    end,
  },

  {
    "DrXiao/nvim-enpfr",
    config = function()
      require("enpfr").setup({
        keymap = "<F4>",
        config_keymap = "<F5>"
      })
    end,
  },

  {
    "OXY2DEV/markview.nvim",
    lazy = false,
  },

  { 
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000
  },
}, {
  install = {
    colorscheme = { "habamax" },
  },
  checker = {
    enabled = false,
  },
})

vim.cmd.colorscheme("catppuccin")

-- == Options ==================================================================

vim.g.loaded_netrw       = 1
vim.g.loaded_netrwPlugin = 1

vim.o.number = true

vim.opt.exrc   = true
vim.opt.secure = true
vim.opt.clipboard = "unnamedplus"

-- == Global config ============================================================

-- Set indentation for JSON, YAML, TOML, JavaScript, and TypeScript files to 2 spaces.
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "json", "jsonc", "yaml", "toml", "javascript", "typescript" },
  callback = function()
    vim.bo.expandtab = true
    vim.bo.shiftwidth = 2
    vim.bo.tabstop = 2
    vim.bo.softtabstop = 2
  end,
})

-- == Keymaps ==================================================================

local map = function(mode, lhs, rhs, opts)
  vim.keymap.set(mode, lhs, rhs, vim.tbl_extend("force", { noremap = true, silent = true }, opts or {}))
end

-- <F1>: shows hint messages for F1 ~ F12 and their corresponding functions
-- <F2>: toggles Nvim Tree
-- <F3>: toggles the line numbers
-- <F4>: nvim-enpfr: calls the specified AI model to proofread
-- <F5>: nvim-enpfr: configures nvim-enpfr
-- <F6> ~ <F12>: currently unused

local key_hints = {
  { "<F1>", "show this hint" },
  { "<F2>", "toggle NvimTree" },
  { "<F3>", "toggle line numbers" },
  { "<F4>", "nvim-enpfr: proofread with AI" },
  { "<F5>", "nvim-enpfr: configure nvim-enpfr" },
  { "<F6>", "unused" },
  { "<F7>", "unused" },
  { "<F8>", "unused" },
  { "<F9>", "unused" },
  { "<F10>", "unused" },
  { "<F11>", "unused" },
  { "<F12>", "unused" },
}

local hint_win = nil

local function show_key_hints()
  -- Toggle off when the hint window is already open.
  if hint_win and vim.api.nvim_win_is_valid(hint_win) then
    vim.api.nvim_win_close(hint_win, true)
    hint_win = nil
    return
  end

  local lines, width = {}, 0
  for _, hint in ipairs(key_hints) do
    local line = string.format("  %-5s %s", hint[1], hint[2])
    lines[#lines + 1] = line
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end
  width = width + 2
  local height = #lines

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"

  hint_win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = " Function Keys ",
    title_pos = "center",
  })

  local function close()
    if hint_win and vim.api.nvim_win_is_valid(hint_win) then
      vim.api.nvim_win_close(hint_win, true)
    end
    hint_win = nil
  end

  local close_opts = { buffer = buf, nowait = true, silent = true }
  vim.keymap.set("n", "q", close, close_opts)
  vim.keymap.set("n", "<Esc>", close, close_opts)
  vim.keymap.set("n", "<F1>", close, close_opts)
end

map('n', '<F1>', show_key_hints, { desc = 'Show function key hints' })
map('n', '<F2>', ':NvimTreeToggle<CR>', { desc = 'Toggle NvimTree' })
map('n', '<F3>', function() vim.o.number = not vim.o.number end, { desc = 'Toggle line numbers' })

-- == Local project config =====================================================

-- Walk up from cwd and source the first .nvim.lua found.
local function load_parent_nvimrc()
  local dir = vim.fn.getcwd()
  while dir ~= "/" do
    local candidate = dir .. "/.nvim.lua"
    if vim.fn.filereadable(candidate) == 1 then
      dofile(candidate)
      return
    end
    dir = vim.fn.fnamemodify(dir, ":h")
  end
end

load_parent_nvimrc()
