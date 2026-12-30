-- >>> leaf >>>
-- Managed by `leaf rex install`; `leaf rex uninstall` removes it.
-- plugin: 98438837df986f12
dofile("/home/leo/.config/rex/plugins/leaf/init.lua").setup({ bin = { "/home/linuxbrew/.linuxbrew/Cellar/leaf/0.20.1/bin/leaf" } })
-- open: diff classic
-- <<< leaf <<<

-- >>> axel: managed by `axel rex setup`; remove with `axel rex setup --remove`
require("axel")
-- <<< axel

require("axel-extra")

-- ============================================================================
-- Remote Hosts
-- ============================================================================
require("hosts")
