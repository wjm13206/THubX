local BASE = "https://raw.githubusercontent.com/wjm13206/THubX/refs/heads/main"
local URL = BASE .. "/dist/THubX.lua"


local ok, source = pcall(function()
	return game:HttpGet(URL)
end)
if not ok or type(source) ~= "string" or #source == 0 then
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	source = game:HttpGet(URL)
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end

return loadstring(source)()
