local Services = require("../../Core/Services")
local Unload = require("../../Core/Unload")

local M = {}
M.Title = "AE防反作弊"

local Players = Services.Players
local RunService = Services.RunService
local LocalPlayer = Players.LocalPlayer
local CoreGui = Services.CoreGui
local ReplicatedStorage = Services.Get("ReplicatedStorage")
local HttpService = Services.HttpService

-- ============================================================
-- 核心：在加载极早期就缓存原始函数，防止被后续代码污染
-- ============================================================
local Original = {}

local function cacheOriginals()
	-- 执行器核心函数
	Original.firetouchinterest = firetouchinterest
	Original.fireclickdetector = fireclickdetector
	Original.fireproximityprompt = fireproximityprompt
	Original.getconnections = getconnections or get_signal_cons
	Original.hookfunction = hookfunction
	Original.hookmetamethod = hookmetamethod
	Original.newcclosure = newcclosure
	Original.isreadonly = isreadonly
	Original.setreadonly = setreadonly
	Original.getrawmetatable = getrawmetatable
	Original.setrawmetatable = setrawmetatable
	Original.checkcaller = checkcaller
	Original.getcallingscript = getcallingscript
	Original.getscriptclosure = getscriptclosure
	Original.iscclosure = iscclosure
	Original.islclosure = islclosure
	Original.getgc = getgc
	Original.getreg = getreg
	Original.getrenv = getrenv
	Original.getsenv = getsenv
	Original.getfenv = getfenv
	Original.setfenv = setfenv
	Original.getupvalues = getupvalues
	Original.getupvalue = getupvalue
	Original.setupvalue = setupvalue
	Original.getconstants = getconstants
	Original.getconstant = getconstant
	Original.setconstant = setconstant
	Original.getprotos = getprotos
	Original.getproto = getproto
	Original.setproto = setproto
	Original.getstack = getstack
	Original.getinfo = getinfo or debug.getinfo
	Original.debug_getinfo = debug.getinfo
	Original.debug_getupvalue = debug.getupvalue
	Original.debug_setupvalue = debug.setupvalue
	Original.debug_getlocal = debug.getlocal
	Original.debug_setlocal = debug.setlocal
	Original.debug_getregistry = debug.getregistry
	Original.debug_getmetatable = debug.getmetatable
	Original.debug_setmetatable = debug.setmetatable
	Original.require = require
	Original.loadstring = loadstring
	Original.pcall = pcall
	Original.xpcall = xpcall
	Original.coroutine_create = coroutine.create
	Original.coroutine_resume = coroutine.resume
	Original.coroutine_yield = coroutine.yield
	Original.coroutine_status = coroutine.status
	Original.coroutine_wrap = coroutine.wrap
	Original.task_spawn = task.spawn
	Original.task_wait = task.wait
	Original.task_defer = task.defer
	Original.task_delay = task.delay
	Original.task_cancel = task.cancel
	Original.os_clock = os.clock
	Original.os_time = os.time
	Original.tick = tick
	Original.time = time
	Original.math_random = math.random
	Original.string_len = string.len
	Original.string_sub = string.sub
	Original.string_find = string.find
	Original.string_match = string.match
	Original.table_insert = table.insert
	Original.table_remove = table.remove
	Original.table_clear = table.clear
	Original.table_find = table.find
	Original.Vector3_new = Vector3.new
	Original.CFrame_new = CFrame.new
	Original.UDim2_new = UDim2.new
	Original.Color3_new = Color3.new
	Original.Instance_new = Instance.new
	Original.game_GetService = game.GetService
	Original.workspace_FindFirstChild = workspace.FindFirstChild
	Original.workspace_FindFirstChildWhichIsA = workspace.FindFirstChildWhichIsA
	Original.workspace_GetDescendants = workspace.GetDescendants
	Original.player_GetCharacter = LocalPlayer.GetCharacter
	Original.player_GetMouse = LocalPlayer.GetMouse
	Original.getnamecallmethod = getnamecallmethod
	Original.getcallingscript = getcallingscript
	
	-- Roblox 全局表原始引用
	Original._G = _G
	Original.game = game
	Original.workspace = workspace
	Original.LocalPlayer = LocalPlayer
end

-- 立即缓存（模块加载时即执行）
cacheOriginals()

-- ============================================================
-- 隐身状态
-- ============================================================
local Stealth = {
	enabled = false,
	
	-- 隐藏的全局变量备份
	hiddenGlobals = {},
	
	-- 伪造的 getgenv/getrenv 表
	fakeGenv = nil,
	fakeRenv = nil,
	
	-- 元表保护
	protectedMetatables = {},
	
	-- 连接管理（用于清理）
	connections = {},
}

