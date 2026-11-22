-- Boya süsleri (sahibin isteği, 2026-10-24: skinler çok sadeydi): her boyanın ADINA uygun süs (Catalog Paint.motif).
-- Grape -> üzüm salkımları, Sky Camo -> bulutlar, Galaxy -> yıldızlar ve gezegen, Sunny -> güneş, Ocean -> dalgalar,
-- Diamond (Mythic) -> kristal tanka dönüşür (kristal taç, köşe kristalleri, parlak kenarlar, parıltı) ...
-- Süsler tankın en çok görünen yerlerine konur: kubbe (taret), arka plaka (takip kamerası arkadan bakar) ve ön güverte.
-- Ölçüler Blender modeline göre (GameModels.Tank): gövde 4.2x1.5x5.2 merkezi (0, 1.55, 0); kubbe merkezi (0, 2.45, 0.3),
-- yarıçap 1.55 (yatay) / 1.21 (dikey); namlu önde (-Z). Parçalar çarpışmaz, gölge düşürmez, sadece görünür.
local TankMotifs = {}

local DOME = Vector3.new(0, 2.45, 0.3)
local RX, RY, RZ = 1.55, 1.21, 1.55
local BACK_Z = 2.63 -- arka plaka yüzeyi (gövde 2.6) biraz önünde
local BACK_Y = 1.6
local TOP_Y = 2.33 -- güverte (gövde üstü 2.3)
local THIN = 0.06
local TAU = math.pi * 2

local WHITE = Color3.fromRGB(255, 255, 255)

type Ctx = { model: Model, paint: any }

local function make(ctx: Ctx, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local part = Instance.new("Part")
	part.Name = "Motif"
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = ctx.model
	return part
end

-- Kubbe yüzeyinde bir nokta: theta 0 = arka (+Z), pi = ön (namlu); phi 0 = taban, pi/2 = tepe.
-- Dönen CFrame'in -Z'si (LookVector) dışarı bakar: ince bloklar yüzeye yatar.
local function dome(theta: number, phi: number, lift: number?): CFrame
	local dir = Vector3.new(math.sin(theta) * math.cos(phi), math.sin(phi), math.cos(theta) * math.cos(phi))
	local position = DOME + Vector3.new(dir.X * RX, dir.Y * RY, dir.Z * RZ)
	local nx, ny, nz = dir.X / RX, dir.Y / RY, dir.Z / RZ
	local length = math.sqrt(nx * nx + ny * ny + nz * nz)
	local normal = Vector3.new(nx / length, ny / length, nz / length)
	position += normal * (lift or 0)
	local up = if math.abs(normal.Y) > 0.95 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0)
	return CFrame.lookAt(position, position + normal, up)
end

-- Arka plakada bir nokta (yüz +Z'ye bakar)
local function back(x: number, y: number): CFrame
	return CFrame.lookAt(Vector3.new(x, y, BACK_Z), Vector3.new(x, y, BACK_Z + 1))
end

-- Ön güvertede bir nokta (yüz yukarı bakar)
local function deck(x: number, z: number): CFrame
	local position = Vector3.new(x, TOP_Y, z)
	return CFrame.lookAt(position, position + Vector3.new(0, 1, 0), Vector3.new(0, 0, 1))
end

-- Yüzeye yapışık düz disk (silindir ekseni yüzey normaline çevrilir)
local function disc(ctx: Ctx, frame: CFrame, diameter: number, color: Color3, material: Enum.Material?, transparency: number?)
	return make(ctx, Enum.PartType.Cylinder, Vector3.new(THIN, diameter, diameter), frame * CFrame.Angles(0, math.rad(90), 0), color, material, transparency)
end

-- Yüzeye yatık ince dikdörtgen (rotation: yüzey düzleminde dönüş)
local function flat(ctx: Ctx, frame: CFrame, width: number, height: number, color: Color3, rotation: number?, material: Enum.Material?)
	return make(ctx, Enum.PartType.Block, Vector3.new(width, height, THIN), frame * CFrame.Angles(0, 0, rotation or 0), color, material)
end

-- Top ya da basık elipsoit: Roblox'ta Ball parçası hep en küçük ölçüye göre tam küre olur (bulutlar, dalgalar nokta gibi
-- kalıyordu); eşit olmayan ölçüde blok + küre ağı (SpecialMesh Sphere) kullanılır, her eksende ayrı uzar
local function ball(ctx: Ctx, frame: CFrame, size: Vector3, color: Color3, material: Enum.Material?, transparency: number?)
	if size.X == size.Y and size.Y == size.Z then
		return make(ctx, Enum.PartType.Ball, size, frame, color, material, transparency)
	end
	local part = make(ctx, Enum.PartType.Block, size, frame, color, material, transparency)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- Yıldız: ortadan çıkan kollar (5 kollu) ve göbek
