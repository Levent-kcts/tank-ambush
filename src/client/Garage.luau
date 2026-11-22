-- Garaj: menünün arkasında oyuncunun tankı yuvarlak bir platformda yavaşça döner. Shop'ta seçilen skin burada denenir (önizleme).
-- Sadece istemcide kurulur; labirentten uzakta durur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))
local TankView = require(script.Parent.TankView)
local ExplosionFx = require(script.Parent.ExplosionFx)
local ShowdownFx = require(script.Parent.ShowdownFx)

local Garage = {}

local ORIGIN = Vector3.new(0, 0, 900) -- labirentten uzak
local SPIN_SPEED = 0.45 -- radyan/sn

local folder: Folder
local view
local angle = math.rad(200)
local equipped = {} -- kuşanılı skin kimlikleri
local preview = nil -- Shop'ta denenen skin ({ kind, id }) ya da nil

local function block(name: string, size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = folder
	return part
end

function Garage.init()
	folder = Instance.new("Folder")
	folder.Name = "Garage"
	-- Zemin, dönen platform ve arka/yan duvarlar (yumuşak oyuncak renkleri)
	block("Floor", Vector3.new(80, 1, 60), CFrame.new(ORIGIN + Vector3.new(0, -1, -5)), Color3.fromRGB(170, 184, 198))
	block("Platform", Vector3.new(1, 16, 16), CFrame.new(ORIGIN + Vector3.new(0, -0.45, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 205, 90), Enum.PartType.Cylinder)
	block("PlatformRim", Vector3.new(0.9, 17.2, 17.2), CFrame.new(ORIGIN + Vector3.new(0, -0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(70, 72, 80), Enum.PartType.Cylinder)
	block("BackWall", Vector3.new(80, 40, 2), CFrame.new(ORIGIN + Vector3.new(0, 19, -24)), Color3.fromRGB(214, 208, 198))
	block("LeftWall", Vector3.new(2, 40, 50), CFrame.new(ORIGIN + Vector3.new(-32, 19, -2)), Color3.fromRGB(200, 192, 180))
	block("RightWall", Vector3.new(2, 40, 50), CFrame.new(ORIGIN + Vector3.new(32, 19, -2)), Color3.fromRGB(200, 192, 180))
	folder.Parent = workspace

	Garage.rebuild()
end

-- Tankı kuşanılı skin'lerle (ve varsa önizlemeyle) yeniden çizer
function Garage.rebuild()
	if view then
		view:destroy()
	end
	local look = table.clone(equipped)
	if preview then
		look[preview.kind] = preview.id
	end
	view = TankView.new("You", Catalog.appearance(look), true, true)
	view:setVisible(true)
	Garage.update(0)
end

function Garage.setEquipped(newEquipped)
	equipped = newEquipped or {}
	Garage.rebuild()
end

-- Shop'ta bir skin'i dene (nil = önizlemeyi kapat)
function Garage.preview(id: string?)
	local item = Catalog.get(id)
	preview = if item then { kind = item.kind, id = item.id } else nil
	Garage.rebuild()
end

-- Mermi izi ya da patlama skin'ini garajda bir kez oynatır (Shop'ta "Try")
function Garage.demo(id: string)
	local item = Catalog.get(id)
	if not item then
		return
	end
	if item.kind == "Explosion" then
		ExplosionFx.play(ORIGIN + Vector3.new(6, 3, -4), item)
	elseif item.kind == "Trail" then
		local from = ORIGIN + Vector3.new(-26, 3, -8)
		local to = ORIGIN + Vector3.new(26, 3, -8)
		ShowdownFx.play({ { shooterId = "demo", fromX = from.X, fromZ = from.Z, toX = to.X, toZ = to.Z } }, 0, function()
			return item
		end, function() end)
	end
end

-- Menüde kamera: tank ekranın orta-üstünde (başlık ile PLAY/arama paneli arasında), düğmelere yer kalır.
-- Bakış noktası tankın altında: tank ekranda yukarı kayar.
function Garage.cameraCFrame(): CFrame
	-- bakış noktası tankın biraz üstünde: tank kadrajda aşağıda durur, üstteki "Maze Royale" yazısına binmez (telefonda da)
	return CFrame.lookAt(ORIGIN + Vector3.new(0, 6.5, 16), ORIGIN + Vector3.new(0, 1.2, 0))
end

function Garage.update(dt: number)
	angle += dt * SPIN_SPEED
	view:setPose(ORIGIN.X, ORIGIN.Z, angle)
end

return Garage