-- ============================================================
-- 1. 全局变量隐身：从 _G 中移除所有 THubX 相关痕迹
-- ============================================================
local HIDDEN_GLOBAL_PATTERNS = {
	"THubX",
	"WindUI",
	"AntiCheat",
	"Bypass",
	"Exploit",
	"Cheat",
	"Hook",
	"Script",
	"Executor",
	"getgenv",
	"getrenv",
	"getsenv",
	"getfenv",
	"setfenv",
	"getgc",
	"getreg",
	"getupvalue",
	"setupvalue",
	"getconstants",
	"setconstant",
	"getprotos",
	"setproto",
	"getstack",
	"debug",
	"hookfunction",
	"hookmetamethod",
	"newcclosure",
	"isreadonly",
	"setreadonly",
	"getrawmetatable",
	"setrawmetatable",
	"checkcaller",
	"getcallingscript",
	"getscriptclosure",
	"iscclosure",
	"islclosure",
	"firetouchinterest",
	"fireclickdetector",
	"fireproximityprompt",
}

local function hideGlobals()
	for k, v in pairs(_G) do
		if type(k) == "string" then
			local klower = string.lower(k)
			for _, pattern in ipairs(HIDDEN_GLOBAL_PATTERNS) do
				if string.find(klower, string.lower(pattern), 1, true) then
					Stealth.hiddenGlobals[k] = v
					_G[k] = nil
					break
				end
			end
		end
	end
end

local function restoreGlobals()
	for k, v in pairs(Stealth.hiddenGlobals) do
		_G[k] = v
	end
	Stealth.hiddenGlobals = {}
end

-- ============================================================
-- 2. 环境伪造：getgenv/getrenv 返回干净表
-- ============================================================
local function buildCleanEnv()
	local clean = {}
	local allowedGlobals = {
		"game", "workspace", "script", "shared", "_G", "_VERSION",
		"assert", "error", "print", "warn", "type", "tostring", "tonumber",
		"next", "pairs", "ipairs", "select", "unpack", "pcall", "xpcall",
		"coroutine", "table", "string", "math", "os", "debug",
		"bit32", "utf8", "buffer", "vector", "Rect", "Region3",
		"Color3", "ColorSequence", "ColorSequenceKeypoint",
		"NumberRange", "NumberSequence", "NumberSequenceKeypoint",
		"PhysicalProperties", "RaycastParams", "OverlapParams",
		"TweenInfo", "DockWidgetPluginGuiInfo",
		"Enum", "Instance", "Vector2", "Vector3", "Vector3int16",
		"CFrame", "UDim", "UDim2", "Ray", "Faces", "Axes",
		"BrickColor", "CatalogSearchParams", "ContentProvider",
		"DateTime", "NumberRange", "PathWaypoint", "Random",
		"Region3", "Region3int16", "Rect", "TweenInfo",
		"Players", "Workspace", "RunService", "UserInputService",
		"TweenService", "HttpService", "CoreGui", "StarterGui",
		"LogService", "MarketplaceService", "ReplicatedStorage",
		"ServerStorage", "ServerScriptService", "StarterPlayer",
		"StarterPack", "Teams", "SoundService", "Lighting",
		"LocalizationService", "TextService", "Chat", "AnalyticsService",
	}
	
	for _, name in ipairs(allowedGlobals) do
		local val = _G[name] or getfenv(0)[name]
		if val ~= nil then
			clean[name] = val
		end
	end
	
	local blocked = {
		"getgenv", "getrenv", "getsenv", "getfenv", "setfenv",
		"getgc", "getreg", "getupvalue", "setupvalue", "getupvalues",
		"getconstants", "getconstant", "setconstant",
		"getprotos", "getproto", "setproto",
		"getstack", "getinfo",
		"hookfunction", "hookmetamethod", "newcclosure",
		"isreadonly", "setreadonly", "getrawmetatable", "setrawmetatable",
		"checkcaller", "getcallingscript", "getscriptclosure",
		"iscclosure", "islclosure",
		"firetouchinterest", "fireclickdetector", "fireproximityprompt",
		"queueonteleport", "queueteleport", "queue_on_teleport",
		"syn", "fluxus", "krnl", "scriptware", "electron", "oxide",
		"identifyexecutor", "getexecutorname", "getexecutorversion",
		"isrbxactive", "gethui", "gethiddenui", "protect_gui",
		"unprotect_gui", "getnilinstances", "getloadedmodules",
		"getscripts", "getmodules", "getrunningscripts",
		"debug.getinfo", "debug.getupvalue", "debug.setupvalue",
		"debug.getlocal", "debug.setlocal", "debug.getregistry",
		"debug.getmetatable", "debug.setmetatable",
	}
	
	for _, name in ipairs(blocked) do
		clean[name] = nil
	end
	
	return clean
end

