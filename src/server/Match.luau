-- Tek bir maçın kuralları: saf durum makinesi. Zamanı dışarıdan alır (now), Roblox'a dokunmaz, olayları emit ile bildirir.
-- GERÇEK ZAMANLI, TURSUZ (sahibin tasarımı, 2026-10-24): Intro -> Battle -> (son vuruşta) Finale -> Ended -> Done.
--   Herkes her zaman görünmez. Ateş eden FreezeSeconds donar ve o süre herkese görünür, sonra FadeSeconds saydamlaşarak kaybolur.
--   Vurulan elenir, maç kesintisiz sürer; tek tank kalınca biter. Alan SADECE süreyle küçülür (Config.Zone).
-- emit(hedef, tür, veri): hedef "all" ya da katılımcı kimliği. Gizlilik: rakip konumu SADECE Shot (ateş eden ve vurulan),
-- PowerPickup (kutunun yeri) ve Ended'da gider; izleyenlere (elenmiş gerçek oyuncu) MatchServer Ghosts yollar.
-- Botlar gerçek oyuncu gibi görünür: istemciye giden hiçbir veride bot bilgisi yoktur (isBot sadece sunucuda).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shots = require(Shared:WaitForChild("Shots"))
local TankMove = require(Shared:WaitForChild("TankMove"))
local PowerUps = require(Shared:WaitForChild("PowerUps"))

local Match = {}
Match.__index = Match