local function star(ctx: Ctx, frame: CFrame, size: number, color: Color3, material: Enum.Material?, arms: number?)
	local count = arms or 5
	for index = 0, count - 1 do
		local angle = index * TAU / count
		flat(ctx, frame * CFrame.Angles(0, 0, angle) * CFrame.new(0, size * 0.3, 0), size * 0.22, size * 0.6, color, 0, material)
	end
	disc(ctx, frame * CFrame.new(0, 0, -0.01), size * 0.35, color, material)
end

-- Kubbenin çevresine (namlu önü hariç) eşit aralıkla dağıtılan noktalar
local function aroundDome(count: number, _phi: number, offset: number?): { number }
	local list = {}
	for index = 0, count - 1 do
		local theta = (offset or 0) + index * TAU / count
		local fromFront = math.abs(((theta - math.pi) + math.pi) % TAU - math.pi)
		if fromFront > 0.7 then -- namlunun dibine süs koyma
			table.insert(list, theta)
		end
	end
	return list
end

local motifs = {}

function motifs.star(ctx: Ctx)
	star(ctx, back(0, BACK_Y), 0.9, WHITE)
	for _, theta in { 1.35, -1.35 } do
		star(ctx, dome(theta, 0.45, 0.02), 0.75, WHITE)
	end
end

function motifs.waves(ctx: Ctx)
	local foam, light = WHITE, Color3.fromRGB(170, 225, 255)
	-- köpüklü dalga sırtları: kubbede iki halka, arka plakada iki sıra
	for row, phi in { 0.2, 0.6 } do
		for _, theta in aroundDome(11, phi, row * 0.25) do
			ball(ctx, dome(theta, phi, 0.03), Vector3.new(0.8, 0.42, 0.22), if row == 1 then foam else light)
		end
	end
	for row = 0, 1 do
		for index = -2, 2 do
			ball(ctx, back(index * 0.62 + row * 0.3, BACK_Y + 0.25 - row * 0.45), Vector3.new(0.7, 0.36, 0.2), if row == 0 then foam else light)
		end
	end
end

local function limeSlice(ctx: Ctx, frame: CFrame, size: number)
	disc(ctx, frame, size, Color3.fromRGB(70, 160, 50))
	disc(ctx, frame * CFrame.new(0, 0, -0.012), size * 0.82, Color3.fromRGB(205, 245, 140))
	for index = 0, 5 do
		flat(ctx, frame * CFrame.new(0, 0, -0.024) * CFrame.Angles(0, 0, index * TAU / 6) * CFrame.new(0, size * 0.2, 0), 0.05, size * 0.38, WHITE)
	end
end

function motifs.lime(ctx: Ctx)
	for _, x in { -0.75, 0.75 } do
		limeSlice(ctx, back(x, BACK_Y), 0.75)
	end
	for _, theta in { 0, 1.4, -1.4 } do
		limeSlice(ctx, dome(theta, 0.5, 0.02), 0.7)
	end
end

local function sun(ctx: Ctx, frame: CFrame, size: number)
	local core, ray = Color3.fromRGB(255, 140, 30), Color3.fromRGB(255, 235, 120)
	for index = 0, 7 do
		flat(ctx, frame * CFrame.Angles(0, 0, index * TAU / 8) * CFrame.new(0, size * 0.55, 0), size * 0.14, size * 0.4, ray)
	end
	disc(ctx, frame * CFrame.new(0, 0, -0.012), size * 0.7, core)
end

function motifs.sun(ctx: Ctx)
	sun(ctx, back(0, BACK_Y), 0.9)
	sun(ctx, dome(0, 1.25, 0.02), 0.9)
	for _, theta in { 1.4, -1.4 } do
		sun(ctx, dome(theta, 0.4, 0.02), 0.6)
	end
end

