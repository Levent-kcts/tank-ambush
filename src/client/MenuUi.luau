-- Ana menü: üstte oyun adı, sağ üstte oyuncu kartı (rütbe, puan, seviye çubuğu, Coin), solda Shop / Crates / Profile / Rank, altta büyük PLAY.
-- PLAY'e basınca aynı yerde "Searching..." paneli (geçen süre + Cancel) çıkar. Bot bilgisi gösterilmez.
-- Kayıt yüklenene kadar PLAY "LOADING..." der ve basılmaz (sunucu da kabul etmez).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Progression = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Progression"))
local UIKit = require(script.Parent.UIKit)

local MenuUi = {}

local gui: ScreenGui
local playButton: TextButton
local playCaption: TextLabel
local searchPanel: Frame
local searchTime: TextLabel
local searchingSince: number? = nil
local card = {}

local function isLoaded(): boolean
	return Players.LocalPlayer:GetAttribute("DataLoaded") == true
end

-- Oyuncu kartı: sağ üstte, küçük (kalabalık HUD istenmiyor)
local function buildCard()
	local frame = UIKit.panel("PlayerCard", UDim2.fromOffset(300, 132), UDim2.new(1, -170, 0, 90), UIKit.Colors.Panel, gui)
	card.name = UIKit.label("Name", UDim2.fromOffset(280, 30), UDim2.new(0.5, 0, 0, 22), 26, frame)
	card.name.Text = Players.LocalPlayer.DisplayName
	card.setRank = UIKit.rankBadge(UDim2.fromOffset(150, 32), UDim2.new(0, 88, 0, 56), 22, frame)
	card.rating = UIKit.label("Rating", UDim2.fromOffset(120, 30), UDim2.new(1, -66, 0, 56), 24, frame)
	card.level = UIKit.label("Level", UDim2.fromOffset(80, 26), UDim2.new(0, 48, 0, 96), 22, frame)
	card.setXp = UIKit.bar("XpBar", UDim2.fromOffset(196, 18), UDim2.new(0, 190, 0, 96), Color3.fromRGB(120, 230, 90), frame)
	card.coins = UIKit.label("Coins", UDim2.fromOffset(280, 24), UDim2.new(0.5, 0, 1, -14), 22, frame)
	card.coins.TextColor3 = UIKit.GOLD
end

function MenuUi.refresh()
	local player = Players.LocalPlayer
	local loaded = isLoaded()
	playCaption.Text = if loaded then "PLAY" else "LOADING..."
	playButton.Active = loaded
	if not loaded then
		return
	end
	local rating = player:GetAttribute("Rating") or 0
	card.setRank(Progression.rankOf(rating))
	card.rating.Text = `{rating}`
	card.level.Text = `Lv {player:GetAttribute("Level") or 1}`
	card.setXp((player:GetAttribute("Xp") or 0) / math.max(1, player:GetAttribute("XpToNext") or 1))
	card.coins.Text = `Coins: {player:GetAttribute("Coins") or 0}`
end

-- callbacks: { onPlay, onCancel, onFeature(name) }
function MenuUi.init(parent: Instance, callbacks)
	gui = Instance.new("ScreenGui")
	gui.Name = "Menu"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local title = UIKit.label("Title", UDim2.fromOffset(600, 70), UDim2.new(0.5, 0, 0, 60), 64, gui)
	title.Text = "TANK AMBUSH"
	title.TextColor3 = UIKit.GOLD
	local subtitle = UIKit.label("Subtitle", UDim2.fromOffset(400, 34), UDim2.new(0.5, 0, 0, 112), 32, gui)
	subtitle.Text = "Maze Royale"

	-- Sol sütun
	local features = {
		{ "Shop", UIKit.Colors.Orange },
		{ "Crates", UIKit.Colors.Purple },
		{ "Profile", UIKit.Colors.Blue },
		{ "Rank", UIKit.Colors.Blue },
		{ "Settings", UIKit.Colors.Green },
	}
	for index, feature in features do
		local name = feature[1]
		UIKit.button(name, name, UDim2.fromOffset(180, 58), UDim2.new(0, 120, 0.5, (index - (#features + 1) / 2) * 70), feature[2], 30, gui, function()
			callbacks.onFeature(name)
		end)
	end

	playButton, playCaption = UIKit.button("Play", "LOADING...", UDim2.fromOffset(280, 96), UDim2.new(0.5, 0, 1, -90), UIKit.Colors.Green, 54, gui, function()
		if isLoaded() then
			callbacks.onPlay()
		end
	end)

	searchPanel = UIKit.panel("Searching", UDim2.fromOffset(340, 150), UDim2.new(0.5, 0, 1, -115), UIKit.Colors.Panel, gui)
	local searchTitle = UIKit.label("Title", UDim2.fromOffset(320, 40), UDim2.new(0.5, 0, 0, 30), 36, searchPanel)
	searchTitle.Text = "Searching..."
	searchTime = UIKit.label("Time", UDim2.fromOffset(200, 30), UDim2.new(0.5, 0, 0, 66), 28, searchPanel)
	UIKit.button("Cancel", "Cancel", UDim2.fromOffset(160, 44), UDim2.new(0.5, 0, 1, -32), UIKit.Colors.Red, 28, searchPanel, callbacks.onCancel)
	searchPanel.Visible = false

	buildCard()
	for _, attribute in { "DataLoaded", "Rating", "Level", "Xp", "XpToNext", "Coins" } do
		Players.LocalPlayer:GetAttributeChangedSignal(attribute):Connect(MenuUi.refresh)
	end
	MenuUi.refresh()

	UIKit.autoScale(gui) -- küçük ekranda orantılı küçül
	gui.Parent = parent
	return gui
end

function MenuUi.gui(): ScreenGui
	return gui
end

function MenuUi.setVisible(visible: boolean)
	gui.Enabled = visible
end

-- since: aramanın başladığı sunucu zamanı; nil ise arama yok (PLAY görünür)
function MenuUi.setSearching(since: number?)
	searchingSince = since
	searchPanel.Visible = since ~= nil
	playButton.Visible = since == nil
	MenuUi.update()
end

function MenuUi.isSearching(): boolean
	return searchingSince ~= nil
end

function MenuUi.toast(text: string)
	UIKit.toast(gui, text)
end

function MenuUi.update()
	if searchingSince then
		searchTime.Text = UIKit.clock(workspace:GetServerTimeNow() - searchingSince)
	end
end

return MenuUi
