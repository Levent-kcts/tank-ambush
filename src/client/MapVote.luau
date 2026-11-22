-- Harita oylaması (sahibin kararı: oyuncular oylar). Maç bulununca ortada 3 kart: haritanın fotoğrafı (Maps[..].Preview,
-- çapraz açıdan çekilmiş; yoksa ızgaradan çizilen küçük resim), adı, oy sayısı.
-- Karta basınca oy gider (fikir değiştirilebilir). Sonuçta kazanan kart parlar, diğerleri solar; kısa süre sonra kapanır.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Maps = require(Shared:WaitForChild("Maps"))
local Net = require(Shared:WaitForChild("Net"))
local UIKit = require(script.Parent.UIKit)

local MapVote = {}

local CARD_WIDTH = 240
local CARD_HEIGHT = 252
local PHOTO_W, PHOTO_H = 216, 162 -- 4:3 fotoğraf

local gui: ScreenGui
local panel: Frame
local title: TextLabel
local timerLabel: TextLabel
local cardRow: Frame
local cards = {} -- [mapId] = { button, votes, stroke }
local chosen: string? = nil
local endsAt = 0
local lobbyInput: RemoteEvent

-- Haritanın kuşbakışı küçük resmi: her hücre bir kare (duvar rengi / zemin rengi)
function MapVote.preview(mapId: string, size: number, parent: Instance): Frame
	local map = Maps[mapId]
	local rows = map.Rows
	local count = #rows
	local cell = size / count
	local frame = Instance.new("Frame")
	frame.Name = "Preview"
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundColor3 = map.Palette.Floor
	frame.Parent = parent
	UIKit.corner(frame, 8)
	UIKit.stroke(frame, 3, true)
	local palette = map.Palette
	local index = 0
	for z, row in rows do
		for x = 1, #row do
			if row:sub(x, x) == "#" then
				index += 1
				local block = Instance.new("Frame")
				block.BorderSizePixel = 0
				block.Size = UDim2.fromOffset(math.ceil(cell), math.ceil(cell))
				block.Position = UDim2.fromOffset((x - 1) * cell, (z - 1) * cell)
				local colors = palette.WallColors
				block.BackgroundColor3 = if colors then colors[(index - 1) % #colors + 1] else palette.Wall -- yan yüz rengi: zeminden ayrışır (kar üstü beyaz kalırdı)
				block.Parent = frame
			end
		end
	end
	return frame
end

function MapVote.init(parent: Instance)
	lobbyInput = ReplicatedStorage:WaitForChild(Net.FolderName):WaitForChild(Net.LobbyInput)
	gui = Instance.new("ScreenGui")
	gui.Name = "MapVote"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	panel = UIKit.panel("Panel", UDim2.fromOffset(3 * CARD_WIDTH + 4 * 24, CARD_HEIGHT + 130), UDim2.fromScale(0.5, 0.5), UIKit.Colors.Panel, gui)
	title = UIKit.label("Title", UDim2.new(1, -40, 0, 46), UDim2.new(0.5, 0, 0, 36), 40, panel)
	title.Text = "VOTE FOR A MAP!"
	timerLabel = UIKit.label("Timer", UDim2.fromOffset(80, 40), UDim2.new(1, -46, 0, 36), 34, panel)
	cardRow = Instance.new("Frame")
	cardRow.Name = "Cards"
	cardRow.BackgroundTransparency = 1
	cardRow.AnchorPoint = Vector2.new(0.5, 1)
	cardRow.Position = UDim2.new(0.5, 0, 1, -24)
	cardRow.Size = UDim2.new(1, -48, 0, CARD_HEIGHT)
	cardRow.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 24)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = cardRow
	panel.Visible = false
	UIKit.autoScale(gui)
	gui.Parent = parent
end

local function refreshSelection()
	for mapId, card in cards do
		card.stroke.Color = if mapId == chosen then UIKit.GOLD else UIKit.BLACK
		card.stroke.Thickness = if mapId == chosen then 6 else 4
	end
