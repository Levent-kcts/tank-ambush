-- Güç kutuları (gerçek zamanlı, 2026-10-24): süreyle doğma, alma (herkese duyuru, konum ele verilir), Speed (hız doğrulaması),
-- Barrier (ilk mermi durur), Triple (3 mermi, bir kez), Ricochet (2 sekme, atana zararsız), süreler saniye, kapanan halkada kutu kalkar, gizlilik.
local S = require("./stubs")
local Config = require("./Config")
local Maps = require("./Maps")
local MazeGrid = require("./MazeGrid")
local Match = require("./Match")
local Shots = require("./Shots")
local PowerUps = require("./PowerUps")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

local grid = MazeGrid.new(Maps.ConcreteMaze, Config.Maze.CellSize)

local function newMatch(seed)
	local events = {}
	local match = Match.new({
		grid = grid,
		config = Config,
		mapId = "ConcreteMaze",
		participants = {
			{ id = "p1", name = "Player" },
			{ id = "d1", name = "Dummy 1", isBot = true },
			{ id = "d2", name = "Dummy 2", isBot = true },
			{ id = "d3", name = "Dummy 3", isBot = true },
		},
		now = 0,
		lives = 1, -- tek isabet kuralı (3 can matchtest'te)
		rng = S.Random.new(seed),
		emit = function(target, kind, payload)
			table.insert(events, { target = target, kind = kind, payload = payload })
		end,
	})
	return match, events
end

local function find(events, kind, target)
	for index = #events, 1, -1 do
		local event = events[index]
		if event.kind == kind and (target == nil or event.target == target) then
			return event
		end
	end
	return nil
end

local function placeAt(tank, cx, cz, h)
	tank.x, tank.z = grid:cellCenter(cx, cz)
	tank.h = h
end

local START = Config.Match.IntroSeconds -- savaşın başladığı an
local FIRST = START + Config.PowerUps.FirstAfterSeconds -- ilk kutunun çıktığı an

-- ===== Doğma: tur başladıktan FirstAfterSeconds sonra kutu çıkar, tanklara uzak, hemen kapanmayan hücrede
for seed = 1, 20 do
	local match, events = newMatch(seed)
	match:update(START)
	check(#match.crates == 0, `seed {seed}: no crate at round start`)
	match:update(FIRST)
	check(#match.crates == 1, `seed {seed}: a crate should spawn FirstAfterSeconds into the round`)
	local crate = match.crates[1]
	if crate then
		check(not grid:isWall(crate.cx, crate.cz, 0), "crate must be on floor")
		local closeStep = grid:closeStepOf(crate.cx, crate.cz)
		check(closeStep == nil or closeStep > 1, "crate must not be in the ring that closes next")
		local minDistance = Config.PowerUps.MinTankDistanceCells * Config.Maze.CellSize
		for _, tank in match.order do
			check((tank.x - crate.x) ^ 2 + (tank.z - crate.z) ^ 2 >= minDistance * minDistance - 1e-6, "crate too close to a tank")
		end
	end
	local cratesEvent = find(events, "Crates", "all")
	check(cratesEvent ~= nil and #cratesEvent.payload.crates == #match.crates, "Crates event should list the crates")
	for _, entry in cratesEvent and cratesEvent.payload.crates or {} do
		check(entry.x and entry.z and entry.id, "crate entry needs id and position")
	end
	match:update(FIRST + Config.PowerUps.SpawnEverySeconds)
	check(#match.crates == 2, `seed {seed}: another crate every SpawnEverySeconds`)
end

-- ===== Doluyken en eskisi kalkar, yenisi yine çıkar
do
	local match = newMatch(3)
	match:update(START)
	local before = match.nextCrateId
	for _ = 1, 5 do
		check(match:_spawnCrate(), "a crate spawns")
	end
	check(match.nextCrateId == before + 5, "5 spawns -> 5 new crates")
	check(#match.crates == Config.PowerUps.MaxActive, "no more than MaxActive crates")
end

-- ===== Tamamen rastgele: 4 güç de çıkar, aşağı yukarı eşit
do
	local counts = {}
	local m = newMatch(21)
	m:update(START)
	for _ = 1, 400 do
		local tank = m.tanks.d1
		tank.powers = {}
		m.crates = { { id = 1, cx = 1, cz = 1, x = tank.x, z = tank.z } }
		local kind = m:_checkPickup(tank)
		counts[kind] = (counts[kind] or 0) + 1
	end
	for _, kind in Config.PowerUps.Kinds do
		check((counts[kind] or 0) > 60, `{kind} should come out about 1/4 of the time (got {counts[kind] or 0}/400)`)
	end
end

-- ===== Alma: oyuncu kutuya gelir; herkes duyar, kutu kalkar, bilinen konum kutu olur
local match, events = newMatch(7)
match:update(START)
match:update(FIRST)
local crate = match.crates[1]
local p1 = match.tanks.p1
p1.x, p1.z = crate.x + 1, crate.z
p1.lastMoveAt = FIRST
check(match:onMove("p1", crate.x, crate.z, p1.h, FIRST + 0.2), "move onto crate should be accepted")
local pickup = find(events, "PowerPickup", "all")
check(pickup ~= nil and pickup.payload.id == "p1", "pickup should be announced to everyone")
check(pickup and pickup.payload.x == crate.x and pickup.payload.z == crate.z, "pickup reveals the crate position")
check(pickup and table.find(Config.PowerUps.Kinds, pickup.payload.kind) ~= nil, "pickup kind must be one of the four")
check(#match.crates == 0, "picked crate is removed")
check(#find(events, "Crates", "all").payload.crates == 0, "clients are told the crate is gone")
check(find(events, "Powers", "p1") ~= nil, "picker gets own power summary")
check(match.lastSeen.p1.x == crate.x and match.lastSeen.p1.z == crate.z, "bots learn the picker's position")
local kind = pickup and pickup.payload.kind
if kind == "Triple" then
	check(p1.powers.Triple == true, "Triple stored")
elseif kind then
	local duration = Config.PowerUps.Durations[kind]
	check(math.abs(p1.powers[kind] - (FIRST + 0.2 + duration)) < 1e-6, `{kind} lasts {duration} seconds`)
end

-- Bot da alır (sunucu içi hareket)
do
	local m, ev = newMatch(11)
	m:update(START)
	m:update(FIRST)
	local c = m.crates[1]
	check(m:botMove("d1", c.x, c.z, 0), "bot move accepted")
	local event = find(ev, "PowerPickup", "all")
	check(event ~= nil and event.payload.id == "d1", "bot pickup announced")
	check(find(ev, "Powers", "d1") == nil, "bots get no network events")
end

-- ===== Speed: hızlı tankın hareketi kabul, normal tankınki reddedilir (aynı mesafe ve süre)
do
	local function tryMove(withSpeed: boolean): boolean
		local m = newMatch(5)
		m:update(START)
		m.crates = {}
		local tank = m.tanks.p1
		placeAt(tank, 2, 2, -math.pi / 2) -- doğuya bakar, koridor açık
		tank.lastMoveAt = 10
		tank.powers = if withSpeed then { Speed = 999 } else {}
		local x, z = grid:cellCenter(3, 2)
		return m:onMove("p1", x, z, tank.h, 10.3)
	end
	check(not tryMove(false), "10 studs in 0.3 s is too fast without Speed")
	check(tryMove(true), "10 studs in 0.3 s is fine with Speed")
	check(PowerUps.tankConfig(Config.Tank, { Speed = 1 }).Speed > Config.Tank.Speed, "Speed boosts tank config")
	check(PowerUps.tankConfig(Config.Tank, {}) == Config.Tank, "no Speed keeps base config")
end

-- ===== Shots: Barrier mermiyi durdurur (arkadaki tank da kurtulur), Triple 3 mermi atar
do
	local x1, z1 = grid:cellCenter(2, 2)
	local x2, z2 = grid:cellCenter(4, 2)
	local x3, z3 = grid:cellCenter(5, 2)
	local east = -math.pi / 2
	local opts = { tripleSpread = math.rad(12), bounces = 2 }
	local shooter = { id = "a", x = x1, z = z1, h = east, powers = {} }
	local shielded = { id = "b", x = x2, z = z2, h = 0, powers = { Barrier = 99 } }
	local behind = { id = "c", x = x3, z = z3, h = 0, powers = {} }
	local shots, hits, broken = Shots.fire(grid, 0, shooter, { shielded, behind }, Config.Tank.HitRadius, 250, opts)
	check(not hits.b and not hits.c, "barrier blocks the bullet; tank behind is safe too")
	check(shots[1].blockedId == "b" and shots[1].hitId == nil and broken.b, "shot records the block and the barrier breaks")
	shielded.powers = {}
	shots, hits = Shots.fire(grid, 0, shooter, { shielded, behind }, Config.Tank.HitRadius, 250, opts)
	check(hits.b and not hits.c, "without barrier the first tank is hit")
	shooter.powers = { Triple = true }
	shots = Shots.fire(grid, 0, shooter, { shielded }, Config.Tank.HitRadius, 250, opts)
	check(#shots == 3, "Triple fires 3 bullets")
end

-- ===== Ricochet: duvardan seker, sektikten sonra karşısına çıkan tankı vurur, atanı vurmaz; süresi saniye
do
	local x1, z1 = grid:cellCenter(2, 2)
	local x2, z2 = grid:cellCenter(2, 4)
	local north = 0 -- (2,1) dış duvar: mermi geri döner, atanın içinden geçip güneye gider
	local shooter = { id = "a", x = x1, z = z1, h = north, powers = {} }
	local target = { id = "b", x = x2, z = z2, h = math.pi, powers = {} }
	local opts = { tripleSpread = 0, bounces = Config.PowerUps.RicochetBounces }
	local shots, hits = Shots.fire(grid, 0, shooter, { target }, Config.Tank.HitRadius, 250, opts)
	check(not hits.b and #shots[1].path == 2, "plain bullet stops at the wall")
	shooter.powers = { Ricochet = 99 }
	shots, hits = Shots.fire(grid, 0, shooter, { target }, Config.Tank.HitRadius, 250, opts)
	check(hits.b, "ricochet bullet bounces back and hits the tank behind the shooter")
	check(not hits.a, "ricochet never hurts its shooter")
	check(#shots[1].path == 3, "path has the bounce point")
	shots = Shots.fire(grid, 0, shooter, {}, Config.Tank.HitRadius, 250, opts)
	check(#shots[1].path <= 2 + Config.PowerUps.RicochetBounces, "at most RicochetBounces bounces")
	local m = newMatch(13)
	m:update(START)
	m:_grantPower(m.tanks.p1, "Ricochet")
	check(m.tanks.p1.powers.Ricochet == START + Config.PowerUps.Durations.Ricochet, "Ricochet lasts Durations.Ricochet seconds")
	m:update(START + Config.PowerUps.Durations.Ricochet + 0.1)
	check(m.tanks.p1.powers.Ricochet == nil, "Ricochet expires")
end

-- ===== Maçta: kalkanlı tank vurulmaz ve tur sürer; Triple bir kez kullanılır, isabetler bir kez sayılır
do
	local m, ev = newMatch(9)
	m:update(START)
	m.crates = {}
	placeAt(m.tanks.p1, 2, 2, -math.pi / 2)
	placeAt(m.tanks.d1, 4, 2, math.pi / 2) -- p1'e bakar
	placeAt(m.tanks.d2, 2, 12, 0)
	placeAt(m.tanks.d3, 12, 12, 0)
	m.tanks.p1.powers = { Barrier = START + 10, Triple = true }
	check(m:onFire("d1", START + 1), "d1 fires at p1")
	check(m.tanks.p1.alive and m.phase == "Battle", "barrier tank survives, the round goes on")
	check(m.tanks.p1.powers.Barrier == nil, "barrier breaks after stopping a bullet")
	check(find(ev, "Shot", "all").payload.blocked[1].id == "p1", "Shot tells everyone where the barrier broke")
	check(m:onFire("p1", START + 2), "p1 fires back")
	check(not m.tanks.d1.alive, "p1 hits d1")
	check(m.tanks.p1.powers.Triple == nil, "Triple is used up")
	check(m.tanks.p1.hits == 1, "triple hits on one target count once")
end

-- ===== Vurulmayan kalkan süresi dolunca gider
do
	local m = newMatch(10)
	m:update(START)
	m:_grantPower(m.tanks.p1, "Barrier")
	m:update(START + Config.PowerUps.Durations.Barrier - 0.1)
	check(m.tanks.p1.powers.Barrier ~= nil, "unused barrier stays until its time is up")
	m:update(START + Config.PowerUps.Durations.Barrier + 0.1)
	check(m.tanks.p1.powers.Barrier == nil, "barrier expires after Durations.Barrier seconds")
end

-- ===== Küçülme: kapanan hücredeki kutu kalkar
do
	local m, ev = newMatch(4)
	m:update(START)
	local outer = nil
	for _, cell in grid:openCells(0) do
		if grid:closeStepOf(cell.cx, cell.cz) == 1 then
			outer = cell
			break
		end
	end
	local x, z = grid:cellCenter(outer.cx, outer.cz)
	m.crates = { { id = 99, cx = outer.cx, cz = outer.cz, x = x, z = z } }
	m:_closeRing()
	check(#m.crates == 0, "crate in closed ring is removed")
	check(#find(ev, "Crates", "all").payload.crates == 0, "clients told about removed crate")
end

-- ===== Gizlilik: Shot ve Ended dışında herkese giden olaylarda tank konumu yok
for _, event in events do
	if event.target == "all" and event.kind ~= "Shot" and event.kind ~= "Ended" then
		for _, tank in event.payload.tanks or {} do
			check(tank.x == nil, `{event.kind} leaked a position`)
		end
	end
end

print("powertest done")
