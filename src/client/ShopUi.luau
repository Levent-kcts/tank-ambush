-- Shop ve Crates panelleri (ekranın SOLUNDA: ortadaki garaj tankı görünür kalır, seçilen skin onun üstünde denenir)
-- ve kasa açılış şeridi (CS:GO tarzı: ortada sabit çubuk, kartlar sağdan sola yavaşlayarak kayar, sunucunun sonucunda durur).
-- Fiyat, sahiplik ve kasa sonucu SUNUCUDA; burası sadece ister ve gösterir.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Net = require(Shared:WaitForChild("Net"))
local UIKit = require(script.Parent.UIKit)
local Garage = require(script.Parent.Garage)
local Sfx = require(script.Parent.Sfx)
local SkinPreview = require(script.Parent.SkinPreview)
local RunService = game:GetService("RunService")

local ShopUi = {}

local KIND_TABS = { { "Paint", "Paints" }, { "Trail", "Trails" }, { "Explosion", "Booms" } }
local CARD_WIDTH, CARD_GAP = 130, 10

local gui: ScreenGui
local shopRequest: RemoteFunction
local shopFrame: Frame
local grid: ScrollingFrame
local cratesFrame: Frame
local reelGui: ScreenGui? = nil
local currentKind = "Paint"
local busy = false

local function owned()
	local ok, list = pcall(function()
		return HttpService:JSONDecode(Players.LocalPlayer:GetAttribute("Skins") or "[]")
	end)
	local set = {}
	for _, id in if ok and type(list) == "table" then list else {} do
		set[id] = true
	end
	return set
end

local function equipped()
	local ok, map = pcall(function()
		return HttpService:JSONDecode(Players.LocalPlayer:GetAttribute("Equipped") or "{}")
	end)
	return if ok and type(map) == "table" then map else {}
end

local function request(action: string, id: string?)
	local ok, result = pcall(function()
		return shopRequest:InvokeServer(action, id)
	end)
	if not ok or type(result) ~= "table" then
		return { ok = false, error = "Try again" }
	end
	return result
end

-- Skin'in küçük önizlemesi (kart içinde): canlı 3B görüntü (SkinPreview; renkli kutular yerine, sahibin isteği 2026-10-24)
local function swatch(item, parent: Instance, height: number)
	SkinPreview.new(item, UDim2.fromOffset(CARD_WIDTH - 14, height), UDim2.new(0.5, 0, 0, 30), parent)
end

-- Bir skin kartı: nadirlik renginde kenar, ad, önizleme, durum düğmeleri. Karta basınca garajda denenir.
local function card(item, order: number, ownedSet, equippedMap)
	local rarity = Catalog.rarity(item)
	local frame = Instance.new("TextButton")
	frame.Name = item.id
	frame.LayoutOrder = order
	frame.Text = ""
	frame.AutoButtonColor = false
	frame.BackgroundColor3 = Color3.fromRGB(60, 90, 170)
	frame.Parent = grid
	UIKit.corner(frame, 12)
	local border = UIKit.stroke(frame, 4, true)
	border.Color = rarity.Color
	local name = UIKit.label("Name", UDim2.new(1, -8, 0, 22), UDim2.new(0.5, 0, 0, 16), 18, frame)
	name.Text = item.name
	name.TextScaled = true
	local rarityLabel = UIKit.label("Rarity", UDim2.new(1, -8, 0, 18), UDim2.new(0.5, 0, 0, 104), 16, frame)
	rarityLabel.Text = rarity.Name
	rarityLabel.TextColor3 = rarity.Color
	swatch(item, frame, 68)
	frame.Activated:Connect(function()
		if item.kind == "Paint" then
			Garage.preview(item.id)
		else
			Garage.demo(item.id)
		end
	end)

	local function action(text: string, colors, onClick, x: number?, width: number?)
		local button = UIKit.button("Action", text, UDim2.fromOffset(width or 112, 34), UDim2.new(x or 0.5, 0, 1, -24), colors, 18, frame, onClick)
		return button
	end
	if ownedSet[item.id] then
		if equippedMap[item.kind] == item.id then
			action("Equipped", UIKit.Colors.Panel, function() end)
		else
			action("Equip", UIKit.Colors.Green, function()
				local result = request("Equip", item.id)
				if not result.ok then
					UIKit.toast(gui, result.error or "Error")
				end
			end)
		end
		return
	end
	local coins, robux = Catalog.coinPrice(item), Catalog.robuxPrice(item)
	if item.reward then
		action(item.reward, UIKit.Colors.Purple, function() end)
	elseif coins and robux then
		action(`{coins} C`, UIKit.Colors.Orange, function()
			ShopUi.buyCoins(item)
		end, 0.27, 56)
		action(if Catalog.productId(item) ~= 0 then `{robux} R$` else "Soon", UIKit.Colors.Green, function()
			ShopUi.buyRobux(item)
		end, 0.73, 56)
	elseif coins then
		action(`{coins} Coins`, UIKit.Colors.Orange, function()
			ShopUi.buyCoins(item)
		end)
	elseif robux then
		action(if Catalog.productId(item) ~= 0 then `{robux} R$` else "Coming soon", UIKit.Colors.Green, function()
			ShopUi.buyRobux(item)
		end)
	else
		action("Crate only", UIKit.Colors.Purple, function() end)
	end
