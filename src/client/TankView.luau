-- Oyuncak tank: Blender modeli (GameModels.Tank) boyanır; model yoksa kodla çizilir. Boya ve desen skin'den gelir.
-- Tanklar SADECE istemcide çizilir: sunucu rakip konumu göndermediği sürece rakip ekranda yoktur.
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ExplosionFx = require(script.Parent.ExplosionFx)
local Sfx = require(script.Parent.Sfx)
local TankMotifs = require(script.Parent.TankMotifs)

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TankView = {}
TankView.__index = TankView

local TRACK_COLOR = Color3.fromRGB(60, 62, 70)
local BARREL_COLOR = Color3.fromRGB(70, 72, 80)

local function addPart(model: Model, name: string, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function tagLabel(name: string, size: UDim2, position: UDim2, textSize: number, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextSize = textSize
	label.TextColor3 = color
	label.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	return label
end

-- Yuva işaret renkleri: genel bakışta (izleme, hesaplaşma) tankın üstünde sadece numaralı renkli rozet çıkar,
-- ad ve rütbe sol üstteki listede aynı renk/numarayla yazar (sahibin isteği: isimler tankları kapatmasın)
TankView.SLOT_COLORS = {
	Color3.fromRGB(255, 95, 85),
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(120, 220, 90),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(200, 120, 255),
	Color3.fromRGB(255, 150, 210),
}

function TankView.slotColor(slot: number): Color3
	return TankView.SLOT_COLORS[(slot - 1) % #TankView.SLOT_COLORS + 1]
end

-- Numaralı yuvarlak rozet (etikette ve listede aynısı)
function TankView.slotBadge(slot: number, size: number, parent: Instance): Frame
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.Size = UDim2.fromOffset(size, size)
	badge.BackgroundColor3 = TankView.slotColor(slot)
	badge.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = badge
	local border = Instance.new("UIStroke")
	border.Thickness = 2.5
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Parent = badge
	local number = tagLabel("Number", UDim2.fromScale(1, 1), UDim2.new(), math.floor(size * 0.62), Color3.fromRGB(255, 255, 255), badge)
	number.Text = tostring(slot)
	return badge
end

-- Etiket: üstte rütbe (rütbe renginde, küçük), altta ad. rank: { name, color } ya da nil.
-- slot verilirse kısa biçim için numaralı rozet de kurulur (setCompactTag ile açılır).
local function nameTag(body: BasePart, text: string, isLocal: boolean, rank, slot: number?)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(240, 46) -- piksel boyutlu: yakınlaşınca ekranı kaplamaz (20 karakterlik ad sığar)
	gui.StudsOffset = Vector3.new(0, 4.6, 0)
	gui.MaxDistance = 400 -- büyük haritada genel bakış kamerası uzak
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true -- duvarların arkasında kalmasın (gizli fazda rakip tank zaten çizilmez: bilgi sızmaz)
	if rank then
		local rankLabel = tagLabel("Rank", UDim2.new(1, 0, 0, 18), UDim2.new(), 16, rank.color, gui)
		rankLabel.Text = rank.name
	end
	local label = tagLabel("Name", UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 18), 20, Color3.fromRGB(255, 255, 255), gui)
	label.Text = if isLocal then "YOU" else text
	if isLocal then
		label.TextColor3 = Color3.fromRGB(255, 230, 90)
	end
	if slot then
		-- küçük ve etiketin üst kenarında (dışına taşarsa BillboardGui keser): genel bakışta tankın üstünü kapatmasın (sahibinin isteği)
		local badge = TankView.slotBadge(slot, 18, gui)
		badge.AnchorPoint = Vector2.new(0.5, 0)
		badge.Position = UDim2.fromScale(0.5, 0)
		badge.Visible = false
	end
	gui.Parent = body
	return gui
end

-- Tank biçimi: HERKESTE AYNI (gövde skin'i yok). Ölçüler stud cinsinden.
local SHAPE = { body = Vector3.new(4.2, 1.5, 5.2), track = 1.3, trackLen = 6, turret = 3.1, barrelLen = 3.4, barrel = 0.8 }

-- Boya deseni: gövde ÜSTÜNE ince (0.1) parçalar, yüzeyden 0.06 yukarıda (z-fighting olmasın)
local function addPattern(model: Model, paint, size: Vector3, top: number)
	local accent = paint.accent
	local y = top + 0.11
	if paint.pattern == "stripe" then
		for _, x in { -size.X * 0.22, size.X * 0.22 } do
			addPart(model, "Stripe", Enum.PartType.Block, Vector3.new(size.X * 0.14, 0.1, size.Z * 0.96), CFrame.new(x, y, 0), accent)
		end
	elseif paint.pattern == "camo" then
		for index, spot in { { -0.25, -0.3, 0.32 }, { 0.22, 0.05, 0.28 }, { -0.1, 0.32, 0.24 }, { 0.28, -0.36, 0.2 } } do
			addPart(model, "Camo" .. index, Enum.PartType.Block, Vector3.new(size.X * spot[3], 0.1, size.Z * spot[3] * 0.9), CFrame.new(size.X * spot[1], y, size.Z * spot[2]) * CFrame.Angles(0, index, 0), accent)
		end
	elseif paint.pattern == "dots" then
		for index, spot in { { -0.3, -0.35 }, { 0.3, -0.35 }, { 0, -0.05 }, { -0.3, 0.3 }, { 0.3, 0.3 } } do
			-- silindir X ekseni boyunca: Z etrafında 90° ile yukarı bakan disk
			addPart(model, "Dot" .. index, Enum.PartType.Cylinder, Vector3.new(0.1, 0.8, 0.8), CFrame.new(size.X * spot[1], y, size.Z * spot[2]) * CFrame.Angles(0, 0, math.rad(90)), accent)
		end
	elseif paint.pattern == "neon" then
		addPart(model, "Glow", Enum.PartType.Block, Vector3.new(size.X + 0.12, 0.25, size.Z + 0.12), CFrame.new(0, top - size.Y * 0.35, 0), accent, Enum.Material.Neon)
	end
end

-- Blender modeli: ReplicatedStorage.GameModels.Tank (place'te kayıtlı, Rojo ağacında değil). Pivot orijinde, ileri -Z.
-- Parçalar: Body, Turret, Hatch (boyanır), Barrel, TrackL, TrackR (koyu sabit).
local MODEL_PARTS = { "Body", "Turret", "Hatch", "Barrel", "TrackL", "TrackR" }

local function modelTemplate(): Model?
	local folder = ReplicatedStorage:FindFirstChild("GameModels")
	local template = folder and folder:FindFirstChild("Tank")
	return if template and template:IsA("Model") then template else nil
end

-- Klonu boyar; parça eksikse nil döner (yedek çizime düşülür)
local function paintModel(model: Model, paint, turretColor: Color3, material: Enum.Material?): BasePart?
	local colors = { Body = paint.main, Turret = turretColor, Hatch = paint.accent, Barrel = BARREL_COLOR, TrackL = TRACK_COLOR, TrackR = TRACK_COLOR }
	for _, partName in MODEL_PARTS do
		local part = model:FindFirstChild(partName)
		if not (part and part:IsA("BasePart")) then
			return nil
		end
		part.Color = colors[partName]
		part.Material = if material and (partName == "Body" or partName == "Turret" or partName == "Hatch") then material else Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
	return model:FindFirstChild("Body") :: BasePart
end

-- appearance: Catalog.appearance(...) ({ Paint, Trail, Explosion } öğeleri)
-- isLocal: kendi tankımız mı, hideTag: isim etiketi olmasın (garaj), rank: etiketteki rütbe ({name, color})
function TankView.new(name: string, appearance, isLocal: boolean, hideTag: boolean?, rank: any?, slot: number?)
	local self = setmetatable({}, TankView)
	local paint, shape = appearance.Paint, SHAPE
	local material = if paint.material then (Enum.Material :: any)[paint.material] else nil
	local turretColor = if paint.pattern == "solid" then paint.accent else paint.main
	local size = shape.body
	local bodyY = 0.8 + size.Y / 2
	local top = bodyY + size.Y / 2
	local model, body
	local template = modelTemplate()
	if template then
		model = template:Clone()
		body = paintModel(model, paint, turretColor, material)
	end
	if not body then
		-- Yedek: kodla çizilen tank (model yoksa ya da eksikse). Parçalar orijin etrafında, ileri yön -Z.
		if model then
			model:Destroy()
		end
		model = Instance.new("Model")
		body = addPart(model, "Body", Enum.PartType.Block, size, CFrame.new(0, bodyY, 0), paint.main, material)
		local trackX = size.X / 2 + shape.track / 2 - 0.15
		addPart(model, "TrackL", Enum.PartType.Block, Vector3.new(shape.track, 1.5, shape.trackLen), CFrame.new(-trackX, 0.85, 0), TRACK_COLOR)
		addPart(model, "TrackR", Enum.PartType.Block, Vector3.new(shape.track, 1.5, shape.trackLen), CFrame.new(trackX, 0.85, 0), TRACK_COLOR)
		local turretY = top + shape.turret * 0.18
		addPart(model, "Turret", Enum.PartType.Ball, Vector3.new(shape.turret, shape.turret, shape.turret), CFrame.new(0, turretY, 0.3), turretColor, material)
		-- Silindir X ekseni boyunca uzanır: Y etrafında 90° döndürüp ileri (-Z) bakar
		local barrelY = turretY + 0.1
		local front = shape.turret / 2 - 0.2
		addPart(model, "Barrel", Enum.PartType.Cylinder, Vector3.new(shape.barrelLen, shape.barrel, shape.barrel), CFrame.new(0, barrelY, -front - shape.barrelLen / 2 + 0.3) * CFrame.Angles(0, math.rad(90), 0), BARREL_COLOR)
		addPart(model, "Muzzle", Enum.PartType.Cylinder, Vector3.new(0.5, shape.barrel * 1.3, shape.barrel * 1.3), CFrame.new(0, barrelY, -front - shape.barrelLen + 0.3) * CFrame.Angles(0, math.rad(90), 0), BARREL_COLOR)
	end
	model.Name = "Tank_" .. name
	addPattern(model, paint, size, top)
	TankMotifs.apply(model, paint) -- adına uygun süs (üzüm, bulut, yıldız...)
	-- Pivot paletlerin altı (orijin): PrimaryPart VERİLMEZ, verilirse PivotTo gövdenin ortasını yere koyar ve tank gömülür
	model.PrimaryPart = nil
	model.WorldPivot = CFrame.new()
	if not hideTag then
		self.tag = nameTag(body, name, isLocal, rank, slot)
	end
	self.model = model
	self.body = body
	self.appearance = appearance
	self.visible = false
	self.alive = true
	return self
end

function TankView:setPose(x: number, z: number, heading: number)
	self.x, self.z, self.h = x, z, heading
	local pose = CFrame.new(x, 0, z) * CFrame.Angles(0, heading, 0)
	if self.shakeUntil and os.clock() < self.shakeUntil then
		-- bozuk tank sarsılır (kısa aralıklı sarsıntı, sönerek)
		local left = (self.shakeUntil - os.clock()) / self.shakeLength
		local power = 0.35 * math.min(1, left * 3)
		pose = pose * CFrame.new((math.random() - 0.5) * power, math.random() * power * 0.4, (math.random() - 0.5) * power) * CFrame.Angles(0, (math.random() - 0.5) * power * 0.25, (math.random() - 0.5) * power * 0.2)
	end
	self.model:PivotTo(pose)
end

-- Aşırı ısınma (stun): tank sarsılır, kararıp kızarır, siyah duman ve kıvılcım çıkarır; seconds sonra kendiliğinden düzelir
function TankView:breakDown(seconds: number)
	if not self.alive or seconds <= 0 then
		return
	end
	self:_endBreakDown()
	self.shakeLength = seconds
	self.shakeUntil = os.clock() + seconds
	local smokePoint = Instance.new("Attachment")
	smokePoint.Name = "Overheat"
	smokePoint.Parent = self.body
	smokePoint.WorldPosition = self.model:GetPivot().Position + Vector3.new(0, 3.2, 0)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(70, 70, 75), Color3.fromRGB(25, 25, 28))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 6) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(1, 1.6)
	smoke.Rate = 40
	smoke.Speed = NumberRange.new(4, 7)
	smoke.SpreadAngle = Vector2.new(18, 18)
	smoke.RotSpeed = NumberRange.new(-60, 60)
	smoke.Parent = smokePoint
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 120, 40))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.25, 0.5)
	sparks.Rate = 50
	sparks.Speed = NumberRange.new(10, 18)
	sparks.SpreadAngle = Vector2.new(80, 80)
	sparks.Acceleration = Vector3.new(0, -40, 0)
	sparks.Parent = smokePoint
	-- gövde kızarır (sıcak metal), sonra eski rengine döner
	local tint = {}
	for _, part in self.model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Barrier" then
			tint[part] = part.Color
			part.Color = part.Color:Lerp(Color3.fromRGB(255, 70, 30), 0.45)
		end
	end
	self.tint = tint
	self.smoke = smokePoint
	Sfx.play("Overheat", 0.1)
	Sfx.play("Spark", 0.1)
	self.shakeConnection = RunService.Heartbeat:Connect(function()
		if os.clock() >= (self.shakeUntil or 0) then
			self:_endBreakDown()
		end
		if self.x then
			self:setPose(self.x, self.z, self.h)
		end
	end)
