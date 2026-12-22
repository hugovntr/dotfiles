-- Single icon source for all plugins: mini.icons, with the
-- nvim-web-devicons API mocked (via package.preload) so plugins that only
-- support devicons transparently use mini.icons instead.
-- Works without nvim-web-devicons installed.
require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons()