local function grapes(ctx: Ctx, frame: CFrame, scale: number)
	local dark, light = Color3.fromRGB(95, 40, 150), Color3.fromRGB(150, 85, 215)
	local r = 0.26 * scale
	local rows = { { -1, 0, 1 }, { -0.5, 0.5 }, { 0 } }
	for row, xs in rows do
		for index, x in xs do
			local color = if (row + index) % 2 == 0 then dark else light
			ball(ctx, frame * CFrame.new(x * r * 1.6, -(row - 1) * r * 1.45, -r * 0.3), Vector3.new(r * 2, r * 2, r * 1.4), color)
		end
	end
	local topY = r * 1.45 + r
	make(ctx, Enum.PartType.Block, Vector3.new(0.06 * scale, 0.3 * scale, 0.06), frame * CFrame.new(0, topY + 0.1 * scale, -0.04), Color3.fromRGB(110, 70, 40))
	ball(ctx, frame * CFrame.new(0.22 * scale, topY + 0.12 * scale, -0.04) * CFrame.Angles(0, 0, math.rad(-30)), Vector3.new(0.5 * scale, 0.26 * scale, 0.06), Color3.fromRGB(80, 170, 60))
end

function motifs.grapes(ctx: Ctx)
	for _, x in { -0.75, 0.75 } do
		grapes(ctx, back(x, BACK_Y - 0.05), 0.8)
	end
	for _, theta in { 0, 1.45, -1.45 } do
		grapes(ctx, dome(theta, 0.42, 0.02), 0.85)
	end
	grapes(ctx, dome(0, 1.15, 0.02), 0.75)
end

function motifs.bubbles(ctx: Ctx)
	local pink, white = Color3.fromRGB(255, 160, 210), WHITE
	local random = Random.new(7)
	for _, theta in aroundDome(9, 0.35) do
		local size = 0.35 + random:NextNumber() * 0.35
		ball(ctx, dome(theta, 0.3 + random:NextNumber() * 0.7, -size * 0.15), Vector3.new(size, size, size), if random:NextNumber() < 0.5 then pink else white, nil, 0.25)
	end
	ball(ctx, deck(1.2, -1.75) * CFrame.new(0, 0, -0.45), Vector3.new(0.95, 0.95, 0.95), pink, nil, 0.2)
	for index = 0, 4 do
		ball(ctx, back(-1.2 + index * 0.6, BACK_Y + (index % 2) * 0.25), Vector3.new(0.4, 0.4, 0.2), if index % 2 == 0 then pink else white, nil, 0.2)
	end
end

local function snowflake(ctx: Ctx, frame: CFrame, size: number)
	local ice = Color3.fromRGB(175, 225, 255)
	for index = 0, 2 do
		flat(ctx, frame, 0.06, size, ice, index * math.pi / 3)
	end
end

function motifs.snow(ctx: Ctx)
	-- kubbenin tepesinde kar örtüsü ve kenarından sarkan damlalar
	ball(ctx, CFrame.new(DOME + Vector3.new(0, RY - 0.12, 0)), Vector3.new(2.5, 0.55, 2.5), WHITE)
	for _, theta in aroundDome(8, 0.9, 0.3) do
		ball(ctx, dome(theta, 0.95, 0.02), Vector3.new(0.35, 0.5, 0.2), WHITE)
	end
	for _, x in { -1, 0, 1 } do
		snowflake(ctx, back(x * 0.75, BACK_Y), 0.6)
	end
	for _, theta in { 1.4, -1.4 } do
		snowflake(ctx, dome(theta, 0.35, 0.02), 0.55)
	end
end

function motifs.tiger(ctx: Ctx)
	local black = Color3.fromRGB(40, 35, 35)
	for _, theta in aroundDome(10, 0.5) do
		flat(ctx, dome(theta, 0.5, 0.01), 0.18, 1.0, black, 0.25)
	end
	for index = -2, 2 do
		flat(ctx, back(index * 0.65, BACK_Y), 0.16, 0.75, black, 0.4)
	end
end

local function cloud(ctx: Ctx, frame: CFrame, scale: number)
	for _, puff in { { -0.3, 0, 0.5 }, { 0.3, 0, 0.5 }, { 0, 0.18, 0.62 } } do
		ball(ctx, frame * CFrame.new(puff[1] * scale, puff[2] * scale, -0.05), Vector3.new(puff[3] * scale, puff[3] * scale * 0.8, 0.25), WHITE)
	end
end

