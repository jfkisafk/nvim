-- Folder names follow catppuccin/vscode-icons associations; names mini.icons already covers are left alone.
local directory = {}

---@param glyph string
---@param hl string
---@param names string[]
local function folder(glyph, hl, names)
  for _, name in ipairs(names) do
    directory[name] = { glyph = glyph, hl = hl }
  end
end

folder("\u{f0870}", "MiniIconsPurple", { "api", "apis", "restapi" })
folder("\u{f0870}", "MiniIconsRed", { "server", "servers", "backend" })
folder("\u{f069d}", "MiniIconsYellow", { "asset", "assets" })
folder("\u{f19fa}", "MiniIconsGreen", { "cmd", "cli", "command", "commands" })
folder("\u{f0253}", "MiniIconsOrange", { "components", "widgets", "fragments" })
folder("\u{f107f}", "MiniIconsGrey", { "config", "configs", "conf", "cfg", "settings", "configuration" })
folder("\u{f0fb6}", "MiniIconsOrange", { "controllers", "handlers", "services", "providers" })
folder("\u{f197e}", "MiniIconsGreen", { "coverage", "e2e", "integration-tests" })
folder("\u{f12e3}", "MiniIconsYellow", { "db", "database", "databases", "sql", "data" })
folder("\u{f06eb}", "MiniIconsGrey", { "dist", "out", "release", ".output" })
folder("\u{f178a}", "MiniIconsPurple", { "demo", "demos", "example", "examples", "sample", "samples" })
folder("\u{f0749}", "MiniIconsPurple", { "hook", "hooks" })
folder("\u{f024f}", "MiniIconsPurple", { "images", "image", "img", "imgs", "icons", "screenshots" })
folder("\u{f19ec}", "MiniIconsCyan", { "middleware", "middlewares" })
folder("\u{f19ca}", "MiniIconsGrey", { "mock", "mocks", "fixture", "fixtures" })
folder("\u{f19e8}", "MiniIconsOrange", { "package", "packages", "pkg", "pkgs", "crates" })
folder("\u{f0259}", "MiniIconsAzure", { "public", "www", "web", "site" })
folder("\u{f19ee}", "MiniIconsGreen", { "routes", "router", "routers" })
folder("\u{f0d09}", "MiniIconsYellow", { "script", "scripts" })
folder("\u{f0250}", "MiniIconsRed", { "security", "secrets" })
folder("\u{f08de}", "MiniIconsBlue", { "css", "style", "styles" })
folder("\u{f10b7}", "MiniIconsBlue", { "types", "typings", "@types" })
folder("\u{f19fc}", "MiniIconsPurple", { "util", "utils", "utility", "utilities", "helpers" })
folder("\u{f19f6}", "MiniIconsCyan", { "views", "view", "pages", "screens" })
folder("\u{f0d0b}", "MiniIconsBlue", { "workflows", "workflow", "ci", ".ci" })

return {
  "nvim-mini/mini.icons",
  version = false,
  lazy = true,
  init = function()
    package.preload["nvim-web-devicons"] = function()
      require("mini.icons").mock_nvim_web_devicons()
      return package.loaded["nvim-web-devicons"]
    end
  end,
  opts = { directory = directory },
}