end

function TankView:_endBreakDown()
	if self.shakeConnection then
		self.shakeConnection:Disconnect()
		self.shakeConnection = nil
	end
	self.shakeUntil = nil
	if self.smoke then
		self.smoke:Destroy()
		self.smoke = nil
	end
	if self.tint and self.alive then
		for part, color in self.tint do
			part.Color = color
		end
	end
	self.tint = nil
end

-- Enkazlar (vurulan tankın vurulduğu yerde kalan yanık tank; sahibin isteği, 2026-11-18: vurduğun belli olsun)
local wrecks: { Model } = {}

local WRECK_COLOR = Color3.fromRGB(42, 40, 40)

-- Tankın kopyası kararmış, hafif yana yatmış ve gömülmüş olarak (x, z, h)'de kalır, ince duman tüter;
-- Config.Match.WreckSeconds sonra söner. Herkeste aynı (konum Shot ile herkese gitti), yeni yeri ele vermez.
function TankView:leaveWreck(x: number, z: number, h: number)
	local wreck = self.model:Clone()
	wreck.Name = "Wreck"
	for _, item in wreck:GetDescendants() do
		if item:IsA("BillboardGui") or item:IsA("ParticleEmitter") or item:IsA("Attachment") or item:IsA("Sound") or item.Name == "Barrier" then
			item:Destroy()
		end
	end
	local parts = {}
	for _, part in wreck:GetDescendants() do
		if part:IsA("BasePart") then
			part.Color = part.Color:Lerp(WRECK_COLOR, 0.85)
			part.Material = Enum.Material.SmoothPlastic
			part.Transparency = 0
			part.Reflectance = 0
			if part:IsA("MeshPart") then
				part.TextureID = ""
			end
			table.insert(parts, part)
		end
	end
	for _, decal in wreck:GetDescendants() do
		if decal:IsA("Decal") or decal:IsA("Texture") then
			decal.Color3 = WRECK_COLOR
		end
	end
	-- yana yatmış, biraz gömülmüş: "patlamış" görünsün
	local tilt = CFrame.Angles(math.rad(math.random(-8, 8)), 0, math.rad(if math.random() < 0.5 then -12 else 12))
	wreck:PivotTo(CFrame.new(x, -0.35, z) * CFrame.Angles(0, h, 0) * tilt)
	local body = wreck:FindFirstChild(self.body and self.body.Name or "Body", true) :: BasePart?
	body = body or parts[1]
	if body then
		local point = Instance.new("Attachment")
		point.Parent = body
		point.WorldPosition = Vector3.new(x, 2.6, z)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(80, 80, 85), Color3.fromRGB(40, 40, 44))
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		smoke.Lifetime = NumberRange.new(1.2, 2)
		smoke.Rate = 12
		smoke.Speed = NumberRange.new(2.5, 4.5)
		smoke.SpreadAngle = Vector2.new(15, 15)
		smoke.RotSpeed = NumberRange.new(-40, 40)
		smoke.Parent = point
		local embers = Instance.new("ParticleEmitter")
		embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		embers.Color = ColorSequence.new(Color3.fromRGB(255, 160, 60))
		embers.LightEmission = 1
		embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		embers.Lifetime = NumberRange.new(0.4, 0.8)
		embers.Rate = 6
		embers.Speed = NumberRange.new(2, 5)
		embers.SpreadAngle = Vector2.new(40, 40)
		embers.Parent = point
	end
	wreck.Parent = workspace
	table.insert(wrecks, wreck)
	local seconds = Config.Match.WreckSeconds
	task.delay(math.max(0, seconds - 1.2), function()
		if wreck.Parent == nil then
			return
		end
		for _, emitter in wreck:GetDescendants() do
			if emitter:IsA("ParticleEmitter") then
				emitter.Enabled = false
			end
		end
		local fade = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		for _, part in parts do
			TweenService:Create(part, fade, { Transparency = 1 }):Play()
		end
		task.delay(1.3, function()
			local index = table.find(wrecks, wreck)
			if index then
				table.remove(wrecks, index)
			end
			wreck:Destroy()
		end)
	end)
	return wreck