local nextMatchId = 0
local DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- opts: { grid, config, participants = { {id, name, isBot, rating, skins} }, now, emit, mapId, rng?, filmId?, lives? }
-- filmId: film maçında izlenen bot; kendi-tank olayları (YourTank, Powers) ona da gider (izleyiciye yönlenir)
-- Kimlikler yuva tabanlıdır ("t1"..): oyuncu mu bot mu olduğu kimlikten anlaşılmaz.
function Match.new(opts)
	local self = setmetatable({}, Match)
	nextMatchId += 1
	self.matchId = nextMatchId
	self.grid = opts.grid
	self.config = opts.config
	self.emit = opts.emit
	self.mapId = opts.mapId
	self.phase = "Intro"
	self.round = 0
	self.ringsClosed = 0
	self.time = opts.now -- son bilinen zaman (update/onMove/onFire tazeler)
	self.startedAt = opts.now
	self.zoneNextAt = nil -- sıradaki halkanın kapanacağı an (Battle'da)
	self.zoneWarned = false
	self.nextCrateAt = nil
	self.tanks = {} -- [id] = tank
	self.order = {} -- yuva sırası
	-- [id] = { x, z, h, rings, at } herkesin bildiği son konum (ilk turda doğma noktası, ateş, kutu alma); botlar bunu kullanır.
	-- Yeni turda herkes gizli noktalara taşındığı için silinir.
	self.lastSeen = {}
	self.rng = opts.rng or Random.new()
	self.filmId = opts.filmId
	self.crates = {} -- güç kutuları (herkese açık): { id, cx, cz, x, z }
	self.nextCrateId = 0
	for index, participant in opts.participants do
		local spawn = self.grid.spawns[(index - 1) % #self.grid.spawns + 1]
		local x, z = self.grid:cellCenter(spawn.cx, spawn.cz)
		local tank = {
			id = participant.id,
			name = participant.name,
			isBot = participant.isBot == true,
			rating = participant.rating or self.config.Rating.Start, -- maç başındaki puan (isim etiketinde rütbe; sonuç hesabı)
			hits = 0,
			skins = participant.skins or {}, -- kuşanılı skin kimlikleri { Paint, Trail, Explosion } (herkes görür)
			slot = index,
			x = x,
			z = z,
			h = self.grid:spawnHeading(spawn),
			alive = true,
			frozenUntil = 0, -- ateş edince donar (ve görünür); bu ana kadar hareket ve ateş yok
			lives = opts.lives or opts.config.Match.Lives, -- kalan can (0 olunca elenir)
			shieldUntil = 0, -- vurulup ışınlandıktan sonra bu ana kadar vurulamaz
			heat = 0, -- namlu ısısı (aşırı ısınma); heatAt anındaki değer, zamanla soğur
			heatAt = opts.now,
			movedAt = -math.huge, -- son hareket anı (motor sesi duyulur mu)
			lastMoveAt = opts.now,
			place = nil,
			outAt = nil, -- elendiği an (maç sonu paneli biraz sonra açılır)
			powers = {}, -- { Speed = bitiş anı?, Barrier = bitiş anı?, Ricochet = bitiş anı?, Triple = true? }
		}
		self.tanks[tank.id] = tank
		table.insert(self.order, tank)
		self.lastSeen[tank.id] = { x = tank.x, z = tank.z, h = tank.h, rings = 0, at = opts.now }
	end
	self.phaseEndsAt = opts.now + self.config.Match.IntroSeconds
	self:_sendOwnTanks() -- istemci kendi kimliğini YourTank'tan öğrenir: State'ten önce gelmeli
	self:_broadcastState()
	return self
end

function Match:aliveTanks()
	local list = {}
	for _, tank in self.order do
		if tank.alive then
			table.insert(list, tank)
		end
	end
	return list
end

-- Namlunun şu anki ısısı (zamanla soğur)
function Match:heatOf(tank, now: number): number
	return math.max(0, tank.heat - (now - tank.heatAt) / self.config.Match.HeatCoolSeconds)
end

function Match:isFrozen(tank, now: number?): boolean
	return (now or self.time) < tank.frozenUntil
end

-- Herkese açık özet (konum YOK)
function Match:snapshot()
	local tanks = {}
	for _, tank in self.order do
		table.insert(tanks, { id = tank.id, name = tank.name, slot = tank.slot, alive = tank.alive, place = tank.place, rating = tank.rating, skins = tank.skins, lives = tank.lives })
	end
	return {
		matchId = self.matchId,
		mapId = self.mapId,
		phase = self.phase,
		endsAt = self.phaseEndsAt,
		round = self.round,
		ringsClosed = self.ringsClosed,
		maxRings = self.grid.maxRings,
		zoneAt = if self.phase == "Battle" then self.zoneNextAt else nil, -- sıradaki halka kapanması (geri sayım)
		tanks = tanks,
	}
end

function Match:_broadcastState()
	self.emit("all", "State", self:snapshot())
end

-- push: halka kapanınca itildi (istemci zıplatmaz, kaydırır)
function Match:_sendOwnTank(tank, push: boolean?)
	if not tank.isBot or tank.id == self.filmId then
		self.emit(tank.id, "YourTank", {
			id = tank.id,
			matchId = self.matchId,
			x = tank.x,
			z = tank.z,
			h = tank.h,
			alive = tank.alive,
			frozenUntil = tank.frozenUntil,
			lives = tank.lives,
			shieldUntil = tank.shieldUntil,
			heat = tank.heat,
			heatAt = tank.heatAt,
			powers = self:powerSummary(tank),
			push = push == true,
		})
	end
end

function Match:_sendOwnTanks()
	for _, tank in self.order do
		self:_sendOwnTank(tank)
	end
end

function Match:_sendPowers(tank)
	if not tank.isBot or tank.id == self.filmId then
		self.emit(tank.id, "Powers", self:powerSummary(tank))
	end
end

-- ===== Güç kutuları
-- İstemciye giden özet: süreli güçler için bitiş anı (sunucu zamanı), Triple için true
function Match:powerSummary(tank)
	return table.clone(tank.powers)
end

-- Gücü tanka verir: süreliler Durations saniye (alınırsa yeniden başlar), Triple bir kez
function Match:_grantPower(tank, kind: string)
	local duration = self.config.PowerUps.Durations[kind]
	if duration then
		tank.powers[kind] = self.time + duration
	else
		tank.powers[kind] = true
	end
end

function Match:_broadcastCrates()
	local list = {}
	for _, crate in self.crates do
		table.insert(list, { id = crate.id, x = crate.x, z = crate.z })
	end
	self.emit("all", "Crates", { crates = list })
end

-- Süresi biten güçler gider
function Match:_expirePowers(now: number)
	for _, tank in self.order do
		local changed = false
		for kind in self.config.PowerUps.Durations do
			if tank.powers[kind] and tank.powers[kind] <= now then
				tank.powers[kind] = nil
				changed = true
			end
		end
		if changed and tank.alive then
			self:_sendPowers(tank)
		end
	end
end

-- Kutu çıkabilecek hücreler: kutusuz, (keepAway ise) hiçbir tanka yakın olmayan; (safe ise) hemen kapanmayacak
function Match:_crateCells(keepAway: boolean, safe: boolean)
	local minDistance = self.config.PowerUps.MinTankDistanceCells * self.grid.CellSize
	local candidates = {}
	for _, cell in self.grid:openCells(self.ringsClosed) do
		local closeStep = self.grid:closeStepOf(cell.cx, cell.cz)
		local x, z = self.grid:cellCenter(cell.cx, cell.cz)
		local ok = not safe or closeStep == nil or closeStep > self.ringsClosed + 1
		for _, crate in self.crates do
			ok = ok and not (crate.cx == cell.cx and crate.cz == cell.cz)
		end
		if keepAway then
			for _, tank in self:aliveTanks() do
				ok = ok and (tank.x - x) ^ 2 + (tank.z - z) ^ 2 >= minDistance * minDistance
			end
		end
		if ok then
			table.insert(candidates, { cx = cell.cx, cz = cell.cz, x = x, z = z })
		end
	end
	return candidates
end

-- Bir kutu çıkar (Battle'da süreyle). Labirent doluysa en eski kutu kalkar.
-- Önce tanklara uzak ve hemen kapanmayacak hücre aranır; yoksa koşullar gevşer (küçük son alanda da kutu çıksın).
function Match:_spawnCrate(): boolean
	local cfg = self.config.PowerUps
	local changed = false
	while #self.crates >= cfg.MaxActive do
		table.remove(self.crates, 1)
		changed = true -- liste değişti: istemcilere yine gönderilir
	end
	local candidates = self:_crateCells(true, true)
	if #candidates == 0 then
		candidates = self:_crateCells(false, true)
	end
	if #candidates == 0 then
		candidates = self:_crateCells(false, false)
	end
	if #candidates == 0 then
		return changed
	end
	local cell = candidates[self.rng:NextInteger(1, #candidates)]
	self.nextCrateId += 1
	table.insert(self.crates, { id = self.nextCrateId, cx = cell.cx, cz = cell.cz, x = cell.x, z = cell.z })
	return true
end

-- Tank kutuya değdiyse alır: rastgele güç, herkese duyuru (alanın konumu ele verilir)
function Match:_checkPickup(tank)
	local cfg = self.config.PowerUps
	for index, crate in self.crates do
		if (tank.x - crate.x) ^ 2 + (tank.z - crate.z) ^ 2 <= cfg.PickupRadius * cfg.PickupRadius then
			table.remove(self.crates, index)
			local kind = cfg.Kinds[self.rng:NextInteger(1, #cfg.Kinds)] -- tamamen rastgele, eşit şans
			self:_grantPower(tank, kind)
			self.lastSeen[tank.id] = { x = crate.x, z = crate.z, h = tank.h, rings = self.ringsClosed, at = self.time }
			self.emit("all", "PowerPickup", { id = tank.id, kind = kind, x = crate.x, z = crate.z })
			self:_broadcastCrates()
			self:_sendPowers(tank)
			return kind
		end
	end
	return nil
end

function Match:_setPhase(phase: string, now: number, duration: number)
	self.phase = phase
	self.phaseEndsAt = now + duration
end

-- ===== Akış
function Match:update(now: number)
	if self.phase == "Done" then
		return
	end
	self.time = now
	-- tek tank kaldıysa (vurulma ya da çıkma) bitir
	if self.phase ~= "Ended" and self.phase ~= "Finale" and #self:aliveTanks() <= 1 then
		self:_finish(now)
		return
	end
	if self.phase == "Battle" then
		self:_expirePowers(now)
		if self.config.PowerUps.Enabled and self.nextCrateAt and now >= self.nextCrateAt then
			self.nextCrateAt = now + self.config.PowerUps.SpawnEverySeconds
			if self:_spawnCrate() then
				self:_broadcastCrates()
			end
		end
		self:_updateZone(now)
		if now - self.startedAt >= self.config.Match.MaxMatchSeconds then
			self:_finish(now) -- sonsuz maç koruması: kalanlar berabere
		end
		return
	end
	if now < self.phaseEndsAt then
		return
	end
	if self.phase == "Intro" then
		self:_startBattle(now)
	elseif self.phase == "Finale" then
		self:_finish(now)
	elseif self.phase == "Ended" then
		self.phase = "Done"
	end
end

function Match:_startBattle(now: number)
	self.round += 1
	for _, tank in self:aliveTanks() do
		tank.frozenUntil = 0
		tank.lastMoveAt = now
	end
	local cfg = self.config
	self.phase = "Battle"
	self.phaseEndsAt = math.huge -- tur, biri vurulunca biter
	self.zoneNextAt = if self.ringsClosed < self.grid.maxRings then now + cfg.Zone.CloseAfterSeconds else nil
	self.zoneWarned = false
	self.nextCrateAt = now + cfg.PowerUps.FirstAfterSeconds
	self:_sendOwnTanks()
	self:_broadcastState()
end

-- Alan: süre dolunca uyarı, sonra halka kapanır; sonraki halka CloseEverySeconds sonra
function Match:_updateZone(now: number)
	if not self.zoneNextAt then
		return
	end
	local zone = self.config.Zone
	if not self.zoneWarned and now >= self.zoneNextAt - zone.WarningSeconds then
		self.zoneWarned = true
		self.emit("all", "ZoneWarning", { ring = self.ringsClosed + 1, closeAt = self.zoneNextAt })
	end
	if now >= self.zoneNextAt then
		self:_closeRing()
		self.zoneNextAt = if self.ringsClosed < self.grid.maxRings then now + zone.CloseEverySeconds else nil
		self.zoneWarned = false
		self:_broadcastState()
	end
end

-- Bir halka kapanır: halkadaki tanklar içeri itilir, kapanan hücredeki kutular gider
function Match:_closeRing()
	if self.ringsClosed >= self.grid.maxRings then
		return
	end
	self.ringsClosed += 1
	local radius = self.config.Tank.CollideRadius
	local spacing = self.config.Tank.HitRadius * 2 -- itilen tanklar üst üste binmesin
	local alive = self:aliveTanks()
	local pushed = {}
	for _, tank in alive do
		local x, z = tank.x, tank.z
		local startX, startZ = x, z
		if self.grid:pointInWall(x, z, self.ringsClosed) then
			x, z = self.grid:nearestOpenCell(x, z, self.ringsClosed, function(cx, cz)
				for _, other in alive do
					if other ~= tank and (other.x - cx) ^ 2 + (other.z - cz) ^ 2 < spacing * spacing then
						return false
					end
				end
				return true
			end)
		end
		tank.x, tank.z = self.grid:collideCircle(x, z, radius, self.ringsClosed)
		if math.abs(tank.x - startX) + math.abs(tank.z - startZ) > 0.01 then
			tank.pushedAt = self.time -- istemci yeni yere kayarken eski konumlu hareketleri sessizce yok sayılır (onMove)
			tank.lastMoveAt = self.time
			table.insert(pushed, tank)
		end
	end
	local kept = {}
	for _, crate in self.crates do
		if not self.grid:isWall(crate.cx, crate.cz, self.ringsClosed) then
			table.insert(kept, crate)
		end
	end
	local cratesChanged = #kept ~= #self.crates
	self.crates = kept
	self.emit("all", "Shrink", { ringsClosed = self.ringsClosed })
	if cratesChanged then
		self:_broadcastCrates()
	end
	-- SADECE itilen tanklar yeni konumunu alır (sahibin bildirimi, 2026-10-24: herkese gidince sunucunun biraz geride kalan
	-- konumu bütün oyuncuları her kapanmada geri çekiyordu). İstemci itilmeyi kayarak gösterir (push = true).
	for _, tank in pushed do
		self:_sendOwnTank(tank, true)
	end
end

function Match:_finish(now: number)
	for _, tank in self:aliveTanks() do
		tank.place = 1
	end
	local placements = {}
	for _, tank in self.order do
		table.insert(placements, { id = tank.id, name = tank.name, slot = tank.slot, place = tank.place or #self.order })
	end
	table.sort(placements, function(a, b)
		if a.place ~= b.place then
			return a.place < b.place
		end
		return a.slot < b.slot
	end)
	self.placements = placements -- sunucu tarafı: oyuncu/bot ayrımı tanks[id].isBot ile yapılır
	local everyone = {}
	for _, tank in self.order do
		table.insert(everyone, { id = tank.id, x = tank.x, z = tank.z, h = tank.h, alive = tank.alive })
	end
	self.zoneNextAt = nil
	self:_setPhase("Ended", now, self.config.Match.EndedSeconds)
	self.emit("all", "Ended", { placements = placements, tanks = everyone })
	self:_broadcastState()
end

local function finite(value): boolean
	return type(value) == "number" and value == value and math.abs(value) < 1e5
end

-- ===== Oyuncu ve bot eylemleri
-- İstemcinin bildirdiği konum: hız, dönüş ve duvar kontrolünden geçerse kabul. Geçmezse Correct ile geri çekilir.
function Match:onMove(id: string, x, z, h, now: number): boolean
	local tank = self.tanks[id]
	if not tank or not tank.alive or self.phase ~= "Battle" or self:isFrozen(tank, now) then
		return false
	end
	if not (finite(x) and finite(z) and finite(h)) then
		return false
	end
	-- itildikten hemen sonra istemcinin yoldaki eski konumlu mesajları: Correct yollanmaz (kaymayı bozmasın)
	if tank.pushedAt and now - tank.pushedAt < self.config.Net.PushSlideSeconds then
		return false
	end
	self.time = math.max(self.time, now)
	local net, tankConfig = self.config.Net, PowerUps.tankConfig(self.config.Tank, tank.powers)
	local dt = math.max(now - tank.lastMoveAt, 0) + net.MoveSlackSeconds
	local distance = math.sqrt((x - tank.x) ^ 2 + (z - tank.z) ^ 2)
	local turned = math.abs(TankMove.wrapAngle(h - tank.h))
	local ok = distance <= tankConfig.Speed * dt * net.MoveTolerance
		and turned <= tankConfig.TurnSpeed * dt * net.MoveTolerance + 0.05
		and self.grid:segmentClear(tank.x, tank.z, x, z, self.ringsClosed)
	if ok then
		local cx, cz = self.grid:collideCircle(x, z, tankConfig.CollideRadius * 0.9, self.ringsClosed)
		ok = math.abs(cx - x) + math.abs(cz - z) < 0.3
	end
	if not ok then
		self.emit(id, "Correct", { x = tank.x, z = tank.z, h = tank.h })
		return false
	end
	if math.abs(x - tank.x) + math.abs(z - tank.z) > 0.05 then
		tank.movedAt = now
	end
	tank.x, tank.z, tank.h = x, z, TankMove.wrapAngle(h)
	tank.lastMoveAt = now
	self:_checkPickup(tank)
	return true
end

-- Bot hareketi (sunucu içi): BotBrain konumu TankMove ile hesaplar, burada sadece kurallar denetlenir
function Match:botMove(id: string, x: number, z: number, h: number): boolean
	local tank = self.tanks[id]
	if not tank or not tank.isBot or not tank.alive or self.phase ~= "Battle" or self:isFrozen(tank) then
		return false
	end
	if math.abs(x - tank.x) + math.abs(z - tank.z) > 0.05 then
		tank.movedAt = self.time
	end
	tank.x, tank.z, tank.h = x, z, TankMove.wrapAngle(h)
	self:_checkPickup(tank)
	return true
end

-- Ateş: isabet hemen hesaplanır. Ateş eden FreezeSeconds donar ve herkese görünür (Shot olayında konumu).
-- Vurulan elenir (aynı atışta birden çok vurulursa aynı sırayı paylaşırlar), maç sürer.
function Match:onFire(id: string, now: number): boolean
	local tank = self.tanks[id]
	if not tank or not tank.alive or self.phase ~= "Battle" or self:isFrozen(tank, now) then
		return false
	end
	self.time = math.max(self.time, now)
	local alive = self:aliveTanks()
	local targets = {}
	for _, other in alive do
		if other ~= tank and now >= other.shieldUntil then -- yeni ışınlanan tank kısa süre vurulamaz (mermi içinden geçer)
			table.insert(targets, other)
		end
	end
	local shots, hits, blocked = Shots.fire(self.grid, self.ringsClosed, tank, targets, self.config.Tank.HitRadius, self.config.Match.MaxShotDistance, {
		tripleSpread = math.rad(self.config.PowerUps.TripleSpreadDegrees),
		bounces = self.config.PowerUps.RicochetBounces,
	})
	-- namlu ısısı: çok sık ateş eden tank bozulur (stun), o süre herkese görünür
	local cfg = self.config.Match
	tank.heat = self:heatOf(tank, now) + 1
	tank.heatAt = now
	local overheated = tank.heat >= cfg.OverheatShots
	if overheated then
		tank.heat = 0
	end
	tank.frozenUntil = now + (if overheated then cfg.StunSeconds else cfg.FreezeSeconds)
	self.lastSeen[tank.id] = { x = tank.x, z = tank.z, h = tank.h, rings = self.ringsClosed, at = now }
	local usedTriple = tank.powers.Triple ~= nil
	tank.powers.Triple = nil -- üçlü atış bir kez kullanılır
	local blockedList = {}
	for blockedId in blocked do
		local target = self.tanks[blockedId]
		target.powers.Barrier = nil -- kalkan bir mermiyi durdurdu ve kırıldı
		self:_sendPowers(target)
		table.insert(blockedList, { id = blockedId, x = target.x, z = target.z, h = target.h })
	end
	local hitCount = 0
	for _ in hits do
		hitCount += 1
	end
	tank.hits += hitCount
	-- vurulan 1 can kaybeder: canı kaldıysa gizli bir yere ışınlanır (hurt), kalmadıysa elenir (victims)
	local outCount = 0
	for hitId in hits do
		local victim = self.tanks[hitId]
		victim.lives -= 1
		if victim.lives <= 0 then
			outCount += 1
		end
	end
	local place = #alive - outCount + 1
	local victims, hurt, moved = {}, {}, {}
	for hitId in hits do
		local victim = self.tanks[hitId]
		local entry = { id = hitId, x = victim.x, z = victim.z, h = victim.h, lives = victim.lives }
		if victim.lives <= 0 then
			victim.alive = false
			victim.place = place
			victim.outAt = now
			table.insert(victims, entry)
		else
			table.insert(hurt, entry)
			table.insert(moved, victim)
		end
	end
	for _, victim in moved do
		self:_relocate(victim, now)
	end
	self.emit("all", "Shot", {
		id = tank.id,
		x = tank.x,
		z = tank.z,
		h = tank.h,
		frozenUntil = tank.frozenUntil,
		overheated = overheated,
		heat = tank.heat,
		heatAt = tank.heatAt,
		shots = shots,
		victims = victims,
		hurt = hurt, -- vurulduğu yer (yeni yeri gizli)
		blocked = blockedList,
	})
	for _, victim in moved do
		self:_sendOwnTank(victim) -- yeni yeri sadece kendisine
	end
	if usedTriple then
		self:_sendPowers(tank)
	end
	if #hurt > 0 and #victims == 0 then
		self:_broadcastState() -- can sayıları
	end
	if #victims > 0 then
		-- vurulan elenir, maç sürer; tek tank kalırsa kısa Finale (sahibin isteği, 2026-10-24: oyuncu son vuruşu
		-- takip kamerasında görsün), sonra biter
		if #self:aliveTanks() <= 1 then
			self.zoneNextAt = nil
			self:_setPhase("Finale", now, self.config.Match.FinaleSeconds)
			self:_broadcastState()
		else
			self:_broadcastState()
		end
	end
	return true
end

-- Vurulup canı kalan tank: kimsenin olmadığı yerlere ışınlanır (sahibin isteği, 2026-11-18: "rastgele, insanların en az
-- olduğu yere"). Açık hücreler en yakın rakibe uzaklığa göre sıralanır, en tenha RelocateTopFraction kadarından biri rastgele
-- seçilir (hep aynı köşe olmasın). Hemen kapanacak halka son çare. Yeni yeri gizlidir, kısa süre vurulamaz, donma ve ısı sıfırlanır.
function Match:_relocate(tank, now: number)
	local candidates = {}
	for _, cell in self.grid:openCells(self.ringsClosed) do
		local step = self.grid:closeStepOf(cell.cx, cell.cz)
		local x, z = self.grid:cellCenter(cell.cx, cell.cz)
		local nearest = math.huge
		for _, other in self:aliveTanks() do
			if other ~= tank then
				nearest = math.min(nearest, (other.x - x) ^ 2 + (other.z - z) ^ 2)
			end
		end
		local score = nearest * (if step ~= nil and step <= self.ringsClosed + 1 then 0.1 else 1)
		table.insert(candidates, { cell = cell, score = score })
	end
	if #candidates > 0 then
		table.sort(candidates, function(a, b)
			return a.score > b.score
		end)
		local pool = math.max(1, math.floor(#candidates * self.config.Match.RelocateTopFraction + 0.5))
		local pick = candidates[self.rng:NextInteger(1, math.min(pool, #candidates))].cell
		tank.x, tank.z = self.grid:cellCenter(pick.cx, pick.cz)
	end
	tank.frozenUntil = 0
	tank.heat, tank.heatAt = 0, now
	tank.shieldUntil = now + self.config.Match.RespawnShieldSeconds
	tank.lastMoveAt = now
	tank.pushedAt = now -- yoldaki eski konumlu hareketlere Correct gitmesin
	self.lastSeen[tank.id] = nil
end

-- ===== İzleme
-- İzleme: elenmiş (çıkmamış) gerçek oyuncuların kimlikleri ve hayattaki tankların canlı konumu.
-- Sahibin isteği: elenen oyuncu rakipleri saydam görür. Hayattaki oyunculara bu veri GİTMEZ.
function Match:spectatorIds()
	local list = {}
	for _, tank in self.order do
		if not tank.alive and not tank.isBot and not tank.left then
			table.insert(list, tank.id)
		end
	end
	return list
end

-- Donması yeni bitmiş, saydamlaşarak kaybolan tankların canlı konumu (herkese; FadeSeconds boyunca)
function Match:fadingSnapshot(now: number)
	local tanks = {}
	for _, tank in self:aliveTanks() do
		if tank.frozenUntil > 0 and now >= tank.frozenUntil and now < tank.frozenUntil + self.config.Match.FadeSeconds then
			table.insert(tanks, { id = tank.id, x = tank.x, z = tank.z, h = tank.h })
		end
	end
	return tanks
end

-- Kalkanlı tanklar herkese görünür (sahibin isteği, 2026-11-18): kutudan Barrier ya da vurulunca yeniden doğma koruması
-- sürerken konumları herkese gider; istemci kalkan bitmeden yanıp söndürür, bitince tank yine görünmez olur.
function Match:shieldSnapshot(now: number)
	local tanks = {}
	for _, tank in self:aliveTanks() do
		local barrier = tank.powers.Barrier
		local barrierUntil = if type(barrier) == "number" and barrier > now then barrier else 0
		local untilAt = math.max(tank.shieldUntil, barrierUntil)
		if untilAt > now then
			table.insert(tanks, { id = tank.id, x = tank.x, z = tank.z, h = tank.h, untilAt = untilAt })
		end
	end
	return tanks
end

-- Dinleyicinin duyduğu motorlar: HearRadius içinde, son MovingSeconds'ta hareket etmiş rakipler, Jitter sapmalı konumla
function Match:hearing(listenerId: string, now: number)
	local listener = self.tanks[listenerId]
	local cfg = self.config.Hearing
	local heard = {}
	if not listener then
		return heard
	end
	for _, tank in self:aliveTanks() do
		local dx, dz = tank.x - listener.x, tank.z - listener.z
		if tank ~= listener and now - tank.movedAt <= cfg.MovingSeconds and dx * dx + dz * dz <= cfg.HearRadius * cfg.HearRadius then
			local angle = self.rng:NextNumber() * 2 * math.pi
			local radius = self.rng:NextNumber() * cfg.Jitter
			table.insert(heard, { id = tank.id, x = tank.x + math.cos(angle) * radius, z = tank.z + math.sin(angle) * radius })
		end
	end
	return heard
end

function Match:ghostSnapshot()
	local tanks = {}
	for _, tank in self:aliveTanks() do
		table.insert(tanks, { id = tank.id, x = tank.x, z = tank.z, h = tank.h, frozen = self:isFrozen(tank) })
	end
	return { tanks = tanks }
end

-- Maç sürerken sıralama (erken elenenin paneli için): hayattakiler önce ve sırasız (place = nil), elenenler sırasıyla
function Match:standings()
	local list = {}
	for _, tank in self.order do
		table.insert(list, { id = tank.id, name = tank.name, slot = tank.slot, place = if tank.alive then nil else tank.place })
	end
	table.sort(list, function(a, b)
		local pa, pb = a.place or 0, b.place or 0
		if pa ~= pb then
			return pa < pb
		end
		return a.slot < b.slot
	end)
	return list
end

-- Bir tank vurulmadan elenir (çıkma ya da DEV): kalanların en sonuncusu sayılır
function Match:_eliminate(tank, now: number)
	tank.place = #self:aliveTanks()
	tank.alive = false
	tank.outAt = now
	if #self:aliveTanks() <= 1 and self.phase ~= "Intro" then
		self:_finish(now)
	else
		self:_broadcastState()
	end
end

-- ===== DEV (sadece Studio test paneli; server/DevTools üzerinden)
-- Fazı hemen bitirir; savaşta sıradaki halkayı hemen kapatır
function Match:devSkipPhase()
	if self.phase == "Battle" then
		self.zoneNextAt = self.time
		self.zoneWarned = true
	else
		self.phaseEndsAt = 0
	end
end

-- Güç ver (kutu almış gibi değil: duyuru yok, sadece kendi özeti gider)
function Match:devGivePower(id: string, kind: string): boolean
	local tank = self.tanks[id]
	if not tank or not tank.alive or not table.find(self.config.PowerUps.Kinds, kind) then
		return false
	end
	self:_grantPower(tank, kind)
	self:_sendPowers(tank)
	return true
end

-- DEV: gerçek bir isabet oluşturur (can, ışınlanma, kalkan, enkaz denemek için). Vuran tank hedefin hemen yanına,
-- ona bakacak şekilde konur ve ateş eder. me = true: başka bir tank BİZİ vurur; false: biz bir rakibi vururuz.
function Match:devHit(id: string, me: boolean): boolean
	local tank = self.tanks[id]
	if not tank or not tank.alive or self.phase ~= "Battle" then
		return false
	end
	local other
	for _, candidate in self:aliveTanks() do
		if candidate ~= tank and self.time >= candidate.shieldUntil then
			other = candidate
			break
		end
	end
	if not other then
		return false
	end
	local shooter, target = if me then other else tank, if me then tank else other
	-- hedefin 6 stud ötesine (namlu ucu 4.3 ileride), önü en açık yöne; vuran hedefe bakar. Yön (heading h): (-sin h, -cos h)
	local h, longest = target.h, -1
	for turn = 0, 3 do
		local angle = target.h + turn * math.pi / 2
		local free = self.grid:rayToWall(target.x, target.z, -math.sin(angle), -math.cos(angle), 20, self.ringsClosed)
		if free > longest then
			h, longest = angle, free
		end
	end
	shooter.x, shooter.z = target.x - math.sin(h) * 6, target.z - math.cos(h) * 6
	shooter.h = h + math.pi
	shooter.frozenUntil, shooter.heat = 0, 0
	if not me then
		self:_sendOwnTank(shooter)
	end
	return self:onFire(shooter.id, self.time)
end

-- Tankın yanındaki açık hücreye kutu koyar (alma ve duyuruyu denemek için)
function Match:devCrateNear(id: string): boolean
	local tank = self.tanks[id]
	if not tank or not tank.alive then
		return false
	end
	local cx, cz = self.grid:worldToCell(tank.x, tank.z)
	for _, dir in DIRECTIONS do
		local nx, nz = cx + dir[1], cz + dir[2]
		if not self.grid:isWall(nx, nz, self.ringsClosed) then
			local x, z = self.grid:cellCenter(nx, nz)
			self.nextCrateId += 1
			table.insert(self.crates, { id = self.nextCrateId, cx = nx, cz = nz, x = x, z = z })
			self:_broadcastCrates()
			return true
		end
	end
	return false
end

-- Bu tank kazanır: diğer hayattakiler 2. olarak elenir, sonraki update maçı bitirir
function Match:devWin(id: string)
	local tank = self.tanks[id]
	if not tank or not tank.alive or self.phase == "Ended" or self.phase == "Done" then
		return false
	end
	for _, other in self:aliveTanks() do
		if other ~= tank then
			other.alive = false
			other.place = 2
			other.outAt = self.time
		end
	end
	self:_broadcastState()
	return true
end

-- Bu tank elenir (izleme modu denemesi): kalanların en sonuncusu sayılır
function Match:devLose(id: string)
	local tank = self.tanks[id]
	if not tank or not tank.alive or self.phase == "Ended" or self.phase == "Done" then
		return false
	end
	self:_eliminate(tank, self.time)
	self:_sendOwnTank(tank)
	return true
end

-- Maç ortasında çıkan oyuncu kaybetmiş sayılır (kalanların en sonuncusu); tankı yok olur, yerine bot girmez
function Match:onLeave(id: string, now: number)
	local tank = self.tanks[id]
	if not tank or not tank.alive or self.phase == "Ended" or self.phase == "Done" then
		return
	end
	tank.left = true
	self.emit("all", "Left", { id = id })
	self:_eliminate(tank, now)
end

return Match
