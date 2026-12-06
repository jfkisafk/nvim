local CLAUDE_NAME = "claude-" .. vim.fn.fnamemodify(vim.fn.getcwd(), ":t") .. "-" .. vim.fn.getpid()

-- Focused pane when the last diff opened: the best guess for a /ide-attached Claude, which has no name.
local diff_claude_pane_id = nil

local function with_env(cmd, env)
  for key, value in pairs(env) do
    vim.list_extend(cmd, { "--env", key .. "=" .. value })
  end
  return cmd
end

local herdr = { name = "herdr", nvim_pane_id = vim.env.HERDR_PANE_ID }

-- The CLI can't focus a pane by ID, so use the socket: one JSON line per connection.
function herdr.call(method, params, on_response)
  on_response = vim.schedule_wrap(on_response or function() end)
  local pipe = assert(vim.uv.new_pipe())
  local timeout = assert(vim.uv.new_timer())
  local buffered = ""
  local function finish(response)
    if pipe:is_closing() then
      return
    end
    pipe:close()
    timeout:close()
    on_response(response)
  end
  timeout:start(1000, 0, function()
    finish(nil)
  end)
  pipe:connect(vim.env.HERDR_SOCKET_PATH or "", function(connect_err)
    if connect_err then
      return finish(nil)
    end
    pipe:write(vim.json.encode({ id = method, method = method, params = params }) .. "\n")
    pipe:read_start(function(read_err, chunk)
      buffered = buffered .. (chunk or "")
      local line = buffered:match("^([^\n]*)\n")
      if line or read_err or not chunk then
        local ok, response = pcall(vim.json.decode, line or "")
        finish(ok and response or nil)
      end
    end)
  end)
end

function herdr.claudes(on_claudes)
  herdr.call("agent.list", vim.empty_dict(), function(response)
    local claudes, focused_pane_id = {}, nil
    for _, agent in ipairs(response and response.result and response.result.agents or {}) do
      if agent.agent == "claude" and agent.workspace_id == vim.env.HERDR_WORKSPACE_ID then
        table.insert(claudes, { pane_id = agent.pane_id, name = agent.name, seq = agent.state_change_seq })
        if agent.focused then
          focused_pane_id = agent.pane_id
        end
      end
    end
    on_claudes(claudes, focused_pane_id)
  end)
end

function herdr.focus(pane_id)
  herdr.call("pane.focus", { pane_id = pane_id })
end

function herdr.start_cmd(cmd, env)
  local split_cmd =
    { "herdr", "pane", "split", "--current", "--direction", "right", "--cwd", vim.fn.getcwd(), "--focus" }
  local ok, pane_id = pcall(function()
    return vim.json.decode(vim.fn.system(with_env(split_cmd, env))).result.pane.pane_id
  end)
  if not (ok and pane_id) then
    return nil
  end
  local args = vim.split(cmd, "%s+", { trimempty = true })
  table.remove(args, 1)
  local start_cmd = { "herdr", "agent", "start", CLAUDE_NAME, "--kind", "claude", "--pane", pane_id }
  return #args > 0 and vim.list_extend(start_cmd, { "--", unpack(args) }) or start_cmd
end

local rex = { name = "rex", nvim_pane_id = vim.env.REX_BLOCK }

function rex.run(args, on_result)
  on_result = vim.schedule_wrap(on_result or function() end)
  vim.system(vim.list_extend({ "rex" }, args), { text = true, timeout = 1000 }, function(result)
    local ok, decoded = pcall(vim.json.decode, result.stdout or "")
    on_result(result.code == 0 and ok and decoded or nil)
  end)
end

