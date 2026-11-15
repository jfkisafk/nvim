return {
  "akinsho/bufferline.nvim",
  dependencies = { "nvim-mini/mini.icons" },
  version = "*",
  event = "ColorScheme",
  config = function()
    local bufferline = require("bufferline")

    bufferline.setup({
      options = {
        mode = "tabs",
        style_preset = bufferline.style_preset.minimal,
        offsets = {
          {
            filetype = "snacks_layout_box",
            separator = true,
          },
        },
      },
      highlights = require("rose-pine.plugins.bufferline"),
    })
  end,
}
