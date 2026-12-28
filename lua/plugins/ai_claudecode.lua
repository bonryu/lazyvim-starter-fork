---Run a command that may hide Claude. Neovim can't close its last window, so if
---Claude's is the only one, add an empty one first. plugins/dashboard.lua then
---turns that into the splash screen.
local function toggle(cmd)
  return function()
    local wins = vim.tbl_filter(function(win)
      return vim.api.nvim_win_get_config(win).relative == ""
    end, vim.api.nvim_tabpage_list_wins(0))
    if #wins == 1 and #vim.api.nvim_list_tabpages() == 1 and vim.bo.filetype == "claudecode" then
      local buf = vim.api.nvim_create_buf(true, false)
      vim.bo[buf].bufhidden = "wipe"
      -- Not entered: coming back to Claude's window would queue insert mode.
      -- One row below, since narrowing the terminal would cut off its text.
      vim.api.nvim_open_win(buf, false, { split = "below", win = wins[1], height = 1 })
    end
    vim.cmd(cmd)
  end
end

-- Snacks closes its terminals on ExitPre. If the cursor is in Claude's window, that
-- closes the current window halfway through `:qa`, and Neovim silently cancels
-- the quit. Remove that hook: Neovim ends the terminal's job itself on exit.
-- Done on QuitPre, which comes just before ExitPre, because snacks may add the
-- hook again whenever it shows the window.
vim.api.nvim_create_autocmd("QuitPre", {
  group = vim.api.nvim_create_augroup("claudecode_quit", { clear = true }),
  desc = "Let :qa quit from the claudecode.nvim terminal panel",
  callback = function()
    for _, term in ipairs(Snacks.terminal.list()) do
      if term:buf_valid() and vim.bo[term.buf].filetype == "claudecode" then
        vim.api.nvim_clear_autocmds({ event = "ExitPre", group = term.augroup })
      end
    end
  end,
})

return {
  {
    "coder/claudecode.nvim",
    dependencies = { "folke/snacks.nvim" },
    config = true,
    opts = {
      -- Claude Code's terminal is Neovim, not tmux. With $TMUX set it wraps its
      -- copy-on-select OSC 52 in tmux's DCS passthrough, which Neovim's terminal
      -- can't parse: "52;c;<base64>" gets printed into the input box until a
      -- resize redraws it. Without TMUX it sends plain OSC 52, which Neovim
      -- hands to the clipboard provider. tmux commands still reach the server
      -- via the default socket.
      -- Unset, not `env = { TMUX = "" }`: an empty TMUX is inherited by any nvim
      -- started inside Claude's terminal, and tmux.nvim treats empty as "in
      -- tmux", runs `tmux -S "" -V`, and crashes in setup.
      terminal_cmd = "env -u TMUX claude",
      terminal = {
        snacks_win_opts = {
          keys = {
            -- LazyVim gives snacks terminals Ctrl+/ (sent as <C-_> by many
            -- terminals) to hide the window. In the Claude window it goes to
            -- Claude instead, where Ctrl+_ is undo.
            hide_slash = false,
            hide_underscore = false,
            -- Claude Code's prompt treats Ctrl+Delete as a plain Delete, but
            -- deletes the next word on Alt+d (readline's kill-word). Send that.
            delete_word_right = {
              "<C-Del>",
              function()
                return "<M-d>"
              end,
              expr = true,
              mode = "t",
              desc = "Delete word to the right",
            },
            -- Ctrl+Backspace as Ctrl+w, which Claude Code's prompt already
            -- treats as delete word to the left.
            delete_word_left = {
              "<C-BS>",
              function()
                return "<C-w>"
              end,
              expr = true,
              mode = "t",
              desc = "Delete word to the left",
            },
          },
        },
      },
    },
    -- `cmd` lets lazy.nvim create command stubs that load the plugin on first use,
    -- so `:ClaudeCode` and friends work on a fresh start. Without it, a keys-only
    -- spec defers loading until a <leader>a* mapping is pressed and the commands
    -- would not exist yet.
    cmd = {
      "ClaudeCode",
      "ClaudeCodeFocus",
      "ClaudeCodeSelectModel",
      "ClaudeCodeAdd",
      "ClaudeCodeSend",
      "ClaudeCodeTreeAdd",
      "ClaudeCodeStatus",
      "ClaudeCodeStart",
      "ClaudeCodeStop",
      "ClaudeCodeOpen",
      "ClaudeCodeClose",
      "ClaudeCodeDiffAccept",
      "ClaudeCodeDiffDeny",
      "ClaudeCodeCloseAllDiffs",
    },
    keys = {
      { "<leader>a", nil, desc = "AI/Claude Code" },
      { "<leader>ac", toggle("ClaudeCode"), desc = "Toggle Claude" },
      { "<leader>af", toggle("ClaudeCodeFocus"), desc = "Focus Claude" },
      { "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Resume Claude" },
      { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue Claude" },
      { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Select Claude model" },
      { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current buffer" },
      { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send to Claude" },
      {
        "<leader>as",
        "<cmd>ClaudeCodeTreeAdd<cr>",
        desc = "Add file",
        ft = { "NvimTree", "neo-tree", "oil", "minifiles", "netrw", "snacks_picker_list" },
      },
      -- Diff management
      { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept diff" },
      { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Deny diff" },
    },
  },
  {
    -- The Claude buffer is named after /usr/bin/env (see terminal_cmd above), so
    -- the statusline's path says only "term:/.../bin/env". Follow it with the
    -- text snacks puts in the terminal's winbar, e.g. "1: * Claude Code". Covers
    -- every snacks split terminal; floats have no winbar, so they're skipped.
    "nvim-lualine/lualine.nvim",
    optional = true,
    opts = function(_, opts)
      table.insert(opts.sections.lualine_c, {
        function()
          local term = vim.b.snacks_terminal
          local title = vim.b.term_title
          if not term or not title or vim.wo.winbar == "" then
            return ""
          end
          -- Statusline text: a literal % in the title must be escaped.
          return "" .. term.id .. ": " .. title:gsub("%%", "%%%%")
        end,
      })
    end,
  },
}