function motifs.clouds(ctx: Ctx)
	for _, x in { -0.8, 0.8 } do
		cloud(ctx, back(x, BACK_Y), 1.3)
	end
	for _, theta in { 0.3, 1.5, -1.5, -0.6 } do
		cloud(ctx, dome(theta, 0.5 + math.abs(theta) * 0.1, 0.02), 1.5)
	end
	cloud(ctx, dome(0, 1.2, 0.02), 1.3)
end

function motifs.dots(ctx: Ctx)
	for row, phi in { 0.3, 0.75 } do
		for _, theta in aroundDome(if row == 1 then 10 else 7, phi, row * 0.3) do
			disc(ctx, dome(theta, phi, 0.01), 0.42, WHITE)
		end
	end
end

function motifs.navystars(ctx: Ctx)
	for _, theta in aroundDome(8, 0.45) do
		star(ctx, dome(theta, 0.45, 0.02), 0.45, WHITE)
	end
	for index = -1, 1 do
		star(ctx, back(index * 0.8, BACK_Y), 0.55, WHITE)
	end
end

function motifs.lava(ctx: Ctx)
	local glow = Color3.fromRGB(255, 110, 30)
	local random = Random.new(3)
	for _, theta in aroundDome(9, 0.4) do
		local frame = dome(theta, 0.35 + random:NextNumber() * 0.6, 0.01)
		flat(ctx, frame, 0.09, 0.7, glow, random:NextNumber() * 3, Enum.Material.Neon)
		flat(ctx, frame * CFrame.new(0.15, 0.2, 0), 0.07, 0.4, glow, random:NextNumber() * 3, Enum.Material.Neon)
	end
	for index = -2, 2 do
		flat(ctx, back(index * 0.6, BACK_Y + random:NextNumber() * 0.3 - 0.15), 0.08, 0.6, glow, random:NextNumber() * 3, Enum.Material.Neon)
	end
end

local function twinkle(ctx: Ctx, frame: CFrame, size: number, color: Color3)
	flat(ctx, frame, 0.07, size, color, 0, Enum.Material.Neon)
	flat(ctx, frame, 0.07, size, color, math.pi / 2, Enum.Material.Neon)
	flat(ctx, frame, 0.05, size * 0.6, color, math.pi / 4, Enum.Material.Neon)
	flat(ctx, frame, 0.05, size * 0.6, color, -math.pi / 4, Enum.Material.Neon)
end

function motifs.galaxy(ctx: Ctx)
	local gold, pale = Color3.fromRGB(255, 235, 150), Color3.fromRGB(200, 220, 255)
	local random = Random.new(11)
	for _, theta in aroundDome(12, 0.4) do
		local phi = 0.25 + random:NextNumber() * 1.0
		twinkle(ctx, dome(theta, phi, 0.02), 0.25 + random:NextNumber() * 0.25, if random:NextNumber() < 0.6 then gold else pale)
	end
	for index = 0, 5 do
		twinkle(ctx, back(-1.4 + index * 0.56, BACK_Y + (if index % 2 == 0 then 0.25 else -0.2)), 0.3, gold)
	end
	-- halkalı küçük gezegen ön güvertede
	local planet = deck(-1.15, -1.75) * CFrame.new(0, 0, -0.32)
	ball(ctx, planet, Vector3.new(0.6, 0.6, 0.6), Color3.fromRGB(255, 150, 90))
	make(ctx, Enum.PartType.Cylinder, Vector3.new(0.04, 1.1, 1.1), planet * CFrame.Angles(math.rad(70), math.rad(20), 0), pale, nil, 0.25)
end

function motifs.candy(ctx: Ctx)
	local red = Color3.fromRGB(255, 70, 100)
	for _, theta in aroundDome(10, 0.5) do
		flat(ctx, dome(theta, 0.5, 0.01), 0.2, 1.1, red, 0.6)
	end
	-- lolipop ön güvertede
	local base = deck(1.15, -1.75)
	make(ctx, Enum.PartType.Block, Vector3.new(0.08, 0.08, 0.7), base * CFrame.new(0, 0, -0.35), WHITE)
	local head = base * CFrame.new(0, 0, -0.75) * CFrame.Angles(math.rad(90), 0, 0)
	disc(ctx, head, 0.7, WHITE)
	disc(ctx, head * CFrame.new(0, 0, -0.012), 0.5, red)
	disc(ctx, head * CFrame.new(0, 0, -0.024), 0.28, WHITE)
	for index = -2, 2 do
		flat(ctx, back(index * 0.6, BACK_Y), 0.18, 0.8, red, 0.6)
	end