end

function ShopUi.refreshShop()
	for _, child in grid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local ownedSet, equippedMap = owned(), equipped()
	local items = {}
	for _, item in Catalog.Items do
		if item.kind == currentKind then
			table.insert(items, item)
		end
	end
	-- sahip olunan sezon skin'leri de görünsün
	for id in ownedSet do
		local item = Catalog.get(id)
		if item and item.kind == currentKind and string.sub(id, 1, 6) == "season" then
			table.insert(items, item)
		end
	end
	table.sort(items, function(a, b)
		if a.rarity ~= b.rarity then
			return a.rarity < b.rarity
		end
		return a.name < b.name
	end)
	for index, item in items do
		card(item, index, ownedSet, equippedMap)
	end
end

function ShopUi.buyCoins(item)
	local result = request("BuyCoins", item.id)
	UIKit.toast(gui, if result.ok then `{item.name} unlocked!` else (result.error or "Error"))
end

function ShopUi.buyRobux(item)
	local productId = Catalog.productId(item)
	if productId == 0 then
		UIKit.toast(gui, "Coming soon!")
		return
	end
	MarketplaceService:PromptProductPurchase(Players.LocalPlayer, productId)
end

-- ===== Shop paneli
local function panelAt(name: string, title: string): (Frame, Frame)
	-- 460x470: 670 px yüksek pencereye sığar, menü başlığının (ortada) üstüne binmez
	local frame, body = UIKit.window(name, title, UDim2.fromOffset(460, 470), gui, function()
		ShopUi.close()
	end)
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Position = UDim2.new(0, 16, 0.5, 10)
	return frame, body
end

