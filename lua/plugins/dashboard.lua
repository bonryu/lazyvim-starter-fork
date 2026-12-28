-- Preferred layout: neo-tree on the left, Claude Code filling the rest.

-- Whether neo-tree should open along with Claude: set by the splash screen's `a`.
local want_tree = false

---Claude's buffer and window size, winbar included, when its window was last closed.
---@type { buf: integer, width: integer, height: integer }?
local hidden_claude

---Show the <leader>a menu to pick how to start Claude. Nothing else changes until
---Claude's window opens; replace_dashboard() then sets up the layout.
local function claude_menu()
  require("which-key").show({ keys = "<leader>a", mode = "n" })
  -- By now which-key has queued the chosen mapping's keys, or nothing on Esc.
  -- getchar(1) peeks at the queue without taking from it.
  want_tree = vim.fn.getchar(1) ~= 0
end

---If Claude opened beside the dashboard, close the dashboard so Claude fills its space.
local function replace_dashboard()
  local claude, dashboard
  local widths = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
      if ft == "claudecode" then
        claude = win
      elseif ft == "snacks_dashboard" then
        dashboard = win
      elseif ft == "neo-tree" then
        widths[win] = vim.api.nvim_win_get_width(win)
      end
    end
  end
  if not (claude and dashboard) then
    return
  end
  vim.api.nvim_win_close(dashboard, false)
  -- Neovim may give the freed space to neo-tree, so put its width back.
  for win, width in pairs(widths) do
    vim.api.nvim_win_set_width(win, width)
  end
  if want_tree then
    want_tree = false
    require("neo-tree.command").execute({ action = "show", position = "left", dir = vim.uv.cwd() })
  end
end

---An unnamed, unmodified, empty buffer, such as the one left by deleting the last file.
local function is_blank(buf)
  return vim.bo[buf].buftype == ""
    and vim.api.nvim_buf_get_name(buf) == ""
    and not vim.bo[buf].modified
    and vim.api.nvim_buf_line_count(buf) == 1
    and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

---Show the dashboard if no file is open and nothing but neo-tree is on screen.
---@param tree_width integer? neo-tree's width before Claude's window closed
local function restore_dashboard(tree_width)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and vim.bo[buf].buftype == "" and not is_blank(buf) then
      return
    end
  end
  local tree, blank
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == "neo-tree" then
        tree = win
      elseif is_blank(buf) and not blank then
        blank = win
      else
        return
      end
    end
  end
  if blank then
    vim.api.nvim_set_current_win(blank)
  else
    vim.cmd("botright vnew")
    vim.bo.bufhidden = "wipe"
  end
  if tree and tree_width then
    vim.api.nvim_win_set_width(tree, tree_width)
  end
  vim.cmd("stopinsert") -- Claude's terminal mode must not carry over
  Snacks.dashboard.open({ win = vim.api.nvim_get_current_win() })
end

local group = vim.api.nvim_create_augroup("claude_dashboard", { clear = true })

-- FileType covers a new Claude, BufWinEnter showing a hidden one again.
vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
  group = group,
  callback = function(ev)
    if vim.bo[ev.buf].filetype == "claudecode" then
      vim.schedule(replace_dashboard)
    end
  end,
})

-- A hidden Claude comes back in a narrow split that then grows into the
-- dashboard's space. Squeezing the terminal cuts off its text, and if it ends up
-- at its old size Claude sees no resize and never redraws. A terminal is as big
-- as the largest window showing it, so hold its size with an invisible float
-- from the moment the split appears until the layout is final.
vim.api.nvim_create_autocmd("WinNew", {
  group = group,
  callback = function()
    local claude = hidden_claude
    if not claude or not vim.api.nvim_buf_is_valid(claude.buf) or vim.fn.bufwinid(claude.buf) ~= -1 then
      return
    end
    -- The new split still shows the dashboard it was split from.
    if vim.api.nvim_win_get_config(0).relative ~= "" or vim.bo.filetype ~= "snacks_dashboard" then
      return
    end
    local float = vim.api.nvim_open_win(claude.buf, false, {
      relative = "editor",
      row = 0,
      col = 0,
      width = claude.width,
      height = claude.height,
      style = "minimal",
      border = "none",
      focusable = false,
      hide = true,
      noautocmd = true,
    })
    vim.schedule(function()
      replace_dashboard()
      if vim.api.nvim_win_is_valid(float) then
        vim.api.nvim_win_close(float, true)
      end
    end)
  end,
})

-- Hiding Claude closes its window, however it was hidden.
vim.api.nvim_create_autocmd("WinClosed", {
  group = group,
  callback = function(ev)
    local closed = tonumber(ev.match)
    if not closed or not vim.api.nvim_win_is_valid(closed) then
      return
    end
    local claude_buf = vim.api.nvim_win_get_buf(closed)
    if vim.bo[claude_buf].filetype ~= "claudecode" or vim.api.nvim_win_get_config(closed).relative ~= "" then
      return
    end
    local info = vim.fn.getwininfo(closed)[1]
    -- info.height leaves out the winbar, but the float that holds this size gets a
    -- winbar too, taken from its height. Any mismatch cuts rows off Claude's text.
    hidden_claude = { buf = claude_buf, width = info.width, height = info.height + info.winbar }
    local tab, tree_width = vim.api.nvim_win_get_tabpage(closed), nil
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "neo-tree" then
        tree_width = vim.api.nvim_win_get_width(win)
      end
    end
    vim.schedule(function()
      if vim.v.exiting == vim.NIL and vim.api.nvim_get_current_tabpage() == tab then
        restore_dashboard(tree_width)
      end
    end)
  end,
})

return {
  {
    "folke/snacks.nvim",
    -- A function, because a `keys` table would replace LazyVim's list.
    opts = function(_, opts)
      table.insert(opts.dashboard.preset.keys, 1, {
        icon = "󰚩 ",
        key = "a",
        desc = "Claude Code",
        action = claude_menu,
      })
    end,
  },
}
