-- Inline Markdown rendering inside Neovim (works over SSH/tmux without a browser)
return {
  'MeanderingProgrammer/render-markdown.nvim',
  ft = { 'markdown' },
  dependencies = {
    'nvim-treesitter/nvim-treesitter',
    'nvim-mini/mini.icons',
  },
  keys = {
    { '<leader>tm', '<cmd>RenderMarkdown toggle<CR>', desc = '[T]oggle [M]arkdown render' },
  },
  opts = {
    -- Render in normal, command, and terminal modes; show raw syntax while typing in insert mode
    render_modes = { 'n', 'c', 't' },
    anti_conceal = {
      enabled = true,
    },
    heading = {
      sign = false,
      icons = vim.g.have_nerd_font and { '󰲡 ', '󰲣 ', '󰲥 ', '󰲧 ', '󰲩 ', '󰲫 ' } or { '◈ ', '◇ ', '▸ ', '▹ ', '• ', '· ' },
      width = 'full',
      left_pad = 1,
      right_pad = 1,
    },
    code = {
      sign = false,
      style = 'full',
      width = 'block',
      border = 'thin',
      left_pad = 1,
      right_pad = 2,
    },
    bullet = {
      icons = { '●', '○', '◆', '◇' },
    },
    checkbox = {
      unchecked = { icon = '☐ ' },
      checked = { icon = '☑ ' },
    },
    pipe_table = {
      preset = 'round',
    },
  },
  config = function(_, opts)
    require('render-markdown').setup(opts)

    -- Make Markdown files wrap cleanly at word boundaries and conceal syntax markers
    vim.api.nvim_create_autocmd('FileType', {
      group = vim.api.nvim_create_augroup('custom-markdown-reading', { clear = true }),
      pattern = 'markdown',
      callback = function()
        vim.opt_local.wrap = true
        vim.opt_local.linebreak = true
        vim.opt_local.conceallevel = 2
      end,
    })
  end,
}