-- Rex labels don't follow the foreground program, so an unlabelled Claude is only found via the last diff.
function rex.claudes(on_claudes)
  rex.run({ "session", "inspect", "--json" }, function(session)
    local claudes, focused_pane_id = {}, nil
    for _, window in ipairs(session and session.windows or {}) do
      if window.window_id == session.active_window_id then
        focused_pane_id = window.focused_block_id
      end
      for _, layer in ipairs(window.layers or {}) do
        for _, block in ipairs(layer.blocks or {}) do
          if vim.startswith(block.label or "", "claude-") or block.block_id == diff_claude_pane_id then
            table.insert(claudes, { pane_id = block.block_id, name = block.label })
          end
        end
      end
    end
    on_claudes(claudes, focused_pane_id)
  end)
end

function rex.focus(block_id)
  rex.run({ "focus", block_id })
end

function rex.start_cmd(cmd, env)
  local split_cmd = { "rex", "split", "-b", rex.nvim_pane_id, "--split=right", "-c", vim.fn.getcwd() }
  vim.list_extend(with_env(split_cmd, env), { "--label", CLAUDE_NAME, "--" })
  return vim.list_extend(split_cmd, vim.split(cmd, "%s+", { trimempty = true }))
end

-- herdr panes nested in a Rex pane inherit REX_BLOCK, so the innermost multiplexer wins.
local mux = vim.env.HERDR_PANE_ID and herdr or rex

-- A GUI nvim started from a herdr or Rex shell inherits its env without living in that pane.
local function in_pane()
  local ui = vim.api.nvim_list_uis()[1]
  local client = ui and vim.api.nvim_get_chan_info(ui.chan).client
  return mux.nvim_pane_id and client and client.name == "nvim-tui"
end

local function list_claudes(on_claudes)
  if not in_pane() then
    return on_claudes({}, nil)
  end
  mux.claudes(on_claudes)
end

local function claude_pane(on_pane)
  list_claudes(function(claudes)
    local from_diff, latest = nil, nil
    for _, claude in ipairs(claudes) do
      if claude.name == CLAUDE_NAME then
        return on_pane(claude.pane_id)
      end
      if claude.pane_id == diff_claude_pane_id then
        from_diff = claude
      end
      if not latest or (claude.seq or 0) > (latest.seq or 0) then
        latest = claude
      end
    end
    local claude = from_diff or latest
    on_pane(claude and claude.pane_id)
  end)
end

-- Runs as a diff opens, so also record which pane sent it.
local function neovim_pane(on_pane)
  list_claudes(function(_, focused_pane_id)
    if focused_pane_id and focused_pane_id ~= mux.nvim_pane_id then
      diff_claude_pane_id = focused_pane_id
    end
    on_pane(in_pane() and mux.nvim_pane_id)
  end)
end

-- A replaced diff fires DiffClosed then DiffOpened in one tick; only the latest request may move focus.
local focus_generation = 0
local function focus(resolve_pane)
  focus_generation = focus_generation + 1
  local generation = focus_generation
  resolve_pane(function(pane_id)
    if pane_id and generation == focus_generation then
      mux.focus(pane_id)
    end
  end)
end

-- Show the proposed buffer alone with mini.diff's overlay. Closing the original window doesn't reject
-- the diff (claudecode only rejects once the proposed buffer has no window), and cleanup closes the tab.
local function show_diff_overlay(diff)
  local proposed = vim.api.nvim_win_get_buf(diff.diff_window)
  local original = {}
  if not diff.is_new_file then
    original = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(diff.target_window), 0, -1, false)
  end

  -- git can't attach to this non-file buffer, and set_ref_text needs it enabled.
  local minidiff = require("mini.diff")
  vim.b[proposed].minidiff_config = { source = minidiff.gen_source.none() }
  minidiff.disable(proposed)
  minidiff.enable(proposed)
  minidiff.set_ref_text(proposed, original)
  if not minidiff.get_buf_data(proposed).overlay then
    minidiff.toggle_overlay(proposed)
  end

  -- Anything above can throw; only drop the side-by-side view once the overlay is up.
  vim.api.nvim_win_close(diff.target_window, true)
  vim.api.nvim_set_current_win(diff.diff_window)
  vim.cmd("diffoff")
  vim.wo[diff.diff_window].winbar = "%= <F1> Accept | <F2> Reject | ]h/[h Next/Prev hunk %="
  vim.wo[diff.diff_window].winhighlight = "WinBar:DiagnosticHint,WinBarNC:DiagnosticHint"
