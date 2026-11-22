-- Bir botun gerçek zamanlı kararı ve sürüşü (sunucuda, 2026-10-24).
--   1) rakiplerin nerede olduğunu SADECE herkese açık bilgiden tahmin eder (Match.lastSeen: ilk turda doğma noktası, ateş eden, kutu alan),
--   2) birkaç saniyede varabileceği hücreler arasından rakibi görebilen ve az açık (saklı) olanı seçer,
--   3) oraya gider, nişan alır, FireDelay sonra ateş eder (ateş edince görünür olur: sonra yer değiştirir).
--   Hedef yoksa pusuda bekler ya da (düşük seviyede) körlemesine ateş eder. Yeni bilgi gelince Reaction sonra yeniden plan yapar.
-- Seviye farkı (Config.Bots.Levels): tepki süresi, tahmin ve nişan sapması, saklanma önemi, rastgelelik, ateş gecikmesi.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MazeGrid = require(Shared:WaitForChild("MazeGrid"))
local TankMove = require(Shared:WaitForChild("TankMove"))
local PowerUps = require(Shared:WaitForChild("PowerUps"))

local BotBrain = {}
BotBrain.__index = BotBrain

local DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local WAYPOINT_REACHED = 1.5 -- stud
local STUCK_SECONDS = 1.5
local AIMED = 0.02 -- radyan

