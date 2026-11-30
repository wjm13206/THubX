local Services = require("../../Core/Services")
local Utils = require("../../Core/Utils")
local Unload = require("../../Core/Unload")

local M = {}
M.Title = "跳跃增强"

local RunService = Services.RunService
local UserInputService = Services.UserInputService

-- 连跳（无限跳）
local infJumpOn = false
local infJumpConn = nil
local lastJump = 0
local function setInfJump(on)
	infJumpOn = on
	if on then
		if infJumpConn then
			return
		end
		infJumpConn = UserInputService.JumpRequest:Connect(function()
			if not infJumpOn then
				return
			end
			local now = tick()
			if now - lastJump < 0.25 then
				return
			end
			lastJump = now
			local hum = Utils.GetHumanoid()
			if hum then
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end)
	else
		if infJumpConn then
			infJumpConn:Disconnect()
			infJumpConn = nil
		end
	end
end

-- 边缘跳跃（土狼时间）
local edgeJumpOn = false
local edgeConn = nil
local lastState = nil
local lastCFrame = nil
local function setEdgeJump(on)
	edgeJumpOn = on
	if on then
		if edgeConn then
			return
		end
		edgeConn = RunService.Heartbeat:Connect(function()
			if not edgeJumpOn then
				return
			end
			local hum = Utils.GetHumanoid()
			local root = Utils.GetRootPart()
			if not hum or not root then
				return
			end
			local state = hum:GetState()
			if lastState and lastState ~= Enum.HumanoidStateType.Jumping
				and state == Enum.HumanoidStateType.Freefall and lastCFrame then
				root.CFrame = lastCFrame
				root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, hum.JumpPower, root.AssemblyLinearVelocity.Z)
			end
			lastState = state
			lastCFrame = root.CFrame
		end)
	else
		if edgeConn then
			edgeConn:Disconnect()
			edgeConn = nil
		end
	end
end

-- 自动跳跃（独立线程，0.2 秒）
local autoJumpOn = false
local autoJumpThread = nil
local function setAutoJump(on)
	autoJumpOn = on
	if on then
		if autoJumpThread then
			return
		end
		autoJumpThread = task.spawn(function()
			while autoJumpOn do
				task.wait(0.2)
				if not autoJumpOn then
					break
				end
				local hum = Utils.GetHumanoid()
				if hum then
					hum:ChangeState(Enum.HumanoidStateType.Jumping)
				end
			end
			autoJumpThread = nil
		end)
	else
		if autoJumpThread then
			pcall(task.cancel, autoJumpThread)
			autoJumpThread = nil
		end
	end
end

-- 跳跃爆发力（原 TPJump 功能）
local boostOn = false
local boostPower = 40
local boostConn = nil
local function onBoostJump()
	if not boostOn then
		return
	end
	local hum = Utils.GetHumanoid()
	if not hum then
		return
	end
	if hum:GetState() == Enum.HumanoidStateType.Jumping then
		local root = Utils.GetRootPart()
		if root then
			root.AssemblyLinearVelocity = root.AssemblyLinearVelocity + Vector3.new(0, boostPower, 0)
		end
	end
end
local function setBoost(on)
	boostOn = on
	if on then
		if not boostConn then
			boostConn = UserInputService.JumpRequest:Connect(onBoostJump)
		end
	else
		if boostConn then
			boostConn:Disconnect()
			boostConn = nil
		end
	end
end

Unload.OnUnload(function()
	setInfJump(false)
	setEdgeJump(false)
	setAutoJump(false)
	setBoost(false)
end)

function M.Init(Tabs, ctx)
	local folder = ctx.Folder(Tabs.Movement, M.Title, { Icon = "chevrons-up" })
	folder:Toggle({
		Title = "启用跳跃增强",
		Icon = "chevrons-up",
		Value = false,
		Callback = function(state)
			setBoost(state)
		end,
	})
	folder:Slider({
		Title = "跳跃爆发力",
		Icon = "gauge",
		Step = 5,
		Value = { Min = 0, Max = 200, Default = 40 },
		Callback = function(v)
			if type(v) == "number" and v >= 0 then
				boostPower = v
			end
		end,
	})
	folder:Toggle({
		Title = "连跳",
		Icon = "arrow-up",
		Value = false,
		Callback = function(state)
			setInfJump(state)
		end,
	})
	folder:Toggle({
		Title = "边缘跳跃",
		Icon = "footprints",
		Value = false,
		Callback = function(state)
			setEdgeJump(state)
		end,
	})
	folder:Toggle({
		Title = "自动跳跃",
		Icon = "repeat",
		Value = false,
		Callback = function(state)
			setAutoJump(state)
		end,
	})
	folder:Toggle({
		Title = "锚定到世界",
		Icon = "anchor",
		Value = false,
		Callback = function(state)
			local root = Utils.GetRootPart()
			if root then
				root.Anchored = state
			end
		end,
	})
	folder:Toggle({
		Title = "坐下",
		Icon = "armchair",
		Value = false,
		Callback = function(state)
			local hum = Utils.GetHumanoid()
			if hum then
				hum.Sit = state
			end
		end,
	})
end

return M
