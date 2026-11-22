-- Güç kutuları (istemci görseli): labirentteki kutular döner ve süzülür, üstünde duvar arkasından da görünen "?".
-- Biri kutu alınca o noktada renkli ışık sütunu ve güç adı belirir: HERKES alanın yerini görür (sahibin tasarımı).
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PowerUps = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PowerUps"))

local PowerCrates = {}

local CRATE_SIZE = 3.4
local CRATE_HEIGHT = 2.6 -- kutu merkezinin yerden yüksekliği
local CRATE_COLOR = Color3.fromRGB(255, 196, 70)
local EDGE_COLOR = Color3.fromRGB(150, 95, 40)
local BEAM_SECONDS = 2.5

local crates = {} -- [id] = { model, x, z }
local clock = 0

local function part(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function questionMark(adornee: BasePart, text: string, color: Color3, size: number, offset: number): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "Mark"
	gui.Size = UDim2.fromOffset(size * 3, size * 1.4)
	gui.StudsOffset = Vector3.new(0, offset, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextSize = size
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Parent = label
	gui.Adornee = adornee
	gui.Parent = adornee
	return gui
end

-- Blender kasası: ReplicatedStorage.GameModels.Crate (Body açık ahşap, Frame koyu ahşap, Metal pirinç köşeler; kaynak tools/blender/crate.py)
local CRATE_COLORS = { Body = Color3.fromRGB(226, 160, 92), Frame = Color3.fromRGB(128, 76, 38), Metal = Color3.fromRGB(255, 200, 80) }

local function modelCrate(): Model?
	local folder = ReplicatedStorage:FindFirstChild("GameModels")
	local template = folder and folder:FindFirstChild("Crate")
	if not (template and template:IsA("Model")) then
		return nil
	end
	local model = template:Clone()
	local body = model:FindFirstChild("Body")
	if not (body and body:IsA("BasePart")) then
		model:Destroy()
		return nil
	end
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Color = CRATE_COLORS[item.Name] or CRATE_COLORS.Frame
			item.Material = if item.Name == "Metal" then Enum.Material.Metal else Enum.Material.SmoothPlastic
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
		end
	end
	model.PrimaryPart = body
	return model
end

local function makeCrate(x: number, z: number): Model
	local imported = modelCrate()
	if imported then
		imported.Name = "PowerCrate"
		questionMark(imported.PrimaryPart :: BasePart, "?", Color3.fromRGB(255, 240, 150), 26, 3.2)
		imported:PivotTo(CFrame.new(x, CRATE_HEIGHT, z))
		imported.Parent = workspace
		return imported
	end
	-- Yedek: kodla çizilen kasa
	local model = Instance.new("Model")
	model.Name = "PowerCrate"
	local box = part("Box", Vector3.new(CRATE_SIZE, CRATE_SIZE, CRATE_SIZE), CRATE_COLOR, Enum.Material.SmoothPlastic, model)
	-- koyu kenar bantları (oyuncak kasa görünümü)
	local outer = CRATE_SIZE + 0.12
	part("BandX", Vector3.new(outer, outer, 0.5), EDGE_COLOR, Enum.Material.SmoothPlastic, model)
	part("BandZ", Vector3.new(0.5, outer, outer), EDGE_COLOR, Enum.Material.SmoothPlastic, model)
	model.PrimaryPart = box
	questionMark(box, "?", Color3.fromRGB(255, 240, 150), 26, 3.2)
	model:PivotTo(CFrame.new(x, CRATE_HEIGHT, z))
	model.Parent = workspace
	return model
end

-- ===== Animasyon (sahibin isteği: kaba olmasın)
-- Doğuş: gökten düşer, yere değince yumuşakça zıplar, altında ışık halkası açılır.
-- Bekleme: yavaş dönme, hafif süzülme ve yalpalama, halka nefes alır, ara ara kıvılcım.
-- Alınma: kutu şişip yukarı süzülerek kaybolur, güç renginde parçacık patlar, ışık sütunu yerden yükselir.
local DROP_HEIGHT = 16
local DROP_SECONDS = 0.75
local HALO_SIZE = 6
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

-- 0..1 -> 0..1, sonda iki küçük sekme (Roblox Bounce Out ile aynı biçim)
local function bounceOut(t: number): number
	if t < 1 / 2.75 then
		return 7.5625 * t * t
	elseif t < 2 / 2.75 then
		t -= 1.5 / 2.75
		return 7.5625 * t * t + 0.75
	elseif t < 2.5 / 2.75 then
		t -= 2.25 / 2.75
		return 7.5625 * t * t + 0.9375
	end
	t -= 2.625 / 2.75
	return 7.5625 * t * t + 0.984375
end

local function sparkles(parent: BasePart, color: Color3, rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARKLE_TEXTURE
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(0.8, 1.3)
	emitter.Speed = NumberRange.new(1.5, 3)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = rate
	emitter.Parent = parent
	return emitter
end

local function setTransparency(model: Instance, value: number)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Transparency = value
		end
	end
end

local function scaleModel(model: Model, scale: number)
	pcall(function()
		model:ScaleTo(math.max(scale, 0.05))
	end)
end

local function addCrate(id, x: number, z: number)
	local model = makeCrate(x, z)
	local halo = part("CrateHalo", Vector3.new(0.2, 0.1, 0.1), CRATE_COLOR, Enum.Material.Neon, workspace)
	halo.Shape = Enum.PartType.Cylinder
	halo.CFrame = CFrame.new(x, 0.12, z) * CFrame.Angles(0, 0, math.rad(90))
	halo.Transparency = 1
	sparkles(model.PrimaryPart :: BasePart, Color3.fromRGB(255, 225, 120), 3)
	crates[id] = { model = model, halo = halo, x = x, z = z, born = clock, offset = (id % 7) * 0.9 }
	model:PivotTo(CFrame.new(x, CRATE_HEIGHT + DROP_HEIGHT, z))
end

-- Alınmadan kalkan kutu (küçülme, en eski kutu): küçülerek kaybolur
local function removeCrate(entry)
	local model, halo = entry.model, entry.halo
	local value = Instance.new("NumberValue")
	value.Value = 1
	value.Changed:Connect(function(scale)
		scaleModel(model, scale)
	end)
	TweenService:Create(value, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Value = 0 }):Play()
	TweenService:Create(halo, TweenInfo.new(0.3), { Transparency = 1, Size = Vector3.new(0.1, 0.1, 0.1) }):Play()
	task.delay(0.35, function()
		model:Destroy()
		halo:Destroy()
		value:Destroy()
	end)
end

-- Sunucunun gönderdiği tam liste: yeni kutular düşerek gelir, olmayanlar küçülerek gider
function PowerCrates.set(list)
	local seen = {}
	for _, crate in list do
		seen[crate.id] = true
		if not crates[crate.id] then
			addCrate(crate.id, crate.x, crate.z)
		end
	end
	for id, entry in crates do
		if not seen[id] then
			crates[id] = nil
			removeCrate(entry)
		end
	end
end

-- Maç bitti/çıkıldı: hepsi anında silinir
function PowerCrates.clear()
	for id, entry in crates do
		entry.model:Destroy()
		entry.halo:Destroy()
		crates[id] = nil
	end
end

-- Alınan kutu: şişip süzülerek kaybolur, güç renginde parçacıklar patlar
local function popCrate(entry, color: Color3)
	local model, halo = entry.model, entry.halo
	local body = model.PrimaryPart :: BasePart
	local burst = sparkles(body, color, 0)
	burst.Speed = NumberRange.new(8, 14)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
	burst:Emit(40)
	local start = model:GetPivot()
	local value = Instance.new("NumberValue")
	value.Changed:Connect(function(t)
		scaleModel(model, 1 + 0.6 * t)
		model:PivotTo(start * CFrame.new(0, 2.5 * t, 0) * CFrame.Angles(0, t * 2, 0))
		setTransparency(model, t)
	end)
	TweenService:Create(value, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = 1 }):Play()
	TweenService:Create(halo, TweenInfo.new(0.5), { Transparency = 1, Size = Vector3.new(0.1, HALO_SIZE * 1.8, HALO_SIZE * 1.8) }):Play()
	task.delay(1.4, function() -- parçacıklar bitsin
		model:Destroy()
		halo:Destroy()
		value:Destroy()
	end)
end

-- Alınan yerde: kutu patlar, ışık sütunu yerden yükselir, üstünde güç adı (herkes görür)
function PowerCrates.pickupFx(x: number, z: number, kind: string)
	local info = PowerUps.Info[kind] or PowerUps.Info.Speed
	for id, entry in crates do
		if (entry.x - x) ^ 2 + (entry.z - z) ^ 2 < 1 then
			crates[id] = nil -- sonraki Crates listesi bunu bir daha silmesin
			popCrate(entry, info.Color)
		end
	end
	local beam = part("PickupBeam", Vector3.new(0.5, 3.2, 3.2), info.Color, Enum.Material.Neon, workspace)
	beam.Shape = Enum.PartType.Cylinder
	beam.Transparency = 0.2
	local base = CFrame.new(x, 0, z) * CFrame.Angles(0, 0, math.rad(90))
	beam.CFrame = base * CFrame.new(0.25, 0, 0)
	local label = questionMark(beam, info.Label .. "!", info.Color, 30, 0)
	-- yerden yükselir (0.4 sn), sonra incelip söner
	local rise = TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(beam, rise, { Size = Vector3.new(40, 3.2, 3.2), CFrame = base * CFrame.new(20, 0, 0) }):Play()
	task.delay(0.4, function()
		label.StudsOffset = Vector3.new(0, 0, 0)
		local fade = TweenInfo.new(BEAM_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(beam, fade, { Transparency = 1, Size = Vector3.new(40, 0.6, 0.6) }):Play()
	end)
	task.delay(BEAM_SECONDS + 0.5, function()
		beam:Destroy()
	end)
end

-- Her karede: düşüş, süzülme, dönme, halka nabzı
function PowerCrates.update(dt: number)
	clock += dt
	for _, entry in crates do
		local age = clock - entry.born
		local t = clock + entry.offset
		local y, haloScale
		if age < DROP_SECONDS then
			local fall = bounceOut(age / DROP_SECONDS)
			y = CRATE_HEIGHT + DROP_HEIGHT * (1 - fall)
			haloScale = 0
		else
			local settle = math.min(1, (age - DROP_SECONDS) / 0.6)
			y = CRATE_HEIGHT + math.sin(t * 2) * 0.3 * settle
			haloScale = 1 - (1 - settle) ^ 3
		end
		local spin = t * 0.9
		local tilt = math.sin(t * 1.3) * math.rad(6)
		entry.model:PivotTo(CFrame.new(entry.x, y, entry.z) * CFrame.Angles(0, spin, 0) * CFrame.Angles(tilt, 0, 0))
		local pulse = HALO_SIZE * haloScale * (1 + math.sin(t * 3) * 0.06)
		entry.halo.Size = Vector3.new(0.1, math.max(pulse, 0.1), math.max(pulse, 0.1))
		entry.halo.Transparency = if haloScale <= 0 then 1 else 0.78 + math.sin(t * 3) * 0.06
	end
end

return PowerCrates
