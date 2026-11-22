-- Atış: mermi düz gider, ilk duvarda biter, ilk değdiği tankı vurur ve orada durur.
-- İsabet ateş anında hesaplanır (sunucu); uçuş istemcide sadece görseldir.
local Shots = {}

local MARCH = 0.2 -- duvar arama adımı (MazeGrid:rayToWall ile aynı)

-- Işın ile daire kesişimi: ışın başlangıcından uzaklık (yoksa nil). Başlangıç dairenin içindeyse 0.
local function rayCircle(x: number, z: number, dirX: number, dirZ: number, cx: number, cz: number, radius: number): number?
	local ox, oz = x - cx, z - cz
	local c = ox * ox + oz * oz - radius * radius
	if c <= 0 then
		return 0
	end
	local b = ox * dirX + oz * dirZ
	if b > 0 then
		return nil -- daire arkada kalıyor
	end
	local discriminant = b * b - c
	if discriminant < 0 then
		return nil
	end
	return -b - math.sqrt(discriminant)
end

-- Duvara çarpan ışının yansıması: duvar noktası ile bir önceki açık nokta arasında hangi eksende duvara geçildiyse o bileşen döner
local function reflect(grid, ringsClosed: number, x: number, z: number, dirX: number, dirZ: number, distance: number): (number, number, number, number)
	local openX, openZ = x + dirX * math.max(0, distance - MARCH), z + dirZ * math.max(0, distance - MARCH)
	local wallX, wallZ = x + dirX * distance, z + dirZ * distance
	local flipX = grid:pointInWall(wallX, openZ, ringsClosed)
	local flipZ = grid:pointInWall(openX, wallZ, ringsClosed)
	if not flipX and not flipZ then
		flipX, flipZ = true, true -- tam köşe: geri döner
	end
	return openX, openZ, if flipX then -dirX else dirX, if flipZ then -dirZ else dirZ
end

-- Bir merminin yolu: duvara kadar (seken mermide bounces kez yansıyarak), ilk değdiği tankta biter.
-- Seken mermi atan tanka zarar vermez (sahibin isteği); düz mermi zaten kendi tankından çıkar.
local function trace(grid, ringsClosed: number, shooter, tanks, angle: number, hitRadius: number, maxDistance: number, bounces: number)
	local x, z = shooter.x, shooter.z
	local dirX, dirZ = -math.sin(angle), -math.cos(angle)
	local path = { { x = x, z = z } }
	local left = maxDistance
	for bounce = 0, bounces do
		local wallDistance = grid:rayToWall(x, z, dirX, dirZ, left, ringsClosed)
		local hitId, hitDistance = nil, wallDistance
		for _, target in tanks do
			if target.id ~= shooter.id then
				local distance = rayCircle(x, z, dirX, dirZ, target.x, target.z, hitRadius)
				-- sektikten sonra başlangıç dairenin içindeyse (0) yine isabettir
				if distance and distance < hitDistance then
					hitId, hitDistance = target.id, distance
				end
			end
		end
		if hitId or bounce == bounces or wallDistance >= left then
			table.insert(path, { x = x + dirX * hitDistance, z = z + dirZ * hitDistance })
			return path, hitId
		end
		local nextX, nextZ, nextDirX, nextDirZ = reflect(grid, ringsClosed, x, z, dirX, dirZ, wallDistance)
		table.insert(path, { x = nextX, z = nextZ })
		left -= wallDistance
		x, z, dirX, dirZ = nextX, nextZ, nextDirX, nextDirZ
	end
	return path, nil
end

local function pathLength(path): number
	local length = 0
	for index = 2, #path do
		length += math.sqrt((path[index].x - path[index - 1].x) ^ 2 + (path[index].z - path[index - 1].z) ^ 2)
	end
	return length
end

-- Tek atış (gerçek zamanlı maç, 2026-10-24): shooter ateş eder, targets = diğer canlı tanklar { {id, x, z, powers?} }.
-- Güçler: shooter.powers.Triple -> 3 mermi (ortadaki + iki yana opts.tripleSpread radyan); shooter.powers.Ricochet -> mermi opts.bounces
-- kez seker (atana zarar vermez); target.powers.Barrier -> kalkana İLK varan mermi (en kısa yoldan gelen) kalkanda durur, kalkan kırılır.
-- Döner: shots = { {shooterId, fromX, fromZ, toX, toZ, path, hitId?, blockedId?} }, hits = { [id] = true }, blocked = { [id] = true }
function Shots.fire(grid, ringsClosed: number, shooter, targets, hitRadius: number, maxDistance: number, opts: { tripleSpread: number?, bounces: number? }?)
	local options = opts or {}
	local powers = shooter.powers or {}
	local angles = { shooter.h }
	if powers.Triple then
		local spread = options.tripleSpread or 0
		angles = { shooter.h, shooter.h + spread, shooter.h - spread }
	end
	local bounces = if powers.Ricochet then options.bounces or 0 else 0
	local shots, hits, blocked = {}, {}, {}
	for _, angle in angles do
		local path, hitId = trace(grid, ringsClosed, shooter, targets, angle, hitRadius, maxDistance, bounces)
		local last = path[#path]
		table.insert(shots, {
			shooterId = shooter.id,
			fromX = shooter.x,
			fromZ = shooter.z,
			toX = last.x,
			toZ = last.z,
			path = path,
			hitId = hitId,
			length = pathLength(path),
		})
	end
	-- Kalkan: her kalkanlı hedefe en önce varan mermi durur
	for _, target in targets do
		if target.powers and target.powers.Barrier then
			local first = nil
			for _, shot in shots do
				if shot.hitId == target.id and (not first or shot.length < first.length) then
					first = shot
				end
			end
			if first then
				first.blockedId, first.hitId = target.id, nil
				blocked[target.id] = true
			end
		end
	end
	for _, shot in shots do
		shot.length = nil
		if shot.hitId then
			hits[shot.hitId] = true
		end
	end
	return shots, hits, blocked
end

return Shots