end

-- Maç bitti / menüye dönüldü: kalan enkazlar silinir
function TankView.clearWrecks()
	for _, wreck in wrecks do
		wreck:Destroy()
	end
	table.clear(wrecks)
end

-- Can kaybı (elenmeden): vurulduğu yerde patlama ve enkaz; tank sağ kalır (yeni yeri gizli)
function TankView:hurt(x: number, z: number, h: number?)
	ExplosionFx.play(Vector3.new(x, 2, z), self.appearance.Explosion)
	Sfx.play("Explosion", 0.1)
	self:leaveWreck(x, z, h or self.h or 0)
end

function TankView:setVisible(visible: boolean)
	if self.visible == visible then
		return
	end
	self.visible = visible
	self.model.Parent = if visible then workspace else nil
end

-- Hayalet (izlerken gizli fazdaki rakip): hafif saydam
local GHOST_TRANSPARENCY = 0.6
-- Saydamlık 0 (tam görünür) .. 1 (görünmez); ateşten sonra kaybolurken kademeli (sahibin isteği, 2026-10-24)
function TankView:setTransparency(value: number)
	value = math.clamp(math.floor(value * 20 + 0.5) / 20, 0, 1) -- 0.05 adım: her karede bütün parçaları gereksiz yere yazmasın
	if self.transparency == value or not self.alive then
		return
	end
	self.transparency = value
	self.ghost = value >= GHOST_TRANSPARENCY
	for _, part in self.model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Barrier" then -- kalkan balonu kendi saydamlığında kalır
			part.Transparency = value
		elseif part:IsA("ParticleEmitter") then
			part.Enabled = value < GHOST_TRANSPARENCY -- Mythic parıltısı görünmeyen tankı ele vermesin
		end
	end
