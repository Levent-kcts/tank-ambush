-- Skin önizlemesi (sahibin isteği, 2026-10-24: renkli kutular kötü duruyordu): kart içinde küçük canlı 3B görüntü (ViewportFrame).
--   Paint: oyundaki tankın kendisi o boyayla (TankView, Blender modeli)
--   Trail: namludan çıkmış mermi ve arkasında o renklerde iz
--   Explosion: o renk ve biçimde (Classic, Smoke, Pixel, Confetti, Lightning, Starburst) patlama kümesi
-- Yüklenecek görsel yok; görünüm oyundakiyle aynı kalır.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))
local TankView = require(script.Parent.TankView)

local SkinPreview = {}

local BACKGROUND = Color3.fromRGB(36, 42, 64)
local WHITE = Color3.fromRGB(255, 255, 255)

local function part(parent: Instance, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, transparency: number?): Part
	local piece = Instance.new("Part")
	piece.Shape = shape
	piece.Anchored = true
	piece.Size = size
	piece.CFrame = cframe
	piece.Color = color
	piece.Material = Enum.Material.SmoothPlastic
	piece.Transparency = transparency or 0
	piece.Parent = parent
	return piece
end

local function paintScene(item, viewport: ViewportFrame, camera: Camera, aspect: number)
	local appearance = Catalog.appearance(nil)
	appearance.Paint = item
	local view = TankView.new("Preview", appearance, false, true)
	view.model:PivotTo(CFrame.Angles(0, math.rad(-145), 0))
	view.model.Parent = viewport
	camera.FieldOfView = 40
	-- tank kutunun ~2/3'ünü doldurur; dar (kare) kutuda kamera geri çekilir, tank kesilmez
	local back = math.max(1, 1.7 / aspect)
	local focus = Vector3.new(0, 1.3, 0)
	camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, 3.1, 5.3) * back, focus)
end

local function trailScene(item, viewport: ViewportFrame, camera: Camera)
	local from = item.color
	local to = item.color2 or item.color
	local width = math.max(0.5, item.width or 0.6)
	-- mermi sağda, iz sola doğru incelir ve saydamlaşır
	part(viewport, Enum.PartType.Ball, Vector3.new(1.3, 1.3, 1.3), CFrame.new(3.2, 0, 0), WHITE)
	if item.puffs then
		-- bulut / baloncuk izi: mermi arkasında büyüyen toplar
		for index = 1, 5 do
			local size = (if item.puffs == "cloud" then 0.9 else 0.55) + index * 0.12
			local color = if item.puffs == "cloud" then WHITE else Color3.fromRGB(170, 225, 255)
			part(viewport, Enum.PartType.Ball, Vector3.new(size, size, size), CFrame.new(2.3 - index * 1.0, (index % 2) * 0.25 - 0.1, 0), color, if item.puffs == "cloud" then index * 0.08 else 0.35)
		end
		camera.FieldOfView = 40
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 2.2, 9.5), Vector3.new(-0.2, 0, 0))
		return
	end
	local segments = 7
	for index = 1, segments do
		local t = (index - 1) / (segments - 1)
		local thickness = width * 1.8 * (1 - t * 0.7)
		local x = 2.4 - index * 0.85
		part(viewport, Enum.PartType.Cylinder, Vector3.new(0.95, thickness, thickness), CFrame.new(x, 0, 0), from:Lerp(to, t), t * 0.55)
	end
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 2.2, 9.5), Vector3.new(-0.2, 0, 0))
end

local function explosionScene(item, viewport: ViewportFrame, camera: Camera)
	local color = item.color
	local style = item.style or "Classic"
	local random = Random.new(#item.id * 31 + string.byte(item.id, -1))
	-- ortada parlak çekirdek
	if style ~= "Smoke" then
		part(viewport, Enum.PartType.Ball, Vector3.new(1.6, 1.6, 1.6), CFrame.new(), WHITE:Lerp(color, 0.25))
	end
	local count = if style == "Confetti" or style == "Pixel" then 12 else 8
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + random:NextNumber() * 0.4
		local radius = 1.4 + random:NextNumber() * 1.1
		local position = Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius, random:NextNumber() - 0.5)
		if style == "Smoke" then
			local size = 1.5 + random:NextNumber()
			part(viewport, Enum.PartType.Ball, Vector3.new(size, size, size), CFrame.new(position * 0.8), color, 0.15)
		elseif style == "Pixel" then
			part(viewport, Enum.PartType.Block, Vector3.new(0.6, 0.6, 0.6), CFrame.new(position), color)
		elseif style == "Confetti" then
			local hue = (index / count + random:NextNumber() * 0.1) % 1
			part(viewport, Enum.PartType.Block, Vector3.new(0.5, 0.25, 0.12), CFrame.new(position) * CFrame.Angles(0, 0, angle * 2), Color3.fromHSV(hue, 0.65, 1))
		elseif style == "Lightning" then
			part(viewport, Enum.PartType.Block, Vector3.new(radius * 0.9, 0.18, 0.18), CFrame.new(position * 0.55) * CFrame.Angles(0, 0, angle), color)
		elseif style == "Starburst" then
			part(viewport, Enum.PartType.Block, Vector3.new(radius * 1.1, 0.28, 0.28), CFrame.new(position * 0.5) * CFrame.Angles(0, 0, angle), color)
			part(viewport, Enum.PartType.Ball, Vector3.new(0.45, 0.45, 0.45), CFrame.new(position), WHITE)
		else
			local size = 0.6 + random:NextNumber() * 0.5
			part(viewport, Enum.PartType.Ball, Vector3.new(size, size, size), CFrame.new(position), color:Lerp(WHITE, random:NextNumber() * 0.3))
		end
	end
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 9), Vector3.zero)
end

-- Kart içine önizleme kurar (size/position kartın içinde)
function SkinPreview.new(item, size: UDim2, position: UDim2, parent: Instance): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Preview"
	viewport.AnchorPoint = Vector2.new(0.5, 0)
	viewport.Size = size
	viewport.Position = position
	viewport.BackgroundColor3 = BACKGROUND
	viewport.Ambient = Color3.fromRGB(170, 170, 185)
	viewport.LightColor = WHITE
	viewport.LightDirection = Vector3.new(-1, -2, -1)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = viewport
	local camera = Instance.new("Camera")
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	if item.kind == "Paint" then
		local width, height = size.X.Offset, size.Y.Offset
		local aspect = if type(width) == "number" and type(height) == "number" and height > 0 then width / height else 1.7
		paintScene(item, viewport, camera, aspect)
	elseif item.kind == "Trail" then
		trailScene(item, viewport, camera)
	else
		explosionScene(item, viewport, camera)
	end
	viewport.Parent = parent
	return viewport
end

return SkinPreview
