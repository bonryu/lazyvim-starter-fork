if false then
  return {}
end
return {
  {
    "mason-org/mason.nvim",
    -- opts = function(_, opts)
    --   PATH = "append",
    -- end,
    opts = function(_, opts)
      -- Mason ignores python3_host_prog and uses the first python3 on PATH.
      -- Build its venvs with the provider's Python instead, so they don't
      -- depend on the system Python (an Ubuntu upgrade broke them that way).
      local spawn = require("mason-core.spawn")
      if vim.fn.executable(vim.g.python3_host_prog or "") == 1 then
        spawn.python3 = function(args)
          return spawn[vim.g.python3_host_prog](args)
        end
      end

      table.insert(opts, { PATH = "prepend" })
      table.insert(opts, { log_level = vim.log.levels.DEBUG })
      vim.list_extend(opts.ensure_installed, {
        "r-languageserver",
      })
    end,
  },
}