local function spoofEnvironments()
	Stealth.fakeGenv = buildCleanEnv()
	Stealth.fakeRenv = buildCleanEnv()
	
	pcall(function()
		getfenv(0).getgenv = function() return Stealth.fakeGenv end
		getfenv(0).getrenv = function() return Stealth.fakeRenv end
		getfenv(0).getsenv = function() return Stealth.fakeRenv end
	end)
end

local function restoreEnvironments()
	pcall(function()
		getfenv(0).getgenv = Original.getgenv
		getfenv(0).getrenv = Original.getrenv
		getfenv(0).getsenv = Original.getsenv
	end)
	Stealth.fakeGenv = nil
	Stealth.fakeRenv = nil
end

-- ============================================================
-- 3. 元表保护：防止 __index/__namecall 被反作弊枚举或 Hook
-- ============================================================
local function protectMetatables()
	-- 保护 game 元表
	local gameMt = Original.getrawmetatable(game)
	if gameMt then
		Stealth.protectedMetatables.game = {
			__index = gameMt.__index,
			__namecall = gameMt.__namecall,
			__newindex = gameMt.__newindex,
			__tostring = gameMt.__tostring,
			__metatable = gameMt.__metatable,
		}
		pcall(function()
			Original.setreadonly(gameMt, false)
			gameMt.__metatable = "The metatable is locked"
			Original.setreadonly(gameMt, true)
		end)
	end
	
	-- 保护 workspace 元表
	local wsMt = Original.getrawmetatable(workspace)
	if wsMt then
		Stealth.protectedMetatables.workspace = {
			__index = wsMt.__index,
			__namecall = wsMt.__namecall,
			__newindex = wsMt.__newindex,
			__tostring = wsMt.__tostring,
			__metatable = wsMt.__metatable,
		}
		pcall(function()
			Original.setreadonly(wsMt, false)
			wsMt.__metatable = "The metatable is locked"
			Original.setreadonly(wsMt, true)
		end)
	end
	
	-- 保护 LocalPlayer 元表
	local lpMt = Original.getrawmetatable(LocalPlayer)
	if lpMt then
		Stealth.protectedMetatables.LocalPlayer = {
			__index = lpMt.__index,
			__namecall = lpMt.__namecall,
			__newindex = lpMt.__newindex,
			__tostring = lpMt.__tostring,
			__metatable = lpMt.__metatable,
		}
		pcall(function()
			Original.setreadonly(lpMt, false)
			lpMt.__metatable = "The metatable is locked"
			Original.setreadonly(lpMt, true)
		end)
	end
	
	-- 保护全局表元表
	local gMt = Original.getrawmetatable(_G)
	if gMt then
		Stealth.protectedMetatables._G = {
			__index = gMt.__index,
			__newindex = gMt.__newindex,
			__metatable = gMt.__metatable,
		}
		pcall(function()
			Original.setreadonly(gMt, false)
			gMt.__metatable = "The metatable is locked"
			Original.setreadonly(gMt, true)
		end)
	end
end

local function restoreMetatables()
	for name, mt in pairs(Stealth.protectedMetatables) do
		local target = ({ game = game, workspace = workspace, LocalPlayer = LocalPlayer, _G = _G })[name]
		if target then
			local currentMt = Original.getrawmetatable(target)
			if currentMt then
				pcall(function()
					Original.setreadonly(currentMt, false)
					for k, v in pairs(mt) do
						currentMt[k] = v
					end
					Original.setreadonly(currentMt, true)
				end)
			end
		end
	end
	Stealth.protectedMetatables = {}
end

-- ============================================================
-- 4. 连接/事件隐身：不留可被枚举的连接痕迹
-- ============================================================
local HiddenConnections = {}

local function wrapConnection(event, callback)
	local wrapped = function(...)
		local ok, err = pcall(callback, ...)
		if not ok then end -- 静默失败
	end
	
	local conn = event:Connect(wrapped)
	table.insert(HiddenConnections, conn)
	return conn
end

local function clearHiddenConnections()
	for _, conn in ipairs(HiddenConnections) do
		pcall(function() conn:Disconnect() end)
	end
	HiddenConnections = {}
end

-- ============================================================
-- 5. 实例隐身：CoreGui/PlayerGui 中不创建可被发现的对象
-- ============================================================
local function hideInstances()
	local toRemove = {}
	for _, obj in ipairs(CoreGui:GetDescendants()) do
		if obj.Name:lower():find("thubx") or obj.Name:lower():find("windui") then
			table.insert(toRemove, obj)
		end
	end
	for _, obj in ipairs(toRemove) do
		pcall(function() obj:Destroy() end)
	end
end

-- ============================================================
-- 6. 网络流量伪装：RemoteEvent/RemoteFunction 调用时机随机化
-- ============================================================
local NetworkDelay = {}
NetworkDelay.__index = NetworkDelay

function NetworkDelay.new()
	local self = setmetatable({}, NetworkDelay)
	self.pending = {}
	self.active = false
	return self
