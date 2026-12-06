-- System-wide Neovim config, loaded by programs.neovim in
-- hosts/nixos/configuration.nix (so it also applies to `sudo nvim`).
-- Changes here need `sudo nixos-rebuild switch`; editing this file alone
-- does not affect a running/new nvim until then.

-- Clipboard ------------------------------------------------------------------
-- y / d / c / p use the system clipboard (the one Ctrl+C / Ctrl+V use), via
-- wl-copy / wl-paste from wl-clipboard (environment.systemPackages).
vim.opt.clipboard = "unnamedplus"

-- Transparent background ---------------------------------------------------
-- kitty's own background (background_opacity 0.85) shows through, matching
-- the other terminals. Re-applied after every :colorscheme change.
local groups = {
  "Normal", "NormalNC", "NormalFloat", "FloatBorder",
  "SignColumn", "LineNr", "CursorLineNr", "FoldColumn",
  "EndOfBuffer", "MsgArea", "WinSeparator",
}
local function transparent()
  for _, name in ipairs(groups) do
    local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
    hl.bg, hl.ctermbg = "NONE", "NONE"
    vim.api.nvim_set_hl(0, name, hl)
  end
end
vim.api.nvim_create_autocmd("ColorScheme", { callback = transparent })
transparent()

-- LSP ----------------------------------------------------------------------
-- Server binaries come from environment.systemPackages.
vim.lsp.enable({
  "pyright", "ruff", "ts_ls", "lua_ls", "clangd",
  "rust_analyzer", "gopls", "nixd",
})

vim.o.completeopt = "menu,menuone,noinsert,popup"
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if client:supports_method("textDocument/completion") then
      vim.lsp.completion.enable(true, client.id, args.buf, { autotrigger = true })
    end
  end,
})

-- Diagnostics (errors / warnings) ------------------------------------------
-- Since nvim 0.11 the message text is hidden by default; show it again.
vim.diagnostic.config({
  virtual_text = { prefix = "●" }, -- message at the end of the line
  severity_sort = true,            -- errors win over warnings
  underline = true,
  float = { border = "rounded", source = true },
})
-- gl: full message in a popup   ]d / [d: next / previous diagnostic
vim.keymap.set("n", "gl", vim.diagnostic.open_float, { desc = "Show diagnostic" })

-- Yazi ---------------------------------------------------------------------
-- yazi.nvim (programs.neovim plugins); the yazi binary is in systemPackages.
-- \- opens yazi at the current file. Opening a directory (`nvim .`,
-- `:e dir/`) shows yazi instead of netrw, which is turned off here.
vim.g.loaded_netrwPlugin = 1
local yazi_ok, yazi = pcall(require, "yazi")
if yazi_ok then
  yazi.setup({ open_for_directories = true })
  vim.keymap.set("n", "-", "<cmd>Yazi<cr>", { desc = "Open yazi at the current file" })
end

-- Tree-sitter --------------------------------------------------------------
-- Highlighting for every filetype that has a parser.
vim.api.nvim_create_autocmd("FileType", {
  callback = function(args) pcall(vim.treesitter.start, args.buf) end,
})

-- Colors -------------------------------------------------------------------
-- Tokyo Night that follows the wallpaper: every color's hue is rotated by
-- the SAME amount (accent hue minus Tokyo Night blue, times the "harmony"
-- strength from DMS settings), so contrast is preserved.
-- Also turns Tokyo Night's orange into sky blue.
local ok, base46 = pcall(require, "base46")
if ok then
  local C = require("base46.colors")
  local get_builtin = base46.get_builtin_theme
  local recolor = { ["#ff9e64"] = "#7dcfff" }

  local function map_strings(t, f)
    for k, v in pairs(t) do
      if type(v) == "table" then map_strings(v, f)
      elseif type(v) == "string" then t[k] = f(v) end
    end
  end

  base46.get_builtin_theme = function(name)
    local t = get_builtin(name)
    if t and name == "tokyonight" then
      t = vim.deepcopy(t)
      map_strings(t, function(v) return recolor[v:lower()] or v end)
    end
    return t
  end

  local _, _, ref_hue = C.hex2jch("#7aa2f7")
  base46.theme_harmonize = function(tbl, accent, strength)
    local _, _, accent_hue = C.hex2jch(accent)
    if not accent_hue then return tbl end
    local shift = ((accent_hue - ref_hue + 180) % 360 - 180) * (strength or 1)
    map_strings(tbl, function(v)
      if not v:match("^#%x%x%x%x%x%x$") then return v end
      local j, c, h = C.hex2jch(v)
      if not j then return v end
      return C.jch2hex(j, c, (h + shift) % 360)
    end)
    return tbl
  end
end

-- Use dms when available (your user); otherwise (e.g. root) fall back to
-- plain Tokyo Night from base46, which is installed system-wide.
if not pcall(vim.cmd.colorscheme, "dms") then
  pcall(function()
    require("base46").load("tokyonight")
    vim.g.colors_name = "tokyonight"
    vim.api.nvim_exec_autocmds("ColorScheme", {}) -- re-apply transparency
  end)
end
