return {
  "OXY2DEV/markview.nvim",
  lazy = false, -- Recommended
  dependencies = {
    "nvim-treesitter/nvim-treesitter",
    "nvim-mini/mini.icons",
  },
  opts = {
    preview = {
      filetypes = { "markdown", "mdx" },
      ignore_buftypes = {},
    },
  },
  keys = {
    { "<leader>mp", "<cmd>Markview splitToggle<CR>", desc = "Toggle markdown preview" },
  },
}
