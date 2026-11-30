local Services = require("./Services")

local Utils = {}

function Utils.EnsureSingleRun(flag)
	if _G[flag] then
		warn("[THubX] 已经加载了，请不要重复执行。")
		return false
	end
	if _G.THubXLoading then
		warn("[THubX] 正在加载中，请勿频繁执行。")
		return false
	end
	_G.THubXLoading = true
	return true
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

function Utils.Info(msg)
	pcall(function()
		Services.LogService:Info("[THubX] " .. msg)
	end)
end

function Utils.NotifyFallback(title, text)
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
	error("[THubX] HttpGet 失败: " .. url .. " " .. lastErr)
end

return Utils
