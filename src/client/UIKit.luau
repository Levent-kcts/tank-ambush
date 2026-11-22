-- Ortak arayüz parçaları. Üslup (sahibin beğendiği): kalın siyah kenar, FredokaOne yazı, yumuşak gradyan, oyuncaksı.
-- Düğme yazısı ayrı etikettedir: UIGradient üzerine konduğu nesnenin yazısını da boyar.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UIKit = {}

-- Düğme sesi kancası (App bağlar: Sfx.play("Click"))
UIKit.onButtonClick = nil :: (() -> ())?

UIKit.WHITE = Color3.fromRGB(255, 255, 255)
UIKit.BLACK = Color3.fromRGB(0, 0, 0)
UIKit.GOLD = Color3.fromRGB(255, 220, 80)
UIKit.RED = Color3.fromRGB(255, 100, 90)

-- Düğme renkleri (üst, alt)
UIKit.Colors = {
	Green = { Color3.fromRGB(130, 230, 90), Color3.fromRGB(60, 170, 50) },
	Blue = { Color3.fromRGB(110, 180, 255), Color3.fromRGB(50, 110, 225) },
	Red = { Color3.fromRGB(255, 110, 90), Color3.fromRGB(215, 50, 40) },
	Orange = { Color3.fromRGB(255, 190, 80), Color3.fromRGB(240, 130, 40) },
	Purple = { Color3.fromRGB(190, 140, 255), Color3.fromRGB(130, 80, 220) },
	Panel = { Color3.fromRGB(110, 170, 255), Color3.fromRGB(60, 110, 220) },
}

function UIKit.stroke(parent: Instance, thickness: number, isBorder: boolean?): UIStroke
	local line = Instance.new("UIStroke")
	line.Thickness = thickness
	line.Color = UIKit.BLACK
	if isBorder then
		line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	line.Parent = parent
	return line
end

function UIKit.gradient(parent: Instance, colors: { Color3 })
	local fill = Instance.new("UIGradient")
	fill.Rotation = 90
	fill.Color = ColorSequence.new(colors[1], colors[2])
	fill.Parent = parent
end

-- radius verilmezse tam yuvarlak
function UIKit.corner(parent: Instance, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = if radius then UDim.new(0, radius) else UDim.new(1, 0)
	corner.Parent = parent
end

-- Ortası çapalı (AnchorPoint 0.5) kenarlı yazı
function UIKit.label(name: string, size: UDim2, position: UDim2, textSize: number, parent: Instance): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Size = size
	text.Position = position
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextSize = textSize
	text.TextColor3 = UIKit.WHITE
	text.Text = ""
	text.Parent = parent
	UIKit.stroke(text, 3)
	return text
end

-- Gradyanlı, kalın kenarlı panel
function UIKit.panel(name: string, size: UDim2, position: UDim2, colors: { Color3 }, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = UIKit.WHITE
	frame.Parent = parent
	UIKit.corner(frame, 18)
	UIKit.gradient(frame, colors)
	UIKit.stroke(frame, 4, true)
	return frame
end

-- Düğme: basınca ortadan küçülür (AnchorPoint 0.5 + UIScale). Döner: düğme, yazı etiketi
function UIKit.button(name: string, text: string, size: UDim2, position: UDim2, colors: { Color3 }, textSize: number, parent: Instance, onClick: () -> ()): (TextButton, TextLabel)
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Size = size
	button.Position = position
	button.BackgroundColor3 = UIKit.WHITE
	button.AutoButtonColor = false
	button.Text = ""
	button.Parent = parent
	UIKit.corner(button, 16)
	UIKit.gradient(button, colors)
	UIKit.stroke(button, 4, true)
	local scale = Instance.new("UIScale")
	scale:SetAttribute("BaseScale", 1) -- basma animasyonunun tabanı (ekran ölçeği artık ScaleRoot'ta, burada hep 1)
	scale.Parent = button
	local caption = UIKit.label("Caption", UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), textSize, button)
	caption.Text = text
	local press = TweenInfo.new(0.08)
	local function base(): number
		return scale:GetAttribute("BaseScale") or 1
	end
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, press, { Scale = base() * 0.92 }):Play()
	end)
	local function release()
		TweenService:Create(scale, press, { Scale = base() }):Play()
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
	-- dokunmatikte parmak kayınca MouseButton1Up gelmeyebiliyor: düğme küçük kalıyordu (sahibin ekran görüntüsü, 2026-10-24)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			release()
		end
	end)
	button.Activated:Connect(function()
		release()
		if UIKit.onButtonClick then
			pcall(UIKit.onButtonClick)
		end
		onClick()
	end)
	return button, caption
end

-- Üstte küçük bildirim (ekranın ortasında yazı yok)
function UIKit.toast(gui: Instance, text: string, duration: number?)
	local parent = UIKit.root(gui)
	local old = parent:FindFirstChild("Toast")
	if old then
		old:Destroy()
	end
	local note = UIKit.label("Toast", UDim2.fromOffset(500, 36), UDim2.new(0.5, 0, 0, 40), 28, parent)
	note.Text = text
	task.delay(duration or 1.6, function()
		if note.Parent then
			local fade = TweenInfo.new(0.3)
			TweenService:Create(note, fade, { TextTransparency = 1 }):Play()
			local line = note:FindFirstChildOfClass("UIStroke")
			if line then
				TweenService:Create(line, fade, { Transparency = 1 }):Play()
			end
			task.delay(0.35, function()
				note:Destroy()
			end)
		end
	end)
