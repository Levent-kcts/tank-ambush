-- Maç sonu ekranı: sıran, sıralama listesi, ödüller (puan +/-, rütbe, XP, Coin, seviye çubuğu), PLAY AGAIN ve MENU.
-- Ekranın ORTASINI kapatmaz: sağ tarafta durur, arkada labirent görünür. Ödüller sunucudan "Rewards" ile ayrıca gelir.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Progression = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Progression"))
local UIKit = require(script.Parent.UIKit)

local EndScreen = {}

local gui: ScreenGui
local titleLabel: TextLabel
local list: Frame
local ratingLabel: TextLabel
local gainsLabel: TextLabel
local levelLabel: TextLabel
local setLevelBar: (number) -> ()
local rewardsFrame: Frame

-- callbacks: { onPlayAgain, onMenu }
function EndScreen.init(parent: Instance, callbacks)
	gui = Instance.new("ScreenGui")
	gui.Name = "EndScreen"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	-- 480 px: 670 px yüksekliğindeki Studio penceresine de sığar (üst çubuk payı dahil)
	local panel = UIKit.panel("Panel", UDim2.fromOffset(380, 480), UDim2.new(1, -220, 0.5, 10), UIKit.Colors.Panel, gui)
	titleLabel = UIKit.label("Title", UDim2.fromOffset(360, 56), UDim2.new(0.5, 0, 0, 40), 50, panel)

	list = Instance.new("Frame")
	list.Name = "Placements"
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.Size = UDim2.fromOffset(340, 150)
	list.Position = UDim2.new(0.5, 0, 0, 70)
	list.BackgroundTransparency = 1
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	-- Ödüller (sunucudan gelince görünür)
	rewardsFrame = Instance.new("Frame")
	rewardsFrame.Name = "Rewards"
	rewardsFrame.BackgroundTransparency = 1
	rewardsFrame.AnchorPoint = Vector2.new(0.5, 0)
	rewardsFrame.Size = UDim2.fromOffset(340, 130)
	rewardsFrame.Position = UDim2.new(0.5, 0, 0, 226)
	rewardsFrame.Parent = panel
	ratingLabel = UIKit.label("Rating", UDim2.fromOffset(340, 32), UDim2.new(0.5, 0, 0, 16), 28, rewardsFrame)
	gainsLabel = UIKit.label("Gains", UDim2.fromOffset(340, 30), UDim2.new(0.5, 0, 0, 52), 26, rewardsFrame)
	levelLabel = UIKit.label("Level", UDim2.fromOffset(340, 28), UDim2.new(0.5, 0, 0, 88), 24, rewardsFrame)
	setLevelBar = UIKit.bar("LevelBar", UDim2.fromOffset(300, 18), UDim2.new(0.5, 0, 0, 116), Color3.fromRGB(120, 230, 90), rewardsFrame)
	rewardsFrame.Visible = false

	UIKit.button("PlayAgain", "PLAY AGAIN", UDim2.fromOffset(220, 56), UDim2.new(0.5, 0, 1, -92), UIKit.Colors.Green, 32, panel, callbacks.onPlayAgain)
	UIKit.button("Menu", "MENU", UDim2.fromOffset(160, 42), UDim2.new(0.5, 0, 1, -34), UIKit.Colors.Blue, 26, panel, callbacks.onMenu)

	UIKit.autoScale(gui) -- küçük ekranda orantılı küçül
	gui.Parent = parent
	return gui
end

-- info: { title, titleColor?, placements = { {id, name, place} }, youId? }
function EndScreen.show(info)
	titleLabel.Text = info.title
	titleLabel.TextColor3 = info.titleColor or UIKit.WHITE
	for _, child in list:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for index, entry in info.placements do
		local row = UIKit.label("Row" .. index, UDim2.fromOffset(330, 34), UDim2.new(), 28, list)
		row.LayoutOrder = index
		-- maç sürerken (erken elenen) hayattakilerin sırası henüz yok
		row.Text = if entry.place then `#{entry.place}  {entry.name}` else `-  {entry.name} (fighting)`
		if entry.id == info.youId then
			row.TextColor3 = UIKit.GOLD
		end
	end
	-- ödüller burada gizlenmez: erken elenen maç bitince panel yenilenir ama ödülü zaten almıştır (hide sıfırlar)
	gui.Enabled = true
end

-- rewards: sunucunun MatchResults.apply sonucu
function EndScreen.setRewards(rewards)
	local sign = if rewards.rating >= 0 then "+" else ""
	local rank = Progression.rankOf(rewards.newRating)
	ratingLabel.Text = `Rating {sign}{rewards.rating}  ->  {rank.name}`
	ratingLabel.TextColor3 = if rewards.rankUp then UIKit.GOLD elseif rewards.rating < 0 then UIKit.RED else UIKit.WHITE
	local coins = rewards.coins + rewards.levelCoins
	gainsLabel.Text = `XP +{rewards.xp}     Coins +{coins}`
	levelLabel.Text = if #rewards.levelUps > 0 then `LEVEL UP! Level {rewards.level}` else `Level {rewards.level}`
	levelLabel.TextColor3 = if #rewards.levelUps > 0 then UIKit.GOLD else UIKit.WHITE
	setLevelBar(rewards.xpInLevel / math.max(1, rewards.xpToNext))
	rewardsFrame.Visible = true
end

function EndScreen.hide()
	gui.Enabled = false
	rewardsFrame.Visible = false
end

function EndScreen.isVisible(): boolean
	return gui.Enabled
end

return EndScreen
