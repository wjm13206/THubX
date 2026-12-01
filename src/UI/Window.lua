local Config = require("../Core/Config")
local Services = require("../Core/Services")
local Utils = require("../Core/Utils")
local Confirm = require("../Core/Confirm")
local ConfigStore = require("../Core/ConfigStore")
local Unload = require("../Core/Unload")

local WindowLoader = {}

local prefetchedSource = nil
local prefetching = false
local prefetchDone = false

-- Prefetch WindUI in parallel with game loading/init
function WindowLoader.Prefetch()
	if Utils.GetWindUI() or prefetching or prefetchDone then
		return
	end
	prefetching = true
	task.spawn(function()
		local ok, res = pcall(Utils.HttpGetWithRetry, Config.WindUIUrl, 3)
		if ok and type(res) == "string" and #res > 0 then
			prefetchedSource = res
		end
		prefetching = false
		prefetchDone = true
	end)
end

function WindowLoader.LoadWindUI()
	if Utils.GetWindUI() then
		return Utils.GetWindUI()
	end
	WindowLoader.Prefetch()
	while not prefetchDone do
		task.wait()
	end
	if not prefetchedSource then
		-- Fallback if prefetch failed (e.g. network not ready during early game load)
		local ok, res = pcall(Utils.HttpGetWithRetry, Config.WindUIUrl, 3)
		if not ok then
			error("WindUI download failed: " .. tostring(res))
		end
		prefetchedSource = res
	end
	local fn, err = loadstring(prefetchedSource)
	if not fn then
		error("WindUI parse failed: " .. tostring(err))
	end
	local WindUI = fn()
	prefetchedSource = nil
	Utils.SetWindUI(WindUI)
	return WindUI
end

local function openButtonConfig()
	return {
		Title = Config.Title,
		Icon = "rocket",
		Enabled = true,
		Draggable = true,
		OnlyMobile = false,
		CornerRadius = UDim.new(1, 0),
		StrokeThickness = 2,
	}
end

