local BASE = "https://raw.githubusercontent.com/wjm13206/THubX/refs/heads/main"
local URL = BASE .. "/dist/THubX.lua"

local function fetch()
	return game:HttpGet(URL)
end

local source
local ok, res = pcall(fetch)
if not ok or type(res) ~= "string" or #res == 0 then
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	res = fetch()
end
source = res

if not game:IsLoaded() then
	game.Loaded:Wait()
end

return loadstring(source)()