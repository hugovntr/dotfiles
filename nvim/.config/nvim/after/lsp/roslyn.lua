-- roslyn.nvim supplies the server command, root detection and Razor support.
-- Keep only the environment override from the previous configuration here.
return {
	cmd_env = { DOTNET_ROOT = "/opt/homebrew/opt/dotnet/libexec" },
}
