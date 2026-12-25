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
            c = { "clang_format_keep" },
            cpp = { "clang_format_keep" },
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
            -- statement is kept as written: it goes to clang-format between
            -- `// clang-format off` and `on` markers, and comes back re-indented
            -- to where the marker landed, with the markers taken out again.
            -- (--lines can't do this: when the code around needs re-indenting,
            -- clang-format reformats the skipped line anyway.)
            clang_format_keep = {
                meta = {
                    url = "https://clang.llvm.org/docs/ClangFormat.html",
                    description = "clang-format, keeping lines with several statements as written.",
                },
                -- Selections are handled below (--lines). Declaring this tells
                -- conform so; otherwise it formats the whole file and keeps only
                -- the changes that touch the selection, which in a messy file
                -- is all of them.
                range_args = function()
                    return {}
                end,
                format = function(_, ctx, lines, callback)
                    local exe = vim.fn.exepath("clang-format")
                    if exe == "" then
                        callback("clang-format not found (:MasonInstall clang-format)")
                        return
                    end

                    local own = vim.fs.find({ ".clang-format", "_clang-format" }, { upward = true, path = ctx.dirname })
                    local style = #own > 0 and "--style=file"
                        or ("--style=file:" .. vim.fn.stdpath("config") .. "/clang-format.yaml")

                    -- Semicolons outside parentheses (not a for loop's header),
                    -- strings, chars and // comments.
                    local function statements(line)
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

                    -- Unique text after the markers, so a `// clang-format off`
                    -- of the file's own is never taken for one of these.
                    local OFF = "// clang-format off: kept as written (nvim)"
                    local ON = "// clang-format on: kept as written (nvim)"
                    local input, at, kept = {}, {}, false
                    for n, line in ipairs(lines) do
                        if statements(line) > 1 then
                            kept = true
                            -- At the line's own indent: where they stay if outside a selection.
                            local lead = line:match("^%s*")
                            vim.list_extend(input, { lead .. OFF, line, lead .. ON })
                            at[n] = { #input - 2, #input }
                        else
                            table.insert(input, line)
                            at[n] = { #input, #input }
                        end
                    end

                    local args = { exe, style, "--assume-filename=" .. ctx.filename }
                    if ctx.range then
                        -- A selection: its lines, moved to where they are in the input.
                        local first = at[ctx.range.start[1]][1]
                        local last = at[ctx.range["end"][1]][2]
                        table.insert(args, "--lines=" .. first .. ":" .. last)
                    end

                    vim.system(args, { stdin = table.concat(input, "\n") .. "\n", text = true }, function(res)
                        vim.schedule(function()
                            if res.code ~= 0 then
                                callback(res.stderr ~= "" and res.stderr or ("clang-format exited " .. res.code))
                                return
                            end
                            local out = vim.split(res.stdout, "\n", { plain = true })
                            if out[#out] == "" then
                                table.remove(out)
                            end
                            if not kept then
                                callback(nil, out)
                                return
                            end
                            local result, i = {}, 1
                            while i <= #out do
                                local indent = out[i]:match("^(%s*)" .. vim.pesc(OFF) .. "$")
                                if indent and out[i + 2] and vim.trim(out[i + 2]) == ON then
                                    table.insert(result, indent .. (out[i + 1]:gsub("^%s+", "")))
                                    i = i + 3
                                else
                                    table.insert(result, out[i])
                                    i = i + 1
                                end
                            end
                            callback(nil, result)
                        end)
                    end)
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