end

local function setCounts(counts)
	for mapId, card in cards do
		local count = counts and counts[mapId] or 0
		card.votes.Text = if count == 1 then "1 vote" else `{count} votes`
	end
end

-- Kart görseli: haritanın fotoğrafı; fotoğraf yoksa ızgara önizlemesi
local function cardImage(mapId: string, parent: Instance): GuiObject
	local photo = Maps[mapId].Preview
	if not photo or photo == "" then
		local grid = MapVote.preview(mapId, PHOTO_H, parent)
		grid.Position = UDim2.new(0.5, -PHOTO_H / 2, 0, 12)
		return grid
	end
	local image = Instance.new("ImageLabel")
	image.Name = "Photo"
	image.Size = UDim2.fromOffset(PHOTO_W, PHOTO_H)
	image.Position = UDim2.new(0.5, -PHOTO_W / 2, 0, 12)
	image.BackgroundColor3 = Maps[mapId].Palette.Floor
	image.Image = photo
	image.ScaleType = Enum.ScaleType.Crop
	image.Parent = parent
	UIKit.corner(image, 10)
	UIKit.stroke(image, 3, true)
	return image
end

-- payload: { options = { mapId }, endsAt, counts }
function MapVote.show(payload)
	for _, card in cards do
		card.button:Destroy()
	end
	table.clear(cards)
	chosen = nil
	endsAt = payload.endsAt
	title.Text = "VOTE FOR A MAP!"
	for order, mapId in payload.options do
		local button = UIKit.button(mapId, "", UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), UDim2.new(), UIKit.Colors.Blue, 20, cardRow, function()
			if chosen ~= mapId and endsAt > workspace:GetServerTimeNow() then
				chosen = mapId
				refreshSelection()
				lobbyInput:FireServer("Vote", mapId)
			end
		end)
		button.AnchorPoint = Vector2.new(0, 0)
		button.LayoutOrder = order
		cardImage(mapId, button)
		local name = UIKit.label("MapName", UDim2.new(1, -16, 0, 34), UDim2.new(0.5, 0, 0, PHOTO_H + 34), 28, button)
		name.Text = Maps[mapId].Name
		local votes = UIKit.label("Votes", UDim2.new(1, -16, 0, 28), UDim2.new(0.5, 0, 0, PHOTO_H + 68), 22, button)
		votes.TextColor3 = UIKit.GOLD
		cards[mapId] = { button = button, votes = votes, stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke }
	end
	setCounts(payload.counts)
	refreshSelection()
	panel.Visible = true
end

function MapVote.update(payload)
	setCounts(payload.counts)
end

-- Kazanan parlar, diğerleri solar; kısa süre sonra kapanır
function MapVote.result(payload)
	setCounts(payload.counts)
	endsAt = 0
	title.Text = `MAP: {string.upper(Maps[payload.mapId].Name)}`
	timerLabel.Text = ""
	for mapId, card in cards do
		if mapId == payload.mapId then
			card.stroke.Color = UIKit.GOLD
			card.stroke.Thickness = 7
			local scale = card.button:FindFirstChildOfClass("UIScale")
			if scale then
				local base = scale:GetAttribute("BaseScale") or 1
				TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = base * 1.08 }):Play()
			end
		else
			card.button.BackgroundTransparency = 0.5
			card.button.Active = false
			for _, item in card.button:GetDescendants() do
				if item:IsA("Frame") then
					item.BackgroundTransparency = 0.6
				elseif item:IsA("ImageLabel") then
					item.ImageTransparency = 0.6
				end
			end
		end
	end
	task.delay(Config.MapVote.ResultSeconds, function()
		panel.Visible = false
	end)
end

function MapVote.hide()
	panel.Visible = false
end

-- Her karede: geri sayım
function MapVote.tick()
	if panel.Visible and endsAt > 0 then
		timerLabel.Text = tostring(math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow())))
	end
end

return MapVote
