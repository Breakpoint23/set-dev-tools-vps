return {
  'stevearc/oil.nvim',
  ---@module 'oil'
  ---@type oil.SetupOpts
  opts = {
    view_options = {
      show_hidden = true,
    },
    default_file_explorer = true,
  },

  dependencies = { { 'nvim-mini/mini.icons', opts = {} } },
}