function WindowLoader.Create()
	WindowLoader.Prefetch()
	local WindUI = WindowLoader.LoadWindUI()

	local Window = WindUI:CreateWindow({
		Title = Config.Title,
		Icon = "rocket",
		Author = Config.Author,
		Folder = Config.Folder,
		Theme = Config.Theme,
		Size = UDim2.fromOffset(580, 460),
		MinSize = Vector2.new(560, 350),
		MaxSize = Vector2.new(850, 560),
		ToggleKey = Enum.KeyCode.RightShift,
		Transparent = true,
		Resizable = true,
		SideBarWidth = 200,
		ScrollBarEnabled = true,
		HideSearchBar = false,
		-- Force open button on PC too (WindUI defaults to mobile only)
		OpenButton = openButtonConfig(),
	})

	-- Compatibility: some WindUI versions have EditOpenButton
	if Window.EditOpenButton then
		pcall(function()
			Window:EditOpenButton(openButtonConfig())
		end)
	end

	local Tabs = {
		Movement = Window:Tab({ Title = "Movement", Icon = "bird" }),
		Flight = Window:Tab({ Title = "Flight", Icon = "plane" }),
		ESP = Window:Tab({ Title = "ESP", Icon = "eye" }),
		Visual = Window:Tab({ Title = "Visual", Icon = "palette" }),
		Combat = Window:Tab({ Title = "Combat", Icon = "swords" }),
		Hanker = Window:Tab({ Title = "Hanker", Icon = "shield-alert" }),
		Teleport = Window:Tab({ Title = "Teleport", Icon = "map-pin" }),
		Interact = Window:Tab({ Title = "Interact", Icon = "mouse-pointer-click" }),
		Protect = Window:Tab({ Title = "Protect", Icon = "shield" }),
		Camera = Window:Tab({ Title = "Camera", Icon = "video" }),
		Data = Window:Tab({ Title = "Data", Icon = "database" }),
		Chat = Window:Tab({ Title = "Chat", Icon = "message-circle" }),
		Games = Window:Tab({ Title = "Games", Icon = "gamepad-2" }),
		Basic = Window:Tab({ Title = "Basic", Icon = "pencil-ruler" }),
		ScriptHub = Window:Tab({ Title = "ScriptHub", Icon = "computer" }),
		Audio = Window:Tab({ Title = "Audio", Icon = "audio-waveform" }),
		Filter = Window:Tab({ Title = "Filter", Icon = "sparkles" }),
		Settings = Window:Tab({ Title = "Settings", Icon = "settings" }),
	}

	-- Setup config for this game, then wrap tabs to auto-assign Flags
	pcall(function()
		ConfigStore.Setup(Window)
		ConfigStore.WrapTabs(Tabs)
	end)

	-- Settings page: Folder navigation (see API.md) - UI / System / Saved Settings
	local uiFolder = Tabs.Settings:Folder({ Title = "UI", Icon = "palette" })
	uiFolder:Keybind({
		Title = "Toggle Key",
		Icon = "keyboard",
		Value = "RightShift",
		Callback = function(v)
			local code = Enum.KeyCode[v]
			if code then
				pcall(function()
					Window:SetToggleKey(code)
				end)
			end
		end,
	})
	uiFolder:Dropdown({
		Title = "Theme",
		Icon = "palette",
		Values = (function()
			local ok, themes = pcall(function()
				return WindUI:GetThemes()
			end)
			if ok and type(themes) == "table" then
				local names = {}
				for name in pairs(themes) do
					table.insert(names, name)
				end
				table.sort(names)
				if #names > 0 then
					return names
				end
			end
			return { "Dark", "Light" }
		end)(),
		Value = (function()
			local ok, current = pcall(function()
				return WindUI:GetCurrentTheme()
			end)
			if ok and type(current) == "string" then
				return current
			end
			return Config.Theme
		end)(),
		Callback = function(v)
			pcall(function()
				WindUI:SetTheme(v)
			end)
		end,
	})

	local sysFolder = Tabs.Settings:Folder({ Title = "System", Icon = "settings-2" })
	sysFolder:Button({
		Title = "Unload",
		Icon = "trash-2",
		Callback = function()
			Confirm.Show(Window, {
				Title = "Unload",
				Content = "Unload and cleanup all features? UI will close and cannot be restored.",
				ConfirmText = "Unload",
				OnConfirm = function()
					pcall(function()
						Window:Destroy()
					end)
					Unload.Run()
					Utils.Info("unloaded")
				end,
			})
		end,
	})

	-- Saved settings: per-game isolation in WindUI/THubX/config/Game_<PlaceId>.json
	-- Auto-saves silently on unload; only provides delete button
	local saveFolder = Tabs.Settings:Folder({ Title = "Saved Settings", Icon = "save" })
	pcall(function()
		if saveFolder.Paragraph then
			saveFolder:Paragraph({
				Title = "Game Settings",
				Desc = ConfigStore.GameKey() .. " (per-game, auto-saved on unload)",
			})
		end
	end)
	saveFolder:Button({
		Title = "Delete Saved Settings",
		Icon = "trash",
		Callback = function()
			Confirm.Show(Window, {
				Title = "Delete Saved Settings",
				Content = "Delete saved UI settings for this game? Next launch will use defaults.",
				ConfirmText = "Delete",
				OnConfirm = function()
					if ConfigStore.Delete() then
						Utils.Info("saved settings deleted")
					else
						Utils.NotifyFallback("", "executor doesn't support config save", Config.ShowNotifications)
					end
				end,
			})
		end,
	})

	-- Auto-cleanup on window close/destroy to prevent lingering connections/ESP
	pcall(function()
		if Window.OnClose then
			Window:OnClose(function()
				Unload.Run()
			end)
		end
	end)
	pcall(function()
		if Window.OnDestroy then
			Window:OnDestroy(function()
				Unload.Run()
			end)
		end
	end)

	return WindUI, Window, Tabs
end

return WindowLoader