end

function motifs.crown(ctx: Ctx)
	local gold, gemRed, gemBlue = Color3.fromRGB(255, 205, 60), Color3.fromRGB(230, 40, 60), Color3.fromRGB(60, 140, 255)
	local top = DOME + Vector3.new(0, RY - 0.05, 0)
	make(ctx, Enum.PartType.Cylinder, Vector3.new(0.3, 1.25, 1.25), CFrame.new(top + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)), gold, Enum.Material.Foil)
	for index = 0, 4 do
		local angle = index * TAU / 5
		local position = top + Vector3.new(math.sin(angle) * 0.52, 0.45, math.cos(angle) * 0.52)
		make(ctx, Enum.PartType.Block, Vector3.new(0.2, 0.45, 0.2), CFrame.new(position) * CFrame.Angles(0, angle, math.rad(45)), gold, Enum.Material.Foil)
		ball(ctx, CFrame.new(position + Vector3.new(0, 0.3, 0)), Vector3.new(0.18, 0.18, 0.18), if index % 2 == 0 then gemRed else gemBlue, Enum.Material.Neon)
	end
	for _, x in { -0.9, 0, 0.9 } do
		ball(ctx, back(x, BACK_Y), Vector3.new(0.35, 0.35, 0.2), if x == 0 then gemRed else gemBlue, Enum.Material.Glass)
	end
end

local RAINBOW = {
	Color3.fromRGB(255, 70, 70),
	Color3.fromRGB(255, 160, 50),
	Color3.fromRGB(255, 230, 60),
	Color3.fromRGB(90, 210, 90),
	Color3.fromRGB(70, 160, 255),
	Color3.fromRGB(150, 100, 240),
}

function motifs.rainbow(ctx: Ctx)
	-- kubbede renk bantları (alttan üste)
	for band, color in RAINBOW do
		local phi = 0.12 + (band - 1) * 0.17
		for _, theta in aroundDome(16, phi, band * 0.1) do
			flat(ctx, dome(theta, phi, 0.01), 0.75, 0.2, color)
		end
	end
	-- arka plakada gökkuşağı yayı
	for band, color in RAINBOW do
		local radius = 1.15 - (band - 1) * 0.13
		for step = 0, 8 do
			local angle = math.pi * step / 8
			flat(ctx, back(math.cos(angle) * radius, BACK_Y - 0.45 + math.sin(angle) * radius * 0.75), 0.24, 0.12, color, angle + math.pi / 2)
		end
	end
end

-- Kristal (Mythic Diamond, sahibin isteği 2026-10-24: "mistik olmasına yakışsın"): saydam cam dış kabuk + içte parlayan çekirdek,
-- ucunda sivri tepe. base: kristalin dibi (yukarı Y); kümede yandakiler dışa eğik
local CRYSTAL_GLASS = Color3.fromRGB(200, 245, 255)
local CRYSTAL_CORE = Color3.fromRGB(70, 200, 255)
local CRYSTAL_VIOLET = Color3.fromRGB(190, 120, 255)

local function crystal(ctx: Ctx, base: CFrame, width: number, height: number, core: Color3?)
	local body = base * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, math.rad(45), 0)
	make(ctx, Enum.PartType.Block, Vector3.new(width, height, width), body, CRYSTAL_GLASS, Enum.Material.Glass, 0.3)
	make(ctx, Enum.PartType.Block, Vector3.new(width * 0.45, height * 0.85, width * 0.45), body, core or CRYSTAL_CORE, Enum.Material.Neon)
	-- sivri uç: 45° döndürülmüş küçük küp
	local tip = base * CFrame.new(0, height, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0)
	make(ctx, Enum.PartType.Block, Vector3.new(width * 0.72, width * 0.72, width * 0.72), tip, CRYSTAL_GLASS, Enum.Material.Glass, 0.25)
end

local function crystalCluster(ctx: Ctx, base: CFrame, scale: number, count: number, core: Color3?)
	crystal(ctx, base, 0.75 * scale, 2.3 * scale, core)
	for index = 1, count do
		local angle = index * TAU / count
		local lean = base * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 0.42 * scale) * CFrame.Angles(math.rad(30), 0, 0)
		crystal(ctx, lean, 0.52 * scale, (1.2 + (index % 3) * 0.3) * scale, core)
	end
