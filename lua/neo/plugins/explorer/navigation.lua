-- herdr panes nested in a Rex pane inherit REX_BLOCK, so the innermost multiplexer wins.
local in_herdr = vim.env.HERDR_PANE_ID ~= nil
local in_rex = not in_herdr and vim.env.REX_BLOCK ~= nil

local function move(direction)
  return function()
    require("smart-splits")["move_cursor_" .. direction]()
  end
end

return {
  {
    "paulbkim-dev/vim-herdr-navigation",
    event = "VeryLazy",
    cond = in_herdr,
    config = function(plugin)
      dofile(plugin.dir .. "/editor/nvim.lua")

      -- The plugin only maps normal mode; herdr forwards these keys to nvim in any mode.
      for _, lhs in ipairs({ "<C-h>", "<C-j>", "<C-k>", "<C-l>" }) do
        local map = vim.fn.maparg(lhs, "n", false, true)
        vim.keymap.set("x", lhs, map.callback, { silent = true, desc = map.desc })
      end
    end,
  },
  {
    "smart-splits-nvim/smart-splits.nvim",
    version = "^3.0.0",
    cond = in_rex,
    dependencies = { "rawnly/smart-splits-backend-rex" },
    opts = {
      mux = { backend = "smart-splits-backend-rex" },
    },
    keys = {
      { "<C-h>", move("left"), mode = { "n", "x" }, desc = "Move left (nvim/rex)" },
      { "<C-j>", move("down"), mode = { "n", "x" }, desc = "Move down (nvim/rex)" },
      { "<C-k>", move("up"), mode = { "n", "x" }, desc = "Move up (nvim/rex)" },
      { "<C-l>", move("right"), mode = { "n", "x" }, desc = "Move right (nvim/rex)" },
    },
  },
}
