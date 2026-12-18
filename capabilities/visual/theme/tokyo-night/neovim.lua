-- MirrorOS Tokyo Night highlight adjustments. The editor chooses and loads its own colorscheme.
local backgrounds = {
  Normal = "#1a1b26",
  SignColumn = "#1a1b26",
  CursorLine = "#1d1f2c",
  LineNr = "#1a1b26",
}
for group, background in pairs(backgrounds) do
  local highlight = vim.api.nvim_get_hl(0, { name = group, link = false })
  highlight.bg = background
  vim.api.nvim_set_hl(0, group, highlight)
end
