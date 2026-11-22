-- Patlama efektleri (skin'in "Explosion" türü). Az parça, kısa süre (telefonda 60 fps hedefi). Sadece görsel.
-- Stiller: Classic, Smoke, Pixel, Confetti, Lightning, Starburst
local TweenService = game:GetService("TweenService")

local ExplosionFx = {}

local CONFETTI = {
	Color3.fromRGB(255, 90, 120), Color3.fromRGB(255, 210, 70), Color3.fromRGB(110, 210, 90),
	Color3.fromRGB(80, 170, 255), Color3.fromRGB(190, 120, 255),
}

local function piece(shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, neon: boolean): Part
	local part = Instance.new("Part")
	part.Name = "Fx"
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = workspace
	return part
end

local function tween(part: Instance, seconds: number, goal, style: Enum.EasingStyle?)
	local animation = TweenService:Create(part, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	animation:Play()
	return animation
end

local function cleanup(parts: { Instance }, after: number)
	task.delay(after, function()
		for _, part in parts do
			part:Destroy()
		end
	end)
end

local function flash(center: Vector3, color: Color3, size: number, seconds: number)
	local ball = piece(Enum.PartType.Ball, Vector3.new(2, 2, 2), CFrame.new(center), color, true)
	tween(ball, seconds, { Size = Vector3.new(size, size, size), Transparency = 1 })
	cleanup({ ball }, seconds + 0.05)
end

-- Merkezden dışa savrulan parçalar
local function burst(center: Vector3, count: number, make: (number) -> Part, reach: number, seconds: number, fall: number)
	local parts = {}
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + math.random() * 0.4
		local up = 0.4 + math.random() * 0.8
		local direction = Vector3.new(math.cos(angle), up, math.sin(angle)).Unit
		local part = make(index)
		part.CFrame = CFrame.new(center)
		local target = center + direction * reach * (0.7 + math.random() * 0.5) - Vector3.new(0, fall, 0)
		tween(part, seconds, {
			CFrame = CFrame.new(target) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			Transparency = 1,
		})
		table.insert(parts, part)
	end
	cleanup(parts, seconds + 0.05)
end

-- item: Catalog Explosion öğesi ({ style, color })
function ExplosionFx.play(center: Vector3, item)
	local style = item and item.style or "Classic"
	local color = item and item.color or Color3.fromRGB(255, 170, 60)
	if style == "Smoke" then
		burst(center, 7, function()
			return piece(Enum.PartType.Ball, Vector3.new(3, 3, 3), CFrame.new(center), color, false)
		end, 5, 1.1, -2)
		flash(center, Color3.fromRGB(255, 220, 160), 7, 0.3)
	elseif style == "Pixel" then
		burst(center, 14, function()
			return piece(Enum.PartType.Block, Vector3.new(0.9, 0.9, 0.9), CFrame.new(center), color, true)
		end, 8, 0.7, 1)
		flash(center, color, 6, 0.25)
	elseif style == "Confetti" then
		burst(center, 22, function(index)
			return piece(Enum.PartType.Block, Vector3.new(0.7, 0.1, 0.45), CFrame.new(center), CONFETTI[index % #CONFETTI + 1], false)
		end, 9, 1.2, 3)
		flash(center, color, 6, 0.3)
	elseif style == "Lightning" then
		local bolts = {}
		for index = 1, 5 do
			local angle = index / 5 * math.pi * 2
			local tilt = CFrame.Angles(math.rad(25 + math.random() * 30), angle, 0)
			local bolt = piece(Enum.PartType.Block, Vector3.new(0.35, 9, 0.35), CFrame.new(center) * tilt * CFrame.new(0, 4.5, 0), color, true)
			tween(bolt, 0.5, { Transparency = 1 }, Enum.EasingStyle.Bounce)
			table.insert(bolts, bolt)
		end
		cleanup(bolts, 0.55)
		flash(center, Color3.fromRGB(230, 245, 255), 10, 0.4)
	elseif style == "Starburst" then
		local rays = {}
		for index = 1, 8 do
			local ray = piece(Enum.PartType.Block, Vector3.new(0.4, 0.4, 2), CFrame.new(center) * CFrame.Angles(0, index / 8 * math.pi * 2, 0), color, true)
			tween(ray, 0.6, { Size = Vector3.new(0.4, 0.4, 16), Transparency = 1 })
			table.insert(rays, ray)
		end
		cleanup(rays, 0.65)
		flash(center, Color3.fromRGB(255, 255, 220), 12, 0.5)
	else
		flash(center, color, 13, 0.45)
	end
end

return ExplosionFx
