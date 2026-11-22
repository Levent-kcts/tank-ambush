-- Match durum makinesi (gerçek zamanlı, 2026-10-24): faz akışı, gizlilik (rakip konumu yalnız Shot/Ended'da), hareket doğrulaması,
-- ateş ve donma, vurulanın elenmesi (tursuz, kesintisiz), süreyle alan kapanması, saydamlaşma ve duyma, güç süreleri, çıkan oyuncu, sonsuz maç koruması.
local Config = require("./Config")
local Maps = require("./Maps")
local MazeGrid = require("./MazeGrid")
local Match = require("./Match")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

local grid = MazeGrid.new(Maps.ConcreteMaze, Config.Maze.CellSize)

local function newMatch(participants)
	local events = {}
	local match = Match.new({
		grid = grid,
		config = Config,
		mapId = "ConcreteMaze",
		participants = participants,
		now = 0,
		lives = 1, -- bu testler tek isabet kuralını sınar; 3 can ayrı bölümde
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

local four = {
	{ id = "p1", name = "Player" },
	{ id = "d1", name = "Dummy 1", isBot = true },
	{ id = "d2", name = "Dummy 2", isBot = true },
	{ id = "d3", name = "Dummy 3", isBot = true },
}

-- ===== Ana akış
local match, events = newMatch(four)
check(match.phase == "Intro", "match should start in Intro")
check(find(events, "YourTank", "p1") ~= nil, "player should receive own tank")
check(find(events, "YourTank", "d1") == nil, "bots get no network events")
match:update(Config.Match.IntroSeconds - 0.1)
check(match.phase == "Intro", "Intro should not end early")
local t = Config.Match.IntroSeconds
match:update(t)
check(match.phase == "Battle", "Intro -> Battle")
check(match.zoneNextAt == t + Config.Zone.CloseAfterSeconds, "zone starts closing CloseAfterSeconds after the battle starts")

-- Hareket: ışınlanma reddedilir ve Correct gider; küçük yasal adım kabul edilir
local p1 = match.tanks.p1
local startX, startZ = p1.x, p1.z
check(not match:onMove("p1", p1.x + 60, p1.z, p1.h, t + 0.1), "teleport must be rejected")
check(find(events, "Correct", "p1") ~= nil, "rejected move must send Correct")
check(p1.x == startX, "rejected move must not change position")
local stepX, stepZ = p1.x - math.sin(p1.h) * 1, p1.z - math.cos(p1.h) * 1
check(match:onMove("p1", stepX, stepZ, p1.h, t + 0.1), "small legal move must be accepted")
check(not match:onMove("p1", stepX, stepZ, p1.h + 3, t + 0.15), "instant 180 turn must be rejected")
check(not match:onMove("p1", 0 / 0, stepZ, p1.h, t + 0.2), "NaN must be rejected")
match:onMove("p1", startX, startZ, p1.h, t + 0.3) -- doğma noktasına geri

-- Gizlilik: atıştan önce herkese giden olaylarda konum yok
for _, event in events do
	if event.target == "all" then
		for _, tank in event.payload.tanks or {} do
			check(tank.x == nil, `{event.kind} leaked a position before any shot`)
		end
	end
end

-- Iska: ateş eden donar (hareket ve ikinci ateş yok), Shot herkese gider ama sadece atanın konumunu içerir
local d1 = match.tanks.d1
placeAt(d1, 2, 6, 0) -- p1'in koridorunda değil
check(match:onFire("p1", t + 1), "fire should be accepted")
local shot = find(events, "Shot", "all")
check(shot and shot.payload.id == "p1" and #shot.payload.victims == 0, "miss: Shot event without victims")
check(shot and shot.payload.frozenUntil == t + 1 + Config.Match.FreezeSeconds, "shooter frozen for FreezeSeconds")
check(not match:onMove("p1", startX + 0.5, startZ, p1.h, t + 1.2), "frozen tank cannot move")
check(not match:onFire("p1", t + 1.3), "frozen tank cannot fire again")
check(match.lastSeen.p1 and match.lastSeen.p1.at == t + 1, "shooter becomes public knowledge (bots)")
check(match.phase == "Battle", "a miss changes nothing else")

-- İsabet: vurulan elenir, maç kesintisiz sürer (tur yok), alan isabetle kapanmaz
t += 1 + Config.Match.FreezeSeconds
placeAt(d1, 5, 2, 0) -- p1 doğuya bakıyor, aynı koridor
check(match:onFire("p1", t), "fire after freeze should be accepted")
shot = find(events, "Shot", "all")
check(shot and #shot.payload.victims == 1 and shot.payload.victims[1].id == "d1", "d1 should be hit")
check(not d1.alive and d1.place == 4 and d1.outAt == t, "first one hit is 4th")
check(match.phase == "Battle" and match.ringsClosed == 0, "a hit does not stop the match or close a ring")

-- Aynı hücreye itilecek iki tank ayrı hücrelere gider
do
	local m = newMatch({ { id = "a", name = "A", isBot = true }, { id = "b", name = "B", isBot = true } })
	m:update(Config.Match.IntroSeconds)
	placeAt(m.tanks.a, 2, 2, 0)
	m.tanks.b.x, m.tanks.b.z = m.tanks.a.x + 0.5, m.tanks.a.z
	m:_closeRing()
	local a, b = m.tanks.a, m.tanks.b
	check((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 >= (Config.Tank.HitRadius * 2) ^ 2, "pushed tanks must not overlap")
	for _, tank in m:aliveTanks() do
		check(not grid:pointInWall(tank.x, tank.z, 1), `{tank.id} left inside closed ring`)
	end
end

-- Halka kapanınca SADECE itilen tank konum alır (push), kayma süresince eski konumlu hareketine Correct gitmez
do
	local m, ev = newMatch({ { id = "a", name = "A" }, { id = "b", name = "B" } })
	m:update(Config.Match.IntroSeconds)
	local outer, inner
	for _, cell in grid:openCells(0) do
		local step = grid:closeStepOf(cell.cx, cell.cz)
		if step == 1 and not outer then
			outer = cell
		elseif (step == nil or step >= 3) and not inner then
			inner = cell
		end
	end
	placeAt(m.tanks.a, outer.cx, outer.cz, 0)
	placeAt(m.tanks.b, inner.cx, inner.cz, 0)
	local before = #ev
	m.time = 30
	m:_closeRing()
	local toA, toB
	for index = before + 1, #ev do
		local event = ev[index]
		if event.kind == "YourTank" then
			if event.target == "a" then
				toA = event
			elseif event.target == "b" then
				toB = event
			end
		end
	end
	check(toA and toA.payload.push == true, "pushed tank gets its new position with push = true")
	check(toB == nil, "tanks that were not pushed get no position (no snap back)")
	local corrections = 0
	for _, event in ev do
		if event.kind == "Correct" then
			corrections += 1
		end
	end
	local oldX, oldZ = grid:cellCenter(outer.cx, outer.cz)
	check(not m:onMove("a", oldX + 0.5, oldZ, 0, 30.1), "stale move during the slide is ignored")
	local after = 0
	for _, event in ev do
		if event.kind == "Correct" then
			after += 1
		end
	end
	check(after == corrections, "no Correct during the push slide")
end

-- d2, p1'i vurur -> p1 3. ve izleyici olur
local d2, d3 = match.tanks.d2, match.tanks.d3
placeAt(p1, 9, 6, math.pi / 2)
placeAt(d2, 5, 6, -math.pi / 2)
placeAt(d3, 7, 9, 0) -- yukarı bakar: (7,8) açık, (7,7) duvar
check(match:onFire("d2", t + 2), "d2 fires")
check(not p1.alive and p1.place == 3, "p1 is 3rd")
local spectators = match:spectatorIds()
check(#spectators == 1 and spectators[1] == "p1", "eliminated human becomes the only spectator")
for _, ghost in match:ghostSnapshot().tanks do
	check(match.tanks[ghost.id].alive, "ghost snapshot must contain only alive tanks")
end

-- d2 donması bitince d3'ü vurur -> maç biter
t += 2 + Config.Match.FreezeSeconds
match:update(t)
check(match.phase == "Battle", "still one battle")
placeAt(d2, 5, 6, -math.pi / 2)
placeAt(d3, 9, 6, 0)
check(match:onFire("d2", t + 0.1), "d2 fires again after its freeze")
check(match.phase == "Finale", "last hit -> short Finale (the hit is visible before the end screen)")
match:update(t + 0.1 + Config.Match.FinaleSeconds - 0.1)
check(match.phase == "Finale", "Finale lasts FinaleSeconds")
t += 0.1 + Config.Match.FinaleSeconds
match:update(t)
check(match.phase == "Ended", "one tank left -> Ended after Finale")
check(d2.place == 1 and d3.place == 2, "last tank wins")
local ended = find(events, "Ended", "all")
check(ended and #ended.payload.placements == 4 and ended.payload.placements[1].id == "d2", "placements sorted, winner first")
match:update(t + Config.Match.EndedSeconds)
check(match.phase == "Done", "Ended -> Done")

-- ===== Alan: CloseAfterSeconds sonra uyarı, halka kapanır, sonra CloseEverySeconds'ta bir
do
	local m, ev = newMatch({ { id = "a", name = "A", isBot = true }, { id = "b", name = "B", isBot = true } })
	local t0 = Config.Match.IntroSeconds
	m:update(t0)
	local zone = Config.Zone
	m:update(t0 + zone.CloseAfterSeconds - zone.WarningSeconds - 0.1)
	check(find(ev, "ZoneWarning", "all") == nil, "no warning too early")
	m:update(t0 + zone.CloseAfterSeconds - zone.WarningSeconds + 0.1)
	check(find(ev, "ZoneWarning", "all") ~= nil and m.ringsClosed == 0, "warning before the ring closes")
	m:update(t0 + zone.CloseAfterSeconds + 0.1)
	check(m.ringsClosed == 1, "first ring closes after CloseAfterSeconds")
	m:update(t0 + zone.CloseAfterSeconds + zone.CloseEverySeconds + 0.2)
	check(m.ringsClosed == 2, "next ring closes CloseEverySeconds later")
end

-- ===== Güçler saniyeyle biter; Triple tek atış
do
	local m, ev = newMatch({ { id = "p1", name = "A" }, { id = "d1", name = "B", isBot = true } })
	local t0 = Config.Match.IntroSeconds
	m:update(t0)
	m:devGivePower("p1", "Speed")
	m:devGivePower("p1", "Triple")
	check(m.tanks.p1.powers.Speed == t0 + Config.PowerUps.Durations.Speed, "Speed lasts Durations.Speed seconds")
	m:update(t0 + Config.PowerUps.Durations.Speed + 0.1)
	check(m.tanks.p1.powers.Speed == nil, "Speed expires")
	check(find(ev, "Powers", "p1") ~= nil, "owner is told when powers change")
	placeAt(m.tanks.d1, 2, 6, 0)
	m:onFire("p1", t0 + 11)
	check(m.tanks.p1.powers.Triple == nil, "Triple is used by one shot")
end

-- ===== Saydamlaşma ve duyma: donma bitince FadeSeconds boyunca konum herkese; motor sesi sadece yakın ve hareketli rakipten
do
	local m = newMatch({ { id = "p1", name = "A" }, { id = "d1", name = "B", isBot = true } })
	local t0 = Config.Match.IntroSeconds
	m:update(t0)
	placeAt(m.tanks.p1, 2, 2, 0) -- kuzey duvarına bakar: ıska
	placeAt(m.tanks.d1, 4, 2, 0)
	m:onFire("p1", t0 + 1)
	local freezeEnd = t0 + 1 + Config.Match.FreezeSeconds
	check(#m:fadingSnapshot(freezeEnd - 0.1) == 0, "no fading while still frozen (Shot already showed it)")
	local fading = m:fadingSnapshot(freezeEnd + 0.1)
	check(#fading == 1 and fading[1].id == "p1", "shooter's position is shared while fading")
	check(#m:fadingSnapshot(freezeEnd + Config.Match.FadeSeconds + 0.01) == 0, "fading ends after FadeSeconds")

	-- d1 (2 hücre uzakta) hareket etti: p1 duyar, sapma Jitter içinde; durunca sessiz
	m.time = t0 + 5
	local d1 = m.tanks.d1
	check(m:botMove("d1", d1.x + 1, d1.z, d1.h), "bot moves")
	local heard = m:hearing("p1", t0 + 5.1)
	check(#heard == 1 and heard[1].id == "d1", "nearby moving tank is heard")
	if heard[1] then
		check(math.sqrt((heard[1].x - d1.x) ^ 2 + (heard[1].z - d1.z) ^ 2) <= Config.Hearing.Jitter + 1e-6, "heard position is close but not exact")
	end
	check(#m:hearing("p1", t0 + 5 + Config.Hearing.MovingSeconds + 0.1) == 0, "a tank that stopped is silent")
	placeAt(d1, 12, 12, 0)
	m.time = t0 + 6
	m:botMove("d1", d1.x - 1, d1.z, d1.h)
	check(#m:hearing("p1", t0 + 6.1) == 0, "far tanks are not heard")
end

-- ===== 3 can: vurulan can kaybeder, gizli yere ışınlanır, kısa süre vurulamaz; son canında elenir
do
	local events = {}
	local m = Match.new({
		grid = grid,
		config = Config,
		mapId = "ConcreteMaze",
		participants = {
			{ id = "a", name = "A", isBot = true },
			{ id = "b", name = "B" },
			{ id = "c", name = "C", isBot = true },
		},
		now = 0,
		emit = function(target, kind, payload)
			table.insert(events, { target = target, kind = kind, payload = payload })
		end,
	})
	local now = Config.Match.IntroSeconds
	m:update(now)
	local a, b, c = m.tanks.a, m.tanks.b, m.tanks.c
	check(b.lives == Config.Match.Lives and Config.Match.Lives == 3, "tanks start with 3 lives")
	placeAt(c, 12, 12, 0)

	-- 1. isabet: elenmez, ışınlanır, yeni yeri Shot'ta yok
	placeAt(a, 2, 2, -math.pi / 2)
	placeAt(b, 5, 2, 0)
	local hitX, hitZ = b.x, b.z
	check(m:onFire("a", now + 1), "a fires")
	now += 1
	local shot = find(events, "Shot", "all")
	check(b.alive and b.lives == 2 and m.phase == "Battle", "first hit costs one life, the tank stays in")
	check(#shot.payload.victims == 0 and #shot.payload.hurt == 1, "hurt tank is not a victim")
	check(shot.payload.hurt[1].x == hitX and shot.payload.hurt[1].z == hitZ, "Shot carries where it was hit, not where it went")
	check(b.x ~= hitX or b.z ~= hitZ, "hurt tank is moved away")
	check(not grid:pointInWall(b.x, b.z, m.ringsClosed), "moved inside open floor")
	check(m.lastSeen.b == nil, "new position is secret")
	local own = find(events, "YourTank", "b")
	check(own ~= nil and own.payload.x == b.x and own.payload.z == b.z and own.payload.lives == 2, "owner alone learns the new position")
	local function nearestOther(x, z)
		return math.min(math.sqrt((a.x - x) ^ 2 + (a.z - z) ^ 2), math.sqrt((c.x - x) ^ 2 + (c.z - z) ^ 2))
	end
	check(nearestOther(b.x, b.z) >= 3 * grid.CellSize, "moved to a quiet spot, far from everyone")
	-- rastgele: aynı durumdan ışınlanmalar hep aynı hücre değil
	local spots = {}
	for _ = 1, 12 do
		m:_relocate(b, now)
		spots[`{b.x},{b.z}`] = true
		check(nearestOther(b.x, b.z) >= 3 * grid.CellSize, "every random spot is quiet")
	end
	local count = 0
	for _ in spots do
		count += 1
	end
	check(count >= 3, "relocation is random among the quiet spots")

	-- kalkan: ışınlanınca vurulamaz, süre bitince vurulur
	local function lineUp()
		a.frozenUntil, a.heat = 0, 0
		b.x, b.z, b.h = a.x - 0.5, a.z, 0
	end
	check(now < b.shieldUntil, "shield is up right after the hit")
	-- kalkanlıyken herkese görünür (konum shieldSnapshot ile), kalkan bitince görünmez
	local snap = m:shieldSnapshot(now)
	check(#snap == 1 and snap[1].id == "b" and snap[1].x == b.x and snap[1].untilAt == b.shieldUntil, "shielded tank is visible to everyone")
	check(#m:shieldSnapshot(b.shieldUntil + 0.01) == 0, "visible no more when the respawn shield ends")
	c.powers.Barrier = now + 5
	local withBarrier = m:shieldSnapshot(now)
	check(#withBarrier == 2, "a Barrier power also makes the tank visible")
	check(#m:shieldSnapshot(now + 5.01) == 0, "visible no more when the Barrier expires")
	c.powers.Barrier = nil
	lineUp()
	m:onFire("a", now)
	check(b.lives == 2, "shielded tank cannot be hit")

	now = b.shieldUntil + 0.1
	lineUp()
	m:onFire("a", now)
	check(b.lives == 1, "hit again after the shield ends")

	now = b.shieldUntil + 0.1
	lineUp()
	m:onFire("a", now)
	check(not b.alive and b.lives == 0 and b.place == 3, "third hit eliminates")
	check(#find(events, "Shot", "all").payload.victims == 1, "eliminated tank is a victim")
end

-- ===== DEV isabetleri: "Get hit" ve "Hit a bot" gerçek bir isabet oluşturur (can gider, ışınlanır)
do
	for _, me in { true, false } do
		for seed = 1, 6 do
			local m = Match.new({
				grid = grid,
				config = Config,
				mapId = "ConcreteMaze",
				participants = { { id = "p", name = "P" }, { id = "b1", name = "B1", isBot = true }, { id = "b2", name = "B2", isBot = true } },
				now = 0,
				rng = require("./stubs").Random.new(seed),
				emit = function() end,
			})
			m:update(Config.Match.IntroSeconds)
			local ok = m:devHit("p", me)
			local hurtOne = if me then m.tanks.p.lives == 2 else (m.tanks.b1.lives + m.tanks.b2.lives == 5)
			check(ok and hurtOne, `dev hit lands (me={me}, seed={seed})`)
		end
	end
end

-- ===== Aşırı ısınma: art arda çok atış stun yedirir, tempolu atış yedirmez
do
	local m, ev = newMatch({ { id = "a", name = "A" }, { id = "b", name = "B", isBot = true } })
	local cfg = Config.Match
	local now = cfg.IntroSeconds
	m:update(now)
	placeAt(m.tanks.a, 2, 2, 0)
	placeAt(m.tanks.b, 12, 12, 0)
	local a = m.tanks.a
	check(cfg.FreezeSeconds < cfg.HeatCoolSeconds, "spamming must heat faster than it cools")
	local stunnedAt = nil
	for shot = 1, cfg.OverheatShots + 3 do
		now += 0.01
		check(m:onFire("a", now), `spam shot {shot}`)
		if find(ev, "Shot", "all").payload.overheated then
			stunnedAt = shot
			break
		end
		now = a.frozenUntil
	end
	check(stunnedAt ~= nil and stunnedAt <= cfg.OverheatShots + 2, "spamming overheats")
	check(math.abs(a.frozenUntil - (now + cfg.StunSeconds)) < 1e-6, "overheat stuns for StunSeconds")
	check(not m:onFire("a", now + cfg.StunSeconds - 0.1), "stunned tank cannot fire")
	check(m:isFrozen(a, now + cfg.StunSeconds - 0.1), "stunned tank cannot move")
	check(m:onFire("a", now + cfg.StunSeconds + 0.01), "fires again after the stun")

	-- güvenli tempo hiç ısınmaz
	local calm = newMatch({ { id = "a", name = "A" }, { id = "b", name = "B", isBot = true } })
	local t2 = cfg.IntroSeconds
	calm:update(t2)
	placeAt(calm.tanks.a, 2, 2, 0)
	placeAt(calm.tanks.b, 12, 12, 0)
	local calmOk = true
	for _ = 1, 12 do
		t2 += cfg.HeatCoolSeconds
		calm:onFire("a", t2)
		calmOk = calmOk and calm.tanks.a.frozenUntil <= t2 + cfg.FreezeSeconds + 1e-6
	end
	check(calmOk, "calm firing never overheats")
end

-- ===== Çıkan oyuncu: kaybetmiş sayılır, tek kalan hemen kazanır
match, events = newMatch({ { id = "p1", name = "A" }, { id = "p2", name = "B" } })
match:update(Config.Match.IntroSeconds)
match:onLeave("p2", Config.Match.IntroSeconds + 1)
check(match.tanks.p2.place == 2 and not match.tanks.p2.alive, "leaver gets last place")
check(match.phase == "Ended" and match.tanks.p1.place == 1, "remaining player wins at once")

-- ===== Kimse vurulmazsa: bütün halkalar kapanır, MaxMatchSeconds'ta kalanlar berabere (sonsuz maç yok)
match, events = newMatch({ { id = "d1", name = "A", isBot = true }, { id = "d2", name = "B", isBot = true } })
t = 0
local guard = 0
while match.phase ~= "Done" and guard < 10000 do
	t += 0.1
	guard += 1
	match:update(t)
end
check(match.phase == "Done", "match must end")
check(match.ringsClosed == grid.maxRings, "rings should stop at the map's ring count")
check(match.tanks.d1.place == 1 and match.tanks.d2.place == 1, "survivors draw at MaxMatchSeconds")

-- ===== Maç sürerken sıralama (erken elenenin paneli): hayattakiler sırasız ve önce, elenenler sırayla
do
	local live = newMatch(four)
	live.tanks.p1.alive, live.tanks.p1.place = false, 4
	live.tanks.d3.alive, live.tanks.d3.place = false, 3
	local list = live:standings()
	check(#list == 4, "standings list every tank")
	check(list[1].place == nil and list[2].place == nil, "alive tanks come first without a place")
	check(list[3].id == "d3" and list[3].place == 3, "eliminated tanks follow by place (3rd)")
	check(list[4].id == "p1" and list[4].place == 4, "eliminated tanks follow by place (4th)")
end

print("DONE")