function BotBrain.new(match, id: string, level: number, rng)
	local self = setmetatable({}, BotBrain)
	self.match = match
	self.id = id
	self.level = math.clamp(level, 1, #Config.Bots.Levels)
	self.params = Config.Bots.Levels[self.level]
	self.rng = rng
	self.plan = nil
	return self
end

local function cellKey(cx: number, cz: number): number
	return cz * 1000 + cx
end

-- Rakiplerin tahmini konumları (canlı konum KULLANILMAZ)
function BotBrain:_predictEnemies()
	local match, grid, params, rng = self.match, self.match.grid, self.params, self.rng
	local rings = match.ringsClosed
	local list = {}
	for _, tank in match:aliveTanks() do
		local seen = match.lastSeen[tank.id]
		if tank.id ~= self.id and seen then
			local x, z = seen.x, seen.z
			if seen.rings < rings and grid:pointInWall(x, z, rings) then
				x, z = grid:nearestOpenCell(x, z, rings)
			end
			-- bilgi eskidikçe rakip uzaklaşmış olabilir
			local age = math.clamp(match.time - seen.at, 0, 10)
			local angle = rng:NextNumber() * 2 * math.pi
			local radius = rng:NextNumber() * (params.PredictionError + age * 2)
			x += math.cos(angle) * radius
			z += math.sin(angle) * radius
			if grid:pointInWall(x, z, rings) then
				x, z = grid:nearestOpenCell(x, z, rings)
			end
			table.insert(list, { id = tank.id, x = x, z = z })
		end
	end
	return list
end

-- Hücreden 4 yöne açık hücre sayısı (en çok 3): azsa hücre saklıdır
local function openness(grid, cx: number, cz: number, rings: number): number
	local count = 0
	for _, dir in DIRECTIONS do
		for step = 1, 3 do
			if grid:isWall(cx + dir[1] * step, cz + dir[2] * step, rings) then
				break
			end
			count += 1
		end
	end
	return count
end

-- En uzun açık koridor yönü (hedef yoksa oraya nişan alır)
local function longestLineHeading(grid, cx: number, cz: number, rings: number): number
	local best, bestLength = DIRECTIONS[1], -1
	for _, dir in DIRECTIONS do
		local length = 0
		while not grid:isWall(cx + dir[1] * (length + 1), cz + dir[2] * (length + 1), rings) do
			length += 1
		end
		if length > bestLength then
			best, bestLength = dir, length
		end
	end
	return MazeGrid.headingFromDirection(best[1], best[2])
end

-- Yeni plan: nereye gidip nereye nişan alacak (tur başında, yeni bilgide, atıştan sonra, hedefsiz bekleme bitince)
function BotBrain:_plan(now: number)
	local match, grid, params, rng = self.match, self.match.grid, self.params, self.rng
	local tank = match.tanks[self.id]
	self.plan = nil
	if not tank or not tank.alive then
		return
	end
	local rings = match.ringsClosed
	-- yön sırası her planda karışır: eşitlikte hep aynı yön (+x, +z) seçilmesin (simülasyonda sağ alt doğma noktasını kayırıyordu)
	for index = #DIRECTIONS, 2, -1 do
		local swap = rng:NextInteger(1, index)
		DIRECTIONS[index], DIRECTIONS[swap] = DIRECTIONS[swap], DIRECTIONS[index]
	end
	local maxSteps = math.max(1, math.floor(Config.Bots.PlanSeconds * params.MoveBudget * Config.Tank.Speed / grid.CellSize))
	-- birazdan kapanacak halkaya gitme
	local closingSoon = match.zoneNextAt ~= nil and match.zoneNextAt - now < 8
	local function avoid(cx: number, cz: number): boolean
		local step = grid:closeStepOf(cx, cz)
		return closingSoon and step ~= nil and step <= rings + 1
	end

	-- Ulaşılabilir hücreler (BFS, adım sayısıyla)
	local startCx, startCz = grid:worldToCell(tank.x, tank.z)
	local parent, steps = { [cellKey(startCx, startCz)] = false }, { [cellKey(startCx, startCz)] = 0 }
	local queue, head = { { cx = startCx, cz = startCz } }, 1
	while head <= #queue do
		local cell = queue[head]
		head += 1
		local step = steps[cellKey(cell.cx, cell.cz)]
		if step < maxSteps then
			for _, dir in DIRECTIONS do
				local nx, nz = cell.cx + dir[1], cell.cz + dir[2]
				local key = cellKey(nx, nz)
				if steps[key] == nil and not grid:isWall(nx, nz, rings) and not avoid(nx, nz) then
					steps[key] = step + 1
					parent[key] = cell
					table.insert(queue, { cx = nx, cz = nz })
				end
			end
		end
	end

	-- Her hücreyi puanla: rakibi görebiliyor mu, ne kadar açıkta, ne kadar uzak; güç kutusu varsa çekici
	local enemies = self:_predictEnemies()
	local crateCells = {}
	for _, crate in match.crates do
		crateCells[cellKey(crate.cx, crate.cz)] = true
	end
	local best, bestScore, bestTarget = queue[1], -math.huge, nil
	for _, cell in queue do
		local x, z = grid:cellCenter(cell.cx, cell.cz)
		local target, targetDistance, exposure = nil, math.huge, 0
		for _, enemy in enemies do
			local distance = math.sqrt((enemy.x - x) ^ 2 + (enemy.z - z) ^ 2)
			if distance <= Config.Match.MaxShotDistance and grid:segmentClear(x, z, enemy.x, enemy.z, rings) then
				exposure += 1
				if distance < targetDistance then
					target, targetDistance = enemy, distance
				end
			end
		end
		local score = (if target then 10 else 0)
			- math.max(0, exposure - 1) * 3 * params.HideWeight
			- openness(grid, cell.cx, cell.cz, rings) * 0.4 * params.HideWeight
			- steps[cellKey(cell.cx, cell.cz)] * 0.2
			+ (if crateCells[cellKey(cell.cx, cell.cz)] then Config.PowerUps.BotCrateBonus else 0)
			+ rng:NextNumber() * params.Randomness
		if score > bestScore then
			best, bestScore, bestTarget = cell, score, target
		end
	end

	-- Yol: hedef hücreden başa doğru ebeveyn zinciri
	local waypoints = {}
	local cell = best
	while cell and parent[cellKey(cell.cx, cell.cz)] ~= nil do
		local x, z = grid:cellCenter(cell.cx, cell.cz)
		table.insert(waypoints, 1, { x = x, z = z })
		cell = parent[cellKey(cell.cx, cell.cz)]
		if cell == false then
			break
		end
	end
	if #waypoints == 0 then
		local x, z = grid:cellCenter(best.cx, best.cz)
		table.insert(waypoints, { x = x, z = z }) -- kendi hücresinin ortasına geç
	end

	local finalX, finalZ = grid:cellCenter(best.cx, best.cz)
	local aim = if bestTarget
		then MazeGrid.headingFromDirection(bestTarget.x - finalX, bestTarget.z - finalZ)
		else longestLineHeading(grid, best.cx, best.cz, rings)
	aim += math.rad(params.AimErrorDegrees) * (rng:NextNumber() * 2 - 1)

	-- hedef varsa vurmaya, yoksa pusuda beklemeye; düşük seviye bazen körlemesine ateş eder
	local shoot = bestTarget ~= nil or rng:NextNumber() < params.BlindFireChance
	self.plan = { waypoints = waypoints, index = 1, aim = TankMove.wrapAngle(aim), targetId = bestTarget and bestTarget.id, shoot = shoot }
	self.replanAt = now + Config.Bots.PlanSeconds * 2 -- takılırsa bile yeniden düşünür
	self.progressAt = now
	self.progressX, self.progressZ = tank.x, tank.z
end

-- Rakipler hakkında en yeni herkese açık bilgi anı (ateş, kutu alma)
function BotBrain:_newestInfo(): number
	local newest = 0
	for id, seen in self.match.lastSeen do
		if id ~= self.id and seen.at > newest then
			newest = seen.at
		end
	end
	return newest
end

-- Her sunucu adımında çağrılır (dt: geçen süre)
function BotBrain:update(now: number, dt: number)
	local match = self.match
	local tank = match.tanks[self.id]
	local params, rng = self.params, self.rng
	if match.phase ~= "Battle" or not tank or not tank.alive then
		self.plan = nil
		return
	end
	-- yeni tur ya da kapanan halka: kısa tepkiden sonra yeniden plan
	if match.round ~= self.round or match.ringsClosed ~= self.rings then
		self.round, self.rings = match.round, match.ringsClosed
		self.plan = nil
		self.startAt = now + params.Reaction * (0.7 + 0.6 * rng:NextNumber())
		self.knownAt = self:_newestInfo()
	end
	-- vuruldu ve ışınlandı: eski plan geçersiz
	if tank.shieldUntil ~= self.shieldSeen then
		self.shieldSeen = tank.shieldUntil
		self.plan = nil
		self.startAt = now + params.Reaction * 0.5
	end
	if match:isFrozen(tank, now) or now < (self.startAt or 0) then
		return
	end
	-- biri ateş etti / kutu aldı: Reaction sonra ona göre yeniden plan
	local newest = self:_newestInfo()
	if newest > (self.knownAt or 0) then
		self.knownAt = newest
		self.reactAt = now + params.Reaction * (0.7 + 0.6 * rng:NextNumber())
	end
	if (self.reactAt and now >= self.reactAt) or not self.plan or now >= (self.replanAt or 0) then
		self.reactAt = nil
		self:_plan(now)
	end
	local plan = self.plan
	if not plan then
		return
	end
	dt = math.min(dt, 0.2)
	local tankConfig = PowerUps.tankConfig(Config.Tank, tank.powers)
	local throttle, turn = 0, 0
	local waypoint = plan.waypoints[plan.index]
	if waypoint then
		local dx, dz = waypoint.x - tank.x, waypoint.z - tank.z
		if dx * dx + dz * dz < WAYPOINT_REACHED * WAYPOINT_REACHED then
			plan.index += 1
			return
		end
		local diff = TankMove.wrapAngle(MazeGrid.headingFromDirection(dx, dz) - tank.h)
		turn = math.clamp(diff / (tankConfig.TurnSpeed * dt), -1, 1)
		throttle = if math.abs(diff) < 0.35 then 1 else 0
		-- Takıldıysa bu noktayı atla
		if (tank.x - self.progressX) ^ 2 + (tank.z - self.progressZ) ^ 2 > 1 then
			self.progressAt, self.progressX, self.progressZ = now, tank.x, tank.z
		elseif now - self.progressAt > STUCK_SECONDS then
			plan.index += 1
			self.progressAt = now
		end
	else
		local diff = TankMove.wrapAngle(plan.aim - tank.h)
		if math.abs(diff) < AIMED then
			if plan.shoot then
				-- nişanlı: biraz bekle, ateş et (görünür olur), sonra yer değiştir
				plan.fireAt = plan.fireAt or now + params.FireDelay * (0.5 + rng:NextNumber())
				-- botlar namluyu bozacak kadar sık ateş etmez
				if now >= plan.fireAt and match:heatOf(tank, now) + 1 < Config.Match.OverheatShots then
					match:onFire(self.id, now)
					self.plan = nil
				end
			else
				-- hedef yok: pusuda bekle, sonra yeniden düşün
				plan.waitUntil = plan.waitUntil or now + params.WaitSeconds * (0.5 + rng:NextNumber())
				if now >= plan.waitUntil then
					self.plan = nil
				end
			end
			return
		end
		turn = math.clamp(diff / (tankConfig.TurnSpeed * dt), -1, 1)
	end
	local x, z, h = TankMove.step(tank.x, tank.z, tank.h, throttle, turn, dt, match.grid, match.ringsClosed, tankConfig)
	match:botMove(self.id, x, z, h)
end

return BotBrain
