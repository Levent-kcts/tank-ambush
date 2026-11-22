-- Seviye atlama ekranı (sahibin isteği, 2026-10-24): maç sonu ödülünde seviye arttıysa ortada büyük "LEVEL UP!" paneli;
-- yeni seviye, seviye ödülü (Coin), varsa kazanılan skin (canlı 3B önizleme) ve sıradaki skin ödülünün seviyesi. OK ile kapanır.
-- Veri sunucunun "Rewards" özetinden: levelUps, level, levelCoins, newSkins.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))
local UIKit = require(script.Parent.UIKit)
local Sfx = require(script.Parent.Sfx)
local SkinPreview = require(script.Parent.SkinPreview)

local LevelUpPopup = {}

local gui: ScreenGui
local panel: Frame
local levelLabel: TextLabel
local coinsLabel: TextLabel
local skinArea: Frame
local nextLabel: TextLabel
local pop: UIScale

local KIND_NAMES = { Paint = "paint", Trail = "trail", Explosion = "boom" }

function LevelUpPopup.init(parent: Instance)
	gui = Instance.new("ScreenGui")
	gui.Name = "LevelUp"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15 -- maç sonu panelinin üstünde
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	panel = UIKit.panel("Panel", UDim2.fromOffset(420, 360), UDim2.fromScale(0.5, 0.5), UIKit.Colors.Panel, gui)
	pop = Instance.new("UIScale")
	pop.Parent = panel
	local title = UIKit.label("Title", UDim2.fromOffset(400, 64), UDim2.new(0.5, 0, 0, 44), 58, panel)
	title.Text = "LEVEL UP!"
	title.TextColor3 = UIKit.GOLD
	levelLabel = UIKit.label("Level", UDim2.fromOffset(400, 40), UDim2.new(0.5, 0, 0, 98), 36, panel)
	coinsLabel = UIKit.label("Coins", UDim2.fromOffset(400, 36), UDim2.new(0.5, 0, 0, 142), 32, panel)
	coinsLabel.TextColor3 = UIKit.GOLD
	skinArea = Instance.new("Frame")
	skinArea.Name = "Skins"
	skinArea.BackgroundTransparency = 1
	skinArea.AnchorPoint = Vector2.new(0.5, 0)
	skinArea.Position = UDim2.new(0.5, 0, 0, 166)
	skinArea.Size = UDim2.fromOffset(380, 100)
	skinArea.Parent = panel
	nextLabel = UIKit.label("Next", UDim2.fromOffset(400, 26), UDim2.new(0.5, 0, 1, -86), 20, panel)
	UIKit.button("Ok", "OK", UDim2.fromOffset(180, 50), UDim2.new(0.5, 0, 1, -36), UIKit.Colors.Green, 30, panel, function()
		gui.Enabled = false
	end)
	UIKit.autoScale(gui)
	gui.Parent = parent
end

-- Sıradaki skin ödülü (bu seviyeden sonra)
local function nextSkinReward(level: number): (number?, any)
	local best = nil
	for rewardLevel in Catalog.LevelRewards do
		if rewardLevel > level and (not best or rewardLevel < best) then
			best = rewardLevel
		end
	end
	return best, best and Catalog.get(Catalog.LevelRewards[best])
end

-- rewards: sunucunun MatchResults.apply özeti; seviye atlanmadıysa bir şey göstermez
function LevelUpPopup.show(rewards)
	if not gui or type(rewards) ~= "table" or type(rewards.levelUps) ~= "table" or #rewards.levelUps == 0 then
		return
	end
	levelLabel.Text = `You reached Level {rewards.level}`
	coinsLabel.Text = `Reward: +{rewards.levelCoins or 0} Coins`
	for _, child in skinArea:GetChildren() do
		child:Destroy()
	end
	local skins = rewards.newSkins or {}
	for index, id in skins do
		local item = Catalog.get(id)
		if item then
			local offset = (index - (#skins + 1) / 2) * 190
			SkinPreview.new(item, UDim2.fromOffset(150, 72), UDim2.new(0.5, offset, 0, 0), skinArea)
			local name = UIKit.label("SkinName", UDim2.fromOffset(190, 24), UDim2.new(0.5, offset, 0, 86), 20, skinArea)
			name.Text = `New {KIND_NAMES[item.kind] or "skin"}: {item.name}!`
			name.TextColor3 = Catalog.rarity(item).Color
		end
	end
	-- skin kazanılmadıysa panel kısalır
	panel.Size = UDim2.fromOffset(420, if #skins > 0 then 380 else 270)
	local level, item = nextSkinReward(rewards.level)
	nextLabel.Text = if level and item then `Next skin at Level {level}: {item.name}` else ""
	gui.Enabled = true
	Sfx.play("Rare")
	pop.Scale = 0.6
	TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

return LevelUpPopup