end

function motifs.crystal(ctx: Ctx)
	-- gövde ve kubbe parlak ve hafif saydam kristal
	for _, name in { "Body", "Turret" } do
		local part = ctx.model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Reflectance = 0.35
			part.Transparency = 0.12
		end
	end
	-- kubbenin tepesinde kristal tacı
	crystalCluster(ctx, CFrame.new(DOME + Vector3.new(0, RY - 0.15, 0)), 1, 6)
	-- güverte köşelerinde küçük kristaller (namlunun önü boş)
	for _, corner in { { -1.45, 2.05 }, { 1.45, 2.05 }, { -1.5, -1.9 }, { 1.5, -1.9 } } do
		crystalCluster(ctx, CFrame.new(corner[1], TOP_Y - 0.05, corner[2]), 0.55, 3)
	end
	-- güverte kenarında ince parlayan çizgiler
	for _, side in { -1, 1 } do
		make(ctx, Enum.PartType.Block, Vector3.new(0.08, 0.08, 4.0), CFrame.new(side * 1.92, 2.22, 0), CRYSTAL_CORE, Enum.Material.Neon)
		make(ctx, Enum.PartType.Block, Vector3.new(3.5, 0.08, 0.08), CFrame.new(0, 2.22, side * 2.42), CRYSTAL_CORE, Enum.Material.Neon)
	end
	-- arka plakada büyük mor mücevher
	local gem = back(0, BACK_Y) * CFrame.new(0, 0, -0.12) * CFrame.Angles(0, 0, math.rad(45))
	make(ctx, Enum.PartType.Block, Vector3.new(0.75, 0.75, 0.3), gem, CRYSTAL_GLASS, Enum.Material.Glass, 0.2)
	make(ctx, Enum.PartType.Block, Vector3.new(0.45, 0.45, 0.32), gem, CRYSTAL_VIOLET, Enum.Material.Neon)
	-- parıltı: tankın çevresinde süzülen ışık noktaları (TankView, tank görünmezken kapatır)
	local body = ctx.model:FindFirstChild("Body")
	if body then
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "MythicSparkles"
		sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkles.Color = ColorSequence.new(WHITE, CRYSTAL_CORE)
		sparkles.LightEmission = 1
		sparkles.Rate = 9
		sparkles.Lifetime = NumberRange.new(0.8, 1.5)
		sparkles.Speed = NumberRange.new(0.5, 1.6)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Size = NumberSequence.new(0.45, 0)
		sparkles.Transparency = NumberSequence.new(0.1, 1)
		sparkles.Parent = body
	end
end

local function leaf(ctx: Ctx, frame: CFrame, size: number)
	ball(ctx, frame, Vector3.new(size * 0.55, size, 0.08), Color3.fromRGB(70, 180, 90))
	flat(ctx, frame * CFrame.new(0, 0, -0.04), 0.04, size * 0.85, Color3.fromRGB(170, 240, 170))
end

function motifs.leaves(ctx: Ctx)
	for index, theta in aroundDome(8, 0.5) do
		leaf(ctx, dome(theta, 0.5, 0.02) * CFrame.Angles(0, 0, (index % 2) * 0.6 - 0.3), 0.7)
	end
	for index = -1, 1 do
		leaf(ctx, back(index * 0.8, BACK_Y) * CFrame.Angles(0, 0, index * 0.4), 0.7)
	end
end

function motifs.checker(ctx: Ctx)
	local black = Color3.fromRGB(30, 30, 35)
	for row = 0, 2 do
		for column = 0, 5 do
			local color = if (row + column) % 2 == 0 then WHITE else black
			flat(ctx, back(-1.25 + column * 0.5, BACK_Y + 0.4 - row * 0.4), 0.5, 0.4, color)
		end
	end
	for index, theta in aroundDome(20, 0.25) do
		flat(ctx, dome(theta, 0.25, 0.01), 0.5, 0.28, if index % 2 == 0 then WHITE else black)
	end
end

-- Boyanın süsünü tank modeline ekler (motif yoksa bir şey yapmaz)
function TankMotifs.apply(model: Model, paint)
	local draw = paint and paint.motif and motifs[paint.motif]
	if draw then
		draw({ model = model, paint = paint })
	end
end

return TankMotifs
