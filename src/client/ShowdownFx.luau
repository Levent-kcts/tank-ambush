-- Atış görseli: mermiler namludan çıkar, düz uçar; duvarda kıvılcım, tankta patlama (onHit).
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sfx = require(script.Parent.Sfx)

local ShowdownFx = {}

local BULLET_HEIGHT = 2.7

local function spark(position: Vector3)
	local puff = Instance.new("Part")
	puff.Name = "Spark"
	puff.Shape = Enum.PartType.Ball
	puff.Anchored = true
	puff.CanCollide = false
	puff.CanQuery = false
	puff.Material = Enum.Material.Neon
	puff.Color = Color3.fromRGB(255, 240, 180)
	puff.Size = Vector3.new(1, 1, 1)
	puff.CFrame = CFrame.new(position)
	puff.Parent = workspace
	local tween = TweenService:Create(puff, TweenInfo.new(0.3), { Size = Vector3.new(4, 4, 4), Transparency = 1 })
	tween:Play()
	tween.Completed:Connect(function()
		puff:Destroy()
	end)
end

-- Mermi izi (skin): mermiye iki ek nokta arasında Trail
local function addTrail(bullet: BasePart, trail)
	local back = Instance.new("Attachment")
	back.Position = Vector3.new(0, trail.width / 2, 1)
	back.Parent = bullet
	local front = Instance.new("Attachment")
	front.Position = Vector3.new(0, -trail.width / 2, 1)
	front.Parent = bullet
	local streak = Instance.new("Trail")
	streak.Attachment0 = back
	streak.Attachment1 = front
	streak.Lifetime = 0.35
	streak.LightEmission = 0.6
	streak.Color = ColorSequence.new(trail.color, trail.color2 or trail.color)
	streak.Transparency = NumberSequence.new(0.1, 1)
	streak.FaceCamera = true
	streak.Parent = bullet
end

-- İz süsü (sahibin isteği, 2026-10-24: "Cloud" izi bulut bıraksın): mermi uçarken arkasında bulut ya da baloncuk kalır
local function puffTrail(bullet: BasePart, kind: string)
	task.spawn(function()
		while bullet.Parent do
			local puff = Instance.new("Part")
			puff.Name = "Puff"
			puff.Shape = Enum.PartType.Ball
			puff.Anchored = true
			puff.CanCollide = false
			puff.CanQuery = false
			puff.CanTouch = false
			puff.CastShadow = false
			local size = if kind == "cloud" then 0.9 + math.random() * 0.5 else 0.4 + math.random() * 0.4
			puff.Size = Vector3.new(size, size, size)
			puff.Color = if kind == "cloud" then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(170, 225, 255)
			puff.Transparency = if kind == "cloud" then 0.1 else 0.45
			puff.CFrame = bullet.CFrame * CFrame.new((math.random() - 0.5) * 0.6, (math.random() - 0.5) * 0.6, 0.8)
			puff.Parent = workspace
			local grow = if kind == "cloud" then 1.8 else 1.3
			local tween = TweenService:Create(puff, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = puff.Size * grow, Transparency = 1 })
			tween:Play()
			tween.Completed:Connect(function()
				puff:Destroy()
			end)
			task.wait(0.045)
		end
	end)
end

-- Merminin uçacağı noktalar: sunucunun path'i (seken mermide köşeler) ya da düz from -> to. İlk nokta namlu ucuna çekilir.
local function flightPoints(shot, muzzle: number): { Vector3 }
	local raw = shot.path or { { x = shot.fromX, z = shot.fromZ }, { x = shot.toX, z = shot.toZ } }
	local points = {}
	for _, point in raw do
		table.insert(points, Vector3.new(point.x, BULLET_HEIGHT, point.z))
	end
	local first, second = points[1], points[2]
	local length = (second - first).Magnitude
	if length > 1e-3 then
		points[1] = first + (second - first) * (math.min(muzzle, length) / length) -- namludan çıkar (hedef yakınsa doğrudan hedefte biter)
	end
	return points
end

-- shots: { {shooterId, fromX, fromZ, toX, toZ, path?, hitId?, blockedId?} }, trailOf(id) -> Catalog Trail öğesi, onHit(id), onBlocked(id)
function ShowdownFx.play(shots, muzzle: number, trailOf: (string) -> any, onHit: (string) -> (), onBlocked: ((string) -> ())?)
	for _, shot in shots do
		local points = flightPoints(shot, muzzle)
		local bullet = Instance.new("Part")
		bullet.Name = "Bullet"
		bullet.Anchored = true
		bullet.CanCollide = false
		bullet.CanQuery = false
		bullet.Material = Enum.Material.Neon
		local trail = trailOf(shot.shooterId)
		bullet.Color = trail.color
		addTrail(bullet, trail)
		if trail.puffs then
			puffTrail(bullet, trail.puffs)
		end
		bullet.Size = Vector3.new(0.7, 0.7, 2.4)
		local ahead = if (points[2] - points[1]).Magnitude > 1e-3 then points[2] else points[1] + Vector3.new(0, 0, -1)
		bullet.CFrame = CFrame.lookAt(points[1], ahead)
		bullet.Parent = workspace
		spark(points[1])
		Sfx.play("Fire", 0.06) -- aynı anda atılan mermiler tek gürültüye yığılmasın

		-- Noktadan noktaya sabit hızla uçar; ara noktalarda (sekme) kıvılcım
		local function fly(index: number)
			if index >= #points then
				bullet:Destroy()
				spark(points[#points])
				if shot.hitId then
					onHit(shot.hitId)
				elseif shot.blockedId and onBlocked then
					onBlocked(shot.blockedId)
				end
				return
			end
			local from, to = points[index], points[index + 1]
			local flight = math.max(0.05, (to - from).Magnitude / Config.Match.BulletSpeed)
			local direction = if (to - from).Magnitude > 1e-3 then (to - from) else Vector3.new(0, 0, -1)
			bullet.CFrame = CFrame.lookAt(from, from + direction)
			local tween = TweenService:Create(bullet, TweenInfo.new(flight, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + direction) })
			tween:Play()
			tween.Completed:Connect(function()
				if index + 1 < #points then
					spark(to)
					Sfx.play("Bounce", 0.05)
				end
				fly(index + 1)
			end)
		end
		fly(1)
	end
end

return ShowdownFx
