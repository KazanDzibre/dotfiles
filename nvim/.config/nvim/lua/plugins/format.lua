-- Formatting, including on save.
--
-- conform runs a real formatter per filetype and falls back to the language
-- server when none is configured, so a filetype never silently goes unformatted.

return {
    "stevearc/conform.nvim",
    event = "BufWritePre",
    cmd = { "ConformInfo", "Format" },
    keys = {
        {
            "<leader>cf",
            function()
                require("conform").format({ async = true, lsp_format = "fallback" })
            end,
            mode = { "n", "v" },
            desc = "Format buffer",
        },
        {
            "<leader>uf",
            function()
                vim.g.disable_autoformat = not vim.g.disable_autoformat
                vim.notify("Format on save " .. (vim.g.disable_autoformat and "OFF" or "ON"), vim.log.levels.INFO)
            end,
            desc = "Toggle format on save",
        },
    },
    opts = {
        formatters_by_ft = {
            lua = { "stylua" },
            python = { "ruff_format" },
            rust = { "rustfmt" },
            c = { "clang_format" },
            cpp = { "clang_format" },
            cs = { "csharpier" },
            sh = { "shfmt" },
            bash = { "shfmt" },
            -- stop_after_first: prettierd is the daemon and much faster; plain
            -- prettier is only tried if it is not running.
            javascript = { "prettierd", "prettier", stop_after_first = true },
            javascriptreact = { "prettierd", "prettier", stop_after_first = true },
            typescript = { "prettierd", "prettier", stop_after_first = true },
            typescriptreact = { "prettierd", "prettier", stop_after_first = true },
            json = { "prettierd", "prettier", stop_after_first = true },
            jsonc = { "prettierd", "prettier", stop_after_first = true },
            yaml = { "prettierd", "prettier", stop_after_first = true },
            html = { "prettierd", "prettier", stop_after_first = true },
            css = { "prettierd", "prettier", stop_after_first = true },
            scss = { "prettierd", "prettier", stop_after_first = true },
            markdown = { "prettierd", "prettier", stop_after_first = true },
        },

        formatters = {
            -- The project's .clang-format when it has one; otherwise this
            -- config's own C style (clang-format.yaml next to init.lua).
            clang_format = {
                prepend_args = function(_, ctx)
                    local own = vim.fs.find({ ".clang-format", "_clang-format" }, { upward = true, path = ctx.dirname })
                    if #own > 0 then
                        return { "--style=file" }
                    end
                    return { "--style=file:" .. vim.fn.stdpath("config") .. "/clang-format.yaml" }
                end,
            },
        },

        -- Anything not listed above still gets formatted by its language
        -- server, if that server can do it.
        default_format_opts = { lsp_format = "fallback" },

        format_on_save = function(bufnr)
            -- Escape hatches: <leader>uf for the session, :FormatDisable! for
            -- one buffer. Useful when editing someone else's badly formatted
            -- file, where formatting on save would produce a huge diff.
            if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
                return
            end
            -- C and C++ are left as written on save: clang-format always puts
            -- each statement on its own line (`int a = 1; int b = 2;` becomes
            -- two lines) and no setting changes that. <leader>cf formats them
            -- on demand.
            if vim.bo[bufnr].filetype == "c" or vim.bo[bufnr].filetype == "cpp" then
                return
            end
            return { timeout_ms = 1500, lsp_format = "fallback" }
        end,
    },
    init = function()
        -- clang-format comes from mason (pip, no sudo); installed on first
        -- start if missing, like the language servers in lsp.lua.
        vim.api.nvim_create_autocmd("User", {
            pattern = "VeryLazy",
            once = true,
            callback = function()
                local ok, registry = pcall(require, "mason-registry")
                if not ok or not registry.has_package("clang-format") then
                    return
                end
                local pkg = registry.get_package("clang-format")
                if not pkg:is_installed() then
                    pkg:install()
                end
            end,
        })

        vim.api.nvim_create_user_command("FormatDisable", function(args)
            if args.bang then
                vim.b.disable_autoformat = true -- this buffer only
            else
                vim.g.disable_autoformat = true
            end
        end, { desc = "Disable format on save", bang = true })

        vim.api.nvim_create_user_command("FormatEnable", function()
            vim.b.disable_autoformat = false
            vim.g.disable_autoformat = false
        end, { desc = "Re-enable format on save" })

        vim.api.nvim_create_user_command("Format", function()
            require("conform").format({ async = true, lsp_format = "fallback" })
        end, { desc = "Format the current buffer" })
    end,
}