local function buildShop()
	local body
	shopFrame, body = panelAt("Shop", "SHOP")
	for index, tab in KIND_TABS do
		UIKit.button("Tab" .. tab[1], tab[2], UDim2.new(0.32, 0, 0, 38), UDim2.new((index - 0.5) / #KIND_TABS, 0, 0, 20), if tab[1] == currentKind then UIKit.Colors.Orange else UIKit.Colors.Blue, 20, body, function()
			currentKind = tab[1]
			for _, other in KIND_TABS do
				local button = body:FindFirstChild("Tab" .. other[1])
				local gradient = button and button:FindFirstChildOfClass("UIGradient")
				if gradient then
					local colors = if other[1] == currentKind then UIKit.Colors.Orange else UIKit.Colors.Blue
					gradient.Color = ColorSequence.new(colors[1], colors[2])
				end
			end
			ShopUi.refreshShop()
		end)
	end
	grid = Instance.new("ScrollingFrame")
	grid.Name = "Grid"
	grid.BackgroundTransparency = 1
	grid.Position = UDim2.fromOffset(0, 48)
	grid.Size = UDim2.new(1, 0, 1, -48)
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.ScrollBarThickness = 8
	grid.Parent = body
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(130, 178)
	layout.CellPadding = UDim2.fromOffset(10, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = grid
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = grid
end

-- ===== Kasa paneli: içerik ve YÜZDELER açmadan önce görünür
local function buildCrates()
	local body
	cratesFrame, body = panelAt("Crates", "CRATES")
	local price = UIKit.label("Price", UDim2.new(1, 0, 0, 30), UDim2.new(0.5, 0, 0, 16), 28, body)
	price.Text = `Tank Crate: {Config.Crates.Price} Coins`
	price.TextColor3 = UIKit.GOLD
	UIKit.button("Open", "OPEN", UDim2.fromOffset(200, 54), UDim2.new(0.5, 0, 0, 62), UIKit.Colors.Green, 32, body, function()
		ShopUi.openCrate()
	end)
	local odds = UIKit.label("OddsTitle", UDim2.new(1, 0, 0, 26), UDim2.new(0.5, 0, 0, 106), 24, body)
	odds.Text = "Drop chances"
	local list = Instance.new("ScrollingFrame")
	list.Name = "Contents"
	list.BackgroundColor3 = Color3.fromRGB(40, 60, 120)
	list.BackgroundTransparency = 0.4
	list.Position = UDim2.fromOffset(0, 124)
	list.Size = UDim2.new(1, 0, 1, -124)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollBarThickness = 8
	list.Parent = body
	UIKit.corner(list, 10)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 2)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pool = Catalog.cratePool()
	local order = 0
	for index = #Config.Rarities, 1, -1 do
		local rarity = Config.Rarities[index]
		order += 1
		local heading = UIKit.label("Rarity" .. index, UDim2.new(1, -12, 0, 30), UDim2.new(), 24, list)
		heading.LayoutOrder = order
		heading.Text = `{rarity.Name}  {rarity.Weight}%`
		heading.TextColor3 = rarity.Color
		local names = {}
		for _, item in pool[index] do
			table.insert(names, item.name)
		end
		order += 1
		local items = UIKit.label("Items" .. index, UDim2.new(1, -16, 0, 22), UDim2.new(), 17, list)
		items.LayoutOrder = order
		items.Text = table.concat(names, ", ")
		items.TextWrapped = true
		items.AutomaticSize = Enum.AutomaticSize.Y
	end
	order += 1
	local note = UIKit.label("Duplicate", UDim2.new(1, -16, 0, 22), UDim2.new(), 16, list)
	note.LayoutOrder = order
	note.Text = `Duplicates turn into Coins ({Config.Rarities[1].Refund}-{Config.Rarities[#Config.Rarities].Refund})`
end

-- ===== Açılış şeridi
local function reelCard(item, parent: Instance, x: number): Frame
	local rarity = Catalog.rarity(item)
	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Size = UDim2.fromOffset(CARD_WIDTH, 150)
	frame.Position = UDim2.new(0, x, 0.5, 0)
	frame.BackgroundColor3 = Color3.fromRGB(55, 75, 140)
	frame.Parent = parent
	UIKit.corner(frame, 12)
	local border = UIKit.stroke(frame, 5, true)
	border.Color = rarity.Color
	swatch(item, frame, 88)
	local name = UIKit.label("Name", UDim2.new(1, -8, 0, 22), UDim2.new(0.5, 0, 0, 16), 18, frame)
	name.Text = item.name
	name.TextScaled = true
	local label = UIKit.label("Rarity", UDim2.new(1, -8, 0, 20), UDim2.new(0.5, 0, 1, -22), 17, frame)
	label.Text = rarity.Name
	label.TextColor3 = rarity.Color
	return frame
end

local function randomCrateItem(pool)
	local total = 0
	for _, rarity in Config.Rarities do
		total += rarity.Weight
	end
	local roll = math.random() * total
	for index, rarity in Config.Rarities do
		roll -= rarity.Weight
		if roll < 0 and #pool[index] > 0 then
			return pool[index][math.random(1, #pool[index])]
		end
	end
	return pool[1][1]
end

local function playReel(result)
	local winner = Catalog.get(result.id)
	if reelGui then
		reelGui:Destroy()
	end
	local overlay = Instance.new("ScreenGui")
	reelGui = overlay
	overlay.Name = "CrateReel"
	overlay.DisplayOrder = 20
	overlay.IgnoreGuiInset = true
	overlay.ResetOnSpawn = false
	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = UIKit.BLACK
	dim.BackgroundTransparency = 0.45
	dim.Parent = overlay
	local window = Instance.new("Frame")
	window.Name = "Window"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.45)
	window.Size = UDim2.new(0.9, 0, 0, 180)
	window.BackgroundColor3 = Color3.fromRGB(30, 40, 80)
	window.ClipsDescendants = true
	window.Parent = overlay
	UIKit.corner(window, 14)
	UIKit.stroke(window, 4, true)
	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.fromScale(1, 1)
	strip.Parent = window
	local pool = Catalog.cratePool()
	local cards = {}
	for index = 1, Config.Crates.ReelCards do
		local item = if index == Config.Crates.ResultIndex then winner else randomCrateItem(pool)
		cards[index] = reelCard(item, strip, (index - 1) * (CARD_WIDTH + CARD_GAP) + 20)
	end
	-- ortadaki sabit çubuk
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.5)
	bar.Size = UDim2.new(0, 6, 1, 0)
	bar.BackgroundColor3 = UIKit.GOLD
	bar.ZIndex = 5
	bar.Parent = window
	local resultLabel = UIKit.label("Result", UDim2.fromOffset(700, 50), UDim2.new(0.5, 0, 0.45, 130), 42, overlay)
	resultLabel.Text = ""
	-- telefonda da sığsın (sahibin ekran görüntüsü, 2026-10-24: CONTINUE ekranın altında kalıyordu): ekran ölçeği
	UIKit.autoScale(overlay)
	overlay.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- Kazanan kartın ortası çubuğa gelir (kart içinde rastgele bir noktada durur: sonuç önceden belli olmasın).
	-- Şerit konumları tasarım biriminde: pencere genişliği ekran ölçeğine bölünür
	local windowWidth = window.AbsoluteSize.X / UIKit.scaleOf(overlay)
	local winnerCenter = (Config.Crates.ResultIndex - 1) * (CARD_WIDTH + CARD_GAP) + 20 + CARD_WIDTH / 2
	local jitter = (math.random() - 0.5) * CARD_WIDTH * 0.7
	local target = windowWidth / 2 - winnerCenter + jitter
	local spin = TweenService:Create(strip, TweenInfo.new(Config.Crates.SpinSeconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(target, 0) })
	spin:Play()
	-- çubuğun altından her kart geçişinde tıkırtı (yavaşladıkça seyrekleşir)
	local lastCard = -1
	local ticker = RunService.RenderStepped:Connect(function()
		local underBar = math.floor((windowWidth / 2 - strip.Position.X.Offset - 20) / (CARD_WIDTH + CARD_GAP))
		if underBar ~= lastCard then
			lastCard = underBar
			Sfx.play("CrateTick", 0.03)
		end
	end)
	spin.Completed:Wait()
	ticker:Disconnect()

	local rarity = Catalog.rarity(winner)
	resultLabel.TextColor3 = rarity.Color
	resultLabel.Text = if result.duplicate then `Duplicate {winner.name}: +{result.refund} Coins` else `You got {winner.name}!`
	local winnerCard = cards[Config.Crates.ResultIndex]
	if result.rarity >= 4 then
		-- Legendary / Mythic: ekstra parıltı ve ses
		Sfx.play("Rare")
		local glow = winnerCard:FindFirstChildOfClass("UIStroke")
		if glow then
			TweenService:Create(glow, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 11 }):Play()
		end
		local shine = Instance.new("UIGradient")
		shine.Color = ColorSequence.new(UIKit.WHITE, rarity.Color)
		shine.Parent = winnerCard
		TweenService:Create(shine, TweenInfo.new(1.2, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Rotation = 360 }):Play()
	end
	UIKit.button("Continue", "CONTINUE", UDim2.fromOffset(220, 54), UDim2.new(0.5, 0, 0.45, 200), UIKit.Colors.Green, 30, overlay, function()
		overlay:Destroy()
		reelGui = nil
		busy = false
	end)
