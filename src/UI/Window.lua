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

-- 提前下载 WindUI，与游戏加载/其余初始化并行
function WindowLoader.Prefetch()
	if _G.THubXWindUI or prefetching or prefetchDone then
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
	if _G.THubXWindUI then
		return _G.THubXWindUI
	end
	WindowLoader.Prefetch()
	while not prefetchDone do
		task.wait()
	end
	if not prefetchedSource then
		-- 预下载失败（例如游戏尚未加载时网络未就绪）时再补一次
		local ok, res = pcall(Utils.HttpGetWithRetry, Config.WindUIUrl, 3)
		if not ok then
			error("[THubX] WindUI 下载失败: " .. tostring(res))
		end
		prefetchedSource = res
	end
	local fn, err = loadstring(prefetchedSource)
	if not fn then
		error("[THubX] WindUI 解析失败: " .. tostring(err))
	end
	local WindUI = fn()
	prefetchedSource = nil
	_G.THubXWindUI = WindUI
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
		-- 最小化/关闭后的悬浮重开按钮：默认 WindUI 只在移动端显示，
		-- 强制 PC 也显示
		OpenButton = openButtonConfig(),
	})

	-- 兼容处理
	if Window.EditOpenButton then
		pcall(function()
			Window:EditOpenButton(openButtonConfig())
		end)
	end

	local Tabs = {
		Movement = Window:Tab({ Title = "移动", Icon = "bird" }),
		Flight = Window:Tab({ Title = "飞行", Icon = "plane" }),
		ESP = Window:Tab({ Title = "透视", Icon = "eye" }),
		Visual = Window:Tab({ Title = "视觉", Icon = "palette" }),
		Combat = Window:Tab({ Title = "战斗", Icon = "swords" }),
		Hanker = Window:Tab({ Title = "恶劣", Icon = "shield-alert" }),
		Teleport = Window:Tab({ Title = "传送", Icon = "map-pin" }),
		Interact = Window:Tab({ Title = "互动", Icon = "mouse-pointer-click" }),
		Protect = Window:Tab({ Title = "防护", Icon = "shield" }),
		Camera = Window:Tab({ Title = "视角", Icon = "video" }),
		Data = Window:Tab({ Title = "数据", Icon = "database" }),
		Chat = Window:Tab({ Title = "聊天", Icon = "message-circle" }),
		Games = Window:Tab({ Title = "游戏", Icon = "gamepad-2" }),
		Basic = Window:Tab({ Title = "基础设置", Icon = "pencil-ruler" }),
		ScriptHub = Window:Tab({ Title = "脚本中心", Icon = "computer" }),
		Audio = Window:Tab({ Title = "音频", Icon = "audio-waveform" }),
		Filter = Window:Tab({ Title = "滤镜", Icon = "sparkles" }),
		Settings = Window:Tab({ Title = "设置", Icon = "settings" }),
	}

	-- 当前设置：先建本游戏配置，再给元素自动补 Flag（模块加载时注册进配置）
	pcall(function()
		ConfigStore.Setup(Window)
		ConfigStore.WrapTabs(Tabs)
	end)

	-- 设置页：Folder 导航（见 API.md），界面 / 系统 / 当前设置各为一个文件夹
	local uiFolder = Tabs.Settings:Folder({ Title = "界面", Icon = "palette" })
	uiFolder:Keybind({
		Title = "界面开关按键",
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
		Title = "主题",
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

	local sysFolder = Tabs.Settings:Folder({ Title = "系统", Icon = "settings-2" })
	sysFolder:Button({
		Title = "卸载 THubX",
		Icon = "trash-2",
		Callback = function()
			Confirm.Show(Window, {
				Title = "卸载 THubX",
				Content = "确定要卸载并清理所有功能吗？界面将关闭且无法恢复。",
				ConfirmText = "卸载",
				OnConfirm = function()
					pcall(function()
						Window:Destroy()
					end)
					Unload.Run()
					Utils.Info("已卸载")
				end,
			})
		end,
	})

	-- 界面设置：按游戏隔离，存于 WindUI/THubX/config/Game_<PlaceId>.json
	-- 保存是静默自动的（卸载时自动保存），这里只提供删除
	local saveFolder = Tabs.Settings:Folder({ Title = "当前设置", Icon = "save" })
	pcall(function()
		if saveFolder.Paragraph then
			saveFolder:Paragraph({
				Title = "本游戏设置",
				Desc = ConfigStore.GameKey() .. "（每个游戏独立保存，卸载时自动写入）",
			})
		end
	end)
	saveFolder:Button({
		Title = "删除本游戏已保存设置",
		Icon = "trash",
		Callback = function()
			Confirm.Show(Window, {
				Title = "删除已保存设置",
				Content = "确定要删除当前游戏已保存的界面设置吗？删除后下次启动恢复默认设置。",
				ConfirmText = "删除",
				OnConfirm = function()
					if ConfigStore.Delete() then
						Utils.Info("已保存设置已删除")
					else
						Utils.NotifyFallback("THubX", "当前执行器不支持设置保存")
					end
				end,
			})
		end,
	})

	-- 窗口关闭/销毁时自动清理，避免残留连接与 ESP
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
