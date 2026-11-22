-- Sol üstte tank listesi (genel bakışta: hesaplaşma, izleme, küçülme): numaralı renkli rozet + rütbe rozeti + ad.
-- Haritada tankların üstünde sadece aynı numaralı rozet kalır (sahibin isteği: isimler tankları kapatmasın).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Progression = require(Shared:WaitForChild("Progression"))
local UIKit = require(script.Parent.UIKit)
local TankView = require(script.Parent.TankView)

local TankList = {}

local ROW_HEIGHT = 46
local WIDTH = 290

local panel: Frame
local rows = {} -- [id] = Frame

function TankList.init(gui: ScreenGui)
	panel = UIKit.panel("TankList", UDim2.fromOffset(WIDTH, 20), UDim2.fromOffset(16, 16), { Color3.fromRGB(70, 90, 130), Color3.fromRGB(40, 52, 80) }, gui)
	panel.AnchorPoint = Vector2.new(0, 0)
	panel.BackgroundTransparency = 0.15
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Visible = false
	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	padding.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
end

-- Rütbe rozeti: görsel yüklüyse ImageLabel, değilse rütbe renginde daire
local function rankIcon(rank, parent: Instance)
	local icon = Config.Ranks[rank.rankIndex].Icon
	if icon and icon ~= "" then
		local image = Instance.new("ImageLabel")
		image.Name = "RankIcon"
		image.Size = UDim2.fromOffset(48, 48)
		image.BackgroundTransparency = 1
		image.Image = icon
		image.ScaleType = Enum.ScaleType.Fit
		image.Parent = parent
		return image
	end
	local dot = Instance.new("Frame")
	dot.Name = "RankIcon"
	dot.Size = UDim2.fromOffset(22, 22)
	dot.BackgroundColor3 = rank.color
	dot.Parent = parent
	UIKit.corner(dot)
	UIKit.stroke(dot, 2, true)
	return dot
end

-- tanks: { { id, name, slot, rating, alive } }, youId: kendi kimliğimiz
function TankList.set(tanks, youId: string?)
	for _, row in rows do
		row:Destroy()
	end
	table.clear(rows)
	for _, tank in tanks do
		local row = Instance.new("Frame")
		row.Name = "Row" .. tank.slot
		row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		row.BackgroundTransparency = 1
		row.LayoutOrder = tank.slot
		row.Parent = panel
		local line = Instance.new("UIListLayout")
		line.FillDirection = Enum.FillDirection.Horizontal
		line.VerticalAlignment = Enum.VerticalAlignment.Center
		line.Padding = UDim.new(0, 8)
		line.SortOrder = Enum.SortOrder.LayoutOrder
		line.Parent = row
		local badge = TankView.slotBadge(tank.slot, 30, row)
		badge.LayoutOrder = 1
		local rank = Progression.rankOf(tank.rating or Config.Rating.Start)
		rankIcon(rank, row).LayoutOrder = 2
		local name = Instance.new("TextLabel")
		name.Name = "Name"
		name.Size = UDim2.new(1, -150, 1, 0)
		name.BackgroundTransparency = 1
		name.Font = Enum.Font.FredokaOne
		name.TextSize = 20
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.TextColor3 = if tank.id == youId then UIKit.GOLD else UIKit.WHITE
		name.Text = if tank.id == youId then `{tank.name} (You)` else tank.name
		name.LayoutOrder = 3
		name.Parent = row
		UIKit.stroke(name, 2)
		local lives = Instance.new("TextLabel")
		lives.Name = "Lives"
		lives.Size = UDim2.fromOffset(44, ROW_HEIGHT)
		lives.BackgroundTransparency = 1
		lives.Font = Enum.Font.FredokaOne
		lives.TextSize = 18
		lives.TextXAlignment = Enum.TextXAlignment.Left
		lives.TextColor3 = Color3.fromRGB(255, 90, 100)
		lives.Text = ""
		lives.LayoutOrder = 4
		lives.Parent = row
		UIKit.stroke(lives, 2)
		rows[tank.id] = row
		TankList.setLives(tank.id, tank.lives)
	end
end

-- Kalan can (herkese açık: isabetler herkese görünür)
function TankList.setLives(id: string, lives: number?)
	local row = rows[id]
	local label = row and row:FindFirstChild("Lives") :: TextLabel?
	if label then
		label.Text = if lives and lives > 0 then string.rep("♥", lives) else ""
	end
end

-- Elenen tank soluk ve üstü çizili görünür
function TankList.setAlive(id: string, alive: boolean)
	local row = rows[id]
	if not row then
		return
	end
	local name = row:FindFirstChild("Name") :: TextLabel?
	if name then
		name.TextTransparency = if alive then 0 else 0.5
		local raw = (name.Text:gsub("<[^>]+>", ""))
		name.RichText = not alive
		name.Text = if alive then raw else `<s>{raw}</s>`
	end
	local badge = row:FindFirstChild("Badge") :: Frame?
	if badge then
		badge.BackgroundTransparency = if alive then 0 else 0.6
	end
end

function TankList.setVisible(visible: boolean)
	if panel then
		panel.Visible = visible
	end
end

return TankList
