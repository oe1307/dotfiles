local autocmd = vim.api.nvim_create_autocmd

-- Don't auto commenting new lines
autocmd("BufEnter", {
    pattern = "*",
    command = "set fo-=c fo-=r fo-=o",
})

-- Don't delete indent of new lines
autocmd("BufEnter", {
    pattern = "*",
    command = "imap <cr> <cr>.<BS>",
})

-- Auto save
vim.api.nvim_create_autocmd({ "InsertLeave", "TextChanged" }, {
    callback = function()
        if vim.bo.modifiable and vim.bo.modified and vim.bo.filetype ~= "lua" then
            vim.cmd("silent write")
        end
    end,
})

-- Inlay hints
autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("lsp-inlay-hints", { clear = true }),
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if client and client.name ~= "texlab" and client:supports_method("textDocument/inlayHint") then
            vim.lsp.inlay_hint.enable(true, { bufnr = args.buf })
        end
        if client and client.name == "clangd" then
            vim.keymap.set("n", "<C-s>", "<Cmd>LspClangdSwitchSourceHeader<CR>", { buffer = args.buf, silent = true })
        end
    end,
})
