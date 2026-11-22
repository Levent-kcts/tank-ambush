-- Maç arayüzü (İngilizce): büyük geri sayım (sıradaki duvar kapanmasına), faz yazısı, kalan tank, üstte kısa duyuru, ATEŞ düğmesi.
-- Sahibi ekranın ORTASINDA yazı istemiyor: duyurular üstte, faz yazısının altında çıkar. Maç sonu ekranı EndScreen'de.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local UIKit = require(script.Parent.UIKit)
local Sfx = require(script.Parent.Sfx)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PowerUps = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PowerUps"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Hud = {}

local gui: ScreenGui
local timerLabel: TextLabel
local phaseLabel: TextLabel
local aliveLabel: TextLabel
local powersLabel: TextLabel
local bannerLabel: TextLabel
local bannerStroke: UIStroke
local fireButton: TextButton
local fireText: TextLabel
local fireHolder: Frame
local lastTick = -1 -- son 3 saniyede her saniye tık sesi
local fireBaseSize = 130
local bannerToken = 0
local phaseEndsAt = 0
local showTimer = false
local fireState = ""
local livesRow, heatBar, heatFill = nil, nil, nil
local ownPowers = nil -- { Speed = bitiş anı?, Barrier = bitiş anı?, Ricochet = bitiş anı?, Triple = true? }

function Hud.init(parent: Instance, onFire: () -> ())
	gui = Instance.new("ScreenGui")
	gui.Name = "MatchHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	timerLabel = UIKit.label("Timer", UDim2.fromOffset(200, 80), UDim2.new(0.5, 0, 0, 50), 72, gui)
	phaseLabel = UIKit.label("Phase", UDim2.fromOffset(500, 36), UDim2.new(0.5, 0, 0, 108), 30, gui)
	aliveLabel = UIKit.label("Alive", UDim2.fromOffset(220, 30), UDim2.new(1, -120, 0, 30), 24, gui)
	-- Kendi güçlerimiz (kalan saniye): sağ üstte, kalan tank sayısının altında
	powersLabel = UIKit.label("Powers", UDim2.fromOffset(240, 80), UDim2.new(1, -130, 0, 80), 22, gui)
	powersLabel.TextYAlignment = Enum.TextYAlignment.Top
	powersLabel.RichText = true
	powersLabel.Text = ""
	bannerLabel = UIKit.label("Banner", UDim2.fromOffset(700, 50), UDim2.new(0.5, 0, 0, 156), 40, gui)
	bannerLabel.TextTransparency = 1
	bannerStroke = bannerLabel:FindFirstChildOfClass("UIStroke") :: UIStroke
	bannerStroke.Transparency = 1 -- metin saydamlaşınca kenarı da kaybolmalı (yoksa içi boş siyah yazı kalır)

	-- ATEŞ düğmesi: sağ altta büyük yuvarlak (telefon için; PC'de Boşluk)
	local holder = Instance.new("Frame")
	fireHolder = holder
	holder.Name = "FireHolder"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	-- telefonda başparmak için daha büyük
	fireBaseSize = if UserInputService.TouchEnabled then 160 else 130
	holder.Size = UDim2.fromOffset(fireBaseSize, fireBaseSize)
	holder.Position = UDim2.new(1, -110, 1, -120)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	fireButton, fireText = UIKit.button("Fire", "FIRE", UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), UIKit.Colors.Red, 30, holder, onFire)
	local round = fireButton:FindFirstChildOfClass("UICorner") :: UICorner
	round.CornerRadius = UDim.new(1, 0) -- tam yuvarlak
	local hint = UIKit.label("Hint", UDim2.fromOffset(140, 24), UDim2.new(0.5, 0, 1, 14), 18, holder)
	hint.Text = if UserInputService.TouchEnabled then "" else "[SPACE]"

	-- Namlu ısısı: alt ortada, kalplerin hemen üstünde çubuk (dolarsa tank bozulur; sahibin isteği, 2026-11-18)
	heatBar = Instance.new("Frame")
	heatBar.Name = "Heat"
	heatBar.AnchorPoint = Vector2.new(0.5, 1)
	heatBar.Size = UDim2.fromOffset(240, 22)
	heatBar.Position = UDim2.new(0.5, 0, 1, -96)
	heatBar.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
	heatBar.Parent = gui
	Instance.new("UICorner", heatBar).CornerRadius = UDim.new(1, 0)
	UIKit.stroke(heatBar, 3)
	heatFill = Instance.new("Frame")
	heatFill.Name = "Fill"
	heatFill.Size = UDim2.fromScale(0, 1)
	heatFill.BackgroundColor3 = Color3.fromRGB(120, 220, 90)
	heatFill.Parent = heatBar
	Instance.new("UICorner", heatFill).CornerRadius = UDim.new(1, 0)
	local heatText = UIKit.label("HeatText", UDim2.fromScale(1, 1.4), UDim2.fromScale(0.5, 0.5), 20, heatBar)
	heatText.Text = "HEAT"
	heatText.ZIndex = 3

	livesRow = Instance.new("Frame")
	livesRow.Name = "Lives"
	-- canlar ekranın ALT ORTASINDA, büyük (sahibin isteği, 2026-11-18)
	livesRow.AnchorPoint = Vector2.new(0.5, 1)
	livesRow.Size = UDim2.fromOffset(280, 80)
	livesRow.Position = UDim2.new(0.5, 0, 1, -8)
	livesRow.BackgroundTransparency = 1
	livesRow.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = livesRow
	for index = 1, Config.Match.Lives do
		-- Gemini'nin çizdiği oyuncak kalp (kalın koyu kenar); giden can gri kalp
		local heart = Instance.new("ImageLabel")
		heart.Name = "Life" .. index
		heart.Size = UDim2.fromOffset(76, 76)
		heart.BackgroundTransparency = 1
		heart.Image = Config.Icons.Heart
		heart.ScaleType = Enum.ScaleType.Fit
		heart.LayoutOrder = index
		heart.Parent = livesRow
	end

	UIKit.autoScale(gui) -- küçük ekranda orantılı küçül
	gui.Parent = parent
	Hud.setFireState("hidden")
	return gui