end

-- Pencere: başlıklı panel + sağ üstte kapatma (X). Döner: pencere, içerik alanı (başlığın altı)
function UIKit.window(name: string, title: string, size: UDim2, parent: Instance, onClose: () -> ()): (Frame, Frame)
	local window = UIKit.panel(name, size, UDim2.fromScale(0.5, 0.5), UIKit.Colors.Panel, parent)
	local heading = UIKit.label("Title", UDim2.new(1, -100, 0, 46), UDim2.new(0.5, 0, 0, 32), 40, window)
	heading.Text = title
	local close = UIKit.button("Close", "X", UDim2.fromOffset(46, 46), UDim2.new(1, -10, 0, 10), UIKit.Colors.Red, 28, window, onClose)
	close.AnchorPoint = Vector2.new(1, 0)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(16, 64)
	body.Size = UDim2.new(1, -32, 1, -80)
	body.Parent = window
	return window, body
end

-- İlerleme çubuğu: koyu zemin + renkli dolgu. Döner: set(oran 0-1)
function UIKit.bar(name: string, size: UDim2, position: UDim2, color: Color3, parent: Instance): (number) -> ()
	local back = Instance.new("Frame")
	back.Name = name
	back.AnchorPoint = Vector2.new(0.5, 0.5)
	back.Size = size
	back.Position = position
	back.BackgroundColor3 = Color3.fromRGB(40, 44, 60)
	back.Parent = parent
	UIKit.corner(back, 8)
	UIKit.stroke(back, 3, true)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = color
	fill.Parent = back
	UIKit.corner(fill, 8)
	return function(ratio: number)
		fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
		fill.Visible = ratio > 0.001
	end
end

-- Rütbe rozeti: rütbe renginde yuvarlak etiket. Döner: set(rank) (Progression.rankOf sonucu)
function UIKit.rankBadge(size: UDim2, position: UDim2, textSize: number, parent: Instance): (any) -> ()
	local badge = Instance.new("Frame")
	badge.Name = "RankBadge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Size = size
	badge.Position = position
	badge.BackgroundColor3 = UIKit.WHITE
	badge.Parent = parent
	UIKit.corner(badge, 12)
	UIKit.stroke(badge, 3, true)
	local text = UIKit.label("Text", UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), textSize, badge)
	return function(rank)
		badge.BackgroundColor3 = rank.color
		text.Text = rank.name
	end
end

-- Ekran ölçeği: arayüz 760 px yükseklik için tasarlandı; daha küçük ekranda (küçük Studio penceresi, telefon) orantılı küçülür.
-- Ekranın BÜTÜN içeriği tasarım boyutunda tek bir köke (ScaleRoot) konur ve kök bütün olarak ölçeklenir: öğeler ARASINDAKİ
-- boşluklar da küçülür (sahibinin telefon ekran görüntüleri, 2026-10-24: öğe başına UIScale'de düğme sütunu ekrandan taşıyor,
-- alt başlık tankın üstüne biniyordu). Kök ekranı kaplar: boyutu 1/ölçek, ortada. Sonradan eklenen öğeler de köke taşınır.
-- Dokunmatik ekranda (telefon/tablet) daha küçük tasarım yüksekliği: yazı ve düğmeler parmakla rahat basılacak kadar büyük kalır
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local DESIGN_HEIGHT = if TOUCH_ONLY then 620 else 760
local MIN_SCALE = 0.42
function UIKit.autoScale(gui: ScreenGui)
	local root = Instance.new("Frame")
	root.Name = "ScaleRoot"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	local scale = Instance.new("UIScale")
	scale.Parent = root
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") then
			child.Parent = root
		end
	end
	root.Parent = gui
	gui.ChildAdded:Connect(function(child)
		if child ~= root and child:IsA("GuiObject") then
			task.defer(function()
				if child.Parent == gui then
					child.Parent = root
				end
			end)
		end
	end)
	local function update()
		local camera = workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else DESIGN_HEIGHT
		local value = math.clamp(height / DESIGN_HEIGHT, MIN_SCALE, 1)
		scale.Scale = value
		root.Size = UDim2.fromScale(1 / value, 1 / value)
	end
	update()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
end

-- Ölçek kökü (autoScale yapılmışsa), yoksa ekranın kendisi
function UIKit.root(gui: Instance): Instance
	return gui:FindFirstChild("ScaleRoot") or gui
end

-- Ekranın ölçeği (autoScale yoksa 1): AbsoluteSize'ı tasarım birimine çevirmek için
function UIKit.scaleOf(gui: Instance): number
	local root = gui:FindFirstChild("ScaleRoot")
	local scale = root and root:FindFirstChildOfClass("UIScale")
	return if scale and scale.Scale > 0 then scale.Scale else 1
end

-- Saniyeyi "0:07" biçimine çevirir
function UIKit.clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

return UIKit
