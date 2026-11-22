-- Menü pencereleri: Profile (seviye, XP, Coin, istatistik), Rank (rütbe, sezon sayacı, rütbe merdiveni, sıralama panoları),
-- Settings (müzik, efekt sesi, telefonda düğme boyutu; sunucuda kaydedilir).
-- Veriler Player özniteliklerinden (sunucu PlayerData.publish) ve GetLeaderboard'dan gelir.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Progression = require(Shared:WaitForChild("Progression"))
local UIKit = require(script.Parent.UIKit)

local MenuPanels = {}

local gui: ScreenGui
local windows = {} -- [ad] = { frame, refresh }
local getLeaderboard: RemoteFunction
local setSetting: RemoteEvent

local function attr(name: string, default)
	local value = Players.LocalPlayer:GetAttribute(name)
	return if value == nil then default else value
end

local function row(parent: Instance, order: number, text: string, textSize: number?): TextLabel
	local label = UIKit.label("Row" .. order, UDim2.new(1, 0, 0, 34), UDim2.new(), textSize or 26, parent)
	label.LayoutOrder = order
	label.Text = text
	return label
end

local function list(parent: Instance): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
	return layout
end

local function clearRows(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- ===== Profile
local function buildProfile()
	local frame, body = UIKit.window("Profile", "PROFILE", UDim2.fromOffset(460, 420), gui, function()
		MenuPanels.close()
	end)
	local name = UIKit.label("Name", UDim2.new(1, 0, 0, 34), UDim2.new(0.5, 0, 0, 16), 30, body)
	name.Text = Players.LocalPlayer.DisplayName
	local level = UIKit.label("Level", UDim2.new(1, 0, 0, 30), UDim2.new(0.5, 0, 0, 56), 26, body)
	local setXp = UIKit.bar("XpBar", UDim2.new(0.9, 0, 0, 22), UDim2.new(0.5, 0, 0, 88), Color3.fromRGB(120, 230, 90), body)
	local stats = Instance.new("Frame")
	stats.Name = "Stats"
	stats.BackgroundTransparency = 1
	stats.Position = UDim2.fromOffset(0, 112)
	stats.Size = UDim2.new(1, 0, 1, -112)
	stats.Parent = body
	list(stats)
	local function refresh()
		local xp, toNext = attr("Xp", 0), attr("XpToNext", 1)
		level.Text = `Level {attr("Level", 1)}   ({xp} / {toNext} XP)`
		setXp(xp / math.max(1, toNext))
		clearRows(stats)
		local matches, wins = attr("Matches", 0), attr("Wins", 0)
		local rate = if matches > 0 then math.floor(wins / matches * 100 + 0.5) else 0
		local coins = row(stats, 1, `Coins: {attr("Coins", 0)}`)
		coins.TextColor3 = UIKit.GOLD
		row(stats, 2, `Matches: {matches}`)
		row(stats, 3, `Wins: {wins}  ({rate}%)`)
		row(stats, 4, `Hits: {attr("Hits", 0)}`)
		if attr("SaveEnabled", true) == false then
			local warning = row(stats, 5, "Progress is not being saved in this session", 20)
			warning.TextColor3 = UIKit.RED
		end
	end
	return { frame = frame, refresh = refresh }
end

-- ===== Rank
local function buildRank()
	local frame, body = UIKit.window("Rank", "RANK", UDim2.fromOffset(570, 440), gui, function() -- 670 px yüksek pencereye ve sağdaki karta değmeden sığar
		MenuPanels.close()
	end)
	-- Sol: kendi rütben ve merdiven
	local left = Instance.new("Frame")
	left.Name = "Left"
	left.BackgroundTransparency = 1
	left.Size = UDim2.new(0.42, 0, 1, 0)
	left.Parent = body
	local setBadge = UIKit.rankBadge(UDim2.fromOffset(200, 44), UDim2.new(0.5, 0, 0, 24), 30, left)
	local rating = UIKit.label("Rating", UDim2.new(1, 0, 0, 30), UDim2.new(0.5, 0, 0, 68), 26, left)
	local season = UIKit.label("Season", UDim2.new(1, 0, 0, 26), UDim2.new(0.5, 0, 0, 100), 22, left)
	local endsIn = UIKit.label("EndsIn", UDim2.new(1, 0, 0, 24), UDim2.new(0.5, 0, 0, 126), 20, left)
	local ladder = Instance.new("Frame")
	ladder.Name = "Ladder"
	ladder.BackgroundTransparency = 1
	ladder.Position = UDim2.fromOffset(0, 150)
	ladder.Size = UDim2.new(1, 0, 1, -150)
	ladder.Parent = left
	local ladderLayout = list(ladder)
	ladderLayout.Padding = UDim.new(0, 2)
	for index = #Config.Ranks, 1, -1 do
		local rank = Config.Ranks[index]
		local line = row(ladder, #Config.Ranks - index, `{rank.Name}  {rank.Tiers[1]}+`, 20)
		line.Size = UDim2.new(1, 0, 0, 26)
		line.TextColor3 = rank.Color
	end

	-- Sağ: sıralama panosu (Season / All time)
	local right = Instance.new("Frame")
	right.Name = "Right"
	right.BackgroundTransparency = 1
	right.Position = UDim2.new(0.44, 0, 0, 0)
	right.Size = UDim2.new(0.56, 0, 1, 0)
	right.Parent = body
	local board = Instance.new("ScrollingFrame")
	board.Name = "Board"
	board.BackgroundColor3 = Color3.fromRGB(40, 60, 120)
	board.BackgroundTransparency = 0.4
	board.Position = UDim2.fromOffset(0, 56)
	board.Size = UDim2.new(1, 0, 1, -56)
	board.AutomaticCanvasSize = Enum.AutomaticSize.Y
	board.CanvasSize = UDim2.new()
	board.ScrollBarThickness = 8
	board.Parent = right
	UIKit.corner(board, 10)
	list(board).Padding = UDim.new(0, 2)
	local kind = "season"
	local function loadBoard()
		clearRows(board)
		row(board, 0, "Loading...", 22)
		task.spawn(function()
			local ok, result = pcall(function()
				return getLeaderboard:InvokeServer(kind)
			end)
			clearRows(board)
			if not ok or not result or not result.ok then
				row(board, 0, "Leaderboard unavailable", 22)
				return
			end
			if #result.entries == 0 then
				row(board, 0, "No players yet", 22)
			end
			for _, entry in result.entries do
				local text = if kind == "season"
					then `#{entry.rank}  {entry.name}  {entry.value}`
					else `#{entry.rank}  {entry.name}  {entry.value} wins`
				local line = row(board, entry.rank, text, 20)
				line.Size = UDim2.new(1, -12, 0, 26)
				if entry.userId == Players.LocalPlayer.UserId then
					line.TextColor3 = UIKit.GOLD
				end
			end
		end)
	end
	UIKit.button("SeasonTab", "Season", UDim2.new(0.48, 0, 0, 42), UDim2.new(0.25, 0, 0, 22), UIKit.Colors.Orange, 24, right, function()
		kind = "season"
		loadBoard()
	end)
	UIKit.button("AllTimeTab", "All time", UDim2.new(0.48, 0, 0, 42), UDim2.new(0.75, 0, 0, 22), UIKit.Colors.Purple, 24, right, function()
		kind = "alltime"
		loadBoard()
	end)

	local function refresh()
		local value = attr("Rating", Config.Rating.Start)
		local rank = Progression.rankOf(value)
		setBadge(rank)
		rating.Text = if rank.nextAt then `{value}  (next: {rank.nextAt})` else `{value}`
		season.Text = `Season {attr("Season", 1)}   Best: {Progression.rankOf(attr("SeasonPeak", value)).name}`
		local secondsLeft = attr("SeasonEndsAt", 0) - os.time()
		local days, hours = secondsLeft // 86400, (secondsLeft % 86400) // 3600
		endsIn.Text = if secondsLeft > 0 then `Ends in {days}d {hours}h` else ""
		loadBoard()
	end
	return { frame = frame, refresh = refresh }
end

-- ===== Settings: her satırda ad, "-", değer, "+"
local SETTING_ROWS = {
	{ key = "Music", label = "Music", default = 0.5 },
	{ key = "Sfx", label = "Effects", default = 0.8 },
	{ key = "ButtonSize", label = "Button size", default = 1, touchOnly = true },
}

local function buildSettings()
	local visibleRows = 0
	for _, row in SETTING_ROWS do
		if not row.touchOnly or UserInputService.TouchEnabled then
			visibleRows += 1
		end
	end
	local frame, body = UIKit.window("Settings", "SETTINGS", UDim2.fromOffset(420, 100 + visibleRows * 60), gui, function()
		MenuPanels.close()
	end)
	local values = {}
	local function current()
		local ok, settings = pcall(function()
			return HttpService:JSONDecode(attr("Settings", "{}"))
		end)
		return if ok and type(settings) == "table" then settings else {}
	end
	local y = 30
	for _, row in SETTING_ROWS do
		if row.touchOnly and not UserInputService.TouchEnabled then
			continue
		end
		local rule = Config.Settings[row.key]
		local name = UIKit.label(row.key, UDim2.fromOffset(160, 40), UDim2.new(0, 90, 0, y), 26, body)
		name.Text = row.label
		local value = UIKit.label(row.key .. "Value", UDim2.fromOffset(80, 40), UDim2.new(0, 280, 0, y), 26, body)
		values[row.key] = value
		local function change(direction: number)
			local settings = current()
			local now = if type(settings[row.key]) == "number" then settings[row.key] else row.default
			setSetting:FireServer(row.key, math.clamp(now + direction * rule.Step, rule.Min, rule.Max))
		end
		UIKit.button(row.key .. "Down", "-", UDim2.fromOffset(44, 40), UDim2.new(0, 210, 0, y), UIKit.Colors.Red, 28, body, function()
			change(-1)
		end)
		UIKit.button(row.key .. "Up", "+", UDim2.fromOffset(44, 40), UDim2.new(0, 350, 0, y), UIKit.Colors.Green, 28, body, function()
			change(1)
		end)
		y += 60
	end
	local function refresh()
		local settings = current()
		for key, label in values do
			local row
			for _, candidate in SETTING_ROWS do
				if candidate.key == key then
					row = candidate
				end
			end
			local value = if type(settings[key]) == "number" then settings[key] else row.default
			label.Text = `{math.floor(value * 100 + 0.5)}%`
		end
	end
	Players.LocalPlayer:GetAttributeChangedSignal("Settings"):Connect(refresh)
	return { frame = frame, refresh = refresh }
end

function MenuPanels.init(parent: Instance)
	getLeaderboard = ReplicatedStorage:WaitForChild(Net.FolderName):WaitForChild(Net.GetLeaderboard)
	setSetting = ReplicatedStorage:WaitForChild(Net.FolderName):WaitForChild(Net.SetSetting)
	gui = Instance.new("ScreenGui")
	gui.Name = "MenuPanels"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	windows.Profile = buildProfile()
	windows.Rank = buildRank()
	windows.Settings = buildSettings()
	MenuPanels.close()
	UIKit.autoScale(gui) -- küçük ekranda orantılı küçül
	gui.Parent = parent
end

-- Pencere varsa açar ve true döner (Shop/Crates henüz yok)
function MenuPanels.open(name: string): boolean
	local window = windows[name]
	if not window then
		return false
	end
	MenuPanels.close()
	window.refresh()
	window.frame.Visible = true
	return true
end

function MenuPanels.close()
	for _, window in windows do
		window.frame.Visible = false
	end
end

return MenuPanels