end

return {
  "coder/claudecode.nvim",
  event = "VeryLazy",
  specs = {
    "folke/snacks.nvim",
    opts = function(_, opts)
      return vim.tbl_deep_extend("force", opts or {}, {
        picker = {
          actions = {
            claude_send = function(picker)
              for _, item in ipairs(picker:selected({ fallback = true })) do
                local path = item.file and Snacks.picker.util.path(item)
                if path then
                  require("claudecode").send_at_mention(path, nil, nil, "claude_send")
                end
              end
            end,
          },
          win = {
            input = {
              keys = {
                ["<a-c>"] = { "claude_send", mode = { "n", "i" } },
              },
            },
          },
        },
      })
    end,
  },
  config = function()
    local claudecode = require("claudecode")

    local function open_claude_in_pane(cmd, env)
      if not in_pane() then
        vim.notify("nvim isn't running in a herdr or Rex pane", vim.log.levels.ERROR)
        return { "true" }
      end
      local job_cmd = mux.start_cmd(cmd, env)
      if not job_cmd then
        vim.notify(mux.name .. ": failed to split a pane for Claude Code", vim.log.levels.ERROR)
        return { "true" }
      end
      return job_cmd
    end

    claudecode.setup({
      terminal = {
        provider = "external",
        provider_opts = {
          external_terminal_cmd = open_claude_in_pane,
        },
      },
      diff_opts = {
        -- "unified" interleaves old lines into the proposed buffer; show_diff_overlay needs it pure.
        layout = "vertical",
        open_in_new_tab = true,
      },
    })

    vim.api.nvim_create_autocmd("User", {
      pattern = { "ClaudeCodeSendComplete", "ClaudeCodeDiffClosed" },
      callback = function()
        focus(claude_pane)
      end,
    })

    -- claudecode swallows errors from this autocmd, so report them; the side-by-side diff stays usable.
    vim.api.nvim_create_autocmd("User", {
      pattern = "ClaudeCodeDiffOpened",
      callback = function(ev)
        local ok, err = pcall(show_diff_overlay, ev.data)
        if not ok then
          vim.notify("Claude diff overlay failed: " .. tostring(err), vim.log.levels.ERROR)
        end
        focus(neovim_pane)
      end,
    })

    vim.api.nvim_create_user_command("ClaudeCodeAddAllBuffers", function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
          local path = vim.api.nvim_buf_get_name(buf)
          if path ~= "" then
            claudecode.send_at_mention(path, nil, nil, "add_all_buffers")
          end
        end
      end
    end, {})

    vim.api.nvim_create_user_command("ClaudeCodeAddAllQuickfix", function()
      local seen = {}
      for _, item in ipairs(vim.fn.getqflist()) do
        local path = item.bufnr > 0 and vim.api.nvim_buf_get_name(item.bufnr) or ""
        if path ~= "" and not seen[path] then
          seen[path] = true
          claudecode.send_at_mention(path, nil, nil, "add_all_quickfix")
        end
      end
    end, {})
  end,
  keys = {
    {
      "<leader>ac",
      function()
        claude_pane(function(pane_id)
          if pane_id then
            mux.focus(pane_id)
          else
            vim.cmd("ClaudeCode")
          end
        end)
      end,
      desc = "Claude: focus or start",
    },
    { "<leader>ap", "<cmd>ClaudeCodeAdd %<cr>", desc = "Claude: add buffer to context" },
    { "<leader>ab", "<cmd>ClaudeCodeAddAllBuffers<cr>", desc = "Claude: add all open buffers" },
    { "<leader>aq", "<cmd>ClaudeCodeAddAllQuickfix<cr>", desc = "Claude: add all quickfix items" },
    { "<leader>av", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Claude: send selection" },
    { "<F1>", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Claude: accept diff" },
    { "<F2>", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Claude: reject diff" },
  },
}
