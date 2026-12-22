-- My "atypical" colorscheme: the local `unified` plugin under lua/hugo/custom/.
-- Loaded first so the ColorScheme event it fires reaches the other plugins
require("hugo.custom.unified").setup()
