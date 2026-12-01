local Services = require("./Services")

local Utils = {}

-- Obfuscated global flag names to reduce detection surface
local FLAG_LOADED = "\x00THX_L\x00"
local FLAG_LOADING = "\x00THX_G\x00"
local FLAG_WINDUI = "\x00THX_W\x00"

function Utils.EnsureSingleRun()
	if _G[FLAG_LOADED] then
		return false
	end
	if _G[FLAG_LOADING] then
		return false
	end
	_G[FLAG_LOADING] = true
	return true
end

function Utils.MarkLoaded()
	_G[FLAG_LOADED] = true
	_G[FLAG_LOADING] = false
end

function Utils.MarkUnloaded()
	_G[FLAG_LOADED] = false
	_G[FLAG_LOADING] = false
end

function Utils.GetWindUI()
	return _G[FLAG_WINDUI]
end

function Utils.SetWindUI(windui)
	_G[FLAG_WINDUI] = windui
end

function Utils.GetCharacter()
	local player = Services.Players.LocalPlayer
	local char = player and player.Character
	if char and char.Parent then
		return char
	end
	return nil
end

function Utils.GetHumanoid()
	local char = Utils.GetCharacter()
	return char and char:FindFirstChildWhichIsA("Humanoid")
end

function Utils.GetRootPart()
	local char = Utils.GetCharacter()
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Silent logging - no LogService traces by default
function Utils.Info(msg)
	-- Disabled by default to avoid LogService traces
	-- Uncomment below if debugging needed:
	-- pcall(function() Services.LogService:Info(msg) end)
end

-- Optional notification - can be disabled for stealth
function Utils.NotifyFallback(title, text, enabled)
	if not enabled then return end
	pcall(function()
		Services.StarterGui:SetCore("SendNotification", {
			Title = title,
			Text = text,
			Duration = 5,
		})
	end)
end

function Utils.HttpGetWithRetry(url, retries)
	local left = retries or 3
	local lastErr = ""
	for i = 1, left do
		local ok, res = pcall(function()
			return game:HttpGet(url)
		end)
		if ok and type(res) == "string" and #res > 0 then
			return res
		else
			lastErr = tostring(res)
			task.wait(1)
		end
	end
	error("HttpGet failed: " .. url .. " " .. lastErr)
end

return Utils