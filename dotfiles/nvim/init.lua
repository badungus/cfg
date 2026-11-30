-- Transparent background: let kitty's own background (background_opacity
-- 0.85 in ~/.config/kitty/kitty.conf) show through, so nvim matches the
-- other terminals. Re-applied after every :colorscheme change.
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
