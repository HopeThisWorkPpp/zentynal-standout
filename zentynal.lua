local __hubOk, __hubErr = xpcall(function()
--[[
    Zentynal  -  Zentynal  -  v1.0
    Mapped live 2026-11-21 (place 128828638194450):
      combat   Remotes.Combat  ("Swing", "PressedSkill", "Block", "Summon", "Dash" ...) sent by Core.PlayerController
               -> the hub drives it with real input taps (M1 / R / F / E / 1-4) so every client check still runs
      skills   PlayerGui.MainHUD.Skills[<name>].Cooldown  (X scale > 0 while recharging), names in Data.Skills.Skill1-4
      stand    character:<Name> model, attributes StandName / Skill;  Data.SkillActive while a move plays
      world    Workspace.Game.{Players, NPCs, Areas, BountyWorld, ItemSpawnNodes, Gardening}
      pickups  ProximityPrompts ("Pick Up", "Search the sand", "Uncover supplies", "Harvest fruit", ...)
    Input only registers while the Roblox window is focused.
]]

if not game:IsLoaded() then game.Loaded:Wait() end

if getgenv().ZentynalSO then pcall(getgenv().ZentynalSO.unload) end

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local VIM         = game:GetService("VirtualInputManager")
local TeleportSvc = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local StatsSvc    = game:GetService("Stats")
local Lighting    = game:GetService("Lighting")
local Workspace   = game:GetService("Workspace")
local Camera      = Workspace.CurrentCamera
local LP          = Players.LocalPlayer
local Mouse       = LP:GetMouse()

--#region SOLOHUBUI-EMBED
local UI_SOURCE = [=[
--[[
	Zentynal UI  --  standalone UI library
	Black, white and a little grey. No game code and no loading screen.

		local UI = loadstring(readfile("ZentynalUI.lua"))()

		UI.init({
			title    = "Zentynal",
			version  = "v1.0",
			guiName  = "ZentynalUI",          -- running it again replaces the old window
			folder   = "Zentynal",            -- where saved configs go
			discord  = "discord.gg/zentynal",
			plan     = "Freemium",           -- or "Premium": shown under the player's name
			logoPath = "Solo/logo.png",
		})

		UI.Cfg.MySpeed = 16                  -- a default: set it before the control

		UI.group("Main")                     -- a collapsible sidebar group
		UI.home({})                          -- ready-made Home page
		local page = UI.page("Combat", nil, "swords")

		page:Section("Settings")             -- a card; cards fill two columns
		page:Toggle("Enable thing", "MyFlag", "shows on hover", function(on) end, "P")
		page:Slider("Speed", "MySpeed", 1, 100, 1, " studs", nil, function(v) end)
		page:Dropdown("Mode", "MyMode", { "A", "B" }, false, nil, function(v) end)
		page:Input("Name", nil, "type here", "MyName", function(text) end)
		page:Color("Box color", "MyColor", Color3.new(1, 1, 1), nil, function(c) end)
		page:Buttons({ { "Start", function() end }, { "Stop", function() end } })
		page:Button("Do it", "shows on hover", "Run", function() end)
		page:Divider()
		local info  = page:Info("text")      -- info:Set("new text")
		local tiles = page:Tiles({ "Kills", "Time" }, 2)   -- tiles.Kills.Text = "12"

		local sub = page:Sub("More")         -- a tab at the top of the page, same methods

		UI.group("Other")
		UI.settings()                        -- configs, menu key, scale, unload
		UI.select(UI.pages[1])
		UI.autoload()                        -- loads the autoload config, if one is set

	Values live in UI.Cfg[flag]. Right-click any toggle to bind a key to it.
	RightShift hides the window.
]]

local Players      = game:GetService("Players")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService   = game:GetService("RunService")
local HttpService  = game:GetService("HttpService")
local TextService  = game:GetService("TextService")
local LP           = Players.LocalPlayer
local GENV         = (getgenv and getgenv()) or _G

local CFG = {
	title    = "Zentynal",
	subtitle = "",
	version  = "v1.0",
	guiName  = "ZentynalUI",
	accent   = "White",
	folder   = "Zentynal",
	discord  = "discord.gg/zentynal",
	plan     = "Freemium",
	logoPath = "Solo/logo.png",
}

local Cfg = setmetatable({ Keybinds = {} }, { __index = function() return false end })

-- Potassium and friends drop the thread's capabilities once game functions are
-- called; restoring identity keeps later gui writes legal. Harmless elsewhere.
local function own()
	pcall(function()
		if setthreadidentity then setthreadidentity(8) end
	end)
end

local CONNS = {}
local alive = true
local function track(c)
	CONNS[#CONNS + 1] = c
	return c
end

local userSave
local function save()
	if userSave then
		task.spawn(userSave)
	end
end

local rgb = Color3.fromRGB
local ACCENTS = {
	White = { rgb(255, 255, 255), rgb(214, 214, 214) },
	Grey  = { rgb(176, 176, 176), rgb(150, 150, 150) },
}
local T = {
	bg          = rgb(9, 9, 10),
	rail        = rgb(9, 9, 10),
	card        = rgb(16, 16, 18),
	lift        = rgb(29, 29, 32),
	fill        = rgb(54, 54, 59),
	line        = rgb(31, 31, 34),
	text        = rgb(255, 255, 255),
	dim         = rgb(170, 170, 175),
	mute        = rgb(116, 116, 122),
	accent      = ACCENTS.White[1],
	accentHover = ACCENTS.White[2],
	ink         = rgb(0, 0, 0),
	good        = rgb(255, 255, 255),
	bad         = rgb(120, 120, 120),
}
local F = {
	title = Enum.Font.BuilderSansBold,
	mid   = Enum.Font.BuilderSansMedium,
	body  = Enum.Font.BuilderSans,
	mono  = Enum.Font.BuilderSansMedium,
}
local MOBILE = UIS.TouchEnabled and not UIS.KeyboardEnabled
local ROW = MOBILE and 40 or 32
local CTL = MOBILE and 34 or 28

local UI = { themed = {}, controls = {}, toggles = {}, touched = {}, binding = nil }

-- controls register a repaint here, so a loaded config redraws the whole window
function UI.themedBy(fn)
	UI.themed[#UI.themed + 1] = fn
	return fn
end

function UI.refresh()
	own()
	for _, fn in ipairs(UI.themed) do
		pcall(fn)
	end
end

function UI.setAccent(name)
	local p = ACCENTS[name] or ACCENTS.White
	T.accent, T.accentHover = p[1], p[2]
	UI.refresh()
end

function UI.new(class, props, children)
	local o = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		elseif k == "Font" and typeof(v) == "Font" then
			o.FontFace = v
		else
			o[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = o
	end
	o.Parent = parent
	return o
end
local new = UI.new

function UI.corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 6) })
end

function UI.stroke(col, transp)
	return new("UIStroke", { Color = col or T.line, Thickness = 1, Transparency = transp or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

function UI.tween(o, t, props)
	TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

function UI.pad(l, r, t, b)
	return new("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingRight = UDim.new(0, r or l), PaddingTop = UDim.new(0, t or l), PaddingBottom = UDim.new(0, b or t or l) })
end

function UI.text(props, kids)
	props.BackgroundTransparency = 1
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	return new("TextLabel", props, kids)
end

local function vlist(gap)
	return new("UIListLayout", { Padding = UDim.new(0, gap or 0), SortOrder = Enum.SortOrder.LayoutOrder })
end

local function textWidth(text, size, font)
	return TextService:GetTextSize(text, size, font, Vector2.new(1000, 100)).X
end

-- Lucide icons (ISC licence) by their Roblox image ids
local ICONS = {
	bell = 123130994927055, check = 93912665739148, chevron = 117180161825809, clock = 74192896732547,
	crosshair = 87144352307029, crown = 82713747993935, cpu = 120741046380530, eye = 111545834461192,
	hammer = 115289920652097, house = 76201794045889, search = 91945241943601, server = 137536208031314,
	settings = 133220441796193, shield = 129838924496395, sliders = 10734963400, swords = 101454174088778,
	star = 101421323940034, zap = 124496590373771, minus = 94928568214894, x = 77236530693648,
	guard = 10734951367, list = 74855969717709,
	sparkles = 138635884129147, sword = 124448418211665, flag = 78183383236196, trophy = 131545003268773, gift = 109855212076373, cart = 128420521375441, users = 115398113982385, user = 136485052187963, map = 95107167260947, mappin = 84279202219901, globe = 114238209622913, plane = 126985561580989, gauge = 110273524101447, activity = 94212016861936, heart = 129352925579546, safe = 87354736164608, pickaxe = 105888023317688, fish = 124360663785796, package = 97261141732706, backpack = 140420225386018, coins = 116510979641930, gem = 112904952151156, scroll = 74072101474951, book = 129845326810392, checks = 99809353635593, wrench = 112148279212860, anvil = 100203029845919, bot = 80451686744860, loop = 121886242955173, keyboard = 121474456068237, fist = 83341608917591, ball = 80231809663849, arrowup = 84505444262658, trending = 81819858538839, chart = 97915995538580, timer = 85473888890506, snow = 101235206534566, wind = 114551690399915, flame = 98218034436456, skull = 137726256442333, ghost = 113822048130017, dumbbell = 80277236776212, branch = 90490195516649, webhook = 112812457747322, message = 127255077587058, bug = 83626408925438, radar = 138528222906635, scaneye = 99244790601968, locate = 84467676590391, shirt = 106579555405966, palette = 86350350950064, wand = 82546429942392, steps = 139192589041315, camera = 79950339943067, gamepad = 92483947987410, route = 89968303228953, focus = 87493973153317, lock = 134724289526879, save = 126116963775616, folder = 80846616596607, monitor = 72664649203050, info = 124560466474914, layers = 81973586053257,
	target = 87563802520297, bars = 74855969717709, up = 124496590373771, pin = 87144352307029,
}

-- each script fills this in with icons that fit its game; the names below cover the rest
UI.gameIcons = { ["Combat"] = "fist", ["Auto Farm"] = "bot", ["Teleport"] = "plane", ["Mob Farm"] = "swords", ["Boss Farm"] = "skull", ["Skills"] = "sparkles", ["Items"] = "package", ["Story Farm"] = "book", ["XP Farm"] = "trending", ["Bounty Hunt"] = "target", ["Raids"] = "flame", ["World Events"] = "bell", ["Stand"] = "ghost" }
local PAGE_ICONS = {
	home = "house", settings = "settings", player = "user", players = "users", visuals = "eye", esp = "eye", stats = "chart",
	configs = "folder", config = "folder", server = "server", servers = "server", webhook = "webhook", performance = "gauge",
	safety = "safe", travel = "plane", world = "globe", rewards = "gift", combat = "swords",
}
-- section icons go by words in the title, first match wins
local SECTION_ICONS = {
	{ "parry", "shield" }, { "defens", "shield" }, { "safe", "safe" }, { "protect", "safe" }, { "surviv", "heart" }, { "heal", "heart" }, { "recover", "heart" }, { "death", "heart" },
	{ "boss", "skull" }, { "raid", "flame" }, { "wave", "layers" }, { "titan", "skull" }, { "bount", "target" }, { "kaitun", "bot" }, { "autofarm", "bot" }, { "auto farm", "bot" }, { "auto play", "bot" },
	{ "webhook", "webhook" }, { "discord", "message" }, { "chat", "message" }, { "message", "message" }, { "alert", "bell" }, { "warning", "bell" }, { "log", "scroll" }, { "quest", "scroll" }, { "mission", "scroll" }, { "stor", "book" }, { "history", "clock" },
	{ "config", "folder" }, { "profile", "folder" }, { "preset", "save" }, { "loadout", "backpack" }, { "share", "save" }, { "files", "folder" },
	{ "min", "pickaxe", "^mining" }, { "fish", "fish" }, { "rod ", "fish" }, { "forge", "anvil" }, { "craft", "anvil" }, { "upgrade", "trending" }, { "progress", "trending" }, { "level", "trending" }, { "xp", "trending" }, { "mastery", "trending" },
	{ "shop", "cart" }, { "buy", "cart" }, { "merchant", "cart" }, { "trader", "cart" }, { "sell", "coins" }, { "gold", "coins" }, { "money", "coins" }, { "spend", "coins" }, { "code", "gift" }, { "reward", "gift" }, { "claim", "gift" }, { "chest", "gift" },
	{ "halloween", "ghost" }, { "stand", "ghost" }, { "shifter", "zap" }, { "skill tree", "branch" }, { "skill", "sparkles" }, { "moves", "sparkles" }, { "perk", "gem" }, { "mythic", "gem" }, { "spin", "loop" }, { "roll", "loop" }, { "hop", "loop" }, { "streak", "flame" }, { "aura", "zap" },
	{ "shot", "target" }, { "shoot", "target" }, { "green", "target" }, { "dribble", "ball" }, { "ball", "ball" }, { "hotkey", "keyboard" }, { "macro", "keyboard" }, { "combo", "keyboard" }, { "control", "gamepad" }, { "menu", "sliders" },
	{ "lock", "focus" }, { "aim", "crosshair" }, { "target", "crosshair" }, { "trigger", "crosshair" }, { "crosshair", "crosshair" }, { "tracker", "radar" }, { "radar", "radar" }, { "esp", "eye" }, { "box", "scaneye" }, { "tracer", "scaneye" }, { "cham", "scaneye" }, { "wallhack", "scaneye" }, { "view", "camera" }, { "camera", "camera" },
	{ "teleport", "plane" }, { "travel", "plane" }, { "place", "mappin" }, { "spot", "mappin" }, { "waypoint", "mappin" }, { "area", "map" }, { "path", "route" }, { "route", "route" }, { "position", "locate" }, { "dash", "wind" }, { "glide", "wind" }, { "fly", "wind" }, { "flight", "wind" }, { "speed", "wind" }, { "movement", "steps" }, { "jump", "arrowup" }, { "rebound", "arrowup" },
	{ "player", "users" }, { "who's", "users" }, { "party", "users" }, { "lobby", "users" }, { "npc", "users" }, { "character", "user" }, { "account", "user" }, { "server", "server" }, { "session", "activity" }, { "this run", "activity" }, { "status", "activity" }, { "diagnos", "activity" }, { "live", "activity" }, { "stat", "chart" }, { "rate", "chart" }, { "performance", "gauge" }, { "graphic", "monitor" }, { "display", "monitor" }, { "hud", "monitor" }, { "screen", "monitor" },
	{ "theme", "palette" }, { "appearance", "palette" }, { "style", "palette" }, { "light", "palette" }, { "wardrobe", "shirt" }, { "cosmetic", "shirt" }, { "world", "globe" }, { "item", "backpack" }, { "inventory", "backpack" }, { "equipment", "backpack" }, { "loot", "package" }, { "suppl", "package" }, { "refill", "package" }, { "weapon", "sword" }, { "sword", "sword" }, { "timing", "timer" }, { "time", "timer" }, { "break", "timer" }, { "cooldown", "timer" },
	{ "farm", "swords" }, { "mob", "swords" }, { "combat", "swords" }, { "fight", "swords" }, { "kill", "swords" }, { "attack", "swords" }, { "punch", "fist" }, { "training", "dumbbell" }, { "quick", "zap" }, { "goal", "flag" }, { "stop", "flag" }, { "utility", "wrench" }, { "tool", "wrench" }, { "debug", "bug" }, { "about", "info" },
}
local function pageIcon(name, given)
	return UI.gameIcons[name] or PAGE_ICONS[name:lower()] or given or "star"
end
local function sectionIcon(title, page)
	local t = title:lower()
	for _, rule in ipairs(SECTION_ICONS) do
		if t:find(rule[3] or rule[1], rule[3] == nil and 1 or nil, rule[3] == nil) then
			return rule[2]
		end
	end
	return page and page.icon or "sliders"
end

function UI.icon(parent, kind, color, pos)
	local holder = new("Frame", { Size = UDim2.fromOffset(14, 14), Position = pos or UDim2.new(), BackgroundTransparency = 1, Parent = parent })
	new("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "rbxassetid://" .. (ICONS[kind] or ICONS.star), ImageColor3 = color, Parent = holder })
	return holder
end

function UI.paintIcon(holder, color)
	for _, d in ipairs(holder:GetDescendants()) do
		if d:IsA("ImageLabel") then
			d.ImageColor3 = color
		end
	end
end

-- logo: shared with the other Solo scripts via Solo/logo.png
do
	local B64 = table.concat({
		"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",
	})
	pcall(function()
		local path = CFG.logoPath
		if makefolder and not (isfolder and isfolder("Solo")) then
			makefolder("Solo")
		end
		if writefile and not (isfile and isfile(path)) then
			local decoders = {}
			if crypt then
				decoders[#decoders + 1] = crypt.base64decode
				decoders[#decoders + 1] = crypt.base64_decode
			end
			if base64 and base64.decode then
				decoders[#decoders + 1] = base64.decode
			end
			for _, fn in ipairs(decoders) do
				local ok, png = pcall(fn, B64)
				if ok and type(png) == "string" and #png > 64 then
					writefile(path, png)
					break
				end
			end
		end
		if getcustomasset and isfile and isfile(path) then
			UI.logo = getcustomasset(path)
		end
	end)
end

local protectgui = protectgui or protect_gui or (syn and syn.protect_gui) or (function() end)
local parentGui
pcall(function()
	if typeof(gethui) == "function" then
		parentGui = gethui()
	end
end)
if not parentGui then
	pcall(function() parentGui = game:GetService("CoreGui") end)
end
parentGui = parentGui or LP:WaitForChild("PlayerGui")

local screen = new("ScreenGui", { Name = CFG.guiName, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true, DisplayOrder = 999999 })
pcall(protectgui, screen)
pcall(function() screen.Parent = parentGui end)
if not screen.Parent then
	screen.Parent = LP:WaitForChild("PlayerGui")
end

---------------------------------------------------------------------------
-- one drag at a time, shared by the window, sliders and colour pickers
---------------------------------------------------------------------------
local dragInput, dragMove, dragDone

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function endDrag()
	local done = dragDone
	dragInput, dragMove, dragDone = nil, nil, nil
	if done then
		done()
	end
end

local function startDrag(input, move, done)
	endDrag()
	dragInput, dragMove, dragDone = input, move, done
end

track(UIS.InputChanged:Connect(function(input)
	if not dragInput then
		return
	end
	if input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
		dragMove(input.Position)
	end
end))
track(UIS.InputEnded:Connect(function(input)
	if dragInput and (input == dragInput or input.UserInputType == dragInput.UserInputType) then
		endDrag()
	end
end))
track(UIS.WindowFocusReleased:Connect(endDrag))

function UI.draggable(handle, target)
	handle.InputBegan:Connect(function(input)
		if isPress(input) then
			local from, at = input.Position, target.Position
			startDrag(input, function(pos)
				local d = pos - from
				target.Position = UDim2.new(at.X.Scale, at.X.Offset + d.X, at.Y.Scale, at.Y.Offset + d.Y)
			end)
		end
	end)
end

---------------------------------------------------------------------------
-- window
---------------------------------------------------------------------------
local vp = workspace.CurrentCamera.ViewportSize
local W = math.floor(math.clamp(vp.X - 24, 360, 800))
local H = math.floor(math.clamp(vp.Y - 90, 280, 540))
local TOP, HEAD = 46, 48
local RAIL = math.floor(math.clamp(W * 0.22, 120, 176))

local dimmer = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.bg, BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false, Parent = screen })

local stage = new("Frame", { Name = "Stage", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = screen })
local stageScale = new("UIScale", { Parent = stage })
local main = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(W, H), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = T.bg, ClipsDescendants = true, Active = true, Parent = stage }, {
	UI.corner(10),
	UI.stroke(T.line),
})
local scaler = new("UIScale", { Parent = main })

local function hline(parent, pos, size)
	return new("Frame", { Size = size, Position = pos, BackgroundColor3 = T.line, BorderSizePixel = 0, Parent = parent })
end

local brand = new("Frame", { Size = UDim2.new(1, -RAIL, 0, TOP), Position = UDim2.fromOffset(RAIL, 0), BackgroundTransparency = 1, Parent = main })
hline(brand, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1))
local avatar = new("ImageLabel", { Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = T.lift, Image = "rbxthumb://type=AvatarHeadShot&id=" .. LP.UserId .. "&w=48&h=48", Parent = brand }, { UI.corner(14) })
local shortName = #LP.Name <= 3 and LP.Name or (LP.Name:sub(1, 3) .. string.rep("*", math.min(#LP.Name - 3, 6)))
local userName = UI.text({ Size = UDim2.new(1, -56, 0, 16), Position = UDim2.fromOffset(48, 10), Text = shortName, Font = F.mid, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = brand })
local planText = UI.text({ Size = UDim2.new(1, -56, 0, 14), Position = UDim2.fromOffset(48, 27), Text = "", Font = F.mid, TextSize = 12, TextColor3 = T.dim, Parent = brand })

local SEARCH_W = math.clamp(W - 400, 96, 210)
local searchBox = new("TextBox", {
	Size = UDim2.fromOffset(SEARCH_W, 28),
	Position = UDim2.new(1, -80 - SEARCH_W, 0, 9),
	BackgroundColor3 = T.card,
	PlaceholderText = "Search",
	PlaceholderColor3 = T.mute,
	Text = "",
	ClearTextOnFocus = false,
	Font = F.body,
	TextSize = 14,
	TextColor3 = T.text,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClipsDescendants = true,
	Parent = brand,
}, { UI.corner(6), UI.stroke(T.line), UI.pad(30, 8, 0, 0) })
UI.icon(searchBox, "search", T.mute, UDim2.new(0, -21, 0.5, -7))

local function headerButton(x, kind)
	local b = new("TextButton", { Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, x, 0, 9), BackgroundColor3 = T.accent, BackgroundTransparency = 1, AutoButtonColor = false, Text = "", Parent = brand }, { UI.corner(6) })
	local ico = UI.icon(b, kind, T.dim, UDim2.new(0.5, -7, 0.5, -7))
	b.MouseEnter:Connect(function()
		UI.tween(b, 0.12, { BackgroundTransparency = 0 })
		UI.paintIcon(ico, T.ink)
	end)
	b.MouseLeave:Connect(function()
		UI.tween(b, 0.12, { BackgroundTransparency = 1 })
		UI.paintIcon(ico, T.dim)
	end)
	return b
end
local minBtn = headerButton(-70, "minus")
local closeBtn = headerButton(-38, "x")

local rail = new("Frame", { Size = UDim2.new(0, RAIL, 1, 0), BackgroundTransparency = 1, Parent = main })
hline(rail, UDim2.new(1, -1, 0, 0), UDim2.new(0, 1, 1, 0))
local nav = new("ScrollingFrame", {
	Size = UDim2.new(1, -1, 1, -TOP - 53),
	Position = UDim2.fromOffset(0, TOP),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 0,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = rail,
}, { vlist(2), UI.pad(8, 8, 4, 10) })

local userCard = new("Frame", { Size = UDim2.new(1, -1, 0, 52), Position = UDim2.new(0, 0, 1, -52), BackgroundTransparency = 1, Parent = rail })
avatar.Parent, userName.Parent, planText.Parent = userCard, userCard, userCard
local strip = new("Frame", { Size = UDim2.new(1, -1, 0, TOP), BackgroundTransparency = 1, ClipsDescendants = true, Parent = rail })
hline(userCard, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 1))
local logoBtn = new("ImageButton", { Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(12, 9), BackgroundColor3 = T.lift, AutoButtonColor = false, Image = "rbxthumb://type=GameIcon&id=" .. game.GameId .. "&w=150&h=150", ZIndex = 3, Parent = strip }, { UI.corner(7) })
local brandTitle = UI.text({ Size = UDim2.new(1, -56, 0, 16), Position = UDim2.fromOffset(48, 7), Text = "", Font = F.title, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = strip })
local versionTag = UI.text({ Size = UDim2.fromOffset(60, 16), Text = "", Font = F.body, TextSize = 12, TextColor3 = T.mute, Parent = strip })
-- the invite, until a hub writes its own status here
local stripText = UI.text({ Size = UDim2.new(1, -56, 0, 14), Position = UDim2.fromOffset(48, 24), Text = "", Font = F.body, TextSize = 12, TextColor3 = T.dim, TextTruncate = Enum.TextTruncate.AtEnd, Parent = strip })
local dot = new("Frame", { Size = UDim2.fromOffset(6, 6), Position = UDim2.fromOffset(48, 28), BackgroundColor3 = T.mute, Visible = false, Parent = strip }, { UI.corner(3) })

local function layoutBrand()
	brandTitle.Text, versionTag.Text = CFG.title, CFG.version
	versionTag.Position = UDim2.fromOffset(48 + textWidth(CFG.title, 14, F.title) + 6, 8)
	stripText.Text = (CFG.subtitle or "") ~= "" and CFG.subtitle or CFG.discord
end
layoutBrand()

-- "Freemium" shows grey, anything else shows white
function UI.setPlan(name)
	own()
	CFG.plan = tostring(name)
	planText.Text = CFG.plan
	planText.TextColor3 = CFG.plan == "Freemium" and T.dim or T.text
	if UI.planLabel then
		UI.planLabel.Text = CFG.plan
	end
end
UI.setPlan(CFG.plan)

local header = new("Frame", { Size = UDim2.new(1, -RAIL, 0, HEAD), Position = UDim2.fromOffset(RAIL, TOP), BackgroundTransparency = 1, Parent = main })
local pageTitle = UI.text({ Size = UDim2.new(1, -112 - SEARCH_W, 1, 0), Position = UDim2.fromOffset(16, 0), Text = "", RichText = true, Font = F.title, TextSize = 16, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = brand })
local pageSub = UI.text({ Size = UDim2.fromOffset(240, HEAD), Text = "", Font = F.body, TextSize = 13, TextColor3 = T.mute, TextTruncate = Enum.TextTruncate.AtEnd, Visible = false, Parent = header })
local pagesHolder = new("Frame", { Size = UDim2.new(1, -RAIL, 1, -TOP - HEAD), Position = UDim2.fromOffset(RAIL, TOP + HEAD), BackgroundTransparency = 1, ClipsDescendants = true, Parent = main })

UI.draggable(brand, main)
UI.draggable(header, main)
UI.draggable(strip, main)

local onResize
local headH = 6 -- the row under the top bar only opens up for pages with tabs
local compact, wideRail = false, nil
function UI.resize(w, h, railWide, searchWide)
	own()
	local railW = railWide or math.floor(math.clamp(w * 0.22, 120, 176))
	local search = searchWide or math.clamp(w - 400, 96, 210)
	wideRail = railW
	if compact then
		railW = 52
	end
	main.Size = UDim2.fromOffset(w, h)
	rail.Size = UDim2.new(0, railW, 1, 0)
	brand.Size, brand.Position = UDim2.new(1, -railW, 0, TOP), UDim2.fromOffset(railW, 0)
	pageTitle.Size = UDim2.new(1, -112 - search, 1, 0)
	header.Size = UDim2.new(1, -railW, 0, headH)
	header.Position = UDim2.fromOffset(railW, TOP)
	pagesHolder.Size = UDim2.new(1, -railW, 1, -TOP - headH)
	pagesHolder.Position = UDim2.fromOffset(railW, TOP + headH)
	searchBox.Size = UDim2.fromOffset(search, 28)
	searchBox.Position = UDim2.new(1, -80 - search, 0, 9)
	if onResize then
		onResize()
	end
end
UI.resize(W, H)

-- icon-only sidebar: click the game icon to switch
local compactParts = {}
function UI.setCompact(on)
	own()
	local searchNow, full = searchBox.Size.X.Offset, wideRail
	compact = on and true or false
	if UI.hideTip then
		UI.hideTip()
	end
	UI.resize(main.Size.X.Offset, main.Size.Y.Offset, full, searchNow)
	for _, d in ipairs({ brandTitle, versionTag, stripText, userName, planText }) do
		d.Visible = not compact
	end
	for _, fn in ipairs(compactParts) do
		fn(compact)
	end
end
do
	local from
	logoBtn.InputBegan:Connect(function(i)
		if isPress(i) then
			from = i.Position
		end
	end)
	logoBtn.InputEnded:Connect(function(i)
		if from and isPress(i) and (i.Position - from).Magnitude < 6 then
			UI.setCompact(not compact)
		end
		from = nil
	end)
	UI.draggable(logoBtn, main)
end

local grip = new("TextButton", { Size = UDim2.fromOffset(18, 18), Position = UDim2.new(1, -18, 1, -18), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", ZIndex = 20, Parent = main })
for i = 1, 2 do
	new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(i * 5, 1), Position = UDim2.fromOffset(14 - i * 2, 14 - i * 2), Rotation = -45, BackgroundColor3 = T.mute, BorderSizePixel = 0, ZIndex = 20, Parent = grip })
end
grip.InputBegan:Connect(function(input)
	if isPress(input) then
		local from, size, at = input.Position, main.Size, main.Position
		startDrag(input, function(pos)
			local d = (pos - from) / scaler.Scale
			local w = math.floor(math.clamp(size.X.Offset + d.X, 480, 1200))
			local h = math.floor(math.clamp(size.Y.Offset + d.Y, 300, 850))
			UI.resize(w, h, wideRail)
			-- the window is anchored at its centre, so shift it to keep the top left corner still
			main.Position = UDim2.new(at.X.Scale, at.X.Offset + (w - size.X.Offset) * scaler.Scale / 2, at.Y.Scale, at.Y.Offset + (h - size.Y.Offset) * scaler.Scale / 2)
		end)
	end
end)

-- minimized: a pill at the top of the screen with the logo, name, ping and plan. Tap it to reopen.
local bubble = new("ImageButton", { Name = "Pill", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(200, 36), BackgroundColor3 = rgb(12, 12, 13), BackgroundTransparency = 0.08, Image = "", AutoButtonColor = false, Visible = false, Parent = screen }, { UI.corner(18), UI.stroke(T.fill) })
if UI.logo then
	new("ImageLabel", { Size = UDim2.fromOffset(22, 22), Position = UDim2.fromOffset(10, 7), BackgroundTransparency = 1, Image = UI.logo, Parent = bubble })
else
	UI.icon(bubble, "star", T.accent, UDim2.fromOffset(14, 11))
end
local pillText, pillDots = {}, {}
for i = 1, 3 do
	pillText[i] = UI.text({ Size = UDim2.fromOffset(0, 36), Text = "", Font = i == 1 and F.title or F.mid, TextSize = 14, TextColor3 = i == 2 and T.dim or T.text, Parent = bubble })
	if i > 1 then
		pillDots[i] = new("Frame", { Size = UDim2.fromOffset(4, 4), BackgroundColor3 = T.accent, Parent = bubble }, { UI.corner(2) })
	end
end
UI.themedBy(function()
	pillDots[2].BackgroundColor3, pillDots[3].BackgroundColor3 = T.accent, T.accent
end)
local function pillPing()
	local ok, ms = pcall(function()
		return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	if not ok then
		ok, ms = pcall(function() return game:GetService("Players").LocalPlayer:GetNetworkPing() * 2000 end)
	end
	return ok and math.floor(ms + 0.5) .. " ms" or "-- ms"
end
local function pillFill()
	own()
	local x = 40
	for i, s in ipairs({ CFG.title, pillPing(), CFG.plan }) do
		if i > 1 then
			pillDots[i].Position = UDim2.new(0, x + 8, 0.5, -2)
			x = x + 20
		end
		local w = textWidth(s, 14, i == 1 and F.title or F.mid) + 2
		pillText[i].Text = s
		pillText[i].Position = UDim2.fromOffset(x, 0)
		pillText[i].Size = UDim2.fromOffset(w, 36)
		x = x + w
	end
	bubble.Size = UDim2.fromOffset(x + 14, 36)
end
-- top centre, level with Roblox's own buttons; on a narrow upright phone it sits just under them
local function pillPlace()
	own()
	local cam = workspace.CurrentCamera
	local wide = cam and cam.ViewportSize.X or 1000
	local inset = game:GetService("GuiService"):GetGuiInset().Y
	bubble.Position = UDim2.new(0.5, 0, 0, wide < 600 and inset + 4 or math.max(math.floor((inset - 36) / 2), 6))
end
bubble:GetPropertyChangedSignal("Visible"):Connect(function()
	if bubble.Visible then
		pillPlace()
		pillFill()
	end
end)
track(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(pillPlace))
task.spawn(function()
	while alive do
		if bubble.Visible then
			pcall(pillFill)
		end
		task.wait(1)
	end
end)
UI.draggable(bubble, bubble)

local isOpen, introDone, motion = true, false, 0
local stageTweens = {}
local function stageTo(scale, pos, t, style, dir)
	for _, tw in ipairs(stageTweens) do
		tw:Cancel()
	end
	local info = TweenInfo.new(t, style, dir)
	stageTweens = { TweenService:Create(stageScale, info, { Scale = scale }), TweenService:Create(stage, info, { Position = pos }) }
	for _, tw in ipairs(stageTweens) do
		tw:Play()
	end
end
-- where the window shrinks to: just under the pill
local function pillSpot()
	return UDim2.new(0.5, 0, 0, math.max(screen.AbsoluteSize.Y * 0.12, 100))
end
local function openWindow()
	motion = motion + 1
	if not main.Visible then
		stageScale.Scale, stage.Position = 0.05, pillSpot()
	end
	main.Visible = true
	stageTo(1, UDim2.fromScale(0.5, 0.5), 0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end
local function closeWindow()
	motion = motion + 1
	local mine = motion
	stageTo(0.05, pillSpot(), 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.2, function()
		if motion == mine and alive then
			own()
			main.Visible = false
			stageScale.Scale, stage.Position = 1, UDim2.fromScale(0.5, 0.5)
			bubble.Visible = true
		end
	end)
end
local pillScale = new("UIScale", { Parent = bubble })
bubble:GetPropertyChangedSignal("Visible"):Connect(function()
	if bubble.Visible then
		pillScale.Scale = 0.4
		TweenService:Create(pillScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end)
function UI.setVisible(v)
	own()
	v = v and true or false
	local was = isOpen
	isOpen = v
	dimmer.Visible = v and Cfg._Dim == true
	UI.hideTip()
	if not introDone then
		-- still loading: a script that starts hidden must not flash its window
		main.Visible, bubble.Visible = v, not v
		return
	end
	if v == was and main.Visible == v then
		bubble.Visible = not v
		return
	end
	if v then
		bubble.Visible = false
		openWindow()
	else
		closeWindow()
	end
end
minBtn.MouseButton1Click:Connect(function()
	UI.setVisible(false)
end)
closeBtn.MouseButton1Click:Connect(function()
	UI.setVisible(false)
end)
do
	local down
	bubble.InputBegan:Connect(function(i)
		if isPress(i) then
			down = i.Position
		end
	end)
	bubble.InputEnded:Connect(function(i)
		if down and isPress(i) and (i.Position - down).Magnitude < 6 then
			UI.setVisible(true)
		end
		down = nil
	end)
end

function UI.setScale(n)
	scaler.Scale = math.clamp(tonumber(n) or 1, 0.5, 2)
end

---------------------------------------------------------------------------
-- hover tips and toasts
---------------------------------------------------------------------------
local tip = UI.text({ AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.new(), Text = "", Font = F.body, TextSize = 13, TextColor3 = T.ink, TextWrapped = true, Visible = false, ZIndex = 100, Parent = screen })
tip.BackgroundTransparency = 0
tip.BackgroundColor3 = T.accent
UI.corner(5).Parent = tip
UI.pad(8, 8, 5, 5).Parent = tip
new("UISizeConstraint", { MaxSize = Vector2.new(260, 400), Parent = tip })

local tipOwner
function UI.showTip(text)
	own()
	local m = UIS:GetMouseLocation()
	tip.Text, tip.Position, tip.Visible = text, UDim2.fromOffset(m.X + 18, m.Y - 10), true
end
function UI.hideTip()
	tip.Visible = false
end
function UI.tip(target, text)
	target.MouseEnter:Connect(function()
		tipOwner = target
		task.delay(0.4, function()
			if tipOwner == target and alive and main.Visible then
				own()
				local m = UIS:GetMouseLocation()
				tip.Text = text
				tip.Position = UDim2.fromOffset(m.X + 14, m.Y + 14)
				tip.Visible = true
			end
		end)
	end)
	target.MouseLeave:Connect(function()
		if tipOwner == target then
			tipOwner = nil
			tip.Visible = false
		end
	end)
end

local toasts = new("Frame", { Size = UDim2.new(0, 280, 1, -28), Position = UDim2.new(1, -294, 0, 14), BackgroundTransparency = 1, Parent = screen }, {
	new("UIListLayout", { Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder }),
})
function UI.notify(title, text, seconds)
	own()
	local t = new("CanvasGroup", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = T.bg, GroupTransparency = 1, Parent = toasts }, {
		UI.corner(8),
		UI.stroke(T.fill),
		vlist(2),
		UI.pad(14, 14, 10, 11),
		UI.text({ Size = UDim2.new(1, 0, 0, 17), Text = tostring(title), Font = F.title, TextSize = 15, TextColor3 = T.text, LayoutOrder = 1 }),
		UI.text({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = tostring(text or ""), Font = F.body, TextSize = 14, TextWrapped = true, TextColor3 = T.dim, LayoutOrder = 2 }),
	})
	UI.tween(t, 0.18, { GroupTransparency = 0 })
	task.delay(seconds or 3.8, function()
		if alive and t.Parent then
			own()
			UI.tween(t, 0.2, { GroupTransparency = 1 })
			task.wait(0.2)
			t:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- pages
---------------------------------------------------------------------------
local Pages, navItems, current = {}, {}, nil
local index = {}
local navOrder = 0
local P = {}
P.__index = P

local allViews = {}
local groupNow
function UI.group(label)
	navOrder = navOrder + 1
	local head = new("TextButton", { Size = UDim2.new(1, 0, 0, MOBILE and 32 or (UI.navRow or 28)), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = navOrder, Parent = nav })
	UI.text({ Size = UDim2.new(1, -28, 0, 16), Position = UDim2.new(0, 8, 1, -19), Text = label, Font = F.mid, TextSize = UI.groupSize or 13, TextColor3 = UI.groupColor or T.mute, Parent = head })
	local chev = UI.icon(head, "chevron", T.mute, UDim2.new(1, -20, 1, -17))
	chev.Size = UDim2.fromOffset(12, 12)
	local label1 = head:FindFirstChildOfClass("TextLabel")
	local rule = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -12, 0, 1), BackgroundColor3 = T.line, BorderSizePixel = 0, Visible = compact, Parent = head })
	label1.Visible, chev.Visible = not compact, not compact
	compactParts[#compactParts + 1] = function(on)
		rule.Visible, label1.Visible, chev.Visible = on, not on, not on
	end
	local g = { items = {}, open = true, head = head }
	function g.set(open)
		g.open = open
		for _, b in ipairs(g.items) do
			b.Visible = open
		end
		UI.tween(chev, 0.15, { Rotation = open and 0 or -90 })
	end
	head.MouseButton1Click:Connect(function()
		g.set(not g.open)
	end)
	groupNow = g
	-- "MAIN  (kanji)" shows as "Main" in the breadcrumb
	local plain = (label:match("^[%w &]+") or ""):gsub("%s+$", "")
	g.crumb = plain:gsub("%w+", function(w) return w:sub(1, 1) .. w:sub(2):lower() end)
	UI.groups = UI.groups or {}
	UI.groups[label] = g
	return g
end

local function newView(name, page)
	local scroll = new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = MOBILE and 5 or 3,
		ScrollBarImageColor3 = T.fill,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
		Parent = pagesHolder,
	})
	-- a plain frame carries the margins: UIPadding on a ScrollingFrame does not shrink scaled children
	local inner = new("Frame", { Position = UDim2.fromOffset(16, 2), Size = UDim2.new(1, -32, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = scroll }, { UI.pad(0, 0, 0, 16), vlist(10) })
	local v = setmetatable({ name = name, scroll = scroll, cards = {}, n = 0, cols = {}, weight = {} }, P)
	v.page, v.inner = page or v, inner
	-- a script parents its banner to page.scroll: anything below LayoutOrder 50 goes above the cards
	local function holder(order)
		return new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order, Visible = false, Parent = inner }, { vlist(10) })
	end
	if not page then
		v.top, v.foot = holder(1), holder(3)
		scroll.ChildAdded:Connect(function(o)
			if o ~= inner and o:IsA("GuiObject") then
				task.defer(function()
					own()
					if o.Parent == scroll then
						local h = o.LayoutOrder < 50 and v.top or v.foot
						o.Parent = h
						local function show()
							local any = false
							for _, c in ipairs(h:GetChildren()) do
								any = any or (c:IsA("GuiObject") and c.Visible)
							end
							h.Visible = any
						end
						show()
						o:GetPropertyChangedSignal("Visible"):Connect(show)
					end
				end)
			end
		end)
	end
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = inner })
	local flow = vlist(10)
	flow.Parent = row
	local count = 2
	for i = 1, count do
		v.cols[i] = new("Frame", {
			Size = UDim2.new(0.5, -5, 0, 0),
			LayoutOrder = i,
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = row,
		}, { vlist(10) })
		v.weight[i] = 0
	end
	function v.fit()
		local narrow = main.Size.X.Offset - rail.Size.X.Offset < 460
		flow.FillDirection = narrow and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
		for _, col in ipairs(v.cols) do
			col.Size = narrow and UDim2.new(1, 0, 0, 0) or UDim2.new(0.5, -5, 0, 0)
		end
	end
	v.fit()
	allViews[#allViews + 1] = v
	return v
end

local function paintNav()
	for p, item in pairs(navItems) do
		local on = p == current
		UI.tween(item.btn, 0.12, { BackgroundTransparency = on and 0 or 1 })
		item.btn.BackgroundColor3 = T.lift
		if on and not item.bar.Visible then
			item.bar.Size, item.bar.Position = UDim2.fromOffset(3, 0), UDim2.fromScale(0, 0.5)
			TweenService:Create(item.bar, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(3, 16), Position = UDim2.new(0, 0, 0.5, -8) }):Play()
		end
		item.bar.Visible, item.bar.BackgroundColor3 = on, T.accent
		item.lbl.TextColor3 = on and T.text or T.dim
		UI.paintIcon(item.ico, on and T.accent or T.dim)
	end
end
UI.themedBy(paintNav)

function UI.page(name, subtitle, icon)
	navOrder = navOrder + 1
	local btn = new("TextButton", { Size = UDim2.new(1, 0, 0, MOBILE and 36 or (UI.navRow or 30)), BackgroundColor3 = T.lift, BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = navOrder, Parent = nav }, { UI.corner(6) })
	if groupNow then
		groupNow.items[#groupNow.items + 1] = btn
	end
	icon = pageIcon(name, icon)
	local ico = UI.icon(btn, icon, T.dim, UDim2.new(0, 10, 0.5, -8))
	ico.Size = UDim2.fromOffset(16, 16)
	local bar = new("Frame", { Size = UDim2.fromOffset(3, 16), Position = UDim2.new(0, 0, 0.5, -8), BackgroundColor3 = T.accent, Visible = false, Parent = btn }, { UI.corner(2) })
	local lbl = UI.text({ Size = UDim2.new(1, -36, 1, 0), Position = UDim2.fromOffset(35, 0), Visible = not compact, Text = name, Font = F.nav or F.mid, TextSize = UI.navSize or 14, TextColor3 = T.dim, TextTruncate = Enum.TextTruncate.AtEnd, Parent = btn })
	local page = newView(name)
	page.subtitle, page.btn, page.icon, page.group = subtitle, btn, icon, groupNow
	compactParts[#compactParts + 1] = function(on)
		lbl.Visible = not on
	end
	btn.MouseEnter:Connect(function()
		if compact and UI.showTip then
			UI.showTip(lbl.Text)
		end
	end)
	btn.MouseLeave:Connect(function()
		if UI.hideTip then
			UI.hideTip()
		end
	end)
	page.views = { page }
	Pages[#Pages + 1] = page
	navItems[page] = { btn = btn, lbl = lbl, ico = ico, bar = bar }
	btn.MouseEnter:Connect(function()
		if current ~= page then
			btn.BackgroundColor3 = T.lift
			UI.tween(btn, 0.12, { BackgroundTransparency = 0 })
		end
	end)
	btn.MouseLeave:Connect(function()
		if current ~= page then
			UI.tween(btn, 0.12, { BackgroundTransparency = 1 })
		end
	end)
	btn.MouseButton1Click:Connect(function()
		UI.select(page)
	end)
	return page
end

-- a tab along the top of the page
function P:Sub(name)
	local page = self.page
	local v = newView(name, page)
	page.views[#page.views + 1] = v
	return v
end

local shownView, decorate
local function showView(page, view)
	page.active = view
	if decorate then
		decorate(page, view)
	end
	-- the page's banner stays in sight on every tab
	if page.top and not (view.top and view ~= page) then
		page.top.Parent = view.inner
	end
	if shownView ~= view then
		if shownView then
			shownView.scroll.Visible = false
		end
		shownView = view
		view.scroll.Position = UDim2.fromOffset(0, 26)
		view.scroll.Visible = true
		TweenService:Create(view.scroll, TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.new() }):Play()
	end
	if page.tabBar then
		local t = view.tabLabel or (view == page and "General" or view.name)
		pageTitle.Text = '<font color="#8e8e94">' .. (page.hubName or page.name):gsub("&", "&amp;") .. '  ›  </font>' .. t:gsub("&", "&amp;")
	end
	for v, b in pairs(page.tabs or {}) do
		b.BackgroundTransparency = v == view and 0 or 1
		b.BackgroundColor3 = T.accent
		b.TextColor3 = v == view and T.ink or T.dim
	end
end
UI.themedBy(function()
	if current and current.active then
		showView(current, current.active)
	end
end)

-- a long tab row scrolls sideways instead of running over the page title
local function fitTabs(page)
	if page.tabBar then
		local room = main.Size.X.Offset - rail.Size.X.Offset - 32
		page.tabBar.Size = UDim2.fromOffset(math.min(page.tabWide, math.max(room, 120)), 30)
	end
end
onResize = function()
	for _, v in ipairs(allViews) do
		v.fit()
	end
	for _, p in ipairs(Pages) do
		fitTabs(p)
	end
end

local function buildTabs(page)
	local views = {}
	for i, v in ipairs(page.views) do
		if i > 1 or (v.count or #v.cards) > 0 then
			views[#views + 1] = v
		end
	end
	if #page.views < 2 then
		return views
	end
	local bar = new("ScrollingFrame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0), Size = UDim2.fromOffset(0, 30), BackgroundColor3 = T.card, BorderSizePixel = 0, ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.X, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, Parent = header }, {
		UI.corner(7),
		UI.stroke(T.line),
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
		UI.pad(3, 3, 3, 3),
	})
	page.tabBar, page.tabs, page.tabWide = bar, {}, 4
	for i, v in ipairs(views) do
		local label = v.tabLabel or (v == page and "General" or v.name)
		local b = new("TextButton", { Size = UDim2.fromOffset(textWidth(label, 14, F.mid) + 22, 24), BackgroundColor3 = T.accent, BackgroundTransparency = 1, AutoButtonColor = false, Text = label, Font = F.mid, TextSize = 14, TextColor3 = T.dim, LayoutOrder = i, Parent = bar }, { UI.corner(5) })
		b.MouseButton1Click:Connect(function()
			showView(page, v)
		end)
		page.tabs[v] = b
		page.tabWide = page.tabWide + textWidth(label, 14, F.mid) + 24
	end
	fitTabs(page)
	return views
end

function UI.select(page, view)
	own()
	if page.page ~= page then
		view = view or page
	end
	page = page.page
	if current and current.tabBar then
		current.tabBar.Visible = false
	end
	current = page
	if page.builtFor ~= #page.views then
		if page.tabBar then
			page.tabBar:Destroy()
			page.tabBar, page.tabs = nil, nil
		end
		page.shown = buildTabs(page)
		page.builtFor = #page.views
	end
	if page.tabBar then
		page.tabBar.Visible = true
	end
	paintNav()
	local where = page.group and page.group.crumb or ""
	local safe = (page.hubName or page.name):gsub("&", "&amp;")
	pageTitle.Text = (where ~= "" and '<font color="#8e8e94">' .. where:gsub("&", "&amp;") .. '  \u{203A}  </font>' or "") .. safe
	headH = page.tabBar and 44 or 6
	local railW = rail.Size.X.Offset
	header.Size = UDim2.new(1, -railW, 0, headH)
	pagesHolder.Size, pagesHolder.Position = UDim2.new(1, -railW, 1, -TOP - headH), UDim2.fromOffset(railW, TOP + headH)
	pageSub.Text = not page.tabBar and page.subtitle or ""
	pageSub.Position = UDim2.fromOffset(16 + textWidth(page.hubName or page.name, 21, F.title) + 10, 3)
	showView(page, view or page.active or page.shown[1] or page)
end

-- a small title banner inside the first card, for pages that bring no banner of their own
local function pageCard(p, host)
	if p.carded or not p.top or p.name == "Home" then
		return
	end
	p.carded = true
	if p.top.Visible then
		return
	end
	local card
	for _, c in ipairs(p.cards) do
		if not card and c.inst.Parent and c.view == host then
			card = c
		end
	end
	if not card then
		return
	end
	local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 74), BackgroundTransparency = 1, LayoutOrder = 0, Parent = card.body })
	local b = new("Frame", { Size = UDim2.new(1, -26, 0, 66), Position = UDim2.fromOffset(13, 1), BackgroundColor3 = rgb(255, 255, 255), ClipsDescendants = true, Parent = holder }, { UI.corner(7) })
	local fade = new("UIGradient", { Parent = b })
	local glow = UI.icon(b, p.icon, rgb(255, 255, 255), UDim2.new(1, -92, 0.5, -46))
	glow.Size = UDim2.fromOffset(92, 92)
	glow:FindFirstChildOfClass("ImageLabel").ImageTransparency = 0.86
	UI.icon(b, p.icon, rgb(255, 255, 255), UDim2.new(1, -58, 0.5, -18)).Size = UDim2.fromOffset(36, 36)
	UI.text({ Size = UDim2.new(1, -86, 0, 24), Position = UDim2.fromOffset(14, (p.subtitle or "") ~= "" and 13 or 21), Text = p.name:upper(), Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = rgb(255, 255, 255), TextTruncate = Enum.TextTruncate.AtEnd, Parent = b })
	UI.text({ Size = UDim2.new(1, -86, 0, 14), Position = UDim2.fromOffset(14, 37), Text = p.subtitle or "", Font = F.body, TextSize = 12, TextColor3 = rgb(225, 225, 230), TextTruncate = Enum.TextTruncate.AtEnd, Parent = b })
	local function tint()
		local c = UI.bannerTheme.accent
		fade.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c:Lerp(rgb(14, 14, 16), 0.82)), ColorSequenceKeypoint.new(1, c:Lerp(rgb(14, 14, 16), 0.35)) })
	end
	tint()
	UI.themedBy(tint)
end
decorate = function(page, view)
	pcall(pageCard, page, page.shown and page.shown[1] or page)
	if view ~= page then
		pcall(pageCard, view, view)
	end
end

---------------------------------------------------------------------------
-- search: every control on every page, click a result to jump to it
---------------------------------------------------------------------------
local results = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -80, 0, 42), Size = UDim2.fromOffset(250, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = T.bg, Visible = false, ZIndex = 50, Active = true, Parent = main }, {
	UI.corner(8),
	UI.stroke(T.fill),
	vlist(1),
	UI.pad(5, 5, 5, 5),
})

local function jumpTo(e)
	results.Visible = false
	searchBox.Text = ""
	e.card.setOpen(true)
	UI.select(e.view.page, e.view)
	task.wait()
	own()
	local s = e.view.scroll
	s.CanvasPosition = Vector2.new(0, math.max(0, s.CanvasPosition.Y + (e.inst.AbsolutePosition.Y - s.AbsolutePosition.Y) / scaler.Scale - 90))
	e.inst.BackgroundColor3 = T.fill
	e.inst.BackgroundTransparency = 0
	UI.tween(e.inst, 0.9, { BackgroundTransparency = 1 })
end

function UI.filter()
	for _, c in ipairs(results:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local q = searchBox.Text:lower()
	if q == "" then
		results.Visible = false
		return
	end
	local n = 0
	for _, e in ipairs(index) do
		if n < 8 and e.inst.Parent and e.q:find(q, 1, true) then
			n = n + 1
			local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = T.lift, BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = n, ZIndex = 51, Parent = results }, { UI.corner(5) })
			UI.text({ Size = UDim2.new(1, -18, 0, 16), Position = UDim2.fromOffset(9, 5), Text = e.label, Font = F.mid, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 52, Parent = b })
			local where = e.view == e.view.page and (e.view.hubName or e.view.name) or ((e.view.page.hubName or e.view.page.name) .. " / " .. (e.view.tabLabel or e.view.name))
			UI.text({ Size = UDim2.new(1, -18, 0, 14), Position = UDim2.fromOffset(9, 21), Text = where, Font = F.body, TextSize = 12, TextColor3 = T.mute, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 52, Parent = b })
			b.MouseEnter:Connect(function() b.BackgroundTransparency = 0 end)
			b.MouseLeave:Connect(function() b.BackgroundTransparency = 1 end)
			b.MouseButton1Click:Connect(function() jumpTo(e) end)
		end
	end
	if n == 0 then
		UI.text({ Size = UDim2.new(1, 0, 0, 30), Text = "Nothing found", Font = F.body, TextSize = 14, TextColor3 = T.mute, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 52, Parent = results })
	end
	results.Visible = true
end
searchBox:GetPropertyChangedSignal("Text"):Connect(UI.filter)

---------------------------------------------------------------------------
-- cards and rows
---------------------------------------------------------------------------
function P:Section(title, side)
	local i = side == "right" and #self.cols or 1
	if not side then
		for k = 2, #self.cols do
			if self.weight[k] < self.weight[i] then
				i = k
			end
		end
	end
	self.n = self.n + 1
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = T.card, LayoutOrder = self.n, Parent = self.cols[i] }, {
		UI.corner(8),
		UI.stroke(T.line),
		vlist(0),
	})
	local head = new("TextButton", { Size = UDim2.new(1, 0, 0, 41), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = 0, Parent = card })
	local rule = hline(head, UDim2.new(0, 0, 1, -2), UDim2.new(1, 0, 0, 1))
	local badge = new("Frame", { Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(12, 8), BackgroundColor3 = T.lift, Parent = head }, { UI.corner(6) })
	UI.icon(badge, sectionIcon(title, self.page), T.text, UDim2.fromOffset(5, 5))
	local heading = UI.text({ Size = UDim2.new(1, -76, 1, 0), Position = UDim2.fromOffset(45, 1), Text = title, Font = F.title, TextSize = 15, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = head })
	local chev = UI.icon(head, "chevron", T.mute, UDim2.new(1, -25, 0.5, -6))
	chev.Size = UDim2.fromOffset(12, 12)
	local body = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, Parent = card }, { vlist(3), UI.pad(0, 0, 5, 9) })
	local c = { inst = card, body = body, rows = {}, n = 0, title = title:lower(), col = i, open = true, h = 48, view = self }
	function c.setOpen(open)
		c.open = open
		body.Visible, rule.Visible = open, open
		UI.tween(chev, 0.15, { Rotation = open and 0 or -90 })
	end
	head.MouseButton1Click:Connect(function()
		c.setOpen(not c.open)
	end)
	if UI.styleSection then
		UI.styleSection(heading, head, chev)
	end
	self.weight[i] = self.weight[i] + 48
	self.cards[#self.cards + 1] = c
	self.card = c
	return c
end

-- a frame in the current card
function P:_slot(height, auto)
	local card = self.card or self:Section(self.name)
	card.n = card.n + 1
	card.view.weight[card.col] = card.view.weight[card.col] + height + 2
	card.h = card.h + height + 2
	return new("Frame", {
		Size = UDim2.new(1, 0, 0, auto and 0 or height),
		AutomaticSize = auto and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = card.n,
		Parent = card.body,
	}), card
end

local function register(view, card, inst, label, desc)
	local e = { inst = inst, label = label, card = card, view = card.view or view, q = (label .. " " .. (desc or "")):lower() }
	index[#index + 1] = e
	card.rows[#card.rows + 1] = e
	if desc and desc ~= "" then
		local h = inst.Size.Y.Offset
		inst.AutomaticSize = Enum.AutomaticSize.Y
		UI.text({ Size = UDim2.new(1, -26, 0, 0), Position = UDim2.fromOffset(13, h - 3), AutomaticSize = Enum.AutomaticSize.Y, Text = desc, Font = F.body, TextSize = 12, TextWrapped = true, TextColor3 = T.mute, TextYAlignment = Enum.TextYAlignment.Top, Parent = inst }, { UI.pad(0, 0, 0, 7) })
		card.view.weight[card.col] = card.view.weight[card.col] + 20
		card.h = card.h + 20
	end
	return e
end

-- label on the left, a control slot of `cw` pixels on the right
function P:_row(label, desc, cw)
	-- a wide control does not fit beside its label in a half-width card, so it goes underneath
	if cw >= 150 then
		return self:_stack(label, desc, MOBILE and 32 or 24)
	end
	local row, card = self:_slot(ROW)
	local lbl = UI.text({ Size = UDim2.new(1, -(cw + 34), 0, ROW), Position = UDim2.fromOffset(13, 0), Text = label, Font = F.mid, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
	local slot = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -13, 0, ROW / 2), Size = UDim2.fromOffset(cw, MOBILE and 32 or 24), BackgroundTransparency = 1, Parent = row })
	local entry = register(self, card, row, label, desc)
	entry.labelInst = lbl
	if UI.styleRow then
		UI.styleRow(row, lbl)
	end
	return row, slot, entry
end

-- label on top, a full-width control under it
function P:_stack(label, desc, height)
	local top = label ~= "" and 22 or 3
	local row, card = self:_slot(top + height + 5)
	if label ~= "" then
		UI.text({ Size = UDim2.new(1, -26, 0, 18), Position = UDim2.fromOffset(13, 2), Text = label, Font = F.mid, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
	end
	local slot = new("Frame", { Position = UDim2.fromOffset(13, top), Size = UDim2.new(1, -26, 0, height), BackgroundTransparency = 1, Parent = row })
	return row, slot, register(self, card, row, label, desc)
end

local function fireAll(callback, value)
	save()
	if callback then
		task.spawn(callback, value)
	end
end

---------------------------------------------------------------------------
-- keybinds: right-click a toggle, press a key. Backspace or Esc clears it.
---------------------------------------------------------------------------
-- UI.touched holds every flag the player has clicked themselves, so a hub can
-- avoid undoing a choice they made by hand.
local SHORT = { LeftShift = "LShift", RightShift = "RShift", LeftControl = "LCtrl", RightControl = "RCtrl", LeftAlt = "LAlt", RightAlt = "RAlt" }

local function startBind(flag, label)
	UI.binding = { flag = flag }
	UI.notify(label, "Press a key to bind it. Backspace clears it.")
	UI.refresh()
end

track(UIS.InputBegan:Connect(function(input, gp)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local key = input.KeyCode.Name
	local binds = Cfg.Keybinds
	if UI.binding then
		local flag = UI.binding.flag
		UI.binding = nil
		if key == "Backspace" or key == "Escape" then
			binds[flag] = nil
		else
			for f, k in pairs(binds) do
				if k == key then
					binds[f] = nil
				end
			end
			binds[flag] = key
		end
		save()
		UI.refresh()
		return
	end
	-- Roblox marks some keys (F7...) as processed with nothing focused, so only
	-- skip while actually typing in a text box
	if gp and UIS:GetFocusedTextBox() then
		return
	end
	if key == (binds._Menu or "RightShift") then
		UI.setVisible(not isOpen)
		return
	end
	for flag, k in pairs(binds) do
		local t = k == key and UI.toggles[flag]
		if t then
			t:Set(not Cfg[flag])
			UI.notify(t.label, Cfg[flag] and "On" or "Off", 1.6)
		end
	end
end))

local function bindChip(parent, flag, label, always)
	local chip = new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(44, 20), BackgroundColor3 = T.lift, AutoButtonColor = false, Font = F.mid, TextSize = 12, TextColor3 = T.dim, Text = "", ZIndex = 4, Parent = parent }, { UI.corner(5) })
	local function show()
		local waiting = UI.binding and UI.binding.flag == flag
		local key = Cfg.Keybinds[flag]
		chip.Text = waiting and "..." or (key and (SHORT[key] or key)) or "None"
		chip.TextColor3 = (waiting or key) and T.text or T.mute
		chip.Size = UDim2.fromOffset(math.max(30, textWidth(chip.Text, 12, F.mid) + 14), 20)
		chip.Visible = always or waiting or (key and true) or false
	end
	show()
	UI.themedBy(show)
	chip.MouseButton1Click:Connect(function() startBind(flag, label) end)
	chip.MouseButton2Click:Connect(function() startBind(flag, label) end)
	return chip
end

---------------------------------------------------------------------------
-- controls
---------------------------------------------------------------------------
-- bindable: true shows an empty key chip, a key name such as "P" sets the default key
function P:Toggle(label, flag, desc, callback, bindable)
	if type(bindable) == "string" and Cfg.Keybinds[flag] == nil then
		Cfg.Keybinds[flag] = bindable
	end
	local row, slot, entry = self:_row(label, desc, bindable and 52 or 8)
	entry.labelInst.Position, entry.labelInst.Size = UDim2.fromOffset(40, 0), UDim2.new(1, bindable and -113 or -61, 0, ROW)
	local chip = bindChip(slot, flag, label, bindable and true or false)
	chip.Position = UDim2.fromScale(1, 0.5)
	local box = new("Frame", { Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(13, ROW / 2 - 9), BackgroundColor3 = T.lift, Parent = row }, { UI.corner(5) })
	local edge = UI.stroke(T.fill)
	edge.Parent = box
	local tick = UI.icon(box, "check", T.ink, UDim2.fromOffset(3, 3))
	tick.Size = UDim2.fromOffset(12, 12)
	local function paint()
		local on = Cfg[flag]
		UI.tween(box, 0.13, { BackgroundColor3 = on and T.accent or T.lift })
		edge.Color = on and T.accent or T.fill
		if on and not tick.Visible then
			tick.Size, tick.Position = UDim2.fromOffset(0, 0), UDim2.fromOffset(9, 9)
			TweenService:Create(tick, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(12, 12), Position = UDim2.fromOffset(3, 3) }):Play()
		end
		tick.Visible = on and true or false
	end
	paint()
	UI.themedBy(paint)
	local obj = { label = label }
	-- silent: repaint only, for when another feature flips this flag
	function obj:Set(v, silent)
		Cfg[flag] = v and true or false
		paint()
		if silent then
			save()
		else
			fireAll(callback, Cfg[flag])
		end
	end
	local hit = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row })
	hit.MouseButton1Click:Connect(function()
		UI.touched[flag] = true
		obj:Set(not Cfg[flag])
	end)
	hit.MouseButton2Click:Connect(function() startBind(flag, label) end)
	UI.toggles[flag], UI.controls[flag] = obj, obj
	return obj
end

function UI.setToggle(flag, val)
	local t = UI.toggles[flag]
	if t then
		t:Set(val)
	else
		Cfg[flag] = val and true or false
	end
end

-- a key with no switch beside it, such as the menu key
function P:Keybind(label, flag, default, desc)
	if default and Cfg.Keybinds[flag] == nil then
		Cfg.Keybinds[flag] = default
	end
	local _, slot, entry = self:_row(label, desc, 88)
	bindChip(slot, flag, label, true).Position = UDim2.fromScale(1, 0.5)
	return entry
end

function P:Slider(label, flag, min, max, step, suffix, desc, callback, format)
	local high = MOBILE and 52 or 44
	local row, card = self:_slot(high)
	local lbl = UI.text({ Size = UDim2.new(1, -96, 0, 18), Position = UDim2.fromOffset(13, 4), Text = label, Font = F.title, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
	-- the value is a text box: click it to type an exact number
	local val = new("TextBox", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(80, 18), Position = UDim2.new(1, -13, 0, 4), BackgroundTransparency = 1, Text = "", ClearTextOnFocus = true, Font = F.mid, TextSize = 13, TextColor3 = T.dim, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4, Parent = row })
	local bar = new("Frame", { Size = UDim2.new(1, -26, 0, 6), Position = UDim2.fromOffset(13, high - 15), BackgroundColor3 = T.lift, Parent = row }, { UI.corner(3) })
	local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = T.accent, Parent = bar }, { UI.corner(3) })
	local knob = new("Frame", { Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = T.accent, Parent = bar }, { UI.corner(8) })
	local entry = register(self, card, row, label, desc)
	entry.labelInst = lbl
	step = step or 1
	local decimals = step < 1 and (step < 0.1 and 2 or 1) or 0

	local function snap(v)
		v = tonumber(v) or min
		return tonumber(string.format("%." .. decimals .. "f", math.clamp(math.floor(v / step + 0.5) * step, min, max)))
	end
	local function show()
		local v = Cfg[flag]
		local a = (v - min) / (max - min)
		UI.tween(fill, 0.09, { Size = UDim2.fromScale(a, 1) })
		UI.tween(knob, 0.09, { Position = UDim2.fromScale(a, 0.5) })
		fill.BackgroundColor3, knob.BackgroundColor3 = T.accent, T.accent
		val.Text = format and format(v) or (string.format("%." .. decimals .. "f", v) .. (suffix or ""))
	end
	local function set(v)
		v = snap(v)
		local changed = v ~= Cfg[flag]
		Cfg[flag] = v
		show()
		if changed then
			fireAll(callback, v)
		end
	end
	local function keep()
		Cfg[flag] = math.clamp(tonumber(Cfg[flag]) or min, min, max)
	end
	keep()
	show()
	UI.themedBy(function()
		keep()
		show()
	end)
	val.FocusLost:Connect(function()
		set(tonumber(val.Text:match("%-?%d*%.?%d+")) or Cfg[flag])
	end)

	local hit = new("TextButton", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, high - 24), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row })
	local held = false
	local function grow(big)
		UI.tween(knob, 0.12, { Size = UDim2.fromOffset(big and 18 or 14, big and 18 or 14) })
	end
	hit.MouseEnter:Connect(function() grow(true) end)
	hit.MouseLeave:Connect(function()
		if not held then
			grow(false)
		end
	end)
	hit.InputBegan:Connect(function(input)
		if not isPress(input) then
			return
		end
		local function move(pos)
			local a = math.clamp((pos.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
			set(min + (max - min) * a)
		end
		held = true
		card.view.scroll.ScrollingEnabled = false
		startDrag(input, move, function()
			held = false
			card.view.scroll.ScrollingEnabled = true
			grow(false)
		end)
		move(input.Position)
	end)
	UI.controls[flag] = { Set = function(_, v) set(v) end }
	return entry
end

-- options: strings or {label=, value=, color=}, or a function returning them.
-- multi keeps an ordered list in Cfg[flag]; pick order = priority.
function P:Dropdown(label, flag, options, multi, desc, callback)
	local _, slot, entry = self:_stack(label, desc, CTL)
	local box = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.lift, AutoButtonColor = false, Text = "", ZIndex = 3, Parent = slot }, { UI.corner(6) })
	local shown = UI.text({ Size = UDim2.new(1, -36, 1, 0), Position = UDim2.fromOffset(10, 0), Text = "", Font = F.body, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3, Parent = box })
	local chev = UI.icon(box, "chevron", T.dim, UDim2.new(1, -23, 0.5, -6))
	chev.Size = UDim2.fromOffset(12, 12)
	chev.ZIndex = 3

	local list = self:_slot(0, true)
	list.Visible = false
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	UI.pad(13, 13, 0, 5).Parent = list
	local search = new("TextBox", { Size = UDim2.new(1, 0, 0, CTL), BackgroundColor3 = T.bg, PlaceholderText = "Filter", PlaceholderColor3 = T.mute, Text = "", ClearTextOnFocus = false, Font = F.body, TextSize = 14, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 0, Parent = list }, { UI.corner(6), UI.stroke(T.line), UI.pad(10, 10, 0, 0) })
	local optionList = new("ScrollingFrame", { Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = T.mute, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, LayoutOrder = 1, Parent = list }, { vlist(0) })

	if multi and type(Cfg[flag]) ~= "table" then
		Cfg[flag] = {}
	end
	local rows, open = {}, false
	local function items()
		local out = {}
		for _, o in ipairs(type(options) == "function" and options() or options) do
			out[#out + 1] = type(o) == "table" and o or { label = tostring(o), value = o }
		end
		return out
	end
	local function paint()
		local cur = Cfg[flag]
		local text, color = "Select", T.dim
		if multi then
			text = #cur == 0 and "None" or (#cur == 1 and tostring(cur[1]) or (#cur .. " selected"))
			color = #cur == 0 and T.dim or T.text
		elseif cur and cur ~= "" then
			text, color = tostring(cur), T.text
			for _, o in ipairs(items()) do
				if o.value == cur then
					text, color = o.label, o.color or color
				end
			end
		end
		shown.Text, shown.TextColor3 = text, color
		for _, r in ipairs(rows) do
			local at = multi and table.find(cur, r.value)
			local on = multi and at ~= nil or (not multi and cur == r.value)
			r.lbl.TextColor3 = r.color or (on and T.text or T.dim)
			r.lbl.Font = on and F.mid or F.body
			r.tick.Visible = on
			r.order.Text = (multi and on and #cur > 1) and tostring(at) or ""
		end
	end
	UI.themedBy(paint)
	local function fit()
		local n = 0
		local q = search.Text:lower()
		for _, r in ipairs(rows) do
			r.btn.Visible = q == "" or r.label:lower():find(q, 1, true) ~= nil
			n = n + (r.btn.Visible and 1 or 0)
		end
		optionList.Size = UDim2.new(1, 0, 0, math.min(n, 7) * CTL)
	end
	search:GetPropertyChangedSignal("Text"):Connect(fit)
	local setOpen
	local function build()
		for _, r in ipairs(rows) do
			r.btn:Destroy()
		end
		rows = {}
		for i, o in ipairs(items()) do
			local b = new("TextButton", { Size = UDim2.new(1, 0, 0, CTL), BackgroundColor3 = T.lift, BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = i, Parent = optionList }, { UI.corner(5) })
			local r = {
				btn = b, value = o.value, label = o.label, color = o.color,
				lbl = UI.text({ Size = UDim2.new(1, -56, 1, 0), Position = UDim2.fromOffset(10, 0), Text = o.label, Font = F.body, TextSize = 14, TextColor3 = T.dim, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b }),
				tick = UI.icon(b, "check", T.text, UDim2.new(1, -24, 0.5, -7)),
				order = UI.text({ Size = UDim2.new(0, 16, 1, 0), Position = UDim2.new(1, -44, 0, 0), Text = "", Font = F.body, TextSize = 12, TextColor3 = T.mute, TextXAlignment = Enum.TextXAlignment.Right, Parent = b }),
			}
			rows[i] = r
			b.MouseEnter:Connect(function() b.BackgroundTransparency = 0 end)
			b.MouseLeave:Connect(function() b.BackgroundTransparency = 1 end)
			b.MouseButton1Click:Connect(function()
				if multi then
					local at = table.find(Cfg[flag], o.value)
					if at then
						table.remove(Cfg[flag], at)
					else
						table.insert(Cfg[flag], o.value)
					end
				else
					Cfg[flag] = o.value
					setOpen(false)
				end
				paint()
				fireAll(callback, Cfg[flag])
			end)
		end
		search.Visible = #rows > 7
		fit()
		paint()
	end
	function setOpen(v)
		open = v
		if v then
			search.Text = ""
			build()
		end
		list.Visible = v
		UI.tween(chev, 0.13, { Rotation = v and 180 or 0 })
	end
	box.MouseButton1Click:Connect(function() setOpen(not open) end)
	box.MouseEnter:Connect(function() UI.tween(box, 0.1, { BackgroundColor3 = T.line }) end)
	box.MouseLeave:Connect(function() UI.tween(box, 0.1, { BackgroundColor3 = T.lift }) end)
	paint()
	local obj = { entry = entry }
	function obj.Refresh()
		own()
		if open then
			build()
		else
			paint()
		end
	end
	function obj.SetOptions(_, list2)
		options = list2
		obj.Refresh()
	end
	function obj.Set(_, v)
		if multi then
			v = type(v) == "table" and v or {}
		end
		Cfg[flag] = v
		paint()
		fireAll(callback, v)
	end
	UI.controls[flag] = obj
	return obj
end

-- returns the TextBox itself. With a flag the text is kept in Cfg[flag].
function P:Input(label, desc, placeholder, flag, callback)
	local _, slot = self:_stack(label, desc, CTL)
	local stroke = UI.stroke(T.line)
	local box = new("TextBox", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = T.bg,
		PlaceholderText = placeholder or "",
		PlaceholderColor3 = T.mute,
		Text = flag and Cfg[flag] or "",
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		Font = F.body,
		TextSize = 14,
		TextColor3 = T.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = slot,
	}, { UI.corner(6), stroke, UI.pad(10, 10, 0, 0) })
	box.Focused:Connect(function() UI.tween(stroke, 0.12, { Color = T.accent }) end)
	box.FocusLost:Connect(function()
		UI.tween(stroke, 0.12, { Color = T.line })
		if flag and Cfg[flag] ~= box.Text then
			Cfg[flag] = box.Text
			fireAll(callback, box.Text)
		elseif not flag and callback then
			task.spawn(callback, box.Text)
		end
	end)
	if flag then
		Cfg[flag] = box.Text
		UI.controls[flag] = { Set = function(_, v)
			box.Text = tostring(v or "")
			Cfg[flag] = box.Text
			fireAll(callback, box.Text)
		end }
	end
	return box
end

local function paintButton(b, callback)
	local press = new("UIScale", { Parent = b })
	b.MouseButton1Down:Connect(function() UI.tween(press, 0.06, { Scale = 0.94 }) end)
	b.MouseButton1Up:Connect(function() UI.tween(press, 0.14, { Scale = 1 }) end)
	b.MouseLeave:Connect(function() UI.tween(press, 0.14, { Scale = 1 }) end)
	b.MouseEnter:Connect(function() UI.tween(b, 0.1, { BackgroundColor3 = T.accent, TextColor3 = T.ink }) end)
	b.MouseLeave:Connect(function() UI.tween(b, 0.1, { BackgroundColor3 = T.lift, TextColor3 = T.text }) end)
	b.MouseButton1Down:Connect(function() UI.tween(b, 0.05, { BackgroundColor3 = T.accentHover }) end)
	b.MouseButton1Up:Connect(function() UI.tween(b, 0.1, { BackgroundColor3 = T.accent }) end)
	b.MouseButton1Click:Connect(function()
		if callback then
			task.spawn(function()
				local ok, err = pcall(callback, b.Text)
				if not ok then
					UI.notify("Error", tostring(err))
				end
			end)
		end
	end)
end

-- { {text, callback}, ... } laid out two to a line; an odd last one takes the whole line
function P:Buttons(list)
	local out = {}
	for i = 1, #list, 2 do
		local pair = list[i + 1] and 2 or 1
		local row, card = self:_slot(CTL + 4)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		UI.pad(13, 13, 0, 0).Parent = row
		for k = i, i + pair - 1 do
			local b = new("TextButton", { Size = UDim2.new(1 / pair, pair == 2 and -3 or 0, 0, CTL), BackgroundColor3 = T.lift, AutoButtonColor = false, Text = list[k][1], Font = F.mid, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = k, Parent = row }, { UI.corner(6) })
			paintButton(b, list[k][2])
			register(self, card, row, list[k][1])
			out[#out + 1] = b
		end
	end
	return out
end

-- with btnText: label on the left, small button on the right. Without: one wide button.
function P:Button(label, desc, btnText, callback)
	if not btnText then
		return self:Buttons({ { label, callback } })[1]
	end
	local _, slot, entry = self:_row(label, desc, 76)
	local b = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.lift, AutoButtonColor = false, Text = btnText, Font = F.mid, TextSize = 13, TextColor3 = T.text, ZIndex = 3, Parent = slot }, { UI.corner(6) })
	paintButton(b, callback)
	return entry
end

function P:Color(label, flag, default, desc, callback)
	if typeof(Cfg[flag]) ~= "Color3" then
		Cfg[flag] = default or T.text
	end
	local row, slot = self:_row(label, desc, 36)
	local card = self.card
	local swatch = new("Frame", { Size = UDim2.fromOffset(34, 18), Position = UDim2.new(1, -34, 0.5, -9), BackgroundColor3 = Cfg[flag], Parent = slot }, { UI.corner(5), UI.stroke(T.fill) })
	local panel = self:_slot(0, true)
	panel.Visible = false
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panel })
	UI.pad(13, 13, 2, 6).Parent = panel
	local field = new("Frame", { Size = UDim2.new(1, 0, 0, 96), LayoutOrder = 1, Parent = panel }, { UI.corner(6) })
	new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = field }, { UI.corner(6), new("UIGradient", { Transparency = NumberSequence.new(0, 1) }) })
	new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(), ZIndex = 2, Parent = field }, { UI.corner(6), new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }) })
	local pick = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, ZIndex = 3, Parent = field }, { UI.corner(5), new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }) })
	local stops = {}
	for i = 0, 6 do
		stops[i + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1))
	end
	local hue = new("Frame", { Size = UDim2.new(1, 0, 0, 10), BackgroundColor3 = Color3.new(1, 1, 1), LayoutOrder = 2, Parent = panel }, { UI.corner(5), new("UIGradient", { Color = ColorSequence.new(stops) }) })
	local huePick = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(6, 14), BackgroundColor3 = Color3.new(1, 1, 1), Parent = hue }, { UI.corner(3), UI.stroke(T.bg) })
	local hex = new("TextBox", { Size = UDim2.new(1, 0, 0, CTL), BackgroundColor3 = T.bg, Text = "", ClearTextOnFocus = false, Font = F.body, TextSize = 14, TextColor3 = T.text, LayoutOrder = 3, Parent = panel }, { UI.corner(6), UI.stroke(T.line) })

	local h, s, v = Cfg[flag]:ToHSV()
	local function paint()
		local c = Cfg[flag]
		swatch.BackgroundColor3 = c
		field.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		pick.Position = UDim2.fromScale(s, 1 - v)
		huePick.Position = UDim2.fromScale(h, 0.5)
		hex.Text = "#" .. c:ToHex():upper()
	end
	local function set(c)
		Cfg[flag] = c
		h, s, v = c:ToHSV()
		paint()
		fireAll(callback, c)
	end
	local function drag(frame, move)
		frame.InputBegan:Connect(function(input)
			if isPress(input) then
				local function apply(pos)
					local at, size = frame.AbsolutePosition, frame.AbsoluteSize
					move(math.clamp((pos.X - at.X) / size.X, 0, 1), math.clamp((pos.Y - at.Y) / size.Y, 0, 1))
					Cfg[flag] = Color3.fromHSV(h, s, v)
					paint()
					fireAll(callback, Cfg[flag])
				end
				card.view.scroll.ScrollingEnabled = false
				startDrag(input, apply, function() card.view.scroll.ScrollingEnabled = true end)
				apply(input.Position)
			end
		end)
	end
	field.Active, hue.Active = true, true
	drag(field, function(x, y) s, v = x, 1 - y end)
	drag(hue, function(x) h = math.min(x, 0.999) end)
	hex.FocusLost:Connect(function()
		local ok, c = pcall(Color3.fromHex, (hex.Text:gsub("%s", "")))
		if ok then
			set(c)
		else
			paint()
		end
	end)
	paint()
	UI.themedBy(paint)
	local hit = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row })
	hit.MouseButton1Click:Connect(function() panel.Visible = not panel.Visible end)
	local obj = { Set = function(_, c)
		if typeof(c) == "Color3" then
			set(c)
		end
	end }
	UI.controls[flag] = obj
	return obj
end

function P:Divider()
	local row = self:_slot(11)
	hline(row, UDim2.new(0, 13, 0.5, 0), UDim2.new(1, -26, 0, 1))
end

-- rich text line (live stats, notes)
function P:Info(text)
	local row, card = self:_slot(26, true)
	local l = UI.text({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = text or "", RichText = true, TextWrapped = true, Font = F.body, TextSize = 14, TextColor3 = T.dim, TextYAlignment = Enum.TextYAlignment.Top, Parent = row })
	UI.pad(13, 13, 4, 6).Parent = row
	card.rows[#card.rows + 1] = { inst = row, card = card, q = tostring(text or ""):lower() }
	local function idle(t)
		row.Visible = not (UI.idleText and UI.idleText[t])
	end
	idle(tostring(text or ""))
	local obj = { Label = l }
	-- the last argument is the text, so info:Set("x") and info:Set(nil, "x") both work
	function obj.Set(...)
		own()
		local v = select(select("#", ...), ...)
		if v ~= nil and v ~= obj then
			l.Text = tostring(v)
			idle(l.Text)
		end
	end
	return obj
end

function P:Tiles(names, columns)
	local grid, tileCard = self:_slot(#names * 26 + 4)
	tileCard.rows[#tileCard.rows + 1] = { inst = grid, card = tileCard, q = table.concat(names, " "):lower() }
	vlist(0).Parent = grid
	UI.pad(13, 13, 0, 0).Parent = grid
	local vals = {}
	for i, n in ipairs(names) do
		local tile = new("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, LayoutOrder = i, Parent = grid })
		UI.text({ Size = UDim2.new(0.45, -4, 1, 0), Text = n, Font = F.mid, TextSize = 14, TextColor3 = T.dim, TextTruncate = Enum.TextTruncate.AtEnd, Parent = tile })
		vals[n] = UI.text({ Size = UDim2.new(0.55, 0, 1, 0), Position = UDim2.fromScale(0.45, 0), Text = "-", TextXAlignment = Enum.TextXAlignment.Right, Font = F.title, TextSize = 14, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, RichText = true, Parent = tile })
		if UI.styleTile then
			UI.styleTile(vals[n], tile)
		end
	end
	return vals
end

---------------------------------------------------------------------------
-- configs: <folder>/configs/<name>.json
---------------------------------------------------------------------------
UI.config = { loaded = nil }
local Config = UI.config

local function pathOf(name)
	return CFG.folder .. "/configs/" .. name .. ".json"
end

local function pack(v)
	if typeof(v) == "Color3" then
		return { __color = v:ToHex() }
	elseif type(v) == "table" then
		local out = {}
		for k, x in pairs(v) do
			out[k] = pack(x)
		end
		return out
	end
	return v
end

local function unpackValue(v)
	if type(v) == "table" then
		if v.__color then
			return Color3.fromHex(v.__color)
		end
		for k, x in pairs(v) do
			v[k] = unpackValue(x)
		end
	end
	return v
end

local function cleanName(name)
	name = tostring(name or ""):gsub("[^%w%-_ ]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return name ~= "" and name or nil
end

function Config.list()
	local out = {}
	pcall(function()
		for _, f in ipairs(listfiles(CFG.folder .. "/configs")) do
			local n = f:match("([^/\\]+)%.json$")
			if n then
				out[#out + 1] = n
			end
		end
	end)
	table.sort(out)
	return out
end

function Config.save(name)
	name = cleanName(name)
	if not name then
		return false, "Type a name first."
	end
	local data = { Keybinds = pack(Cfg.Keybinds) }
	for flag in pairs(UI.controls) do
		if flag:sub(1, 7) ~= "_Config" then
			data[flag] = pack(Cfg[flag])
		end
	end
	local ok, err = pcall(function()
		for _, dir in ipairs({ CFG.folder, CFG.folder .. "/configs" }) do
			if not isfolder(dir) then
				makefolder(dir)
			end
		end
		writefile(pathOf(name), HttpService:JSONEncode(data))
	end)
	if ok then
		Config.loaded = name
	end
	return ok, err
end

function Config.load(name)
	name = cleanName(name)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(pathOf(name)))
	end)
	if not ok or type(data) ~= "table" then
		return false, "Could not read that config."
	end
	own()
	Config.loaded = nil
	Cfg.Keybinds = type(data.Keybinds) == "table" and data.Keybinds or {}
	for flag, control in pairs(UI.controls) do
		if data[flag] ~= nil then
			control:Set(unpackValue(data[flag]))
		end
	end
	UI.refresh()
	Config.loaded = name
	return true
end

function Config.delete(name)
	name = cleanName(name)
	if Config.autoload() == name then
		Config.setAutoload(nil)
	end
	if Config.loaded == name then
		Config.loaded = nil
	end
	return pcall(function() delfile(pathOf(name)) end)
end

function Config.autoload()
	local ok, name = pcall(function() return readfile(CFG.folder .. "/autoload.txt") end)
	return ok and cleanName(name) or nil
end

function Config.setAutoload(name)
	return pcall(function()
		if name then
			writefile(CFG.folder .. "/autoload.txt", name)
		elseif isfile(CFG.folder .. "/autoload.txt") then
			delfile(CFG.folder .. "/autoload.txt")
		end
	end)
end

function UI.autoload()
	local name = Config.autoload()
	return name ~= nil and (Config.load(name))
end

do
	local plain, pending = save, false
	save = function()
		plain()
		if Cfg._Autosave and Config.loaded and not pending then
			pending = true
			task.delay(1, function()
				pending = false
				if alive and Cfg._Autosave and Config.loaded then
					Config.save(Config.loaded)
				end
			end)
		end
	end
end

---------------------------------------------------------------------------
-- watermark, Home and Settings
---------------------------------------------------------------------------
local fps = 0
do
	local frames, since = 0, os.clock()
	track(RunService.RenderStepped:Connect(function()
		frames = frames + 1
		local now = os.clock()
		if now - since >= 1 then
			fps, frames, since = math.floor(frames / (now - since) + 0.5), 0, now
		end
	end))
end

local function ping()
	local ok, v = pcall(function() return LP:GetNetworkPing() * 1000 end)
	return ok and math.floor(v + 0.5) or 0
end

local function every(seconds, fn)
	task.spawn(function()
		while alive do
			own()
			pcall(fn)
			task.wait(seconds)
		end
	end)
end

local mark
function UI.setWatermark(on)
	own()
	if on and not mark then
		mark = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = T.bg, Active = true, Parent = screen }, { UI.corner(7), UI.stroke(T.line), UI.pad(12, 12, 0, 0) })
		local l = UI.text({ Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, RichText = true, Font = F.body, TextSize = 14, TextColor3 = T.dim, Text = "", Parent = mark })
		UI.draggable(mark, mark)
		every(1, function()
			l.Text = string.format('<font color="#FFFFFF"><b>%s</b></font>    %d fps    %d ms    %s', CFG.title, fps, ping(), os.date("%H:%M"))
		end)
	end
	if mark then
		mark.Visible = on and true or false
	end
end

local function duration(sec)
	sec = math.floor(sec)
	if sec < 60 then
		return sec .. "s"
	elseif sec < 3600 then
		return string.format("%dm %02ds", sec // 60, sec % 60)
	end
	return string.format("%dh %02dm", sec // 3600, sec % 3600 // 60)
end

local function hop()
	local TeleportService = game:GetService("TeleportService")
	local ok, data = pcall(function()
		return HttpService:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"))
	end)
	for _, s in ipairs(ok and data.data or {}) do
		if s.id ~= game.JobId and s.playing and s.playing < s.maxPlayers then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, s.id, LP)
			return
		end
	end
	UI.notify("Server hop", "No other server found.")
end

-- opts: keyStatus = "Premium", keyTime = "lifetime", onReplaceKey = function
function UI.home(opts)
	opts = opts or {}
	local page = UI.page("Home", nil, "house")
	page:Section("Quick actions")
	page:Buttons({
		{ "Copy Discord", function()
			setclipboard(CFG.discord)
			UI.notify("Discord", "Copied " .. CFG.discord)
		end },
		{ "Load last config", function()
			local name = Config.loaded or Config.autoload() or Config.list()[1]
			if not name then
				return UI.notify("Configs", "No config saved yet.")
			end
			local ok, err = Config.load(name)
			UI.notify("Configs", ok and ("Loaded " .. name) or err)
		end },
		{ "Rejoin", function() game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, LP) end },
		{ "Server hop", hop },
		{ "Toggle watermark", function()
			local t = UI.toggles._Watermark
			if t then
				t:Set(not Cfg._Watermark)
			else
				UI.setWatermark(not (mark and mark.Visible))
			end
		end },
	})
	page:Section("Status")
	local tiles = page:Tiles({ "Session", "Features on", "FPS", "Ping", "Players", "Key time" }, 3)
	tiles["Key time"].Text = opts.keyTime or "-"
	local began = os.clock()
	every(1, function()
		local on = 0
		for flag in pairs(UI.toggles) do
			if Cfg[flag] and flag:sub(1, 1) ~= "_" then
				on = on + 1
			end
		end
		tiles.Session.Text = duration(os.clock() - began)
		tiles["Features on"].Text = tostring(on)
		tiles.FPS.Text = tostring(fps)
		tiles.Ping.Text = ping() .. " ms"
		tiles.Players.Text = #Players:GetPlayers() .. " / " .. Players.MaxPlayers
	end)
	page:Section("Account")
	if opts.keyStatus then
		UI.setPlan(opts.keyStatus)
	end
	local _, slot = page:_row("Plan", nil, 110)
	UI.planLabel = UI.text({ Size = UDim2.fromScale(1, 1), Text = CFG.plan, Font = F.title, TextSize = 14, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Right, Parent = slot })
	page:Button("Replace key", nil, nil, opts.onReplaceKey or function()
		UI.notify("Account", "Run the loader again with your new key.")
	end)
	return page
end

function UI.settings()
	local page = UI.page("Settings", nil, "settings")
	page:Section("Configs")
	page:Input("Config name", nil, "config name", "_ConfigName")
	local list = page:Dropdown("Saved configs", "_ConfigPick", Config.list)
	local state
	local function show()
		state.Set("Loaded: " .. (Config.loaded or "none") .. "\nAutoload: " .. (Config.autoload() or "none"))
		list.Refresh()
	end
	local function act(fn, done)
		return function()
			local name = cleanName(Cfg._ConfigPick)
			if not name then
				return UI.notify("Configs", "Pick a saved config first.")
			end
			local ok, err = fn(name)
			UI.notify("Configs", ok and (done .. " " .. name) or tostring(err))
			show()
		end
	end
	page:Buttons({
		{ "Create", function()
			local ok, err = Config.save(Cfg._ConfigName)
			if ok then
				UI.controls._ConfigPick:Set(Config.loaded)
			end
			UI.notify("Configs", ok and ("Created " .. Config.loaded) or tostring(err))
			show()
		end },
		{ "Save", act(Config.save, "Saved") },
		{ "Load", act(Config.load, "Loaded") },
		{ "Delete", act(function(name)
			local ok, err = Config.delete(name)
			Cfg._ConfigPick = false
			return ok, err
		end, "Deleted") },
		{ "Set autoload", act(Config.setAutoload, "Autoload is now") },
		{ "Clear autoload", function()
			Config.setAutoload(nil)
			show()
		end },
	})
	page:Toggle("Autosave loaded config", "_Autosave")
	state = page:Info("")
	show()

	page:Section("Menu")
	page:Keybind("Menu key", "_Menu", "RightShift")
	page:Toggle("Watermark", "_Watermark", nil, UI.setWatermark)
	page:Toggle("Floating button", "_Bubble", nil, function(on) bubble.Visible = on or not isOpen end)
	page:Toggle("Dim background", "_Dim", nil, function(on) dimmer.Visible = on and main.Visible end)
	page:Toggle("Collapse sidebar groups", "_Collapse", nil, function(on)
		for _, g in pairs(UI.groups or {}) do
			g.set(not on)
		end
	end)
	if not rawget(Cfg, "_Scale") then
		Cfg._Scale = 1
	end
	page:Slider("UI scale", "_Scale", 0.6, 1.5, 0.05, "x", nil, UI.setScale)
	page:Button("Unload", nil, nil, function() UI.destroy() end)
	return page
end

---------------------------------------------------------------------------
-- public surface
---------------------------------------------------------------------------
UI.Cfg     = Cfg
UI.pages   = Pages
UI.accents = ACCENTS
UI.theme   = T
UI.fonts   = F
UI.screen  = screen
UI.icons   = ICONS

-- called whenever a control changes; use it for your own saving
function UI.save(fn)
	if type(fn) == "function" then
		userSave = fn
	end
end

-- the line under the hub name at the bottom left
function UI.setStatus(text)
	own()
	stripText.Text = tostring(text or "")
end

function UI.setStatusDot(color)
	own()
	dot.BackgroundColor3 = color or T.mute
	dot.Visible = true
	stripText.Position, stripText.Size = UDim2.fromOffset(59, 24), UDim2.new(1, -67, 0, 14)
end

-- fn runs once when the window is unloaded: turn your features off in there
local unloadHooks = {}
function UI.onUnload(fn)
	unloadHooks[#unloadHooks + 1] = fn
end

function UI.destroy()
	if not alive then
		return
	end
	alive = false
	for _, fn in ipairs(unloadHooks) do
		pcall(fn)
	end
	for _, c in ipairs(CONNS) do
		pcall(function() c:Disconnect() end)
	end
	CONNS = {}
	own()
	pcall(function() screen:Destroy() end)
end

UI.parts = {
	main = main, rail = rail, brand = brand, nav = nav, header = header,
	brandTitle = brandTitle, brandSub = stripText, planText = planText, versionTag = versionTag,
	pageTitle = pageTitle, pageSub = pageSub, strip = strip, stripText = stripText,
	searchBox = searchBox, pagesHolder = pagesHolder, bubble = bubble, userCard = userCard,
}

-- call before building pages
function UI.init(opts)
	UI.ready = true
	for k, v in pairs(opts or {}) do
		CFG[k] = v
	end
	GENV.SoloUIOpen = GENV.SoloUIOpen or {}
	local old = GENV.SoloUIOpen[CFG.guiName]
	if old and old ~= UI then
		pcall(old.destroy)
	end
	GENV.SoloUIOpen[CFG.guiName] = UI
	screen.Name = CFG.guiName
	layoutBrand()
	UI.setPlan(CFG.plan)
	UI.bannerAccent = CFG.accent
	UI.setAccent("White")
	task.delay(0.05, function()
		if alive and not introDone then
			own()
			introDone = true
			if isOpen and main.Visible then
				stageScale.Scale, stage.Position = 0.05, pillSpot()
				openWindow()
			end
		end
	end)
	return UI
end

---------------------------------------------------------------------------
-- hub additions: what the Solo game scripts need on top of the stock library
---------------------------------------------------------------------------
for name, pair in pairs({
	Red = { rgb(238, 84, 84), rgb(212, 66, 66) }, Blue = { rgb(88, 164, 255), rgb(66, 138, 230) },
	Purple = { rgb(172, 108, 255), rgb(146, 86, 228) }, Gold = { rgb(255, 202, 72), rgb(228, 176, 50) },
	Golden = { rgb(255, 206, 84), rgb(232, 180, 60) }, Cyan = { rgb(0, 230, 255), rgb(0, 195, 220) },
	Haki = { rgb(255, 65, 95), rgb(225, 45, 75) }, Menacing = { rgb(196, 96, 255), rgb(170, 74, 232) },
	Pumpkin = { rgb(255, 138, 32), rgb(232, 112, 18) }, Sakura = { rgb(255, 132, 196), rgb(232, 104, 172) },
	Court = { rgb(255, 138, 48), rgb(232, 112, 28) }, BloxFruits = { rgb(0, 225, 255), rgb(0, 185, 220) },
}) do
	ACCENTS[name] = pair
end

UI.scaler = scaler

-- Banners and profile cards keep the colours and fonts they were drawn with. Their accent is the
-- game's own until the player picks an accent that isn't White.
UI.bannerAccent = "White"
UI.bannerTheme = setmetatable({
	bg = rgb(4, 4, 5), rail = rgb(8, 8, 10), card = rgb(14, 14, 17), lift = rgb(24, 24, 29), fill = rgb(34, 34, 40),
	line = rgb(46, 46, 54), text = rgb(246, 246, 250), dim = rgb(148, 148, 160), mute = rgb(92, 92, 104),
	ink = rgb(6, 6, 8), good = rgb(125, 226, 150), bad = rgb(238, 112, 112),
}, { __index = function(_, k)
	if k == "accent" or k == "accentHover" then
		if T.accent == ACCENTS.White[1] then
			return (ACCENTS[UI.bannerAccent] or ACCENTS.White)[k == "accent" and 1 or 2]
		end
		return T[k]
	end
end })
UI.bannerFonts = { title = Enum.Font.BuilderSansBold, mid = Enum.Font.BuilderSansMedium, body = Enum.Font.BuilderSans, mono = Enum.Font.RobotoMono }

local function moveCard(card, view)
	local i = 1
	for k = 2, #view.cols do
		if view.weight[k] < view.weight[i] then
			i = k
		end
	end
	view.weight[i] = view.weight[i] + card.h
	card.col, card.view = i, view
	card.inst.Parent = view.cols[i]
	for _, e in ipairs(card.rows) do
		e.view = view
	end
end

-- defs = { { "Tab", { "words in a section title" } }, ... }; a section nothing matches joins the first tab
function P:SetTabs(defs)
	own()
	local views = {}
	for i, d in ipairs(defs) do
		if i == 1 then
			views[i] = self
		else
			views[i] = newView(d[1], self)
		end
		views[i].tabLabel, views[i].count = d[1], 0
	end
	for k in ipairs(self.weight) do
		self.weight[k] = 0
	end
	for _, card in ipairs(self.cards) do
		local at = 1
		for i, d in ipairs(defs) do
			local hit = false
			for _, word in ipairs(d[2]) do
				hit = hit or card.title:find(word, 1, true) ~= nil
			end
			if hit then
				at = i
				break
			end
		end
		moveCard(card, views[at])
		views[at].count = views[at].count + 1
	end
	self.views, self.builtFor = {}, nil
	for i, v in ipairs(views) do
		if i == 1 or v.count > 0 then
			self.views[#self.views + 1] = v
		end
	end
	self.openTab = function(name)
		for _, v in ipairs(self.views) do
			if v.tabLabel == name then
				UI.select(self, v)
			end
		end
	end
end

-- one sidebar entry holding several pages as tabs: list = { { page, "Tab label" }, ... }
function UI.hub(name, list)
	own()
	local first = list[1][1]
	navOrder = navOrder + 1
	navItems[first].btn.LayoutOrder = navOrder
	navItems[first].lbl.Text = name
	navItems[first].ico:FindFirstChildOfClass("ImageLabel").Image = "rbxassetid://" .. (ICONS[pageIcon(name, first.icon)] or ICONS.star)
	first.hubName, first.views, first.builtFor = name, {}, nil
	for i, entry in ipairs(list) do
		local p = entry[1]
		p.page, p.tabLabel = first, entry[2]
		first.views[i] = p
		if i > 1 then
			navItems[p].btn.Visible = false
		end
	end
end

-- three-line snowfall for seasonal builds; plain labels never take input
function UI.snow(count)
	local layer = new("Frame", { Name = "Snow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60, Parent = main })
	local rng, flakes = Random.new(), {}
	for i = 1, count do
		local px = rng:NextInteger(9, 30)
		local f = new("TextLabel", { Size = UDim2.fromOffset(px, px), BackgroundTransparency = 1, Text = "\u{2744}", TextScaled = true, TextColor3 = rgb(232, 245, 255), TextTransparency = rng:NextNumber(0.08, 0.52), ZIndex = 60, Parent = layer })
		flakes[i] = { f = f, x = rng:NextNumber(), y = rng:NextNumber(), vy = rng:NextNumber(0.03, 0.085), drift = rng:NextNumber(0.3, 1.3), phase = rng:NextNumber(0, 6.28), spin = rng:NextNumber(-34, 34) }
	end
	track(RunService.RenderStepped:Connect(function(dt)
		if not main.Visible then
			return
		end
		local t = os.clock()
		for _, k in ipairs(flakes) do
			k.y = k.y + k.vy * dt
			if k.y > 1.02 then
				k.y, k.x = -0.02, rng:NextNumber()
			end
			k.f.Position = UDim2.fromScale(k.x + math.sin(t * k.drift + k.phase) * 0.008, k.y)
			k.f.Rotation = (t * k.spin + k.phase * 20) % 360
		end
	end))
end

local function pagesNamed(name)
	local out = {}
	for _, p in ipairs(Pages) do
		if p.name == name then
			out[#out + 1] = p
		end
	end
	return out
end

function UI.removePage(name)
	for i, p in ipairs(Pages) do
		if p.name == name then
			pcall(function() navItems[p].btn:Destroy() end)
			navItems[p] = nil
			for _, v in ipairs(p.views) do
				pcall(function() v.scroll:Destroy() end)
			end
			table.remove(Pages, i)
			return true
		end
	end
end

function UI.removeCard(pageName, word)
	for _, p in ipairs(pagesNamed(pageName)) do
		for i = #p.cards, 1, -1 do
			if p.cards[i].title:find(word:lower(), 1, true) then
				pcall(function() p.cards[i].inst:Destroy() end)
				table.remove(p.cards, i)
			end
		end
	end
end

function UI.removeRow(pageName, label)
	for _, p in ipairs(pagesNamed(pageName)) do
		for _, c in ipairs(p.cards) do
			for _, r in ipairs(c.rows) do
				if r.q and r.q:sub(1, #label) == label:lower() then
					pcall(function() r.inst:Destroy() end)
					r.q = "\0"
				end
			end
		end
	end
end

function UI.lockCardObj(c, why)
	if not c or c.locked or not c.inst then
		return
	end
	c.locked = true
	-- the cover sits beside the card's list, so it needs a holder the list does not lay out
	local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, LayoutOrder = -1, ZIndex = 50, Parent = c.inst })
	local cover = new("TextButton", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.3, AutoButtonColor = false, Active = true, Text = "", ZIndex = 50, Parent = holder }, { UI.corner(8) })
	local function fit()
		cover.Size = UDim2.new(1, 0, 0, math.max(c.inst.AbsoluteSize.Y / scaler.Scale, 38))
	end
	fit()
	c.inst:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local tag = new("Frame", { Size = UDim2.fromOffset(78, 20), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 9), BackgroundColor3 = T.accent, ZIndex = 51, Parent = cover }, { UI.corner(5) })
	UI.text({ Size = UDim2.fromScale(1, 1), Text = "PREMIUM", Font = F.mid, TextSize = 12, TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 52, Parent = tag })
	cover.MouseButton1Click:Connect(function()
		if os.clock() < (UI.lockNoteAt or 0) then
			return
		end
		UI.lockNoteAt = os.clock() + 3
		UI.notify("Premium feature", why or "Upgrade to Zentynal Premium to unlock this")
	end)
end

function UI.lockCard(pageName, word, why)
	for _, p in ipairs(pagesNamed(pageName)) do
		for _, c in ipairs(p.cards) do
			if c.title:find(word:lower(), 1, true) then
				UI.lockCardObj(c, why)
			end
		end
	end
end

function UI.lockPage(name, why)
	for _, p in ipairs(pagesNamed(name)) do
		for _, c in ipairs(p.cards) do
			UI.lockCardObj(c, why)
		end
		local btn = navItems[p] and navItems[p].btn
		if btn and not btn:FindFirstChild("ProTag") then
			local t = new("Frame", { Name = "ProTag", Size = UDim2.fromOffset(30, 16), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), BackgroundColor3 = T.accent, Parent = btn }, { UI.corner(4) })
			UI.text({ Size = UDim2.fromScale(1, 1), Text = "PRO", Font = F.mid, TextSize = 10, TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Center, Parent = t })
		end
		return true
	end
end

-- The Stand Out, Link Start, Beyond Nen and ABA scripts were written against a build where a
-- slider's 5th argument is its starting value, an empty dropdown starts on its first option, and
-- Input returns a small object. UI.dialect() switches those three on.
function UI.dialect()
	local slider, dropdown, input = P.Slider, P.Dropdown, P.Input
	function P:Slider(label, flag, min, max, default, suffix, desc, callback, format)
		local start = default or min
		local whole = math.floor(min) == min and math.floor(max) == max and math.floor(start) == start
		if Cfg[flag] == false or Cfg[flag] == nil then
			Cfg[flag] = start
		end
		return slider(self, label, flag, min, max, whole and 1 or 0.01, suffix, desc, callback, format)
	end
	function P:Dropdown(label, flag, options, multi, desc, callback)
		if not multi and (not Cfg[flag] or Cfg[flag] == "") then
			local first = (type(options) == "function" and options() or options)[1]
			if first ~= nil then
				Cfg[flag] = type(first) == "table" and first.value or first
			end
		end
		return dropdown(self, label, flag, options, multi, desc, callback)
	end
	function P:Input(...)
		local tb = input(self, ...)
		return setmetatable({
			inst = tb,
			Get = function() return tb.Text end,
			Set = function(_, t) tb.Text = tostring(t or "") end,
		}, {
			__index = function(_, k)
				local v = tb[k]
				if type(v) == "function" then
					return function(_, ...) return v(tb, ...) end
				end
				return v
			end,
			__newindex = function(_, k, v) tb[k] = v end,
		})
	end
end

return UI
]=]
--#endregion SOLOHUBUI-EMBED
local UI = assert(loadstring(UI_SOURCE))()
UI.FREE = (getgenv and getgenv().SOLO_EDITION == "Free") or false

UI.init({ title = "Zentynal", subtitle = "ゴゴゴ  Zentynal", version = UI.FREE and "FREE" or "v2.0", guiName = "Zentynal_SO", accent = "Menacing", plan = UI.FREE and "Freemium" or "Premium", logoPath = "Solo/logo.png" })

-- ── Beyond Nen layout: window sized to the screen ──
UI.dialect()
UI.WINDOW_SIZES = { Small = { 0.48, 0.6, 820, 540 }, Medium = { 0.62, 0.74, 1040, 700 }, Large = { 0.76, 0.86, 1240, 820 } }
function UI.fitWindow(size)
    pcall(function()
        local vp = Workspace.CurrentCamera.ViewportSize
        if vp.X < 300 or vp.Y < 200 then return end
        local s = UI.WINDOW_SIZES[size] or UI.WINDOW_SIZES.Medium
        local w = math.floor(math.clamp(vp.X * s[1], 520, math.max(520, math.min(s[3], vp.X - 24))))
        local h = math.floor(math.clamp(vp.Y * s[2], 360, math.max(360, math.min(s[4], vp.Y - 24))))
        UI.resize(w, h)
    end)
end
UI.fitWindow(UI.Cfg.WindowSize or "Medium")
-- the open animation (and a hub started during a loading screen) can leave the window at its
-- tiny default, so fit again once things settle and whenever the game window is resized
for _, t in ipairs({ 0.8, 2, 5 }) do task.delay(t, function() UI.fitWindow(UI.Cfg.WindowSize or "Medium") end) end
pcall(function()
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function() UI.fitWindow(UI.Cfg.WindowSize or "Medium") end)
end)

-- ── rail groups get their Japanese tag, every page opens with a game-art banner ──
local GROUP_JP = { MAIN = "本部", PLAYER = "人物", FARMING = "狩り", STAND = "スタンド", SYSTEM = "設定", SETTINGS = "設定" }
local baseGroup = UI.group
function UI.group(label)
    return baseGroup(GROUP_JP[label] and (label .. "  " .. GROUP_JP[label]) or label)
end
local PAGE_JP = {
    Combat = "戦闘", ["Auto Farm"] = "自動", Player = "人物", Teleport = "移動", Visuals = "視覚", World = "世界",
    ["Mob Farm"] = "狩人", ["Boss Farm"] = "ボス", Items = "矢", ["Story Farm"] = "物語", Stand = "スタンド",
    Stats = "能力", Server = "世界線", Performance = "性能", Webhook = "通知", Settings = "設定",
}
local BANNER_ART = { 139046885402621, 127787769130159, 86042003445678 }
local bannerN = 0
local basePage = UI.page
function UI.page(name, about, icon)
    local page = basePage(name, about, icon)
    local jp = PAGE_JP[name]
    if not jp then return page end
    bannerN += 1
    local art = BANNER_ART[(bannerN - 1) % #BANNER_ART + 1]
    pcall(function()
        local T = UI.bannerTheme
        local b = UI.new("Frame", { Size = UDim2.new(1, 0, 0, 74), BackgroundColor3 = T.card, BorderSizePixel = 0, LayoutOrder = -2, ClipsDescendants = true, Parent = page.scroll }, {
            UI.corner(10),
        })
        local edge = UI.stroke(T.accent, 0.45)
        edge.Parent = b
        UI.new("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "rbxassetid://" .. art, ScaleType = Enum.ScaleType.Crop, ZIndex = 1, Parent = b }, { UI.corner(10) })
        local shade = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 2, Parent = b }, { UI.corner(10) })
        UI.new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 0.95) }), Parent = shade })
        local big = UI.text({ Size = UDim2.new(1, -28, 0, 32), Position = UDim2.fromOffset(14, 8), Text = jp .. "  ゴゴゴ", Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = T.accent, ZIndex = 3, Parent = b })
        UI.text({ Size = UDim2.new(1, -28, 0, 26), Position = UDim2.fromOffset(14, 41), Text = about, Font = Enum.Font.BuilderSansMedium, TextSize = 13, TextColor3 = T.text, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 3, Parent = b })
        UI.themedBy(function() edge.Color = UI.bannerTheme.accent; big.TextColor3 = UI.bannerTheme.accent end)
    end)
    return page
end

local Cfg = UI.Cfg
local defaults = {
    -- dropdowns show their value, so nothing may start as false
    TargetMode = "Nearest", TargetPlayers = true, TargetNPCs = true, SkipFriends = true,
    CombatRange = 18, M1Rate = 0.15, HeavyEvery = 4, SkillDelay = 0.4, BlockHP = 30,
    StickMode = "Behind", StickDistance = 4, StickHeight = 0,
    TPMode = "Tween", TweenSpeed = 120,
    WalkSpeedValue = 32, JumpValue = 80, FlySpeed = 80, FOVValue = 80, ClockValue = 14,
    CollectRange = 600, ESPRange = 1500,
    PickedPlayer = "Select player", PickedArea = "Select area", PickedNPC = "Select NPC",
    MenuKey = "RightShift", UiAccent = "White", WindowSize = "Medium",
    ESPName = true, ESPStand = true, ESPHealth = true, ESPChams = true,
    CollectPickUp = true, CollectSand = true, CollectSupplies = true,
}
for k, v in pairs(defaults) do
    if rawget(Cfg, k) == nil then Cfg[k] = v end
end
for i = 1, 4 do
    if rawget(Cfg, "UseSlot" .. i) == nil then Cfg["UseSlot" .. i] = true end
end

local Threads, Conns = {}, {}
local function stop(key)
    local had = Threads[key] ~= nil
    if had then pcall(task.cancel, Threads[key]); Threads[key] = nil end
    if Conns[key] then Conns[key]:Disconnect(); Conns[key] = nil end
    -- a farm cut off mid-fight leaves its hover / chase attached, which then drags you back to that enemy
    if had and UI.FARM_KEYS and UI.FARM_KEYS[key] and UI.farmReset then pcall(UI.farmReset) end
end
local function loop(key, fn)
    stop(key)
    -- a farm starting again: clear what a farm switched off mid-step can leave behind
    if UI.FARM_KEYS and UI.FARM_KEYS[key] and UI.farmReset then pcall(UI.farmReset) end
    -- a step that errors used to kill its farm silently while the switch still showed On: report it and, while
    -- the switch is on, start the loop again
    Threads[key] = task.spawn(function()
        while true do
            local ok, err = xpcall(fn, debug.traceback)
            if ok then return end
            UI.errors = UI.errors or {}
            table.insert(UI.errors, 1, os.date("%H:%M:%S") .. "  " .. key .. "  " .. tostring(err))
            if #UI.errors > 30 then table.remove(UI.errors) end
            warn("[Zentynal] " .. key .. ": " .. tostring(err))
            task.wait(2)
            if Cfg[key] ~= true then return end
        end
    end)
end
local function bind(key, signal, fn) stop(key); Conns[key] = signal:Connect(fn) end

-- ═══════════════════════════════ core ═══════════════════════════════
local function char() return LP.Character end
local function hrpOf(m) return m and m:FindFirstChild("HumanoidRootPart") end
local function humOf(m) return m and m:FindFirstChildOfClass("Humanoid") end
local function myHRP() return hrpOf(char()) end
local function myHum() return humOf(char()) end
local function alive(m)
    local h = humOf(m)
    return h and h.Health > 0 and hrpOf(m) ~= nil
end
local function healthPct(m)
    local h = humOf(m)
    return h and h.Health / math.max(h.MaxHealth, 1) * 100 or 0
end
local function data() return LP:FindFirstChild("Data") end
local function dataVal(name, fallback)
    local d = data()
    local v = d and (d:FindFirstChild(name) or (d:FindFirstChild("Stats") and d.Stats:FindFirstChild(name)))
    if v and v:IsA("ValueBase") then return v.Value end
    return fallback
end
local function gameFolder(name)
    local g = Workspace:FindFirstChild("Game")
    return g and g:FindFirstChild(name)
end

local Stats = { M1s = 0, Heavies = 0, Skills = 0, Collected = 0, Kills = 0, Start = os.clock() }

-- real input: the game's controller runs all its own checks before it talks to the server
local function tapKey(key, hold)
    VIM:SendKeyEvent(true, key, false, game)
    task.delay(hold or 0.06, function() VIM:SendKeyEvent(false, key, false, game) end)
end
local function holdKey(key, down) VIM:SendKeyEvent(down, key, false, game) end
-- a click only becomes a punch when nothing on screen catches it, so pick a point
-- that isn't under the hub window or any of the game's own buttons
local hubScreen = UI.screen
local clickAt, clickPos = 0, nil
local CLICK_SPOTS = { { 0.5, 0.55 }, { 0.3, 0.5 }, { 0.7, 0.5 }, { 0.5, 0.3 }, { 0.25, 0.3 }, { 0.75, 0.3 }, { 0.15, 0.6 }, { 0.85, 0.6 }, { 0.5, 0.75 } }
local function covered(x, y)
    if hubScreen then
        for _, g in ipairs(hubScreen:GetDescendants()) do
            if g:IsA("GuiObject") and g.Visible and g.AbsoluteSize.X > 40 and g.AbsoluteSize.X < Camera.ViewportSize.X * 0.9 and g.BackgroundTransparency < 1 then
                local p, s = g.AbsolutePosition, g.AbsoluteSize
                if x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y then return true end
            end
        end
    end
    local ok, objs = pcall(LP.PlayerGui.GetGuiObjectsAtPosition, LP.PlayerGui, x, y)
    if ok then
        for _, o in ipairs(objs) do
            if o.Visible and (o:IsA("GuiButton") or o:IsA("TextBox") or (o.Active and o.BackgroundTransparency < 0.95)) then return true end
        end
    end
    return false
end
local function freeClickPos()
    if clickPos and os.clock() - clickAt < 1 then return clickPos end
    local v, inset = Camera.ViewportSize, game:GetService("GuiService"):GetGuiInset()
    for _, f in ipairs(CLICK_SPOTS) do
        local x, y = v.X * f[1], v.Y * f[2]
        if not covered(x, y) then
            clickPos, clickAt = Vector2.new(x, y + inset.Y), os.clock()
            return clickPos
        end
    end
    clickPos, clickAt = Vector2.new(v.X * 0.5, v.Y * 0.55 + inset.Y), os.clock()
    return clickPos
end
local function click()
    local p = freeClickPos()
    VIM:SendMouseButtonEvent(p.X, p.Y, 0, true, game, 0)
    task.wait(0.03)
    VIM:SendMouseButtonEvent(p.X, p.Y, 0, false, game, 0)
end

local function skillActive()
    local d = data()
    local s = d and d:FindFirstChild("SkillActive")
    local c = char()
    return (s and s.Value) or (c and c:GetAttribute("Stunned")) or false
end

-- ═══════════════════════════════ stand ═══════════════════════════════
local function myStand()
    local c = char()
    return c and c:FindFirstChild(LP.Name)
end
local function standName()
    local c = char()
    return (c and c:GetAttribute("StandAltName")) or dataVal("Stand", "None") or "None"
end
-- the stand model stays parented while hidden; it fades to transparent when dismissed
local function standOut()
    local s = myStand()
    if not s then return false end
    local t = s:GetAttribute("LocalFadeTarget")
    if t ~= nil then return t == 0 end
    local r = s:FindFirstChild("HumanoidRootPart") or s:FindFirstChild("Torso")
    return r ~= nil and r.Transparency < 1
end

-- ═══════════════════════════════ skills ═══════════════════════════════
local slotKeys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }
local function slotSkill(i)
    local d = data()
    local s = d and d:FindFirstChild("Skills") and d.Skills:FindFirstChild("Skill" .. i)
    return s and s.Value ~= "" and s.Value or nil
end
local function slotReady(i)
    local name = slotSkill(i)
    if not name then return false end
    local ok, ready = pcall(function()
        local f = LP.PlayerGui.MainHUD.Skills:FindFirstChild(name)
        if not f then return false end
        local cd = f:FindFirstChild("Cooldown")
        return not cd or not cd.Visible or cd.Size.X.Scale < 0.02
    end)
    return ok and ready
end
local lastSlot = {}
local function useSlot(i)
    if not slotReady(i) or skillActive() or (lastSlot[i] and os.clock() - lastSlot[i] < 0.8) then return false end
    lastSlot[i] = os.clock()
    -- Skills tab: each slot can be tapped or held (charge / hold skills)
    local hold = Cfg["SlotMode" .. i] == "Hold" and (tonumber(Cfg["SlotHold" .. i]) or 1) or 0.08
    tapKey(slotKeys[i], hold)
    if hold > 0.1 then task.wait(hold) end
    lastSlot[i] = os.clock()
    Stats.Skills += 1
    return true
end
local skillCursor = 0
local function useReadySkill()
    -- order: "Rotate" cycles 1→4, "Priority 1→4" always tries the lowest ready slot first, "Priority 4→1" the highest
    local mode = Cfg.SkillOrder or "Rotate"
    for n = 1, 4 do
        local i
        if mode == "Priority 1→4" then i = n
        elseif mode == "Priority 4→1" then i = 5 - n
        else i = (skillCursor + n - 1) % 4 + 1 end
        if Cfg["UseSlot" .. i] and useSlot(i) then
            skillCursor = i
            return true
        end
    end
    return false
end

-- ═══════════════════════════════ targets ═══════════════════════════════
local friendCache = {}
local function isFriend(plr)
    if friendCache[plr] == nil then
        friendCache[plr] = false
        task.spawn(function()
            local ok, f = pcall(LP.IsFriendsWith, LP, plr.UserId)
            friendCache[plr] = ok and f or false
        end)
    end
    return friendCache[plr]
end

-- mobs (Seals, bounty targets, bosses) live beside player characters in Game.Players;
-- stands are Humanoid models parented inside a player's character, so those are skipped
local MOB_SKIP = { Map = true, NPCs = true, Effects = true, Gardening = true, Areas = true, Spawns = true, QuestZones = true, StoryLocations = true, Stands = true, StoryActors = true }
local function insideCharacter(m)
    local p = m.Parent
    while p and p ~= Workspace do
        -- a player's stand, or a boss's own stand riding inside the boss model
        if p:IsA("Model") and (Players:GetPlayerFromCharacter(p) or p:FindFirstChildOfClass("Humanoid")) then return true end
        p = p.Parent
    end
    return false
end
local npcCache, npcAt = {}, 0
local function npcs()
    if os.clock() - npcAt < 1 then return npcCache end
    npcAt = os.clock()
    local out, seen = {}, {}
    local g = Workspace:FindFirstChild("Game")
    -- humanoids are tracked as they come and go (walking every part in the game each second was constant load)
    if g and UI.humRoot ~= g then
        UI.humRoot, UI.humSet = g, {}
        for _, d in ipairs(g:GetDescendants()) do if d:IsA("Humanoid") then UI.humSet[d] = true end end
        bind("NpcAdded", g.DescendantAdded, function(d) if d:IsA("Humanoid") then UI.humSet[d] = true end end)
        bind("NpcRemoved", g.DescendantRemoving, function(d) UI.humSet[d] = nil end)
    end
    if g then
        for d in pairs(UI.humSet) do
            local top = d
            while top and top.Parent ~= g do top = top.Parent end
            if top and not MOB_SKIP[top.Name] then
                do
                    do
                        local m = d.Parent
                        -- story / tutorial enemies only count for the player they were spawned for
                        local owner = m:GetAttribute("TutorialCopOwner") or m:GetAttribute("StoryOwnerUserId") or m:GetAttribute("OwnerUserId")
                        local mine = owner == nil or tonumber(owner) == LP.UserId
                        -- other players' summons ("loss_t0's Jellyfish") and Huber drivers aren't enemies
                        local nm = m.Name
                        -- (but a bounty target that is mine counts, whatever it's called: "Defeat Hubert" spawns a Hubert_)
                        local junk = tonumber(m:GetAttribute("BountyOwnerId")) ~= LP.UserId and (nm:find("'s ", 1, true) or nm:find("^TransportAgent") or nm:find("^Hubert_"))
                        if mine and not junk and m:IsA("Model") and not seen[m] and not Players:GetPlayerFromCharacter(m) and not insideCharacter(m) then
                            seen[m] = true
                            out[#out + 1] = m
                        end
                    end
                end
            end
        end
    end
    npcCache = out
    return out
end

local function candidates()
    local out = {}
    if Cfg.TargetPlayers then
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character and alive(p.Character) and not (Cfg.SkipFriends and isFriend(p)) then
                out[#out + 1] = p.Character
            end
        end
    end
    if Cfg.TargetNPCs then
        for _, m in ipairs(npcs()) do
            if alive(m) then out[#out + 1] = m end
        end
    end
    return out
end

local Locked, currentTargetName
local function pickTarget(range)
    local me = myHRP()
    if not me then return nil end
    if Locked and alive(Locked) then
        if (hrpOf(Locked).Position - me.Position).Magnitude <= range then return Locked end
    end
    local best, score
    for _, m in ipairs(candidates()) do
        local r = hrpOf(m)
        local d = (r.Position - me.Position).Magnitude
        if d <= range then
            local s
            if Cfg.TargetMode == "Lowest HP" then
                s = healthPct(m)
            elseif Cfg.TargetMode == "Mouse" then
                local sp, on = Camera:WorldToViewportPoint(r.Position)
                s = on and (Vector2.new(sp.X, sp.Y) - UIS:GetMouseLocation()).Magnitude or math.huge
            else
                s = d
            end
            if not score or s < score then best, score = m, s end
        end
    end
    return best
end

local function faceTarget(m)
    local me, r = myHRP(), hrpOf(m)
    if not (me and r) then return end
    local look = Vector3.new(r.Position.X, me.Position.Y, r.Position.Z)
    if (look - me.Position).Magnitude > 0.5 then
        me.CFrame = CFrame.lookAt(me.Position, look)
    end
end

-- ═══════════════════════════════ movement helpers ═══════════════════════════════
local tweening = false
-- smooth physics hover: the character is pulled to a point by AlignPosition (and turned by AlignOrientation)
-- instead of being teleported a step every frame, so travel and farm hovering are smooth and don't jitter.
-- Not refreshed for a moment (farm stopped, bind gone) = released automatically, so you never stay stuck floating.
function UI.hoverSet(r, pos, look, maxV)
    if not r then return end
    local att = r:FindFirstChild("SoloHoverAtt")
    if not att then
        att = Instance.new("Attachment")
        att.Name = "SoloHoverAtt"
        att.Parent = r
        local ap = Instance.new("AlignPosition")
        ap.Name = "SoloHoverPos"
        ap.Mode = Enum.PositionAlignmentMode.OneAttachment
        ap.Attachment0 = att
        ap.MaxForce = 1e9
        ap.Responsiveness = 120
        ap.Parent = r
        local ao = Instance.new("AlignOrientation")
        ao.Name = "SoloHoverRot"
        ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
        ao.Attachment0 = att
        ao.MaxTorque = 1e9
        ao.Responsiveness = 120
        ao.Parent = r
    end
    local ap, ao = r:FindFirstChild("SoloHoverPos"), r:FindFirstChild("SoloHoverRot")
    if not (ap and ao) then return end
    ap.Position = pos
    ap.MaxVelocity = maxV or 1e6
    ap.Enabled = true
    -- always hold an orientation (no free spinning): face the target, or stay upright facing where we're going
    if look and (look - pos).Magnitude > 0.05 then
        ao.CFrame = CFrame.lookAt(pos, look)
    else
        local dir = pos - r.Position
        dir = Vector3.new(dir.X, 0, dir.Z)
        if dir.Magnitude < 0.5 then
            local lv = r.CFrame.LookVector
            dir = Vector3.new(lv.X, 0, lv.Z)
        end
        if dir.Magnitude < 0.01 then dir = Vector3.new(0, 0, -1) end
        ao.CFrame = CFrame.lookAt(Vector3.zero, dir.Unit)
    end
    ao.Enabled = true
    r.AssemblyAngularVelocity = Vector3.zero
    local h = r.Parent and r.Parent:FindFirstChildOfClass("Humanoid")
    if h and h.AutoRotate then UI.hoverAutoRotate = true; h.AutoRotate = false end
    UI.hoverAt = os.clock()
    if not UI.hoverWatch then
        UI.hoverWatch = RunService.Heartbeat:Connect(function()
            if UI.hoverAt and os.clock() - UI.hoverAt > 0.3 then UI.hoverClear() end
        end)
    end
end
function UI.hoverClear()
    UI.hoverAt = nil
    local r = myHRP()
    if r then
        for _, n in ipairs({ "SoloHoverPos", "SoloHoverRot", "SoloHoverAtt" }) do
            local x = r:FindFirstChild(n)
            if x then x:Destroy() end
        end
    end
    local h = myHum()
    if h and UI.hoverAutoRotate then h.AutoRotate = true end
    UI.hoverAutoRotate = nil
    -- a flight turns collisions off; if it was cut short (farm switched off mid-trip) turn them back on
    -- here, or you'd drop through the map
    if UI.flightNoclip then
        UI.flightNoclip = nil
        if not Cfg.Noclip then
            local c = char()
            for _, n in ipairs({ "HumanoidRootPart", "Torso", "Head", "UpperTorso", "LowerTorso" }) do
                local p = c and c:FindFirstChild(n)
                if p and p:IsA("BasePart") then p.CanCollide = true end
            end
        end
        if h and h.PlatformStand and not Cfg.Fly then h.PlatformStand = false end
    end
end
local function tpTo(cf)
    local me = myHRP()
    if not me then return end
    if Cfg.TPMode == "Instant" then
        me.CFrame = cf
        return
    end
    tweening = true
    -- one trip at a time: a newer trip takes over, and the older one ends without undoing it
    local trip = {}
    UI.trip = trip
    local from = me.Position
    local dist = (cf.Position - from).Magnitude
    -- preload the destination so the map isn't streaming in under you mid-flight
    if dist > 150 and Workspace.StreamingEnabled then
        task.spawn(function() pcall(LP.RequestStreamAroundAsync, LP, cf.Position, 4) end)
    end
    local t, total = 0, math.max(dist / math.max(UI.tripSpeed or Cfg.TweenSpeed, 10), 0.05)
    local speed = math.max(UI.tripSpeed or Cfg.TweenSpeed, 10)
    UI.tripSpeed = nil
    -- while gliding, the character would keep "falling" / getting up (the jumping-in-place look and the
    -- stutter): hold it in PlatformStand for the trip
    local hum = myHum()
    if hum and not Cfg.Fly then hum.PlatformStand = true end
    -- fly by physics at the travel speed (smooth for you and for everyone watching), through walls
    local limit = total * 1.6 + 1.5
    while t < limit and tweening and UI.trip == trip do
        local dt = RunService.Heartbeat:Wait()
        t += dt
        me = myHRP()
        if not me then break end
        local c = me.Parent
        if c then
            for _, p in ipairs(c:GetChildren()) do
                if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false UI.flightNoclip = true end
            end
        end
        UI.hoverSet(me, cf.Position, nil, speed)
        if (me.Position - cf.Position).Magnitude < 2 then break end
    end
    if UI.trip ~= trip then return end
    UI.hoverClear()
    -- collisions back on (unless Noclip is on)
    if not Cfg.Noclip then
        local c = char()
        for _, n in ipairs({ "HumanoidRootPart", "Torso", "Head", "UpperTorso", "LowerTorso" }) do
            local p = c and c:FindFirstChild(n)
            if p and p:IsA("BasePart") then p.CanCollide = true end
        end
    end
    if tweening and myHRP() then
        local r = myHRP()
        r.AssemblyLinearVelocity = Vector3.zero
        r.CFrame = cf
    end
    -- (not "whatever it was before": after a cancelled trip that was still on, and it stayed on)
    if hum and hum.Parent and not Cfg.Fly then hum.PlatformStand = false end
    tweening = false
end

UI.FARM_KEYS = { StoryFarm = true, BountyFarm = true, BountyHunt = true, MobFarm = true, BossFarm = true, ItemFarm = true,
    GardenFarm = true, CopCarFarm = true, AutoRaid = true, AutoWorldBoss = true, AutoMoneyTruck = true, WorldDrops = true, AutoCollect = true, XPFarm = true }
function UI.farmReset()
    pcall(UI.hoverClear)
    tweening = false
    for _, k in ipairs({ "BountyChase", "BountyPos", "FightPos", "StoryPos", "HuntPos", "RaidPos", "WorldBossPos", "TruckPos", "XPPos", "MobFarmPos",
        "BossFarmPos", "ItemFarmPos", "ParkHold", "CrateHold", "PoolHold", "RaidRoofHold", "RaidDoorHold", "RaidPromptHold" }) do
        stop(k)
    end
    -- keys a cancelled prompt hold / attack may have left pressed
    for _, kc in ipairs({ Enum.KeyCode.H, Enum.KeyCode.G, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.F, Enum.KeyCode.Space }) do
        pcall(function() VIM:SendKeyEvent(false, kc, false, game) end)
    end
    pcall(function() VIM:SendMouseButtonEvent(0, 0, 0, false, game, 0) end)
    local r = myHRP()
    if r then r.Anchored = false end
    local h = myHum()
    if h and not Cfg.Fly then h.PlatformStand = false end
end

-- ═══════════════════════════════ prompts ═══════════════════════════════
-- Zentynal remaps prompt keys (H, G...) and its prompts ignore the executor's
-- fireproximityprompt, so: try that, check Triggered, then hold the prompt's real key
-- (the prompt must be the closest one, which goFire makes sure of by standing on it)
local function firePrompt(p)
    if not (p and p.Parent) then return false end
    local fired = false
    local conn = p.Triggered:Connect(function() fired = true end)
    -- the real key first (what the game's custom prompts listen to), executor helper second
    local key = p.KeyboardKeyCode
    VIM:SendKeyEvent(true, key, false, game)
    local t1 = os.clock()
    while not fired and os.clock() - t1 < p.HoldDuration + 0.35 do task.wait() end
    VIM:SendKeyEvent(false, key, false, game)
    local t2 = os.clock()
    while not fired and os.clock() - t2 < 0.35 do task.wait() end
    if not fired and fireproximityprompt then
        pcall(fireproximityprompt, p, 1, true)
        local t0 = os.clock()
        while not fired and os.clock() - t0 < 0.4 do task.wait() end
    end
    if not fired then
        pcall(function()
            p:InputHoldBegin()
            task.wait(p.HoldDuration + 0.05)
            p:InputHoldEnd()
        end)
        task.wait(0.15)
    end
    conn:Disconnect()
    return fired
end
local function promptPos(p)
    local a = p.Parent
    if a:IsA("Attachment") then return a.WorldPosition end
    if a:IsA("BasePart") then return a.Position end
    local m = a:FindFirstAncestorWhichIsA("Model")
    local ok, cf = pcall(function() return (m or a):GetPivot() end)
    return ok and cf.Position or nil
end
-- every ProximityPrompt in the world, kept live (one full scan at start instead of one per lookup:
-- walking all of Workspace costs ~15 ms and was hitching the farms every second)
local promptSet, promptArr, promptDirty = {}, {}, true
for _, d in ipairs(Workspace:GetDescendants()) do if d:IsA("ProximityPrompt") then promptSet[d] = true end end
local promptAddConn = Workspace.DescendantAdded:Connect(function(d)
    if d:IsA("ProximityPrompt") then promptSet[d] = true promptDirty = true end
end)
local promptRemConn = Workspace.DescendantRemoving:Connect(function(d)
    if promptSet[d] then promptSet[d] = nil promptDirty = true end
end)
local function allPrompts()
    if promptDirty then
        promptDirty = false
        table.clear(promptArr)
        for p in pairs(promptSet) do promptArr[#promptArr + 1] = p end
    end
    return promptArr
end
local function promptsMatching(test)
    local out = {}
    for _, d in ipairs(allPrompts()) do
        if d.Parent and d.Enabled and test(d) then out[#out + 1] = d end
    end
    return out
end
local function promptByAction(action, object)
    local me = myHRP()
    local best, bd
    for _, p in ipairs(promptsMatching(function(p) return p.ActionText == action and (not object or p.ObjectText == object) end)) do
        local pos = promptPos(p)
        if pos and me then
            local d = (pos - me.Position).Magnitude
            if not bd or d < bd then best, bd = p, d end
        end
    end
    return best
end
local function goFire(p)
    local pos = p and promptPos(p)
    if not pos then return false end
    local me = myHRP()
    if me and (pos - me.Position).Magnitude > math.min(p.MaxActivationDistance - 1.5, 4) then
        tpTo(CFrame.new(pos + Vector3.new(0, 2.5, 1.5), pos))
        task.wait(0.35)
    end
    return firePrompt(p)
end

-- ═══════════════════════════════ lists ═══════════════════════════════
local function playerList()
    local t = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then t[#t + 1] = p.Name end
    end
    table.sort(t)
    return t
end
local function charByName(n)
    local p = Players:FindFirstChild(n or "")
    return p and p.Character
end
local function areaList()
    local seen, t = {}, {}
    local f = gameFolder("Areas")
    if f then
        for _, a in ipairs(f:GetChildren()) do
            if not seen[a.Name] then seen[a.Name] = true; t[#t + 1] = a.Name end
        end
    end
    table.sort(t)
    return t
end
local function npcList()
    local seen, t = {}, {}
    local f = gameFolder("NPCs")
    if f then
        for _, n in ipairs(f:GetChildren()) do
            if not seen[n.Name] and n.Name ~= "TutorialJodio" then seen[n.Name] = true; t[#t + 1] = n.Name end
        end
    end
    table.sort(t)
    return t
end

-- ═══════════════════════════════ HOME ═══════════════════════════════
UI.group("MAIN")
local home = UI.page("Home", "Session Overview", "star")

-- ── game data readers ──
local Mods = game:GetService("ReplicatedStorage"):FindFirstChild("Modules")
local QuestMod = Mods and select(2, pcall(require, Mods:FindFirstChild("Quests")))
local BountyMod = Mods and select(2, pcall(require, Mods:FindFirstChild("Bounty")))
if type(QuestMod) ~= "table" then QuestMod = nil end
if type(BountyMod) ~= "table" then BountyMod = nil end

-- STORY: every "Story" quest (incl. sub-quests a chapter spawns mid-way, so they're recognised)
-- STORY_CHAIN: the game's own main-story order (Part9StoryChain) = what counts as a chapter
-- (no new top-level locals here: this chunk sits at Luau's 200-register limit)
local STORY = {}
if QuestMod and QuestMod.Quests then
    for id in pairs(QuestMod.Quests) do
        local ok, c = pcall(QuestMod.GetQuestCategory, id)
        if ok and c == "Story" then STORY[id] = true end
    end
end
local function storyProgress()
    local chain = {}
    if QuestMod and type(QuestMod.Part9StoryChain) == "table" then
        for _, id in ipairs(QuestMod.Part9StoryChain) do chain[id] = true; STORY[id] = true end
    end
    if next(chain) == nil then chain = STORY end
    local done, total = 0, 0
    for _ in pairs(chain) do total += 1 end
    local cq = tostring(dataVal("CompletedQuests", "") or "")
    for q in cq:gmatch("[^,]+") do
        if chain[q] then done += 1 end
    end
    return done, total, chain
end
local function inventory()
    local out = {}
    pcall(function()
        for _, it in ipairs(HttpService:JSONDecode(dataVal("Inventory", "[]"))) do
            local n = it.Name or it.name
            if n then out[n] = (out[n] or 0) + (tonumber(it.Amount or it.Count) or 1) end
        end
    end)
    return out
end
local function arrowCount()
    local n = 0
    for name, c in pairs(inventory()) do
        if name:find("Arrow") then n += c end
    end
    return n
end
local function bountyTier()
    if not BountyMod then return "-" end
    local ok, t = pcall(BountyMod.GetPlayerTier, LP)
    return ok and tostring(t) or "-"
end
local function questName()
    local q = tostring(dataVal("ActiveQuest", "") or "")
    q = q:match("^[^,]+") or ""
    if q == "" then return "None" end
    local def = QuestMod and QuestMod.Quests and QuestMod.Quests[q]
    local title = type(def) == "table" and (def.Title or def.Name or def.DisplayName)
    return title and tostring(title) or (q:gsub("^P9_%w+_", ""):gsub("_", " "))
end

-- ── hero banner: the game's own Roblox page art, crossfading ──
local profileStand, profileStatus
do
    local T, Fn, new = UI.bannerTheme, UI.bannerFonts, UI.new
    local TS = game:GetService("TweenService")
    local ART = { 139046885402621, 127787769130159, 86042003445678 }
    local banner = new("TextButton", { Size = UDim2.new(1, 0, 0, 160), BackgroundColor3 = T.card, BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = -2, ClipsDescendants = true, Parent = home.scroll }, {
        UI.corner(10), UI.stroke(T.line, 0.2),
    })
    local function art(z)
        return new("ImageLabel", { Size = UDim2.fromScale(1.06, 1.06), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Crop, ZIndex = z, Parent = banner }, { UI.corner(10) })
    end
    local back, front = art(1), art(2)
    local shade = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 3, Parent = banner }, { UI.corner(10) })
    new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.45, 0.72), NumberSequenceKeypoint.new(1, 0.08) }), Parent = shade })
    new("ImageLabel", { Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(14, 14), BackgroundColor3 = T.bg, Image = "rbxthumb://type=GameIcon&id=" .. game.GameId .. "&w=150&h=150", ZIndex = 4, Parent = banner }, { UI.corner(9), UI.stroke(T.line, 0.2) })
    UI.text({ Size = UDim2.new(1, -120, 0, 28), Position = UDim2.new(0, 16, 1, -54), Text = "Zentynal", Font = Fn.title, TextSize = 26, TextColor3 = T.text, ZIndex = 4, Parent = banner })
    local sub = UI.text({ Size = UDim2.new(1, -120, 0, 14), Position = UDim2.new(0, 16, 1, -26), Text = UI.FREE and "SOLO HUB FREE" or "SOLO HUB PREMIUM", Font = Fn.mono, TextSize = 10, TextColor3 = T.accent, ZIndex = 4, Parent = banner })
    local dotRow = new("Frame", { AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(120, 8), Position = UDim2.new(1, -14, 1, -18), BackgroundTransparency = 1, ZIndex = 4, Parent = banner }, {
        new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 5) }),
    })
    local dots = {}
    local function buildDots()
        for _, d in ipairs(dots) do d:Destroy() end
        table.clear(dots)
        for i = 1, #ART do
            dots[i] = new("Frame", { Size = UDim2.fromOffset(6, 6), BackgroundColor3 = T.text, BackgroundTransparency = 0.7, BorderSizePixel = 0, LayoutOrder = i, ZIndex = 4, Parent = dotRow }, { UI.corner(3) })
        end
    end
    buildDots()
    local slide = 0
    local function show(i)
        slide = (i - 1) % #ART + 1
        pcall(function()
            back.Image, back.ImageTransparency, back.Size = front.Image, front.ImageTransparency, front.Size
            front.Image, front.ImageTransparency, front.Size = "rbxassetid://" .. ART[slide], 1, UDim2.fromScale(1.06, 1.06)
            TS:Create(front, TweenInfo.new(0.8, Enum.EasingStyle.Sine), { ImageTransparency = 0 }):Play()
            -- slow push-in while the slide is up
            TS:Create(front, TweenInfo.new(6, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1.14, 1.14) }):Play()
            for n, d in ipairs(dots) do
                TS:Create(d, TweenInfo.new(0.25), { BackgroundTransparency = n == slide and 0 or 0.7, BackgroundColor3 = n == slide and T.accent or T.text, Size = UDim2.fromOffset(n == slide and 18 or 6, 6) }):Play()
            end
        end)
    end
    UI.themedBy(function()
        sub.TextColor3 = T.accent
        for n, d in ipairs(dots) do d.BackgroundColor3 = n == slide and T.accent or T.text end
    end)
    local shownAt = 0
    banner.MouseButton1Click:Connect(function()
        shownAt = os.clock()
        show(slide + 1)
    end)
    task.spawn(function()
        pcall(function()
            local d = HttpService:JSONDecode(game:HttpGet("https://games.roblox.com/v2/games/" .. game.GameId .. "/media"))
            local ids, seen = {}, {}
            for _, m in ipairs(d.data or {}) do
                local id = tonumber(m.imageId)
                if id and m.approved ~= false and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
            end
            if #ids >= 2 then ART = ids; buildDots() end
        end)
    end)
    loop("Banner", function()
        while banner.Parent do
            if os.clock() - shownAt >= 5 then
                shownAt = os.clock()
                show(slide + 1)
            end
            task.wait(0.25)
        end
    end)

    -- ── profile card ──
    local card = new("Frame", { Size = UDim2.new(1, 0, 0, 88), BackgroundColor3 = T.card, BorderSizePixel = 0, LayoutOrder = -1, ClipsDescendants = true, Visible = false, Parent = home.scroll }, {
        UI.corner(10), UI.stroke(T.line, 0.2),
    })
    local sweep = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.accent, BorderSizePixel = 0, Parent = card }, { UI.corner(10) })
    new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.78), NumberSequenceKeypoint.new(0.45, 0.97), NumberSequenceKeypoint.new(1, 1) }), Parent = sweep })
    local ring = new("Frame", { Size = UDim2.fromOffset(62, 62), Position = UDim2.fromOffset(13, 13), BackgroundColor3 = T.accent, Parent = card }, { UI.corner(31) })
    local avatar = new("ImageLabel", { Size = UDim2.fromOffset(56, 56), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = T.lift, Image = "", Parent = ring }, { UI.corner(28) })
    UI.text({ Size = UDim2.new(1, -230, 0, 20), Position = UDim2.fromOffset(88, 12), Text = LP.DisplayName, Font = Fn.title, TextSize = 19, TextColor3 = T.text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
    UI.text({ Size = UDim2.new(1, -230, 0, 13), Position = UDim2.fromOffset(88, 33), Text = "@" .. LP.Name, Font = Fn.body, TextSize = 11, TextColor3 = T.dim, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
    local badge = new("Frame", { Size = UDim2.fromOffset(92, 20), Position = UDim2.fromOffset(88, 54), BackgroundColor3 = T.accent, Parent = card }, { UI.corner(10) })
    UI.text({ Size = UDim2.fromOffset(92, 20), Position = UDim2.fromOffset(88, 54), Text = UI.FREE and "FREE" or "PREMIUM", Font = Fn.title, TextSize = 12, TextColor3 = T.ink, TextXAlignment = Enum.TextXAlignment.Center, Parent = card })
    UI.themedBy(function()
        sweep.BackgroundColor3, ring.BackgroundColor3, badge.BackgroundColor3 = T.accent, T.accent, T.accent
    end)
    UI.text({ Size = UDim2.fromOffset(110, 12), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Text = "STAND", Font = Fn.mono, TextSize = 9, TextColor3 = T.mute, TextXAlignment = Enum.TextXAlignment.Right, Parent = card })
    profileStand = UI.text({ Size = UDim2.fromOffset(180, 18), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 24), Text = "-", Font = Fn.title, TextSize = 16, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
    UI.text({ Size = UDim2.fromOffset(110, 12), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 48), Text = "STATUS", Font = Fn.mono, TextSize = 9, TextColor3 = T.mute, TextXAlignment = Enum.TextXAlignment.Right, Parent = card })
    profileStatus = UI.text({ Size = UDim2.fromOffset(200, 16), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 60), Text = "Idle", Font = Fn.mid, TextSize = 12, TextColor3 = T.good, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
    task.spawn(function()
        local ok, img = pcall(Players.GetUserThumbnailAsync, Players, LP.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
        if ok then pcall(function() avatar.Image = img end) end
    end)
end

home:Section("Character")
local tiles = home:Tiles({ "Level", "Coins", "Points", "Arrows", "Damage", "Health", "Ability", "Bounty Tier" })
home:Section("Progress")
local qtiles = home:Tiles({ "Current Quest", "Story Progress" })
home:Section("Session")
local stiles = home:Tiles({ "Session", "Players", "Kills", "Collected" })
local sessionInfo = home:Info("")
home:Section("Quick Start")
-- one-click switches for the main farms; they mirror the real toggles on their tabs
local QUICK = {
    { "Story Farm", "StoryFarm", "plays the main story for you" },
    { "Mob Farm", "MobFarm", "hunts enemies at stand reach" },
    { "Boss Farm", "BossFarm", "fights world-event stand bosses" },
    { "Item Farm", "ItemFarm", "collects arrows and pickups" },
    { "Auto Stat Points", "AutoStats", "spends points as you level" },
    { "Anti-AFK", "AntiAFK", "never get idle-kicked" },
    { "Work Tabbed Out", "TabbedOut", "keep farming when Roblox isn't the focused window" },
}
for _, q in ipairs(QUICK) do
    home:Toggle(q[1], "Q_" .. q[2], q[3], function(on)
        if Cfg[q[2]] ~= on then UI.setToggle(q[2], on) end
    end)
end
loop("QuickSync", function()
    while true do
        for _, q in ipairs(QUICK) do
            local mirror = UI.toggles["Q_" .. q[2]]
            if mirror and Cfg["Q_" .. q[2]] ~= (Cfg[q[2]] == true) then mirror:Set(Cfg[q[2]] == true, true) end
        end
        task.wait(0.5)
    end
end)
home:Info("Attacks are real key taps, so keep the Roblox window focused. <b>RightShift</b> hides the hub.")

local function statusText()
    if Cfg.AutoCombat and currentTargetName then return "Fighting " .. currentTargetName end
    if Cfg.AutoCollect then return "Collecting" end
    if Cfg.AutoCombat then return "Hunting" end
    return "Idle"
end

loop("HomeTiles", function()
    -- each tile updates on its own: one broken reader can't freeze the rest
    local function set(label, fn)
        local ok, v = pcall(fn)
        if label then pcall(function() label.Text = ok and tostring(v) or "-" end) end
    end
    while true do
        set(tiles.Level, function() return dataVal("Level", "-") end)
        set(tiles.Coins, function() return dataVal("Coins", "-") end)
        set(tiles.Points, function() return dataVal("Points", "-") end)
        set(tiles.Arrows, arrowCount)
        set(tiles.Damage, function() return dataVal("Damage", "-") end)
        set(tiles.Health, function() return dataVal("Health", "-") end)
        set(tiles.Ability, function() return dataVal("Ability", "-") end)
        set(tiles["Bounty Tier"], function() return "Tier " .. bountyTier() end)
        set(qtiles["Current Quest"], questName)
        set(qtiles["Story Progress"], function() local d, t = storyProgress() return ("%d / %d"):format(d, t) end)
        set(stiles.Session, function() local s = math.floor(os.clock() - Stats.Start) return ("%02d:%02d:%02d"):format(s // 3600, s // 60 % 60, s % 60) end)
        set(stiles.Players, function() return #Players:GetPlayers() .. " / " .. Players.MaxPlayers end)
        set(stiles.Kills, function() return Stats.Kills end)
        set(stiles.Collected, function() return Stats.Collected end)
        pcall(function() sessionInfo:Set(("M1s <b>%d</b>   ·   Heavies <b>%d</b>   ·   Skills <b>%d</b>"):format(Stats.M1s, Stats.Heavies, Stats.Skills)) end)
        set(profileStand, function() return tostring(standName()) .. "  ·  Lv " .. tostring(dataVal("Level", "?")) end)
        set(profileStatus, statusText)
        pcall(function() UI.setStatus(tostring(standName()) .. "  ·  Lv " .. tostring(dataVal("Level", "?"))) end)
        task.wait(1)
    end
end)

-- ═══════════════════════════════ COMBAT ═══════════════════════════════
local combat = UI.page("Combat", "Auto Combat, Skills & Defense", "swords")

combat:Section("Targeting")
combat:Dropdown("Target Mode", "TargetMode", { "Nearest", "Lowest HP", "Mouse" }, false, "how the next enemy is picked")
combat:Toggle("Target Players", "TargetPlayers", "include other players")
combat:Toggle("Target NPCs", "TargetNPCs", "bounties, Huber and world-event enemies")
combat:Toggle("Skip Friends", "SkipFriends", "never target your Roblox friends")
combat:Slider("Range", "CombatRange", 6, 60, 1, " st", "how close an enemy must be")
local targetInfo = combat:Info("Target: <b>none</b>")

combat:Section("Auto Combat")
local currentTarget
combat:Toggle("Auto Combat", "AutoCombat", "M1 chains + heavies on the target in range", function(on)
    if not on then return stop("AutoCombat") end
    loop("AutoCombat", function()
        local swings = 0
        while Cfg.AutoCombat do
            local t = pickTarget(Cfg.CombatRange)
            currentTarget = t
            if t and not skillActive() then
                if Cfg.FaceTarget then faceTarget(t) end
                swings += 1
                if Cfg.AutoHeavy and swings % math.max(Cfg.HeavyEvery, 1) == 0 then
                    tapKey(Enum.KeyCode.R, 0.06)
                    Stats.Heavies += 1
                else
                    click()
                    Stats.M1s += 1
                end
            end
            task.wait(Cfg.M1Rate)
        end
    end)
end, true)
combat:Slider("Swing Rate", "M1Rate", 0.08, 0.6, 0.01, " s", "delay between swings")
combat:Toggle("Auto Heavy", "AutoHeavy", "slot a heavy (R) into the chain")
combat:Slider("Heavy Every", "HeavyEvery", 2, 8, 1, " hits", "how many swings per heavy")
combat:Toggle("Face Target", "FaceTarget", "turn toward the target while attacking")

combat:Section("Stand Skills")
combat:Toggle("Auto Skills", "AutoSkills", "fire stand moves the moment they come off cooldown", function(on)
    if not on then return stop("AutoSkills") end
    loop("AutoSkills", function()
        while Cfg.AutoSkills do
            local t = pickTarget(Cfg.CombatRange + 6)
            if t and standOut() then
                if Cfg.FaceTarget then faceTarget(t) end
                useReadySkill()
            end
            task.wait(Cfg.SkillDelay)
        end
    end)
end, true)
for i = 1, 4 do
    combat:Toggle("Use Slot " .. i, "UseSlot" .. i, slotSkill(i) or "empty slot")
end
combat:Slider("Skill Delay", "SkillDelay", 0.15, 2, 0.05, " s", "pause between skill checks")
combat:Toggle("Auto Summon", "AutoSummon", "bring your stand out whenever it is away", function(on)
    if not on then return stop("AutoSummon") end
    loop("AutoSummon", function()
        while Cfg.AutoSummon do
            if alive(char()) and not standOut() and not skillActive() then
                tapKey(Enum.KeyCode.E, 0.06)
                task.wait(1.5)
            end
            task.wait(0.5)
        end
    end)
end, true)

combat:Section("Defense")
local blocking = false
local function setBlock(on)
    if on == blocking then return end
    blocking = on
    holdKey(Enum.KeyCode.F, on)
end
combat:Toggle("Block When Low", "AutoBlock", "hold block while your HP is under the slider", function(on)
    if not on then stop("AutoBlock"); return setBlock(false) end
    loop("AutoBlock", function()
        while Cfg.AutoBlock do
            local low = healthPct(char()) < Cfg.BlockHP
            local near = pickTarget(Cfg.CombatRange) ~= nil
            setBlock(low and near)
            task.wait(0.1)
        end
        setBlock(false)
    end)
end, true)
combat:Slider("Block Under", "BlockHP", 10, 90, 5, "%", "HP percent that starts blocking")

combat:Section("Positioning")
combat:Toggle("Stick To Target", "StickTarget", "stay glued to the target (works with Auto Combat)", function(on)
    if not on then return stop("StickTarget") end
    bind("StickTarget", RunService.Heartbeat, function()
        local t = currentTarget or pickTarget(Cfg.CombatRange * 4)
        local me, r = myHRP(), hrpOf(t)
        if not (me and r and alive(t)) then return end
        local off
        if Cfg.StickMode == "Above" then
            off = CFrame.new(0, Cfg.StickDistance + 2, 0)
        elseif Cfg.StickMode == "Front" then
            off = CFrame.new(0, Cfg.StickHeight, -Cfg.StickDistance)
        else
            off = CFrame.new(0, Cfg.StickHeight, Cfg.StickDistance)
        end
        local pos = (r.CFrame * off).Position
        me.AssemblyLinearVelocity = Vector3.zero
        me.CFrame = CFrame.lookAt(pos, Vector3.new(r.Position.X, pos.Y, r.Position.Z))
    end)
end, true)
combat:Dropdown("Stick Mode", "StickMode", { "Behind", "Front", "Above" }, false, "where to stand relative to the target")
combat:Slider("Stick Distance", "StickDistance", 2, 12, 0.5, " st", "gap between you and the target")
combat:Slider("Stick Height", "StickHeight", -4, 8, 0.5, " st", "vertical offset")

-- live target readout + kill counter
loop("TargetInfo", function()
    local lastT, lastAlive
    while true do
        pcall(function()
            local t = currentTarget
            if t and t.Parent then
                local plr = Players:GetPlayerFromCharacter(t)
                local nm = plr and plr.DisplayName or t.Name
                currentTargetName = nm
                local st = t:GetAttribute("StandAltName")
                targetInfo:Set(("Target: <b>%s</b>%s   ·   %d%% HP"):format(nm, st and ("  [" .. st .. "]") or "", math.floor(healthPct(t))))
                local a = alive(t)
                if lastT == t and lastAlive and not a then Stats.Kills += 1 end
                lastT, lastAlive = t, a
            else
                currentTargetName = nil
                targetInfo:Set("Target: <b>none</b>")
            end
        end)
        task.wait(0.25)
    end
end)

-- ═══════════════════════════════ FARM ═══════════════════════════════
-- (Auto Farm sits under MAIN)
local farm = UI.page("Auto Farm", "Pickups, Garden & Prompts", "pin")

farm:Section("Auto Collect")
local cooled = {}
local function collectActions()
    local a = {}
    if Cfg.CollectPickUp then a["Pick Up"] = true end
    if Cfg.CollectSand then a["Search the sand"] = true end
    if Cfg.CollectSupplies then a["Uncover supplies"] = true end
    if Cfg.CollectHarvest then a["Harvest fruit"] = true end
    if Cfg.CollectPlant then a["Plant a seed"] = true end
    return a
end
farm:Toggle("Auto Collect", "AutoCollect", "travel to and grab every enabled pickup in range", function(on)
    if not on then tweening = false; return stop("AutoCollect") end
    loop("AutoCollect", function()
        while Cfg.AutoCollect do
            local acts, me = collectActions(), myHRP()
            local best, bd
            if me then
                for _, p in ipairs(promptsMatching(function(p) return acts[p.ActionText] and not (cooled[p] and os.clock() < cooled[p]) end)) do
                    local pos = promptPos(p)
                    if pos then
                        local d = (pos - me.Position).Magnitude
                        if d <= Cfg.CollectRange and (not bd or d < bd) then best, bd = p, d end
                    end
                end
            end
            if best then
                cooled[best] = os.clock() + 12
                if goFire(best) then Stats.Collected += 1 end
                task.wait(0.6)
            else
                task.wait(1)
            end
        end
    end)
end, true)
farm:Slider("Collect Range", "CollectRange", 50, 3000, 50, " st", "how far to travel for a pickup")
farm:Toggle("Items (Pick Up)", "CollectPickUp", "arrows and loose items")
farm:Toggle("Beach Finds", "CollectSand", "\"Search the sand\" spots")
farm:Toggle("Buried Supplies", "CollectSupplies", "\"Uncover supplies\" seed caches")

farm:Section("Gardening")
farm:Toggle("Harvest Fruit", "CollectHarvest", "pick ripe plants (uses Auto Collect)")
farm:Toggle("Plant Seeds", "CollectPlant", "replant empty pots (uses Auto Collect)")
farm:Button("Sell Produce", "go to Big Chop's crate and sell", "Sell", function()
    local p = promptByAction("Sell", "Big Chop's crate")
    if not goFire(p) then UI.notify("Garden", "Big Chop's crate isn't loaded") end
end)
farm:Button("Big Chop Shop", "open Big Chop's shop", "Shop", function()
    local p = promptByAction("Shop", "Big Chop")
    if not goFire(p) then UI.notify("Garden", "Big Chop isn't loaded") end
end)

farm:Section("Prompts")
local promptBackup = {}
local function tunePrompt(p)
    if not p:IsA("ProximityPrompt") then return end
    if not promptBackup[p] then promptBackup[p] = { p.HoldDuration, p.MaxActivationDistance } end
    if Cfg.InstantPrompts then p.HoldDuration = 0 end
    if Cfg.LongPrompts then p.MaxActivationDistance = promptBackup[p][2] * 2.5 end
end
local function retunePrompts()
    for p, b in pairs(promptBackup) do
        if p.Parent then p.HoldDuration, p.MaxActivationDistance = b[1], b[2] end
    end
    promptBackup = {}
    if Cfg.InstantPrompts or Cfg.LongPrompts then
        for _, d in ipairs(Workspace:GetDescendants()) do tunePrompt(d) end
        bind("PromptWatch", Workspace.DescendantAdded, tunePrompt)
    else
        stop("PromptWatch")
    end
end
farm:Toggle("Instant Prompts", "InstantPrompts", "no more holding E on anything", retunePrompts)
farm:Toggle("Long Reach Prompts", "LongPrompts", "use prompts from 2.5x further away", retunePrompts)

-- ═══════════════════════════════ PLAYER ═══════════════════════════════
UI.group("PLAYER")
local player = UI.page("Player", "Speed, Fly & Movement", "up")

player:Section("Speed")
player:Toggle("WalkSpeed", "WalkSpeed", "hold your speed at the slider value", function(on)
    if not on then
        stop("WalkSpeed")
        local h = myHum()
        if h then h.WalkSpeed = dataVal("DefaultSpeed", 16) end
        return
    end
    bind("WalkSpeed", RunService.Heartbeat, function()
        local h = myHum()
        if h and h.WalkSpeed ~= Cfg.WalkSpeedValue and h.WalkSpeed > 0 then h.WalkSpeed = Cfg.WalkSpeedValue end
    end)
end, true)
player:Slider("Speed", "WalkSpeedValue", 16, 150, 1, "", "walk speed")
player:Toggle("Jump Boost", "JumpBoost", "jump higher", function(on)
    if not on then
        stop("JumpBoost")
        local h = myHum()
        if h then h.JumpPower = dataVal("DefaultJump", 50) end
        return
    end
    bind("JumpBoost", RunService.Heartbeat, function()
        local h = myHum()
        if h then h.UseJumpPower = true; if h.JumpPower ~= Cfg.JumpValue then h.JumpPower = Cfg.JumpValue end end
    end)
end, true)
player:Slider("Jump Power", "JumpValue", 50, 250, 5, "", "jump height")
player:Toggle("Infinite Jump", "InfJump", "jump again in mid-air", function(on)
    if not on then return stop("InfJump") end
    bind("InfJump", UIS.JumpRequest, function()
        local h = myHum()
        if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end)
end, true)

player:Section("Fly & Noclip")
local flyBV, flyBG
local function stopFly()
    stop("Fly")
    if flyBV then flyBV:Destroy(); flyBV = nil end
    if flyBG then flyBG:Destroy(); flyBG = nil end
    local h = myHum()
    if h then h.PlatformStand = false end
end
local function startFly()
    stopFly()
    local r, h = myHRP(), myHum()
    if not (r and h) then return end
    flyBV = Instance.new("BodyVelocity")
    flyBV.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    flyBV.Velocity = Vector3.zero
    flyBV.Parent = r
    flyBG = Instance.new("BodyGyro")
    flyBG.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
    flyBG.P = 9e4
    flyBG.CFrame = r.CFrame
    flyBG.Parent = r
    h.PlatformStand = true
    bind("Fly", RunService.RenderStepped, function()
        if not (flyBV and flyBV.Parent) then return end
        local cf, dir = Camera.CFrame, Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then dir += cf.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= cf.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cf.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cf.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
        if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.yAxis end
        flyBV.Velocity = dir.Magnitude > 0 and dir.Unit * Cfg.FlySpeed or Vector3.zero
        flyBG.CFrame = cf
    end)
end
player:Toggle("Fly", "Fly", "WASD, Space up, LeftShift down", function(on)
    if on then startFly() else stopFly() end
end, true)
player:Slider("Fly Speed", "FlySpeed", 20, 300, 5, "", "fly speed")
player:Toggle("Noclip", "Noclip", "walk through walls", function(on)
    if not on then
        stop("Noclip")
        -- give the body its collision back (not just the root), so walking works again
        local c = char()
        for _, n in ipairs({ "HumanoidRootPart", "Torso", "Head", "UpperTorso", "LowerTorso" }) do
            local p = c and c:FindFirstChild(n)
            if p and p:IsA("BasePart") then p.CanCollide = true end
        end
        return
    end
    bind("Noclip", RunService.Stepped, function()
        local c = char()
        if not c then return end
        for _, p in ipairs(c:GetChildren()) do
            if p:IsA("BasePart") then p.CanCollide = false end
        end
    end)
end, true)

-- ═══════════════════════════════ TELEPORT ═══════════════════════════════
local tp = UI.page("Teleport", "Areas, NPCs & Players", "pin")

tp:Section("Travel")
tp:Dropdown("Travel Mode", "TPMode", { "Tween", "Instant" }, false, "tween is slower but far safer")
tp:Slider("Tween Speed", "TweenSpeed", 40, 400, 10, " st/s", "how fast tween travel moves")
tp:Button("Stop Travel", "cancel a tween in progress", "Stop", function() tweening = false end)

tp:Section("Areas")
tp:Dropdown("Area", "PickedArea", areaList, false, "every named zone on the island")
tp:Button("Go To Area", "travel to the picked area", "Go", function()
    local f = gameFolder("Areas")
    local a = f and f:FindFirstChild(Cfg.PickedArea or "")
    if not a then return UI.notify("Teleport", "Pick an area first") end
    tpTo(CFrame.new(a.Position + Vector3.new(0, 4, 0)))
end)

tp:Section("NPCs")
tp:Dropdown("NPC", "PickedNPC", npcList, false, "quest givers, shops and clerks")
tp:Button("Go To NPC", "travel to the picked NPC", "Go", function()
    local f = gameFolder("NPCs")
    local n = f and f:FindFirstChild(Cfg.PickedNPC or "")
    if not n then return UI.notify("Teleport", "Pick an NPC first") end
    local ok, cf = pcall(n.GetPivot, n)
    if ok then tpTo(cf * CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0)) end
end)

tp:Section("Players")
tp:Dropdown("Player", "PickedPlayer", playerList, false, "pick a player for the buttons below")
tp:Button("Go To Player", "travel next to the picked player", "Go", function()
    local c = charByName(Cfg.PickedPlayer)
    if c and hrpOf(c) then tpTo(hrpOf(c).CFrame * CFrame.new(0, 0, 4)) else UI.notify("Teleport", "Pick a player first") end
end)
tp:Button("Lock Target", "make the picked player your combat target", "Lock", function()
    Locked = charByName(Cfg.PickedPlayer)
    UI.notify("Target", Locked and ("Locked " .. Locked.Name) or "Pick a player first")
end)
tp:Button("Clear Lock", "go back to automatic targeting", "Clear", function()
    Locked = nil
    UI.notify("Target", "Lock cleared")
end)
tp:Toggle("Spectate", "Spectate", "watch the picked player", function(on)
    if not on then
        stop("Spectate")
        local h = myHum()
        if h then Camera.CameraSubject = h end
        return
    end
    bind("Spectate", RunService.RenderStepped, function()
        local h = humOf(charByName(Cfg.PickedPlayer))
        if h and Camera.CameraSubject ~= h then Camera.CameraSubject = h end
    end)
end, true)

tp:Section("Waypoint")
local savedCF
tp:Button("Save Position", "remember where you're standing", "Save", function()
    local r = myHRP()
    if r then savedCF = r.CFrame; UI.notify("Waypoint", "Saved") end
end)
tp:Button("Return", "go back to the saved position", "Return", function()
    if savedCF then tpTo(savedCF) else UI.notify("Waypoint", "Nothing saved yet") end
end)
tp:Toggle("Ctrl + Click TP", "ClickTP", "hold LeftControl and click to blink there", function(on)
    if not on then return stop("ClickTP") end
    bind("ClickTP", Mouse.Button1Down, function()
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) and Mouse.Hit then
            local r = myHRP()
            if r then r.CFrame = CFrame.new(Mouse.Hit.Position + Vector3.new(0, 3, 0)) * r.CFrame.Rotation end
        end
    end)
end)

-- ═══════════════════════════════ VISUALS ═══════════════════════════════
local vis = UI.page("Visuals", "ESP & World", "eye")

local espRoot = Instance.new("Folder")
espRoot.Name = "SoloESP"
espRoot.Parent = UI.screen.Parent
local ESP = {}
local function clearESP()
    for _, e in pairs(ESP) do pcall(function() e.hl:Destroy(); e.bb:Destroy() end) end
    ESP = {}
end
local function espFor(m)
    local e = ESP[m]
    if e then return e end
    local hl = Instance.new("Highlight")
    hl.FillTransparency = 0.75
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = m
    hl.Parent = espRoot
    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.fromOffset(200, 44)
    bb.StudsOffset = Vector3.new(0, 3.4, 0)
    bb.AlwaysOnTop = true
    bb.Adornee = m:FindFirstChild("Head") or hrpOf(m)
    bb.Parent = espRoot
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.BuilderSansBold
    lbl.TextSize = 13
    lbl.TextStrokeTransparency = 0.4
    lbl.RichText = true
    lbl.Parent = bb
    e = { hl = hl, bb = bb, lbl = lbl }
    ESP[m] = e
    return e
end
vis:Section("Player ESP")
vis:Toggle("ESP", "ESP", "see players through walls", function(on)
    if not on then stop("ESP"); return clearESP() end
    loop("ESP", function()
        while Cfg.ESP do
            local me, seen = myHRP(), {}
            for _, p in ipairs(Players:GetPlayers()) do
                local c = p.Character
                if p ~= LP and c and alive(c) and me then
                    local d = (hrpOf(c).Position - me.Position).Magnitude
                    if d <= Cfg.ESPRange then
                        seen[c] = true
                        local e = espFor(c)
                        local col = UI.theme.accent
                        if isFriend(p) then col = Color3.fromRGB(125, 226, 150) end
                        e.hl.Enabled = Cfg.ESPChams
                        e.hl.FillColor, e.hl.OutlineColor = col, col
                        local lines = {}
                        if Cfg.ESPName then lines[#lines + 1] = p.DisplayName .. ("  <font color='#aaaaaa'>[%dm]</font>"):format(d) end
                        local info = {}
                        local st = c:GetAttribute("StandAltName")
                        if Cfg.ESPStand and st then info[#info + 1] = st end
                        if Cfg.ESPHealth then info[#info + 1] = math.floor(healthPct(c)) .. "%" end
                        if #info > 0 then lines[#lines + 1] = "<font size='11'>" .. table.concat(info, "  ·  ") .. "</font>" end
                        e.lbl.Text = table.concat(lines, "\n")
                        e.lbl.TextColor3 = col
                        e.bb.Enabled = #lines > 0
                    end
                end
            end
            for m, e in pairs(ESP) do
                if not seen[m] then pcall(function() e.hl:Destroy(); e.bb:Destroy() end); ESP[m] = nil end
            end
            task.wait(0.2)
        end
        clearESP()
    end)
end, true)
vis:Toggle("Chams", "ESPChams", "glow outline on players")
vis:Toggle("Names", "ESPName", "name and distance")
vis:Toggle("Stand", "ESPStand", "which stand they use")
vis:Toggle("Health", "ESPHealth", "health percent")
vis:Slider("ESP Range", "ESPRange", 100, 5000, 50, " st", "max distance to draw")

vis:Section("World")
local lightBackup = { Brightness = Lighting.Brightness, GlobalShadows = Lighting.GlobalShadows, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, FogEnd = Lighting.FogEnd }
vis:Toggle("Fullbright", "Fullbright", "light up everything", function(on)
    if not on then
        stop("Fullbright")
        for k, v in pairs(lightBackup) do if k ~= "FogEnd" then Lighting[k] = v end end
        return
    end
    bind("Fullbright", RunService.RenderStepped, function()
        Lighting.Brightness = Cfg.Brightness or 2
        Lighting.GlobalShadows = false
        Lighting.Ambient = Color3.new(1, 1, 1)
        Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
    end)
end, true)
vis:Toggle("No Fog", "NoFog", "clear fog and atmosphere haze", function(on)
    if not on then stop("NoFog"); Lighting.FogEnd = lightBackup.FogEnd; return end
    bind("NoFog", RunService.RenderStepped, function()
        Lighting.FogEnd = 1e9
        local a = Lighting:FindFirstChildOfClass("Atmosphere")
        if a then a.Density = 0 end
    end)
end)
vis:Toggle("Custom FOV", "CustomFOV", "widen your camera", function(on)
    if not on then stop("CustomFOV"); Camera.FieldOfView = 70; return end
    bind("CustomFOV", RunService.RenderStepped, function() Camera.FieldOfView = Cfg.FOVValue end)
end)
vis:Slider("FOV", "FOVValue", 50, 120, 1, "°", "field of view")
vis:Toggle("Lock Time", "LockTime", "freeze the time of day", function(on)
    if not on then return stop("LockTime") end
    bind("LockTime", RunService.RenderStepped, function() Lighting.ClockTime = Cfg.ClockValue end)
end)
vis:Slider("Time", "ClockValue", 0, 24, 0.5, "h", "hour to lock to")

-- ═══════════════════════════════ SETTINGS ═══════════════════════════════
-- ═══════════════════════════════════════════════════════════════════════
--                        EXTENDED FEATURE SET
-- ═══════════════════════════════════════════════════════════════════════
local Remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes", 10)
local function remote(name) return Remotes and Remotes:FindFirstChild(name) end
local Webhook -- forward declared, filled in on the Webhook page

-- quest NPCs only exist on your client when you're near them (streaming), so looking one up by name from across the
-- map finds nothing. Known spots (recorded live 2026-12-02, and learned as you play): fly there and let it load.
UI.npcBook = {
    ["Angelo"] = { 167, 17.9, 1251 },
    ["Big Chop"] = { -1760, 31.4, 805 },
    ["Billy"] = { -1418, 19.8, 1918 },
    ["Bobby"] = { -289, 18.1, 571 },
    ["Bricky"] = { -2971, 66.5, 985 },
    ["Charming Man"] = { -1142, 19.5, 1134 },
    ["Congressman"] = { -1406, 20.2, 1902 },
    ["Darby"] = { -1027, 19.6, 2256 },
    ["Diamotch Clerk"] = { -869, 20, 866 },
    ["Dockhand Noe"] = { -394, 12.3, 2750 },
    ["Dockhand Sal"] = { -1153, 19, 2574 },
    ["Dockhand Tomas"] = { -2566, 13.1, 3375 },
    ["Donatello"] = { -527, 19.4, 1995 },
    ["Dragona"] = { -1147, 19.7, 1131 },
    ["Homeless Magician (Giver)"] = { -210, 19, 1019 },
    ["Hospital Nurse"] = { -1417, 20.2, 1798 },
    ["Howler"] = { -2587, 13.2, 3351 },
    ["Jodio"] = { -1147, 19.5, 1126 },
    ["Key West"] = { -2780, 112.2, 3616 },
    ["Land Registry Clerk"] = { -832, 20.2, 1171 },
    ["Lazy Landscaper"] = { -537, 12.3, 2732 },
    ["Lenny"] = { -519, 20.6, 1249 },
    ["Lettuce Trader"] = { -294, 19.5, 1492 },
    ["Lisa Lisa"] = { -2628, 669.6, 1204 },
    ["Major Tom"] = { -962, 20.7, 1762 },
    ["Meryl Mei Qi"] = { -1313, 20, 839 },
    ["Museum Receptionist"] = { -876, 21, 1765 },
    ["Paco"] = { -1147, 19.7, 1122 },
    ["Petyr"] = { -220, 19.8, 1688 },
    ["Shady Guy"] = { -1022, 19.7, 2151 },
    ["Turkey Elder"] = { -563, 20.1, 1243 },
    ["TutorialJodio"] = { -378, 19.5, 2227 },
    ["Usagi"] = { -1147, 19.7, 1117 },
}
pcall(function()
    for k, v in pairs(HttpService:JSONDecode(readfile("Solo/StandOut/_npcs.json"))) do UI.npcBook[k] = v end
end)
function UI.findNPC(name, go)
    local f = gameFolder("NPCs")
    local function loaded()
        local m = f and f:FindFirstChild(name)
        return m and m:FindFirstChild("HumanoidRootPart") and m or nil
    end
    local m = loaded()
    if m or not go then return m end
    local p = UI.npcBook[name]
    if not p then return nil end
    local pos = Vector3.new(p[1], p[2], p[3])
    tpTo(CFrame.new(pos + Vector3.new(0, 4, 8)))
    local t0 = os.clock()
    repeat task.wait(0.25) m = loaded() until m or os.clock() - t0 > 6
    return m
end
loop("NpcBook", function()
    while true do
        local new = false
        local f = gameFolder("NPCs")
        for _, m in ipairs(f and f:GetChildren() or {}) do
            local r = m:FindFirstChild("HumanoidRootPart")
            if r and not UI.npcBook[m.Name] then
                UI.npcBook[m.Name] = { math.floor(r.Position.X), math.floor(r.Position.Y), math.floor(r.Position.Z) }
                new = true
            end
        end
        if new then pcall(function() writefile("Solo/StandOut/_npcs.json", HttpService:JSONEncode(UI.npcBook)) end) end
        task.wait(5)
    end
end)

-- every Humanoid model in the world that isn't a player or a friendly quest NPC
-- shares the Combat scanner; mobAt = 0 forces a fresh scan
local mobAt = 0
local function allMobs()
    if mobAt == 0 then npcAt = 0; mobAt = 1 end
    return npcs()
end
-- "Seal_8623" / "Seal_1203" are the same enemy type: group by the game's Config name
local function mobKind(m)
    local c = m:GetAttribute("Config")
    if type(c) == "string" and c ~= "" then return c end
    return (m.Name:gsub("_%d+$", ""))
end
local function mobNames()
    local seen, t = {}, { "Any Enemy" }
    for _, m in ipairs(allMobs()) do
        local k = mobKind(m)
        if not seen[k] then seen[k] = true; t[#t + 1] = k end
    end
    return t
end

local BOSS_NAMES = { "Jotaro", "DIO", "Dio", "Rohan", "Bobby Jean", "Bobby" }
local function isBoss(m)
    local f = m:FindFirstAncestor("WorldEventSites") or m:FindFirstAncestor("WorldEventDrops")
    if f then return true end
    if m:GetAttribute("BossNPC") or m:GetAttribute("Boss") or m:GetAttribute("WorldEvent") then return true end
    local cfg = m:GetAttribute("Config")
    if type(cfg) == "string" then
        for _, n in ipairs(BOSS_NAMES) do if cfg:find(n, 1, true) then return true end end
    end
    for _, n in ipairs(BOSS_NAMES) do
        if m.Name:find(n, 1, true) then return true end
    end
    return false
end
local function bossList()
    local t = {}
    for _, m in ipairs(allMobs()) do
        if alive(m) and isBoss(m) then t[#t + 1] = m end
    end
    return t
end

-- ── shared farm engine (Mobs / Bosses) ──
local farmDefaults = {
    FarmPosition = "Above", AboveHeight = 6, AboveLean = 0, OverheadGap = 3, FarmDistance = 5, FarmX = 0, FarmY = 0, FarmZ = 0,
    FarmSummon = true, FarmSkills = true, FarmSkillGap = 1.2,
    MobPick = "Any Enemy", MobRadius = 1500, BackOffHP = 30, ResumeHP = 75, BackOffLow = true,
    BossPick = "Any Boss", BossHop = false,
    InstaHP = 15, InstaRange = 40, InstaOwned = true, InstaOnce = true,
}
for k, v in pairs(farmDefaults) do if rawget(Cfg, k) == nil then Cfg[k] = v end end

local function farmOffset()
    local d = Cfg.FarmDistance
    local base
    if Cfg.FarmPosition == "Above" then base = CFrame.new(0, d, 0)
    elseif Cfg.FarmPosition == "Below" then base = CFrame.new(0, -d, 0)
    elseif Cfg.FarmPosition == "In Front" then base = CFrame.new(0, 0, -d)
    else base = CFrame.new(0, 0, d) end
    return base * CFrame.new(Cfg.FarmX, Cfg.FarmY, Cfg.FarmZ)
end

local farmState = { target = nil, retreating = false, mode = nil }
local retreatSpot
local function retreatCF()
    if retreatSpot then return retreatSpot end
    local r = myHRP()
    return r and (r.CFrame + Vector3.new(0, 250, 0))
end
-- sit still at cf every frame (no falling and snapping back) until done() or timeout
local function parkAt(cf, done, timeout)
    if not cf then return end
    local t0 = os.clock()
    bind("ParkHold", RunService.Heartbeat, function()
        local r = myHRP()
        if r then r.AssemblyLinearVelocity = Vector3.zero; r.AssemblyAngularVelocity = Vector3.zero; r.CFrame = cf end
    end)
    repeat task.wait(0.15) until done() or os.clock() - t0 > (timeout or 60)
    stop("ParkHold")
end

-- mobs that are knocked down / invulnerable get skipped for a few seconds so the farm
-- never stands still punching something that can't take damage
local skipUntil = setmetatable({}, { __mode = "k" })
local function skippable(m) return skipUntil[m] and os.clock() < skipUntil[m] end

-- one fight, shared by Mob Farm, Boss Farm and the Story farm.
-- Zentynal keeps enemies at ~1 HP until a heavy lands, so the last hits are heavies.
local FLAT = Vector3.new(1, 0, 1)
local function flatUnit(v)
    v = v * FLAT
    return v.Magnitude > 1e-3 and v.Unit or Vector3.new(0, 0, 1)
end
-- smooth follow: you hold one side of the enemy and glide there. The side only drifts
-- slowly toward "behind"/"in front", so a spinning mob (or its stand) never whips you around
-- stand spacing: your stand punches ~7 studs out in front of you (measured live), while
-- normal mobs only reach ~4-5. Hovering at ~6.5 lets the stand hit while they whiff.
local evadeUntil = 0
for k, v in pairs({ StandSpacing = true, StandDistance = 6.5, EvadeOnHit = true }) do
    if rawget(Cfg, k) == nil then Cfg[k] = v end
end
local function fightDistance()
    local d = (Cfg.StandSpacing and standOut()) and Cfg.StandDistance or Cfg.FarmDistance
    if Cfg.EvadeOnHit and os.clock() < evadeUntil then d = math.max(d, 10) end
    return d
end
local function followTarget(t, posKey)
    local m0, r0 = hrpOf(t), myHRP()
    if not (m0 and r0) then return end
    -- far away: travel there first instead of snapping across the map
    if (m0.Position - r0.Position).Magnitude > 80 then
        tpTo(CFrame.new(m0.Position + flatUnit(r0.Position - m0.Position) * Cfg.FarmDistance + Vector3.new(0, 2, 0)))
    end
    local side
    -- hover height follows the enemy: short mobs (seals) get a low hover so the stand still reaches
    local okSize, size = pcall(function() return t:GetExtentsSize() end)
    local tall = okSize and size.Y or 5
    local aboveH = math.clamp(tall * 0.9 + 1, 3.5, Cfg.AboveHeight or 6)
    local mode = Cfg.FarmPosition
    if mode == "In Front" then side = flatUnit(m0.CFrame.LookVector)
    elseif mode == "Behind" then side = flatUnit(-m0.CFrame.LookVector)
    else side = flatUnit((myHRP() or r0).Position - m0.Position) end
    local holdCF
    bind(posKey, RunService.Heartbeat, function(dt)
        local r, m = myHRP(), hrpOf(t)
        if not r then return end
        if not (m and alive(t)) then
            -- target just died / despawned: stay put in the air instead of dropping,
            -- the farm picks the next one and this hold gets replaced
            holdCF = holdCF or r.CFrame
            UI.hoverSet(r, holdCF.Position, holdCF.Position + holdCF.LookVector)
            return
        end
        holdCF = nil
        local mpos = m.Position
        local want = side
        if mode == "Behind" then want = flatUnit(-m.CFrame.LookVector)
        elseif mode == "In Front" then want = flatUnit(m.CFrame.LookVector) end
        side = flatUnit(side:Lerp(want, math.clamp(dt * 1.5, 0, 1)))
        local d = fightDistance()
        local right = side:Cross(Vector3.yAxis)
        local desired
        if mode == "Above" then
            -- right over the head: measured from the mob's actual head, dead centre unless a lean is set
            local head = t:FindFirstChild("Head")
            local top = head and head:IsA("BasePart") and (head.Position.Y + head.Size.Y / 2) or (mpos.Y + aboveH - 1.5)
            desired = Vector3.new(mpos.X, top + (Cfg.OverheadGap or 3), mpos.Z) + side * (Cfg.AboveLean or 0)
        elseif mode == "Below" then desired = mpos - Vector3.new(0, d, 0)
        else desired = mpos + side * d end
        desired += right * Cfg.FarmX + Vector3.new(0, Cfg.FarmY, 0) + side * Cfg.FarmZ
        -- physics hover (smooth, no per-frame teleport jitter); a big jump (enemy teleported) snaps once
        if (desired - r.Position).Magnitude > 60 then r.CFrame = CFrame.new(desired) end
        -- above / below: tilt to face the enemy so the stand swings down (or up) at it
        local look = (mode == "Above" or mode == "Below") and mpos or Vector3.new(mpos.X, desired.Y, mpos.Z)
        UI.hoverSet(r, desired, look)
    end)
end

local function fightMob(t, keepGoing, posKey)
    posKey = posKey or "FightPos"
    followTarget(t, posKey)
    local h = humOf(t)
    local lastHP, lastDrop = h and h.Health or 0, os.clock()
    local swings, lastSkill, lastHeavy = 0, 0, 0
    -- getting hit: hop back out of its reach for a moment, then glide back in
    local myHum0 = myHum()
    local myLast = myHum0 and myHum0.Health or 0
    local hitConn = myHum0 and myHum0.HealthChanged:Connect(function(hp)
        if hp < myLast - 0.5 then evadeUntil = os.clock() + 0.9 end
        myLast = hp
    end)
    while keepGoing() and alive(t) and alive(char()) do
        if Cfg.FarmSummon and not standOut() and not skillActive() then
            tapKey(Enum.KeyCode.E, 0.06)
            task.wait(0.7)
        end
        local hp = h.Health
        if hp < lastHP - 0.01 then lastDrop = os.clock() end
        lastHP = hp
        local finishing = hp <= math.max(2, h.MaxHealth * 0.04)
        -- hits stopped landing: it's blocking, so break the guard with heavies and skills
        local guardBreak = not finishing and os.clock() - lastDrop > 1.4
        if not skillActive() then
            if guardBreak then
                if standOut() and os.clock() - lastSkill >= 0.8 and useReadySkill() then
                    lastSkill = os.clock()
                elseif os.clock() - lastHeavy > 0.6 then
                    tapKey(Enum.KeyCode.R, 0.06)
                    lastHeavy = os.clock()
                    Stats.Heavies += 1
                else
                    click(); Stats.M1s += 1
                end
            elseif finishing then
                if os.clock() - lastHeavy > 0.55 then
                    tapKey(Enum.KeyCode.R, 0.06)
                    lastHeavy = os.clock()
                    Stats.Heavies += 1
                else
                    click(); Stats.M1s += 1
                end
            else
                if Cfg.FarmSkills and standOut() and os.clock() - lastSkill >= Cfg.FarmSkillGap and useReadySkill() then
                    lastSkill = os.clock()
                else
                    swings += 1
                    if swings % math.max(Cfg.HeavyEvery or 4, 2) == 0 then
                        tapKey(Enum.KeyCode.R, 0.06)
                        lastHeavy = os.clock()
                        Stats.Heavies += 1
                    else
                        click(); Stats.M1s += 1
                    end
                end
            end
        end
        -- no damage for a long while: knocked down / invulnerable, come back later.
        -- Bosses and story enemies are never dropped: they're the whole point.
        local important = t:GetAttribute("StoryBoss") or t:GetAttribute("BossNPC") or t:GetAttribute("StoryEncounterCredit")
        if not important and os.clock() - lastDrop > (finishing and 7 or 6) then
            skipUntil[t] = os.clock() + 4
            break
        end
        task.wait(Cfg.M1Rate)
    end
    if hitConn then hitConn:Disconnect() end
    stop(posKey)
    if t.Parent == nil or not h or h.Health <= 0 then
        Stats.Kills += 1
        if Webhook then Webhook.post("Mob Kill", ("Defeated **%s**"):format(mobKind(t)), "MobPosts") end
        return true
    end
    return false
end

local function runFarm(key, flag, chooser)
    loop(key, function()
        farmState.mode = key
        local startedAt, startKills = os.clock(), Stats.Kills
        local idleSince
        while Cfg[flag] do
            local me = myHRP()
            if not me or not alive(char()) then task.wait(1) continue end
            -- limits (Mob Farm → Farm Limits): stop after so many minutes / kills
            local mins, kills = tonumber(Cfg.FarmTimeLimit) or 0, tonumber(Cfg.FarmKillLimit) or 0
            if (mins > 0 and os.clock() - startedAt >= mins * 60) or (kills > 0 and Stats.Kills - startKills >= kills) then
                UI.notify("Farm", key .. " reached its limit and stopped")
                UI.setToggle(flag, false)
                break
            end
            -- someone walked up on you: wait it out somewhere safe
            if Cfg.FarmPlayerPause then
                local near
                for _, p in ipairs(Players:GetPlayers()) do
                    local r = p ~= LP and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                    if r and (r.Position - me.Position).Magnitude < (Cfg.FarmPlayerRadius or 40) then near = p break end
                end
                if near then
                    farmState.retreating = true
                    stop(key .. "Pos")
                    parkAt(retreatCF(), function() return not Cfg[flag] end, 3)
                    farmState.retreating = false
                    continue
                end
            end
            -- survival
            if Cfg.BackOffLow and healthPct(char()) < Cfg.BackOffHP then
                farmState.retreating = true
                stop(key .. "Pos")
                parkAt(retreatCF(), function() return not Cfg[flag] or healthPct(char()) >= Cfg.ResumeHP or not alive(char()) end, 600)
                farmState.retreating = false
                continue
            end
            local t = chooser()
            farmState.target = t
            if not t then
                -- nothing up yet (respawn timer): keep the hover hold, rescan fast,
                -- and only let go after a long empty stretch
                idleSince = idleSince or os.clock()
                if os.clock() - idleSince > 12 then stop(key .. "Pos") end
                npcAt = 0
                task.wait(0.2)
                continue
            end
            idleSince = nil
            fightMob(t, function()
                return Cfg[flag] and healthPct(char()) >= (Cfg.BackOffLow and Cfg.BackOffHP or 0)
            end, key .. "Pos")
            npcAt = 0   -- it died: look for the next one right away, not after the 1s cache
            local d = tonumber(Cfg.FarmTargetDelay) or 0
            if d > 0 then task.wait(d) end
        end
        stop(key .. "Pos")
        farmState.target, farmState.mode = nil, nil
    end)
end

-- an enemy already locked onto another player (Target / ForcedTargetName / ...AlertTarget)
-- is theirs: story credit goes to them and you'd be fighting over it
local function claimedByOther(m)
    for k, v in pairs(m:GetAttributes()) do
        if type(v) == "string" and v ~= "" and (k == "Target" or k == "ForcedTargetName" or k:find("AlertTarget$") or k:find("TargetName$")) then
            if v ~= LP.Name and Players:FindFirstChild(v) then return true end
        end
    end
    local owner = m:GetAttribute("StoryOwnerUserId") or m:GetAttribute("OwnerUserId")
    if owner and tonumber(owner) ~= LP.UserId then return true end
    return false
end
local function nearestFrom(list, radius)
    local me = myHRP()
    if not me then return nil end
    local best, bd, fallback, fd
    for _, m in ipairs(list) do
        if alive(m) and not skippable(m) then
            local d = (hrpOf(m).Position - me.Position).Magnitude
            if d <= radius then
                if claimedByOther(m) then
                    if not fd or d < fd then fallback, fd = m, d end
                elseif not bd or d < bd then
                    best, bd = m, d
                end
            end
        end
    end
    -- only take someone else's fight when nothing free is left
    return best or (Cfg.StealTargets ~= false and fallback or nil)
end

-- ═══════════════════════════════ COMBAT extras ═══════════════════════════════
do
combat:Section("Insta Kill")
local instaTried = setmetatable({}, { __mode = "k" })
combat:Toggle("Insta Kill", "InstaKill", "void low-HP mobs your client physically owns", function(on)
    if not on then return stop("InstaKill") end
    loop("InstaKill", function()
        while Cfg.InstaKill do
            local me = myHRP()
            if me then
                for _, m in ipairs(allMobs()) do
                    local r = hrpOf(m)
                    if r and alive(m) and (r.Position - me.Position).Magnitude <= Cfg.InstaRange and healthPct(m) <= Cfg.InstaHP then
                        local owned = isnetworkowner and select(2, pcall(isnetworkowner, r))
                        if (not Cfg.InstaOwned or owned == true) and not (Cfg.InstaOnce and instaTried[m]) then
                            instaTried[m] = true
                            pcall(function()
                                local h = humOf(m)
                                r.CFrame = CFrame.new(r.Position.X, Workspace.FallenPartsDestroyHeight - 50, r.Position.Z)
                                if h then h.Health = 0 end
                            end)
                        end
                    end
                end
            end
            task.wait(0.15)
        end
    end)
end, true)
combat:Slider("Insta Range", "InstaRange", 5, 150, 1, " st", "how close the mob must be")
combat:Slider("HP Threshold", "InstaHP", 1, 100, 1, "%", "only mobs under this HP")
combat:Toggle("Owned Mobs Only", "InstaOwned", "skip mobs the server simulates (they can't be moved)")
combat:Toggle("One Try Per Mob", "InstaOnce", "never retry the same mob")

combat:Section("Network")
local ownHL = {}
combat:Toggle("Ownership Viewer", "NetView", "green = your client simulates it, red = server", function(on)
    if not on then
        stop("NetView")
        for _, h in pairs(ownHL) do pcall(h.Destroy, h) end
        ownHL = {}
        return
    end
    loop("NetView", function()
        while Cfg.NetView do
            local seen = {}
            for _, m in ipairs(allMobs()) do
                local r = hrpOf(m)
                if r and alive(m) then
                    seen[m] = true
                    local h = ownHL[m]
                    if not h then
                        h = Instance.new("Highlight")
                        h.FillTransparency, h.DepthMode, h.Adornee = 0.6, Enum.HighlightDepthMode.AlwaysOnTop, m
                        h.Parent = UI.screen.Parent
                        ownHL[m] = h
                    end
                    local ok, own = pcall(isnetworkowner or function() return false end, r)
                    local c = (ok and own) and Color3.fromRGB(110, 230, 140) or Color3.fromRGB(235, 90, 90)
                    h.FillColor, h.OutlineColor = c, c
                end
            end
            for m, h in pairs(ownHL) do if not seen[m] then h:Destroy(); ownHL[m] = nil end end
            task.wait(0.5)
        end
    end)
end)

combat:Section("Protection")
combat:Toggle("No Ragdoll", "NoRagdoll", "stay on your feet", function(on)
    local function apply()
        local h = myHum()
        if not h then return end
        for _, s in ipairs({ Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.FallingDown }) do
            pcall(h.SetStateEnabled, h, s, not on)
        end
    end
    apply()
    if on then bind("NoRagdollSpawn", LP.CharacterAdded, function() task.wait(1); apply() end) else stop("NoRagdollSpawn") end
end)
combat:Toggle("No Slow", "NoSlow", "ignore slows by restoring walk speed", function(on)
    if not on then return stop("NoSlow") end
    bind("NoSlow", RunService.Heartbeat, function()
        local h = myHum()
        if h and not Cfg.WalkSpeed and h.WalkSpeed > 0 and h.WalkSpeed < dataVal("DefaultSpeed", 16) then
            h.WalkSpeed = dataVal("DefaultSpeed", 16)
        end
    end)
end)

end
-- ═══════════════════════════════ WORLD ═══════════════════════════════
do
local world = UI.page("World", "Camera & Visuals", "eye")
world:Section("Camera")
for k, v in pairs({ FreeCamSpeed = 60, FreeCamSens = 0.3, Brightness = 2 }) do if rawget(Cfg, k) == nil then Cfg[k] = v end end
local fcPos, fcYaw, fcPitch
world:Toggle("Free Cam", "FreeCam", "fly the camera (WASD/QE, hold right mouse to look)", function(on)
    if not on then
        stop("FreeCam")
        Camera.CameraType = Enum.CameraType.Custom
        local r = myHRP()
        if r then r.Anchored = false end
        UIS.MouseBehavior = Enum.MouseBehavior.Default
        return
    end
    local cf = Camera.CFrame
    fcPos = cf.Position
    local x, y = cf:ToEulerAnglesYXZ()
    fcPitch, fcYaw = x, y
    Camera.CameraType = Enum.CameraType.Scriptable
    local r = myHRP()
    if r then r.Anchored = true end
    bind("FreeCam", RunService.RenderStepped, function(dt)
        if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
            UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
            local d = UIS:GetMouseDelta()
            fcYaw -= d.X * Cfg.FreeCamSens * 0.01
            fcPitch = math.clamp(fcPitch - d.Y * Cfg.FreeCamSens * 0.01, -1.5, 1.5)
        else
            UIS.MouseBehavior = Enum.MouseBehavior.Default
        end
        local rot = CFrame.fromEulerAnglesYXZ(fcPitch, fcYaw, 0)
        local mv = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then mv += rot.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.S) then mv -= rot.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.D) then mv += rot.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.A) then mv -= rot.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.E) then mv += Vector3.yAxis end
        if UIS:IsKeyDown(Enum.KeyCode.Q) then mv -= Vector3.yAxis end
        fcPos += mv * Cfg.FreeCamSpeed * dt
        Camera.CFrame = CFrame.new(fcPos) * rot
    end)
end)
world:Slider("Free Cam Speed", "FreeCamSpeed", 10, 300, 5, "", "how fast the free cam moves")
world:Slider("Free Cam Sensitivity", "FreeCamSens", 0.1, 2, 0.05, "", "mouse look speed")
world:Toggle("Force 3rd Person", "Force3rd", "unlock the camera from first person", function(on)
    LP.CameraMode = on and Enum.CameraMode.Classic or LP.CameraMode
    if on then LP.CameraMinZoomDistance = 0.5 end
end)
world:Toggle("Infinite Zoom", "InfZoom", "zoom out as far as you like", function(on)
    LP.CameraMaxZoomDistance = on and 100000 or 128
end)
local xrayBackup = {}
world:Toggle("X-Ray", "XRay", "see through the map", function(on)
    local map = gameFolder("Map")
    if not map then return end
    for _, p in ipairs(map:GetDescendants()) do
        if p:IsA("BasePart") then
            if on then xrayBackup[p] = p.LocalTransparencyModifier; p.LocalTransparencyModifier = 0.7
            elseif xrayBackup[p] then p.LocalTransparencyModifier = xrayBackup[p] end
        end
    end
    if not on then xrayBackup = {} end
end)
world:Toggle("Hide Map", "HideMap", "hide all map geometry (great for FPS)", function(on)
    local map = gameFolder("Map")
    if not map then return end
    for _, p in ipairs(map:GetDescendants()) do
        if p:IsA("BasePart") then p.LocalTransparencyModifier = on and 1 or 0 end
    end
end)

world:Section("Lighting")
world:Slider("Brightness", "Brightness", 0, 6, 0.1, "", "fullbright brightness")
world:Toggle("No Atmosphere", "NoAtmos", "remove haze, bloom and color tint", function(on)
    for _, e in ipairs(Lighting:GetChildren()) do
        if e:IsA("Atmosphere") or e:IsA("PostEffect") then
            if on then e:SetAttribute("SoloWas", e:IsA("Atmosphere") and e.Density or (e.Enabled and 1 or 0)) end
            if e:IsA("Atmosphere") then e.Density = on and 0 or (e:GetAttribute("SoloWas") or e.Density)
            else e.Enabled = not on and (e:GetAttribute("SoloWas") == 1) or false end
        end
    end
end)
if rawget(Cfg, "AmbientColor") == nil then Cfg.AmbientColor = "White" end
local AMBIENTS = { White = Color3.new(1, 1, 1), Warm = Color3.fromRGB(255, 214, 170), Cool = Color3.fromRGB(170, 205, 255), Purple = Color3.fromRGB(200, 160, 255), Green = Color3.fromRGB(170, 255, 190) }
world:Toggle("World Ambient", "WorldAmbient", "tint the whole world", function(on)
    if not on then stop("WorldAmbient"); Lighting.Ambient = lightBackup.Ambient; Lighting.OutdoorAmbient = lightBackup.OutdoorAmbient; return end
    bind("WorldAmbient", RunService.RenderStepped, function()
        local c = AMBIENTS[Cfg.AmbientColor] or AMBIENTS.White
        Lighting.Ambient, Lighting.OutdoorAmbient = c, c
    end)
end)
world:Dropdown("Ambient Colour", "AmbientColor", { "White", "Warm", "Cool", "Purple", "Green" }, false, "ambient tint colour")
world:Toggle("Clear Weather", "ClearWeather", "remove rain, clouds and weather effects", function(on)
    local terrainClouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
    if terrainClouds then terrainClouds.Enabled = not on end
    for _, d in ipairs(Workspace:GetDescendants()) do
        if (d:IsA("ParticleEmitter") or d:IsA("Beam")) and (d.Name:lower():find("rain") or d.Name:lower():find("snow") or d.Name:lower():find("weather")) then d.Enabled = not on end
    end
    for _, d in ipairs(Camera:GetDescendants()) do
        if d:IsA("ParticleEmitter") then d.Enabled = not on end
    end
end)
world:Info("Fullbright, No Fog, FOV and Lock Time are on the <b>Visuals</b> page.")

end
-- ═══════════════════════════════ MOBS ═══════════════════════════════
UI.group("FARMING")
local mobs = UI.page("Mob Farm", "Hunt Any Enemy · Smooth Follow", "swords")
mobs:Section("Mob Farm")
mobs:Toggle("Mob Farm", "MobFarm", "fly to, lock onto and kill the picked enemy", function(on)
    if not on then stop("MobFarm"); return stop("MobFarmPos") end
    runFarm("MobFarm", "MobFarm", function()
        local list = {}
        for _, m in ipairs(allMobs()) do
            if (Cfg.MobPick == "Any Enemy" and not isBoss(m)) or mobKind(m) == Cfg.MobPick then list[#list + 1] = m end
        end
        return nearestFrom(list, Cfg.MobRadius)
    end)
end, true)
local mobDrop = mobs:Dropdown("Enemy", "MobPick", mobNames, false, "which enemy to hunt")
mobs:Button("Refresh Enemies", "rescan the world for enemies", "Refresh", function()
    mobAt = 0
    mobDrop.Refresh()
    UI.notify("Mobs", #allMobs() .. " enemies loaded")
end)
mobs:Slider("Search Radius", "MobRadius", 100, 6000, 50, " st", "how far to look for enemies")
local mobInfo = mobs:Info("Target: <b>none</b>")

mobs:Section("Stand Combat")
mobs:Toggle("Stand Spacing", "StandSpacing", "stay at stand reach so your stand hits and mobs whiff")
mobs:Slider("Stand Distance", "StandDistance", 4, 8, 0.5, " st", "your stand lands hits out to ~7 studs")
mobs:Toggle("Evade On Hit", "EvadeOnHit", "hop out of reach for a moment when something hits you")
mobs:Info("Applies to Mob Farm, Boss Farm and the Story Farm. Distance below is used when your stand is away.")
mobs:Section("Farm Position")
mobs:Dropdown("Position", "FarmPosition", { "Above", "Behind", "In Front", "Below" }, false, "where to hover relative to the enemy")
mobs:Slider("Height Over Head", "OverheadGap", 1, 8, 0.5, " st", "Above mode: how far over the enemy's head you hover (low = stand lands every hit)")
mobs:Slider("Lean", "AboveLean", 0, 5, 0.5, " st", "Above mode: shift off-centre (0 = straight over the head)")
mobs:Slider("Distance", "FarmDistance", 1, 20, 0.5, " st", "gap to the enemy")
mobs:Slider("X Offset", "FarmX", -10, 10, 0.5, "", "sideways")
mobs:Slider("Y Offset", "FarmY", -10, 10, 0.5, "", "up / down")
mobs:Slider("Z Offset", "FarmZ", -10, 10, 0.5, "", "forward / back")
mobs:Toggle("Summon Stand", "FarmSummon", "keep your stand out while farming")
mobs:Toggle("Use Skills", "FarmSkills", "fire ready stand moves")
mobs:Slider("Seconds Between Skills", "FarmSkillGap", 0.2, 6, 0.1, " s", "gap between skill uses")
if rawget(Cfg, "SkillOrder") == nil then Cfg.SkillOrder = "Rotate" end
mobs:Dropdown("Skill Order", "SkillOrder", { "Rotate", "Priority 1→4", "Priority 4→1" }, false, "Rotate = take turns · Priority = always the first ready skill in that order")
-- pick which of your four moves the farms may use (same switches as Combat → Use Slot)
for i = 1, 4 do
    if rawget(Cfg, "FarmSlot" .. i) == nil then Cfg["FarmSlot" .. i] = Cfg["UseSlot" .. i] ~= false end
    mobs:Toggle(("Skill %d: %s"):format(i, tostring(slotSkill(i) or "empty")), "FarmSlot" .. i, "let the farms use this move", function(on)
        Cfg["UseSlot" .. i] = on
        local other = UI.toggles["UseSlot" .. i]
        if other and other.Value ~= on then pcall(function() other:Set(on, true) end) end
    end)
end

mobs:Section("Recovery")
mobs:Toggle("Back Off When Low", "BackOffLow", "retreat to heal, then return")
mobs:Slider("Back Off At HP", "BackOffHP", 5, 80, 1, "%", "leave the fight under this")
mobs:Slider("Resume At HP", "ResumeHP", 20, 100, 1, "%", "come back once healed to this")
mobs:Button("Set Retreat Spot", "retreat here instead of straight up", "Set", function()
    local r = myHRP()
    if r then retreatSpot = r.CFrame; UI.notify("Retreat", "Spot saved") end
end)
mobs:Button("Clear Retreat Spot", "go back to retreating into the sky", "Clear", function()
    retreatSpot = nil
    UI.notify("Retreat", "Spot cleared")
end)

mobs:Section("Farm Limits")
if rawget(Cfg, "FarmTimeLimit") == nil then Cfg.FarmTimeLimit = 0 end
if rawget(Cfg, "FarmKillLimit") == nil then Cfg.FarmKillLimit = 0 end
if rawget(Cfg, "FarmTargetDelay") == nil then Cfg.FarmTargetDelay = 0 end
if rawget(Cfg, "FarmPlayerRadius") == nil then Cfg.FarmPlayerRadius = 40 end
mobs:Slider("Stop After Minutes", "FarmTimeLimit", 0, 240, 5, " min", "turn the farm off after this long (0 = never)")
mobs:Slider("Stop After Kills", "FarmKillLimit", 0, 500, 5, "", "turn the farm off after this many kills (0 = never)")
mobs:Slider("Delay Between Targets", "FarmTargetDelay", 0, 5, 0.1, " s", "breather between kills, looks less robotic")
mobs:Toggle("Hide From Players", "FarmPlayerPause", "pause and back off while another player is close")
mobs:Slider("Player Radius", "FarmPlayerRadius", 10, 150, 5, " st", "how close counts as close")
mobs:Info("Limits apply to Mob Farm, Boss Farm and Item Farm.")

-- ═══════════════════════════════ BOSSES ═══════════════════════════════
local bosses = UI.page("Boss Farm", "World-Event Stand Bosses", "star")
bosses:Section("Boss Farm")
local function bossNames()
    local t, seen = { "Any Boss" }, {}
    for _, m in ipairs(bossList()) do if not seen[m.Name] then seen[m.Name] = true; t[#t + 1] = m.Name end end
    for _, n in ipairs({ "Jotaro", "DIO", "Rohan", "Bobby Jean" }) do if not seen[n] then t[#t + 1] = n end end
    return t
end
local function servers(order)
    local ok, res = pcall(function()
        return HttpService:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=" .. order .. "&limit=100"))
    end)
    return ok and res and res.data or {}
end
-- run the hub again after any teleport: your loader line (Bounty Hunt → Server Reset → Loader),
-- else the copy saved in the executor workspace
function UI.queueReload()
    if not queue_on_teleport then return end
    -- queue it once: two queued copies would both start in the next server and fight over the hub
    if UI.reloadQueued then return end
    UI.reloadQueued = true
    local src = getgenv().ZentynalSOSource
    local code = src or ([[
repeat task.wait() until game:IsLoaded()
task.wait(3)
if getgenv().ZentynalSO or getgenv().ZentynalSOLoading then return end
getgenv().ZentynalSOLoading = true
task.delay(60, function() getgenv().ZentynalSOLoading = nil end)
local L = %q
if L ~= "" then local f = loadstring(L) if f then return f() end end
local N = %q
for _, p in ipairs({ "Solo/StandOut/" .. N, N }) do
    if isfile and isfile(p) then local f = loadstring(readfile(p)) if f then return f() end end
end]]):format(tostring(Cfg.HuntLoader or ""), UI.FREE and "Zentynal_StandOut_Free.lua" or "Zentynal_StandOut.lua")
    pcall(queue_on_teleport, code)
end
local function serverHop()
    -- servers with room (at least 2 open slots), random order, never one we already failed to join;
    -- a teleport that doesn't happen within ~10 s (full / failed) moves on to the next one
    UI.hopTried = UI.hopTried or {}
    local pool = {}
    for _, order in ipairs({ "Asc", "Desc" }) do
        for _, s in ipairs(servers(order)) do
            if s.id ~= game.JobId and not UI.hopTried[s.id] and (s.maxPlayers - s.playing) >= 2 then pool[#pool + 1] = s end
        end
    end
    for i = #pool, 2, -1 do local j = math.random(i) pool[i], pool[j] = pool[j], pool[i] end
    for n, s in ipairs(pool) do
        if n > 6 then break end
        UI.hopTried[s.id] = true
        UI.notify("Server", ("Hopping... (%d/%d players)"):format(s.playing, s.maxPlayers))
        UI.queueReload()
        -- turn the same things back on over there (read once by the hub in that server only)
        pcall(function()
            local on = {}
            for k in pairs(UI.toggles) do if Cfg[k] == true then on[k] = true end end
            if makefolder and not isfolder("Solo/StandOut") then pcall(makefolder, "Solo") pcall(makefolder, "Solo/StandOut") end
            writefile("Solo/StandOut/_resume.json", HttpService:JSONEncode({ user = LP.UserId, at = os.time(), from = game.JobId, to = { [s.id] = true }, toggles = on }))
        end)
        -- only try the next server if Roblox says this teleport FAILED (a slow teleport that is still going would
        -- otherwise get a second one queued behind it and bounce us out of the server we land in)
        local failed = false
        local fc = TeleportSvc.TeleportInitFailed:Connect(function(plr) if plr == LP then failed = true end end)
        pcall(TeleportSvc.TeleportToPlaceInstance, TeleportSvc, game.PlaceId, s.id, LP)
        local t0 = os.clock()
        while not failed and os.clock() - t0 < 45 do task.wait(0.25) end
        fc:Disconnect()
        if not failed then return end
    end
    UI.notify("Server", "No open server found")
end
local bossEmptySince
bosses:Toggle("Boss Farm", "BossFarm", "hunt world-event stand bosses (Jotaro, DIO, Rohan, Bobby Jean)", function(on)
    if not on then stop("BossFarm"); return stop("BossFarmPos") end
    bossEmptySince = nil
    runFarm("BossFarm", "BossFarm", function()
        local list = {}
        for _, m in ipairs(bossList()) do
            -- never another player's story boss (it's locked onto them and gives you nothing)
            if (Cfg.BossPick == "Any Boss" or m.Name:find(Cfg.BossPick, 1, true)) and not claimedByOther(m) then list[#list + 1] = m end
        end
        local t = nearestFrom(list, 1e6)
        if not t then
            -- a live boss that hasn't streamed in yet: fly to where it is
            for _, m in ipairs(npcs()) do
                local h = humOf(m)
                if h and h.Health > 0 and not hrpOf(m) and isBoss(m) and not claimedByOther(m) and (Cfg.BossPick == "Any Boss" or m.Name:find(Cfg.BossPick, 1, true)) then
                    local ok, cf = pcall(m.GetPivot, m)
                    if ok then
                        bossEmptySince = nil
                        tpTo(cf + Vector3.new(0, 6, 0))
                        task.wait(1)
                        return nearestFrom({ m }, 1e6)
                    end
                end
            end
        end
        if t then bossEmptySince = nil
        else
            bossEmptySince = bossEmptySince or os.clock()
            if Cfg.BossHop and os.clock() - bossEmptySince > 20 then bossEmptySince = os.clock(); serverHop() end
            -- no boss up: keep busy on normal enemies until one spawns (the next scan switches to the boss)
            if Cfg.BossFallback then
                local mobsNow = {}
                for _, m in ipairs(allMobs()) do if not isBoss(m) then mobsNow[#mobsNow + 1] = m end end
                t = nearestFrom(mobsNow, Cfg.MobRadius or 1500)
            end
        end
        return t
    end)
end, true)
local bossDrop = bosses:Dropdown("Boss", "BossPick", bossNames, false, "which boss to fight")
bosses:Button("Refresh Bosses", "rescan for live bosses", "Refresh", function()
    mobAt = 0
    bossDrop.Refresh()
    UI.notify("Bosses", #bossList() .. " boss(es) alive")
end)
if rawget(Cfg, "BossFallback") == nil then Cfg.BossFallback = true end
bosses:Toggle("Farm Mobs While Waiting", "BossFallback", "no boss alive? fight normal enemies until one spawns")
bosses:Toggle("Server Hop When None", "BossHop", "hop after 20s with no boss alive")
local bossInfo = bosses:Info("No boss alive in this server")
bosses:Info("Uses the farm position, skills and recovery settings from the <b>Mobs</b> page.")

loop("FarmInfo", function()
    while true do
        pcall(function()
            local t = farmState.target
            local txt = farmState.retreating and "<b>Retreating</b> to heal..." or (t and t.Parent and ("Target: <b>%s</b>   ·   %d%% HP"):format(t.Name, math.floor(healthPct(t))) or "Target: <b>none</b>")
            mobInfo:Set(txt)
            local live = bossList()
            if #live == 0 then
                bossInfo:Set("No boss alive in this server")
            else
                local parts = {}
                for _, b in ipairs(live) do parts[#parts + 1] = ("<b>%s</b> %d%%"):format(b.Name, math.floor(healthPct(b))) end
                bossInfo:Set("Live: " .. table.concat(parts, "   ·   "))
            end
        end)
        task.wait(0.5)
    end
end)

-- ═══════════════════════════════ SKILLS ═══════════════════════════════
-- per-slot setup used by every farm and Auto Skills: tap or hold, how long, and spam-on-cooldown
do
    local sk = UI.page("Skills", "Tap · Hold · Spam Each Skill", "swords")
    sk:Section("Skills")
    sk:Info("Set each stand skill to <b>Tap</b> or <b>Hold</b>. Every farm and Combat → Auto Skills uses these settings.")
    local skInfo = sk:Info("")
    sk:Toggle("Spam Picked Skills", "SkillSpam", "fire every skill marked Spam the moment it's ready, target or not", function(on)
        if not on then return stop("SkillSpam") end
        loop("SkillSpam", function()
            while Cfg.SkillSpam do
                if alive(char()) and standOut() then
                    for i = 1, 4 do
                        if Cfg["SpamSlot" .. i] and useSlot(i) then task.wait(0.15) end
                    end
                end
                task.wait(0.2)
            end
        end)
    end, true)
    for i = 1, 4 do
        if rawget(Cfg, "SlotMode" .. i) == nil then Cfg["SlotMode" .. i] = "Tap" end
        if rawget(Cfg, "SlotHold" .. i) == nil then Cfg["SlotHold" .. i] = 1 end
        sk:Section("Skill " .. i)
        sk:Dropdown("Press Mode", "SlotMode" .. i, { "Tap", "Hold" }, false, "Hold keeps the key down for the hold time (charge / hold skills)")
        sk:Slider("Hold Time", "SlotHold" .. i, 0.2, 5, 0.1, " s", "how long to hold this skill")
        sk:Toggle("Spam", "SpamSlot" .. i, "include this skill in Spam Picked Skills")
        sk:Button("Use Now", "fire this skill once with its settings", "Use", function()
            lastSlot[i] = nil
            task.spawn(useSlot, i)
        end)
    end
    loop("SkillInfo", function()
        while true do
            pcall(function()
                local parts = {}
                for i = 1, 4 do
                    local n = slotSkill(i)
                    parts[#parts + 1] = ("<b>%d</b> %s%s"):format(i, n or "empty", n and (slotReady(i) and " (ready)" or " (cooldown)") or "")
                end
                skInfo:Set(table.concat(parts, "     "))
            end)
            task.wait(1)
        end
    end)
end

-- ═══════════════════════════════ ITEMS ═══════════════════════════════
local items = UI.page("Items", "Item Farm & Arrow Spots", "pin")
items:Section("Item Farm")
local ITEM_ACTIONS = { ["Pick Up"] = true, ["Search the sand"] = true, ["Uncover supplies"] = true }
local function itemPrompts()
    local out = {}
    for _, p in ipairs(promptsMatching(function(p) return ITEM_ACTIONS[p.ActionText] end)) do
        local name = p.ObjectText ~= "" and p.ObjectText or p.ActionText
        if Cfg.ItemPick == "Any Item" or Cfg.ItemPick == nil or name == Cfg.ItemPick then out[#out + 1] = p end
    end
    return out
end
local function itemNames()
    local t, seen = { "Any Item" }, {}
    for _, p in ipairs(promptsMatching(function(p) return ITEM_ACTIONS[p.ActionText] end)) do
        local name = p.ObjectText ~= "" and p.ObjectText or p.ActionText
        if not seen[name] then seen[name] = true; t[#t + 1] = name end
    end
    return t
end
if rawget(Cfg, "ItemPick") == nil then Cfg.ItemPick = "Any Item" end
local itemCooled = {}
local itemEmptySince
items:Toggle("Item Farm", "ItemFarm", "collect the picked item everywhere it spawns", function(on)
    if not on then tweening = false; return stop("ItemFarm") end
    itemEmptySince = nil
    loop("ItemFarm", function()
        while Cfg.ItemFarm do
            local me, best, bd = myHRP(), nil, nil
            for _, p in ipairs(itemPrompts()) do
                if not (itemCooled[p] and os.clock() < itemCooled[p]) then
                    local pos = promptPos(p)
                    if pos and me then
                        local d = (pos - me.Position).Magnitude
                        if not bd or d < bd then best, bd = p, d end
                    end
                end
            end
            if best then
                itemEmptySince = nil
                itemCooled[best] = os.clock() + 15
                local label = best.ObjectText ~= "" and best.ObjectText or best.ActionText
                if goFire(best) then
                    Stats.Collected += 1
                    if Webhook then Webhook.post("Item", "Collected **" .. label .. "**", "ItemPosts") end
                end
                task.wait(0.6)
            else
                itemEmptySince = itemEmptySince or os.clock()
                if Cfg.ItemHop and os.clock() - itemEmptySince > 30 then itemEmptySince = os.clock(); serverHop() end
                task.wait(1)
            end
        end
    end)
end, true)
local itemDrop = items:Dropdown("Item", "ItemPick", itemNames, false, "which pickup to farm")
items:Button("Refresh Items", "rescan loaded pickups", "Refresh", function()
    itemDrop.Refresh()
    UI.notify("Items", (#itemNames() - 1) .. " item type(s) loaded")
end)
items:Toggle("Server Hop When Empty", "ItemHop", "hop after 30s with nothing to collect")

items:Section("Arrow Spots")
local function arrowNodes()
    local f = gameFolder("ItemSpawnNodes")
    f = f and f:FindFirstChild("Arrows")
    return f and f:GetChildren() or {}
end
items:Button("Check Arrow Spots", "visit every arrow spawn and grab what's there", "Run", function()
    local nodes = arrowNodes()
    if #nodes == 0 then return UI.notify("Arrows", "Arrow spawns aren't loaded") end
    local got = 0
    for i, n in ipairs(nodes) do
        if n:IsA("BasePart") then
            tpTo(n.CFrame + Vector3.new(0, 4, 0))
            task.wait(0.6)
            for _, p in ipairs(promptsMatching(function(p) return ITEM_ACTIONS[p.ActionText] end)) do
                local pos = promptPos(p)
                if pos and (pos - n.Position).Magnitude < 25 then firePrompt(p); got += 1 end
            end
        end
    end
    UI.notify("Arrows", ("Checked %d spots, grabbed %d"):format(#nodes, got))
end)
items:Info("Arrow spawns: <b>" .. #arrowNodes() .. "</b> spots on this map.")

-- ═══════════════════════════════ GARDEN ENGINE ═══════════════════════════════
-- Big Chop's shop, personal pots and the pot minigames, mapped live 2026-11-21:
--   shop    open through the game's own ShopController, buy by pressing the card's button
--   place   hold the pot item (Item "Held"), stand on a free spot, use "Place personal pot"
--   dirt    hold the Dirt Bag, "Fill with dirt" -> Pour phase: the server only counts a real
--           drag, so the game's own pourStart runs with the bag pinned over the pot
--   seed    hold the seed, "Plant a seed" -> SeedDrop, then Cover each mound
--   harvest "Harvest fruit" when the pot is grown (Clip phase -> ClipAll)
local Garden = {}
do
    local GardenR = remote("Gardening")
    local ItemR = remote("Item")
    Garden.events = {}
    if GardenR then
        bind("GardenEvents", GardenR.OnClientEvent, function(kind, data)
            local ev = Garden.events
            ev[#ev + 1] = { kind = kind, data = data, at = os.clock() }
            if #ev > 60 then table.remove(ev, 1) end
        end)
    end
    function Garden.state()
        local ok, s = pcall(function() return HttpService:JSONDecode(dataVal("GardeningState", "{}")) end)
        return ok and type(s) == "table" and s or {}
    end
    function Garden.myPot()
        local s = Garden.state()
        for _, p in ipairs(s.Pots or {}) do
            if tonumber(p.OwnerUserId) == LP.UserId then return p end
        end
    end
    function Garden.has(name)
        local n = 0
        for itemName, c in pairs(inventory()) do if itemName == name then n += c end end
        return n
    end
    function Garden.hold(name)
        local ok, list = pcall(function() return HttpService:JSONDecode(dataVal("Inventory", "[]")) end)
        if not ok then return false end
        for _, it in ipairs(list) do
            if it.Name == name and it.ID and ItemR then
                ItemR:FireServer("Held", it.ID)
                task.wait(0.6)
                return true
            end
        end
        return false
    end
    -- travel at a normal pace (the garden rubber-bands instant teleports)
    function Garden.walkTo(pos)
        if Cfg.TPMode ~= "Instant" then UI.tripSpeed = math.min(Cfg.TweenSpeed, 55) end
        tpTo(CFrame.new(pos + Vector3.new(0, 2, 3), pos))
        task.wait(0.5)
    end
    local function findMine(action)
        local g = gameFolder("Gardening")
        if not g then return nil end
        for _, d in ipairs(g:GetDescendants()) do
            if d:IsA("ProximityPrompt") and d.ActionText == action and d:GetAttribute("GardenOwnerId") == LP.UserId then return d end
        end
    end
    function Garden.myPrompt(action)
        local p = findMine(action)
        if p then return p end
        -- your pot's garden is streamed out when you're far away: go there and look again
        local pot = Garden.myPot()
        local g = gameFolder("Gardening")
        local area = pot and g and g:FindFirstChild("Areas") and g.Areas:FindFirstChild(tostring(pot.AreaId))
        local ok, cf = pcall(function() return area:GetPivot() end)
        Garden.walkTo(ok and cf and cf.Position or Vector3.new(-1748, 34, 805))
        for _ = 1, 15 do
            task.wait(0.3)
            p = findMine(action)
            if p then return p end
        end
    end
    function Garden.use(p)
        if not p then return false end
        local pos = promptPos(p)
        if pos then Garden.walkTo(pos) end
        local t0 = os.clock()
        repeat task.wait(0.1) until p.Enabled or os.clock() - t0 > 3
        return firePrompt(p)
    end
    -- the next minigame session the server opens
    function Garden.waitStart(kind, since, timeout)
        local t0 = os.clock()
        repeat
            for i = #Garden.events, 1, -1 do
                local e = Garden.events[i]
                if e.at >= since and e.kind == "GrowingStart" and type(e.data) == "table" and (not kind or e.data.Kind == kind) then return e.data end
            end
            task.wait(0.1)
        until os.clock() - t0 > (timeout or 6)
    end
    function Garden.latest(token)
        local best
        for _, e in ipairs(Garden.events) do
            if type(e.data) == "table" and e.data.Token == token and e.data.Version and (not best or e.data.Version >= best.Version) then best = e.data end
        end
        return best
    end
    function Garden.completed(token, since)
        for _, e in ipairs(Garden.events) do
            if e.at >= since and type(e.data) == "table" and e.data.Token == token and (e.kind == "GrowingComplete" or e.kind == "GrowingClosed") then return e.kind end
        end
    end

    -- ── shop ──
    function Garden.buy(ids)
        local bc = UI.findNPC("Big Chop", true)
        if not bc then return false, "Big Chop isn't loaded" end
        local cf = bc:GetPivot()
        Garden.walkTo((cf * CFrame.new(0, 0, -3.5)).Position)
        local ctl
        pcall(function()
            local sc = LP.PlayerScripts.Core.Gardening:FindFirstChild("ShopController", true)
            ctl = require(sc)
        end)
        if not ctl then return false, "shop controller missing" end
        pcall(function() ctl:RequestOpen() end)
        local t0 = os.clock()
        repeat task.wait(0.2) until (ctl.Token and ctl.Root and ctl.Root.Parent) or os.clock() - t0 > 8
        if not ctl.Root then return false, "shop didn't open" end
        task.wait(1.5)
        local bought = 0
        for _, id in ipairs(ids) do
            -- ids can also be item names ("Steel"): look the offer up in the live shop
            if not id:find(":") and ctl.Snapshot and ctl.Snapshot.Offers then
                for _, o in ipairs(ctl.Snapshot.Offers) do
                    if o.Name == id then id = o.Id break end
                end
            end
            local card = ctl.Root:FindFirstChild(id, true)
            local btn = card and card:FindFirstChild("BuyCoins")
            if btn and getconnections then
                for _, c in ipairs(getconnections(btn.Activated)) do pcall(function() c:Fire() end) end
                bought += 1
                task.wait(2.5)
            end
        end
        pcall(function() ctl:Close() end)
        return bought == #ids
    end

    -- ── placing ──
    function Garden.place()
        if Garden.myPot() then return true end
        if Garden.has("Garden Pot") == 0 then return false, "no Garden Pot" end
        Garden.hold("Garden Pot")
        local g = gameFolder("Gardening")
        local me = myHRP()
        local spots = {}
        for _, d in ipairs(g and g:GetDescendants() or {}) do
            if d:IsA("ProximityPrompt") and d.ActionText == "Place personal pot" then
                local pos = promptPos(d)
                if pos and me then spots[#spots + 1] = { d, (pos - me.Position).Magnitude } end
            end
        end
        table.sort(spots, function(a, b) return a[2] < b[2] end)
        for i = 1, math.min(#spots, 6) do
            local p = spots[i][1]
            Garden.walkTo(promptPos(p))
            Garden.hold("Garden Pot")
            local t0 = os.clock()
            repeat task.wait(0.1) until p.Enabled or os.clock() - t0 > 2
            if p.Enabled then
                firePrompt(p)
                task.wait(1.5)
                if Garden.myPot() then return true end
            end
        end
        return Garden.myPot() ~= nil
    end

    -- ── dirt: run the game's own pour with the bag held over the pot ──
    local function gameFunction(name)
        if not (getgc and debug and debug.getupvalue) then return nil end
        for _, f in ipairs(getgc(false)) do
            if type(f) == "function" and (not islclosure or islclosure(f)) then
                local ok, n = pcall(debug.info, f, "n")
                if ok and n == name and (debug.info(f, "s") or ""):find("Core.Gardening") then return f end
            end
        end
    end
    function Garden.fill(force)
        local pot = Garden.myPot()
        if not pot then return false, "no pot placed" end
        if pot.HasDirt and not force then return true end
        if Garden.has("Dirt Bag") == 0 then return false, "no Dirt Bag" end
        local p = Garden.myPrompt("Fill with dirt")
        if not p then return false, "fill prompt not found" end
        Garden.walkTo(promptPos(p))
        Garden.hold("Dirt Bag")
        local since = os.clock()
        Garden.use(p)
        local start = Garden.waitStart("Dirt", since, 6)
        if not start then return false, "pour didn't start" end
        return Garden.pour(start, since)
    end
    -- runs the game's own pour on an open dirt session
    function Garden.pour(start, since)
        task.wait(0.8)
        local pourStart = gameFunction("pourStart")
        local session = pourStart and debug.getupvalue(pourStart, 1)
        if not (pourStart and type(session) == "table" and session.Bag) then return false, "pour helper unavailable" end
        task.spawn(function()
            if setthreadidentity then setthreadidentity(2) end
            pcall(pourStart, session, false)
        end)
        local pin = RunService.RenderStepped:Connect(function()
            local bag, goal = session.Bag, session.Goal
            if bag and bag.Parent and goal then
                local pv = bag:GetPivot()
                bag:PivotTo(CFrame.new(goal.X, pv.Y, goal.Z) * pv.Rotation)
            end
        end)
        local t0 = os.clock()
        repeat task.wait(0.2) until Garden.completed(start.Token, since) or os.clock() - t0 > 8
        pin:Disconnect()
        task.wait(1)
        -- the game chains straight into planting: close that, Garden.plant picks the seed itself
        local nxt = Garden.waitStart("Seed", since, 1.5)
        if nxt and GardenR then GardenR:FireServer("GrowingInput", { Token = nxt.Token, Action = "Close", Version = nxt.Version }) task.wait(1) end
        local after = Garden.myPot()
        return after and after.HasDirt or false
    end

    -- ── planting: drop the seed, then cover every mound ──
    function Garden.plant(seedName)
        local pot = Garden.myPot()
        if not pot then return false, "no pot placed" end
        if pot.Seed and pot.Seed ~= "" then return true end
        if Garden.has(seedName) == 0 then return false, "no " .. seedName end
        local p = Garden.myPrompt("Plant a seed")
        if not p then return false, "plant prompt not found" end
        Garden.walkTo(promptPos(p))
        Garden.hold(seedName)
        local since = os.clock()
        Garden.use(p)
        local start = Garden.waitStart("Seed", since, 6)
        if not start then
            -- the pot's dirt is used up (the game opened a dirt pour instead): refill, plant next pass
            local dirt = Garden.waitStart(nil, since, 0.5)
            if dirt and dirt.Kind ~= "Seed" and GardenR then
                if Garden.has("Dirt Bag") == 0 then
                    GardenR:FireServer("GrowingInput", { Token = dirt.Token, Action = "Close", Version = dirt.Version })
                    Garden.buy({ "supply:dirt" })
                    return false, "bought dirt"
                end
                Garden.hold("Dirt Bag")
                Garden.pour(dirt, since)
                return false, "refilled the dirt"
            end
            return false, "planting didn't start"
        end
        -- the pot may pick a different seed than the one asked for: plant it anyway rather than looping
        if start.Seed and start.Seed ~= "" then seedName = start.Seed end
        task.wait(1)
        local cur = Garden.latest(start.Token) or start
        GardenR:FireServer("GrowingInput", { Token = start.Token, Action = "SeedDrop", Version = cur.Version, Offset = Vector2.new(0, 0) })
        task.wait(1.2)
        for i = 1, (start.Count or 4) do
            cur = Garden.latest(start.Token) or cur
            GardenR:FireServer("GrowingInput", { Token = start.Token, Action = "Cover", Version = cur.Version, Index = i })
            task.wait(0.7)
        end
        local t0 = os.clock()
        repeat task.wait(0.2) until Garden.completed(start.Token, since) or os.clock() - t0 > 5
        local after = Garden.myPot()
        return after and after.Seed == seedName or false
    end

    -- ── selling at Big Chop's crate (the game's own Sell All) ──
    function Garden.sellAll()
        local g = gameFolder("Gardening")
        local crate = g and g:FindFirstChild("BigChopCrate", true)
        local prompt = crate and crate:FindFirstChildWhichIsA("ProximityPrompt", true)
        if not prompt then
            -- the crate streams in near the garden
            Garden.walkTo(Vector3.new(-1748, 34, 805))
            task.wait(2)
            crate = g and g:FindFirstChild("BigChopCrate", true)
            prompt = crate and crate:FindFirstChildWhichIsA("ProximityPrompt", true)
        end
        if not prompt then return false, "crate not loaded" end
        local ctl
        pcall(function() ctl = require(LP.PlayerScripts.Core.Gardening:FindFirstChild("ShopController", true)) end)
        if not ctl then return false, "shop controller missing" end
        Garden.walkTo(promptPos(prompt))
        firePrompt(prompt)
        local t0 = os.clock()
        repeat task.wait(0.2) until (ctl.Token and ctl.Snapshot and ctl.Root) or os.clock() - t0 > 6
        if not (ctl.Snapshot and ctl.Snapshot.SellAll) then return false, "crate didn't open" end
        if (ctl.Snapshot.SellAll.Count or 0) == 0 then pcall(function() ctl:Close() end) return false, "nothing to sell" end
        task.wait(1.5)
        local coins0 = tonumber(dataVal("Coins", 0)) or 0
        task.spawn(function()
            if setthreadidentity then setthreadidentity(2) end
            pcall(function() ctl:SendSellAll(ctl.Snapshot.SellAll) end)
        end)
        task.wait(2.5)
        pcall(function() ctl:Close() end)
        return (tonumber(dataVal("Coins", 0)) or 0) > coins0
    end

    -- ── growing / harvest ──
    function Garden.timeLeft()
        local pot = Garden.myPot()
        if not (pot and pot.Duration) then return nil end
        return math.max(0, (tonumber(pot.Duration) or 0) - (tonumber(pot.Elapsed) or 0))
    end
    function Garden.harvest()
        local p = Garden.myPrompt("Harvest fruit")
        if not p then return false, "not ready" end
        -- the prompt only switches on when you're standing at the pot
        Garden.walkTo(promptPos(p))
        local t1 = os.clock()
        repeat task.wait(0.1) until p.Enabled or os.clock() - t1 > 3
        if not p.Enabled then return false, "not ready" end
        local since = os.clock()
        Garden.use(p)
        -- the harvest is a clip phase: snip each stem (ClipAll is ignored until unlocked)
        local start = Garden.waitStart(nil, since, 4)
        if start and GardenR then
            task.wait(0.8)
            for i = 1, (start.Count or 4) do
                local cur = Garden.latest(start.Token) or start
                if cur.Phase == "Complete" then break end
                GardenR:FireServer("GrowingInput", { Token = start.Token, Action = "Clip", Version = cur.Version, Index = i })
                task.wait(0.7)
            end
            local t0 = os.clock()
            repeat task.wait(0.2) until Garden.completed(start.Token, since) or os.clock() - t0 > 6
        end
        return true
    end
end

-- ═══════════════════════════════ GO FISH (D'Arby) ═══════════════════════════════
-- Mapped live 2026-11-21. Remotes.StandStorage:
--   open  D'Arby's "Stand Storage" prompt, then FishStart (also the rematch)
--   play  FishAsk(symbolIndex) on your turn, FishDraw(id) / FishGive(id) when View.Action asks
--   the server animates each step, so moves wait for the table to settle and resend if ignored
local GoFish = {}
do
    local SS = remote("StandStorage")
    local SYM = { "Jelly", "Fish", "Beyond", "Humu", "Shark", "Frog", "Seal", "Bass" }
    local INDEX = {}
    for i, s in ipairs(SYM) do INDEX[s] = i end
    GoFish.events = {}
    GoFish.stats = { games = 0, wins = 0 }
    if SS then
        bind("GoFishEvents", SS.OnClientEvent, function(kind, data)
            if kind == "Fish" or kind == "FishResult" then
                local ev = GoFish.events
                ev[#ev + 1] = data
                if #ev > 200 then table.remove(ev, 1) end
            end
        end)
    end

    function GoFish.open()
        local npcs = gameFolder("NPCs")
        local darby = npcs and npcs:FindFirstChild("Darby")
        if not darby then return false end
        local prompt = darby:FindFirstChild("StandStorageOpen", true)
        if not prompt then return false end
        -- a finished match leaves the table half-open: leave and close before reopening
        if SS then SS:FireServer("FishLeave"); SS:FireServer("Close") end
        task.wait(1.2)
        local pp = promptPos(prompt)
        local hrp = darby:FindFirstChild("HumanoidRootPart")
        local opened = false
        local conn = SS and SS.OnClientEvent:Connect(function(kind) if kind == "Open" then opened = true end end)
        -- stand in front of him (standing inside him blocks the prompt), try other sides if needed
        for _, off in ipairs({ CFrame.new(0, 0, -5), CFrame.new(5, 0, 0), CFrame.new(-5, 0, 0), CFrame.new(0, 0, 5) }) do
            local spot = hrp and (hrp.CFrame * off).Position or (pp + off.Position)
            tpTo(CFrame.lookAt(spot, Vector3.new(pp.X, spot.Y, pp.Z)))
            task.wait(0.8)
            firePrompt(prompt)
            local t0 = os.clock()
            repeat task.wait(0.1) until opened or os.clock() - t0 > 2.5
            if opened then break end
        end
        if conn then conn:Disconnect() end
        return opened
    end
    function GoFish.close()
        if SS then SS:FireServer("FishLeave"); SS:FireServer("Close") end
    end

    -- plays one match; returns "win", "loss" or nil (stopped / timed out)
    function GoFish.play(keepGoing)
        if not SS then return nil end
        table.clear(GoFish.events)
        SS:FireServer("FishStart")
        local view, lastSeq, lastSeqAt = nil, 0, os.clock()
        local sentAt, sentSeq = 0, -1
        local theyHave, missed = {}, {}
        local seen = 0
        local t0 = os.clock()
        local darbyPos
        pcall(function() darbyPos = gameFolder("NPCs").Darby:GetPivot().Position end)
        while keepGoing() and os.clock() - t0 < 400 do
            -- knocked away from the table (death, fling) or the table went quiet: start over
            local me = myHRP()
            if (darbyPos and me and (me.Position - darbyPos).Magnitude > 25) or os.clock() - lastSeqAt > 20 then
                return nil
            end
            -- read everything new
            while seen < #GoFish.events do
                seen += 1
                local data = GoFish.events[seen]
                if type(data) == "table" then
                    if data.Result or data.Winner then
                        local won = data.Winner == "You" or data.Result == "Win" or data.Won == true
                        GoFish.stats.games += 1
                        if won then GoFish.stats.wins += 1 end
                        return won and "win" or "loss"
                    end
                    for _, ev in ipairs(data.Events or {}) do
                        if ev.Seq and ev.Seq > lastSeq then
                            lastSeq, lastSeqAt = ev.Seq, os.clock()
                            if ev.View then view = ev.View end
                            local k = ev.Kind
                            if k == "Ask" and ev.By == "Darby" and ev.Symbol then theyHave[ev.Symbol] = true end
                            -- cards changing hands: he keeps what you gave him, loses what he gave you
                            if k == "Give" and ev.Symbol then
                                if ev.To == "Darby" then theyHave[ev.Symbol] = true else theyHave[ev.Symbol] = nil end
                            end
                            if k == "GoFish" and ev.By == "You" and ev.Symbol then missed[ev.Symbol] = true end
                            if k == "Draw" and ev.By == "Darby" then table.clear(missed) end
                            if k == "Book" and ev.Symbol then theyHave[ev.Symbol] = nil; missed[ev.Symbol] = nil end
                            if k == "Win" or k == "Result" or k == "End" or k == "GameOver" then
                                local won = ev.Winner == "You" or ev.By == "You" or ev.To == "You"
                                GoFish.stats.games += 1
                                if won then GoFish.stats.wins += 1 end
                                return won and "win" or "loss"
                            end
                        end
                    end
                end
            end
            -- act once the table settles; resend if the server didn't move on
            if view and os.clock() - lastSeqAt > 1.6 and (sentSeq ~= lastSeq or os.clock() - sentAt > 4) then
                local act = view.Action
                if act and act.Id then
                    SS:FireServer(tostring(act.Kind):find("Give") and "FishGive" or "FishDraw", act.Id)
                    sentAt, sentSeq = os.clock(), lastSeq
                elseif view.Turn == "You" then
                    -- best ask: something he has, then something he hasn't denied, most copies first
                    local best, bestScore
                    for _, s in ipairs(SYM) do
                        local c = view.Hand and view.Hand[s] or 0
                        if c > 0 then
                            local score = c + (theyHave[s] and 100 or 0) - (missed[s] and 50 or 0)
                            if not bestScore or score > bestScore then best, bestScore = s, score end
                        end
                    end
                    if best then SS:FireServer("FishAsk", INDEX[best]) end
                    sentAt, sentSeq = os.clock(), lastSeq
                end
            end
            task.wait(0.25)
        end
        return nil
    end
end

-- ═══════════════════════════════ BOUNTY ENGINE ═══════════════════════════════
-- Mapped live 2026-11-21 (Remotes.Bounty, Data.Stats.BountyProgress):
--   accept   Bounty:FireServer("Accept", id) for an id from Bounty.GetCurrentBounties
--   steps    Interact / Deliver: personal prompts named Bounty*_<UserId> (BountyLeaderId = you)
--            Summon: enemies spawn with BountyOwnerId = you near TargetPos
--   reward   Bounty:FireServer("ClaimAtPetyr", pendingId) standing at Petyr
local Bounty = {}
do
    local BR = remote("Bounty")
    local BM
    pcall(function() BM = require(Mods:FindFirstChild("Bounty")) end)
    Bounty.done = 0

    function Bounty.progress()
        local ok, t = pcall(function() return HttpService:JSONDecode(dataVal("BountyProgress", "{}")) end)
        if not ok or type(t) ~= "table" then return nil end
        for id, entry in pairs(t) do
            if type(entry) == "table" and not entry.ReadyToClaim then return id, entry end
        end
    end
    function Bounty.board()
        if not BM then return {} end
        local ok, list = pcall(BM.GetCurrentBounties, LP)
        if not ok or type(list) ~= "table" then ok, list = pcall(BM.GetCurrentBounties) end
        return type(list) == "table" and list or {}
    end
    local SAFE = { Interact = true, Deliver = true, Summon = true, Find = true }
    -- world incidents (iced tea, harvest...) run on the same personal prompts; the Jewelry
    -- one is a puzzle screen, so it's left out
    -- mini-game incidents the farm can't play: never pick them, and walk away from one that's active
    -- (IcedTea = pour / drag-the-ice, HeyYa = hold still on the square, Verity = Berity's helper conversation)
    local PUZZLE = { Jewelry = true, IcedTea = true, HeyYa = true, Verity = true, Paco = true }   -- Paco = arm wrestling
    Bounty.PUZZLE = PUZZLE
    function Bounty.simple(b)
        for _, s in ipairs(b.Steps or {}) do
            if s.Type == "Incident" then
                if PUZZLE[s.Scenario] then return false end
            elseif not SAFE[s.Type] then
                return false
            end
        end
        return true
    end
    function Bounty.pick()
        local level = tonumber(dataVal("Level", 0)) or 0
        local best
        for _, b in ipairs(Bounty.board()) do
            local done = BM and BM.HasCompleted and select(2, pcall(BM.HasCompleted, LP, b.Id))
            if not done and (tonumber(b.MinLevel) or 0) <= level and Bounty.simple(b) then
                if not best or #(b.Steps or {}) < #(best.Steps or {}) then best = b end
            end
        end
        return best
    end
    function Bounty.accept(b)
        if BR and b then BR:FireServer("Accept", b.Id) task.wait(1.5) end
        return Bounty.progress() ~= nil
    end
    local function myEnemies()
        local out = {}
        for _, m in ipairs(npcs()) do
            if tonumber(m:GetAttribute("BountyOwnerId")) == LP.UserId and alive(m) then out[#out + 1] = m end
        end
        return out
    end
    local function myPrompts()
        local out = {}
        for _, p in ipairs(allPrompts()) do
            if p:IsA("ProximityPrompt") and p.Enabled and (p:GetAttribute("BountyLeaderId") == LP.UserId or (p.Name:find("^Bounty") and p.Name:find(tostring(LP.UserId), 1, true))) then
                out[#out + 1] = p
            end
        end
        return out
    end
    -- one step of the active bounty; returns a short status line
    function Bounty.step(keepGoing)
        local id, entry = Bounty.progress()
        if not id then return "no bounty" end
        local foes = myEnemies()
        if #foes > 0 then
            local t = nearestFrom(foes, 1e6) or foes[1]
            fightMob(t, keepGoing, "BountyPos")
            return "fighting " .. mobKind(t)
        end
        -- "stand still on the gold square": no prompt, just stand on the incident's spot part
        local objective = tostring(entry.IncidentObjective or ""):lower()
        if objective:find("stand") and objective:find("square") or objective:find("stand still") then
            local party = Workspace:FindFirstChild("Party_" .. LP.UserId, true)
            local inc = party and party:FindFirstChild("Incident_" .. tostring(entry.IncidentScenario), true)
            -- the gold square is outlined by SquareEdge parts: stand in the middle of them
            local sum, n = Vector3.zero, 0
            for _, d in ipairs(inc and inc:GetDescendants() or {}) do
                if d:IsA("BasePart") and d.Name == "SquareEdge" then sum += d.Position; n += 1 end
            end
            local spot
            if n > 0 then
                spot = { Position = sum / n }
            else
                local hs = inc and inc:FindFirstChild("HeySpot", true)
                spot = hs and { Position = hs.Position }
            end
            if spot then
                tpTo(CFrame.new(spot.Position + Vector3.new(0, 3, 0)))
                local phase0 = entry.IncidentPhase
                local t0 = os.clock()
                repeat
                    local r = myHRP()
                    if r then r.AssemblyLinearVelocity = Vector3.zero; r.CFrame = CFrame.new(spot.Position + Vector3.new(0, 3, 0)) end
                    task.wait(0.2)
                    local _, e2 = Bounty.progress()
                until not keepGoing() or not e2 or e2.IncidentPhase ~= phase0 or os.clock() - t0 > 15
                return "stood on the spot"
            end
        end
        local ps = myPrompts()
        if #ps > 0 then
            -- nearest first
            local me = myHRP()
            table.sort(ps, function(a, b)
                local pa, pb = promptPos(a), promptPos(b)
                if not (pa and pb and me) then return false end
                return (pa - me.Position).Magnitude < (pb - me.Position).Magnitude
            end)
            local p = ps[1]
            local pos = promptPos(p)
            if pos then
                if Cfg.TPMode ~= "Instant" then UI.tripSpeed = entry.HasItem and 70 or (Cfg.StoryTravelSpeed or 150) end
                tpTo(CFrame.new(pos + Vector3.new(0, 2, 3), pos))
            end
            -- targets can run (runaway Harvests): stay glued to the prompt while holding its key
            bind("BountyChase", RunService.Heartbeat, function()
                local r, pp = myHRP(), p.Parent and promptPos(p)
                if r and pp then
                    r.AssemblyLinearVelocity = Vector3.zero
                    r.CFrame = CFrame.lookAt(pp + Vector3.new(0, 1.5, 2.2), pp)
                end
            end)
            task.wait(0.3)
            firePrompt(p)
            stop("BountyChase")
            task.wait(1.2)
            return p.ActionText
        end
        local tp = entry.TargetPos
        if type(tp) == "table" and tp.x then
            local pos = Vector3.new(tp.x, tp.y, tp.z)
            local me = myHRP()
            if me and (me.Position - pos).Magnitude > 20 then
                tpTo(CFrame.new(pos + Vector3.new(0, 4, 0)))
            end
            task.wait(1.5)
            return "at the bounty marker"
        end
        task.wait(1)
        return "waiting"
    end
    function Bounty.claim()
        if not (BM and BR) then return false end
        local ok, pending = pcall(BM.GetPendingRewardId, LP)
        if not ok or not pending then return false end
        local petyr = UI.findNPC("Petyr", true)
        if petyr then
            local cf = petyr:GetPivot()
            tpTo(CFrame.lookAt((cf * CFrame.new(0, 0, -4)).Position, cf.Position))
            task.wait(0.6)
            for _, p in ipairs(petyr:GetDescendants()) do
                if p:IsA("ProximityPrompt") and p.Enabled and p.ActionText == "Talk" then firePrompt(p) break end
            end
            task.wait(0.6)
        end
        BR:FireServer("ClaimAtPetyr", pending)
        task.wait(2)
        pcall(function() LP.PlayerGui.Dialogue.Holder.Visible = false end)
        Bounty.done += 1
        return true
    end
    -- full cycle: claim anything pending, accept a doable bounty, work it to the end
    function Bounty.runOne(keepGoing)
        if Bounty.claim() then return "claimed" end
        if not Bounty.progress() then
            local b = Bounty.pick()
            if not b then return "no doable bounty on the board" end
            if not Bounty.accept(b) then return "couldn't accept" end
        end
        -- an active bounty stuck on a mini-game the farm can't play: leave it to run out
        local _, cur = Bounty.progress()
        if cur and PUZZLE[tostring(cur.IncidentScenario)] and tostring(cur.IncidentPhase or "") ~= "" then
            return "no doable bounty on the board"
        end
        -- no change in the bounty's own data (or a target's health) for 100 s = it can't be done from here: leave it
        local function mark()
            local hp = 0
            for _, m in ipairs(myEnemies()) do hp += humOf(m).Health end
            return tostring(dataVal("BountyProgress", "")) .. math.floor(hp)
        end
        local t0, last, lastAt = os.clock(), mark(), os.clock()
        while keepGoing() and Bounty.progress() and os.clock() - t0 < 600 do
            local ok, what = pcall(Bounty.step, keepGoing)
            Bounty.last = tostring(what)
            if not ok then task.wait(1) end
            local now = mark()
            if now ~= last then last, lastAt = now, os.clock() end
            if os.clock() - lastAt > 100 then stop("BountyPos") stop("BountyChase") return "stuck: " .. Bounty.last end
            local _, e = Bounty.progress()
            if e and PUZZLE[tostring(e.IncidentScenario)] and tostring(e.IncidentPhase or "") ~= "" then break end
        end
        task.wait(1)
        -- only "done" when the game has a reward waiting (failed / timed-out bounties were counted as done)
        return Bounty.claim() and "done" or "ended without a reward"
    end
end

-- ═══════════════════════════════ LENNY'S COP CAR (1000 XP / 60s) ═══════════════════════════════
-- Mapped live 2026-11-22: Lenny "Start Quest" LENNY_COP_CAR spawns a cop car owned by you
-- (QuestVehicleOwner), board it (CopCar_Take), park it in the Scrap lift's "Vehicle Bay"
-- (|X| <= 3, |Z| <= 6 in bay space, checked server side), hop out and Vehicles:FireServer("MechanicScrap").
do
    local CC = {}
    Bounty.copCar = CC
    CC.done = 0
    local QR, VR = remote("Quest"), remote("Vehicles")
    local QM
    pcall(function() QM = require(Mods:FindFirstChild("Quests")) end)
    local function active() return ("," .. tostring(dataVal("ActiveQuest", "")) .. ","):find(",LENNY_COP_CAR,", 1, true) ~= nil end
    local function myCar()
        local v = gameFolder("Vehicles")
        if not v then return end
        for _, c in ipairs(v:GetChildren()) do
            if c:GetAttribute("QuestVehicle") == "LENNY_COP_CAR" and c:GetAttribute("QuestVehicleOwner") == LP.UserId then return c end
        end
    end
    local function bay()
        local map = gameFolder("Map")
        local shop = map and map:FindFirstChild("Lenny's Mechanic")
        if not shop then return end
        for _, c in ipairs(shop:GetChildren()) do
            if c.Name == "Car Lift" and c:GetAttribute("MechanicLift") == "Scrap" then return c:FindFirstChild("Vehicle Bay", true) end
        end
    end
    local function lenny() return UI.findNPC("Lenny", true) end
    local function atLenny(talk)
        local l = lenny()
        if not l then return false end
        local cf = l:GetPivot()
        tpTo(CFrame.lookAt((cf * CFrame.new(0, 0, -4)).Position, cf.Position))
        task.wait(0.6)
        if talk then
            local p = l:FindFirstChildWhichIsA("ProximityPrompt", true)
            if p then firePrompt(p) end
            task.wait(1.2)
        end
        return true
    end
    local function closeDlg() pcall(function() LP.PlayerGui.Dialogue.Holder.Visible = false end) end
    local function still(car)
        for _, q in ipairs(car:GetDescendants()) do
            if q:IsA("BasePart") then q.AssemblyLinearVelocity = Vector3.zero; q.AssemblyAngularVelocity = Vector3.zero end
        end
    end
    function CC.left()
        local last
        for e in tostring(dataVal("CompletedQuestsTime", "")):gmatch("[^,]+") do
            local id, t = e:match("^(.-)%.(%d+)$")
            if id == "LENNY_COP_CAR" then last = math.max(last or 0, tonumber(t)) end
        end
        return last and math.max(0, last + 3600 - os.time()) or 0
    end
    function CC.waitText()
        local l = CC.left()
        return ("%d:%02d"):format(l // 60, l % 60)
    end
    function CC.ready()
        if active() then return true end
        local lvl = tonumber(dataVal("Level", 0)) or 0
        if not QM or lvl < ((QM.Quests.LENNY_COP_CAR or {}).MinimumLevel or 10) then return false end
        local ok, can = pcall(QM.CanRepeatQuest, LP.Data.Stats, "LENNY_COP_CAR")
        return ok and can == true
    end
    -- one full run; returns a status string
    function CC.run(keepGoing)
        keepGoing = keepGoing or function() return true end
        if not (QR and VR) then return "no remotes" end
        if not active() then
            if not CC.ready() then return "cooldown" end
            if not atLenny(true) then return "can't find Lenny" end
            QR:FireServer("Start Quest", "LENNY_COP_CAR")
            task.wait(2)
            closeDlg()
            if not active() then return "Lenny didn't give the job" end
        end
        local car
        for _ = 1, 20 do car = myCar() if car then break end task.wait(0.5) end
        if not car then
            -- lost / streamed out: Lenny only hands out a new one when you're at his garage
            atLenny(false)
            VR:FireServer("MechanicCopCar")
            for _ = 1, 10 do task.wait(0.5) car = myCar() if car then break end end
        end
        if not car then return "no cop car spawned" end
        local seat = car:FindFirstChild("DriverSeat", true)
        local char = LP.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (seat and hum) then return "no seat" end
        for _ = 1, 4 do
            if hum.SeatPart == seat or not keepGoing() then break end
            char:PivotTo(CFrame.lookAt((seat.CFrame * CFrame.new(-3.5, 0, 0)).Position, seat.Position))
            local p = seat:FindFirstChild("VehicleBoard")
            for _ = 1, 20 do if p and p.Enabled then break end task.wait(0.15) end
            if p and p.Enabled then firePrompt(p) end
            task.wait(1.5)
        end
        if hum.SeatPart ~= seat then return "couldn't get in the car" end
        local vb = bay()
        if not vb then return "no scrap lift" end
        -- glide the car (you own it while driving): up, across, down into the bay.
        -- it rolls ~3 studs forward when you hop out, so park it 1.5 back.
        local off = car:GetPivot():ToObjectSpace((car:GetBoundingBox()))
        local rot = vb.WorldCFrame - vb.WorldCFrame.Position
        local function goal(y) return (CFrame.new(vb.WorldPosition + Vector3.new(0, y, -1.5)) * rot) * off:Inverse() end
        local from = car:GetPivot()
        local path = { from + Vector3.new(0, math.max(0, vb.WorldPosition.Y + 40 - from.Position.Y), 0), goal(40), goal(3) }
        for _, to in ipairs(path) do
            local n = math.max(6, math.floor((from.Position - to.Position).Magnitude / 4.5))
            for i = 1, n do
                if not car.Parent then return "car lost" end
                car:PivotTo(from:Lerp(to, i / n))
                still(car)
                task.wait(0.05)
            end
            from = to
        end
        still(car)
        task.wait(1.5)
        hum.Sit = false
        hum.Jump = true
        task.wait(0.25)
        atLenny(false)
        for _ = 1, 15 do
            if not active() or not myCar() then break end
            VR:FireServer("MechanicScrap")
            task.wait(0.4)
        end
        task.wait(1)
        if active() then return "Lenny wouldn't scrap it" end
        CC.done += 1
        if Stats then Stats.Quests = (Stats.Quests or 0) + 1 end
        return "scrapped (+1000 XP)"
    end
end


-- ═══════════════════════════════ QUESTS ═══════════════════════════════
local quests = UI.page("Story Farm", "Main Story · Side Quests", "bars")
local function pivotOf(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then return inst.CFrame end
    if inst:IsA("Attachment") then return inst.WorldCFrame end
    local ok, cf = pcall(inst.GetPivot, inst)
    return ok and cf or nil
end
local function questTargets()
    local out = {}
    for _, fname in ipairs({ "QuestMarkers", "QuestInteractables", "QuestZones" }) do
        local f = gameFolder(fname)
        if f then for _, c in ipairs(f:GetChildren()) do out[#out + 1] = c end end
    end
    return out
end
;(function()
local QuestR = remote("Quest")
local Q = QuestMod

-- ── reading quest state ──
local function activeList()
    local t = {}
    for id in tostring(dataVal("ActiveQuest", "") or ""):gmatch("[^,]+") do t[#t + 1] = id end
    return t
end
local function jsonVal(name)
    local ok, v = pcall(function() return HttpService:JSONDecode(dataVal(name, "[]")) end)
    return ok and type(v) == "table" and v or {}
end
local function completedSet()
    local s = {}
    for q in tostring(dataVal("CompletedQuests", "") or ""):gmatch("[^,]+") do s[q] = true end
    return s
end
local function isStoryish(id)
    return STORY[id] or id:find("^TUTORIAL") or id == "DEFEAT AGENT"
end
-- the story quest you're on, its index in ActiveQuest, and its definition
-- the newest story quest wins: when a step spawns a sub-quest (guards that must be
-- beaten before the deeds can be copied) the game appends it to the end of the list
local function currentStory()
    local list = activeList()
    for i = #list, 1, -1 do
        local id = list[i]
        if isStoryish(id) then
            local def = Q and Q.Quests and Q.Quests[id]
            if def then return id, i, def end
        end
    end
end
local function objectiveState(index, def)
    local prog = jsonVal("QuestObjectives")[index] or {}
    local out = {}
    -- the game's own step order when it has one (Call the Huber before riding it)
    local order = {}
    for i, k in ipairs(def.ObjectiveOrder or {}) do order[k] = i end
    for key, need in pairs(def.Objectives or {}) do
        out[#out + 1] = { key = key, need = tonumber(need) or 1, have = tonumber(prog[key]) or 0, order = order[key] or 99 }
    end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.key < b.key
    end)
    return out
end

local status = { quest = "-", step = "-", note = "" }
local function setStep(s, note) status.step, status.note = s, note or "" end

-- what each "Talked" line is said to, and the lines that must come first
-- (pulled from the game's DialogueInfo module)
local TALK = {
    TutorialJodio = { npc = "TutorialJodio" },
    MerylPhone = { npc = "Meryl Mei Qi" },
    Meryl = { npc = "Meryl Mei Qi", pre = { "MerylPhone" } },
    MerylHowlerDocuments = { npc = "Meryl Mei Qi" },
    MerylStolenItems = { npc = "Meryl Mei Qi" },
    JodioDiamotch = { npc = "Jodio" }, JodioGotIt = { npc = "Jodio" },
    JodioLandDeeds = { npc = "Jodio" }, JodioHospital = { npc = "Jodio" },
    DiamotchEmployee = { npc = "Diamotch Clerk" }, DiamotchClerkBackRoom = { npc = "Diamotch Clerk" },
    DiamotchMistaken = { npc = "Diamotch Clerk" },
    LandRegistryClerk = { npc = "Land Registry Clerk" },
    DiamotchGuardAccuse = { npc = "Diamotch Guard" }, DiamotchGuardDeny = { npc = "Diamotch Guard" },
}

-- ── Huber rides (Call_Huber / Ride_Huber<Stop>) ──
local HuberR = remote("Huber")
local huberState
if HuberR then
    bind("StoryHuber", HuberR.OnClientEvent, function(kind, data)
        if type(data) == "table" and data.State then huberState = data end
        if kind == "Ended" or kind == "RemoveRide" then huberState = nil end
    end)
end
local function huberDoor()
    local rides = gameFolder("Huber")
    rides = rides and rides:FindFirstChild("ActiveRides")
    local car = rides and rides:FindFirstChild("Hubert_" .. LP.UserId)
    if not car then return nil end
    local d = car:FindFirstChild("PassengerSeat") or car:FindFirstChild("PassengerDoor", true)
    return d and d.CFrame or pivotOf(car)
end
local function rideHuber(stop, keepGoing)
    if not HuberR then return false end
    local t0 = os.clock()
    while keepGoing() and os.clock() - t0 < 120 do
        local st = huberState and huberState.State
        if not st then
            setStep("Calling a Huber")
            HuberR:FireServer("Call")
            local t1 = os.clock()
            repeat task.wait(0.3) until huberState or os.clock() - t1 > 8
            if not huberState then task.wait(6) end -- "waiting for time to move again" etc.
        elseif st == "AwaitingBoard" then
            setStep("Boarding the Huber")
            local cf = huberDoor()
            local r = myHRP()
            if cf and r then r.CFrame = cf * CFrame.new(2.5, 0, 0) end
            task.wait(0.5)
            HuberR:FireServer("Board", { Id = huberState.Id })
            task.wait(1.5)
        elseif st == "ChoosingDestination" then
            if not stop then return true end
            setStep("Riding to " .. stop)
            HuberR:FireServer("Choose", { Id = huberState.Id, Stop = stop })
            task.wait(2)
        elseif st == "Departing" and not stop then
            return true
        else
            -- Approaching / Leaving / Transit / Arriving: sit tight, never teleport mid-ride
            task.wait(1)
            if st == "Departing" then return true end
        end
    end
    return false
end

-- ── finding things in the world ──
local SEARCH = { "StoryActors", "NPCs", "QuestInteractables", "QuestZones", "QuestMarkers", "StoryLocations", "Players" }
local function findNamed(name)
    if not name or name == "" then return nil end
    for _, f in ipairs(SEARCH) do
        local folder = gameFolder(f)
        local hit = folder and (folder:FindFirstChild(name) or folder:FindFirstChild(name, true))
        if hit then return hit end
    end
    local g = Workspace:FindFirstChild("Game")
    return g and g:FindFirstChild(name, true)
end
local function trackerCF(def)
    local t = def.Trackers and def.Trackers[1]
    if typeof(t) == "Vector3" then return CFrame.new(t) end
    if typeof(t) == "CFrame" then return t end
    if type(t) == "string" then return pivotOf(findNamed(t)) end
    return nil
end
local function promptsIn(inst)
    local t = {}
    if inst then
        for _, d in ipairs(inst:GetDescendants()) do
            if d:IsA("ProximityPrompt") and d.Enabled then t[#t + 1] = d end
        end
    end
    return t
end
local function promptsNear(pos, radius, skipActions)
    local t = {}
    for _, p in ipairs(promptsMatching(function() return true end)) do
        local pp = promptPos(p)
        if pp and (pp - pos).Magnitude <= radius and not (skipActions and skipActions[p.ActionText]) then
            t[#t + 1] = { p, (pp - pos).Magnitude }
        end
    end
    table.sort(t, function(a, b) return a[2] < b[2] end)
    local out = {}
    for _, x in ipairs(t) do out[#out + 1] = x[1] end
    return out
end
local function goNear(cf, back)
    if not cf then return false end
    local pos = cf.Position
    if Cfg.TPMode ~= "Instant" then
        -- carrying a quest item (diamond, Usagi...) stays at the safe 70 so it is not dropped
        local c = char()
        local carrying = c and (c:GetAttribute("HoldingItem") or c:FindFirstChild("Throwable") or c:GetAttribute("CarryingStoryItem"))
        UI.tripSpeed = carrying and 70 or (Cfg.StoryTravelSpeed or 90)
    end
    tpTo(CFrame.new(pos + Vector3.new(0, 3, 0) + (back or Vector3.new(0, 0, 4)), pos + Vector3.new(0, 3, 0)))
    task.wait(0.4)
    return true
end

-- ── the story engine ──
local SKIP_GENERIC = { Sit = true, Ride = true, Drive = true, Shop = true, ["Change Outfit"] = true, ["Stand Storage"] = true, Tip = true }
local function storyOn() return Cfg.StoryFarm end

local function dialogueOpen()
    local ok, v = pcall(function() return LP.PlayerGui.Dialogue.Holder.Visible end)
    return ok and v
end
local function closeDialogue()
    pcall(function() LP.PlayerGui.Dialogue.Holder.Visible = false end)
end
-- the server only accepts a "Talked" line while you're in that NPC's conversation:
-- stand at the NPC, open the chat through its Talk prompt, then send the lines in order
local function doTalk(target, def)
    local info = TALK[target] or {}
    local npcModel = findNamed(info.npc or target)
    if not npcModel then
        for prefix, npc in pairs({ Jodio = "Jodio", Meryl = "Meryl Mei Qi", Diamotch = "Diamotch Clerk", LandRegistry = "Land Registry Clerk" }) do
            if target:find("^" .. prefix) then npcModel = findNamed(npc); break end
        end
    end
    npcModel = npcModel or UI.findNPC(info.npc or target, true)
    if not npcModel then
        for prefix, npc in pairs({ Jodio = "Jodio", Meryl = "Meryl Mei Qi", Diamotch = "Diamotch Clerk", LandRegistry = "Land Registry Clerk" }) do
            if target:find("^" .. prefix) then npcModel = UI.findNPC(npc, true) break end
        end
    end
    local cf = pivotOf(npcModel) or trackerCF(def)
    if not cf then setStep("Can't find who to talk to", target); task.wait(2); return end
    goNear(cf)
    local talk
    for _, p in ipairs(promptsIn(npcModel)) do if p.ActionText == "Talk" then talk = p; break end end
    if not talk then
        for _, p in ipairs(promptsNear(cf.Position, 14)) do if p.ActionText == "Talk" then talk = p; break end end
    end
    if talk then
        -- stand right on the prompt so no other prompt (same key) is closer
        local pp = promptPos(talk)
        local r = myHRP()
        if pp and r then r.CFrame = CFrame.lookAt(pp + (r.Position - pp).Unit * 2.5 + Vector3.new(0, 0.5, 0), pp) end
        task.wait(0.3)
        if talk:GetAttribute("StoryServerDialogue") then QuestR:FireServer("StoryDialogue", talk) else firePrompt(talk) end
        local t0 = os.clock()
        repeat task.wait(0.2) until dialogueOpen() or os.clock() - t0 > 3
    end
    for _, line in ipairs(info.pre or {}) do
        QuestR:FireServer("Talked", line)
        task.wait(1)
    end
    QuestR:FireServer("Talked", target)
    task.wait(1.5)
    closeDialogue()
end

local function doDefeat(kind, def, index, key)
    local t0 = os.clock()
    -- used by Story Farm, Side Quest Farm and XP Farm (it used to run for Story Farm only, so the others did nothing)
    local function farming() return Cfg.StoryFarm or Cfg.XPFarm or Cfg.SideFarm end
    local questAtStart = Cfg.StoryFarm and status.questId or nil
    -- quests with several camps: cross a camp off after a kill there, so a respawning enemy can't hold us
    local spots = {}
    for _, p in ipairs(type(def.Trackers) == "table" and def.Trackers or {}) do
        local q = typeof(p) == "Vector3" and p or (typeof(p) == "CFrame" and p.Position) or nil
        if q then spots[#spots + 1] = q end
    end
    UI.campDone = UI.campDone or setmetatable({}, { __mode = "k" })
    local campDone = UI.campDone[def] or {}
    UI.campDone[def] = campDone
    local function campOf(pos)
        local best, bd
        for i, q in ipairs(spots) do
            local d = ((pos - q) * Vector3.new(1, 0, 1)).Magnitude
            if d < 250 and (not bd or d < bd) then best, bd = i, d end
        end
        return best
    end
    while farming() and os.clock() - t0 < 150 do
        -- the game moved on (quest done / route skipped): stop right away
        if questAtStart and currentStory() ~= questAtStart then stop("StoryPos"); return true end
        local st = objectiveState(index, def)
        local done = true
        for _, o in ipairs(st) do if o.key == key and o.have < o.need then done = false end end
        if done then return true end
        local list = {}
        for _, m in ipairs(allMobs()) do
            local k = mobKind(m)
            if alive(m) and not skippable(m) and (k == kind or k:find(kind, 1, true) or m.Name:find(kind, 1, true)) then
                local c = #spots > 1 and campOf(hrpOf(m).Position)
                if not (c and campDone[c]) then list[#list + 1] = m end
            end
        end
        local target = nearestFrom(list, 1e6)
        -- far enemies exist but haven't streamed in (no root part yet): fly to them
        local farCF
        if not target then
            local me = myHRP()
            local best
            for _, m in ipairs(npcs()) do
                local h = humOf(m)
                local k = mobKind(m)
                if h and h.Health > 0 and (k == kind or k:find(kind, 1, true)) and not hrpOf(m) then
                    local cf = pivotOf(m)
                    if cf and me and (not best or (cf.Position - me.Position).Magnitude < best) then
                        farCF, best = cf, (cf.Position - me.Position).Magnitude
                    end
                end
            end
        end
        if target then
            setStep("Fighting " .. kind)
            local camp = #spots > 1 and campOf(hrpOf(target).Position)
            local won = fightMob(target, function() return farming() and (not questAtStart or currentStory() == questAtStart) end, "StoryPos")
            if won and camp then campDone[camp] = os.clock() end
        elseif farCF then
            setStep("Flying to " .. kind)
            goNear(farCF)
            task.wait(1)
        else
            -- enemies spawn when you get close to the scene
            setStep("Waiting for " .. kind .. " to spawn")
            if #spots > 1 then
                -- nearest camp not crossed off yet; all done = start over
                local me, pick, pd = myHRP(), nil, nil
                for i, q in ipairs(spots) do
                    local d = me and (me.Position - q).Magnitude or 0
                    if not campDone[i] and (not pd or d < pd) then pick, pd = i, d end
                end
                if not pick then
                    -- every camp visited: let the caller do something else while they respawn
                    table.clear(campDone)
                    UI.defeatEmpty = true
                    return false
                else
                    setStep("Going to camp " .. pick .. "/" .. #spots)
                    goNear(CFrame.new(spots[pick]))
                    npcAt = 0
                    -- give it a few seconds to load; nobody home = next camp
                    local t1, here = os.clock(), false
                    repeat
                        task.wait(0.5)
                        npcAt = 0
                        for _, m in ipairs(allMobs()) do
                            if alive(m) and mobKind(m):find(kind, 1, true) and (hrpOf(m).Position - spots[pick]).Magnitude < 250 then here = true end
                        end
                    until here or os.clock() - t1 > 5 or not farming()
                    if not here then campDone[pick] = os.clock() end
                end
            else
                local cf = trackerCF(def)
                if cf then goNear(cf) end
                task.wait(1.5)
            end
        end
    end
    return false
end

-- story prompts carry a StoryAction attribute (or live in QuestInteractables / are
-- named *StoryPrompt); the right one is the one named after the objective, or else
-- the nearest one to the objective's map position
local spCache, spAt = {}, 0
local function storyPromptList()
    if os.clock() - spAt < 1.5 then return spCache end
    spAt = os.clock()
    local out = {}
    for _, p in ipairs(allPrompts()) do
        -- every live prompt is a candidate; unnamed ones must look like story prompts (checked below)
        if p:IsA("ProximityPrompt") and p.Enabled and p:GetAttribute("StoryPromptAvailable") ~= false then
            out[#out + 1] = p
        end
    end
    spCache = out
    return out
end
-- prompts the game tags with StoryQuestIds="P9_04_..." belong to that quest
-- (dropped diamonds, quest items, scene props): the strongest signal there is
local function taggedFor(p, questId)
    local ids = p:GetAttribute("StoryQuestIds")
    if type(ids) ~= "string" or not questId then return false end
    for qid in ids:gmatch("[^,%s]+") do if qid == questId then return true end end
    return false
end
local function questPrompts(questId)
    local out = {}
    for _, p in ipairs(allPrompts()) do
        -- server-dialogue prompts count even while greyed out: the server opens the scene itself
        if p:IsA("ProximityPrompt") and (p.Enabled or p:GetAttribute("StoryServerDialogue")) and taggedFor(p, questId) then
            local owner = p:GetAttribute("StoryPromptOwnerId")
            if owner == nil or tonumber(owner) == LP.UserId then out[#out + 1] = p end
        end
    end
    return out
end
local function nameMatch(p, name)
    if not name or name == "" then return false end
    local act = p:GetAttribute("StoryAction")
    if act == name then return true end
    if p.Name:find(name, 1, true) then return true end
    local a = p.Parent
    for _ = 1, 4 do
        if not a then break end
        if a.Name:find(name, 1, true) then return true end
        a = a.Parent
    end
    return false
end
local function storyPromptFor(name, nearPos)
    local me = myHRP()
    nearPos = nearPos or (me and me.Position)
    local best, bs
    for _, p in ipairs(storyPromptList()) do
        local pp = p.Parent and promptPos(p)
        local matched = pp and nameMatch(p, name)
        local tagged = pp and taggedFor(p, status.questId)
        -- Sit / Ride etc. are only skipped when they aren't the thing the step names
        local storyish = pp and (p:GetAttribute("StoryAction") or p.Name:find("StoryPrompt")
            or p:FindFirstAncestor("QuestInteractables") or p:FindFirstAncestor("StoryActors"))
        if pp and (matched or tagged or (storyish and not SKIP_GENERIC[p.ActionText])) then
            local d = nearPos and (pp - nearPos).Magnitude or 0
            if matched or tagged or d <= 120 then
                local score = d - (matched and 100000 or 0) - (tagged and 50000 or 0)
                if not bs or score < bs then best, bs = p, score end
            end
        end
    end
    return best
end
-- story travel stays at a carry-safe speed: going faster makes you drop quest items
local function storyTravel(cf)
    if Cfg.TPMode ~= "Instant" then
        -- carrying a quest item (diamond, Usagi...) stays at the safe 70 so it is not dropped
        local c = char()
        local carrying = c and (c:GetAttribute("HoldingItem") or c:FindFirstChild("Throwable") or c:GetAttribute("CarryingStoryItem"))
        UI.tripSpeed = carrying and 70 or (Cfg.StoryTravelSpeed or 90)
    end
    tpTo(cf)
end
local function fireStoryPrompt(p)
    if not p then return false end
    -- stand on it so nothing sharing its key is closer
    local pp = promptPos(p)
    storyTravel(CFrame.new(pp + Vector3.new(0, 2.5, 2.5), pp))
    task.wait(0.4)
    local r = myHRP()
    if r then r.CFrame = CFrame.lookAt(pp + Vector3.new(0, 1, 2.5), pp) end
    task.wait(0.2)
    return firePrompt(p)
end

local function doReach(name, def)
    -- a quest zone with this name, then the quest's own map position, then anything named so
    local zones = gameFolder("QuestZones")
    local zone = zones and zones:FindFirstChild(name)
    local cf = (zone and zone:IsA("BasePart") and zone.CFrame) or trackerCF(def) or pivotOf(findNamed(name))
    if not cf then
        local p = storyPromptFor(name)
        return p and fireStoryPrompt(p) or false
    end
    storyTravel(cf + Vector3.new(0, 2, 0))
    -- walk around inside the zone so Touched / region checks fire
    for i = 1, 6 do
        local r = myHRP()
        if r then r.CFrame = cf * CFrame.new(math.random(-3, 3), 2, math.random(-3, 3)) end
        task.wait(0.35)
    end
    -- "Discover"-style steps are a hidden prompt near the spot
    local p = storyPromptFor(name, cf.Position)
    if p then fireStoryPrompt(p); task.wait(1) end
    return true
end

local function doInteract(name, def)
    local cf = trackerCF(def)
    local p = storyPromptFor(name, cf and cf.Position)
    if not p and cf then
        -- prompts stream in when you're close
        goNear(cf)
        task.wait(1)
        spAt = 0
        p = storyPromptFor(name, cf.Position)
    end
    if p then
        local ok = fireStoryPrompt(p)
        task.wait(1.5)
        return ok
    end
    return false
end

-- labels can be text or a function of the player
local function labelOf(def, key)
    local l = def.ObjectiveLabels and def.ObjectiveLabels[key]
    if type(l) == "function" then
        local ok, v = pcall(l, LP)
        l = ok and v or nil
    end
    return type(l) == "string" and l or tostring(key)
end
-- ═══════════════════ YACHT ARC (chapters 42-47, mapped live 2026-11-23) ═══════════════════
-- The server drives this arc through player attributes: HowlerStoryQuestId, HowlerStoryCheckpointKey,
-- HowlerStoryCheckpoint (the instruction text) and HowlerStoryTarget (where to go).
--   checkpoint  StoryActors.HowlerCheckpointAnchor_<UserId>.HowlerCheckpoint_<Key> (the client hides some
--               of them; the server still takes the trigger). It opens the scene dialogue, whose last line
--               sends Quest "Howler Dialogue Reply", <Key>.
--   ID checks   Quest event "Inspect Driver License" {Token, Key} → "Approve ID Inspection", Token, Key
--   boat        HowlerBoatVehicleId = the raft: take its DriverSeat, then head for the target
-- H opens whatever prompt is closest/focused, so nearby prompts are hidden for the moment of the press.
Bounty.focusFire = function(p)
    local pp = promptPos(p)
    if not pp then return false end
    local muted = {}
    for _, d in ipairs(allPrompts()) do
        if d ~= p and d.Parent and d.Enabled then
            local q = promptPos(d)
            if q and (q - pp).Magnitude < 30 then d.Enabled = false; muted[#muted + 1] = d end
        end
    end
    pcall(function() Camera.CFrame = CFrame.new(pp + Vector3.new(0, 4, 8), pp) end)
    local t0 = os.clock()
    repeat task.wait(0.2) until p.Enabled or os.clock() - t0 > 3
    if not p.Enabled then p.Enabled = true end
    local ok = firePrompt(p)
    task.wait(0.3)
    for _, d in ipairs(muted) do if d.Parent then d.Enabled = true end end
    return ok
end
-- record picks ("Howler Records" {Token, Options} → "Howler Record Choice", Token, name).
-- known answers first; anything else is tried option by option until the server accepts one
local RECORD_ANSWERS = { ["37_IdentifyStaff"] = "Yokohama" }
local recordTried = {}
if QuestR then
    bind("HowlerRecords", QuestR.OnClientEvent, function(kind, data)
        if not Cfg.StoryFarm or type(data) ~= "table" then return end
        local key = tostring(LP:GetAttribute("HowlerStoryCheckpointKey") or "?")
        recordTried[key] = recordTried[key] or {}
        if kind == "Howler Records" and data.Token then
            local pick = RECORD_ANSWERS[key]
            local has = false
            for _, o in pairs(data.Options or {}) do if o == pick then has = true end end
            if not has or recordTried[key][pick] then
                pick = nil
                for _, o in pairs(data.Options or {}) do if not recordTried[key][o] then pick = o break end end
            end
            if pick then
                recordTried[key].last = pick
                task.delay(1, function() QuestR:FireServer("Howler Record Choice", data.Token, pick) end)
            end
        elseif kind == "Howler Records Result" then
            if data.Accepted == false and recordTried[key].last then recordTried[key][recordTried[key].last] = true end
            if data.Accepted then RECORD_ANSWERS[key] = recordTried[key].last or RECORD_ANSWERS[key] end
        end
    end)
    -- the bill alteration is a timing bar (PlayerGui.HowlerCashChallenge ... TrackContent.Target / .Cursor):
    -- press Space while the cursor sits inside the green. The server checks the time, so it has to be real.
    local lastAlter = 0
    bind("HowlerCashTiming", RunService.RenderStepped, function()
        if not Cfg.StoryFarm then return end
        local g = LP.PlayerGui:FindFirstChild("HowlerCashChallenge")
        if not (g and g.Enabled) then return end
        local tc = g:FindFirstChild("TrackContent", true)
        local tg, cu = tc and tc:FindFirstChild("Target"), tc and tc:FindFirstChild("Cursor")
        if not (tg and cu and tg.Visible and cu.Visible and tg.AbsoluteSize.X > 0) then return end
        local cx = cu.AbsolutePosition.X + cu.AbsoluteSize.X / 2
        local a, w = tg.AbsolutePosition.X, tg.AbsoluteSize.X
        if cx > a + w * 0.2 and cx < a + w * 0.8 and os.clock() - lastAlter > 0.5 then
            lastAlter = os.clock()
            task.spawn(tapKey, Enum.KeyCode.Space, 0.03)
        end
    end)
    -- timed steps ("Alter the bills before time runs out") fail and roll the chapter back if you
    -- walk over first, so answer the moment the step starts
    bind("HowlerTimed", LP:GetAttributeChangedSignal("HowlerStoryCheckpointKey"), function()
        if not Cfg.StoryFarm then return end
        local qid, key = LP:GetAttribute("HowlerStoryQuestId"), LP:GetAttribute("HowlerStoryCheckpointKey")
        local def = qid and Q.Quests[qid]
        for _, s in ipairs(def and def.StorySequence or {}) do
            if s.Key == key and s.DialoguePath and tostring(s.Action):lower():find("time") then
                task.delay(0.5, function() QuestR:FireServer("Howler Dialogue Reply", key) end)
            end
        end
    end)
    bind("HowlerIDs", QuestR.OnClientEvent, function(kind, data)
        if kind == "Inspect Driver License" and Cfg.StoryFarm and type(data) == "table" and data.Token then
            task.delay(1.5, function()
                QuestR:FireServer("Approve ID Inspection", data.Token, data.Key)
                task.wait(1)
                pcall(function() require(LP.PlayerScripts.Core.ItemInspection).Close(false) end)
            end)
        end
    end)
end
-- floating crates: Map.ScrapPlatform models tagged StoryCrateScope = "solo:<UserId>" (slots 1-5);
-- one heavy (R) from right beside it breaks it (Destroyed / StoryCrateClaimed)
Bounty.howlerCrates = function()
    local scope = "solo:" .. LP.UserId
    local map = gameFolder("Map")
    local me = myHRP()
    if not (map and me) then return false end
    local best, bd
    for _, d in ipairs(map:GetChildren()) do
        if d:GetAttribute("StoryCrateScope") == scope and not d:GetAttribute("Destroyed") and not d:GetAttribute("StoryCrateClaimed") then
            local ok, cf = pcall(function() return d:GetPivot() end)
            if ok then
                local dd = (cf.Position - me.Position).Magnitude
                if not bd or dd < bd then best, bd = d, dd end
            end
        end
    end
    if not best then return false end
    setStep(("Yacht arc: smashing floating crate %s"):format(tostring(best:GetAttribute("StoryCrateSlot") or "?")))
    local hum = myHum()
    if hum and hum.SeatPart then hum.Sit = false; hum.Jump = true; task.wait(0.4) end
    local cpos = best:GetPivot().Position
    local stand = cpos + Vector3.new(0, 4, 4)
    storyTravel(CFrame.lookAt(stand, cpos))
    bind("CrateHold", RunService.Heartbeat, function()
        local r = myHRP()
        if r then r.AssemblyLinearVelocity = Vector3.zero; r.CFrame = CFrame.lookAt(stand, cpos) end
    end)
    local t0 = os.clock()
    repeat
        tapKey(Enum.KeyCode.R, 0.08)
        task.wait(0.9)
    until best:GetAttribute("Destroyed") or best:GetAttribute("StoryCrateClaimed") or os.clock() - t0 > 8 or not storyOn()
    stop("CrateHold")
    return true
end
Bounty.howlerBoat = function(vid, step)
    -- crates first (you can smash them on foot), then the raft takes you to the yacht
    if tostring(step):lower():find("crate") and Bounty.howlerCrates() then return true end
    local vf = gameFolder("Vehicles")
    local boat
    for _, v in ipairs(vf and vf:GetChildren() or {}) do if v:GetAttribute("VehicleId") == vid then boat = v end end
    if not boat then
        -- raft is gone (rejoined / sank): recall it, else fall back to the checkpoint (talk to Jodio again)
        if LP:GetAttribute("HowlerBoatRecoveryAvailable") then
            for _, d in ipairs(allPrompts()) do
                if d.Parent and d:GetAttribute("StoryAction") == "HowlerBoatRecovery" then
                    setStep("Yacht arc: recalling the raft")
                    local pp = promptPos(d)
                    if pp then storyTravel(CFrame.new(pp + Vector3.new(0, 2.5, 3), pp)) task.wait(0.4) end
                    Bounty.focusFire(d)
                    task.wait(3)
                    return true
                end
            end
        end
        return false
    end
    local seat = boat:FindFirstChild("DriverSeat", true)
    local hum = myHum()
    if hum and seat and hum.SeatPart ~= seat then
        setStep("Yacht arc: taking the raft's wheel")
        local p = seat:FindFirstChild("VehicleBoard")
        local r = myHRP()
        if r then r.CFrame = CFrame.lookAt((seat.CFrame * CFrame.new(0, 2, 2)).Position, seat.Position) end
        task.wait(0.4)
        if p then Bounty.focusFire(p) end
        task.wait(1.5)
        return true
    end
    -- at the wheel: head for the target, smashing floating crates with heavies on the way
    -- (the finale raft drives itself, so leave it alone)
    if LP:GetAttribute("HowlerFinaleActive") then task.wait(1) return true end
    local tgt = LP:GetAttribute("HowlerStoryTarget")
    if typeof(tgt) ~= "Vector3" then task.wait(1) return true end
    setStep("Yacht arc: " .. tostring(step))
    local from = boat:GetPivot()
    local flat = Vector3.new(tgt.X, from.Position.Y, tgt.Z)
    local dist = (flat - from.Position).Magnitude
    if dist > 25 then
        local nextPos = from.Position + (flat - from.Position).Unit * math.min(dist, 12)
        boat:PivotTo(CFrame.lookAt(nextPos, flat))
        for _, q in ipairs(boat:GetDescendants()) do if q:IsA("BasePart") then q.AssemblyLinearVelocity = Vector3.zero end end
    end
    for _, d in ipairs(Workspace:GetChildren()) do
        if d.Name:lower():find("crate") then
            local ok, cf = pcall(function() return d:GetPivot() end)
            if ok and (cf.Position - boat:GetPivot().Position).Magnitude < 30 then tapKey(Enum.KeyCode.R, 0.06) end
        end
    end
    task.wait(0.25)
    return true
end
Bounty.howler = function()
    local qid = LP:GetAttribute("HowlerStoryQuestId")
    local key = LP:GetAttribute("HowlerStoryCheckpointKey")
    if not (qid and key) or not ("," .. tostring(dataVal("ActiveQuest", "")) .. ","):find("," .. qid .. ",", 1, true) then return false end
    local def = Q.Quests[qid]
    local seq
    for _, s in ipairs(def and def.StorySequence or {}) do if s.Key == key then seq = s end end
    local step = tostring(LP:GetAttribute("HowlerStoryCheckpoint") or (seq and seq.Action) or key)
    local low = step:lower()
    local vid = LP:GetAttribute("HowlerFinaleActive") and LP:GetAttribute("HowlerFinaleBoatId") or LP:GetAttribute("HowlerBoatVehicleId")
    local hum = myHum()
    local onBoat = hum and hum.SeatPart and hum.SeatPart:FindFirstAncestorWhichIsA("Model") and hum.SeatPart:FindFirstAncestorWhichIsA("Model"):GetAttribute("VehicleId") == vid
    if low:find("crate") and Bounty.howlerCrates() then return true end
    local boatStep = low:find("driver") or low:find("seat") or low:find("raft") or low:find("drive to")
    if vid and low:find("aboard") then
        -- the finale raft sails itself: just be on it and stay put
        if onBoat then setStep("Yacht arc: " .. step) task.wait(1) return true end
        Bounty.howlerBoat(vid, "board")
        return true
    end
    if vid and boatStep then
        if Bounty.howlerBoat(vid, step) then return true end
    elseif onBoat then
        hum.Sit = false
        hum.Jump = true
        task.wait(0.6)
    end
    -- Key West's pool finish: she sits at a health floor, a heavy knocks her. Which side to hit from depends
    -- on the stand (some push, some pull), so start between her and the pool and flip if she drifts away.
    if low:find("pool") then
        local arena = gameFolder("Map") and gameFolder("Map"):FindFirstChild("KeyWestArena")
        local poolPart = arena and arena:FindFirstChild("Pool", true)
        local kw
        for _, m in ipairs(allMobs()) do if m:GetAttribute("KeyWestStoryBoss") then kw = m end end
        local kr = kw and hrpOf(kw)
        if poolPart and kr then
            setStep("Yacht arc: knocking Key West into the pool")
            local pool = poolPart.Position
            local function flatDist() return (Vector3.new(pool.X, 0, pool.Z) - Vector3.new(kr.Position.X, 0, kr.Position.Z)).Magnitude end
            Bounty.poolSide = Bounty.poolSide or 1
            local stand
            bind("PoolHold", RunService.Heartbeat, function()
                local r = myHRP()
                if r and stand then r.AssemblyLinearVelocity = Vector3.zero; r.CFrame = stand end
            end)
            local start, t0 = flatDist(), os.clock()
            while storyOn() and kr.Parent and os.clock() - t0 < 6 do
                local p = kr.Position
                local dir = Vector3.new(pool.X - p.X, 0, pool.Z - p.Z).Unit
                stand = CFrame.lookAt(p + dir * 3.5 * Bounty.poolSide, p)
                task.wait(0.15)
                tapKey(Enum.KeyCode.R, 0.06)
                task.wait(0.8)
            end
            stop("PoolHold")
            if flatDist() > start + 3 then Bounty.poolSide = -Bounty.poolSide end
            return true
        end
    end
    -- story fights: whoever the story spawned for you (Ningbo, Key West ...)
    if (seq and seq.Encounter) or low:find("defeat") or low:find("knock") then
        local foes = {}
        for _, m in ipairs(allMobs()) do
            if tonumber(m:GetAttribute("StoryOwnerUserId")) == LP.UserId or m:GetAttribute("StoryEncounterCredit")
                or (m:GetAttribute("StoryBoss") and (m:GetAttribute("Target") == LP.Name or tostring(m:GetAttribute("Group")):find("Howler") or tostring(m:GetAttribute("Group")):find("KeyWest"))) then
                foes[#foes + 1] = m
            end
        end
        local t = nearestFrom(foes, 1e6)
        if t then setStep("Yacht arc: " .. step) fightMob(t, storyOn, "StoryPos") return true end
    end
    setStep("Yacht arc: " .. step)
    local actors = gameFolder("StoryActors")
    local anchor = actors and actors:FindFirstChild("HowlerCheckpointAnchor_" .. LP.UserId)
    local p = anchor and anchor:FindFirstChild("HowlerCheckpoint_" .. key, true)
    local tgt = LP:GetAttribute("HowlerStoryTarget")
    if not p then
        -- Key West / finale steps use quest-tagged prompts out in the map (e.g. KeyWestArena "Inspect gap")
        local bd
        for _, d in ipairs(allPrompts()) do
            if d.Parent and d.Enabled and taggedFor(d, qid) then
                local q = promptPos(d)
                local dd = q and (typeof(tgt) == "Vector3" and (q - tgt).Magnitude or 0) or 1e9
                if not bd or dd < bd then p, bd = d, dd end
            end
        end
    end
    if p then
        local pp = promptPos(p)
        storyTravel(CFrame.new(pp + Vector3.new(0, 2.5, 3), pp))
        task.wait(0.4)
        Bounty.focusFire(p)
        task.wait(2)
    elseif typeof(tgt) == "Vector3" then
        storyTravel(CFrame.new(tgt + Vector3.new(0, 3, 0)))
        task.wait(1)
    end
    if seq and seq.DialoguePath then
        QuestR:FireServer("Howler Dialogue Reply", key)
        task.wait(2)
        closeDialogue()
    end
    task.wait(1)
    return true
end

local stuck = {}
local usedTagged = setmetatable({}, { __mode = "k" })
local usedItemFor = {}
local function runStoryStep()
    if Cfg.StoryPlayerPause then
        local me = myHRP()
        for _, p in ipairs(Players:GetPlayers()) do
            local r = me and p ~= LP and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
            if r and (r.Position - me.Position).Magnitude < 25 then
                setStep("Paused: " .. p.DisplayName .. " is right next to you")
                task.wait(2)
                return
            end
        end
    end
    -- the yacht arc runs on its own checkpoint system
    if Bounty.howler() then return end
    -- tutorial first
    if not dataVal("TutorialFinished", true) and not currentStory() then
        local stepN = tonumber(dataVal("TutorialProgress", 0)) or 0
        local ver = LP.Data:GetAttribute("TutorialResetVersion") or 0
        status.quest = "Tutorial (step " .. stepN .. ")"
        if stepN == 7 and (tonumber(dataVal("Points", 0)) or 0) == 0 then
            -- the Stats lesson needs a point to spend: level up on nearby enemies
            setStep("Leveling up for a stat point")
            local target = nearestFrom((function()
                local l = {}
                for _, m in ipairs(allMobs()) do if not isBoss(m) then l[#l + 1] = m end end
                return l
            end)(), 4000)
            if target then fightMob(target, storyOn, "StoryPos") else task.wait(1) end
            return
        end
        if stepN == 7 then
            pcall(function() remote("Data"):InvokeServer("Stats", "Damage", 1) end)
            task.wait(0.5)
        end
        setStep("Advancing tutorial")
        if stepN >= 10 then QuestR:FireServer("Finish Tutorial", ver)
        else QuestR:FireServer("Tutorial Progress", stepN + 1, ver) end
        task.wait(1.5)
        return
    end

    local id, index, def = currentStory()
    if not id then
        -- nothing active: start the next story quest whose prerequisites are done
        local done = completedSet()
        local nextId
        for qid in pairs(select(3, storyProgress())) do
            if not done[qid] then
                local d = Q.Quests[qid]
                local ok = true
                for _, pre in ipairs(d.Prerequisites or {}) do if not done[pre] then ok = false end end
                if ok and (not nextId or qid < nextId) then nextId = qid end
            end
        end
        if not nextId then
            status.quest, status.step = "Story complete", "Every chapter is done"
            if not Bounty.storyDoneNotified then
                Bounty.storyDoneNotified = true
                UI.notify("Story Farm", "Main story complete — turning Story Farm off")
                task.defer(function() UI.setToggle("StoryFarm", false) end)
            end
            task.wait(3)
            return
        end
        status.quest = nextId
        setStep("Starting next chapter")
        QuestR:FireServer("Start Quest", nextId)
        task.wait(2)
        if not currentStory() then
            -- some chapters start from a talk: go to the quest giver
            local giver = Q.Quests[nextId].QuestMapGiver
            if giver then doTalk(giver, Q.Quests[nextId]) end
            setStep("Waiting for the game to give the next chapter", (Q.Quests[nextId].MinLevel and ("needs level " .. Q.Quests[nextId].MinLevel)) or "")
            task.wait(3)
        end
        return
    end

    status.quest = (def.Title or id) .. "  (" .. id:gsub("^P9_", "") .. ")"
    status.questId = id
    -- D'Arby's wager: open his storage and play Go Fish until you win
    if id == "P9_33A_DARBY_WAGER" then
        setStep("Playing Go Fish with D'Arby" .. (GoFish.stats.games > 0 and ("  (%d/%d won)"):format(GoFish.stats.wins, GoFish.stats.games) or ""))
        if not GoFish.open() then setStep("D'Arby's table didn't open, retrying"); task.wait(2); return end
        local res = GoFish.play(function() return storyOn() and currentStory() == id end)
        GoFish.close()
        task.wait(1)
        return
    end
    -- "open the Map app's side quests": the phone reports it with one line
    if def.Objectives and def.Objectives.Open_SideQuestMap then
        local st = objectiveState(index, def)
        for _, o in ipairs(st) do
            if o.key == "Open_SideQuestMap" and o.have < o.need then
                setStep("Opening the side quest map")
                QuestR:FireServer("Opened Side Quests")
                task.wait(1.5)
                return
            end
        end
    end
    -- level gates: grind the closest normal enemies until you get there
    for key, need in pairs(def.Objectives or {}) do
        if key == "Reach Level" and (tonumber(dataVal("Level", 0)) or 0) < (tonumber(need) or 0) then
            -- best XP first: Angelo's daily job (800-4500 XP)
            local okJob, job = pcall(function() return Q.GetAngeloJob(LP.UserId, LP.Data.Stats) end)
            local active = tostring(dataVal("ActiveQuest", ""))
            local okTaken, taken = pcall(function() return Q.AngeloJobTakenToday(LP.Data.Stats) end)
            local angelo = UI.findNPC("Angelo", true)
            local function atAngelo()
                if not angelo then return end
                local cf = angelo:GetPivot()
                tpTo(CFrame.lookAt((cf * CFrame.new(0, 0, -4)).Position, cf.Position))
                task.wait(0.6)
                for _, p in ipairs(angelo:GetDescendants()) do
                    if p:IsA("ProximityPrompt") and p.ActionText == "Talk" then
                        if p:GetAttribute("StoryServerDialogue") then QuestR:FireServer("StoryDialogue", p) else firePrompt(p) end
                        break
                    end
                end
                task.wait(1.2)
            end
            if okJob and job and not active:find(job, 1, true) and okTaken and not taken then
                setStep("Taking Angelo's job: " .. tostring(job))
                atAngelo()
                QuestR:FireServer("Start Quest", job)
                task.wait(2)
                closeDialogue()
                return
            end
            if okJob and job and active:find(job, 1, true) then
                local jdef = Q.Quests[job]
                local jIndex
                for i, a in ipairs(activeList()) do if a == job then jIndex = i end end
                for _, o in ipairs(objectiveState(jIndex, jdef)) do
                    if o.have < o.need then
                        local item = o.key:match("^Has_(.+)$")
                        if item then
                            local have = Garden.has(item)
                            if have < o.need then
                                setStep(("Angelo's job: buying %s (%d/%d)"):format(item, have, o.need))
                                local ids = {}
                                for _ = 1, o.need - have do ids[#ids + 1] = item end
                                Garden.buy(ids)
                            else
                                setStep("Angelo's job: handing over " .. item)
                                atAngelo()
                                local ci, cn = next(jdef.ConsumeItems or {})
                                QuestR:FireServer("Has", ci or item, cn or o.need)
                                task.wait(2)
                                closeDialogue()
                            end
                        elseif o.key == "Complete Bounty" then
                            setStep("Angelo's job: bounty")
                            Bounty.runOne(storyOn)
                        elseif o.key == "Defeat Stand Boss" then
                            setStep("Angelo's job: stand boss")
                            local list = {}
                            for _, m in ipairs(allMobs()) do if isBoss(m) and not claimedByOther(m) then list[#list + 1] = m end end
                            local tgt = nearestFrom(list, 1e6)
                            if tgt then fightMob(tgt, storyOn, "StoryPos") else task.wait(5) end
                        else
                            setStep("Angelo's job: " .. labelOf(jdef, o.key) .. " (needs you)")
                            task.wait(3)
                        end
                        return
                    end
                end
            end
            -- bounties are the XP source (~315 each at level 20; normal mobs give none)
            -- Lenny's cop car: 1000 XP, repeatable every 60 minutes; bounties fill the gap
            local CC = Bounty.copCar
            local lvlNow = tonumber(dataVal("Level", 0)) or 0
            if Cfg.StoryCopCar ~= false and CC and lvlNow >= 10 and ((CC.fails or 0) < 3 or os.clock() - (CC.failAt or 0) > 600) and CC.ready() then
                setStep(("Leveling up: Lenny's cop car  %d / %s"):format(lvlNow, tostring(need)))
                local r = CC.run(storyOn)
                if r:find("scrapped") then CC.fails = 0 else CC.fails = (CC.fails or 0) + 1; CC.failAt = os.clock() end
                CC.last = r
                setStep("Cop car: " .. r)
                task.wait(1)
                return
            end
            -- phone Eliminations: 400 EXP each (players or NPCs), stays in this server
            if Cfg.StoryLevelElims and Bounty.hunt and os.clock() > (Bounty.elimEmptyUntil or 0) then
                setStep(("Leveling up with eliminations: %d / %s"):format(lvlNow, tostring(need)))
                if Bounty.hunt(storyOn, true) ~= "none" then return end
                -- nobody to hunt here: use bounties / bosses for a couple of minutes, then check again
                Bounty.elimEmptyUntil = os.clock() + 120
            end
            local res = "no doable bounty on the board"
            if Cfg.StoryLevelBounties ~= false then
                setStep(("Leveling up with bounties: %s / %s"):format(tostring(dataVal("Level", "?")), tostring(need)))
                res = Bounty.runOne(storyOn)
            end
            if res == "no doable bounty on the board" then
                setStep(("Leveling up: board empty, fighting bosses  %s / %s"):format(tostring(dataVal("Level", "?")), tostring(need)))
                local list = {}
                for _, m in ipairs(allMobs()) do if isBoss(m) and not claimedByOther(m) then list[#list + 1] = m end end
                local target = nearestFrom(list, 1e6)
                if target then fightMob(target, storyOn, "StoryPos") else task.wait(5) end
            end
            return
        end
    end
    -- Bags' Groove extraction: open the minigame and press all five units
    if id == "P9_29_EXTRACT_BAGS_GROOVE" then
        local BG = remote("BagsGrooveMinigame")
        if BG then
            setStep("Extracting Bags' Groove units")
            BG:FireServer("Open")
            task.wait(1.2)
            for i = 1, 5 do BG:FireServer("Click", i) task.wait(0.6) end
            task.wait(1.5)
            pcall(function() LP.PlayerGui.BagsGrooveMinigame.Root.Visible = false end)
            return
        end
    end
    -- steps like "touch the deeds with the Lava Rock" need the item used from the
    -- inventory first: use any owned item the quest text names, once per quest
    do
        local text = tostring(def.Description or "")
        for k in pairs(def.Objectives or {}) do text = text .. " " .. labelOf(def, k) end
        local okInv, list = pcall(function() return HttpService:JSONDecode(dataVal("Inventory", "[]")) end)
        local ItemR = remote("Item")
        for _, it in ipairs(okInv and list or {}) do
            local nm = it.Name
            -- re-use whenever it isn't equipped (fights and respawns put it away), max every 12s
            local equippedFlag = nm and (nm:gsub("%s", "") .. "Equipped")
            local equipped = equippedFlag and char() and char():GetAttribute(equippedFlag) == true
            local key = id .. "|" .. tostring(nm)
            -- only when the text says to use it ("with the Lava Rock", "use the Lava Rock"),
            -- so crops being delivered are never eaten by mistake
            local lower, lname = text:lower(), nm and nm:lower() or ""
            local wantsUse = lower:find("with the " .. lname, 1, true) or lower:find("use the " .. lname, 1, true) or lower:find("using the " .. lname, 1, true)
            if nm and nm ~= "Phone" and #nm > 3 and not nm:find("Arrow") and not nm:find("Seed") and wantsUse
                and not equipped and (not usedItemFor[key] or os.clock() - usedItemFor[key] > 12) and ItemR then
                usedItemFor[key] = os.clock()
                setStep("Using " .. nm)
                ItemR:FireServer("Use", nm, it.ID)
                task.wait(1.5)
            end
        end
    end
    -- anything the game tagged for this quest (a dropped diamond, a quest item) comes first
    for _, p in ipairs(questPrompts(id)) do
        if not (usedTagged[p] and os.clock() < usedTagged[p]) then
            if p:GetAttribute("StoryServerDialogue") then
                -- story NPC scene: stand at the NPC and ask the server to run it
                usedTagged[p] = os.clock() + 12
                setStep("Story scene with " .. (p:FindFirstAncestorWhichIsA("Model") and p:FindFirstAncestorWhichIsA("Model").Name or "NPC"))
                local pp = promptPos(p)
                if pp then storyTravel(CFrame.new(pp + Vector3.new(0, 1, 3.5), pp)) end
                task.wait(0.4)
                QuestR:FireServer("StoryDialogue", p)
                task.wait(2.5)
                closeDialogue()
                return
            elseif p.ActionText ~= "Talk" and p.Enabled then
                usedTagged[p] = os.clock() + 10
                setStep(p.ActionText .. " " .. (p.ObjectText ~= "" and p.ObjectText or "quest item"))
                fireStoryPrompt(p)
                task.wait(1)
                return
            end
        end
    end
    for _, o in ipairs(objectiveState(index, def)) do
        if not storyOn() then return end
        if o.have < o.need then
            local key = o.key
            local sig = id .. "|" .. key .. "|" .. o.have
            local s = stuck[sig] or { n = 0, since = os.clock() }
            stuck[sig] = s
            s.n += 1
            -- only give up after many tries AND a long time on the same step
            if s.n > 12 and os.clock() - s.since > 120 then
                setStep("Stuck on " .. labelOf(def, key), "this step needs you (minigame / cutscene) · press Retry after")
                if not s.told then s.told = true; UI.notify("Story Farm", "Needs you: " .. labelOf(def, key)) end
                task.wait(3)
                return
            end
            local label = labelOf(def, key)
            setStep(label .. ("  %d/%d"):format(o.have, o.need))
            local talked = key:match("^Talked_(.+)$")
            local defeat = key:match("^Defeat (.+)$")
            local reach = key:match("^Reach_(.+)$") or key:match("^Escape_(.+)$") or key:match("^Discover_(.+)$")
            local interact = key:match("^Interact_(.+)$")
            local rideStop = key:match("^Ride_Huber(.+)$")
            if key == "Complete Elimination" then
                -- the phone's Eliminations contract: start one, find the target, beat it
                local PB = remote("PlayerBounties")
                if PB then
                    local contract
                    local conn = PB.OnClientEvent:Connect(function(a) if type(a) == "table" then contract = a end end)
                    PB:FireServer("Sync")
                    task.wait(1)
                    if not contract or contract.State ~= "Active" then PB:FireServer("Start") end
                    local t0 = os.clock()
                    repeat task.wait(0.3) until (contract and contract.State == "Active") or os.clock() - t0 > 6
                    if contract and contract.State == "Active" and contract.Kind ~= "NPC" and Cfg.ElimNPCOnly then
                        -- player target but you only want NPCs: drop it and find a quieter server
                        PB:FireServer("Cancel")
                        setStep("Elimination: hopping for an NPC target")
                        task.wait(1)
                        serverHop()
                        task.wait(10)
                    elseif contract and contract.State == "Active" then
                        local target
                        if contract.Kind == "NPC" then
                            target = contract.Character
                        else
                            local plr = Players:GetPlayerByUserId(tonumber(contract.UserId) or 0)
                            target = plr and plr.Character
                        end
                        setStep("Elimination: " .. tostring(contract.DisplayName or contract.Username or "target") .. (contract.Kind == "NPC" and " (NPC)" or ""))
                        if target and alive(target) then
                            fightMob(target, function() return storyOn() and contract.State == "Active" end, "StoryPos")
                        elseif typeof(contract.Position) == "Vector3" then
                            tpTo(CFrame.new(contract.Position + Vector3.new(0, 4, 0)))
                            task.wait(1)
                        end
                    end
                    conn:Disconnect()
                end
            elseif key == "Complete Side Activity" or key == "Complete Bounty" then
                -- cheapest first: Big Chop's garden side quests, then Petyr's bounties
                local active = tostring(dataVal("ActiveQuest", ""))
                local crops = 0
                for n, c in pairs(inventory()) do if n == "Onion" or n == "Tomato" or n == "Potato" or n:find("Roka") then crops += c end end
                if key == "Complete Side Activity" and active:find("BIG_CHOP_SELL_HARVEST") and crops > 0 then
                    setStep("Side activity: selling the harvest to Big Chop")
                    Garden.sellAll()
                elseif key == "Complete Side Activity" and active:find("BIG_CHOP_GARDEN_GUIDE") and (Garden.has("Onion Seed") > 0 or (Garden.myPot() and Garden.myPot().Seed ~= "")) then
                    setStep("Side activity: Big Chop's garden guide")
                    local pot = Garden.myPot()
                    if not pot then Garden.place()
                    elseif not pot.HasDirt then if Garden.has("Dirt Bag") == 0 then Garden.buy({ "supply:dirt" }) end Garden.fill()
                    elseif pot.Seed == nil or pot.Seed == "" then Garden.plant("Onion Seed")
                    elseif (Garden.timeLeft() or 0) > 0 then stuck[sig] = nil; setStep(("Garden guide: growing, %ds left"):format(math.ceil(Garden.timeLeft()))); task.wait(5)
                    else Garden.harvest() end
                else
                    setStep(("Bounty %d/%d: working the board"):format(o.have, o.need))
                    local res = Bounty.runOne(storyOn)
                    setStep("Bounty: " .. tostring(res))
                    if res == "no doable bounty on the board" then task.wait(10) end
                end
            elseif key:find("^JodioGarden_") then
                -- Jodio's garden job: pot, dirt, his seed, wait, harvest
                local okOrder, order = pcall(function() return Q.JodioGardenOrder(LP.Data.Stats) end)
                local seed = okOrder and type(order) == "table" and order.Seed or "Onion Seed"
                local product = okOrder and type(order) == "table" and order.Product or "Onion"
                local pot = Garden.myPot()
                if key == "JodioGarden_Crop" and Garden.has(product) > 0 then
                    -- hand the crop over: open Jodio's chat, then pick the delivery line
                    setStep("Delivering " .. product .. " to Jodio")
                    local jodio = gameFolder("NPCs") and gameFolder("NPCs"):FindFirstChild("Jodio")
                    local cf = jodio and pivotOf(jodio)
                    if cf then goNear(cf) end
                    local talk
                    for _, p in ipairs(jodio and jodio:GetDescendants() or {}) do
                        if p:IsA("ProximityPrompt") and p.ActionText == "Talk" and (p.Enabled or p:GetAttribute("StoryServerDialogue")) then talk = p end
                    end
                    if talk then
                        if talk:GetAttribute("StoryServerDialogue") then QuestR:FireServer("StoryDialogue", talk) else fireStoryPrompt(talk) end
                        local t0 = os.clock()
                        repeat task.wait(0.2) until dialogueOpen() or os.clock() - t0 > 3
                    end
                    QuestR:FireServer("Jodio Good Stuff")
                    task.wait(2)
                    closeDialogue()
                elseif not pot then
                    if Garden.has("Garden Pot") == 0 or Garden.has("Dirt Bag") == 0 then
                        setStep("Buying a Garden Pot and Dirt Bag from Big Chop")
                        local ids = {}
                        if Garden.has("Garden Pot") == 0 then ids[#ids + 1] = "supply:pot" end
                        if Garden.has("Dirt Bag") == 0 then ids[#ids + 1] = "supply:dirt" end
                        Garden.buy(ids)
                    end
                    setStep("Placing your pot in Big Chop's garden")
                    Garden.place()
                elseif not pot.HasDirt then
                    if Garden.has("Dirt Bag") == 0 then setStep("Buying a Dirt Bag"); Garden.buy({ "supply:dirt" }) end
                    setStep("Filling the pot with dirt")
                    Garden.fill()
                elseif not pot.Seed or pot.Seed == "" then
                    setStep("Planting " .. seed)
                    Garden.plant(seed)
                else
                    local left = Garden.timeLeft() or 0
                    if left > 0 then
                        -- growing is a timer, not a stuck step
                        stuck[sig] = nil
                        setStep(("Growing %s: %ds left"):format(pot.Seed, math.ceil(left)))
                        task.wait(math.min(left, 5))
                    else
                        setStep("Harvesting")
                        Garden.harvest()
                    end
                end
            elseif key == "Call_Huber" then rideHuber(nil, storyOn)
            elseif rideStop then rideHuber(rideStop, storyOn)
            elseif talked then doTalk(talked, def)
            elseif defeat then doDefeat(defeat, def, index, key)
            elseif reach then doReach(reach, def)
            elseif interact then doInteract(interact, def)
            elseif key == "Tutorial_ArrowUnearthed" then doInteract("TutorialArrowSand", def)
            else
                -- anything else: the story prompt named after the step, or nearest to it
                local suffix = key:match("_(.+)$") or key
                if not doInteract(suffix, def) then
                    local cf = trackerCF(def)
                    if cf then goNear(cf) end
                    task.wait(1.5)
                end
            end
            task.wait(0.8)
            return
        end
    end
    task.wait(1)
end

quests:Section("Story Farm")
local storyInfo = quests:Info("")
quests:Toggle("Story Farm", "StoryFarm", "play the main story for you: tutorial, talks, fights, trips and pickups", function(on)
    if not on then stop("StoryFarm"); stop("StoryPos"); tweening = false; return end
    loop("StoryFarm", function()
        while Cfg.StoryFarm do
            local ok, err = pcall(runStoryStep)
            if not ok then setStep("Recovering", tostring(err):sub(1, 80)); task.wait(2) end
            task.wait(0.2)
        end
        stop("StoryPos")
    end)
end, true)
if rawget(Cfg, "StoryTravelSpeed") == nil then Cfg.StoryTravelSpeed = 160 end
quests:Slider("Story Travel Speed", "StoryTravelSpeed", 40, 300, 10, " st/s", "how fast the story farm moves between steps (drops to 70 while carrying quest items)")
quests:Toggle("Eliminations: NPC Only", "ElimNPCOnly", "if the contract picks a real player, cancel it and hop to a server where you get an NPC")
if rawget(Cfg, "StoryCopCar") == nil then Cfg.StoryCopCar = true end
if rawget(Cfg, "StoryLevelBounties") == nil then Cfg.StoryLevelBounties = true end
if rawget(Cfg, "StoryLevelElims") == nil then Cfg.StoryLevelElims = true end
quests:Toggle("Level Gates: Cop Car", "StoryCopCar", "use Lenny's cop car job (+1000 EXP, hourly) when a chapter needs a level")
quests:Toggle("Level Gates: Eliminations", "StoryLevelElims", "use phone Eliminations (+400 EXP each) for level gates, no hopping")
quests:Toggle("Level Gates: Petyr Bounties", "StoryLevelBounties", "fall back to Petyr's bounty board for level gates")
quests:Toggle("Pause Story When Player Near", "StoryPlayerPause", "wait while another player stands right next to you")
quests:Button("Skip Stuck Step", "forget the stuck counter and retry", "Retry", function()
    stuck = {}
    UI.notify("Story Farm", "Retrying")
end)
loop("StoryInfo", function()
    while true do
        pcall(function()
            local d, t = storyProgress()
            storyInfo:Set(("Chapter <b>%d / %d</b>\nQuest: <b>%s</b>\nStep: <b>%s</b>%s"):format(d, t, status.quest, status.step, status.note ~= "" and ("\n<font color='#ffb070'>" .. status.note .. "</font>") or ""))
        end)
        task.wait(0.5)
    end
end)

quests:Section("Side Quests")
local SIDE = {}
pcall(function()
    for qid, d in pairs(Q.Quests) do
        local ok, c = pcall(Q.GetQuestCategory, qid)
        if ok and (c == "Repeatable" or c == "Daily" or c == "One-time") and not qid:find("^TUTORIAL") and qid ~= "DEFEAT AGENT" then
            SIDE[#SIDE + 1] = { label = ("%s  ·  %s"):format(d.Title or qid, c), value = qid }
        end
    end
    table.sort(SIDE, function(a, b) return a.label < b.label end)
end)
if rawget(Cfg, "SidePick") == nil then Cfg.SidePick = "DEFEAT AGENT" end
quests:Dropdown("Side Quest", "SidePick", SIDE, false, "pick a side quest to run on repeat")
quests:Toggle("Side Quest Farm", "SideFarm", "start the picked quest, finish its steps, repeat when it resets", function(on)
    if not on then stop("SideFarm"); stop("StoryPos"); return end
    loop("SideFarm", function()
        while Cfg.SideFarm do
            local qid = Cfg.SidePick
            local list = activeList()
            local index
            for i, a in ipairs(list) do if a == qid then index = i end end
            if not index then
                setStep("Starting " .. qid)
                QuestR:FireServer("Start Quest", qid)
                task.wait(2)
                if not table.find(activeList(), qid) then
                    -- on cooldown or locked: wait and try again
                    task.wait(15)
                end
            else
                local def = Q.Quests[qid]
                for _, o in ipairs(objectiveState(index, def)) do
                    if o.have < o.need and Cfg.SideFarm then
                        local k = o.key
                        local defeat = k:match("^Defeat (.+)$")
                        if defeat then doDefeat(defeat, def, index, k)
                        elseif k:match("^Talked_(.+)$") then doTalk(k:match("^Talked_(.+)$"), def)
                        elseif k:match("^Interact_(.+)$") then doInteract(k:match("^Interact_(.+)$"), def)
                        else
                            local cf = trackerCF(def)
                            if cf then goNear(cf) end
                            local ps = cf and promptsNear(cf.Position, 30, SKIP_GENERIC) or {}
                            if ps[1] then goFire(ps[1]) end
                        end
                        break
                    end
                end
                task.wait(1)
            end
        end
    end)
end, true)

-- ═══════════════════════════════ XP FARM ═══════════════════════════════
-- one switch for levelling: cop car when it's ready (+1000), every side quest in turn (skipping ones on
-- cooldown / locked / stuck and retrying them later), phone Eliminations in this server (+400), then mobs
do
    local xp = UI.page("XP Farm", "Every Quest · Cop Cars · Eliminations", "star")
    xp:Section("XP Farm")
    local xInfo = xp:Info("")
    local xQuest = xp:Info("")
    local X = { skip = {}, quests = 0, cars = 0, elims = 0, kills = 0, cur = "idle", gained = 0 }
    Bounty.xp = X
    for k, v in pairs({ XPQuests = true, XPCopCar = true, XPBounties = true, XPElims = true, XPMobs = true, XPQuestTime = 90 }) do
        if rawget(Cfg, k) == nil then Cfg[k] = v end
    end
    local function xpNow() return tonumber(dataVal("Experience", 0)) or 0 end
    local function lvlNow() return tonumber(dataVal("Level", 0)) or 0 end
    -- can we take this quest at all? (level, items, weather, stand)
    -- every step must be one this farm can really do; driving, gardening, raids and item hunts are not
    local function doable(def)
        local any = false
        for k in pairs(type(def.Objectives) == "table" and def.Objectives or {}) do
            any = true
            k = tostring(k)
            local ok = k:match("^Talked_") or k == "Complete Elimination" or k == "Complete Bounty"
                or (k:match("^Defeat ") and not k:find("Boss"))
            if not ok then return false end
        end
        return any
    end
    local function eligible(def, qid)
        if not def or not doable(def) then return false end
        local xpWorth = type(def.Reward) == "table" and tonumber(def.Reward.Experience) or 0
        if xpWorth <= 0 then return false end
        if not table.find(activeList(), qid) then
            -- Angelo hands out one job at a time
            if def.AngeloJob or qid:find("^ANGELO_JOB") then
                if os.clock() < (X.angeloWait or 0) then return false end
                for _, a in ipairs(activeList()) do if a:find("^ANGELO_JOB") then return false end end
            end
            local ok, can = pcall(Q.CanRepeatQuest, LP.Data.Stats, qid)
            if ok and can == false then return false end
            local g = def.QuestGiver and tostring(def.QuestGiver)
            if g and not (UI.npcBook[g] or UI.findNPC(g)) then return false end
        end
        local need = tonumber(def.MinimumLevel or def.RequiredLevel) or 0
        if lvlNow() < need then return false end
        if def.ConsumeItems or def.RequiredWeather or def.RequiresSubAbility or def.ServerOnly then return false end
        if def.ExcludedStand and tostring(def.ExcludedStand) == tostring(standName()) then return false end
        return true
    end
    local function rewardXP(def)
        return def and type(def.Reward) == "table" and tonumber(def.Reward.Experience) or 0
    end
    -- next quest: the biggest XP reward among the ones you can take right now (benched ones skipped)
    local function nextQuest()
        local best, bestXP
        local active = activeList()
        for _, e in ipairs(SIDE) do
            local until_ = X.skip[e.value]
            if not until_ or os.clock() > until_ then
                local def = Q.Quests[e.value]
                if eligible(def, e.value) then
                    -- finish what's already started first, unless it's one we already got stuck on (e.g. a driving job)
                    local started = table.find(active, e.value) and not (X.stuck and X.stuck[e.value])
                    local v = rewardXP(def) + (started and 100000 or 0)
                    if not bestXP or v > bestXP then best, bestXP = e.value, v end
                end
            end
        end
        return best
    end
    -- quests have a giver you must be near to start them
    local function startQuest(qid, def)
        local giver = def.QuestGiver and UI.findNPC(tostring(def.QuestGiver), true)
        if giver then
            local ok, cf = pcall(giver.GetPivot, giver)
            if ok then goNear(cf) end
        end
        QuestR:FireServer("Start Quest", qid)
        task.wait(1.5)
        if table.find(activeList(), qid) then return true end
        -- some only start from the giver's own Talk prompt
        if giver then
            for _, p in ipairs(giver:GetDescendants()) do
                if p:IsA("ProximityPrompt") and p.Enabled then goFire(p) break end
            end
            task.wait(1.5)
            QuestR:FireServer("Start Quest", qid)
            task.wait(1.5)
        end
        return table.find(activeList(), qid) ~= nil
    end
    -- work one quest until it's handed in, or bench it if it won't start / gets stuck
    local function runQuest(qid)
        local def = Q.Quests[qid]
        if not def then X.skip[qid] = os.clock() + 3600 return end
        X.cur = ("Quest: %s (+%d)"):format(def.Title or qid, rewardXP(def))
        if not table.find(activeList(), qid) then
            if not startQuest(qid, def) then
                -- Angelo said no: his other jobs today will be refused too, stop walking back to him
                if qid:find("^ANGELO_JOB") then X.angeloWait = os.clock() + 1800 end
                X.skip[qid] = os.clock() + 600   -- cooldown, locked or already done: try again in 10 min
                return
            end
        end
        local t0 = os.clock()
        local lastHave = -1
        local keep = function() return Cfg.XPFarm end
        -- contracts and bounties take a while to find someone: give those five minutes without progress
        local patient = false
        for k in pairs(def.Objectives or {}) do k = tostring(k) if k:find("Elimination") or k:find("Bounty") then patient = true end end
        local limit = patient and math.max(300, Cfg.XPQuestTime or 90) or (Cfg.XPQuestTime or 90)
        while Cfg.XPFarm and os.clock() - t0 < limit do
            local index = table.find(activeList(), qid)
            if not index then
                X.quests += 1
                X.skip[qid] = os.clock() + 60   -- give the reset a moment before trying it again
                return
            end
            local worked = false
            local objs = objectiveState(index, def)
            -- any progress resets the time limit (long quests like "3 bounties + 3 eliminations" keep going)
            local have = 0
            for _, o in ipairs(objs) do have += o.have end
            if have > lastHave then lastHave, t0 = have, os.clock() end
            for _, o in ipairs(objs) do
                if o.have < o.need then
                    worked = true
                    local k = o.key
                    local defeat = k:match("^Defeat (.+)$")
                    if k:find("Elimination") then
                        -- phone Eliminations contract, in this server
                        X.cur = ("Quest: %s · elimination %d/%d"):format(def.Title or qid, o.have, o.need)
                        local r = Bounty.hunt and Bounty.hunt(keep, true)
                        if r == "none" then X.skip[qid] = os.clock() + 300 return end
                    elseif k:find("Bounty") then
                        -- Petyr's bounty board
                        X.cur = ("Quest: %s · bounty %d/%d"):format(def.Title or qid, o.have, o.need)
                        local r = Bounty.runOne and Bounty.runOne(keep)
                        if r == "no doable bounty on the board" then X.skip[qid] = os.clock() + 300 return end
                    elseif defeat then
                        UI.defeatEmpty = nil
                        doDefeat(defeat, def, index, k)
                        if UI.defeatEmpty then UI.defeatEmpty = nil X.skip[qid] = os.clock() + 300 return end
                    elseif k:match("^Talked_(.+)$") then doTalk(k:match("^Talked_(.+)$"), def)
                    elseif k:match("^Interact_(.+)$") then doInteract(k:match("^Interact_(.+)$"), def)
                    else
                        local cf = trackerCF(def)
                        if cf then goNear(cf) end
                        local ps = cf and promptsNear(cf.Position, 30, SKIP_GENERIC) or {}
                        if ps[1] then goFire(ps[1]) end
                    end
                    break
                end
            end
            if not worked then
                -- every objective met: hand it in at the tracker / quest giver
                local cf = trackerCF(def)
                if cf then goNear(cf) end
                local ps = cf and promptsNear(cf.Position, 30, SKIP_GENERIC) or {}
                if ps[1] then goFire(ps[1]) end
            end
            task.wait(1)
        end
        -- stuck (no progress at all): it's a job this farm can't do, park it for an hour and stop preferring it
        X.stuck = X.stuck or {}
        X.stuck[qid] = not patient
        X.skip[qid] = os.clock() + (patient and 300 or 3600)
    end
    local function mobFiller()
        X.cur = "Mobs (filler)"
        local list = {}
        for _, m in ipairs(allMobs()) do if not isBoss(m) then list[#list + 1] = m end end
        local t = nearestFrom(list, 1e6)
        if not t then X.cur = "no enemies loaded here, moving on" task.wait(1) return end
        local h = humOf(t)
        local deadline = os.clock() + 25
        fightMob(t, function() return Cfg.XPFarm and os.clock() < deadline end, "XPPos")
        stop("XPPos")
        if h and h.Health <= 0 then X.kills += 1 end
    end
    xp:Toggle("XP Farm", "XPFarm", "level up on autopilot: cop car, every side quest, Eliminations, then mobs", function(on)
        if not on then stop("XPFarm"); stop("XPPos"); stop("StoryPos"); X.cur = "idle"; return end
        X.startXP, X.startAt, X.lastXP, X.startLvl = xpNow(), os.clock(), xpNow(), lvlNow()
        loop("XPFarm", function()
            while Cfg.XPFarm do
                local ok, err = pcall(function()
                    local CC = Bounty.copCar
                    if Cfg.XPCopCar and CC and lvlNow() >= 10 and os.clock() > (X.carWait or 0) and CC.ready() then
                        X.cur = "Cop car (+1000)"
                        local ok2, r = pcall(CC.run, function() return Cfg.XPFarm end)
                        X.lastCar = tostring(r)
                        if ok2 and X.lastCar:find("scrapped") then X.cars += 1
                        else X.carWait = os.clock() + 240 end   -- it failed: do other XP for a while, then retry
                        return
                    end
                    local qid = Cfg.XPQuests and nextQuest()
                    if qid then return runQuest(qid) end
                    if Cfg.XPElims and Bounty.hunt and os.clock() > (X.elimWait or 0) then
                        X.cur = "Elimination (+400)"
                        local before = xpNow()
                        local okH, res = pcall(Bounty.hunt, function() return Cfg.XPFarm end, true)
                        X.lastElim = tostring(res)
                        if xpNow() > before then X.elims += 1 return end
                        if not okH or res == "none" then X.elimWait = os.clock() + 120 end   -- no contracts here: other XP for a bit
                        return
                    end
                    if Cfg.XPBounties and Bounty.runOne and os.clock() > (X.bountyWait or 0) then
                        X.cur = "Petyr's bounties"
                        local okB, res = pcall(Bounty.runOne, function() return Cfg.XPFarm end)
                        X.lastBounty = tostring(res)
                        if okB and (res == "done" or res == "claimed") then X.bounties = (X.bounties or 0) + 1
                        else X.bountyWait = os.clock() + 180 end
                        return
                    end
                    if Cfg.XPMobs then return mobFiller() end
                    X.cur = "waiting for something to do"
                    task.wait(5)
                end)
                if not ok then X.cur = "error: " .. tostring(err):sub(1, 60) task.wait(2) end
                stop("StoryPos")
                task.wait(0.3)
            end
        end)
    end, true)
    xp:Section("XP Sources")
    xp:Toggle("Cop Car Job", "XPCopCar", "Lenny's cop car scrap, +1000 XP every hour (level 10+)")
    xp:Toggle("Every Side Quest", "XPQuests", "run every repeatable, daily and one-time quest you can take")
    xp:Toggle("Petyr's Bounties", "XPBounties", "take bounties from Petyr's board, skipping the mini-game ones")
    xp:Toggle("Eliminations", "XPElims", "phone Eliminations contracts in this server, +400 XP each")
    xp:Toggle("Mobs As Filler", "XPMobs", "kill enemies when nothing else is available")
    xp:Slider("Give Up After", "XPQuestTime", 30, 600, 10, " s", "no progress on a quest for this long = skip it and come back later")
    xp:Button("Retry Benched Quests", "clear the skip list so every quest is tried again now", "Retry", function()
        X.skip = {}
        UI.notify("XP Farm", "All quests will be tried again")
    end)
    loop("XPInfo", function()
        while true do
            pcall(function()
                local now = xpNow()
                -- XP can reset on level up: only count increases
                if X.lastXP and now > X.lastXP then X.gained += now - X.lastXP end
                X.lastXP = now
                local mins = X.startAt and math.max((os.clock() - X.startAt) / 60, 0.01) or 0
                local rate = X.startAt and math.floor(X.gained / mins * 60) or 0
                xInfo:Set(("Doing: <b>%s</b><br/>Level <b>%d</b>  ·  XP gained <b>%d</b>  ·  <b>%d</b>/hour"):format(X.cur, lvlNow(), X.gained, rate))
                local benched = 0
                for _, t in pairs(X.skip) do if os.clock() < t then benched += 1 end end
                xQuest:Set(("Quests done <b>%d</b>  ·  cop cars <b>%d</b>  ·  eliminations <b>%d</b>  ·  mob kills <b>%d</b>  ·  benched quests <b>%d</b>/%d<br/>Last cop car: %s  ·  bounty: %s  ·  elimination: %s"):format(X.quests, X.cars, X.elims, X.kills, benched, #SIDE, tostring(X.lastCar or "-"), tostring(X.lastBounty or "-"), tostring(X.lastElim or "-")))
            end)
            task.wait(1)
        end
    end)
end

quests:Section("Quest Assist")
quests:Button("Go To Quest Marker", "travel to your current objective", "Go", function()
    local _, _, def = currentStory()
    local cf = def and trackerCF(def)
    if not cf then
        local f = gameFolder("QuestMarkers")
        cf = f and f:GetChildren()[1] and pivotOf(f:GetChildren()[1])
    end
    if cf then tpTo(cf + Vector3.new(0, 4, 0)) else UI.notify("Quests", "No objective position right now") end
end)
local QUEST_ACTIONS = { Talk = true, Inspect = true, Scan = true, Copy = true, Open = true, ["Pick Up"] = true, ["Place Usagi"] = true, ["Submit HOWLER Filing"] = true, ["Recover the missing case"] = true, ["Ring the bell"] = true, ["Kick the can"] = true }
quests:Toggle("Auto Quest Prompts", "AutoQuestPrompts", "press talk / inspect / pickup prompts you walk up to", function(on)
    if not on then return stop("AutoQuestPrompts") end
    local used = {}
    loop("AutoQuestPrompts", function()
        while Cfg.AutoQuestPrompts do
            local me = myHRP()
            if me then
                for _, p in ipairs(promptsMatching(function(p) return QUEST_ACTIONS[p.ActionText] end)) do
                    local pos = promptPos(p)
                    if pos and (pos - me.Position).Magnitude <= p.MaxActivationDistance and not (used[p] and os.clock() < used[p]) then
                        used[p] = os.clock() + 8
                        firePrompt(p)
                    end
                end
            end
            task.wait(0.5)
        end
    end)
end, true)
quests:Toggle("Auto Dialogue", "AutoDialogue", "click through conversations (first answer)", function(on)
    if not on then return stop("AutoDialogue") end
    loop("AutoDialogue", function()
        local lastText, lastAt = nil, 0
        while Cfg.AutoDialogue do
            pcall(function()
                local d = LP.PlayerGui:FindFirstChild("Dialogue")
                local holder = d and d.Enabled and d:FindFirstChild("Holder")
                local choices = holder and holder.Visible and holder:FindFirstChild("Choices")
                if not choices then return end
                local b
                for _, c in ipairs(choices:GetChildren()) do
                    if c:IsA("GuiButton") and c.Visible and (not b or c.LayoutOrder < b.LayoutOrder) then b = c end
                end
                if not b then return end
                -- one press per line, after the typewriter has finished
                local lbl = b:FindFirstChildWhichIsA("TextLabel", true)
                local txt = lbl and lbl.Text or b.Name
                if txt == lastText and os.clock() - lastAt < 4 then return end
                lastText, lastAt = txt, os.clock()
                task.wait(0.6)
                for _, c in ipairs(getconnections and getconnections(b.Activated) or {}) do pcall(function() c:Fire() end) end
            end)
            task.wait(0.5)
        end
    end)
end, true)
end)()
-- ═══════════════════════════════ BOUNTY HUNT (phone Eliminations) ═══════════════════════════════
-- Remotes.PlayerBounties: "Sync" / "Start" / "Cancel"; OnClientEvent sends the contract
-- { State = Idle|Searching|Active|Completing, Kind = "NPC" or player, UserId, DisplayName, Level, Character, Position }.
-- 400 EXP per elimination + 20% Mysterious Arrow. Hunted players and visited servers are remembered
-- in Solo/StandOut/_hunt.json so the farm hops to fresh servers instead of chasing the same people.
;(function()
local PB = remote("PlayerBounties")
local hunt = UI.page("Bounty Hunt", "Eliminations · Fresh Servers", "target")
local FILE = "Solo/StandOut/_hunt.json"
local RESUME = "Solo/StandOut/_resume.json"
local function readJson(path)
    local ok, d = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
    return ok and type(d) == "table" and d or nil
end
local function writeJson(path, d)
    if not writefile then return end
    pcall(function()
        if makefolder and isfolder and not isfolder("Solo") then makefolder("Solo") end
        if makefolder and isfolder and not isfolder("Solo/StandOut") then makefolder("Solo/StandOut") end
        writefile(path, HttpService:JSONEncode(d))
    end)
end
local H = readJson(FILE) or {}
H.targets = H.targets or {}   -- [userId] = os.time() of the last kill
H.servers = H.servers or {}   -- [jobId] = os.time() of the last visit
H.kills = H.kills or 0
H.hops = H.hops or 0
H.servers[game.JobId] = os.time()
local function saveH()
    local now = os.time()
    for k, t in pairs(H.targets) do if now - t > 6 * 3600 then H.targets[k] = nil end end
    for k, t in pairs(H.servers) do if now - t > 3 * 3600 then H.servers[k] = nil end end
    writeJson(FILE, H)
end
saveH()

if rawget(Cfg, "HuntRepeatMins") == nil then Cfg.HuntRepeatMins = 30 end
if rawget(Cfg, "HuntKillsPerServer") == nil then Cfg.HuntKillsPerServer = 2 end
if rawget(Cfg, "HuntLevelGap") == nil then Cfg.HuntLevelGap = 15 end
if rawget(Cfg, "HuntChaseSecs") == nil then Cfg.HuntChaseSecs = 90 end
if rawget(Cfg, "HuntHop") == nil then Cfg.HuntHop = true end
if rawget(Cfg, "HuntSkipRepeats") == nil then Cfg.HuntSkipRepeats = true end
if rawget(Cfg, "HuntMinPlayers") == nil then Cfg.HuntMinPlayers = 8 end

local contract = { State = "Idle" }
local status = "Idle"
local serverKills, sessionKills, sessionXP = 0, 0, 0
if PB then
    bind("HuntContract", PB.OnClientEvent, function(a) if type(a) == "table" then contract = a end end)
end

-- hop somewhere new: busiest server we haven't been in lately, and bring the hunt back on after the teleport
local function freshHop(reason)
    -- hard brake: never more than one hop a minute or 12 an hour, whatever asks for it
    H.hopLog = H.hopLog or {}
    local now = os.time()
    local recent = {}
    for _, t in ipairs(H.hopLog) do if now - t < 3600 then recent[#recent + 1] = t end end
    H.hopLog = recent
    if (#recent > 0 and now - recent[#recent] < 60) or #recent >= 12 then
        status = ("Hop on cooldown (%s)"):format(reason)
        task.wait(10)
        return false
    end
    recent[#recent + 1] = now
    status = "Hopping: " .. reason
    H.hops += 1
    saveH()
    -- everything you had running comes back on in the new server
    local on = {}
    for k in pairs(UI.toggles) do if Cfg[k] == true then on[k] = true end end
    local function note(targets) writeJson(RESUME, { user = LP.UserId, at = os.time(), from = game.JobId, to = targets, toggles = on }) end
    -- the fullest 100 are usually all packed, so merge in the other end of the list
    local list, seen = {}, {}
    for _, order in ipairs({ "Desc", "Asc" }) do
        for _, s in ipairs(servers(order)) do
            if not seen[s.id] then seen[s.id] = true list[#list + 1] = s end
        end
    end
    table.sort(list, function(a, b) return a.playing > b.playing end)
    local picks = {}
    for _, s in ipairs(list) do
        if s.id ~= game.JobId and not H.servers[s.id] and s.playing >= (Cfg.HuntMinPlayers or 1) and s.playing <= s.maxPlayers - 3 then picks[#picks + 1] = s end
    end
    if #picks == 0 then
        for _, s in ipairs(list) do if s.id ~= game.JobId and s.playing < s.maxPlayers - 1 then picks[#picks + 1] = s end end
    end
    if #picks == 0 then UI.notify("Bounty Hunt", "No open server found") return false end
    -- shuffle the top few so two hunters don't pile into the same one
    for i = math.min(#picks, 8), 2, -1 do
        local j = math.random(1, i)
        picks[i], picks[j] = picks[j], picks[i]
    end
    UI.queueReload()
    -- a full / closed server fails the teleport: mark it and try the next one
    local failed = false
    local fc = TeleportSvc.TeleportInitFailed:Connect(function(p) if p == LP then failed = true end end)
    for i = 1, math.min(#picks, 6) do
        local s = picks[i]
        failed = false
        note({ [s.id] = true })   -- only that server may pick the resume up
        H.servers[s.id] = os.time()
        UI.notify("Bounty Hunt", ("Hopping (%s) → %d players"):format(reason, s.playing))
        pcall(function() TeleportSvc:TeleportToPlaceInstance(game.PlaceId, s.id, LP) end)
        local t0 = os.clock()
        repeat task.wait(0.25) until failed or os.clock() - t0 > 15
        if not failed then break end
    end
    fc:Disconnect()
    saveH()
    if not failed then
        -- still loading out: leave the note alone; if we're somehow still here after 40s, it never happened
        task.wait(40)
        writeJson(RESUME, {})
        status = "Hop didn't go through, staying"
        return false
    end
    status = "Hop failed, hunting here"
    writeJson(RESUME, {})
    return false
end

local function sync()
    if not PB then return end
    PB:FireServer("Sync")
    task.wait(0.8)
end
local function targetModel()
    if contract.Kind == "NPC" then return contract.Character end
    local plr = Players:GetPlayerByUserId(tonumber(contract.UserId) or 0)
    return plr and plr.Character, plr
end
local function huntOn() return Cfg.BountyHunt end

local function huntOnce(keep, noHop)
    local on = keep or huntOn
    if not PB then status = "No PlayerBounties remote" task.wait(5) return end
    sync()
    if contract.State == "Idle" or contract.State == nil then
        status = "Starting a contract"
        contract.SearchFailed = nil
        PB:FireServer("Start")
        local t0 = os.clock()
        repeat task.wait(0.3) until contract.State == "Active" or contract.SearchFailed or os.clock() - t0 > 12 or not on()
        if contract.SearchFailed then
            -- "No elimination contracts are available right now": nobody huntable in this server
            if Cfg.HuntHop and not noHop then
                freshHop("no targets here")
            else
                status = "No targets in this server, waiting"
                if not noHop then task.wait(20) end
            end
            return "none"
        end
    end
    if contract.State == "Searching" or contract.State == "Completing" then
        status = contract.State == "Searching" and "Searching for a target" or "Wrapping up"
        task.wait(1.5)
        return
    end
    if contract.State ~= "Active" then task.wait(2) return end

    local isNPC = contract.Kind == "NPC"
    local uid = tostring(contract.UserId or "")
    local name = tostring(contract.DisplayName or contract.Username or "target")
    local myLvl = tonumber(dataVal("Level", 0)) or 0
    local theirLvl = tonumber(contract.Level)
    local plrObj = not isNPC and Players:GetPlayerByUserId(tonumber(uid) or 0)
    -- bad target? (repeat, too strong/weak, friend, ignore list, wrong kind)
    local why
    local mode = Cfg.HuntTargets or "Players + NPCs"
    if Cfg.HuntPlayersOnly then mode = "Players Only" end
    if isNPC and mode == "Players Only" then why = "NPC target"
    elseif not isNPC and mode == "NPCs Only" then why = "player target (" .. name .. ")"
    elseif not isNPC and not noHop and Cfg.HuntSkipRepeats and H.targets[uid] and os.time() - H.targets[uid] < (Cfg.HuntRepeatMins or 30) * 60 then why = "already hunted " .. name
    elseif not isNPC and theirLvl and theirLvl > myLvl + (Cfg.HuntLevelGap or 15) then why = name .. " is Lv " .. theirLvl
    elseif not isNPC and theirLvl and theirLvl < (Cfg.HuntMinLevel or 0) then why = name .. " is only Lv " .. theirLvl
    elseif plrObj and Cfg.HuntSkipFriends and select(2, pcall(LP.IsFriendsWith, LP, plrObj.UserId)) == true then why = name .. " is your friend"
    else
        for word in tostring(Cfg.HuntIgnore or ""):gmatch("[^,%s]+") do
            local w = word:lower()
            if name:lower() == w or tostring(contract.Username or ""):lower() == w then why = name .. " is on your ignore list" break end
        end
    end
    if why and Cfg.HuntSkipAction ~= "Fight Anyway" then
        PB:FireServer("Cancel")
        task.wait(1)
        if Cfg.HuntSkipAction == "Re-roll Here" or not (Cfg.HuntHop and not noHop) then
            status = "Skipped: " .. why .. " · re-rolling"
            task.wait(tonumber(Cfg.HuntRerollWait) or 5)
        else
            freshHop(why)
        end
        return
    end

    -- top up before picking a fight
    local minHP = tonumber(Cfg.HuntStartHP) or 0
    if minHP > 0 and healthPct(char()) < minHP then
        status = ("Healing to %d%% before hunting %s"):format(minHP, name)
        parkAt(retreatCF(), function() return healthPct(char()) >= minHP or not on() end, 60)
    end

    status = ("Hunting %s%s"):format(name, isNPC and " (NPC)" or (theirLvl and (" · Lv " .. theirLvl) or ""))
    local t0 = os.clock()
    local fled = false
    local function fighting()
        if Cfg.HuntFlee and healthPct(char()) < (tonumber(Cfg.HuntFleeHP) or 25) then fled = true return false end
        return on() and contract.State == "Active" and os.clock() - t0 < (Cfg.HuntChaseSecs or 90)
    end
    while fighting() do
        local model = targetModel()
        if model and alive(model) and hrpOf(model) then
            status = ("Fighting %s%s"):format(name, isNPC and " (NPC)" or "")
            fightMob(model, fighting, "HuntPos")
        elseif typeof(contract.Position) == "Vector3" then
            status = "Flying to " .. name
            tpTo(CFrame.new(contract.Position + Vector3.new(0, 6, 0)))
            task.wait(0.8)
        else
            local plr = Players:GetPlayerByUserId(tonumber(contract.UserId) or 0)
            if not isNPC and not plr then break end   -- they left the server
            task.wait(0.5)
        end
        task.wait(0.1)
    end
    stop("HuntPos")
    if fled then
        -- too hurt: get out, heal, and try again (the contract stays open)
        status = "Low HP, backing off from " .. name
        parkAt(retreatCF(), function() return healthPct(char()) >= math.max(70, tonumber(Cfg.HuntStartHP) or 0) or not on() end, 60)
        return
    end
    task.wait(1)
    sync()
    if contract.State == "Active" then
        -- couldn't finish them in time (left, safe zone, stuck): give up on this one
        status = "Gave up on " .. name
        PB:FireServer("Cancel")
        task.wait(1)
        if not isNPC then H.targets[uid] = os.time() saveH() end
        if (Cfg.HuntHop and not noHop) and Cfg.HuntSkipAction == "Hop Server" and not isNPC then freshHop("target got away") end
        return
    end
    -- done
    sessionKills += 1
    serverKills += 1
    H.kills += 1
    sessionXP += 400
    if not isNPC then H.targets[uid] = os.time() end
    saveH()
    Stats.Kills += 1
    if Webhook then pcall(Webhook.post, "Bounty Hunt", ("Eliminated **%s**%s  ·  %d this session"):format(name, isNPC and " (NPC)" or "", sessionKills), "KillPosts") end
    status = "Eliminated " .. name
    if Cfg.HuntNotify then UI.notify("Bounty Hunt", ("Eliminated %s  (+400 EXP)"):format(name)) end
    if Cfg.HuntSafeAfter then
        local cf = retreatCF()
        local r = myHRP()
        if r and cf then r.CFrame = cf end
    end
    local cap = tonumber(Cfg.HuntStopKills) or 0
    if cap > 0 and sessionKills >= cap then
        UI.notify("Bounty Hunt", ("Hit %d kills, stopping"):format(cap))
        UI.setToggle("BountyHunt", false)
        return
    end
    local pause = tonumber(Cfg.HuntPause) or 0
    if pause > 0 then status = ("Eliminated %s · next in %ds"):format(name, pause) task.wait(pause) end
    if (Cfg.HuntHop and not noHop) and serverKills >= (Cfg.HuntKillsPerServer or 2) then
        task.wait(2)
        freshHop(serverKills .. " kills here")
    end
end

Bounty.hunt = huntOnce
hunt:Section("Bounty Hunt")
local tiles = hunt:Tiles({ "Target", "State", "Kills", "EXP Earned", "Hops", "Server Kills" })
hunt:Toggle("Bounty Hunt", "BountyHunt", "take Eliminations contracts from your phone, hunt the target down and collect 400 EXP each", function(on)
    if not on then stop("BountyHunt"); stop("HuntPos"); status = "Idle"; return end
    loop("BountyHunt", function()
        while Cfg.BountyHunt do
            local ok, err = pcall(huntOnce)
            if not ok then status = "Error: " .. tostring(err):sub(1, 60) task.wait(2) end
            task.wait(0.5)
        end
    end)
end, true)
if rawget(Cfg, "HuntTargets") == nil then Cfg.HuntTargets = "Players + NPCs" end
if rawget(Cfg, "HuntSkipAction") == nil then Cfg.HuntSkipAction = "Hop Server" end
if rawget(Cfg, "HuntRerollWait") == nil then Cfg.HuntRerollWait = 5 end
if rawget(Cfg, "HuntMinLevel") == nil then Cfg.HuntMinLevel = 0 end
if rawget(Cfg, "HuntStartHP") == nil then Cfg.HuntStartHP = 60 end
if rawget(Cfg, "HuntFleeHP") == nil then Cfg.HuntFleeHP = 25 end
if rawget(Cfg, "HuntStopKills") == nil then Cfg.HuntStopKills = 0 end
if rawget(Cfg, "HuntPause") == nil then Cfg.HuntPause = 0 end
if rawget(Cfg, "HuntNotify") == nil then Cfg.HuntNotify = true end
hunt:Dropdown("Targets", "HuntTargets", { "Players + NPCs", "Players Only", "NPCs Only" }, false, "which contracts to keep")
hunt:Slider("Chase Time", "HuntChaseSecs", 30, 240, 10, " s", "give up on a target after this long")
hunt:Slider("Stop After Kills", "HuntStopKills", 0, 200, 1, "", "turn the hunt off after this many (0 = never)")
hunt:Slider("Pause Between Kills", "HuntPause", 0, 60, 1, " s", "wait this long before the next contract")
hunt:Toggle("Kill Notifications", "HuntNotify", "pop a notice for every elimination")
hunt:Button("Cancel Contract", "drop the current Eliminations contract", "Cancel", function()
    if PB then PB:FireServer("Cancel") end
end)

hunt:Section("Target Filters")
hunt:Slider("Max Level Gap", "HuntLevelGap", 0, 60, 1, " lv", "skip players this many levels above you")
hunt:Slider("Min Target Level", "HuntMinLevel", 0, 50, 1, " lv", "skip players below this level")
hunt:Toggle("Skip Friends", "HuntSkipFriends", "never hunt people on your friends list")
local ignoreBox = hunt:Input("Ignore List", "names to never hunt, comma separated", "name1, name2")
pcall(function()
    ignoreBox:Set(Cfg.HuntIgnore or "")
    ignoreBox.inst.FocusLost:Connect(function() Cfg.HuntIgnore = ignoreBox.inst.Text end)
end)
hunt:Toggle("Skip Repeat Targets", "HuntSkipRepeats", "never hunt the same player twice inside the window below")
hunt:Slider("Repeat Window", "HuntRepeatMins", 5, 360, 5, " min", "how long a hunted player stays off the list")
hunt:Dropdown("When Skipping", "HuntSkipAction", { "Hop Server", "Re-roll Here", "Fight Anyway" }, false, "what to do with a target the filters reject (Hop needs Auto Hop on)")
hunt:Slider("Re-roll Wait", "HuntRerollWait", 1, 30, 1, " s", "pause before asking for a new target in the same server")

hunt:Section("Hunt Safety")
hunt:Slider("Start At HP", "HuntStartHP", 0, 100, 5, "%", "heal up to this before taking on a target (0 = off)")
hunt:Toggle("Back Off When Low", "HuntFlee", "leave the fight to heal under the HP below, then go back in")
hunt:Slider("Back Off At HP", "HuntFleeHP", 5, 80, 1, "%", "your HP where you pull out")
hunt:Toggle("Hide After Kill", "HuntSafeAfter", "jump to your retreat spot after every elimination")

hunt:Section("Server Reset")
hunt:Toggle("Auto Hop", "HuntHop", "hop to a fresh server after a few kills or for skipped targets (off = stay in this server)")
hunt:Slider("Kills Per Server", "HuntKillsPerServer", 1, 10, 1, "", "how many eliminations before moving on")
hunt:Slider("Min Players", "HuntMinPlayers", 1, 20, 1, "", "only hop into servers with at least this many players")
local loaderBox = hunt:Input("Loader", "your loadstring line, run again after each hop (blank = Solo/StandOut/Zentynal_StandOut.lua)", "loadstring(game:HttpGet(...))()")
pcall(function()
    loaderBox:Set(Cfg.HuntLoader or "")
    loaderBox.inst.FocusLost:Connect(function() Cfg.HuntLoader = loaderBox.inst.Text end)
end)
hunt:Button("Hop Now", "jump to a fresh server and keep hunting", "Hop", function() task.spawn(freshHop, "manual") end)

hunt:Section("History")
local hInfo = hunt:Info("")
hunt:Button("Clear History", "forget hunted players and visited servers", "Clear", function()
    H.targets, H.servers = {}, { [game.JobId] = os.time() }
    saveH()
    UI.notify("Bounty Hunt", "History cleared")
end)

loop("HuntTiles", function()
    while true do
        pcall(function()
            local model = contract.State == "Active" and targetModel()
            local me = myHRP()
            local r = model and hrpOf(model)
            tiles.Target.Text = contract.State == "Active" and tostring(contract.DisplayName or contract.Username or "?") or "-"
            tiles.State.Text = tostring(contract.State or "Idle") .. ((r and me) and ("  " .. math.floor((r.Position - me.Position).Magnitude) .. " st") or "")
            tiles.Kills.Text = sessionKills .. " / " .. H.kills
            tiles["EXP Earned"].Text = tostring(sessionXP)
            tiles.Hops.Text = tostring(H.hops)
            tiles["Server Kills"].Text = tostring(serverKills)
            local n, s = 0, 0
            for _ in pairs(H.targets) do n += 1 end
            for _ in pairs(H.servers) do s += 1 end
            hInfo:Set(("<b>%s</b><br/>Players on cooldown: <b>%d</b>  ·  servers visited (3h): <b>%d</b>"):format(status, n, s))
        end)
        task.wait(0.5)
    end
end)

-- came here from a hunt hop: switch the hunt back on
task.delay(4, function()
    local r = readJson(RESUME)
    if r and next(r) then writeJson(RESUME, {}) end   -- one shot, consumed whether it applies or not
    local here = r and type(r.to) == "table" and r.to[game.JobId]
    if r and here and r.from ~= game.JobId and tonumber(r.user) == LP.UserId and os.time() - (tonumber(r.at) or 0) < 180 then
        for k, v in pairs(r.toggles or {}) do if UI.toggles[k] and v then UI.toggles[k]:Set(true) end end
        UI.notify("Bounty Hunt", "Resumed after hop")
    end
end)
end)()
-- ═══════════════════════════════ RAIDS (Donatello's adventures) ═══════════════════════════════
-- Mapped live 2026-11-23. Remotes.TrainRaid:
--   "OpenBoard" → event "Board" (cooldowns, loot)   ·   "Start" {Raid, Difficulty} at Donatello → raid server
--   event "State" {Objective, Progress, Lives, ...}  ·  HUD: PlayerGui.TrainRaid.Tracker.Title / TitleAlt
--   Purse mini-game: event "Purse" {Token} → "Purse" {Step="Take", Token} (after ~3.2s)
--   Clues/suspects: event "Suspect" {Title, Line, NoAccuse, Index, Token} → "Accuse" {Index, Token}
-- Remotes.Lockpicking: event "Start" {Id} · "Turn"(id, angle) → "Turn" {Allowance 0..1} · "Release"(id) · "End"
-- Train cars live in Map.TrainRaid_<id>.CarNN_<Kind>, one after another along +X.
;(function()
local TR = remote("TrainRaid")
local LK = remote("Lockpicking")
if not TR then return end
local raids = UI.page("Raids", "Donatello's Adventures · Auto Raid", "swords")
local RAIDS = { "Nijimura", "Train", "HighwayStar", "UnderWorld", "Rings" }
local RAID_NAMES = { Nijimura = "Nijimura House (Lv 20+)", Train = "The Train (Lv 35+)", HighwayStar = "Highway Star (Lv 30+)", UnderWorld = "A Tropical Underworld (Lv 35+)", Rings = "77 Rings (Lv 40+)" }
if rawget(Cfg, "RaidPick") == nil then
    local ok, saved = pcall(readfile, "Solo/StandOut/_raidpick.txt")
    Cfg.RaidPick = (ok and RAID_NAMES[saved]) and saved or "Nijimura"
end
if rawget(Cfg, "RaidDifficulty") == nil then Cfg.RaidDifficulty = "Regular" end
if rawget(Cfg, "RaidRerun") == nil then Cfg.RaidRerun = true end

local R = { state = {}, clues = (getgenv and getgenv().__SOraidClues) or {}, suspects = {}, done = 0, status = "Idle", skip = setmetatable({}, { __mode = "k" }) }
if getgenv then getgenv().__SOraidClues = R.clues end
Bounty.raid = R
getgenv().__SOraid = R
local HUDFILE = "Solo/StandOut/_raid.json"

local function inRaid() return LP:GetAttribute("TrainRaidActive") == true end
local function hud(name)
    local ok, t = pcall(function() return LP.PlayerGui.TrainRaid.Tracker[name].TextLabel.Text end)
    return ok and t or ""
end
local function objective() return tostring(R.state.Objective or ""):len() > 0 and tostring(R.state.Objective) or hud("TitleAlt") end
local function carIndex() return tonumber(hud("Title"):match("Car (%d+)/")) or tonumber(hud("Title"):match("Stage (%d+)/")) or 1 end
local function raidMap()
    local map = gameFolder("Map")
    for _, c in ipairs(map and map:GetChildren() or {}) do if c.Name:find("^TrainRaid_") or c.Name:find("^HighwayStarRaid_") or c.Name:find("^NijimuraRaid_") then return c end end
end
local function carModel(i)
    local m = raidMap()
    if not m then return end
    local pre = ("Car%02d_"):format(i)
    for _, c in ipairs(m:GetChildren()) do if c.Name:sub(1, #pre) == pre then return c end end
end
local function hideDialogue() pcall(function() LP.PlayerGui.Dialogue.Holder.Visible = false end) end

-- ── Pesci's fishing hook (car 4, "Hooked"): a map hazard, Car04_Hooked.PescisLine.PesciHook, whose
-- "Fishing Hook" part drifts through the car (~7 st/s) and grabs you. Step away from it when it gets close,
-- and search compartments far from it first (R.hookPos is read by the prompt picker) ──
do
    local nextHook, nextFind, hookPart = 0, 0, nil
    function R.findHook()
        if hookPart and hookPart.Parent then return hookPart end
        if os.clock() < nextFind then return nil end
        nextFind = os.clock() + 1
        hookPart = nil
        local m = raidMap()
        local line = m and m:FindFirstChild("PesciHook", true)
        local h = line and (line:FindFirstChild("Fishing Hook") or line:FindFirstChildWhichIsA("BasePart", true))
        if h and h:IsA("BasePart") then hookPart = h end
        return hookPart
    end
    bind("RaidHookDodge", RunService.Heartbeat, function()
        if not (Cfg.AutoRaid and inRaid()) or os.clock() < nextHook then return end
        nextHook = os.clock() + 0.1
        local hook = R.findHook()
        R.hookPos = hook and hook.Position or nil
        local r = myHRP()
        if not (hook and r) then return end
        local d = r.Position - hook.Position
        local flat = Vector3.new(d.X, 0, d.Z)
        if flat.Magnitude < 12 and math.abs(d.Y) < 10 then
            -- straight away from the hook (cars are narrow, so mostly along the car)
            local away = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
            r.CFrame = r.CFrame + away * (14 - flat.Magnitude)
            R.dodges = (R.dodges or 0) + 1
            nextHook = os.clock() + 0.4
        end
    end)
end

-- click a dialogue response whose text contains any of the given (lowercase) phrases
function R.dialogueClick(phrases)
    local dg = LP.PlayerGui:FindFirstChild("Dialogue")
    if not dg then return false end
    for _, b in ipairs(dg:GetDescendants()) do
        if b:IsA("GuiButton") and b.Visible then
            local txt = b:IsA("TextButton") and b.Text or ""
            if txt == "" then
                local tl = b:FindFirstChildWhichIsA("TextLabel", true)
                txt = tl and tl.Text or ""
            end
            txt = txt:lower()
            for _, ph in ipairs(phrases) do
                if ph ~= "" and txt:find(ph, 1, true) then
                    local fired = false
                    if getconnections then
                        for _, sig in ipairs({ b.MouseButton1Click, b.Activated, b.MouseButton1Down }) do
                            for _, cn in ipairs(getconnections(sig)) do pcall(function() cn:Fire() end) fired = true end
                            if fired then break end
                        end
                    end
                    if not fired and firesignal then pcall(firesignal, b.MouseButton1Click) end
                    return true
                end
            end
        end
    end
    return false
end

-- ── server events ──
bind("RaidEvents", TR.OnClientEvent, function(kind, data)
    if type(data) ~= "table" then return end
    if kind == "State" then
        R.state = data
    elseif kind == "Board" then
        R.board = data
    elseif kind == "Purse" and data.Token and Cfg.AutoRaid then
        -- the purse is a real mini-game now: open the flap, lift items off the top until the paper clip is free,
        -- take the clip. The inspection window's "SEARCH PURSE" button does the next correct move each press,
        -- so press it until the game answers with PurseResult (don't re-open the purse or walk off meanwhile)
        R.purseBusyUntil = os.clock() + 30
        R.purseDone = nil
        task.spawn(function()
            task.wait(0.8)
            for _ = 1, 40 do
                if R.purseDone or not Cfg.AutoRaid then break end
                local btn
                for _, d in ipairs(LP.PlayerGui:GetDescendants()) do
                    if d:IsA("GuiButton") and d.Name == "Action" and d.Visible then
                        local tl = d:FindFirstChildWhichIsA("TextLabel")
                        if tl and tl.Text:upper():find("PURSE") then btn = d break end
                    end
                end
                if btn then
                    local fired = false
                    if getconnections then
                        for _, cn in ipairs(getconnections(btn.Activated)) do pcall(function() cn:Fire() end) fired = true end
                    end
                    if not fired and firesignal then pcall(firesignal, btn.Activated) end
                end
                task.wait(0.55)
            end
            -- nothing happened (window never showed): fall back to the direct take
            if not R.purseDone and Cfg.AutoRaid then TR:FireServer("Purse", { Step = "Take", Token = data.Token }) end
        end)
    elseif kind == "PurseResult" then
        R.purseDone = true
        R.purseBusyUntil = os.clock() + 2   -- let the window close before moving on
    elseif kind == "Suspect" then
        if data.NoAccuse or not data.Token then
            -- a clue: its line, title AND its note (the note often carries the telling detail)
            local c = tostring(data.Line or "") .. " " .. tostring(data.Title or "") .. " " .. tostring(data.Note or "")
            local dup = false
            for _, x in ipairs(R.clues) do if x == c then dup = true end end
            if not dup then R.clues[#R.clues + 1] = c end
            if Cfg.AutoRaid then task.delay(0.6, function() R.dialogueClick({ "leave" }) end) end
        elseif data.Token then
            -- a passenger: keep their line + every answer, keyed by passenger so re-talks don't duplicate
            local idx = data.Index
            pcall(function() if not idx and typeof(data.Model) == "Instance" then idx = data.Model:GetAttribute("TrainRaidPassenger") end end)
            local text = tostring(data.Line or "")
            local answers = {}
            for _, q in ipairs(data.Questions or {}) do
                text = text .. " " .. tostring(q.Answer or "")
                answers[#answers + 1] = tostring(q.Answer or "")
            end
            R.suspects[tostring(idx or data.Token)] = { Index = idx, Token = data.Token, Line = text, Answers = answers, Title = data.Title, Model = data.Model }
            R.lastSuspect = data
            if not Cfg.AutoRaid then return end
            local accuse = R.accuseTarget and tostring(idx) == tostring(R.accuseTarget)
            -- go through the dialogue like a player: ask every question, then accuse or say goodbye
            task.spawn(function()
                task.wait(0.7)
                for _, q in ipairs(data.Questions or {}) do
                    R.dialogueClick({ tostring(q.Question or ""):lower() })
                    task.wait(0.9)
                end
                if accuse then
                    local clicked = R.dialogueClick({ "working for passione" })
                    if not clicked then TR:FireServer("Accuse", { Index = data.Index or idx, Token = data.Token }) end
                    R.accuseTarget = nil
                    R.accusedAt = os.clock()
                else
                    R.dialogueClick({ "get back to your trip", "leave" })
                end
            end)
        end
    end
end)
-- lockpick: sweep the angles (releasing each time so no pick breaks), then turn at the best one
if LK then
    bind("RaidLockpick", LK.OnClientEvent, function(kind, data)
        if kind == "End" then R.picking = nil return end
        if kind ~= "Start" or type(data) ~= "table" or not data.Id or not (Cfg.AutoRaid or Cfg.AutoLockpick) then return end
        R.picking = os.clock()
        task.spawn(function()
            local id, last = data.Id, nil
            local c = LK.OnClientEvent:Connect(function(k, d) if k == "Turn" and type(d) == "table" and d.Id == id then last = tonumber(d.Allowance) end end)
            local function probe(a)
                last = nil
                LK:FireServer("Turn", id, a)
                local t0 = os.clock()
                repeat task.wait(0.03) until last or os.clock() - t0 > 1
                LK:FireServer("Release", id)
                task.wait(0.12)
                return last or 0
            end
            task.wait(0.6)
            local best, ba = -1, 0
            for a = -90, 90, 15 do local v = probe(a) if v > best then best, ba = v, a end end
            for a = ba - 9, ba + 9, 3 do local v = probe(a) if v > best then best, ba = v, a end end
            c:Disconnect()
            LK:FireServer("Turn", id, ba)
        end)
    end)
end

-- ── one step inside a raid ──
local STOP = { the = 1, ["and"] = 1, find = 1, get = 1, your = 1, ["for"] = 1, with = 1, from = 1, this = 1, that = 1 }
local function words(s)
    local w = {}
    for x in tostring(s):lower():gmatch("%a+") do
        if #x > 3 and not STOP[x] then w[(#x > 4 and x:sub(-1) == "s") and x:sub(1, -2) or x] = true end
    end
    return w
end
local used = setmetatable({}, { __mode = "k" })
local function raidFoes(car)
    local out = {}
    local cf = car and car:GetPivot()
    -- the train runs at Y 20000+; the Nijimura house stands at Y ~6800 and has its own enemy group
    local floorY = LP:GetAttribute("TrainRaidKind") == "Nijimura" and 6000 or 20000
    for _, m in ipairs(allMobs()) do
        local g = tostring(m:GetAttribute("Group") or "")
        local hostile = (g:find("Enem") or m:GetAttribute("TrainRaidEnemy") or m:GetAttribute("Boss") or m:GetAttribute("StoryBoss")) and not m:GetAttribute("TrainRaidAmbient")
        -- the disguised suspect ("TrainRaidHidden_*") can't be hurt until it's exposed by an accusation
        local cfgName = tostring(m:GetAttribute("Config") or m.Name)
        local revealed = objective():lower():find("defeat") ~= nil
        if (cfgName:find("Hidden", 1, true) and not revealed) or m:GetAttribute("TrainRaidDormant") or (R.skip[m] and os.clock() < R.skip[m]) then hostile = false end
        local r = hrpOf(m)
        if hostile and r and alive(m) and (not cf or math.abs(r.Position.X - cf.Position.X) < 220) and r.Position.Y > floorY then out[#out + 1] = m end
    end
    return out
end
local function fireNear(p)
    local pp = promptPos(p)
    if not pp then return end
    local r = myHRP()
    if r then r.CFrame = CFrame.lookAt(pp + Vector3.new(0, 1, 3), pp) end
    task.wait(0.35)
    used[p] = os.clock()
    Bounty.focusFire(p)
    task.wait(1.6)
    hideDialogue()
end
function R.step()
    local obj = objective()
    local low = obj:lower()
    local idx = carIndex()
    local car = carModel(idx)
    local cf0 = car and car:GetPivot()
    if R.lastCar ~= idx then
        if R.lastCar then table.clear(R.clues) end
        R.lastCar, R.suspects, R.questionedAt, R.accused = idx, {}, nil, {}
    end
    R.status = ("Car %d · %s"):format(idx, obj:gsub("\n", " · "))
    -- a lockpick is being solved: stand still until it ends
    if R.picking and os.clock() - R.picking < 15 then R.status = "Picking a lock" task.wait(0.5) return end
    -- searching the purse for the paper clip: don't re-open it or head for the door meanwhile
    if R.purseBusyUntil and os.clock() < R.purseBusyUntil then R.status = "Searching the purse for the paper clip" task.wait(0.4) return end
    hideDialogue()
    -- Highway Star stages first (the chase must not stop to fight the swarm)
    if LP:GetAttribute("TrainRaidKind") == "HighwayStar" and R.highway() then return end
    if LP:GetAttribute("TrainRaidKind") == "Nijimura" and R.nijimura() then return end
    -- enemies first
    local foes = raidFoes(car)
    if #foes > 0 then
        local t = nearestFrom(foes, 1e6)
        R.status = "Fighting " .. mobKind(t)
        -- no HP lost for 20s = it can't be hurt right now: leave it for a minute and do the objective
        local h = humOf(t)
        local best, lastDrop = h and h.Health or 0, os.clock()
        fightMob(t, function()
            if h and h.Health < best - 0.5 then best, lastDrop = h.Health, os.clock() end
            -- Nijimura stage 5 is fought in the attic: if we drop out of it, stop and go back up
            local r = myHRP()
            if LP:GetAttribute("TrainRaidKind") == "Nijimura" and carIndex() == 5 and r and r.Position.Y < 6840 then return false end
            return Cfg.AutoRaid and inRaid() and os.clock() - lastDrop < 20
        end, "RaidPos")
        if h and h.Health > 0 and os.clock() - lastDrop >= 20 then R.skip[t] = os.clock() + 60 end
        stop("RaidPos")
        return
    end
    -- "Break through the roof": hit down into the NEXT car's roof from on top (a glowing patch, ~16 studs
    -- past its centre in the run we mapped). Try spots around it and stay on the one where the % drops.
    if low:find("roof") and low:find("break") then
        local nxt = carModel(idx + 1) or car
        if nxt then
            local c = nxt:GetPivot().Position
            local function left() return tonumber(objective():match("(%d+)%%")) or 100 end
            local function roofOn() return Cfg.AutoRaid and inRaid() and objective():lower():find("roof") end
            -- spots: the last one that worked (remembered), the mapped one, then a grid over the roof
            local spots = {}
            local known = getgenv and getgenv().__SOroofSpot
            if known then spots[#spots + 1] = known end
            spots[#spots + 1] = Vector2.new(16, 4)
            for _, x in ipairs({ 10, 22, 4, 28, -4, -10, -16, -22, -28, 34, -34 }) do
                for _, z in ipairs({ 4, -4, 0 }) do spots[#spots + 1] = Vector2.new(x, z) end
            end
            local function hold(off)
                local p = Vector3.new(c.X + off.X, c.Y + 26, off.Y)
                local stand = CFrame.lookAt(p, p + Vector3.new(1, -1.5, 0))
                bind("RaidRoofHold", RunService.Heartbeat, function()
                    local r = myHRP()
                    if r then r.AssemblyLinearVelocity = Vector3.zero; r.CFrame = stand end
                end)
            end
            local function hit() click() task.wait(0.35) tapKey(Enum.KeyCode.R, 0.06) task.wait(0.55) end
            for _, off in ipairs(spots) do
                if not roofOn() then break end
                R.status = ("Breaking the roof (%d%% left) · trying %d,%d"):format(left(), off.X, off.Y)
                hold(off)
                local before = left()
                for _ = 1, 3 do hit() end
                task.wait(0.8)   -- the % arrives a moment after the hit
                if left() < before then
                    -- found it: remember it and keep hammering until the roof gives
                    if getgenv then getgenv().__SOroofSpot = off end
                    local t0 = os.clock()
                    while roofOn() and os.clock() - t0 < 40 do
                        R.status = ("Breaking the roof (%d%% left)"):format(left())
                        hit()
                    end
                    break
                end
            end
            stop("RaidRoofHold")
            return
        end
    end
    -- "Break down the exit door": the locked EndDoor on the far (+X) end of this car, beaten with attacks
    if low:find("break") and car then
        local door, dx
        for _, d in ipairs(car:GetDescendants()) do
            if d.Name == "EndDoor" and d:GetAttribute("DoorLocked") then
                local ok, p = pcall(function() return d:GetPivot().Position end)
                if ok and (not dx or p.X > dx) then door, dx = d, p.X end
            end
        end
        if door then
            local p = door:GetPivot().Position
            R.status = "Breaking the exit door"
            local stand = CFrame.lookAt(Vector3.new(p.X - 4, p.Y, p.Z), Vector3.new(p.X + 5, p.Y, p.Z))
            bind("RaidDoorHold", RunService.Heartbeat, function()
                local r = myHRP()
                if r then r.AssemblyLinearVelocity = Vector3.zero; r.CFrame = stand end
            end)
            local t0 = os.clock()
            while Cfg.AutoRaid and inRaid() and objective():lower():find("break") and os.clock() - t0 < 25 do
                if not useReadySkill() then click() end
                task.wait(0.25)
                tapKey(Enum.KeyCode.R, 0.06)
                task.wait(0.45)
            end
            stop("RaidDoorHold")
            return
        end
    end
    -- walk into the next car
    if low:find("next car") or low:find("enter") and low:find("car") or low:find("move on") then
        local nxt = carModel(idx) or carModel(idx + 1)
        if nxt then
            local cf = nxt:GetPivot()
            local r = myHRP()
            if r then r.CFrame = CFrame.new(cf.Position + Vector3.new(0, 3, 0)) end
        end
        task.wait(1.5)
        return
    end
    -- accuse: talk to every passenger, then pick the one whose description shares the most clue words
    local nSus, nPass = 0, 0
    for _ in pairs(R.suspects) do nSus += 1 end
    for _, m in ipairs(allMobs()) do
        local r = hrpOf(m)
        if m:GetAttribute("TrainRaidPassenger") and r and cf0 and math.abs(r.Position.X - cf0.Position.X) < 90 then nPass += 1 end
    end
    -- clues still unread in this car (Investigate spots we haven't used): read them all before accusing
    local cluesLeft = 0
    for _, p in ipairs(allPrompts()) do
        if p.Enabled and p.ActionText == "Investigate" and not used[p] then
            local pp = promptPos(p)
            if pp and cf0 and math.abs(pp.X - cf0.Position.X) < 90 then cluesLeft += 1 end
        end
    end
    R.cluesLeft = cluesLeft
    local waited = os.clock() - (R.questionedAt or os.clock())
    if cluesLeft > 0 and waited < 90 and (low:find("accuse") or low:find("suspect") or low:find("who")) then
        local me, best, bd = myHRP(), nil, nil
        for _, p in ipairs(allPrompts()) do
            if p.Enabled and p.ActionText == "Investigate" and not used[p] then
                local pp = promptPos(p)
                if pp and me and cf0 and math.abs(pp.X - cf0.Position.X) < 90 then
                    local d = (pp - me.Position).Magnitude
                    if not bd or d < bd then best, bd = p, d end
                end
            end
        end
        if best then
            R.status = ("Reading clues first (%d left)"):format(cluesLeft)
            fireNear(best)
            task.wait(1.2)
            return
        end
    end
    if (low:find("accuse") or low:find("suspect") or low:find("question") or low:find("who")) and nSus > 0
        and ((#R.clues > 0 and cluesLeft == 0 and (nSus >= nPass or waited > 60)) or waited > 90) then
        -- clue words, weighted by how unique they are among the passengers: a word that fits everyone proves nothing
        local cw = {}
        for _, c in ipairs(R.clues) do for w in pairs(words(c)) do cw[w] = true end end
        local df = {}
        for _, s in pairs(R.suspects) do
            for w in pairs(words(tostring(s.Line) .. " " .. tostring(s.Title))) do if cw[w] then df[w] = (df[w] or 0) + 1 end end
        end
        -- score sentence by sentence: a clue word inside a denial ("I don't smoke", "never been there") counts against
        local NEG = { "not ", "n't", "never", " no ", "nothing", "nobody", "none" }
        -- the clues (thread colour, smell, luggage) are about how the culprit LOOKS and never show up in answers;
        -- what gives them away in the recorded cases is dodging the questions (_investigations.json, 2026-11-26)
        local EVASIVE = { "i mean,", "worry about", "confused with", "leave it there", "where did you say", "somebody send", "someone send", "rather keep it", "tells me to", "who's asking", "none of your", "why do you ask", "your business" }
        local function scoreOf(s)
            local sc = 0
            local said = tostring(s.Line):lower()
            for _, cue in ipairs(EVASIVE) do if said:find(cue, 1, true) then sc += 5 end end
            local body = (tostring(s.Line) .. ". " .. tostring(s.Title)):lower()
            for sentence in (body .. "."):gmatch("[^%.!%?]+") do
                local padded = " " .. sentence .. " "
                local neg = false
                for _, n in ipairs(NEG) do if padded:find(n, 1, true) then neg = true break end end
                for w in pairs(words(sentence)) do
                    if cw[w] then sc += (neg and -0.6 or 1) / (df[w] or 1) end
                end
            end
            return sc
        end
        local best, bs, second
        local board = {}
        R.accused = R.accused or {}
        for _, s in pairs(R.suspects) do
            if not R.accused[tostring(s.Index)] then
                local sc = scoreOf(s)
                board[#board + 1] = { idx = s.Index, title = s.Title, score = math.floor(sc * 100) / 100 }
                if not bs or sc > bs then best, second, bs = s, bs, sc elseif not second or sc > second then second = sc end
            end
        end
        bs = bs and math.floor(bs * 10 + 0.5) / 10
        -- keep a log of every investigation (to check wrong picks later): Solo/StandOut/_investigations.json
        pcall(function()
            local path = "Solo/StandOut/_investigations.json"
            local log = isfile and isfile(path) and HttpService:JSONDecode(readfile(path)) or {}
            local sus = {}
            for _, s in pairs(R.suspects) do sus[#sus + 1] = { idx = s.Index, title = s.Title, text = s.Line } end
            log[#log + 1] = { at = os.time(), car = idx, clues = R.clues, suspects = sus, scores = board, picked = best and best.Index }
            while #log > 30 do table.remove(log, 1) end
            writefile(path, HttpService:JSONEncode(log))
            R.lastInvestigation = #log
        end)
        if best then
            R.accused[tostring(best.Index)] = true
            R.status = ("Accusing passenger %s (clue score %s)"):format(tostring(best.Index), tostring(bs))
            -- re-open their questioning; the event handler accuses on the fresh token
            R.accuseTarget = best.Index
            local m = typeof(best.Model) == "Instance" and best.Model
            if not m then
                for _, x in ipairs(allMobs()) do if tostring(x:GetAttribute("TrainRaidPassenger")) == tostring(best.Index) then m = x end end
            end
            local p = m and m:FindFirstChildWhichIsA("ProximityPrompt", true)
            if p then fireNear(p) end
            local t0 = os.clock()
            -- asking every question first takes a few seconds before the accusation is clicked
            repeat task.wait(0.2) until not R.accuseTarget or os.clock() - t0 > 12
            if R.accuseTarget then
                -- no fresh token came back: try the one we have
                TR:FireServer("Accuse", { Index = best.Index, Token = best.Token })
                R.accuseTarget = nil
            end
            task.wait(2)
            local o2 = objective():lower()
            -- note in the log whether that was the right person (the objective moves on when it is)
            pcall(function()
                local path = "Solo/StandOut/_investigations.json"
                local log = HttpService:JSONDecode(readfile(path))
                local e = log[#log]
                if e then e.result = o2:find("passione") and "right" or (o2:find("angry") and "wrong" or "unclear") e.after = o2 end
                writefile(path, HttpService:JSONEncode(log))
            end)
            if not o2:find("question") then R.suspects, R.questionedAt = {}, nil end
            return
        end
    end
    if low:find("question") then R.questionedAt = R.questionedAt or os.clock() end
    -- prompts in this car, scored against the objective's words
    local ow = words(obj)
    local cf = car and car:GetPivot()
    local best, bs
    local me = myHRP()
    for _, p in ipairs(allPrompts()) do
        if p.Parent and p.Enabled then
            local pp = promptPos(p)
            local inRoom = p:FindFirstAncestorWhichIsA("Model") and p:GetFullName():find("%.Room_Train", 1) ~= nil
            if pp and (inRoom or (pp.Y > 20000 and (not cf or math.abs(pp.X - cf.Position.X) < 90))) then
                local hay = (p:GetFullName() .. " " .. p.ActionText .. " " .. p.ObjectText):lower()
                local s = 0
                for w in pairs(ow) do if hay:find(w, 1, true) then s += 10 end end
                if low:find("talk") and p.ActionText == "Talk" then s += 6 end
                if low:find("clue") and p.ActionText == "Investigate" then s += 8 end
                if low:find("lock") and p.ActionText:lower():find("lock") then s += 8 end
                if p.ActionText:lower():find("lock") and not low:find("lock") then s -= 6 end
                -- looking for something (key, clip, item): search spots and compartments first; the exit
                -- door's "Unlock" only once the objective is actually about the exit
                local act = p.ActionText:lower()
                local hunting = low:find("find") or low:find("search") or low:find("compartment")
                if hunting and act:find("search") then s += 25 end
                if hunting and p.Name:find("Compartment") then s += 15 end
                if act == "unlock" and (hunting or not (low:find("unlock") or low:find("exit"))) then s -= 30 end
                if used[p] and os.clock() - used[p] < 10 then s -= 40 end
                -- Pesci's hook is right there: search the compartments away from it first
                if R.hookPos and (pp - R.hookPos).Magnitude < 14 then s -= 35 end
                if me then s -= (pp - me.Position).Magnitude / 60 end
                if not bs or s > bs then best, bs = p, s end
            end
        end
    end
    if best and bs > -30 then
        R.status = ("Car %d · %s → %s"):format(idx, obj:gsub("\n", " "), best.ActionText)
        fireNear(best)
        return
    end
    -- nothing to do: stand in the car (some objectives are zones / timers)
    if cf and me and (me.Position - cf.Position).Magnitude > 40 then me.CFrame = CFrame.new(cf.Position + Vector3.new(0, 3, 0)) end
    task.wait(1.5)
end

-- ── Highway Star stages ──
-- 1 "The tunnel": walk down the tunnel ("Search the tunnel") until the hidden door wakes up, open it
--   ("Find what's behind the tunnel wall"), step into the room ("Save the civilian!"), beat Highway Star,
--   then "Get back to the car!" (Vehicles, HighwayRaidCar attribute).
-- 2 "The chase": ~70s on a highway full of obstacles. The car is ours while we drive it, so it is
--   glided along the road a few studs above everything instead of steered around it.
local function hwMap() return raidMap() end
local function hwCar()
    -- after a crash the old car is marked Destroyed and a new one spawns: always use the live one
    local v = gameFolder("Vehicles")
    local dead
    for _, c in ipairs(v and v:GetChildren() or {}) do
        if c:GetAttribute("HighwayRaidCar") then
            if not c:GetAttribute("Destroyed") and c.PrimaryPart then return c end
            dead = dead or c
        end
    end
    return dead
end
local function goTo(pos)
    local r = myHRP()
    if not r then return end
    if (r.Position - pos).Magnitude > 120 then tpTo(CFrame.new(pos)) else r.CFrame = CFrame.new(pos) end
end
function R.highway()
    local obj = objective():lower()
    local m = hwMap()
    local hum = myHum()
    local car = hwCar()
    local seat = car and car:FindFirstChild("DriverSeat", true)
    -- the chase: float the car down the road
    if obj:find("get away") or obj:find("escape") or obj:find("drive") then
        if seat and hum and hum.SeatPart ~= seat then
            R.status = "Highway: getting in the car"
            local p = seat:FindFirstChild("VehicleBoard")
            local r = myHRP()
            if r then r.CFrame = CFrame.lookAt((seat.CFrame * CFrame.new(-3.5, 1, 0)).Position, seat.Position) end
            task.wait(0.3)
            if p then Bounty.focusFire(p) end
            task.wait(1)
            return true
        end
        if car and not R.chase then
            local cf = car:GetPivot()
            local dir = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
            if dir.Magnitude < 0.1 then dir = Vector3.xAxis end
            dir = dir.Unit
            local side = dir:Cross(Vector3.yAxis).Unit
            local ch = { dir = dir, side = side, center = cf.Position, half = 16, nextLook = 0, nextEdge = 0, events = {}, rideY = (car.PrimaryPart or car:FindFirstChildWhichIsA("BasePart", true)).Position.Y, nextStream = 0 }
            R.chase = ch
            if Cfg.HighwayManual then pcall(UI.notify, "Highway Star", "Your turn: drive the chase! Feet get shaken off for you") end
            -- road edges: cast sideways for the guardrails (the client-side scenery is not hittable, only the real road)
            function ch.measure(c, pos)
                local rp = RaycastParams.new()
                rp.FilterType = Enum.RaycastFilterType.Exclude
                local ex = { c, LP.Character }
                for _, v in ipairs(Workspace.Game.Vehicles:GetChildren()) do ex[#ex + 1] = v end
                rp.FilterDescendantsInstances = ex
                -- cast from just above the road surface up to rail height and keep the nearest wall:
                -- low curbs stop the car as hard as the rails do
                local down = Workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -25, 0), rp)
                local groundY = down and down.Position.Y or (pos.Y - 2)
                local function edge(s)
                    local best
                    for _, h in ipairs({ 0.35, 0.9, 1.8, 3, 4.5 }) do
                        local o = Vector3.new(pos.X, groundY + h, pos.Z)
                        local r = Workspace:Raycast(o, side * s * 60, rp)
                        if r and math.abs(r.Normal.Y) < 0.7 then
                            local dd = side:Dot(r.Position - pos)
                            if not best or math.abs(dd) < math.abs(best) then best = dd end
                        end
                    end
                    return best
                end
                local eR, eL = edge(1), edge(-1)
                ch.edges = ("%s,%s"):format(tostring(eR and math.floor(eR)), tostring(eL and math.floor(eL)))
                if eR and eL and eR - eL > 18 and eR - eL < 70 then
                    local mid = pos + side * ((eR + eL) / 2)
                    ch.center = Vector3.new(mid.X, pos.Y, mid.Z)
                    ch.half = (eR - eL) / 2
                    ch.measured = true
                end
            end
            ch.measure(car, cf.Position)
            -- what hit us, for tuning (getgenv().__SOchaseEvents)
            if TR then
                bind("HighwayEvents", TR.OnClientEvent, function(kind, data)
                    -- Highway Star's feet latch onto the car and pin it: hold H to shake each one off
                    if kind == "Latch" and type(data) == "table" then
                        ch.latch = tonumber(data.Count) or 0
                        ch.latchHold = tonumber(data.Hold) or 0.6
                        if ch.latch > 0 then
                            table.insert(ch.events, ("LATCH feet=%d hold=%.1f"):format(ch.latch, ch.latchHold))
                            if getgenv then getgenv().__SOchaseEvents = ch.events end
                        end
                        if ch.latch > 0 and not ch.knocking then
                            ch.knocking = true
                            task.spawn(function()
                                local VIM = game:GetService("VirtualInputManager")
                                local tries = 0
                                while R.chase == ch and (ch.latch or 0) > 0 and tries < 40 do
                                    tries += 1
                                    VIM:SendKeyEvent(true, Enum.KeyCode.H, false, game)
                                    task.wait((ch.latchHold or 0.6) + 0.15)
                                    VIM:SendKeyEvent(false, Enum.KeyCode.H, false, game)
                                    task.wait(0.08)
                                end
                                ch.knocking = false
                            end)
                        end
                    end
                    if kind == "Crash" or kind == "Bump" then
                        local c = hwCar()
                        local root = c and c.PrimaryPart
                        local lat = root and side:Dot(root.Position - ch.center) or 0
                        local near = {}
                        if root then
                            for _, v in ipairs(Workspace.Game.Vehicles:GetChildren()) do
                                if v ~= c then
                                    local p = v:GetPivot().Position
                                    local df = dir:Dot(p - root.Position)
                                    if math.abs(df) < 30 then near[#near + 1] = ("%s f%.0f l%.0f"):format(v.Name, df, side:Dot(p - ch.center)) end
                                end
                            end
                        end
                        table.insert(ch.events, ("%s spd=%s lat=%.0f tgt=%s half=%.0f [%s]"):format(kind, tostring(ch.speed and math.floor(ch.speed)), lat, tostring(ch.target and math.floor(ch.target)), ch.half, table.concat(near, "; ")))
                        if getgenv then getgenv().__SOchaseEvents = ch.events end
                    end
                end)
            end
            local G = getgenv and getgenv() or {}
            G.__SOdrive = { on = true, throttle = 1, steer = 0 }
            if not G.__SOdriveHooked and hookfunction and getgc then
                for _, f in ipairs(getgc(false)) do
                    if type(f) == "function" and islclosure and islclosure(f) then
                        local ok, n = pcall(debug.info, f, "n")
                        if ok and n == "driveInput" and tostring(debug.info(f, "s")):find("Vehicles") then
                            local old
                            old = hookfunction(f, function(...)
                                local d = (getgenv and getgenv().__SOdrive)
                                if d and d.on then return d.throttle, d.steer end
                                return old(...)
                            end)
                            G.__SOdriveHooked = true
                            break
                        end
                    end
                end
            end
            bind("HighwayChase", RunService.Heartbeat, function(dt)
                local c = hwCar()
                if not (c and R.chase == ch) then return end
                -- only drive a car we are actually sitting in (a fresh car after a crash: wait until we are in it)
                local hum = myHum()
                if not (hum and hum.SeatPart and hum.SeatPart:IsDescendantOf(c)) then return end
                -- Drive Chase Yourself: hand the wheel back to the player (latched feet are still shaken off automatically)
                if Cfg.HighwayManual then
                    local dm = getgenv and getgenv().__SOdrive
                    if dm then dm.on = false end
                    return
                end
                if ch.car ~= c then ch.car, ch.wasFast, ch.stallAt, ch.limL, ch.limR = c, 0, nil, nil, nil end
                local root = c.PrimaryPart or c:FindFirstChildWhichIsA("BasePart", true)
                if not root then return end
                local pos = root.Position
                local v = root.AssemblyLinearVelocity
                local myV = dir:Dot(v)
                if os.clock() > ch.nextEdge then
                    ch.nextEdge = os.clock() + 1
                    ch.measure(c, pos)
                end
                local lat = side:Dot(pos - ch.center)
                -- plan: predict where every traffic car will be when we reach it, pick the lane with the most room
                if os.clock() > ch.nextLook then
                    ch.nextLook = os.clock() + 0.05
                    local obs = {}
                    for _, m in ipairs(Workspace.Game.Vehicles:GetChildren()) do
                        if m ~= c and (not m:GetAttribute("HighwayRaidCar") or m:GetAttribute("Destroyed")) then
                            local ok, p = pcall(function() return m:GetPivot().Position end)
                            if ok then
                                local df = dir:Dot(p - pos)
                                if df > -160 and df < 260 then
                                    local pr = m.PrimaryPart
                                    local tv = pr and pr.AssemblyLinearVelocity or Vector3.zero
                                    local rel = myV - dir:Dot(tv)
                                    -- closing time: cars ahead we catch up to, AND faster cars (sports cars) coming up from behind
                                    local closing = df >= 0 and rel or -rel
                                    -- anything near our path counts even when we are barely closing on it (it can brake, we can catch up)
                                    local t = math.abs(df) < 14 and 0 or (math.abs(df) - 12) / math.max(closing, 10)
                                    if t < 3.5 then
                                        local w = 7
                                        pcall(function()
                                            local s = m:GetExtentsSize()
                                            local wcf = m:GetPivot()
                                            w = math.abs(side:Dot(wcf.RightVector)) * s.X + math.abs(side:Dot(wcf.LookVector)) * s.Z
                                            w = math.clamp(w, 5, 14)
                                        end)
                                        obs[#obs + 1] = { lane = side:Dot(p - ch.center) + side:Dot(tv) * t, t = t, w = w }
                                    end
                                end
                            end
                        end
                    end
                    -- potholes: real parts in the raid map (ChaseRoad.PotHoles, "H" = the hole); driving over one is a hit
                    if not (ch.holes and ch.holes.Parent) and os.clock() > (ch.holeScan or 0) then
                        ch.holeScan = os.clock() + 2
                        local mp = hwMap()
                        ch.holes = mp and mp:FindFirstChild("PotHoles", true)
                    end
                    if ch.holes then
                        for _, h in ipairs(ch.holes:GetDescendants()) do
                            if h:IsA("BasePart") then
                                local df = dir:Dot(h.Position - pos)
                                if df > -6 and df < 220 then
                                    local sz = h.Size
                                    local w = math.abs(side:Dot(h.CFrame.RightVector)) * sz.X + math.abs(side:Dot(h.CFrame.LookVector)) * sz.Z
                                    obs[#obs + 1] = { lane = side:Dot(h.Position - ch.center), t = math.max(df - 4, 0) / math.max(myV, 30), w = math.clamp(w, 2, 14), hole = true }
                                end
                            end
                        end
                    end
                    -- potholes / road junk: anything solid sitting low on the road ahead is an obstacle too
                    local op = OverlapParams.new()
                    op.FilterType = Enum.RaycastFilterType.Exclude
                    op.FilterDescendantsInstances = { c, LP.Character, Workspace.Game.Vehicles, Workspace.Game.Players, Workspace.Game.Effects }
                    local boxCF = CFrame.lookAt(pos + dir * 110 + Vector3.new(0, 0.5, 0), pos + dir * 111 + Vector3.new(0, 0.5, 0))
                    for _, h in ipairs(Workspace:GetPartBoundsInBox(boxCF, Vector3.new(ch.half * 2, 5, 200), op)) do
                        local sz = h.Size
                        if h.CanCollide and sz.X < 60 and sz.Z < 60 and sz.Y < 30 and h.Transparency < 1 then
                            local df = dir:Dot(h.Position - pos)
                            if df > 2 and math.abs(side:Dot(h.Position - ch.center)) < 18 then
                                local w = math.abs(side:Dot(h.CFrame.RightVector)) * sz.X + math.abs(side:Dot(h.CFrame.LookVector)) * sz.Z
                                obs[#obs + 1] = { lane = side:Dot(h.Position - ch.center), t = df / math.max(myV, 30), w = math.clamp(w, 1, 20), static = h }
                            end
                        end
                    end
                    ch.seen = #obs
                    local edgeIn = math.max(ch.half - 5, 4)
                    -- our own width (sideways), measured once per car
                    if not ch.myW or ch.myWCar ~= c then
                        ch.myWCar = c
                        local ok, s = pcall(function() return c:GetExtentsSize() end)
                        local wcf = c:GetPivot()
                        ch.myW = ok and math.clamp(math.abs(side:Dot(wcf.RightVector)) * s.X + math.abs(side:Dot(wcf.LookVector)) * s.Z, 5, 12) or 7
                    end
                    local function cost(off)
                        local s = math.abs(off - lat) * 0.3
                        -- keep off the edges (scraping them counts as a crash)
                        if math.abs(off) > 14 then s += (math.abs(off) - 14) * 25 end
                        local tCross = math.abs(off - lat) / 22 + 0.35   -- how long the lane change takes
                        for _, o in ipairs(obs) do
                            local clear = (o.w + ch.myW) / 2 + 1    -- real widths of both cars + margin
                            local d = math.abs(off - o.lane)
                            if d < clear then s += 1000 / (o.t + 0.3)
                            elseif d < clear + 4 then s += (clear + 4 - d) * 4 / (o.t + 0.5) end
                            -- the path there: never cut across a car we are about to reach
                            if o.t < tCross + 0.4 then
                                local a, b = math.min(lat, off) - clear, math.max(lat, off) + clear
                                if o.lane > a and o.lane < b and d >= clear then s += 1500 end
                            end
                        end
                        return s
                    end
                    local best, bs
                    for off = -16, 16, 2 do
                        local s = cost(off)
                        if not bs or s < bs then best, bs = off, s end
                    end
                    -- stay put unless the new lane is clearly better (no pointless weaving)
                    if ch.target and cost(ch.target) <= bs + 25 then best = ch.target end
                    ch.target = best
                    -- every lane blocked by something close: ease off and let it clear instead of ploughing in
                    ch.slow = bs >= 300
                end
                -- move into the lane with real physics (no teleporting: the server holds back a car that jumps):
                -- steer the nose a little toward the lane and set the sideways speed directly, while the
                -- forward speed is held at the chase speed so a lane change never costs speed
                local err = (ch.target or lat) - lat
                local look = root.CFrame.LookVector
                local heading = side:Dot(Vector3.new(look.X, 0, look.Z).Unit)
                local latVel = side:Dot(v)
                local desiredLatV = math.clamp(err * 1.8, -28, 28)
                local wantHeading = math.clamp(desiredLatV / math.max(myV, 25), -0.4, 0.4)
                local d = getgenv and getgenv().__SOdrive
                if d then
                    d.on = true
                    -- the chase bar is TIME survived, not distance: cruise just ahead of Highway Star (55 st/s) so traffic
                    -- and potholes come at us slowly and there is time to dodge everything
                    local cruise = tonumber(Cfg.HighwayCruise) or 68
                    if ch.slow then d.throttle = 0
                    elseif myV < cruise - 3 then d.throttle = 1
                    elseif myV > cruise + 3 then d.throttle = 0
                    else d.throttle = 0.5 end
                    -- damped: steer to the sideways speed we want (not just the angle), so the car settles in the gap instead of swinging past it
                    d.steer = math.clamp((wantHeading - heading) * 5 + (desiredLatV - latVel) * 0.04, -1, 1)
                end
                -- forced movement (push / lift / float) is OFF by default: the game freezes a car that is moved
                -- by anything other than its own driving, so the chase is normally driven with throttle + steering only
                if Cfg.HighwayFly then
                local dodge = Cfg.HighwayDodge or 70
                local latV = math.abs(err) < 0.5 and 0 or math.clamp(err * 6, -dodge, dodge)
                -- never above the car's own top speed: going over it makes the game take the car back and freeze it
                local carMax = tonumber(c:GetAttribute("MaxSpeed")) or 90
                local floor = math.min(tonumber(Cfg.HighwayCruise) or 68, carMax - 6)
                local fwdV = math.max(myV, math.min(floor, myV + 80 * dt), 0)
                -- total speed (forward + sideways) stays under the cap too
                local cap = carMax - 2
                latV = math.clamp(latV, -cap * 0.6, cap * 0.6)
                fwdV = math.min(fwdV, math.sqrt(math.max(cap * cap - latV * latV, 0)))
                if ch.slow then fwdV = math.min(fwdV, math.max(myV - 60 * dt, 35)) end
                -- height lock: the real road ahead may not be streamed in yet at this speed and the visible road
                -- has no collision, so hold the car at the height it started the chase at (it can never sink)
                -- Float High: cruise well above the road where nothing on it can touch the car
                local wantY = ch.rideY + ((tonumber(Cfg.HighwayFloatHeight) or 0))
                local yV = math.clamp((wantY - pos.Y) * 6, -25, 40)
                root.AssemblyLinearVelocity = dir * fwdV + side * latV + Vector3.new(0, yV, 0)
                if (tonumber(Cfg.HighwayFloatHeight) or 0) > 0 then
                    -- airborne: keep it level and pointed down the road
                    local up = root.CFrame.UpVector
                    root.AssemblyAngularVelocity = up:Cross(Vector3.yAxis) * 6 + Vector3.yAxis * (-heading * 4)
                end
                end
                if os.clock() > ch.nextStream then
                    ch.nextStream = os.clock() + 1
                    task.spawn(pcall, LP.RequestStreamAroundAsync, LP, pos + dir * 250, 1)
                end
                ch.speed = myV
                -- stalled on something (pothole lip, curb, wreck): note what it is, then hop the car over it
                if Cfg.HighwayFly and myV < 15 and (ch.wasFast or 0) > 60 and os.clock() - (ch.hopAt or 0) > 0.6 and (ch.latch or 0) == 0 then
                    ch.stallAt = ch.stallAt or os.clock()
                    if os.clock() - ch.stallAt > 0.25 then
                        local rp = RaycastParams.new()
                        rp.FilterType = Enum.RaycastFilterType.Exclude
                        rp.FilterDescendantsInstances = { c, LP.Character }
                        local what = {}
                        local sgn = err > 0 and 1 or -1
                        for _, probe in ipairs({ { "front", dir }, { "side", side * sgn } }) do
                            for _, hgt in ipairs({ 0.5, 1.5, 3 }) do
                                local r = Workspace:Raycast(pos + Vector3.new(0, hgt - 1, 0), probe[2] * 12, rp)
                                if r then what[#what + 1] = ("%s:%s(%s) sz=%s"):format(probe[1], r.Instance.Name, r.Instance.Parent and r.Instance.Parent.Name or "", tostring(r.Instance.Size)) break end
                            end
                        end
                        table.insert(ch.events, ("STALL lat=%.0f err=%.0f: %s"):format(lat, err, #what > 0 and table.concat(what, " | ") or "nothing"))
                        if getgenv then getgenv().__SOchaseEvents = ch.events end
                        ch.hopAt = os.clock()
                        if math.abs(err) > 1.5 then
                            -- stuck while drifting sideways: there's a wall/curb on that side, never go that far again
                            if sgn > 0 then ch.limR = math.min(ch.limR or 99, lat - 1.5) else ch.limL = math.max(ch.limL or -99, lat + 1.5) end
                            ch.target = lat - sgn * 3
                            root.AssemblyLinearVelocity = dir * floor - side * sgn * 12
                        else
                            -- stuck nose-first on something low: hop over it
                            c:PivotTo(c:GetPivot() + Vector3.new(0, 3, 0) + dir * 3)
                            root.AssemblyLinearVelocity = dir * floor
                        end
                        ch.stallAt, ch.wasFast = nil, 61   -- still stuck next time: try again
                    end
                else
                    ch.stallAt = nil
                    if myV > 60 then ch.wasFast = myV end
                end
            end)
        end
        R.status = Cfg.HighwayManual and "Highway: YOUR TURN - drive! (feet get shaken off for you)" or ("Highway: outrunning Highway Star (%s)"):format(tostring(R.state.Progress or ""))
        task.wait(0.5)
        return true
    end
    if R.chase then
        stop("HighwayChase")
        stop("HighwayTraffic")
        stop("HighwayEvents")
        pcall(function() getgenv().__SOdrive.on = false end)
        R.chase = nil
    end
    -- back to the car after the tunnel fight
    -- stage 3 (hospital): elevator up, then open the room doors until we find the Highway Star user's room
    if m and (obj:find("elevator") or obj:find("user's room") or obj:find("find the user")) then
        local me = myHRP()
        -- a nurse right on us: let the fight code deal with it first
        local gp = gameFolder("Players")
        for _, e in ipairs(gp and gp:GetChildren() or {}) do
            local h = e:FindFirstChildOfClass("Humanoid")
            local r = e:FindFirstChild("HumanoidRootPart")
            if h and r and h.Health > 0 and e:GetAttribute("Config") and not e.Name:find("Fan") and me and (r.Position - me.Position).Magnitude < 35 then return false end
        end
        local function promptPos(p)
            local par = p.Parent
            return par and (par:IsA("BasePart") and par.Position or (par:IsA("Attachment") and par.WorldPosition)) or nil
        end
        local want = obj:find("elevator") and "elevator" or "open"
        R.triedRooms = R.triedRooms or setmetatable({}, { __mode = "k" })
        local best, bd
        for _, p in ipairs(m:GetDescendants()) do
            if p:IsA("ProximityPrompt") and p.Enabled and p.ActionText:lower():find(want, 1, true) and not R.triedRooms[p] then
                local pos = promptPos(p)
                if pos and me then
                    local d = (pos - me.Position).Magnitude
                    if not bd or d < bd then best, bd = p, d end
                end
            end
        end
        if best then
            local pos = promptPos(best)
            R.status = want == "elevator" and "Highway: taking the elevator" or ("Highway: checking " .. (best.ObjectText ~= "" and best.ObjectText or "a room"))
            goTo(pos + Vector3.new(0, 3, 0))
            task.wait(0.3)
            Bounty.focusFire(best)
            if want == "open" then R.triedRooms[best] = true end
            task.wait(1.5)
            return true
        end
    end
    -- the car is streamed out (too far to be loaded): head for the raid spawn, where it waits, so it loads in
    if (obj:find("back to the car") or obj:find("get in the car")) and not (car and car.PrimaryPart) and m then
        local sp = m:FindFirstChild("RaidSpawn_" .. LP.UserId)
        if not sp then for _, d in ipairs(m:GetChildren()) do if d.Name:find("^RaidSpawn") then sp = d break end end end
        if sp then
            R.status = "Highway: heading to the car"
            pcall(LP.RequestStreamAroundAsync, LP, sp.Position, 2)
            goTo(sp.Position + Vector3.new(0, 4, 0))
            task.wait(1)
            return true
        end
    end
    if obj:find("back to the car") and car then
        local cf = car:GetPivot()
        R.status = "Highway: back to the car"
        goTo(cf.Position + Vector3.new(0, 4, 4))
        if seat and hum and hum.SeatPart ~= seat then
            local p = seat:FindFirstChild("VehicleBoard")
            local r = myHRP()
            if r then r.CFrame = CFrame.lookAt((seat.CFrame * CFrame.new(-3.5, 1, 0)).Position, seat.Position) end
            for _ = 1, 10 do if p and p.Enabled then break end task.wait(0.15) end
            if p then Bounty.focusFire(p) end
        end
        task.wait(1)
        return true
    end
    if not m then return false end
    local tunnel = m:FindFirstChild("Tunnel")
    local door = tunnel and tunnel:FindFirstChild("door", true)
    local doorPos = door and (door:IsA("BasePart") and door.Position or door:GetPivot().Position)
    -- search the tunnel: walk toward the far door, the hidden one wakes up as you get close
    if obj:find("search the tunnel") and doorPos then
        R.status = "Highway: searching the tunnel"
        local r = myHRP()
        local target = Vector3.new(doorPos.X - 6, (r and r.Position.Y) or doorPos.Y, doorPos.Z)
        tpTo(CFrame.new(target))
        task.wait(1)
        return true
    end
    -- the hidden door
    if obj:find("behind") and door then
        local p = door:FindFirstChildWhichIsA("ProximityPrompt", true)
        R.status = "Highway: opening the tunnel wall"
        if p then
            local pp = promptPos(p)
            if pp then goTo(pp + Vector3.new(-3, 0, 0)) task.wait(0.4) end
            for _ = 1, 10 do if p.Enabled then break end task.wait(0.15) end
            Bounty.focusFire(p)
        end
        task.wait(1.5)
        -- step through into the room behind it
        local sum, n = Vector3.zero, 0
        for _, b in ipairs(m:FindFirstChild("Props") and m.Props:GetChildren() or {}) do
            if b.Name == "TunnelRoomBlocker" then sum += b:GetPivot().Position; n += 1 end
        end
        if n > 0 then local c = sum / n goTo(Vector3.new(c.X, (doorPos and doorPos.Y or c.Y) - 3, c.Z)) end
        task.wait(1)
        return true
    end
    -- the civilian is in that room: being there is enough
    if obj:find("civilian") then
        local sum, n = Vector3.zero, 0
        for _, b in ipairs(m:FindFirstChild("Props") and m.Props:GetChildren() or {}) do
            if b.Name == "TunnelRoomBlocker" then sum += b:GetPivot().Position; n += 1 end
        end
        if n > 0 then
            local c = sum / n
            R.status = "Highway: saving the civilian"
            goTo(Vector3.new(c.X, (doorPos and doorPos.Y or c.Y) - 3, c.Z))
            task.wait(1.5)
            return true
        end
    end
    return false
end

-- ── NIJIMURA HOUSE (mapped live 2026-12-02) ──
-- 1 gasoline can from the street -> doorstep (it arms) -> throw a trash can at it · 2 house key · 3 Okuyasu · ...
do
    local VIM2 = game:GetService("VirtualInputManager")
    local FLOOR = 6807.2
    local function holding() local c = char() return c ~= nil and c:GetAttribute("HoldingItem") == true end
    local function inIt() return Cfg.AutoRaid and inRaid() end
    local function put(pos, look)
        local r = myHRP()
        if not r then return end
        r.AssemblyLinearVelocity = Vector3.zero
        r.CFrame = CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z + 0.01))
    end
    local function throwable(name, near, range)
        local f = gameFolder("Map")
        f = f and f:FindFirstChild("Throwable")
        local best, bd
        for _, t in ipairs(f and f:GetChildren() or {}) do
            if t.Name == name and (name == "Gasoline" or t:GetAttribute("NijimuraRunId")) then
                local ok, cf = pcall(t.GetPivot, t)
                local d = ok and (cf.Position - near).Magnitude
                if d and d < (range or 1e6) and (not bd or d < bd) then best, bd = t, d end
            end
        end
        return best
    end
    local function tapH() tapKey(Enum.KeyCode.H, 0.1) end
    local function grab(t)
        for _, off in ipairs({ Vector3.new(4, 0, 0), Vector3.new(-4, 0, 0), Vector3.new(0, 0, 4), Vector3.new(0, 0, -4) }) do
            if not inIt() or not t.Parent then break end
            local p = t:GetPivot().Position
            put(p + off + Vector3.new(0, 2.5, 0), p)
            task.wait(1.1)
            tapH()
            local t0 = os.clock()
            repeat task.wait(0.1) until holding() or os.clock() - t0 > 1.8
            if holding() then return true end
        end
        return false
    end
    local function waitFor(fn, secs)
        local t0 = os.clock()
        repeat task.wait(0.1) until not inIt() or fn() or os.clock() - t0 > secs
        return fn()
    end
    local function throwAt(g)
        local from = Vector3.new(g.X - 15, FLOOR, g.Z)
        put(from, g)
        local shown = UI.screen and UI.screen.Enabled
        if UI.screen then UI.screen.Enabled = false end   -- the hub window would eat the click
        local cam = workspace.CurrentCamera
        cam.CameraType = Enum.CameraType.Scriptable
        cam.CFrame = CFrame.lookAt(from + Vector3.new(-8, 6, 0), g)
        task.wait(0.6)
        local v = cam:WorldToViewportPoint(g)
        VIM2:SendMouseMoveEvent(v.X, v.Y, game)
        task.wait(0.3)
        VIM2:SendMouseButtonEvent(v.X, v.Y, 0, true, game, 0)
        task.wait(0.08)
        VIM2:SendMouseButtonEvent(v.X, v.Y, 0, false, game, 0)
        task.wait(2.5)
        cam.CameraType = Enum.CameraType.Custom
        if UI.screen then UI.screen.Enabled = shown end
    end
    local triedAt = setmetatable({}, { __mode = "k" })
    -- stage 4: would a Bad Company patrol see this spot in the next few seconds? (the game's own patrol maths)
    local patrolMod
    local function seen(pos, secs)
        if patrolMod == nil then
            local ok, mod = pcall(function() return require(game:GetService("ReplicatedStorage").Modules.NijimuraPatrol) end)
            patrolMod = ok and mod or false
        end
        local list = game:GetService("CollectionService"):GetTagged("NijimuraPatrolVision")
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { LP.Character, gameFolder("Players"), gameFolder("Effects") }
        local now = workspace:GetServerTimeNow()
        for _, v in ipairs(list) do
            for dt = 0, secs, 0.4 do
                local cf
                if patrolMod then local ok, f = pcall(patrolMod.Frame, v, now + dt) cf = ok and f or nil end
                if not cf then local ok, p = pcall(function() return v:GetPivot() end) cf = ok and p or nil end
                if cf then
                    local eye = cf.Position + Vector3.new(0, 1, 0)
                    local d = pos - eye
                    if d.Magnitude < 4 then return true end
                    if d.Magnitude < 70 and math.abs(d.Y) < 14 and cf.LookVector:Dot(d.Unit) > 0.5 and not workspace:Raycast(eye, d, rp) then return true end
                end
            end
        end
        return false
    end
    local HIDE = Vector3.new(6174.9, 6807.5, 117)   -- ground floor, out of every patrol's sight
    local SPOT = { [2] = HIDE, [3] = Vector3.new(6085, 6807, 80), [4] = Vector3.new(6116, 6830, 108), [5] = Vector3.new(6145, 6851, 90), [6] = Vector3.new(6135, 6850, 72) }
    function R.nijimura()
        local m = raidMap()
        local me = myHRP()
        if not (m and me and alive(char())) then task.wait(1) return true end
        local obj = objective():lower()
        R.status = ("Nijimura stage %d · %s"):format(carIndex(), obj)
        if carIndex() == 1 then
            local door = m:FindFirstChild("Map") and m.Map:FindFirstChild("Map") and m.Map.Map:FindFirstChild("Door")
            local cf = door and door:GetPivot() or CFrame.new(6095.7, 6810.7, 108.08) * CFrame.Angles(0, math.rad(-90), 0)
            local function at(z) local p = (cf * CFrame.new(0, 0, z)).Position return Vector3.new(p.X, FLOOR, p.Z) end
            if obj:find("blow") then
                R.status = "Nijimura: blowing the front door open"
                local gas = throwable("Gasoline", cf.Position)
                if not gas then task.wait(1) return true end
                local tr = throwable("Trashcan", cf.Position)
                if not holding() and not (tr and grab(tr)) then task.wait(1) return true end
                throwAt(gas:GetPivot().Position)
                return true
            end
            if obj:find("carry") and holding() then
                R.status = "Nijimura: gasoline to the doorstep"
                put(at(-6), cf.Position)
                waitFor(function() return not holding() end, 4)
                return true
            end
            -- bring a trash can next to the door first, so the can can be set off straight away
            if not throwable("Trashcan", at(-24), 30) and not obj:find("carry") then
                R.status = "Nijimura: fetching a trash can"
                local tr = throwable("Trashcan", cf.Position)
                if holding() or (tr and grab(tr)) then
                    put(at(-24), cf.Position)
                    task.wait(1.2)
                    tapH()
                    waitFor(function() return not holding() end, 2)
                    return true
                end
            end
            R.status = "Nijimura: fetching the gasoline"
            local gas = throwable("Gasoline", cf.Position)
            if gas then grab(gas) else
                pcall(LP.RequestStreamAroundAsync, LP, Vector3.new(5805, 6799, 204), 3)
                put(Vector3.new(5809, 6803, 204), Vector3.new(5805, 6799, 204))
                task.wait(1.5)
            end
            return true
        end
        local stage = carIndex()
        if stage == 5 and me.Position.Y < 6840 then
            R.status = "Nijimura: up to the attic"
            put(SPOT[5], Vector3.new(6128, 6851, 78))
            task.wait(1.5)
            table.clear(R.skip)
        end
        if #raidFoes(nil) > 0 then return false end   -- the shared fight code takes it
        -- whatever this stage wants picked up / opened / unlocked: the nearest prompt of the raid
        local best, bd
        for _, p in ipairs(allPrompts()) do
            if p.Enabled and p:IsDescendantOf(m) and p.ActionText ~= "Sit" and os.clock() - (triedAt[p] or -99) > 8 then
                local pp = promptPos(p)
                local d = pp and (pp - me.Position).Magnitude
                if d and (not bd or d < bd) then best, bd = p, d end
            end
        end
        if best then
            local pp = promptPos(best)
            -- the trapdoor is unlocked from the floor below it, floating right under the latch
            local trap = best:FindFirstAncestor("Attic trapdoor") ~= nil
            local stand = trap and (pp + Vector3.new(0, -5, 0)) or (pp + Vector3.new(0, 2.6, 2))
            if stage == 4 then
                -- hide until no patrol will look at this spot, at most 20s
                local t0 = os.clock()
                while inIt() and os.clock() - t0 < 20 and (seen(stand, 3) or seen(pp, 3)) do
                    R.status = "Nijimura: waiting for a patrol to look away"
                    put(HIDE, pp)
                    task.wait(0.4)
                    if not best.Parent then return true end
                end
                R.status = ("Nijimura: %s"):format(best.ActionText)
            else
                R.status = ("Nijimura: %s"):format(best.ActionText)
            end
            triedAt[best] = os.clock()
            local look = trap and (stand + Vector3.new(0, 0, -1)) or Vector3.new(pp.X, stand.Y, pp.Z)
            bind("RaidPromptHold", RunService.Heartbeat, function()
                local r = myHRP()
                if r then r.AssemblyLinearVelocity = Vector3.zero; r.CFrame = CFrame.lookAt(stand, look) end
            end)
            task.wait(trap and 1.2 or 0.5)
            pcall(Bounty.focusFire, best)
            stop("RaidPromptHold")
            if stage == 4 and not trap then put(HIDE, pp) end
            task.wait(0.6)
            return true
        end
        -- nothing to use: the stage's place may just not be loaded, or the game is between stages. Go there.
        -- trapdoor open and everything picked up: being in the attic starts Keicho
        if stage == 4 and obj:find("climb") then
            R.status = "Nijimura: up to the attic"
            put(SPOT[5], Vector3.new(6128, 6851, 78))
            task.wait(2)
            return true
        end
        if SPOT[stage] and (me.Position - SPOT[stage]).Magnitude > 25 and os.clock() - (R.nijWent or 0) > 6 then
            R.nijWent = os.clock()
            put(SPOT[stage], SPOT[stage] + Vector3.new(1, 0, 0))
        end
        task.wait(0.5)
        return true
    end
end

-- ── starting a raid (from the normal world) ──
local function saveResume()
    -- other farms are paused during a raid and come back after it (R.after)
    local on = {}
    R.after = R.after or {}
    for k in pairs(UI.toggles) do
        if Cfg[k] == true then
            if UI.FARM_KEYS[k] and k ~= "AutoRaid" then R.after[k] = true else on[k] = true end
        end
    end
    pcall(function()
        if makefolder and not isfolder("Solo/StandOut") then pcall(makefolder, "Solo") pcall(makefolder, "Solo/StandOut") end
        local keep = {}
        for _, k in ipairs({ "RaidPick", "RaidDifficulty", "HighwaySpeed", "HighwayFly", "HighwayFloatHeight", "HighwayDodge", "HighwayCruise", "HighwayManual" }) do keep[k] = Cfg[k] end
        writefile(HUDFILE, HttpService:JSONEncode({ user = LP.UserId, at = os.time(), from = game.JobId, toggles = on, after = R.after, settings = keep }))
    end)
    UI.queueReload()
end
local function resumeAfter()
    local list = R.after or {}
    R.after = {}
    for k in pairs(list) do if UI.toggles[k] and not Cfg[k] then UI.setToggle(k, true) end end
end
function R.start()
    local lvl = tonumber(dataVal("Level", 0)) or 0
    -- ask the board for THIS raid (OpenBoard without one answers for the Train): minimum level + our own cooldowns
    local pick = tostring(Cfg.RaidPick)
    local known = R.coolUntil and R.coolUntil[pick .. tostring(Cfg.RaidDifficulty)] or 0
    if os.clock() >= known then
        R.board = nil
        TR:FireServer("OpenBoard", { Raid = pick })
        local t0 = os.clock()
        repeat task.wait(0.1) until (R.board and R.board.Raid == pick) or os.clock() - t0 > 4
        pcall(function() if LP.PlayerGui.TrainRaid:FindFirstChild("Board") then LP.PlayerGui.TrainRaid.Board.Visible = false end end)
        local board = R.board and R.board.Raid == pick and R.board or nil
        if not board then R.status = "Donatello's board didn't answer, trying again" task.wait(3) return false end
        local need = (board and tonumber(board.MinLevel)) or ({ Nijimura = 20, Train = 35, HighwayStar = 30, UnderWorld = 35, Rings = 40 })[pick] or 20
        if lvl < need then R.status = ("%s needs level %d (you're %d)"):format(pick, need, lvl) task.wait(5) return false end
        for _, mem in ipairs(board and board.Members or {}) do
            if type(mem) == "table" and tonumber(mem.UserId) == LP.UserId and type(mem.Cooldowns) == "table" then
                local mine = type(mem.Cooldowns[pick]) == "table" and mem.Cooldowns[pick] or mem.Cooldowns
                local left = tonumber(mine[Cfg.RaidDifficulty]) or 0
                if left > 0 then
                    R.coolUntil = R.coolUntil or {}
                    known = os.clock() + left + 2
                    R.coolUntil[pick .. tostring(Cfg.RaidDifficulty)] = known
                end
            end
        end
    end
    -- just won it: the server ignores Start until the cooldown is over, so wait here (other farms can run)
    if os.clock() < known then
        local left = math.ceil(known - os.clock())
        R.status = ("%s (%s) cooldown: %d:%02d left"):format(pick, tostring(Cfg.RaidDifficulty), left // 60, left % 60)
        task.wait(1)
        return false
    end
    R.after = R.after or {}
    for k in pairs(UI.FARM_KEYS) do
        if k ~= "AutoRaid" and Cfg[k] == true and UI.toggles[k] then R.after[k] = true UI.setToggle(k, false) end
    end
    local don = UI.findNPC("Donatello", true)
    if not don then R.status = "Donatello not found" resumeAfter() task.wait(3) return false end
    local cf = don:GetPivot()
    tpTo(CFrame.lookAt((cf * CFrame.new(0, 0, -4)).Position, cf.Position))
    task.wait(1)
    local r0 = myHRP()
    if not alive(char()) or not r0 or (r0.Position - cf.Position).Magnitude > 15 then
        R.status = "Couldn't get to Donatello, trying again"
        task.wait(2)
        return false
    end
    saveResume()
    R.status = "Starting " .. tostring(Cfg.RaidPick)
    TR:FireServer("Start", { Raid = Cfg.RaidPick, Difficulty = Cfg.RaidDifficulty })
    local t1 = os.clock()
    repeat task.wait(0.5) until os.clock() - t1 > 45 or not Cfg.AutoRaid
    -- still here: it didn't start. Let the paused farms run and try again in a minute.
    R.status = "The raid didn't start, trying again in a minute"
    R.coolUntil = R.coolUntil or {}
    R.coolUntil[pick .. tostring(Cfg.RaidDifficulty)] = os.clock() + 60
    resumeAfter()
    return false
end

-- ── UI ──
raids:Section("Auto Raid")
local tiles = raids:Tiles({ "Raid", "Car", "Lives", "Cleared" })
local info = raids:Info("")
raids:Dropdown("Raid", "RaidPick", { { label = RAID_NAMES.Nijimura, value = "Nijimura" }, { label = RAID_NAMES.Train, value = "Train" }, { label = RAID_NAMES.HighwayStar, value = "HighwayStar" }, { label = RAID_NAMES.UnderWorld, value = "UnderWorld" }, { label = RAID_NAMES.Rings, value = "Rings" } }, false, "which adventure to run", function(v)
    pcall(writefile, "Solo/StandOut/_raidpick.txt", tostring(type(v) == "table" and v.value or v))
end)
raids:Dropdown("Difficulty", "RaidDifficulty", { "Regular", "Hard" }, false, "Hard: one life, enemies x1.25, better loot")
raids:Toggle("Auto Raid", "AutoRaid", "start the picked raid at Donatello, clear every stage, repeat", function(on)
    if not on then stop("AutoRaid"); stop("RaidPos"); R.status = "Idle"; return end
    loop("AutoRaid", function()
        while Cfg.AutoRaid do
            local ok, err = pcall(function()
                if inRaid() then
                    R.step()
                else
                    if R.wasIn then R.done += 1; R.wasIn = false end
                    if Cfg.RaidRerun or R.done == 0 then R.start() else R.status = "Done" task.wait(3) end
                end
                if inRaid() then R.wasIn = true end
            end)
            if not ok then R.status = "Error: " .. tostring(err):sub(1, 70) task.wait(2) end
            task.wait(0.3)
        end
    end)
end, true)
raids:Toggle("Run Again", "RaidRerun", "start the next raid automatically when one ends")
-- raid tracker: runs, wins (the game's Results screen), what it's doing and how long this raid has taken
local rTrack = raids:Info("")
R.wins = R.wins or 0
if TR then
    bind("RaidResults", TR.OnClientEvent, function(kind)
        if kind == "Results" then
            R.wins += 1
            if Webhook and Cfg.WorldAlerts then pcall(Webhook.post, "Raid", "Cleared **" .. tostring(RAID_NAMES[Cfg.RaidPick] or Cfg.RaidPick) .. "**", "BossPosts") end
        end
    end)
end
loop("RaidTracker", function()
    while true do
        pcall(function()
            local st = R.state or {}
            local mins = st.StartedAt and st.Active and math.floor((workspace:GetServerTimeNow() - st.StartedAt) / 60) or nil
            rTrack:Set(("Runs <b>%d</b>  ·  cleared <b>%d</b>  ·  %s%s"):format(R.done or 0, R.wins, tostring(R.status or "Idle"), mins and ("  ·  %d min in"):format(mins) or ""))
        end)
        task.wait(1)
    end
end)
if rawget(Cfg, "HighwaySpeed") == nil or Cfg.HighwaySpeed > 90 then Cfg.HighwaySpeed = 84 end
if rawget(Cfg, "HighwayDodge") == nil or Cfg.HighwayDodge > 60 then Cfg.HighwayDodge = 40 end
if rawget(Cfg, "HighwayEdge") == nil then Cfg.HighwayEdge = 22 end
if rawget(Cfg, "HighwayCruise") == nil then Cfg.HighwayCruise = 68 end
raids:Slider("Cruise Speed", "HighwayCruise", 58, 90, 1, " st/s", "Highway Star chase: the bar fills with time, not distance - a calmer speed just ahead of Highway Star (55) dodges far better")
raids:Slider("Dodge Speed", "HighwayDodge", 15, 60, 1, " st/s", "Highway Star chase: how fast the car shifts into a clear lane")
if rawget(Cfg, "HighwayFly") == nil then Cfg.HighwayFly = true end   -- floating over the traffic is what clears the chase
if rawget(Cfg, "HighwayFloatHeight") == nil then Cfg.HighwayFloatHeight = 30 end
if rawget(Cfg, "HighwayManual") == nil then Cfg.HighwayManual = false end
raids:Toggle("Drive Chase Yourself", "HighwayManual", "Highway Star: the hub does the tunnel, boss and car; you steer the ~70s chase (Highway Star's feet are shaken off for you)")
raids:Toggle("Float Over Traffic", "HighwayFly", "Highway Star chase: lift the car above the road from the start of the chase and cruise forward, still shifting lanes in the air")
raids:Slider("Lift Height", "HighwayFloatHeight", 0, 200, 5, " st", "how high above the road the car cruises")
raids:Toggle("Auto Lockpick", "AutoLockpick", "solve every lockpick for you (raids, bounties, anywhere)")
raids:Button("Open Raid Board", "show Donatello's board from anywhere", "Open", function() TR:FireServer("OpenBoard", nil) end)
raids:Button("Start Now", "go to Donatello and start the picked raid", "Start", function() task.spawn(R.start) end)
raids:Section("Raid Info")
raids:Info("<b>Nijimura House</b> · Lv 20, 6 stages, one run about 12 min: gasoline can, house key, Okuyasu, the patrols, Keicho, free the father.<br/><b>The Train</b> · 9 cars: old lady & purse, stowaway (clues + accuse), ambush, Pesci, Coco Jumbo, the final car.<br/><b>Highway Star</b> · Lv 30, stages.  <b>77 Rings</b> · Lv 40, 6 stages vs Tarkus.<br/>Highway Star and 77 Rings use the same engine but were mapped without a test account at their level.")

loop("RaidTiles", function()
    while true do
        pcall(function()
            tiles.Raid.Text = inRaid() and tostring(LP:GetAttribute("TrainRaidKind") or "?") or "-"
            tiles.Car.Text = inRaid() and tostring(carIndex()) or "-"
            tiles.Lives.Text = R.state.Lives and (tostring(R.state.Lives) .. " / " .. tostring(R.state.MaxLives)) or "-"
            tiles.Cleared.Text = tostring(R.done)
            info:Set("<b>" .. tostring(R.status) .. "</b>")
        end)
        task.wait(0.5)
    end
end)

-- came here from a raid start / finish: bring the toggles back
task.delay(5, function()
    local ok, d = pcall(function() return HttpService:JSONDecode(readfile(HUDFILE)) end)
    if ok and type(d) == "table" and tonumber(d.user) == LP.UserId and d.from ~= game.JobId and os.time() - (tonumber(d.at) or 0) < 300 then
        pcall(writefile, HUDFILE, "{}")
        for k, v in pairs(d.settings or {}) do Cfg[k] = v end
        pcall(UI.refresh)
        for k, v in pairs(d.toggles or {}) do if v and UI.toggles[k] and not Cfg[k] then UI.toggles[k]:Set(true) end end
        if type(d.after) == "table" then
            R.after = d.after
            if not inRaid() then resumeAfter() end
        end
        UI.notify("Raids", "Resumed after teleport")
    end
end)
-- leaving a raid teleports you back: keep the hub and the farm going
bind("RaidLeaveWatch", LP:GetAttributeChangedSignal("TrainRaidActive"), function()
    if Cfg.AutoRaid then saveResume() end
end)
end)()
-- ═══════════════════════════════ WORLD EVENTS ═══════════════════════════════
-- Modules.WorldEvents.Definitions: DIO (boss, rolls every 10 min, 20 min long), StandBoss = Jotaro (every 30 min),
-- Meteor (fragments in Workspace.Game.WorldEventDrops), Money Transport (armored truck + 3-5 agents, hold a claim
-- for 10 s = 500 coins, 3 claims), weather. Remotes.WorldEvents: FireServer("Snapshot") -> "Snapshot" {events}, and
-- "State" pushes for every change. Servers older than ServerWorldEventCutoffAgeSeconds (~9.5 h) stop rolling events.
;(function()
local we = UI.page("World Events", "DIO · Jotaro · Meteors · Money Truck", "star")
local WR = remote("WorldEvents")
local W = { log = {}, kills = 0, live = {}, claims = 0 }
Bounty.world = W
local M
pcall(function() M = require(Mods:FindFirstChild("WorldEvents")) end)
local DEFS = M and M.Definitions or {}
local function note(s)
    table.insert(W.log, 1, os.date("%H:%M") .. "  " .. s)
    if #W.log > 8 then table.remove(W.log) end
end
-- ── live events from the server's own state channel ──
local function evName(e)
    if type(e) ~= "table" then return nil end
    local raw = e.Id or e.Name or e.Event or e.Kind or e.Type or e.Key
    local id = M and M.Resolve and M.Resolve(tostring(raw)) or raw
    return id and tostring(id) or nil, raw
end
local function evLeft(e)
    if type(e) ~= "table" then return nil end
    local now = workspace:GetServerTimeNow()
    if e.Duration and e.Elapsed and e.Stamp and M and M.Progress then
        local ok, p = pcall(M.Progress, { Elapsed = e.Elapsed, Stamp = e.Stamp, Rate = e.Rate or 1, Duration = e.Duration }, now)
        if ok then return math.max(0, e.Duration - p) end
    end
    local ends = e.Ends or e.EndsAt or e.EndTime
    if ends then return math.max(0, ends - now) end
end
-- the events worth hunting (weather like Rain / Fog / Thunderstorm is tracked but never counts as "an event")
local BIG = { DIO = true, StandBoss = true, Meteor = true, MoneyTransport = true, WanderingTrader = true, LahainaNoon = true }
local function isBig(id) return BIG[id] or tostring(id):match("^RainMeteor%d+$") ~= nil end
W.isBig = isBig
local function evLabel(id, e)
    local d = DEFS[id]
    if (id == "DIO" or id == "StandBoss") and type(e) == "table" and e.BossName then return tostring(e.BossName) end
    return tostring(d and (d.DisplayName or d.NaturalBoss) or id)
end
W.revs = W.revs or {}
local function applyEvent(e)
    local id = evName(e)
    if not id then return end
    -- recorder: keep every phase of every big event (all fields) in Solo/StandOut/_worldevents.json
    if isBig(id) then pcall(function()
        W.raw = W.raw or {}
        local flat = {}
        for k, v in pairs(e) do
            local tv = typeof(v)
            if tv == "Vector3" then flat[k] = ("V3(%.0f,%.0f,%.0f)"):format(v.X, v.Y, v.Z)
            elseif tv == "Instance" then flat[k] = "Inst:" .. v:GetFullName()
            elseif type(v) == "table" then local n = 0 for _ in pairs(v) do n += 1 end flat[k] = "table#" .. n .. (typeof(v[1]) == "Vector3" and " of V3" or "")
            else flat[k] = tostring(v) end
        end
        local key = tostring(id) .. ":" .. tostring(e.Phase)
        if not W.raw[key] then
            W.raw[key] = flat
            writefile("Solo/StandOut/_worldevents.json", HttpService:JSONEncode(W.raw))
        end
    end) end
    -- the server sends revisions; ignore anything older than what we already have
    if type(e.EventId) == "string" and tonumber(e.Revision) then
        local r = W.revs[e.EventId]
        if r and tonumber(e.Revision) < r then return end
        W.revs[e.EventId] = tonumber(e.Revision)
    end
    -- the game ends every event with Phase "Cleanup"
    local over = e.Phase == "Cleanup" or e.Active == false or e.Ended == true
    if over then
        if W.live[id] then note(evLabel(id, e) .. " ended") end
        W.live[id] = nil
        return
    end
    local prev = W.live[id]
    W.live[id] = { data = e, seen = os.clock() }
    -- alert once per event, at the moment it's actually usable (trader trading, truck crashed, meteor landed)
    local ready = true
    if id == "WanderingTrader" then ready = e.Phase == "Trading" end
    if id == "MoneyTransport" then ready = e.Phase == "Driving" or e.Phase == "Loot" end
    local key = tostring(e.EventId or id) .. ":" .. tostring(e.Phase)
    W.alerted = W.alerted or {}
    if (not prev or prev.data.Phase ~= e.Phase) and ready and not W.alerted[key] and isBig(id) then
        W.alerted[key] = true
        local nm = evLabel(id, e)
        local what = ({ Loot = " - loot is down!", Trading = " is at the docks!", Driving = " is driving through town!", Scatter = " - arrow parts are landing!" })[tostring(e.Phase)] or " is live!"
        note(nm .. what)
        if Cfg.WorldAlerts then
            UI.notify("World Event", nm .. what)
            if Webhook then pcall(Webhook.post, "World Event", "**" .. nm .. "**" .. what, "BossPosts") end
        end
    end
end
function W.snapshot()
    if not WR then return end
    WR:FireServer("Snapshot")
end
if WR then
    bind("WorldEventFeed", WR.OnClientEvent, function(kind, a)
        if kind == "State" then
            applyEvent(a)
        elseif kind == "Snapshot" and type(a) == "table" then
            local seen = {}
            for _, e in ipairs(a) do
                local id = evName(e)
                if id then seen[id] = true end
                applyEvent(e)
            end
            for id in pairs(W.live) do if not seen[id] then W.live[id] = nil end end
            W.snapAt = os.clock()
        end
    end)
    task.spawn(W.snapshot)
end
-- real server age: workspace.ServerInfo.StartedAt (DistributedGameTime is only how long WE have been here)
function W.serverAge()
    local si = Workspace:FindFirstChild("ServerInfo")
    local st = si and tonumber(si:GetAttribute("StartedAt"))
    return st and math.max(0, Workspace:GetServerTimeNow() - st) or workspace.DistributedGameTime
end
local function eventsStopped()
    local age = W.serverAge()
    local cut = Workspace:GetAttribute("ServerWorldEventCutoffAgeSeconds")
    return Workspace:GetAttribute("ServerWorldEventsStopped") == true or (cut and age > cut)
end
W.stopped = eventsStopped
-- which world bosses are up right now (the boss model may not be streamed in yet: the live list says so too)
local BOSSES = { DIO = "DIO", Jotaro = "StandBoss" }
-- several event farms can be on at once: only one may move you at a time (boss > truck > drops > trader)
local function mayMove(name, prio)
    local m = W.mover
    if m and m.name ~= name and os.clock() < m.till and m.prio >= prio then return false end
    W.mover = { name = name, prio = prio, till = os.clock() + 4 }
    return true
end
local function liveBoss(which)
    for _, m in ipairs(allMobs()) do
        local cfg = tostring(m:GetAttribute("Config") or m.Name)
        -- the live event names its boss (BossName): match that too, in case Config differs
        for b, ev in pairs(BOSSES) do
            local bn = W.live[ev] and W.live[ev].data.BossName
            -- the boss model carries the event's id (attribute WorldEventBoss, seen live 2026-12-01)
            local evId = W.live[ev] and W.live[ev].data.EventId
            local tagged = evId and m:GetAttribute("WorldEventBoss") == evId
            if (which == "Any" or which == b) and alive(m) and (tagged or (bn and cfg == tostring(bn))) then return m, b end
        end
        if alive(m) and not claimedByOther(m) then
            for b in pairs(BOSSES) do
                if (which == "Any" or which == b) and cfg:find(b, 1, true) then return m, b end
            end
        end
    end
end
local function bossEventLive(which)
    for b, ev in pairs(BOSSES) do
        if (which == "Any" or which == b) and W.live[ev] then return W.live[ev], b end
    end
end
W.liveBoss = liveBoss
-- where an event is happening (to stream it in when its model isn't loaded)
local function eventPos(rec)
    local e = rec and rec.data
    if type(e) ~= "table" then return nil end
    local p = e.Position or e.Location or e.Origin or e.Spawn
    if typeof(p) == "Vector3" then return p end
    if typeof(p) == "CFrame" then return p.Position end
    local site = e.Site and gameFolder("WorldEventSites") and gameFolder("WorldEventSites"):FindFirstChild(tostring(e.Site))
    if site then local ok, cf = pcall(site.GetPivot, site) if ok then return cf.Position end end
end

-- ═══════ Live now ═══════
we:Section("Live Now")
local liveInfo = we:Info("")
local bt = we:Tiles({ "DIO", "Jotaro", "Boss Kills", "Truck Claims" })
we:Toggle("Event Alerts", "WorldAlerts", "pop a notice (and webhook) when a world event starts")
we:Button("Refresh Events", "ask the server for every live event right now", "Refresh", function() W.snapshot() end)

-- ═══════ World bosses ═══════
we:Section("World Bosses")
if rawget(Cfg, "WorldBossPick") == nil then Cfg.WorldBossPick = "Any" end
we:Dropdown("Boss", "WorldBossPick", { "Any", "DIO", "Jotaro" }, false, "which world boss to hunt")
local function hopTarget()
    local pick = Cfg.WorldHopFor or "Any Boss"
    if pick == "Any Boss" then return bossEventLive("Any") or liveBoss("Any") end
    if pick == "DIO" or pick == "Jotaro" then return bossEventLive(pick) or liveBoss(pick) end
    if pick == "Meteor" then return W.live.Meteor end
    if pick == "Money Transport" then return W.live.MoneyTransport end
    if pick == "Wandering Trader" then return W.live.WanderingTrader end
    if pick == "Any Event" then
        for id in pairs(W.live) do if isBig(id) then return true end end
        return false
    end
end
W.hopTarget = hopTarget
we:Toggle("Auto World Boss", "AutoWorldBoss", "fly to DIO / Jotaro the moment they spawn and fight until they drop", function(on)
    if not on then stop("AutoWorldBoss"); stop("WorldBossPos"); return end
    loop("AutoWorldBoss", function()
        local emptySince
        while Cfg.AutoWorldBoss do
            local ok = pcall(function()
                local m = liveBoss(Cfg.WorldBossPick)
                if m then
                    emptySince = nil
                    if not alive(char()) then task.wait(1) return end
                    if not mayMove("boss", 4) then task.wait(0.5) return end
                    local h = humOf(m)
                    -- never walk off a boss that is nearly dead (leaving DIO at 90 HP paid nothing, 2026-12-02), and
                    -- only retreat when really low: health barely comes back while it fights you
                    local function low() return Cfg.BackOffLow and healthPct(char()) < math.min(Cfg.BackOffHP or 30, 20) and healthPct(m) > 25 and os.clock() > (W.noRetreat or 0) end
                    W.busyUntil = os.clock() + 8
                    if low() then
                        stop("WorldBossPos")
                        parkAt(retreatCF(), function()
                            mayMove("boss", 4)
                            W.busyUntil = os.clock() + 8
                            return not Cfg.AutoWorldBoss or not alive(char()) or healthPct(char()) >= 60 or healthPct(m) <= 25 or not alive(m)
                        end, 20)
                        if healthPct(char()) < 60 then W.noRetreat = os.clock() + 60 end
                        return
                    end
                    fightMob(m, function()
                        W.busyUntil = os.clock() + 8
                        mayMove("boss", 4)
                        return Cfg.AutoWorldBoss and not low()
                    end, "WorldBossPos")
                    if h and h.Health <= 0 then W.kills += 1; note(mobKind(m) .. " defeated") end
                    return
                end
                stop("WorldBossPos")
                -- the event is live but the boss isn't loaded here: go to where it is so it streams in
                local rec = bossEventLive(Cfg.WorldBossPick)
                local pos = rec and eventPos(rec)
                if pos and mayMove("boss", 4) then
                    emptySince = nil
                    pcall(LP.RequestStreamAroundAsync, LP, pos, 3)
                    tpTo(CFrame.new(pos + Vector3.new(0, 8, 0)))
                    task.wait(1)
                    return
                end
                emptySince = emptySince or os.clock()
                task.wait(1)
            end)
            if not ok then task.wait(1) end
            task.wait(0.2)
        end
    end)
end, true)

-- ═══════ Money Transport ═══════
-- phases: Driving (SWAT truck crosses town) -> Loot (it crashes: beat the agents, hold a claim, 500 coins x3) -> Cleanup
we:Section("Money Transport")
local truckInfo = we:Info("Armored SWAT truck: when it crashes, beat the agents and hold a claim on the cash: <b>500 coins</b> each, up to 3.")
local function truck()
    local evId = W.live.MoneyTransport and W.live.MoneyTransport.data.EventId
    local v = gameFolder("Vehicles")
    for _, c in ipairs(v and v:GetChildren() or {}) do
        if c:GetAttribute("MoneyTransportEvent") then return c end
        -- anything tagged with the live event's id, or a SWAT vehicle that isn't a parked prop
        for _, a in pairs(c:GetAttributes()) do if evId and a == evId then return c end end
        if (c.Name:find("SWAT") or c:GetAttribute("VehicleType") == "SWAT") and not c:GetAttribute("StaticProp") then return c end
    end
    for _, f in ipairs({ gameFolder("WorldEventSites"), gameFolder("Map") and gameFolder("Map"):FindFirstChild("Throwable") }) do
        for _, c in ipairs(f and f:GetChildren() or {}) do
            if c:IsA("Model") and not c:GetAttribute("StaticProp") then
                for _, a in pairs(c:GetAttributes()) do if evId and a == evId then return c end end
                if c:GetAttribute("MoneyTransportEvent") then return c end
            end
        end
    end
    local f = gameFolder("WorldEventDrops")
    for _, c in ipairs(f and f:GetChildren() or {}) do
        if c:GetAttribute("MoneyTransportEvent") or c.Name:lower():find("money") or c.Name:lower():find("transport") or c.Name:lower():find("cash") then return c end
    end
end
W.truck = truck
-- every claim prompt near the crash (on the truck, or loot dropped beside it)
local function claimPrompts(center)
    local out = {}
    for _, root in ipairs({ truck(), gameFolder("WorldEventDrops") }) do
        for _, p in ipairs(root and root:GetDescendants() or {}) do
            if p:IsA("ProximityPrompt") and p.Enabled then
                local pp = promptPos(p)
                if pp and (not center or (pp - center).Magnitude < 60) then out[#out + 1] = { p = p, pos = pp } end
            end
        end
    end
    return out
end
we:Toggle("Auto Money Transport", "AutoMoneyTruck", "follow the SWAT truck, and when it crashes beat the agents and take every claim", function(on)
    if not on then stop("AutoMoneyTruck"); stop("TruckPos"); return end
    loop("AutoMoneyTruck", function()
        while Cfg.AutoMoneyTruck do
            pcall(function()
                local rec = W.live.MoneyTransport
                if not rec then task.wait(1) return end
                local phase = rec.data.Phase
                W.busyUntil = os.clock() + 8   -- the truck is out: stay in this server
                local t = truck()
                local center = t and select(2, pcall(t.GetPivot, t))
                center = typeof(center) == "CFrame" and center.Position or eventPos(rec)
                if not center or not mayMove("truck", 3) then task.wait(1) return end
                if phase ~= "Loot" then
                    -- still driving: hang above it so we're right there when it crashes
                    pcall(LP.RequestStreamAroundAsync, LP, center, 2)
                    tpTo(CFrame.new(center + Vector3.new(0, 18, 0)))
                    task.wait(0.6)
                    return
                end
                -- crashed: agents first. The shared enemy list leaves out "TransportAgent..." on purpose, so look for
                -- the guards here (agents / SWAT near the truck, or anything tagged with this event's id)
                local guards = {}
                local gp = gameFolder("Players")
                for _, m in ipairs(gp and gp:GetChildren() or {}) do
                    local r = hrpOf(m)
                    if r and alive(m) and not Players:GetPlayerFromCharacter(m) and (r.Position - center).Magnitude < 90 then
                        local tag = (m.Name .. " " .. tostring(m:GetAttribute("Config"))):lower()
                        local mine = tag:find("agent", 1, true) or tag:find("swat", 1, true)
                        for _, a in pairs(m:GetAttributes()) do if a == rec.data.EventId then mine = true end end
                        if mine then guards[#guards + 1] = m end
                    end
                end
                local g = nearestFrom(guards, 1e6)
                if g then
                    fightMob(g, function() return mayMove("truck", 3) and Cfg.AutoMoneyTruck and alive(g) and W.live.MoneyTransport ~= nil end, "TruckPos")
                    stop("TruckPos")
                    return
                end
                local ps = claimPrompts(center)
                if #ps == 0 then
                    tpTo(CFrame.new(center + Vector3.new(0, 6, 0)))
                    task.wait(1)
                    return
                end
                for _, c in ipairs(ps) do
                    if not Cfg.AutoMoneyTruck or not mayMove("truck", 3) then break end
                    tpTo(CFrame.new(c.pos + Vector3.new(0, 2.5, 3), c.pos))
                    task.wait(0.3)
                    -- firePrompt already holds for the prompt's full time and says whether the game accepted it
                    if firePrompt(c.p) then W.claims += 1 end
                    task.wait(0.8)
                end
            end)
            task.wait(0.3)
        end
    end)
end, true)

-- ═══════ Wandering Trader ═══════
we:Section("Wandering Trader")
local traderInfo = we:Info("")
local function traderModel()
    for _, f in ipairs({ gameFolder("NPCs"), gameFolder("WorldEventSites"), gameFolder("StoryActors"), Workspace }) do
        for _, c in ipairs(f and f:GetChildren() or {}) do
            local n = c.Name:lower()
            if c:IsA("Model") and (n:find("trader") or n:find("merchant") or n:find("wandering")) then return c end
        end
    end
end
local function docksPos()
    local map = gameFolder("Map")
    local d = map and map:FindFirstChild("Zentynal Docks")
    if not d then return nil end
    local p = d:FindFirstChildWhichIsA("BasePart", true)
    return p and p.Position
end
W.traderModel = traderModel
we:Button("Go To Trader", "fly to the Wandering Trader (or the docks while it's on the way)", "Go", function()
    local m = traderModel()
    local pos = m and select(2, pcall(m.GetPivot, m))
    pos = typeof(pos) == "CFrame" and pos.Position or (W.live.WanderingTrader and eventPos(W.live.WanderingTrader)) or docksPos()
    if not pos then return UI.notify("Trader", "Can't find the trader or the docks") end
    pcall(LP.RequestStreamAroundAsync, LP, pos, 3)
    tpTo(CFrame.new(pos + Vector3.new(0, 3, 6), pos))
end)
we:Toggle("Go To Trader When It Arrives", "AutoTrader", "fly to the docks the moment the Wandering Trader starts trading", function(on)
    if not on then return stop("AutoTrader") end
    loop("AutoTrader", function()
        local went
        while Cfg.AutoTrader do
            local rec = W.live.WanderingTrader
            local id = rec and rec.data.EventId
            if rec and rec.data.Phase == "Trading" and went ~= id and mayMove("trader", 1) then
                went = id
                local m = traderModel()
                local pos = m and select(2, pcall(m.GetPivot, m))
                pos = typeof(pos) == "CFrame" and pos.Position or eventPos(rec) or docksPos()
                if pos then
                    pcall(LP.RequestStreamAroundAsync, LP, pos, 3)
                    tpTo(CFrame.new(pos + Vector3.new(0, 3, 6), pos))
                    UI.notify("Trader", "You're at the Wandering Trader")
                end
            end
            task.wait(2)
        end
    end)
end)

-- ═══════ Meteors & drops ═══════
we:Section("Meteors & Drops")
we:Toggle("Collect Event Drops", "WorldDrops", "grab meteor fragments and other world-event loot as it lands", function(on)
    if not on then return stop("WorldDrops") end
    loop("WorldDrops", function()
        while Cfg.WorldDrops do
            pcall(function()
                local f = gameFolder("WorldEventDrops")
                local got = 0
                for _, d in ipairs(f and f:GetDescendants() or {}) do
                    if not Cfg.WorldDrops then break end
                    if d:IsA("ProximityPrompt") and d.Enabled and mayMove("drops", 2) then
                        W.busyUntil = os.clock() + 8
                        local pp = promptPos(d)
                        if pp then
                            tpTo(CFrame.new(pp + Vector3.new(0, 2.5, 2), pp))
                            task.wait(0.3)
                            if firePrompt(d) then Stats.Collected += 1 end
                            got += 1
                            task.wait(0.4)
                        end
                    end
                end
                -- nothing loaded near us: fly over the meteor impact sites so the fragments stream in
                if got == 0 then
                    local rec = W.live.Meteor
                    for id, r in pairs(W.live) do if not rec and tostring(id):find("Meteor") then rec = r end end
                    local e = rec and rec.data
                    local spots = {}
                    if e and type(e.Positions) == "table" then for _, p in pairs(e.Positions) do if typeof(p) == "Vector3" then spots[#spots + 1] = p end end end
                    if #spots == 0 and e and typeof(e.Position) == "Vector3" then spots[1] = e.Position end
                    W.dropSpot = ((W.dropSpot or 0) % math.max(#spots, 1)) + 1
                    local p = spots[W.dropSpot]
                    if p and mayMove("drops", 2) then
                        pcall(LP.RequestStreamAroundAsync, LP, p, 3)
                        tpTo(CFrame.new(p + Vector3.new(0, 6, 0)))
                        task.wait(1.5)
                    end
                end
            end)
            task.wait(1)
        end
    end)
end)

-- ═══════ Hopping ═══════
we:Section("Server Hop")
if rawget(Cfg, "WorldHopFor") == nil then Cfg.WorldHopFor = "Any Boss" end
if rawget(Cfg, "WorldBossHopWait") == nil then Cfg.WorldBossHopWait = 30 end
we:Dropdown("Hop For", "WorldHopFor", { "Any Boss", "DIO", "Jotaro", "Meteor", "Money Transport", "Wandering Trader", "Any Event" }, false, "what to look for in each server")
we:Toggle("Hop Until Event", "WorldBossHop", "hop servers until one has what you picked (keeps your toggles on, skips servers too old for events)", function(on)
    if not on then return stop("WorldHop") end
    loop("WorldHop", function()
        local since = os.clock()
        W.snapAt = nil
        W.snapshot()
        while Cfg.WorldBossHop do
            -- never decide before this server's event list has arrived (ask again until it does)
            if not W.snapAt then
                W.snapshot()
                since = os.clock()
            elseif hopTarget() then
                since = os.clock()
            -- busy with something the farms are doing (a boss fight / truck / drops): don't leave mid-way
            elseif (W.busyUntil or 0) > os.clock() then
                since = os.clock()
            elseif eventsStopped() or os.clock() - since > (Cfg.WorldBossHopWait or 30) then
                local why = eventsStopped() and "server too old for events" or ("nothing wanted here for " .. (Cfg.WorldBossHopWait or 30) .. "s")
                note(why .. ", hopping")
                pcall(appendfile or writefile, "Solo/StandOut/_hoplog.txt", os.date("%H:%M:%S") .. "  " .. game.JobId .. "  " .. why .. "\n")
                since = os.clock()
                serverHop()
            end
            task.wait(2)
        end
    end)
end, true)
we:Slider("Wait Before Hop", "WorldBossHopWait", 10, 300, 5, " s", "how long to wait in a server with nothing you want")

-- ═══════ Schedule ═══════
we:Section("Event Schedule")
local sched = {}
for id, d in pairs(DEFS) do
    if type(d) == "table" and not tostring(id):find("^RainMeteor") and d.MinInterval then
        local chance = tonumber(d.Chance) or 1
        sched[#sched + 1] = ("<b>%s</b> · rolls every ~%d min%s%s"):format(tostring(d.DisplayName or d.NaturalBoss or id), math.floor(d.MinInterval / 60),
            chance < 1 and (" (" .. math.floor(chance * 1000 + 0.5) / 10 .. "%)") or "", d.Duration and (", lasts " .. math.floor(d.Duration / 60) .. " min") or "")
    end
end
table.sort(sched)
we:Info(#sched > 0 and table.concat(sched, "<br/>") or "No event schedule found")
local logInfo = we:Info("")

local function fmt(s) return s and ("%d:%02d"):format(s // 60, s % 60) or "?" end
loop("WorldTiles", function()
    local tick = 0
    while true do
        pcall(function()
            tick += 1
            if tick % 15 == 0 then W.snapshot() end   -- re-sync every ~15 s
            local dio, jo = liveBoss("DIO"), liveBoss("Jotaro")
            local dioE, joE = W.live.DIO, W.live.StandBoss
            bt.DIO.Text = dio and (math.floor(healthPct(dio)) .. "% HP") or (dioE and ("live · " .. fmt(evLeft(dioE.data)))) or "Not up"
            bt.Jotaro.Text = jo and (math.floor(healthPct(jo)) .. "% HP") or (joE and ("live · " .. fmt(evLeft(joE.data)))) or "Not up"
            bt["Boss Kills"].Text = tostring(W.kills)
            bt["Truck Claims"].Text = tostring(W.claims)
            local tr = W.live.WanderingTrader
            traderInfo:Set(tr and ("Wandering Trader: <b>%s</b>, %s left"):format(tr.data.Phase == "Trading" and "trading at the docks" or "on the way", fmt(evLeft(tr.data))) or "Wandering Trader: not here (rolls every 2 h, 50% chance, stays ~26 min)")
            local parts = {}
            for id, rec in pairs(W.live) do
                local d = DEFS[id]
                local ph = rec.data.Phase and ("  [" .. tostring(rec.data.Phase) .. "]") or ""
                parts[#parts + 1] = ("<b>%s</b>%s  %s left"):format(evLabel(id, rec.data), ph, fmt(evLeft(rec.data)))
            end
            table.sort(parts)
            local age = W.serverAge()
            local head = eventsStopped() and "<b>This server is too old for world events</b> (hop to a newer one)<br/>" or ""
            liveInfo:Set(head .. (#parts > 0 and table.concat(parts, "   ·   ") or "No world events live in this server") ..
                ("<br/>Server age %d:%02d"):format(age // 3600, age // 60 % 60))
            logInfo:Set(#W.log > 0 and table.concat(W.log, "<br/>") or "No events seen yet this session")
        end)
        task.wait(1)
    end
end)
end)()
-- ═══════════════════════════════ STAND ═══════════════════════════════
do
UI.group("STAND")
local standPage = UI.page("Stand", "Auto Roll, Stats & Summon", "star")

local Arrows = Mods and select(2, pcall(require, Mods:FindFirstChild("Arrows")))
if type(Arrows) ~= "table" then Arrows = nil end
local RARITY_RANK = { Rare = 1, Epic = 2, Legendary = 3, Mythic = 4, Pinnacle = 5 }
local standRarity, standOdds, standOptions = {}, {}, {}
pcall(function()
    local pool = Arrows.getPool()
    local total = 0
    for _, tier in ipairs(pool) do total += tier.weight or 0 end
    for _, tier in ipairs(pool) do
        local n = #(tier.items or {})
        for _, it in ipairs(tier.items or {}) do
            local name = it.name or it.Name
            standRarity[name] = tier.rarity
            standOdds[name] = (tier.weight or 0) / math.max(total, 1) / math.max(n, 1) * 100
        end
    end
end)
for name in pairs(standRarity) do standOptions[#standOptions + 1] = name end
table.sort(standOptions, function(a, b)
    local ra, rb = RARITY_RANK[standRarity[a]] or 0, RARITY_RANK[standRarity[b]] or 0
    if ra ~= rb then return ra > rb end
    return a < b
end)
local standLabels = {}
for _, n in ipairs(standOptions) do
    standLabels[#standLabels + 1] = { label = ("%s  ·  %s  %.2f%%"):format(n, standRarity[n] or "?", standOdds[n] or 0), value = n }
end
if type(rawget(Cfg, "WantedStands")) ~= "table" then Cfg.WantedStands = {} end
if rawget(Cfg, "KeepRarity") == nil then Cfg.KeepRarity = "Off" end
if rawget(Cfg, "ArrowType") == nil then Cfg.ArrowType = "Mysterious Arrow" end

local function arrowTypes()
    local t = {}
    for name in pairs(inventory()) do if name:find("Arrow") then t[#t + 1] = name end end
    table.sort(t)
    if #t == 0 then t = { "Mysterious Arrow" } end
    return t
end
local function findItem(name)
    local ok, list = pcall(function() return HttpService:JSONDecode(dataVal("Inventory", "[]")) end)
    if not ok then return nil end
    for _, it in ipairs(list) do
        if it.Name == name and it.ID then return it end
    end
end
local function keepStand(name)
    for _, w in ipairs(Cfg.WantedStands) do if w == name then return true end end
    local min = RARITY_RANK[(Cfg.KeepRarity or ""):gsub("%+", "")]
    if min and (RARITY_RANK[standRarity[name]] or 0) >= min then return true end
    return false
end

standPage:Section("Auto Roll")
local rollInfo = standPage:Info("")
standPage:Toggle("Auto Roll", "AutoRoll", "use arrows until you land a stand you want", function(on)
    if not on then stop("AutoRoll"); return stop("RollConfirm") end
    local Item = remote("Item")
    if not Item then UI.notify("Auto Roll", "Item remote not found"); return UI.setToggle("AutoRoll", false) end
    -- the server answers a Use with a token the client must confirm
    bind("RollConfirm", Item.OnClientEvent, function(kind, payload)
        if kind == "ConfirmArrowUse" and type(payload) == "table" and Cfg.AutoRoll then
            Item:FireServer("ConfirmUse", payload.Name, payload.ID, payload.Token)
        end
    end)
    loop("AutoRoll", function()
        local rolls = 0
        while Cfg.AutoRoll do
            local current = tostring(dataVal("Stand", "None"))
            if keepStand(current) then
                UI.notify("Auto Roll", "Got " .. current .. "! Stopping.")
                if Webhook then Webhook.post("Stand Roll", ("Kept **%s** (%s) after %d roll(s)"):format(current, standRarity[current] or "?", rolls), "RollPosts") end
                break
            end
            if #Cfg.WantedStands == 0 and Cfg.KeepRarity == "Off" then
                UI.notify("Auto Roll", "Pick wanted stands or a Keep rarity first")
                break
            end
            local it = findItem(Cfg.ArrowType)
            if not it then UI.notify("Auto Roll", "Out of " .. tostring(Cfg.ArrowType)); break end
            Item:FireServer("Use", it.Name, it.ID)
            -- wait for the stand to change (the roll animation takes a few seconds)
            local t0 = os.clock()
            repeat task.wait(0.25) until not Cfg.AutoRoll or tostring(dataVal("Stand", "None")) ~= current or os.clock() - t0 > 25
            rolls += 1
            local now = tostring(dataVal("Stand", "None"))
            if now ~= current then
                Stats.Rolls = (Stats.Rolls or 0) + 1
                UI.notify("Auto Roll", ("Roll %d: %s (%s)"):format(rolls, now, standRarity[now] or "?"))
                if Webhook then Webhook.post("Stand Roll", ("Rolled **%s** (%s)"):format(now, standRarity[now] or "?"), "RollPosts") end
            end
            task.wait(1.5)
        end
        UI.setToggle("AutoRoll", false)
        stop("RollConfirm")
    end)
end, true)
standPage:Dropdown("Wanted Stands", "WantedStands", standLabels, true, "stop when you roll any of these")
standPage:Dropdown("Keep Rarity", "KeepRarity", { "Off", "Legendary+", "Mythic+", "Pinnacle" }, false, "also stop on anything this rare")
standPage:Dropdown("Arrow Type", "ArrowType", arrowTypes, false, "which arrow to use")

loop("RollInfo", function()
    while true do
        pcall(function()
            local cur = tostring(dataVal("Stand", "None"))
            local n = 0
            local it = inventory()[Cfg.ArrowType]
            rollInfo:Set(("Current: <b>%s</b> (%s)   ·   %s left: <b>%d</b>   ·   Rolls this session: <b>%d</b>"):format(cur, standRarity[cur] or "?", tostring(Cfg.ArrowType), it or n, Stats.Rolls or 0))
        end)
        task.wait(1)
    end
end)

standPage:Section("Stand Odds")
do
    local parts = {}
    pcall(function()
        for _, r in ipairs({ "Pinnacle", "Mythic", "Legendary", "Epic", "Rare" }) do
            local names = {}
            for _, n in ipairs(standOptions) do if standRarity[n] == r then names[#names + 1] = n end end
            local each = #names > 0 and standOdds[names[1]] or 0
            parts[#parts + 1] = ("<b>%s</b> (%.2f%% each): %s"):format(r, each, table.concat(names, ", "))
        end
    end)
    standPage:Info(#parts > 0 and table.concat(parts, "\n") or "Odds unavailable")
end

standPage:Section("Auto Stats")
for k, v in pairs({ StatDamage = 1, StatHealth = 1, StatAbility = 1 }) do if rawget(Cfg, k) == nil then Cfg[k] = v end end
standPage:Toggle("Auto Stats", "AutoStats", "spend points automatically in the ratio below", function(on)
    if not on then return stop("AutoStats") end
    local Data = remote("Data")
    if not Data then UI.notify("Auto Stats", "Data remote not found"); return UI.setToggle("AutoStats", false) end
    loop("AutoStats", function()
        while Cfg.AutoStats do
            local pts = tonumber(dataVal("Points", 0)) or 0
            if pts > 0 then
                -- spend toward whichever stat is furthest under its share of the ratio
                local w = { Damage = Cfg.StatDamage, Health = Cfg.StatHealth, Ability = Cfg.StatAbility }
                local sumW = w.Damage + w.Health + w.Ability
                if sumW > 0 then
                    local cur = { Damage = tonumber(dataVal("Damage", 0)) or 0, Health = tonumber(dataVal("Health", 0)) or 0, Ability = tonumber(dataVal("Ability", 0)) or 0 }
                    local total = cur.Damage + cur.Health + cur.Ability + 1
                    local pick, gap
                    for stat, weight in pairs(w) do
                        if weight > 0 then
                            local g = weight / sumW - cur[stat] / total
                            if not gap or g > gap then pick, gap = stat, g end
                        end
                    end
                    if pick then pcall(Data.InvokeServer, Data, "Stats", pick, 1) end
                end
                task.wait(0.35)
            else
                task.wait(2)
            end
        end
    end)
end, true)
standPage:Slider("Damage", "StatDamage", 0, 10, 1, "", "share of points for Damage")
standPage:Slider("Health", "StatHealth", 0, 10, 1, "", "share of points for Health")
standPage:Slider("Ability", "StatAbility", 0, 10, 1, "", "share of points for Ability")

standPage:Section("Summon")
standPage:Toggle("Auto Summon", "AutoSummon2", "same as Combat → Auto Summon", function(on)
    UI.setToggle("AutoSummon", on)
end)

end
-- ═══════════════════════════════ STATS ═══════════════════════════════
do
local statsPage = UI.page("Stats", "Auto Stat Points", "up")
local DataR = remote("Data")
local function spend(stat, n)
    for _ = 1, n or 1 do
        if (tonumber(dataVal("Points", 0)) or 0) <= 0 or not DataR then return end
        pcall(DataR.InvokeServer, DataR, "Stats", stat, 1)
        task.wait(0.25)
    end
end
statsPage:Section("Your Stats")
local st = statsPage:Tiles({ "Points", "Damage", "Health", "Ability" })
loop("StatsTiles", function()
    while true do
        pcall(function()
            for _, k in ipairs({ "Points", "Damage", "Health", "Ability" }) do st[k].Text = tostring(dataVal(k, "-")) end
        end)
        task.wait(1)
    end
end)
statsPage:Section("Auto Spend")
statsPage:Toggle("Auto Use Stat Points", "AutoStats3", "spend every point the moment you get it", function(on)
    UI.setToggle("AutoStats", on)
end)
local PRESETS = {
    ["All Damage"] = { 1, 0, 0 }, ["All Health"] = { 0, 1, 0 }, ["All Ability"] = { 0, 0, 1 },
    ["Balanced"] = { 1, 1, 1 }, ["Glass Cannon"] = { 3, 1, 1 }, ["Tank"] = { 1, 3, 1 }, ["Stand Master"] = { 1, 1, 3 },
}
if rawget(Cfg, "StatPreset") == nil then Cfg.StatPreset = "Custom" end
statsPage:Dropdown("Build", "StatPreset", { "Custom", "All Damage", "All Health", "All Ability", "Balanced", "Glass Cannon", "Tank", "Stand Master" }, false, "sets the Damage / Health / Ability ratio", function(v)
    local p = PRESETS[v]
    if p then
        Cfg.StatDamage, Cfg.StatHealth, Cfg.StatAbility = p[1], p[2], p[3]
        UI.refresh()
        UI.notify("Stats", v .. " build set")
    end
end)
statsPage:Info("The ratio sliders live on the <b>Stand</b> tab; picking a build here sets them for you.")
statsPage:Section("Spend Now")
statsPage:Button("+1 Damage", "spend one point on Damage", "+1", function() spend("Damage", 1) end)
statsPage:Button("+1 Health", "spend one point on Health", "+1", function() spend("Health", 1) end)
statsPage:Button("+1 Ability", "spend one point on Ability", "+1", function() spend("Ability", 1) end)
statsPage:Button("Spend All (Build)", "spend every point using your build ratio", "Spend", function()
    local was = Cfg.AutoStats
    UI.setToggle("AutoStats", true)
    local t0 = os.clock()
    repeat task.wait(0.3) until (tonumber(dataVal("Points", 0)) or 0) <= 0 or os.clock() - t0 > 30
    if not was then UI.setToggle("AutoStats", false) end
    UI.notify("Stats", "All points spent")
end)
end

-- ═══════════════════════════════ PLAYER extras ═══════════════════════════════
do
player:Section("Jump")
player:Toggle("Ignore Jump Lock", "IgnoreJumpLock", "jump even when the game disables it", function(on)
    if not on then return stop("IgnoreJumpLock") end
    bind("IgnoreJumpLock", RunService.Heartbeat, function()
        local h = myHum()
        if h then pcall(h.SetStateEnabled, h, Enum.HumanoidStateType.Jumping, true) end
    end)
end)
player:Toggle("Bunny Hop", "BunnyHop", "auto jump while moving", function(on)
    if not on then return stop("BunnyHop") end
    bind("BunnyHop", RunService.Heartbeat, function()
        local h = myHum()
        if h and h.MoveDirection.Magnitude > 0 and h.FloorMaterial ~= Enum.Material.Air then h.Jump = true end
    end)
end)

-- cooldowns live in one state table inside the game's PlayerController (rebuilt every respawn)
player:Section("Cooldowns")
local cdState = { t = nil, char = nil, scanAt = 0 }
local function findStates()
    local c = char()
    if cdState.t and cdState.char == c then return cdState.t end
    if os.clock() < cdState.scanAt then return nil end
    -- a memory scan is heavy: once per character spawn, then at most every 30 s if it found nothing
    cdState.scanAt = os.clock() + ((cdState.scannedFor == c) and 30 or 2)
    cdState.scannedFor = c
    cdState.t = nil
    task.spawn(function()
        -- filtergc (when the executor has it) finds the table without walking all of memory
        if filtergc then
            local ok, hit = pcall(filtergc, "table", { Keys = { "GlobalDashCD", "DashCooldown" } }, true)
            if ok and type(hit) == "table" then cdState.t, cdState.char = hit, c return end
        end
        for _, t in ipairs(getgc and getgc(true) or {}) do
            if type(t) == "table" and rawget(t, "GlobalDashCD") ~= nil and rawget(t, "DashCooldown") ~= nil then
                cdState.t, cdState.char = t, c
                break
            end
        end
    end)
end
local CD_FLAGS = {
    InfDash = { "DashCooldown", "GlobalDashCD" },
    NoJumpCD = { "JumpCD" },
    InfDoubleJump = { "DoubleJumped" },
    NoRunCD = { "RunCD" },
    NoBlockCD = { "BlockCooldown" },
    NoSwingCD = { "SwingCooldown" },
}
local function cdTick()
    local any = false
    for flag in pairs(CD_FLAGS) do if Cfg[flag] then any = true break end end
    if not any then return stop("NoCooldowns") end
    bind("NoCooldowns", RunService.Heartbeat, function()
        local s = findStates()
        if not s then return end
        for flag, keys in pairs(CD_FLAGS) do
            if Cfg[flag] then for _, k in ipairs(keys) do if s[k] == true then s[k] = false end end end
        end
    end)
end
player:Toggle("Infinite Dash", "InfDash", "dash again right away, no cooldown", cdTick)
player:Toggle("No Jump Cooldown", "NoJumpCD", "jump again the moment you land", cdTick)
player:Toggle("Infinite Double Jump", "InfDoubleJump", "double jump as many times as you want in the air", cdTick)
player:Toggle("No Run Cooldown", "NoRunCD", "start running again instantly", cdTick)
player:Toggle("No Block Cooldown", "NoBlockCD", "block again straight after a block breaks or ends", cdTick)
player:Toggle("Fast Attacks", "NoSwingCD", "skip the wait between basic attack swings", cdTick)
if rawget(Cfg, "DashBoost") == nil then Cfg.DashBoost = 1.5 end
player:Toggle("Longer Dash", "LongDash", "dash further and faster", function(on)
    local bd = LP:FindFirstChild("Data") and LP.Data:FindFirstChild("BonusDash")
    if not bd then return end
    cdState.baseDash = cdState.baseDash or bd.Value
    if not on then stop("LongDash"); bd.Value = cdState.baseDash; return end
    bind("LongDash", RunService.Heartbeat, function()
        local want = cdState.baseDash * (Cfg.DashBoost or 1.5)
        if bd.Value ~= want then bd.Value = want end
    end)
end)
player:Slider("Dash Boost", "DashBoost", 1, 3, 0.1, "x", "how much further Longer Dash goes")

-- ── Player → World Tools: water walk, gravity, click delete ──
player:Section("World Tools")
local wwPart
-- the game's own water map (Modules.WaterSurface): ContainsVolume(pos) is true inside any lake / sea / puddle
local WaterMod
pcall(function() WaterMod = require(Mods:FindFirstChild("WaterSurface")) end)
local function waterTop(p)
    if not WaterMod then return nil end
    local top
    for dy = -8, 1.5, 0.5 do
        local ok, r = pcall(WaterMod.ContainsVolume, p + Vector3.new(0, dy, 0))
        if ok and r then top = p.Y + dy end
    end
    return top
end
player:Toggle("Water Walk", "WaterWalk", "walk and run on top of lakes, the sea and puddles like solid ground", function(on)
    if not on then
        stop("WaterWalk")
        if wwPart then wwPart:Destroy() wwPart = nil end
        return
    end
    local nextCheck, surfaceY = 0, nil
    bind("WaterWalk", RunService.Heartbeat, function()
        local r, h = myHRP(), myHum()
        if not (r and h) then return end
        if os.clock() > nextCheck then
            nextCheck = os.clock() + 0.1
            local legs = (h.RigType == Enum.HumanoidRigType.R6) and 2 or h.HipHeight
            local feet = r.Position - Vector3.new(0, legs + r.Size.Y / 2, 0)
            local top = waterTop(feet)
            surfaceY = top and (top + 0.5) or nil
        end
        if not surfaceY then
            if wwPart then wwPart.CFrame = CFrame.new(0, -5000, 0) end
            return
        end
        if not wwPart then
            wwPart = Instance.new("Part")
            wwPart.Name = "SoloWaterWalk"
            wwPart.Size = Vector3.new(14, 1, 14)
            wwPart.Anchored = true
            wwPart.Transparency = 1
            wwPart.CanQuery = false
            wwPart.Parent = Workspace
        end
        wwPart.CFrame = CFrame.new(r.Position.X, surfaceY - 0.5, r.Position.Z)
        -- fell in before the floor caught us: pop back up
        local feetY = r.Position.Y - ((h.RigType == Enum.HumanoidRigType.R6) and 2 or h.HipHeight) - r.Size.Y / 2
        if feetY < surfaceY - 1 then
            local v = r.AssemblyLinearVelocity
            r.AssemblyLinearVelocity = Vector3.new(v.X, 30, v.Z)
        end
    end)
end)
if rawget(Cfg, "GravityValue") == nil then Cfg.GravityValue = 196.2 end
local baseGravity = Workspace.Gravity
player:Toggle("Custom Gravity", "CustomGravity", "change gravity for your character (lower = floatier jumps)", function(on)
    if not on then stop("CustomGravity") Workspace.Gravity = baseGravity return end
    bind("CustomGravity", RunService.Heartbeat, function()
        if Workspace.Gravity ~= Cfg.GravityValue then Workspace.Gravity = Cfg.GravityValue end
    end)
end)
player:Slider("Gravity", "GravityValue", 20, 400, 1, "", "196 is normal")
local deleted = {}
player:Toggle("Ctrl+Click Delete", "ClickDelete", "hold Ctrl and click a wall or prop to hide it (only on your screen)", function(on)
    if not on then return stop("ClickDelete") end
    local mouse = LP:GetMouse()
    bind("ClickDelete", mouse.Button1Down, function()
        if not UIS:IsKeyDown(Enum.KeyCode.LeftControl) then return end
        local t = mouse.Target
        local m = t and t:FindFirstAncestorOfClass("Model")
        if t and t:IsA("BasePart") and not t:IsDescendantOf(char()) and not (m and m:FindFirstChildOfClass("Humanoid")) then
            deleted[#deleted + 1] = { part = t, parent = t.Parent }
            t.Parent = nil
        end
    end)
end)
player:Button("Restore Deleted", "bring back everything Ctrl+Click Delete hid", "Restore", function()
    for i = #deleted, 1, -1 do
        local d = deleted[i]
        pcall(function() d.part.Parent = d.parent end)
        deleted[i] = nil
    end
    UI.notify("World Tools", "Restored")
end)

player:Section("Character")
player:Toggle("No Anims", "NoAnims", "stop all character animations", function(on)
    if not on then return stop("NoAnims") end
    bind("NoAnims", RunService.Heartbeat, function()
        local h = myHum()
        local a = h and h:FindFirstChildOfClass("Animator")
        if a then for _, t in ipairs(a:GetPlayingAnimationTracks()) do t:Stop(0) end end
    end)
end)
if rawget(Cfg, "AnimSpeed") == nil then Cfg.AnimSpeed = 1 end
player:Toggle("Anim Speed", "AnimSpeedOn", "speed up or slow down your animations", function(on)
    if not on then return stop("AnimSpeedOn") end
    bind("AnimSpeedOn", RunService.Heartbeat, function()
        local h = myHum()
        local a = h and h:FindFirstChildOfClass("Animator")
        if a then for _, t in ipairs(a:GetPlayingAnimationTracks()) do if t.Speed ~= Cfg.AnimSpeed then t:AdjustSpeed(Cfg.AnimSpeed) end end end
    end)
end)
player:Slider("Animation Speed", "AnimSpeed", 0.2, 4, 0.1, "x", "animation playback speed")
player:Button("Kill Self", "reset your character", "Reset", function()
    local h = myHum()
    if h then h.Health = 0 end
end)
local deathCF
player:Toggle("TP Back On Death", "TPBack", "respawn where you died", function(on)
    if not on then stop("TPBackDie"); return stop("TPBackSpawn") end
    local function hook()
        local h = myHum()
        if h then bind("TPBackDie", h.Died, function() local r = myHRP(); deathCF = r and r.CFrame end) end
    end
    hook()
    bind("TPBackSpawn", LP.CharacterAdded, function(c)
        c:WaitForChild("HumanoidRootPart", 10)
        task.wait(1.5)
        if deathCF and myHRP() then tpTo(deathCF) end
        hook()
    end)
end)
local safeCF
player:Toggle("Anti Void", "AntiVoid", "pull you back if you fall out of the map", function(on)
    if not on then return stop("AntiVoid") end
    bind("AntiVoid", RunService.Heartbeat, function()
        local r = myHRP()
        if not r then return end
        if r.Position.Y > Workspace.FallenPartsDestroyHeight + 80 then
            local h = myHum()
            if h and h.FloorMaterial ~= Enum.Material.Air then safeCF = r.CFrame end
        elseif safeCF then
            r.AssemblyLinearVelocity = Vector3.zero
            r.CFrame = safeCF + Vector3.new(0, 5, 0)
        end
    end)
end)
player:Toggle("No Killbricks", "NoKillbricks", "stop touching damage parts", function(on)
    for _, p in ipairs(Workspace:GetDescendants()) do
        if p:IsA("BasePart") and p:FindFirstChildOfClass("TouchTransmitter") and (p.Name:lower():find("kill") or p.Name:lower():find("lava") or p.Name:lower():find("damage")) then
            p.CanTouch = not on
        end
    end
end)
player:Toggle("Anti Fling", "AntiFling", "other players can't push or fling you", function(on)
    if not on then return stop("AntiFling") end
    bind("AntiFling", RunService.Stepped, function()
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character then
                for _, b in ipairs(p.Character:GetChildren()) do
                    if b:IsA("BasePart") then b.CanCollide = false end
                end
            end
        end
    end)
end)
player:Toggle("Local Headless", "Headless", "hide your head (only you see it)", function(on)
    local c = char()
    local head = c and c:FindFirstChild("Head")
    if head then
        head.Transparency = on and 1 or 0
        for _, d in ipairs(head:GetChildren()) do if d:IsA("Decal") then d.Transparency = on and 1 or 0 end end
    end
end)
if rawget(Cfg, "SpinSpeed") == nil then Cfg.SpinSpeed = 20 end
player:Toggle("Spinbot", "Spinbot", "spin your character", function(on)
    if not on then return stop("Spinbot") end
    bind("Spinbot", RunService.Heartbeat, function(dt)
        local r = myHRP()
        if r then r.CFrame = r.CFrame * CFrame.Angles(0, math.rad(Cfg.SpinSpeed * 60 * dt), 0) end
    end)
end)
player:Slider("Spin Speed", "SpinSpeed", 1, 100, 1, "", "degrees per frame")

player:Section("Identity (local only)")
local nameBox = player:Input("Display Name", "what you see on your nametag", LP.DisplayName)
local function renameTags(fn)
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("TextLabel") and d:FindFirstAncestorWhichIsA("BillboardGui") then pcall(fn, d) end
    end
    for _, d in ipairs(LP.PlayerGui:GetDescendants()) do
        if d:IsA("TextLabel") then pcall(fn, d) end
    end
end
local originalTexts = {}
player:Button("Apply Name", "replace your name everywhere on your screen", "Apply", function()
    local new = nameBox.Text ~= "" and nameBox.Text or LP.DisplayName
    renameTags(function(l)
        if l.Text:find(LP.DisplayName, 1, true) or l.Text:find(LP.Name, 1, true) then
            originalTexts[l] = originalTexts[l] or l.Text
            l.Text = originalTexts[l]:gsub(LP.DisplayName, new):gsub(LP.Name, new)
        end
    end)
    UI.notify("Identity", "Name applied locally")
end)
player:Button("Reset Name", "put your real name back", "Reset", function()
    for l, t in pairs(originalTexts) do if l.Parent then l.Text = t end end
    originalTexts = {}
end)
local function setCharHidden(c, hidden)
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("BasePart") or d:IsA("Decal") then
            if hidden then
                d:SetAttribute("SoloT", d:GetAttribute("SoloT") or d.Transparency)
                d.LocalTransparencyModifier = 1
            else
                d.LocalTransparencyModifier = 0
            end
        end
    end
end
player:Toggle("Hide Other Players", "HideOthers", "make everyone else invisible on your screen", function(on)
    if not on then
        stop("HideOthers")
        for _, p in ipairs(Players:GetPlayers()) do if p ~= LP and p.Character then setCharHidden(p.Character, false) end end
        return
    end
    loop("HideOthers", function()
        while Cfg.HideOthers do
            for _, p in ipairs(Players:GetPlayers()) do if p ~= LP and p.Character then setCharHidden(p.Character, true) end end
            task.wait(1)
        end
    end)
end)
player:Toggle("Hide All Names", "HideNames", "hide every overhead nametag", function(on)
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("BillboardGui") and d.Parent and d.Parent:IsA("BasePart") and d.Parent.Name == "Head" then d.Enabled = not on end
    end
end)

end
-- ═══════════════════════════════ ESP extras ═══════════════════════════════
do
local objESP = {}
local function objMark(key, inst, text, color)
    objESP[key] = objESP[key] or {}
    local e = objESP[key][inst]
    if not e then
        local adorn = inst:IsA("BasePart") and inst or (inst:IsA("Model") and (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)))
        if not adorn then return end
        local hl = Instance.new("Highlight")
        hl.FillTransparency, hl.OutlineTransparency = Cfg.ObjFill or 0.75, 0
        hl.DepthMode, hl.Adornee = Enum.HighlightDepthMode.AlwaysOnTop, inst
        hl.Parent = espRoot
        local bb = Instance.new("BillboardGui")
        bb.Size, bb.StudsOffset, bb.AlwaysOnTop, bb.Adornee = UDim2.fromOffset(180, 30), Vector3.new(0, 2.5, 0), true, adorn
        bb.Parent = espRoot
        local l = Instance.new("TextLabel")
        l.Size, l.BackgroundTransparency, l.Font, l.TextSize, l.TextStrokeTransparency = UDim2.fromScale(1, 1), 1, Enum.Font.BuilderSansBold, 12, 0.4
        l.Parent = bb
        e = { hl = hl, bb = bb, l = l }
        objESP[key][inst] = e
    end
    e.hl.FillColor, e.hl.OutlineColor, e.l.TextColor3 = color, color, color
    e.l.Text = text
    return e
end
local function objClear(key, keep)
    for inst, e in pairs(objESP[key] or {}) do
        if not (keep and keep[inst]) then pcall(function() e.hl:Destroy(); e.bb:Destroy() end); objESP[key][inst] = nil end
    end
end
local function objLoop(flag, key, gather, color)
    if not Cfg[flag] then stop(flag); return objClear(key) end
    loop(flag, function()
        while Cfg[flag] do
            local me, keep = myHRP(), {}
            for _, item in ipairs(gather()) do
                local inst, text = item[1], item[2]
                local pos = pivotOf(inst)
                local d = me and pos and (pos.Position - me.Position).Magnitude or 0
                if d <= Cfg.ESPRange then
                    keep[inst] = true
                    objMark(key, inst, ("%s [%dm]"):format(text, d), color)
                end
            end
            objClear(key, keep)
            task.wait(0.5)
        end
        objClear(key)
    end)
end

vis:Section("Mob ESP")
vis:Toggle("Mob ESP", "MobESP", "enemies, bosses and their health", function()
    objLoop("MobESP", "mob", function()
        local t = {}
        for _, m in ipairs(allMobs()) do
            if alive(m) and (not Cfg.MobESPOnly or Cfg.MobESPOnly == "Any Enemy" or mobKind(m) == Cfg.MobESPOnly) then
                t[#t + 1] = { m, ("%s%s  %d%%"):format(isBoss(m) and "★ " or "", m.Name, math.floor(healthPct(m))) }
            end
        end
        return t
    end, Color3.fromRGB(255, 120, 90))
end)
if rawget(Cfg, "MobESPOnly") == nil then Cfg.MobESPOnly = "Any Enemy" end
vis:Dropdown("Only These Mobs", "MobESPOnly", mobNames, false, "limit mob ESP to one enemy")

vis:Section("Object ESP")
vis:Toggle("NPC ESP", "NPCESP", "quest givers and shops", function()
    objLoop("NPCESP", "npc", function()
        local t, f = {}, gameFolder("NPCs")
        if f then for _, n in ipairs(f:GetChildren()) do t[#t + 1] = { n, n.Name } end end
        return t
    end, Color3.fromRGB(120, 200, 255))
end)
vis:Toggle("Dropped Item ESP", "ItemESP", "loose items you can pick up", function()
    objLoop("ItemESP", "item", function()
        local t = {}
        for _, p in ipairs(promptsMatching(function(p) return ITEM_ACTIONS[p.ActionText] end)) do
            local holder = p.Parent:IsA("Attachment") and p.Parent.Parent or p.Parent
            t[#t + 1] = { holder, p.ObjectText ~= "" and p.ObjectText or p.ActionText }
        end
        return t
    end, Color3.fromRGB(255, 215, 90))
end)
vis:Toggle("Arrow Spawn ESP", "ArrowESP", "every arrow spawn point", function()
    objLoop("ArrowESP", "arrow", function()
        local t = {}
        for i, n in ipairs(arrowNodes()) do t[#t + 1] = { n, "Arrow spot " .. i } end
        return t
    end, Color3.fromRGB(255, 160, 255))
end)
vis:Toggle("Quest ESP", "QuestESP", "quest markers, zones and interactables", function()
    objLoop("QuestESP", "quest", function()
        local t = {}
        for _, inst in ipairs(questTargets()) do t[#t + 1] = { inst, inst.Name } end
        return t
    end, Color3.fromRGB(140, 255, 170))
end)

end
-- ═══════════════════════════════ SERVER ═══════════════════════════════
do
UI.group("SYSTEM")
local server = UI.page("Server", "Info, Hops & Alerts", "bars")
server:Section("This Server")
local serverTiles = server:Tiles({ "Server Age", "Day / Night", "Players", "Job ID" })
loop("ServerTiles", function()
    while true do
        pcall(function()
            local age = math.floor(Workspace.DistributedGameTime)
            serverTiles["Server Age"].Text = ("%dh %02dm"):format(age // 3600, age // 60 % 60)
            local h = Lighting.ClockTime
            serverTiles["Day / Night"].Text = ((h >= 6 and h < 18) and "Day " or "Night ") .. ("%02d:%02d"):format(math.floor(h), math.floor((h % 1) * 60))
            serverTiles.Players.Text = #Players:GetPlayers() .. " / " .. Players.MaxPlayers
            serverTiles["Job ID"].Text = game.JobId:sub(1, 8) .. "…"
        end)
        task.wait(1)
    end
end)
server:Button("Copy Job ID", "copy this server's id", "Copy", function()
    if setclipboard then setclipboard(game.JobId); UI.notify("Server", "Job ID copied") end
end)
local jobBox = server:Input("Join Job ID", "paste a server id", "job id")
server:Button("Join Job", "join the server id above", "Join", function()
    local id = jobBox.Text:gsub("%s", "")
    if #id < 10 then return UI.notify("Server", "Paste a job id first") end
    TeleportSvc:TeleportToPlaceInstance(game.PlaceId, id, LP)
end)
server:Button("Rejoin", "rejoin this server", "Rejoin", function()
    TeleportSvc:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
end)
server:Button("Server Hop", "join a different server", "Hop", serverHop)

server:Section("Stay Online")
server:Toggle("Anti AFK", "AntiAFK2", "same as Settings → Anti-AFK", function(on) UI.setToggle("AntiAFK", on) end)
server:Toggle("Auto Rejoin", "AutoRejoin", "rejoin automatically if you get kicked or disconnected", function(on)
    if not on then return stop("AutoRejoin") end
    bind("AutoRejoin", game:GetService("GuiService").ErrorMessageChanged, function(msg)
        if msg and msg ~= "" then
            task.wait(2)
            UI.queueReload()
            TeleportSvc:Teleport(game.PlaceId, LP)
        end
    end)
end)
local kickAt
server:Toggle("Kick Timer", "KickTimer", "leave the game after the set minutes", function(on)
    if not on then stop("KickTimer"); kickAt = nil; return end
    kickAt = os.clock() + (Cfg.KickMinutes or 60) * 60
    loop("KickTimer", function()
        while Cfg.KickTimer and os.clock() < kickAt do task.wait(1) end
        if Cfg.KickTimer then LP:Kick("Zentynal: kick timer finished") end
    end)
end)
if rawget(Cfg, "KickMinutes") == nil then Cfg.KickMinutes = 60 end
server:Slider("Kick After", "KickMinutes", 5, 600, 5, " min", "minutes until the timer kicks you")

server:Section("Logs & Alerts")
server:Toggle("Join / Leave Logger", "JoinLog", "notify when players join or leave", function(on)
    if not on then stop("JoinLogA"); return stop("JoinLogB") end
    bind("JoinLogA", Players.PlayerAdded, function(p)
        UI.notify("Joined", p.DisplayName .. " (@" .. p.Name .. ")")
        if Webhook then Webhook.post("Server Event", p.Name .. " joined", "EventPosts") end
    end)
    bind("JoinLogB", Players.PlayerRemoving, function(p) UI.notify("Left", p.DisplayName .. " (@" .. p.Name .. ")") end)
end)
local chatLog = {}
server:Toggle("Chat Logger", "ChatLog", "keep a log of chat you can copy", function(on)
    if not on then return stop("ChatLog") end
    local TCS = game:GetService("TextChatService")
    bind("ChatLog", TCS.MessageReceived, function(m)
        local who = m.TextSource and Players:GetPlayerByUserId(m.TextSource.UserId)
        chatLog[#chatLog + 1] = os.date("%H:%M:%S") .. " " .. (who and who.Name or "?") .. ": " .. m.Text
        if #chatLog > 500 then table.remove(chatLog, 1) end
    end)
end)
server:Button("Copy Chat Log", "copy the logged chat", "Copy", function()
    if setclipboard then setclipboard(table.concat(chatLog, "\n")); UI.notify("Chat", #chatLog .. " lines copied") end
end)
server:Toggle("Event Notifier", "EventNotify", "alert when a world-event boss spawns", function(on)
    if not on then return stop("EventNotify") end
    local seen = {}
    loop("EventNotify", function()
        while Cfg.EventNotify do
            mobAt = 0
            for _, b in ipairs(bossList()) do
                if not seen[b] then
                    seen[b] = true
                    UI.notify("World Event", b.Name .. " has spawned!")
                    if Webhook then Webhook.post("Server Event", "**" .. b.Name .. "** spawned", "EventPosts") end
                end
            end
            task.wait(3)
        end
    end)
end)
if rawget(Cfg, "AlertRange") == nil then Cfg.AlertRange = 60 end
server:Toggle("Nearby Alert", "NearbyAlert", "warn when a player comes close", function(on)
    if not on then return stop("NearbyAlert") end
    local warned = {}
    loop("NearbyAlert", function()
        while Cfg.NearbyAlert do
            local me = myHRP()
            for _, p in ipairs(Players:GetPlayers()) do
                local r = p ~= LP and p.Character and hrpOf(p.Character)
                if r and me then
                    local close = (r.Position - me.Position).Magnitude <= Cfg.AlertRange
                    if close and not warned[p] then UI.notify("Nearby", p.DisplayName .. " is close (" .. math.floor((r.Position - me.Position).Magnitude) .. " st)") end
                    warned[p] = close
                end
            end
            task.wait(0.5)
        end
    end)
end)
server:Slider("Alert Range", "AlertRange", 10, 300, 5, " st", "distance that triggers the alert")

server:Section("Player List")
local plInfo = server:Info("")
loop("PlayerList", function()
    while true do
        pcall(function()
            local rows = {}
            for _, p in ipairs(Players:GetPlayers()) do
                local c = p.Character
                local st = c and c:GetAttribute("StandAltName") or "?"
                local lvl = "?"
                pcall(function() lvl = p.Data.Stats.Level.Value end)
                rows[#rows + 1] = ("<b>%s</b> (@%s)  ·  Lv %s  ·  %s"):format(p.DisplayName, p.Name, tostring(lvl), tostring(st))
            end
            plInfo:Set(table.concat(rows, "\n"))
        end)
        task.wait(3)
    end
end)

end
-- ═══════════════════════════════ PERFORMANCE ═══════════════════════════════
do
local perf = UI.page("Performance", "FPS & Rendering", "up")
perf:Section("Frame Rate")
if rawget(Cfg, "FPSCap") == nil then Cfg.FPSCap = 240 end
perf:Toggle("FPS Cap", "FPSCapOn", "set your frame cap", function(on)
    if setfpscap then setfpscap(on and Cfg.FPSCap or 60) end
end)
perf:Slider("Cap", "FPSCap", 15, 1000, 5, " fps", "frame cap (needs FPS Cap on)", function(v)
    if Cfg.FPSCapOn and setfpscap then setfpscap(v) end
end)
perf:Toggle("Disable 3D Rendering", "No3D", "render nothing in 3D (AFK farming)", function(on)
    pcall(RunService.Set3dRenderingEnabled, RunService, not on)
end)
perf:Section("Graphics")
perf:Toggle("No Shadows", "NoShadows", "turn off global shadows", function(on) Lighting.GlobalShadows = not on end)
perf:Toggle("Kill Shadows", "KillShadows", "stop every part from casting shadows", function(on)
    for _, p in ipairs(Workspace:GetDescendants()) do if p:IsA("BasePart") then p.CastShadow = not on end end
end)
perf:Button("Nuke Effects", "delete particles, trails and beams for good", "Nuke", function()
    local n = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles") then d:Destroy(); n += 1 end
    end
    UI.notify("Performance", n .. " effects removed")
end)
perf:Button("Potato Mode", "lowest graphics: plastic materials, no textures", "Apply", function()
    pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
    Lighting.GlobalShadows = false
    for _, e in ipairs(Lighting:GetChildren()) do if e:IsA("PostEffect") then e.Enabled = false end end
    for _, p in ipairs(Workspace:GetDescendants()) do
        if p:IsA("BasePart") then p.Material = Enum.Material.SmoothPlastic; p.Reflectance = 0; p.CastShadow = false
        elseif p:IsA("Decal") or p:IsA("Texture") then p.Transparency = 1
        elseif p:IsA("ParticleEmitter") or p:IsA("Trail") then p.Enabled = false end
    end
    pcall(function() Workspace.Terrain.WaterWaveSize = 0; Workspace.Terrain.WaterReflectance = 0 end)
    UI.notify("Performance", "Potato mode on")
end)

end
-- ═══════════════════════════════ WEBHOOK ═══════════════════════════════
do
local wh = UI.page("Webhook", "Discord Posts", "bars")
for k, v in pairs({ WebhookURL = "", StoryPosts = true, SidePosts = true, RollPosts = true, ItemPosts = false, MobPosts = false, EventPosts = true, ReportMinutes = 30 }) do
    if rawget(Cfg, k) == nil then Cfg[k] = v end
end
local httpRequest = (syn and syn.request) or (http and http.request) or http_request or request
Webhook = {}
function Webhook.post(title, text, flag)
    if not Cfg.WebhookOn or Cfg.WebhookURL == "" or not httpRequest then return end
    if flag and not Cfg[flag] then return end
    task.spawn(pcall, httpRequest, {
        Url = Cfg.WebhookURL, Method = "POST", Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode({ embeds = { {
            title = "Zentynal · " .. title, description = text, color = 0xAC6CFF,
            footer = { text = "Zentynal · " .. os.date("%H:%M:%S") },
        } } }),
    })
end
wh:Section("Discord")
local urlBox = wh:Input("Webhook URL", "paste your Discord webhook", "https://discord.com/api/webhooks/...")
urlBox.Text = Cfg.WebhookURL ~= "" and "•••• saved ••••" or ""
urlBox.FocusLost:Connect(function()
    local t = urlBox.Text
    if t:find("^https://") then Cfg.WebhookURL = t; urlBox.Text = "•••• saved ••••"; UI.notify("Webhook", "URL saved") end
end)
wh:Toggle("Discord Webhook", "WebhookOn", "send updates to your Discord")
wh:Button("Test Webhook", "send a test message", "Test", function()
    if Cfg.WebhookURL == "" then return UI.notify("Webhook", "Paste a webhook URL first") end
    local was = Cfg.WebhookOn
    Cfg.WebhookOn = true
    Webhook.post("Test", "Webhook connected for **" .. LP.Name .. "**")
    Cfg.WebhookOn = was
    UI.notify("Webhook", "Test sent")
end)
wh:Section("What To Post")
wh:Toggle("Story Quest Posts", "StoryPosts", "when a story quest completes")
wh:Toggle("Side Quest Posts", "SidePosts", "when a side quest completes")
wh:Toggle("Stand Roll Posts", "RollPosts", "every auto-roll result")
wh:Toggle("Item Posts", "ItemPosts", "every item collected")
wh:Toggle("Mob Kill Posts", "MobPosts", "every mob killed by the farm")
wh:Toggle("Server Event Posts", "EventPosts", "boss spawns and joins")
wh:Toggle("Session Reports", "ReportOn", "post a session summary on a timer", function(on)
    if not on then return stop("Report") end
    loop("Report", function()
        while Cfg.ReportOn do
            task.wait(math.max(Cfg.ReportMinutes, 1) * 60)
            if Cfg.ReportOn then
                local d, t = storyProgress()
                Webhook.post("Session Report", ("Level **%s** · Coins **%s** · Stand **%s**\nKills %d · Collected %d · Rolls %d · Story %d/%d"):format(
                    tostring(dataVal("Level", "?")), tostring(dataVal("Coins", "?")), standName(), Stats.Kills, Stats.Collected, Stats.Rolls or 0, d, t))
            end
        end
    end)
end)
wh:Slider("Report Every", "ReportMinutes", 5, 240, 5, " min", "minutes between reports")
-- quest completion watcher feeds the story / side quest posts
do
    local lastDone = tostring(dataVal("CompletedQuests", ""))
    loop("QuestWatch", function()
        while true do
            task.wait(3)
            local now = tostring(dataVal("CompletedQuests", ""))
            if now ~= lastDone then
                local before = {}
                for q in lastDone:gmatch("[^,]+") do before[q] = true end
                for q in now:gmatch("[^,]+") do
                    if not before[q] then
                        local story = STORY[q]
                        UI.notify(story and "Story Quest" or "Quest", "Completed " .. q:gsub("_", " "))
                        Webhook.post(story and "Story Quest" or "Side Quest", "Completed **" .. q .. "**", story and "StoryPosts" or "SidePosts")
                    end
                end
                lastDone = now
            end
        end
    end)
end

end
-- ═══════════════════════════════ MORE CONTENT ═══════════════════════════════
local function pageNamed(n)
    for _, p in ipairs(UI.pages) do if p.name == n then return p end end
end

-- ── Auto Farm → Garden Farm: keeps your pot planted, harvests it, sells the crop ──
do
    local farmPg = pageNamed("Auto Farm")
    if farmPg then
        farmPg:Section("Garden Farm")
        local gTiles = farmPg:Tiles({ "Pot", "Time Left", "Harvests", "Seeds" })
        local harvests = 0
        local function seedList()
            local t = {}
            for name in pairs(inventory()) do if name:find("Seed") then t[#t + 1] = name end end
            table.sort(t)
            if #t == 0 then t = { "Onion Seed" } end
            return t
        end
        if rawget(Cfg, "GardenSeed") == nil then Cfg.GardenSeed = "Onion Seed" end
        farmPg:Toggle("Garden Farm", "GardenFarm", "buy a pot if needed, fill it, plant, wait, harvest, repeat", function(on)
            if not on then return stop("GardenFarm") end
            loop("GardenFarm", function()
                while Cfg.GardenFarm do
                    local ok, err = pcall(function()
                        local pot = Garden.myPot()
                        if not pot then
                            local ids = {}
                            if Garden.has("Garden Pot") == 0 then ids[#ids + 1] = "supply:pot" end
                            if Garden.has("Dirt Bag") == 0 then ids[#ids + 1] = "supply:dirt" end
                            if #ids > 0 then Garden.buy(ids) end
                            Garden.place()
                        elseif not pot.HasDirt then
                            if Garden.has("Dirt Bag") == 0 then Garden.buy({ "supply:dirt" }) end
                            Garden.fill()
                        elseif not pot.Seed or pot.Seed == "" then
                            if Garden.has(Cfg.GardenSeed) == 0 then
                                UI.notify("Garden Farm", "Out of " .. tostring(Cfg.GardenSeed))
                                UI.setToggle("GardenFarm", false)
                                return
                            end
                            Garden.plant(Cfg.GardenSeed)
                        elseif (Garden.timeLeft() or 0) > 0 then
                            task.wait(math.min(Garden.timeLeft(), 5))
                        elseif Garden.harvest() then
                            if Cfg.GardenAutoSell then task.wait(1) Garden.sellAll() end
                            harvests += 1
                            Stats.Collected += 1
                            if Webhook then Webhook.post("Garden", "Harvested **" .. tostring(pot.Seed):gsub(" Seed", "") .. "**", "ItemPosts") end
                        end
                    end)
                    if not ok then task.wait(2) end
                    task.wait(1)
                end
            end)
        end, true)
        farmPg:Dropdown("Seed", "GardenSeed", seedList, false, "which seed to keep planting")
        farmPg:Button("Buy Starter Supplies", "Garden Pot + Dirt Bag from Big Chop", "Buy", function()
            local ok = Garden.buy({ "supply:pot", "supply:dirt" })
            UI.notify("Garden", ok and "Bought a pot and a dirt bag" or "Couldn't buy (coins or shop)")
        end)
        farmPg:Button("Buy Dirt Bag", "one more bag of dirt", "Buy", function() Garden.buy({ "supply:dirt" }) end)
        farmPg:Button("Sell All Crops", "sell every crop at Big Chop's crate", "Sell", function()
            local ok, why = Garden.sellAll()
            UI.notify("Garden", ok and "Sold your crops" or tostring(why or "nothing sold"))
        end)
        farmPg:Toggle("Auto Sell Harvest", "GardenAutoSell", "sell crops right after each Garden Farm harvest")
        loop("GardenTiles", function()
            while true do
                pcall(function()
                    local pot = Garden.myPot()
                    gTiles.Pot.Text = not pot and "None placed" or (not pot.HasDirt and "Needs dirt") or ((pot.Seed == nil or pot.Seed == "") and "Empty") or tostring(pot.Seed):gsub(" Seed", "")
                    local left = Garden.timeLeft()
                    gTiles["Time Left"].Text = (pot and pot.Seed and pot.Seed ~= "" and left) and (left > 0 and ("%d:%02d"):format(left // 60, math.floor(left % 60)) or "Ready") or "-"
                    gTiles.Harvests.Text = tostring(harvests)
                    local n = 0
                    for name, c in pairs(inventory()) do if name:find("Seed") then n += c end end
                    gTiles.Seeds.Text = tostring(n)
                end)
                task.wait(1)
            end
        end)
    end
end

-- ── Teleport → one-click places ──
do
    local tpPg = pageNamed("Teleport")
    if tpPg then
        tpPg:Section("Quick Places")
        local PLACES = {
            { "Iko Iko", "Meryl's place" }, { "Big Chop's Garden", "shop, garden and crate" }, { "Hospital", "Jodio's hospital stop" },
            { "Hawaii State Land Registry Office", "the land registry" }, { "Diamotch", "the watch store" }, { "Museum of O'ahu", "museum errands" },
            { "McKinley High School", "the school" }, { "Lenny's", "Lenny's garage" }, { "Construction Zone", "the building site" },
        }
        local areas = gameFolder("Areas")
        for _, pl in ipairs(PLACES) do
            if areas and areas:FindFirstChild(pl[1]) then
                tpPg:Button(pl[1], pl[2], "Go", function()
                    local a = areas:FindFirstChild(pl[1])
                    if a then tpTo(CFrame.new(a.Position + Vector3.new(0, 4, 0))) end
                end)
            end
        end
        tpPg:Section("Saved Spots")
        local slots = {}
        for i = 1, 3 do
            tpPg:Button("Save Spot " .. i, "remember where you're standing", "Save", function()
                local r = myHRP()
                if r then slots[i] = r.CFrame; UI.notify("Spots", "Spot " .. i .. " saved") end
            end)
            tpPg:Button("Go To Spot " .. i, "travel back to spot " .. i, "Go", function()
                if slots[i] then tpTo(slots[i]) else UI.notify("Spots", "Spot " .. i .. " is empty") end
            end)
        end
    end
end

-- ── Boss Farm → live boss board ──
do
    local bPg = pageNamed("Boss Farm")
    if bPg then
        bPg:Section("Boss Board")
        local bt = bPg:Tiles({ "Bosses Alive", "Nearest Boss", "Boss HP", "Distance" })
        loop("BossBoard", function()
            while true do
                pcall(function()
                    local live = bossList()
                    bt["Bosses Alive"].Text = tostring(#live)
                    local me = myHRP()
                    local best, bd
                    for _, b in ipairs(live) do
                        local r = hrpOf(b)
                        if r and me then
                            local d = (r.Position - me.Position).Magnitude
                            if not bd or d < bd then best, bd = b, d end
                        end
                    end
                    bt["Nearest Boss"].Text = best and mobKind(best) or "-"
                    bt["Boss HP"].Text = best and (math.floor(healthPct(best)) .. "%") or "-"
                    bt.Distance.Text = bd and (math.floor(bd) .. " st") or "-"
                end)
                task.wait(1)
            end
        end)
        bPg:Toggle("Boss Spawn Alerts", "BossAlerts", "pop a notice the moment a boss spawns", function(on)
            UI.setToggle("EventNotify", on)
        end)
    end
end

-- ── Items → inventory overview ──
do
    local iPg = pageNamed("Items")
    if iPg then
        iPg:Section("Inventory")
        local it = iPg:Tiles({ "Arrows", "Lucky Arrows", "Seeds", "Crops", "Total Items", "Collected" })
        local invInfo = iPg:Info("")
        loop("InvTiles", function()
            while true do
                pcall(function()
                    local inv = inventory()
                    local arrows, lucky, seeds, crops, total = 0, 0, 0, 0, 0
                    local lines = {}
                    for name, c in pairs(inv) do
                        total += c
                        if name == "Lucky Arrow" then lucky += c elseif name:find("Arrow") then arrows += c end
                        if name:find("Seed") then seeds += c end
                        if name == "Onion" or name == "Tomato" or name == "Potato" or name:find("Roka") then crops += c end
                        lines[#lines + 1] = name .. " ×" .. c
                    end
                    table.sort(lines)
                    it.Arrows.Text, it["Lucky Arrows"].Text = tostring(arrows), tostring(lucky)
                    it.Seeds.Text, it.Crops.Text = tostring(seeds), tostring(crops)
                    it["Total Items"].Text, it.Collected.Text = tostring(total), tostring(Stats.Collected)
                    invInfo:Set(#lines > 0 and table.concat(lines, "   ·   ") or "Inventory is empty")
                end)
                task.wait(2)
            end
        end)
    end
end

-- ── Performance → live meters ──
do
    local pPg = pageNamed("Performance")
    if pPg then
        pPg:Section("Live")
        local pt = pPg:Tiles({ "FPS", "Ping", "Memory", "Players" })
        local frames, last = 0, os.clock()
        bind("PerfMeter", RunService.RenderStepped, function()
            frames += 1
            if os.clock() - last >= 1 then
                pcall(function()
                    pt.FPS.Text = tostring(math.floor(frames / (os.clock() - last)))
                    local ping = 0
                    pcall(function() ping = math.floor(StatsSvc.Network.ServerStatsItem["Data Ping"]:GetValue()) end)
                    pt.Ping.Text = ping .. " ms"
                    pt.Memory.Text = math.floor(StatsSvc:GetTotalMemoryUsageMb()) .. " MB"
                    pt.Players.Text = #Players:GetPlayers() .. " / " .. Players.MaxPlayers
                end)
                frames, last = 0, os.clock()
            end
        end)
    end
end

-- ── Stand → your stand at a glance ──
do
    local sPg = pageNamed("Stand")
    if sPg then
        sPg:Section("Your Stand")
        local st = sPg:Tiles({ "Stand", "Rarity", "Odds", "Arrows" })
        local skillInfo = sPg:Info("")
        loop("StandTiles", function()
            while true do
                pcall(function()
                    local name = tostring(dataVal("Stand", "None"))
                    st.Stand.Text = name ~= "" and name or "None"
                    local okA, A = pcall(require, Mods:FindFirstChild("Arrows"))
                    local rarity, odds = "-", "-"
                    if okA and type(A) == "table" then
                        local pool = A.getPool()
                        local total = 0
                        for _, tier in ipairs(pool) do total += tier.weight or 0 end
                        for _, tier in ipairs(pool) do
                            for _, item in ipairs(tier.items or {}) do
                                if (item.name or item.Name) == name then
                                    rarity = tier.rarity
                                    odds = ("%.2f%%"):format((tier.weight or 0) / math.max(total, 1) / math.max(#tier.items, 1) * 100)
                                end
                            end
                        end
                    end
                    st.Rarity.Text, st.Odds.Text = rarity, odds
                    local arrows = 0
                    for n, c in pairs(inventory()) do if n:find("Arrow") then arrows += c end end
                    st.Arrows.Text = tostring(arrows)
                    local moves = {}
                    for i = 1, 4 do local s = slotSkill(i) if s then moves[#moves + 1] = ("<b>%d</b> %s%s"):format(i, s, slotReady(i) and "" or " <font color='#8c8c99'>(cooling)</font>") end end
                    skillInfo:Set(#moves > 0 and table.concat(moves, "    ") or "No stand moves")
                end)
                task.wait(1.5)
            end
        end)
    end
end

-- ── Story Farm → Bounty Farm ──
do
    local sPg = pageNamed("Story Farm")
    if sPg then
        sPg:Section("Bounty Farm")
        local bInfo = sPg:Info("")
        sPg:Toggle("Bounty Farm", "BountyFarm", "take Petyr's bounties (talk, deliver, fight) and claim the rewards, on repeat", function(on)
            if not on then stop("BountyFarm"); stop("BountyPos"); return end
            loop("BountyFarm", function()
                while Cfg.BountyFarm do
                    local ok, res = pcall(Bounty.runOne, function() return Cfg.BountyFarm end)
                    if ok and res == "no doable bounty on the board" then task.wait(15) end
                    task.wait(1)
                end
            end)
        end, true)
        loop("BountyInfo", function()
            while true do
                pcall(function()
                    local id, e = Bounty.progress()
                    bInfo:Set(id and ("Active: <b>%s</b>  ·  step %s  ·  done this session: <b>%d</b>"):format(id, tostring(e.StepIndex), Bounty.done)
                        or ("No active bounty  ·  done this session: <b>%d</b>"):format(Bounty.done))
                end)
                task.wait(1)
            end
        end)

        sPg:Section("XP Farm")
        local xInfo = sPg:Info("")
        local xpStart
        sPg:Toggle("Cop Car XP Farm", "CopCarFarm", "Lenny's catalytic converter job: steal a cop car, park it on the scrap lift, +1000 XP, repeatable every hour (level 10+)", function(on)
            if not on then return stop("CopCarFarm") end
            xpStart = xpStart or tonumber(dataVal("Experience", 0))
            loop("CopCarFarm", function()
                local CC = Bounty.copCar
                while Cfg.CopCarFarm and CC do
                    if CC.ready() then
                        local ok, r = pcall(CC.run, function() return Cfg.CopCarFarm end)
                        CC.last = ok and r or ("error: " .. tostring(r))
                        if CC.last:find("scrapped") and Webhook then pcall(Webhook.post, "XP", "Scrapped a cop car **+1000 XP**", "ItemPosts") end
                    end
                    task.wait(2)
                end
            end)
        end, true)
        loop("CopCarInfo", function()
            while true do
                pcall(function()
                    local CC = Bounty.copCar
                    local lvl = tonumber(dataVal("Level", 0)) or 0
                    local state = lvl < 10 and "needs level 10" or (CC.ready() and "ready" or ("next in " .. CC.waitText()))
                    xInfo:Set(("Cop cars scrapped: <b>%d</b>  ·  %s  ·  last: %s"):format(CC.done, state, tostring(CC.last or "-")))
                end)
                task.wait(1)
            end
        end)
    end
end

-- ── Server → Rewards: gift inbox and codes (Remotes.Gifts "Claim" / "Redeem") ──
do
    local sPg = pageNamed("Server")
    local GR = remote("Gifts")
    if sPg and GR then
        sPg:Section("Rewards")
        local function unclaimed()
            local ok, list = pcall(function()
                local G = require(Mods:FindFirstChild("Gifts"))
                return G.Unclaimed(HttpService:JSONDecode(dataVal("GiftInbox", "{}")))
            end)
            return ok and type(list) == "table" and list or {}
        end
        local gInfo = sPg:Info("")
        sPg:Button("Claim All Gifts", "collect everything in your phone's gift inbox", "Claim", function()
            local n = 0
            for _, e in ipairs(unclaimed()) do
                GR:FireServer("Claim", e.Id or e)
                n += 1
                task.wait(0.8)
            end
            UI.notify("Rewards", n > 0 and ("Claimed " .. n .. " gift(s)") or "Nothing to claim")
        end)
        sPg:Toggle("Auto Claim Gifts", "AutoGifts", "claim new gifts the moment they arrive", function(on)
            if not on then return stop("AutoGifts") end
            loop("AutoGifts", function()
                while Cfg.AutoGifts do
                    for _, e in ipairs(unclaimed()) do GR:FireServer("Claim", e.Id or e) task.wait(0.8) end
                    task.wait(20)
                end
            end)
        end)
        local codeBox = sPg:Input("Redeem Code", "type a game code, then press Redeem", "code")
        sPg:Button("Redeem", "redeem the code above", "Redeem", function()
            local code = codeBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
            if code == "" then return UI.notify("Rewards", "Type a code first") end
            GR:FireServer("Redeem", code)
            UI.notify("Rewards", "Sent " .. code)
        end)
        loop("GiftInfo", function()
            while true do
                pcall(function() gInfo:Set(("Unclaimed gifts: <b>%d</b>"):format(#unclaimed())) end)
                task.wait(5)
            end
        end)
    end
end

do
local misc = UI.page("Settings", "Menu, Keys & Config", "bars")

misc:Section("Utility")
misc:Toggle("Anti-AFK", "AntiAFK", "stops the idle kick and the game's AFK server move", function(on)
    if not on then stop("AntiAFKPing"); return stop("AntiAFK") end
    bind("AntiAFK", LP.Idled, function()
        local vu = game:GetService("VirtualUser")
        vu:CaptureController()
        vu:ClickButton2(Vector2.new())
    end)
    -- Zentynal moves idle players to another server unless Remotes.AfkRejoin hears "Activity"
    loop("AntiAFKPing", function()
        local r = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
        r = r and r:FindFirstChild("AfkRejoin")
        while Cfg.AntiAFK and r do
            pcall(function() r:FireServer("Activity") end)
            task.wait(30)
        end
    end)
end, true)
if rawget(Cfg, "AntiAFK") == nil then task.defer(function() UI.setToggle("AntiAFK", true) end) end
-- tabbed out: the game's PlayerController turns gameplay input off on WindowFocusReleased,
-- so farms stop swinging. Keep its handlers disabled and tell it the window is focused.
misc:Toggle("Work While Tabbed Out", "TabbedOut", "keep attacking, skills and prompts working when Roblox isn't the focused window", function(on)
    local UIS = game:GetService("UserInputService")
    if not on then
        stop("TabbedOut")
        if getconnections then
            for _, c in ipairs(getconnections(UIS.WindowFocusReleased)) do pcall(function() c:Enable() end) end
        end
        return
    end
    if not getconnections then return UI.notify("Tabbed Out", "Your executor can't do this (no getconnections)") end
    loop("TabbedOut", function()
        while Cfg.TabbedOut do
            -- a respawn builds a fresh controller with fresh connections, so keep sweeping
            local fresh = false
            for _, c in ipairs(getconnections(UIS.WindowFocusReleased)) do
                if c.Enabled ~= false then pcall(function() c:Disable() end) fresh = true end
            end
            if fresh then
                for _, c in ipairs(getconnections(UIS.WindowFocused)) do pcall(function() c:Fire() end) end
            end
            task.wait(3)
        end
    end)
end, true)
if rawget(Cfg, "TabbedOut") == nil then task.defer(function() UI.setToggle("TabbedOut", true) end) end
misc:Toggle("FPS Boost", "FPSBoost", "turns off shadows and particles", function(on)
    Lighting.GlobalShadows = not on
    for _, v in ipairs(Workspace:GetDescendants()) do
        if v:IsA("ParticleEmitter") or v:IsA("Trail") or v:IsA("Smoke") or v:IsA("Fire") then v.Enabled = not on end
    end
end)

misc:Section("Appearance")
misc:Dropdown("Accent", "UiAccent", { "Menacing", "Golden", "White", "Sakura", "Cyan", "Purple", "Blue", "Red" }, false, "hub accent color", function(v)
    UI.setAccent(v)
end)

misc:Section("Menu")
misc:Dropdown("Window Size", "WindowSize", { "Small", "Medium", "Large" }, false, "how big the hub window is", function(v)
    UI.fitWindow(v)
end)
local menuShown = true
misc:Dropdown("Menu Toggle Key", "MenuKey", { "RightShift", "RightControl", "LeftAlt", "Insert", "Home", "End" }, false, "extra key that hides / shows the hub (RightShift always works)")
bind("MenuKey", UIS.InputBegan, function(input, gp)
    if gp or not Cfg.MenuKey or Cfg.MenuKey == "RightShift" then return end
    if input.KeyCode.Name == Cfg.MenuKey then
        menuShown = not menuShown
        UI.setVisible(menuShown)
    end
end)
local mainFrame
for _, f in ipairs(UI.screen:GetChildren()) do
    if f:IsA("Frame") and f.Size.X.Offset >= 500 then mainFrame = f end
end
if rawget(Cfg, "UIScale") == nil then Cfg.UIScale = 1 end
local scaler = UI.scaler
scaler.Scale = Cfg.UIScale
misc:Slider("UI Scale", "UIScale", 0.6, 1.4, 0.05, "x", "size of the hub window", function(v) scaler.Scale = v end)
misc:Toggle("Auto-Hide Menu", "AutoHide", "hide the hub as soon as a farm starts", function(on)
    if not on then return stop("AutoHide") end
    loop("AutoHide", function()
        local was = false
        while Cfg.AutoHide do
            local farming = Cfg.MobFarm or Cfg.BossFarm or Cfg.ItemFarm or Cfg.AutoCombat
            if farming and not was then UI.setVisible(false) end
            was = farming
            task.wait(1)
        end
    end)
end)
local watermark = UI.new("TextLabel", {
    AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8), Size = UDim2.fromOffset(330, 24),
    BackgroundColor3 = UI.theme.bg, BackgroundTransparency = 0.15, TextColor3 = UI.theme.text, Font = UI.fonts.mid, TextSize = 12,
    Text = "", Visible = false, Parent = UI.screen,
}, { UI.corner(6), UI.stroke(UI.theme.line, 0.2) })
misc:Toggle("Watermark", "Watermark", "small hub tag with FPS and ping", function(on)
    watermark.Visible = on
    if not on then return stop("Watermark") end
    local frames, last = 0, os.clock()
    bind("Watermark", RunService.RenderStepped, function()
        frames += 1
        if os.clock() - last >= 0.5 then
            local fps = math.floor(frames / (os.clock() - last))
            frames, last = 0, os.clock()
            local ping = 0
            pcall(function() ping = math.floor(StatsSvc.Network.ServerStatsItem["Data Ping"]:GetValue()) end)
            watermark.Text = ("SOLO HUB  ·  Zentynal  ·  %d FPS  ·  %d ms"):format(fps, ping)
        end
    end)
end)
local dim = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, ZIndex = 0, Parent = UI.screen })
misc:Toggle("Dim Background", "DimBG", "darken the game behind the hub", function(on)
    UI.tween(dim, 0.25, { BackgroundTransparency = on and 0.55 or 1 })
end)
misc:Button("Reset Layout", "move the hub back to the centre", "Reset", function()
    if mainFrame then mainFrame.Position = UDim2.new(0.5, -mainFrame.AbsoluteSize.X / 2, 0.5, -mainFrame.AbsoluteSize.Y / 2) end
    scaler.Scale, Cfg.UIScale = 1, 1
    UI.refresh()
end)

misc:Section("Config")
local DIR = "Solo/StandOut"
local NO_SAVE = { AutoCollect = true, StickTarget = true, AutoRoll = true, MobFarm = true, BossFarm = true, ItemFarm = true, KickTimer = true }
local function ensureDir()
    if makefolder then
        if not (isfolder and isfolder("Solo")) then pcall(makefolder, "Solo") end
        if not (isfolder and isfolder(DIR)) then pcall(makefolder, DIR) end
    end
end
local function saveable()
    local out = {}
    for k, v in pairs(Cfg) do
        local tv = type(v)
        if (tv == "boolean" or tv == "number" or tv == "string") and not NO_SAVE[k] then out[k] = v
        elseif tv == "table" and k ~= "Keybinds" then out[k] = v end
    end
    out.Keybinds = Cfg.Keybinds
    return out
end
local function configList()
    local t = {}
    if listfiles and isfolder and isfolder(DIR) then
        for _, f in ipairs(listfiles(DIR)) do
            local n = f:match("([^/\\]+)%.json$")
            if n and n ~= "_autoload" then t[#t + 1] = n end
        end
    end
    table.sort(t)
    if #t == 0 then t = { "default" } end
    return t
end
if rawget(Cfg, "ConfigName") == nil then Cfg.ConfigName = "default" end
local function pathFor(name) return DIR .. "/" .. name .. ".json" end
local function saveConfig(name, quiet)
    if not writefile then return UI.notify("Config", "Your executor can't write files") end
    ensureDir()
    name = name or Cfg.ConfigName
    writefile(pathFor(name), HttpService:JSONEncode(saveable()))
    if not quiet then UI.notify("Config", "Saved \"" .. name .. "\"") end
end
local function loadConfig(name, quiet)
    name = name or Cfg.ConfigName
    if not (isfile and isfile(pathFor(name))) then return quiet or UI.notify("Config", "No config named \"" .. name .. "\"") end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(pathFor(name))) end)
    if not ok then return UI.notify("Config", "That config is damaged") end
    for k, v in pairs(data) do
        if UI.toggles[k] and type(v) == "boolean" then
            if Cfg[k] ~= v then UI.toggles[k]:Set(v) end
        else
            Cfg[k] = v
        end
    end
    UI.setAccent(Cfg.UiAccent or "White")
    scaler.Scale = Cfg.UIScale or 1
    UI.refresh()
    if not quiet then UI.notify("Config", "Loaded \"" .. name .. "\"") end
end
local cfgDrop = misc:Dropdown("Config", "ConfigName", configList, false, "pick a saved config")
local nameIn = misc:Input("Create Config", "type a name, then press Create", "my config")
misc:Button("Create Config", "save the current settings under the new name", "Create", function()
    local n = nameIn.Text:gsub("[^%w%-_ ]", "")
    if n == "" then return UI.notify("Config", "Type a name first") end
    Cfg.ConfigName = n
    saveConfig(n)
    cfgDrop.Refresh()
end)
misc:Button("Save Config", "overwrite the picked config", "Save", function() saveConfig() end)
misc:Button("Load Config", "load the picked config", "Load", function() loadConfig() end)
misc:Button("Delete Config", "delete the picked config", "Delete", function()
    if delfile and isfile and isfile(pathFor(Cfg.ConfigName)) then
        delfile(pathFor(Cfg.ConfigName))
        UI.notify("Config", "Deleted \"" .. Cfg.ConfigName .. "\"")
        Cfg.ConfigName = "default"
        cfgDrop.Refresh()
    end
end)
local AUTOLOAD = DIR .. "/_autoload.json"
local function readAutoload()
    local ok, d = pcall(function() return HttpService:JSONDecode(readfile(AUTOLOAD)) end)
    return ok and type(d) == "table" and d or {}
end
local function writeAutoload(d)
    if not writefile then return end
    ensureDir()
    writefile(AUTOLOAD, HttpService:JSONEncode(d))
end
misc:Button("Autoload (All Accounts)", "load the picked config on every account", "Set", function()
    local d = readAutoload()
    d.all = Cfg.ConfigName
    writeAutoload(d)
    UI.notify("Config", "\"" .. Cfg.ConfigName .. "\" autoloads for everyone")
end)
misc:Button("Autoload (This Account)", "load the picked config only on " .. LP.Name, "Set", function()
    local d = readAutoload()
    d[tostring(LP.UserId)] = Cfg.ConfigName
    writeAutoload(d)
    UI.notify("Config", "\"" .. Cfg.ConfigName .. "\" autoloads for " .. LP.Name)
end)
misc:Button("Clear Autoload", "stop loading a config on start", "Clear", function()
    local d = readAutoload()
    d.all, d[tostring(LP.UserId)] = nil, nil
    writeAutoload(d)
    UI.notify("Config", "Autoload cleared")
end)
misc:Toggle("Autosave", "Autosave", "save the picked config every 30 seconds", function(on)
    if not on then return stop("Autosave") end
    loop("Autosave", function()
        while Cfg.Autosave do
            task.wait(30)
            if Cfg.Autosave then pcall(saveConfig, nil, true) end
        end
    end)
end)
-- autoload on start: this account's pick beats the all-accounts pick
task.defer(function()
    if not (isfile and isfile(AUTOLOAD)) then return end
    local d = readAutoload()
    local pick = d[tostring(LP.UserId)] or d.all
    if pick then
        Cfg.ConfigName = pick
        loadConfig(pick, true)
        UI.notify("Config", "Autoloaded \"" .. pick .. "\"")
    end
end)

UI.configApi = { save = saveConfig, load = loadConfig, list = configList }
misc:Section("Hub")
misc:Button("Unload", "turn everything off and close Zentynal", "Unload", function()
    getgenv().ZentynalSO.unload()
end)
end

-- respawn: re-hook character-bound features
local respawnConn = LP.CharacterAdded:Connect(function()
    blocking = false
    task.wait(1)
    if Cfg.Fly then startFly() end
end)

UI.setStatus(standName() .. "  ·  Lv " .. tostring(dataVal("Level", "?")))
UI.setStatusDot(UI.theme.good)

-- ── FREE edition: same hub, premium pages and farms taken out ──
if UI.FREE then
    -- Free keeps: Story Farm, Combat, Auto Farm, Mob Farm (all), Boss Farm, Items, Stand stats/summon, Teleport, Visuals, Player, World, Server, Performance
    for _, pg in ipairs({ "XP Farm", "Bounty Hunt", "Raids", "World Events", "Webhook" }) do
        pcall(UI.lockPage, pg, pg .. " is a Premium feature")
    end
    for _, c in ipairs({ { "Combat", "insta kill" }, { "Combat", "network" }, { "Auto Farm", "garden" }, { "Stand", "auto roll" }, { "Stand", "stand odds" }, { "Story Farm", "bounty farm" }, { "Story Farm", "xp farm" } }) do
        pcall(UI.lockCard, c[1], c[2], "Upgrade to Zentynal Premium to unlock this")
    end
    for _, r in ipairs({ "work tabbed out" }) do pcall(UI.removeRow, "Home", r) end
    for _, k in ipairs({ "BountyHunt", "BountyFarm", "AutoRaid", "AutoLockpick", "AutoWorldBoss", "WorldBossHop", "WorldDrops",
        "CopCarFarm", "GardenFarm", "InstaKill", "AutoRoll", "TabbedOut", "Q_TabbedOut", "XPFarm", "AutoMoneyTruck", "AutoTrader" }) do
        if UI.toggles[k] and Cfg[k] then pcall(function() UI.toggles[k]:Set(false) end) end
        UI.toggles[k] = nil
    end
    UI.notify("Zentynal Free", "tabs marked PRO are Premium - open them to see what you get")
end

-- ── Beyond Nen style sub-tabs: long pages split into tabs along their sections ──
do
    local TABS = {
        Combat = { { "Fight", { "targeting", "auto combat", "positioning" } }, { "Skills", { "stand skills" } }, { "Defense", { "defense", "protection", "insta kill", "network" } } },
        ["Mob Farm"] = { { "Farm", { "mob farm" } }, { "Stand Combat", { "stand combat", "farm position" } }, { "Recovery", { "recovery", "farm limits" } } },
        ["Story Farm"] = { { "Story", { "story farm" } }, { "Bounties", { "bounty" } }, { "XP", { "xp farm" } }, { "Side Quests", { "side quests" } }, { "Assist", { "quest assist" } } },
        ["Bounty Hunt"] = { { "Hunt", { "bounty hunt" } }, { "Filters", { "target filters" } }, { "Safety", { "hunt safety" } }, { "Server Reset", { "server reset" } }, { "History", { "history" } } },
        Visuals = { { "Players", { "player esp" } }, { "Mobs & Objects", { "mob esp", "object esp" } }, { "World", { "world" } } },
        ["World Events"] = { { "Live & Bosses", { "live now", "world bosses" } }, { "Truck & Trader", { "money transport", "wandering trader" } }, { "Drops & Hop", { "meteors", "server hop" } }, { "Schedule", { "event schedule" } } },
        Player = { { "Movement", { "speed", "fly", "jump" } }, { "Cooldowns", { "cooldowns" } }, { "Character", { "character", "world tools" } }, { "Identity", { "identity" } } },
        Stand = { { "Overview", { "your stand" } }, { "Auto Roll", { "auto roll", "stand odds" } }, { "Stats & Summon", { "auto stats", "summon" } } },
        Teleport = { { "Travel", { "travel", "areas", "npcs", "players" } }, { "Quick Places", { "quick places" } }, { "Spots", { "waypoint", "saved spots" } } },
        Items = { { "Item Farm", { "item farm", "arrow" } }, { "Inventory", { "inventory" } } },
        ["Boss Farm"] = { { "Farm", { "boss farm" } }, { "Board", { "boss board" } } },
        Server = { { "Server", { "this server", "stay online" } }, { "Rewards", { "rewards" } }, { "Alerts", { "logs", "player list" } } },
        Settings = { { "General", { "utility", "appearance", "menu", "hub" } }, { "Config", { "config" } } },
        ["Auto Farm"] = { { "Collect", { "auto collect" } }, { "Garden", { "garden" } }, { "Prompts", { "prompts" } } },
    }
    for _, p in ipairs(UI.pages) do
        local defs = TABS[p.name]
        if defs and p.SetTabs then pcall(p.SetTabs, p, defs) end
    end
end

getgenv().ZentynalSO = {
    UI = UI, Stats = Stats, Cfg = Cfg,
    debug = { pickTarget = pickTarget, standOut = standOut, slotReady = slotReady, npcs = npcs, promptByAction = promptByAction, saveConfig = saveConfig, loadConfig = loadConfig },
    unload = function()
        tweening = false
        for flag in pairs(UI.toggles) do
            if Cfg[flag] and UI.toggles[flag] then pcall(UI.toggles[flag].Set, UI.toggles[flag], false) end
        end
        for k in pairs(Threads) do stop(k) end
        for k in pairs(Conns) do stop(k) end
        if UI.hoverWatch then UI.hoverWatch:Disconnect() UI.hoverWatch = nil end
        pcall(UI.hoverClear)
        setBlock(false)
        stopFly()
        clearESP()
        pcall(function() espRoot:Destroy() end)
        respawnConn:Disconnect()
        pcall(function() promptAddConn:Disconnect() promptRemConn:Disconnect() end)
        UI.destroy()
    end,
}

UI.setVisible(true)
UI.select(home)
getgenv().ZentynalSOLoading = nil
UI.notify(UI.FREE and "Zentynal Free" or "Zentynal Premium", "Zentynal loaded. Welcome, " .. LP.DisplayName)
end, debug.traceback)

-- without this a failed load is invisible: the player just sees no GUI and nobody knows why
if not __hubOk then
    local message = tostring(__hubErr)
    warn("[Zentynal] Zentynal failed to load:\n" .. message)
    local executor = "unknown executor"
    pcall(function() executor = identifyexecutor() end)
    local report = ("Zentynal Zentynal failed on %s\n%s"):format(tostring(executor), message)
    pcall(function() setclipboard(report) end)
    pcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "ZentynalLoadError"
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 999
        local box = Instance.new("TextLabel")
        box.Size = UDim2.fromOffset(520, 150)
        box.AnchorPoint = Vector2.new(0.5, 0)
        box.Position = UDim2.new(0.5, 0, 0, 60)
        box.BackgroundColor3 = Color3.fromRGB(30, 12, 16)
        box.TextColor3 = Color3.fromRGB(255, 190, 200)
        box.Font = Enum.Font.Code
        box.TextSize = 13
        box.TextWrapped = true
        box.TextXAlignment = Enum.TextXAlignment.Left
        box.TextYAlignment = Enum.TextYAlignment.Top
        box.Text = "Zentynal didn't load. This was copied to your clipboard, send it to the dev:\n\n" .. report:sub(1, 420)
        box.Parent = gui
        gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
        task.delay(45, function() gui:Destroy() end)
    end)
end

