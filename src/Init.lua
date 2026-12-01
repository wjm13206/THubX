local Config = require("./Core/Config")
local Services = require("./Core/Services")
local Utils = require("./Core/Utils")
local Unload = require("./Core/Unload")
local ConfigStore = require("./Core/ConfigStore")
local WindowLoader = require("./UI/Window")

-- Prefetch WindUI in parallel with game loading
pcall(WindowLoader.Prefetch)

if not game:IsLoaded() then
	game.Loaded:Wait()
end

if not Utils.EnsureSingleRun() then
	return
end

local startTime = tick()
Utils.Info("init")

-- Load timeout protection: allow re-execution after 60s if stuck
local loadDone = false
task.spawn(function()
	task.wait(60)
	if not loadDone then
		Utils.MarkUnloaded()
		Utils.NotifyFallback("", "load timeout", Config.ShowNotifications)
		Utils.Info("load timeout")
	end
end)

local ok, WindUI, Window, Tabs = pcall(WindowLoader.Create)
if not ok then
	Utils.NotifyFallback("", "WindUI load failed", Config.ShowNotifications)
	Utils.MarkUnloaded()
	loadDone = true
	error(tostring(WindUI))
end
if (not Window) or (not Tabs) then
	Utils.NotifyFallback("", "WindUI window nil", Config.ShowNotifications)
	Utils.MarkUnloaded()
	loadDone = true
	error("WindUI window nil")
end

Utils.SetWindUI(WindUI)

local Registry = require("./Modules/Registry")
local ctx = {
	WindUI = WindUI,
	Window = Window,
	Config = Config,
	Services = Services,
	Utils = Utils,
}

local tabNames = {}
for name, tab in pairs(Tabs) do
	tabNames[tab] = name
end

local folderCache = {}
local function tabNameOf(tab)
	return tabNames[tab] or "Custom"
end

-- Folder navigation (see API.md): each feature creates a Folder under its Tab,
-- all toggles/params attached to that Folder; sub-groups use folder:Folder
ctx.Folder = function(tab, title, opts)
	assert(type(tab) == "table" and tab.Folder, "ctx.Folder requires valid Tab")
	assert(type(title) == "string", "ctx.Folder requires title")
	folderCache[tab] = folderCache[tab] or {}
	if folderCache[tab][title] then
		return folderCache[tab][title]
	end
	opts = opts or {}
	if opts.Title == nil then
		opts.Title = title
	end
	local folder = tab:Folder(opts)
	pcall(function()
		ConfigStore.WrapObject(folder, "THX_" .. tabNameOf(tab) .. "_" .. title)
	end)
	folderCache[tab][title] = folder
	return folder
end

-- Silent auto-save on unload (skipped if executor doesn't support files)
Unload.OnUnload(function()
	ConfigStore.Save()
end)

-- Time-slice batch module registration: each module gets ~6ms budget,
-- yields frame only when exceeded - avoids per-module task.wait overhead
local FRAME_BUDGET = 0.006
local frameStart = time()
local failed = {}
for _, item in Registry do
	local okLoad, mod = pcall(item.Load)
	if not okLoad then
		table.insert(failed, item.Name)
		warn("module load fail: " .. item.Name .. " " .. tostring(mod))
	else
		if type(mod) ~= "table" or type(mod.Init) ~= "function" then
			table.insert(failed, item.Name)
			warn("module invalid: " .. item.Name .. " (" .. type(mod) .. ")")
		else
			local okMod, err = pcall(function()
				mod.Init(Tabs, ctx)
			end)
			if not okMod then
				table.insert(failed, item.Name)
				warn("module init fail: " .. item.Name .. " " .. tostring(err))
			end
		end
	end
	if time() - frameStart >= FRAME_BUDGET then
		task.wait()
		frameStart = time()
	end
end

-- Apply saved settings for this game after all modules registered
pcall(function()
	ConfigStore.Load()
end)

-- Default select first tab
pcall(function()
	if Tabs and Tabs.Movement and Tabs.Movement.Select then
		Tabs.Movement:Select()
	end
end)

local cost = string.format("%.2f", tick() - startTime)
loadDone = true
Utils.MarkLoaded()
if #failed > 0 then
	WindUI:Notify({
		Title = "",
		Content = "done " .. cost .. "s, " .. #failed .. " failed: " .. table.concat(failed, ","),
		Duration = 10,
	})
else
	WindUI:Notify({
		Title = "",
		Content = "ok " .. cost .. "s",
		Duration = 5,
	})
end
Utils.Info("ok " .. cost .. "s")