end

-- Ayarlardaki düğme boyutu (telefonda FIRE)
function Hud.setButtonScale(scale: number)
	local size = math.floor(fireBaseSize * scale)
	fireHolder.Size = UDim2.fromOffset(size, size)
end

function Hud.setVisible(visible: boolean)
	gui.Enabled = visible
end

-- "ready" (ateş edilebilir), "cooldown" (ateş edildi, donuk), "hidden" (düğme yok). Her karede çağrılabilir.
function Hud.setFireState(state: string)
	if state == fireState then
		return
	end
	fireState = state
	fireHolder.Visible = state ~= "hidden"
	if state == "broken" then
		fireText.Text = "BROKEN"
		fireText.TextSize = 22
		fireButton.BackgroundColor3 = Color3.fromRGB(120, 70, 60)
	elseif state == "cooldown" then
		fireText.Text = "WAIT"
		fireText.TextSize = 26
		fireButton.BackgroundColor3 = Color3.fromRGB(150, 150, 150)
	else
		fireText.Text = "FIRE"
		fireText.TextSize = 30
		fireButton.BackgroundColor3 = UIKit.WHITE
	end
end

-- Kalan can (kalpler); sönmüş kalp gri
function Hud.setLives(lives: number)
	for _, heart in livesRow:GetChildren() do
		if heart:IsA("ImageLabel") then
			local alive = heart.LayoutOrder <= lives
			heart.Image = if alive then Config.Icons.Heart else Config.Icons.HeartEmpty
			heart.ImageTransparency = if alive then 0 else 0.25
		end
	end
end

-- Namlu ısısı 0..1 (1 = bozuldu); yeşil -> turuncu -> kırmızı. Her karede çağrılır.
function Hud.setHeat(fraction: number)
	fraction = math.clamp(fraction, 0, 1)
	heatFill.Size = UDim2.fromScale(fraction, 1)
	heatFill.Visible = fraction > 0.02
	heatFill.BackgroundColor3 = if fraction >= 0.7 then Color3.fromRGB(255, 70, 50) elseif fraction >= 0.4 then Color3.fromRGB(255, 170, 50) else Color3.fromRGB(120, 220, 90)
end

function Hud.setPhase(text: string, endsAt: number, withTimer: boolean)
	phaseLabel.Text = text
	phaseEndsAt = endsAt
	showTimer = withTimer
	-- sayaç yokken faz yazısı en üste, sayacın yerine çıkar (hesaplaşmada labirentin üstünü kapatmasın)
	phaseLabel.Position = if withTimer then UDim2.new(0.5, 0, 0, 108) else UDim2.new(0.5, 0, 0, 40)
	bannerLabel.Position = if withTimer then UDim2.new(0.5, 0, 0, 156) else UDim2.new(0.5, 0, 0, 86)
	if not withTimer then
		timerLabel.Text = ""
	end
end

function Hud.setAlive(alive: number, total: number)
	aliveLabel.Text = if total > 0 then `Tanks left: {alive}/{total}` else ""
end

-- Güç özeti: { Speed = bitiş anı (sunucu zamanı)?, ..., Triple = true? } ya da nil. Kalan saniye her karede yenilenir.
function Hud.setPowers(powers)
	ownPowers = powers
end

local function refreshPowers()
	local lines = {}
	local now = workspace:GetServerTimeNow()
	for _, kind in { "Speed", "Barrier", "Triple", "Ricochet" } do
		local value = ownPowers and ownPowers[kind]
		if value and (value == true or value > now) then
			local info = PowerUps.Info[kind]
			local suffix = if value == true then " (next shot)" else ` ({math.ceil(value - now)}s)`
			table.insert(lines, `<font color="#{info.Color:ToHex()}">{info.Label}</font>{suffix}`)
		end
	end
	local text = table.concat(lines, "\n")
	if powersLabel.Text ~= text then
		powersLabel.Text = text
	end
end

-- Üstte kısa duyuru
function Hud.banner(text: string, color: Color3?, duration: number?)
	bannerToken += 1
	local token = bannerToken
	bannerLabel.Text = text
	bannerLabel.TextColor3 = color or UIKit.WHITE
	bannerLabel.TextTransparency = 0
	bannerStroke.Transparency = 0
	bannerLabel.TextSize = 34
	TweenService:Create(bannerLabel, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextSize = 40 }):Play()
	task.delay(duration or 1.6, function()
		if token == bannerToken then
			TweenService:Create(bannerLabel, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			TweenService:Create(bannerStroke, TweenInfo.new(0.3), { Transparency = 1 }):Play()
		end
	end)
end

-- Her karede: geri sayım ve güç süreleri
function Hud.update()
	refreshPowers()
	if not showTimer then
		return
	end
	local remaining = math.max(0, phaseEndsAt - workspace:GetServerTimeNow())
	local whole = math.ceil(remaining)
	timerLabel.Text = tostring(whole)
	if whole <= 3 and whole >= 1 and whole ~= lastTick then
		Sfx.play("Tick")
	end
	lastTick = whole
	timerLabel.TextColor3 = if remaining <= 3 then Color3.fromRGB(255, 110, 90) else UIKit.WHITE
end

return Hud
