return {
  --register the plugin
  {
    "aserowy/tmux.nvim",
    -- Needs Neovim >= 0.12.5. Before that, an OSC 52 copy from a :terminal
    -- program (e.g. Claude Code's copy-on-select) reached tmux.nvim's command
    -- clipboard provider with newlines turned into NUL bytes: middle-click
    -- pasted one line of ^@, and register sync hit E976. Fixed upstream in
    -- neovim/neovim#41097 (backport #41171).
    -- "+ and "* inside tmux: keep a copy in tmux's buffer (for "+p), and send
    -- the text to the terminal's clipboard, which also works over SSH. Neovim
    -- sends the OSC 52 itself, through tmux's passthrough (allow-passthrough in
    -- .tmux.conf), because /opt/bin/tmux 3.7c can't: `load-buffer -w` logs
    -- "could not expand Ms" and sends nothing.
    init = function()
      if not vim.env.TMUX then
        return
      end
      local function copy(lines)
        local text = table.concat(lines, "\n")
        vim.system({ "tmux", "load-buffer", "-" }, { stdin = text }):wait()
        local osc52 = "\027]52;c;" .. vim.base64.encode(text) .. "\027\\"
        vim.api.nvim_ui_send("\027Ptmux;" .. osc52:gsub("\027", "\027\027") .. "\027\\")
      end
      local paste = { "tmux", "save-buffer", "-" }
      vim.g.clipboard = {
        name = "tmux + OSC 52",
        copy = { ["+"] = copy, ["*"] = copy },
        paste = { ["+"] = paste, ["*"] = paste },
      }
    end,
    opts = {
      -- Off: it copies every yank and delete to tmux's buffer, the same one "+
      -- uses, so y and <leader>y did the same thing. "+ is set up in init.
      copy_sync = { enable = false },
      navigation = {
        -- cycles to opposite pane while navigating into the border
        cycle_navigation = true,

        -- enables default keybindings (C-hjkl) for normal mode
        enable_default_keybindings = true,

        -- prevents unzoom tmux when navigating beyond vim border
        persist_zoom = false,
      },
      resize = {
        -- enables default keybindings (A-hjkl) for normal mode
        enable_default_keybindings = true,

        -- sets resize steps for x axis
        resize_step_x = 1,

        -- sets resize steps for y axis
        resize_step_y = 1,
      },
    },
  },
}
