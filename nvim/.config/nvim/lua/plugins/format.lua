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
            --
            -- clang-format always splits `int a = 1; int b = 2;` onto two lines
            -- and no setting stops it, so a line holding more than one
            -- statement is left exactly as written: clang-format is told to
            -- format every other line (--lines) and skips those.
            clang_format = {
                prepend_args = function(_, ctx)
                    local args = {}
                    local own = vim.fs.find({ ".clang-format", "_clang-format" }, { upward = true, path = ctx.dirname })
                    if #own > 0 then
                        table.insert(args, "--style=file")
                    else
                        table.insert(args, "--style=file:" .. vim.fn.stdpath("config") .. "/clang-format.yaml")
                    end

                    local lines = vim.api.nvim_buf_get_lines(ctx.buf, 0, -1, false)
                    local function statements(line)
                        -- Semicolons outside parentheses (not a for loop's header),
                        -- strings, chars and // comments.
                        local depth, count, i, n = 0, 0, 1, #line
                        while i <= n do
                            local c = line:sub(i, i)
                            if c == '"' or c == "'" then
                                local j = i + 1
                                while j <= n and line:sub(j, j) ~= c do
                                    j = j + (line:sub(j, j) == "\\" and 2 or 1)
                                end
                                i = j
                            elseif c == "/" and line:sub(i + 1, i + 1) == "/" then
                                break
                            elseif c == "(" then
                                depth = depth + 1
                            elseif c == ")" then
                                depth = math.max(0, depth - 1)
                            elseif c == ";" and depth == 0 then
                                count = count + 1
                            end
                            i = i + 1
                        end
                        return count
                    end

                    local ranges, start, kept = {}, nil, false
                    for n, line in ipairs(lines) do
                        if statements(line) > 1 then
                            kept = true
                            if start then
                                table.insert(ranges, "--lines=" .. start .. ":" .. (n - 1))
                                start = nil
                            end
                        elseif not start then
                            start = n
                        end
                    end
                    if not kept then
                        return args
                    end
                    if start then
                        table.insert(ranges, "--lines=" .. start .. ":" .. #lines)
                    end
                    -- Every line kept as is: format nothing rather than everything.
                    vim.list_extend(args, #ranges > 0 and ranges or { "--lines=1:0" })
                    return args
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
