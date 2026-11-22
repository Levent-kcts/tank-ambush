-- DEV test paneli: SADECE Studio'da (Config.DevTools.Enabled) görünür. Sol altta "DEV" düğmesi paneli açar/kapatır.
-- Asıl iş sunucuda (server/DevTools); sunucu canlı oyunda DevCommand remote'unu hiç kurmaz, bu yüzden panel de çıkmaz.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local UIKit = require(script.Parent.UIKit)

local DevPanel = {}

-- { başlık, komut } (sunucudaki DevTools komut adları)
local SECTIONS = {
	{ "Profile", {
		{ "+1000 Coins", "AddCoins" },
		{ "+500 XP", "AddXp" },
		{ "Rating +150", "RatingUp" },
		{ "Rating -150", "RatingDown" },
		{ "Bot level +1", "BotLevel" },
		{ "End season", "EndSeason" },
	} },
	{ "Skins", {
		{ "Unlock all", "UnlockAll" },
		{ "Reset skins", "ResetSkins" },
		{ "Reset profile", "ResetProfile" },
	} },
	{ "Match", {
		{ "Skip phase", "SkipPhase" },
		{ "Win match", "WinMatch" },
		{ "Lose (spectate)", "LoseMatch" },
		{ "Crate near me", "CrateNearMe" },
		{ "Get hit", "HitMe" },
		{ "Hit a bot", "HitBot" },
		{ "Film match", "FilmMatch" },
	} },
	{ "Powers", {
		{ "Speed", "PowerSpeed" },
		{ "Barrier", "PowerBarrier" },
		{ "Triple shot", "PowerTriple" },
		{ "Ricochet", "PowerRicochet" },
	} },
}

function DevPanel.init(parent: Instance)
	if not (Config.DevTools.Enabled and RunService:IsStudio()) then
		return
	end
	local remote = ReplicatedStorage:WaitForChild(Net.FolderName):WaitForChild(Net.DevCommand, 10)
	if not remote then
		return -- sunucu DEV'i kurmadı
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "DevPanel"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 30

	-- Panel: başlık + her bölüm için başlık ve 2 sütunlu düğme ızgarası; yükseklik içeriğe göre
	local panel = UIKit.panel("Panel", UDim2.fromOffset(300, 0), UDim2.new(0, 16, 1, -70), UIKit.Colors.Purple, gui)
	panel.AnchorPoint = Vector2.new(0, 1)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 12)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	padding.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local title = UIKit.label("Title", UDim2.new(1, 0, 0, 30), UDim2.new(), 24, panel)
	title.Text = "DEV (Studio only)"
	title.LayoutOrder = 0

	for index, section in SECTIONS do
		local heading = UIKit.label("Section" .. index, UDim2.new(1, 0, 0, 24), UDim2.new(), 20, panel)
		heading.Text = section[1]
		heading.TextColor3 = UIKit.GOLD
		heading.LayoutOrder = index * 2 - 1
		local grid = Instance.new("Frame")
		grid.Name = "Grid" .. index
		grid.BackgroundTransparency = 1
		grid.Size = UDim2.new(1, 0, 0, 0)
		grid.AutomaticSize = Enum.AutomaticSize.Y
		grid.LayoutOrder = index * 2
		grid.Parent = panel
		local cells = Instance.new("UIGridLayout")
		cells.CellSize = UDim2.fromOffset(134, 34)
		cells.CellPadding = UDim2.fromOffset(8, 6)
		cells.SortOrder = Enum.SortOrder.LayoutOrder
		cells.Parent = grid
		for order, entry in section[2] do
			local button = UIKit.button(entry[2], entry[1], UDim2.new(), UDim2.new(), UIKit.Colors.Blue, 17, grid, function()
				remote:FireServer(entry[2])
			end)
			button.LayoutOrder = order
		end
	end

	local toggle = UIKit.button("Toggle", "DEV", UDim2.fromOffset(64, 40), UDim2.new(0, 48, 1, -40), UIKit.Colors.Purple, 22, gui, function()
		panel.Visible = not panel.Visible
	end)
	toggle.AnchorPoint = Vector2.new(0.5, 0.5)

	-- sunucunun cevabı DEV düğmesinin yanında (oyun yazılarının üstüne binmez)
	local status = UIKit.label("Status", UDim2.fromOffset(420, 30), UDim2.new(0, 90, 1, -40), 20, gui)
	status.AnchorPoint = Vector2.new(0, 0.5)
	status.TextXAlignment = Enum.TextXAlignment.Left
	local token = 0
	remote.OnClientEvent:Connect(function(message)
		token += 1
		local mine = token
		status.Text = `DEV: {tostring(message)}`
		task.delay(3, function()
			if token == mine then
				status.Text = ""
			end
		end)
	end)

	UIKit.autoScale(gui)
	gui.Parent = parent
end

return DevPanel