end

function NetworkDelay:queue(remote, method, args, delayRange)
	delayRange = delayRange or {0.01, 0.1}
	table.insert(self.pending, {
		remote = remote,
		method = method,
		args = args,
		executeAt = tick() + math.random() * (delayRange[2] - delayRange[1]) + delayRange[1],
	})
end

function NetworkDelay:process()
	local now = tick()
	local i = 1
	while i <= #self.pending do
		local item = self.pending[i]
		if now >= item.executeAt then
			pcall(function()
				item.remote[item.method](item.remote, unpack(item.args))
			end)
			table.remove(self.pending, i)
		else
			i = i + 1
		end
	end
end

function NetworkDelay:enable()
	self.active = true
	self.conn = RunService.Heartbeat:Connect(function()
		if self.active then self:process() end
	end)
end

function NetworkDelay:disable()
	self.active = false
	if self.conn then self.conn:Disconnect() end
	self.pending = {}
end

local networkDelay = NetworkDelay.new()

-- ============================================================
-- 7. 字符串运行时加密：敏感字符串不以明文存在内存
-- ============================================================
local StringVault = {}
StringVault.__index = StringVault

function StringVault.new()
	local self = setmetatable({}, StringVault)
	self.key = "THX_" .. math.random(100000, 999999) .. "_" .. tick()
	self.store = {}
	return self
end

function StringVault:put(name, plaintext)
	local encrypted = {}
	local keyBytes = { self.key:byte(1, #self.key) }
	for i = 1, #plaintext do
		local b = plaintext:byte(i)
		local k = keyBytes[(i - 1) % #keyBytes + 1]
		table.insert(encrypted, string.char(bit32.bxor(b, k)))
	end
	self.store[name] = table.concat(encrypted)
	return self.store[name]
end

function StringVault:get(name)
	local encrypted = self.store[name]
	if not encrypted then return nil end
	local decrypted = {}
	local keyBytes = { self.key:byte(1, #self.key) }
	for i = 1, #encrypted do
		local b = encrypted:byte(i)
		local k = keyBytes[(i - 1) % #keyBytes + 1]
		table.insert(decrypted, string.char(bit32.bxor(b, k)))
	end
	return table.concat(decrypted)
end

function StringVault:clear()
	for k in pairs(self.store) do
		self.store[k] = nil
	end
	self.key = nil
end

local stringVault = StringVault.new()

-- 预存敏感字符串
stringVault:put("windui_url", "https://raw.githubusercontent.com/wjm13206/THubX/refs/heads/main/main.lua")
stringVault:put("github_repo", "wjm13206/THubX")
stringVault:put("hub_name", "THubX")
stringVault:put("load_marker", "THubXLoaded")
stringVault:put("loading_marker", "THubXLoading")

-- ============================================================
-- 8. 主启停逻辑
-- ============================================================
local function enableStealth()
	if Stealth.enabled then return end
	Stealth.enabled = true
	
	hideGlobals()
	spoofEnvironments()
	protectMetatables()
	hideInstances()
	networkDelay:enable()
	
	-- 定期维护
	Stealth.connections.maintenance = RunService.Heartbeat:Connect(function()
		if not Stealth.enabled then return end
		if tick() % 30 < 0.1 then hideGlobals() end
		if tick() % 60 < 0.1 then hideInstances() end
	end)
	
	-- 密钥轮换
	Stealth.connections.keyRotation = task.spawn(function()
		while Stealth.enabled do
			task.wait(300)
			if Stealth.enabled then
				stringVault:clear()
				stringVault = StringVault.new()
				stringVault:put("windui_url", "https://raw.githubusercontent.com/wjm13206/THubX/refs/heads/main/main.lua")
				stringVault:put("github_repo", "wjm13206/THubX")
				stringVault:put("hub_name", "THubX")
			end
		end
	end)
end

local function disableStealth()
	if not Stealth.enabled then return end
	Stealth.enabled = false
	
	restoreGlobals()
	restoreEnvironments()
	restoreMetatables()
	clearHiddenConnections()
	networkDelay:disable()
	stringVault:clear()
	
	for _, conn in pairs(Stealth.connections) do
		if typeof(conn) == "RBXScriptConnection" then
			conn:Disconnect()
		elseif type(conn) == "thread" then
			task.cancel(conn)
		end
	end
	Stealth.connections = {}
end

-- ============================================================
-- 9. 自动启用（无 UI）
-- ============================================================
task.defer(enableStealth)

-- 卸载清理
Unload.OnUnload(disableStealth)

-- ============================================================
-- 10. 导出工具函数供其他模块使用
-- ============================================================
M.StringVault = stringVault
M.NetworkDelay = networkDelay
M.HiddenConnections = HiddenConnections
M.wrapConnection = wrapConnection

return M