end

function ShopUi.openCrate()
	if busy then
		return
	end
	busy = true
	local result = request("OpenCrate")
	if not result.ok then
		busy = false
		UIKit.toast(gui, result.error or "Error")
		return
	end
	playReel(result.result)
end

function ShopUi.init(parent: Instance)
	shopRequest = ReplicatedStorage:WaitForChild(Net.FolderName):WaitForChild(Net.ShopRequest)
	gui = Instance.new("ScreenGui")
	gui.Name = "ShopUi"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 6
	buildShop()
	buildCrates()
	ShopUi.close()
	UIKit.autoScale(gui) -- küçük ekranda orantılı küçül
	gui.Parent = parent
	-- sahiplik/kuşanma değişince açık Shop yenilenir
	for _, attribute in { "Skins", "Equipped", "Coins" } do
		Players.LocalPlayer:GetAttributeChangedSignal(attribute):Connect(function()
			if shopFrame.Visible then
				ShopUi.refreshShop()
			end
		end)
	end
end

-- "Shop" ya da "Crates" açar (başka ad için false)
function ShopUi.open(name: string): boolean
	if name ~= "Shop" and name ~= "Crates" then
		return false
	end
	ShopUi.close()
	if name == "Shop" then
		ShopUi.refreshShop()
		shopFrame.Visible = true
	else
		cratesFrame.Visible = true
	end
	return true
end

function ShopUi.close()
	if shopFrame.Visible then
		Garage.preview(nil)
	end
	shopFrame.Visible = false
	cratesFrame.Visible = false
end

return ShopUi