end

function TankView:setGhost(ghost: boolean)
	self:setTransparency(if ghost then GHOST_TRANSPARENCY else 0)
end

-- Kısa etiket (genel bakış): ad ve rütbe gizlenir, sadece numaralı rozet kalır
function TankView:setCompactTag(compact: boolean)
	local tag = self.tag
	if not tag or self.compact == compact then
		return
	end
	self.compact = compact
	for _, child in tag:GetChildren() do
		if child:IsA("GuiObject") then
			child.Visible = if child.Name == "Badge" then compact else not compact
		end
	end
end

-- Kalkan (Barrier gücü): tankın çevresinde saydam mavi balon. Rakipte sadece hesaplaşmada açılır.
function TankView:setBarrier(on: boolean)
	local bubble = self.model:FindFirstChild("Barrier")
	if on and not bubble then
		local shield = addPart(self.model, "Barrier", Enum.PartType.Ball, Vector3.new(8.5, 8.5, 8.5), self.model:GetPivot() * CFrame.new(0, 2, 0), Color3.fromRGB(90, 200, 255), Enum.Material.ForceField)
		shield.Transparency = 0.2
	elseif not on and bubble then
		bubble:Destroy()
	end
end

-- Kalkan bir mermiyi durdurup kırıldı: balon şişip söner
function TankView:breakBarrier()
	local bubble = self.model:FindFirstChild("Barrier") :: BasePart?
	if not bubble then
		return
	end
	bubble.Name = "BrokenBarrier"
	local pop = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(bubble, pop, { Size = bubble.Size * 1.5, Transparency = 1 }):Play()
	task.delay(0.4, function()
		bubble:Destroy()
	end)
end

-- Namlunun ucu (mermi buradan çıkar)
function TankView.muzzleOffset(): number
	return 4.3
end

-- Vurulma: tankın patlama skin'i oynar, tank kararır ve kaybolur
function TankView:explode()
	if not self.alive then
		return
	end
	self:_endBreakDown()
	self.alive = false
	local center = self.model:GetPivot().Position + Vector3.new(0, 2, 0)
	ExplosionFx.play(center, self.appearance.Explosion)
	Sfx.play("Explosion", 0.1)
	-- elenen tank da vurulduğu yerde enkaz bırakır; asıl model gizlenir
	local pivot = self.model:GetPivot()
	local _, heading, _ = pivot:ToOrientation()
	self:leaveWreck(pivot.Position.X, pivot.Position.Z, self.h or heading)
	self.model.Parent = nil
	self.visible = false
end

function TankView:destroy()
	self:_endBreakDown()
	self.model:Destroy()
end

return TankView
