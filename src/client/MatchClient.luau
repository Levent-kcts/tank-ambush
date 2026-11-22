-- İstemcinin maç tarafı: sunucu olaylarını dinler, kendi tankını yürütür (anında tepki), rakipleri SADECE gösterilince çizer.
-- Gerçek zamanlı (2026-10-24): rakipler görünmez; biri ateş edince (Shot) donduğu süre görünür, vurulan patlar.
-- Sunucu olayları: State, YourTank, Correct, Shot, ZoneWarning, Shrink, Ended, Out, Left, Ghosts (sadece elenmişken),
-- Crates (kutu listesi), PowerPickup (biri kutu aldı, herkese), Powers (kendi güçlerimiz), Film (DEV film maçı: izlenen botun konumu). Menü/arama/maç sonu geçişleri App'te.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Maps = require(Shared:WaitForChild("Maps"))
local MazeGrid = require(Shared:WaitForChild("MazeGrid"))
local TankMove = require(Shared:WaitForChild("TankMove"))
local Net = require(Shared:WaitForChild("Net"))
local Progression = require(Shared:WaitForChild("Progression"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local TankView = require(script.Parent.TankView)
local Controls = require(script.Parent.Controls)
local CameraRig = require(script.Parent.CameraRig)
local Hud = require(script.Parent.Hud)
local ShowdownFx = require(script.Parent.ShowdownFx)
local EngineSounds = require(script.Parent.EngineSounds) -- yakındaki hareketli rakiplerin yönlü motor sesi
local Sfx = require(script.Parent.Sfx)
local PowerCrates = require(script.Parent.PowerCrates)
local TankList = require(script.Parent.TankList)
local MapVote = require(script.Parent.MapVote)
local PowerUps = require(Shared:WaitForChild("PowerUps"))

local MatchClient = {}

local player = Players.LocalPlayer
local youId: string? = nil -- kendi tank kimliğimiz: sunucu YourTank ile bildirir (kimlikler yuva tabanlı, "t1"..)
local grids = {} -- [mapId] = MazeGrid
local function gridOf(mapId: string?)
	local id = if mapId and Maps[mapId] then mapId else Config.Maze.MapId
	if not grids[id] then
		grids[id] = MazeGrid.new(Maps[id], Config.Maze.CellSize)
	end
	return grids[id]
end
local grid = gridOf(nil) -- bu maçın haritası (State.mapId ile değişir)

local state = { phase = "Menu", matchId = nil, endsAt = 0, rings = 0 }
local callbacks = { onMatchStarted = function() end, onMatchEnded = function(_info) end }
-- frozenUntil: ateş edince bu ana (sunucu zamanı) kadar donuk ve ateş edemez
-- lives: kalan can; heat/heatAt: namlu ısısı (sunucuyla aynı hesap); brokenUntil: aşırı ısınıp bozuldu; shieldUntil: vurulup ışınlandı, vurulamaz
local own = { x = 0, z = 0, h = 0, alive = false, frozenUntil = 0, inMatch = false, powers = {} :: any, lives = 0, heat = 0, heatAt = 0, brokenUntil = 0, shieldUntil = 0 }
local slide: any = nil -- halka kapanınca itilme kayması { fromX, fromZ, toX, toZ, start }
local revealUntil = {} -- [id] = rakip bu ana kadar görünür (ateş etti / vuruldu / kalkanı kırıldı)
local fadeUntil = {} -- [id] = donması bitince bu ana kadar saydamlaşarak görünür (hareket eder, konumu Fading ile gelir)
local fadeTargets = {} -- [id] = { x, z, h } saydamlaşan rakibin sunucudan gelen son konumu
local shieldTargets = {} -- [id] = { x, z, h, untilAt, seenAt } kalkanlı (görünür) rakibin son konumu ve kalkanın bitişi
local FADE_START = 0.35 -- saydamlaşma bu saydamlıktan başlar, 1'e (görünmez) gider
-- Film maçı (DEV, video için): kendi tankımız bir bottur; konumu "Film" ile gelir, girdi kullanılmaz
local film = { active = false, x = 0, z = 0, h = 0 }
local views = {} -- [id] = TankView
local ghostTargets = {} -- [id] = { x, z, h } elendikten sonra izlenen rakiplerin sunucudan gelen son konumu
local info = {} -- [id] = { name, slot, alive }
local lastSend = { at = 0, x = 0, z = 0, h = 0 }
local overview = false -- genel bakış: kısa etiketler + sol üst liste
local tankInput: RemoteEvent
local matchEvent: RemoteEvent

local GOLD = Color3.fromRGB(255, 220, 80)
local RED = Color3.fromRGB(255, 100, 90)

-- Ateş edenin mermi izi skin'i
local function trailOf(id: string)
	local view = views[id]
	return if view then view.appearance.Trail else Catalog.appearance(nil).Trail
end

local function clearViews()
	for _, view in views do
		view:destroy()
	end
	TankView.clearWrecks()
	table.clear(views)
	table.clear(info)
	table.clear(ghostTargets)
	table.clear(revealUntil)
	table.clear(fadeUntil)
	table.clear(fadeTargets)
	table.clear(shieldTargets)
	EngineSounds.clear()
	PowerCrates.clear()
	film.active = false
	own.powers = {}
	Hud.setPowers(nil)
end

-- Kendi güçlerimiz: HUD ve kendi tankımızdaki kalkan
local function setOwnPowers(powers)
	own.powers = powers or {}
	Hud.setPowers(own.powers)
	local view = youId and views[youId]
	if view then
		view:setBarrier(own.powers.Barrier ~= nil and own.alive)
	end
end

-- Rakipler görünmez; ateş eden donduğu süre tam görünür. Elendiysek hayattaki rakipler saydam hayalet (konumları Ghosts ile).
-- Maç bitince (Ended) herkes görünür. Her karede çağrılır (setVisible/setGhost değişmezse bir şey yapmaz).
local function refreshOpponents()
	if state.phase == "Ended" then
		return
	end
	local now = workspace:GetServerTimeNow()
	local spectating = own.inMatch and not own.alive
	for id, view in views do
		if id ~= youId and view.alive then
			local shield = shieldTargets[id]
			local shielded = shield ~= nil and now < shield.untilAt and os.clock() - shield.seenAt < 0.5
			if view.shieldShown and not shielded then
				view.shieldShown = false
				view:setBarrier(false)
			end
			local revealed = revealUntil[id] ~= nil and now < revealUntil[id]
			local fading = fadeUntil[id] ~= nil and now < fadeUntil[id] and not revealed
			if shielded and shield then
				-- kalkanlı: herkese görünür, kalkan bitmeden yanıp söner, bitince görünmez
				if not view.visible then
					view:setPose(shield.x, shield.z, shield.h)
				end
				local left = shield.untilAt - now
				local blink = left < Config.Match.ShieldBlinkSeconds and math.floor(now * 8) % 2 == 1
				view:setTransparency(if blink then 0.8 else 0)
				view:setVisible(true)
				if not view.shieldShown then
					view.shieldShown = true
					view:setBarrier(true)
				end
			elseif revealed then
				view:setGhost(false)
				view:setVisible(true)
			elseif fading and not spectating then
				-- donma bitti: hareket ederken saydamlaşıp kaybolur
				local progress = 1 - (fadeUntil[id] - now) / Config.Match.FadeSeconds
				view:setTransparency(FADE_START + (1 - FADE_START) * math.clamp(progress, 0, 1))
				view:setVisible(true)
			elseif spectating and info[id] and info[id].alive and ghostTargets[id] then
				view:setGhost(true)
				view:setVisible(true)
			else
				view:setVisible(false)
			end
		end
	end
end

local function countAlive(): (number, number)
	local alive, total = 0, 0
	for _, entry in info do
		total += 1
		if entry.alive then
			alive += 1
		end
	end
	return alive, total
end

local function sendMove(force: boolean)
	local t = os.clock()
	local changed = math.abs(own.x - lastSend.x) + math.abs(own.z - lastSend.z) + math.abs(own.h - lastSend.h) > 0.01
	if force or (changed and t - lastSend.at >= 1 / Config.Net.MoveSendHz) then
		lastSend.at, lastSend.x, lastSend.z, lastSend.h = t, own.x, own.z, own.h
		tankInput:FireServer("Move", own.x, own.z, own.h)
	end
end

-- Kendi kalkanımızın bitişi (yeniden doğma koruması ya da Barrier gücü)
local function ownShieldUntil(now: number): number
	local barrier = own.powers.Barrier
	return math.max(own.shieldUntil, if type(barrier) == "number" and barrier > now then barrier else 0)
end

local function isFrozen(): boolean
	return workspace:GetServerTimeNow() < own.frozenUntil
end

-- Namlunun şu anki ısısı (Match:heatOf ile aynı)
local function heatNow(now: number): number
	return math.max(0, own.heat - (now - own.heatAt) / Config.Match.HeatCoolSeconds)
end

-- Ateş: hemen donarız (sunucu Shot ile kesin süreyi bildirir); mermi ve isabet Shot olayıyla gelir
local function fire()
	if not own.inMatch or not own.alive or film.active or isFrozen() or state.phase ~= "Battle" then
		return
	end
	sendMove(true) -- son konumu bildir, sonra ateş
	tankInput:FireServer("Fire")
	-- sunucuyla aynı ısı hesabı: bozulacaksa hemen stun (kesin süre Shot ile gelir)
	local now = workspace:GetServerTimeNow()
	local heat = heatNow(now) + 1
	local overheated = heat >= Config.Match.OverheatShots
	own.heat, own.heatAt = if overheated then 0 else heat, now
	own.frozenUntil = now + (if overheated then Config.Match.StunSeconds else Config.Match.FreezeSeconds)
	if overheated then
		own.brokenUntil = own.frozenUntil
	end
	Hud.setFireState(if overheated then "broken" else "cooldown")
end

local function setupMatch(payload)
	clearViews()
	grid = gridOf(payload.mapId)
	CameraRig.setMapSize(math.max(grid.W, grid.H) * grid.CellSize)
	MapVote.hide()
	own.inMatch = false
	own.frozenUntil = 0
	own.heat, own.heatAt, own.brokenUntil, own.shieldUntil = 0, 0, 0, 0
	own.lives = Config.Match.Lives
	Hud.setLives(own.lives)
	for _, tank in payload.tanks do
		local isLocal = tank.id == youId
		own.inMatch = own.inMatch or isLocal
		local rank = if tank.rating then Progression.rankOf(tank.rating) else nil
		views[tank.id] = TankView.new(tank.name, Catalog.appearance(tank.skins), isLocal, false, rank, tank.slot)
	end
	own.alive = own.inMatch
	TankList.set(payload.tanks, youId)
	overview = false
	local ownView = youId and views[youId]
	if ownView then
		ownView:setPose(own.x, own.z, own.h)
		ownView:setVisible(true)
	end
	Hud.setVisible(true)
	callbacks.onMatchStarted()
end

local handlers = {}

function handlers.State(payload)
	local previous = state.phase
	if payload.matchId ~= state.matchId then
		setupMatch(payload)
		state.matchId = payload.matchId
		previous = "Menu"
	end
	for _, tank in payload.tanks do
		info[tank.id] = { name = tank.name, slot = tank.slot, alive = tank.alive }
		TankList.setAlive(tank.id, tank.alive)
		TankList.setLives(tank.id, if tank.alive then tank.lives else 0)
	end
	state.phase = payload.phase
	state.endsAt = payload.endsAt
	state.rings = payload.ringsClosed or 0
	Hud.setAlive(countAlive())

	local phase = payload.phase
	if phase == "Intro" then
		Hud.setPhase("GET READY!", payload.endsAt, true)
		if previous ~= "Intro" then
			Hud.banner(Maps[payload.mapId or Config.Maze.MapId].Name, GOLD, 2)
		end
	elseif phase == "Battle" then
		-- sayaç: sıradaki duvar kapanmasına kalan süre (kapanacak halka kalmadıysa sayaç yok)
		Hud.setPhase(if payload.zoneAt then "WALLS CLOSE IN" else "FINAL ZONE", payload.zoneAt or 0, payload.zoneAt ~= nil)
		if previous ~= "Battle" then
			Hud.banner("FIGHT!", RED, 1.6)
		end
	elseif phase == "Finale" then
		-- son rakip vuruldu: kısa bekleme, takip kamerasında patlama görünür (sayaç yok); sonra maç sonu ekranı
		Hud.setPhase("", payload.endsAt, false)
	elseif phase == "Ended" then
		-- maç sonu ekranı (EndScreen) her şeyi söyler: ortada yazı ve kalan tank sayısı kalmasın
		Hud.setPhase("", payload.endsAt, false)
		Hud.setAlive(0, 0)
	end
	CameraRig.setMode(if own.alive and phase ~= "Ended" then "Follow" else "Overview")
end

function handlers.YourTank(payload)
	youId = payload.id
	if film.active then
		film.x, film.z, film.h = payload.x, payload.z, payload.h -- film: sunucu konumu (itilme vb.), yumuşakça kayar
	elseif payload.push and own.alive and payload.alive then
		-- halka kapandı ve itildik: zıplamak yerine yeni yerimize kayarız (bu sırada girdi yok; sunucu da bekler)
		slide = { fromX = own.x, fromZ = own.z, toX = payload.x, toZ = payload.z, start = os.clock() }
	else
		slide = nil
		own.x, own.z, own.h = payload.x, payload.z, payload.h
	end
	local lostLife = payload.lives ~= nil and payload.lives < own.lives and own.alive
	own.alive, own.frozenUntil = payload.alive, payload.frozenUntil or 0
	own.lives = payload.lives or own.lives
	own.shieldUntil = payload.shieldUntil or 0
	own.heat, own.heatAt = payload.heat or own.heat, payload.heatAt or own.heatAt
	Hud.setLives(own.lives)
	if lostLife then
		-- vurulduk ve gizli bir yere ışınlandık: bozulma (stun) da bitti
		own.brokenUntil = 0
		local ownView = views[youId]
		if ownView then
			ownView:_endBreakDown()
		end
	end
	if not slide then
		lastSend.x, lastSend.z, lastSend.h = own.x, own.z, own.h
	end
	local view = views[youId]
	if view then
		view:setPose(own.x, own.z, own.h)
		view:setVisible(own.alive)
	end
	setOwnPowers(payload.powers)
end

-- Film maçı: izlenen botun sunucu konumu (10 Hz); kare başına yumuşatılır
function handlers.Film(payload)
	if not film.active then
		film.active = true
		own.x, own.z, own.h = payload.x, payload.z, payload.h
	end
	film.x, film.z, film.h = payload.x, payload.z, payload.h
end

function handlers.Correct(payload)
	own.x, own.z, own.h = payload.x, payload.z, payload.h
	lastSend.x, lastSend.z, lastSend.h = own.x, own.z, own.h
end

-- Biri ateş etti: ateş eden donduğu süre görünür, vurulan ve kalkanı kırılan o an görünür; mermi uçar, isabette patlama
function handlers.Shot(payload)
	local now = workspace:GetServerTimeNow()
	local shooter = views[payload.id]
	if payload.overheated and shooter then
		shooter:breakDown(payload.frozenUntil - now) -- çok sık ateş: namlu bozuldu, duman ve sarsıntı
	end
	if payload.id == youId then
		own.frozenUntil = payload.frozenUntil
		own.heat, own.heatAt = payload.heat or 0, payload.heatAt or now
		if payload.overheated then
			own.brokenUntil = payload.frozenUntil
			Hud.banner("OVERHEATED!", Color3.fromRGB(255, 140, 50), 1.6)
		end
		if not film.active then
			own.x, own.z, own.h = payload.x, payload.z, payload.h
			lastSend.x, lastSend.z, lastSend.h = own.x, own.z, own.h
		end
	elseif shooter then
		shooter:setPose(payload.x, payload.z, payload.h)
		revealUntil[payload.id] = payload.frozenUntil
		fadeUntil[payload.id] = payload.frozenUntil + Config.Match.FadeSeconds
		fadeTargets[payload.id] = nil
	end
	for _, victim in payload.victims do
		local view = views[victim.id]
		if view and victim.id ~= youId then
			view:setPose(victim.x, victim.z, victim.h)
			revealUntil[victim.id] = now + 3
		end
	end
	-- canı giden ama elenmeyen: vurulduğu yerde patlar, yeni yeri gizli (eski görünürlüğü silinir)
	local hurtById = {}
	for _, victim in payload.hurt or {} do
		hurtById[victim.id] = victim
		if victim.id ~= youId then
			revealUntil[victim.id], fadeUntil[victim.id], fadeTargets[victim.id] = nil, nil, nil
			local view = views[victim.id]
			if view then
				view:_endBreakDown()
			end
		end
	end
	for _, target in payload.blocked do
		local view = views[target.id]
		if view and target.id ~= youId then
			view:setPose(target.x, target.z, target.h)
			view:setBarrier(true) -- kırılırken görünsün
			revealUntil[target.id] = now + 1
		end
	end
	refreshOpponents()
	ShowdownFx.play(payload.shots, TankView.muzzleOffset(), trailOf, function(hitId)
		local view = views[hitId]
		local hurt = hurtById[hitId]
		if hurt then
			if view then
				view:hurt(hurt.x, hurt.z, hurt.h)
			end
			if hitId == youId then
				Hud.banner(if hurt.lives == 1 then "HIT! LAST LIFE!" else `HIT! {hurt.lives} LIVES LEFT`, RED, 2)
			elseif info[hitId] then
				Hud.banner(`{info[hitId].name} lost a life!`, Color3.fromRGB(255, 170, 90), 1.6)
			end
			return
		end
		if view and view.alive then
			view:explode()
		end
		if hitId == youId and own.alive then
			own.alive = false
			Hud.banner("YOU WERE HIT!", RED, 2)
		elseif info[hitId] then
			Hud.banner(`{info[hitId].name} is OUT!`, Color3.fromRGB(255, 170, 90), 2)
		end
	end, function(blockedId)
		Sfx.play("Block", 0.08)
		local view = views[blockedId]
		if view then
			view:breakBarrier() -- kalkan ilk mermiyi durdurdu ve kırıldı
		end
	end)
end

-- Kalkanlı rakipler (Barrier ya da yeniden doğma koruması): kalkan sürdükçe herkese görünür
function handlers.Shielded(payload)
	for _, tank in payload.tanks do
		if tank.id ~= youId then
			shieldTargets[tank.id] = { x = tank.x, z = tank.z, h = tank.h, untilAt = tank.untilAt, seenAt = os.clock() }
		end
	end
end

-- Donması bitip saydamlaşan rakiplerin canlı konumu (herkese, FadeSeconds boyunca)
function handlers.Fading(payload)
	for _, tank in payload.tanks do
		if tank.id ~= youId then
			fadeTargets[tank.id] = { x = tank.x, z = tank.z, h = tank.h }
		end
	end
end

-- Yakındaki hareketli rakiplerin motor sesi (sadece bize, yaklaşık konum)
function handlers.Hear(payload)
	EngineSounds.hear(payload)
end

-- Bir halka birazdan kapanacak
function handlers.ZoneWarning(_payload)
	Hud.banner("WALLS CLOSING!", Color3.fromRGB(255, 170, 90), 1.6)
end

-- Harita oylaması (maç kurulmadan önce, sadece gerçek oyunculara)
function handlers.Vote(payload)
	MapVote.show(payload)
end

function handlers.VoteUpdate(payload)
	MapVote.update(payload)
end

function handlers.VoteResult(payload)
	MapVote.result(payload)
end

-- Labirentteki güç kutuları (herkese açık)
function handlers.Crates(payload)
	PowerCrates.set(payload.crates)
end

-- Biri kutu aldı: herkes ses, yazı ve o noktada ışık görür (alanın yeri belli olur)
function handlers.PowerPickup(payload)
	local power = PowerUps.Info[payload.kind]
	if not power then
		return
	end
	Sfx.play("PowerUp")
	PowerCrates.pickupFx(payload.x, payload.z, payload.kind)
	local who = if payload.id == youId then "You" else (info[payload.id] and info[payload.id].name or "Someone")
	Hud.banner(`{who} got {power.Label}!`, power.Color, 1.8)
end

-- Kendi güçlerimiz değişti (kutu aldık)
function handlers.Powers(payload)
	setOwnPowers(payload)
end

function handlers.Ghosts(payload)
	if own.alive then
		return
	end
	for _, tank in payload.tanks do
		local view = views[tank.id]
		if view and view.alive and tank.id ~= youId then
			if not ghostTargets[tank.id] then
				view:setPose(tank.x, tank.z, tank.h) -- ilk konum: kayarak gelmesin
			end
			ghostTargets[tank.id] = { x = tank.x, z = tank.z, h = tank.h }
		end
	end
end

function handlers.Shrink(payload)
	state.rings = payload.ringsClosed
end

function handlers.Left(payload)
	local view = views[payload.id]
	if view then
		view:setVisible(false)
	end
end

-- Erken elendin: sıran belli, maç sonu paneli hemen açılır (izlemeye devam edebilir ya da PLAY AGAIN / MENU)
function handlers.Out(payload)
	local yourPlace = nil
	for _, entry in payload.placements do
		if entry.id == youId then
			yourPlace = entry.place
		end
	end
	callbacks.onMatchEnded({
		title = if yourPlace then `#{yourPlace} PLACE` else "KNOCKED OUT",
		placements = payload.placements,
		youId = youId,
	})
end

function handlers.Ended(payload)
	for _, tank in payload.tanks do
		local view = views[tank.id]
		if view and tank.alive then
			view:setPose(tank.x, tank.z, tank.h)
			view:setGhost(false)
			view:setVisible(true)
		end
	end
	local yourPlace, winners = nil, 0
	for _, entry in payload.placements do
		if entry.place == 1 then
			winners += 1
		end
		if entry.id == youId then
			yourPlace = entry.place
		end
	end
	local title = "MATCH OVER"
	if yourPlace == 1 then
		title = if winners > 1 then "DRAW!" else "VICTORY!"
	elseif yourPlace then
		title = `#{yourPlace} PLACE`
	end
	CameraRig.setMode("Overview")
	if yourPlace == 1 then
		Sfx.play("Win")
	end
	Hud.setPhase("", 0, false)
	Hud.setAlive(0, 0)
	callbacks.onMatchEnded({ title = title, titleColor = if yourPlace == 1 then GOLD else nil, placements = payload.placements, youId = youId })
end

-- Maçtan menüye dönüş: görünümleri temizle, HUD'u gizle (sunucu artık bu maçın olaylarını göndermez)
function MatchClient.leaveMatch()
	clearViews()
	TankList.setVisible(false)
	MapVote.hide()
	overview = false
	youId = nil
	own.inMatch, own.alive, own.frozenUntil = false, false, 0
	own.heat, own.brokenUntil, own.shieldUntil = 0, 0, 0
	slide = nil
	state.phase, state.matchId = "Menu", nil
	Hud.setVisible(false)
end

local function onFrame(dt: number)
	local moving = false
	if film.active and own.alive then
		-- botun gözünden: sunucu konumuna akıcı kayar (girdi yok)
		local alpha = math.clamp(dt * 12, 0, 1)
		local dx, dz = film.x - own.x, film.z - own.z
		moving = dx * dx + dz * dz > 0.01
		own.x += dx * alpha
		own.z += dz * alpha
		own.h += TankMove.wrapAngle(film.h - own.h) * alpha
	elseif slide then
		-- itilme kayması (yumuşak yavaşlayan): bitince yeni konumu bildiririz
		local alpha = math.clamp((os.clock() - slide.start) / Config.Net.PushSlideSeconds, 0, 1)
		local ease = 1 - (1 - alpha) ^ 3
		own.x = slide.fromX + (slide.toX - slide.fromX) * ease
		own.z = slide.fromZ + (slide.toZ - slide.fromZ) * ease
		if alpha >= 1 then
			slide = nil
			lastSend.x, lastSend.z, lastSend.h = own.x, own.z, own.h
		end
	elseif own.inMatch and own.alive and state.phase == "Battle" and not isFrozen() then
		local throttle, turn = Controls.getInput()
		moving = throttle ~= 0 or turn ~= 0
		if throttle ~= 0 or turn ~= 0 then
			own.x, own.z, own.h = TankMove.step(own.x, own.z, own.h, throttle, turn, math.min(dt, 0.1), grid, state.rings, PowerUps.tankConfig(Config.Tank, own.powers))
		end
		sendMove(false)
	end
	local view = views[youId]
	if view and own.alive then
		view:setPose(own.x, own.z, own.h)
	end
	-- İzlerken hayaletler ve saydamlaşan rakipler sunucu konumuna yumuşakça kayar
	local alpha = math.clamp(dt * 10, 0, 1)
	for id, target in shieldTargets do
		local view = views[id]
		if view and view.visible and view.x and view.shieldShown then
			local turn = TankMove.wrapAngle(target.h - view.h)
			view:setPose(view.x + (target.x - view.x) * alpha, view.z + (target.z - view.z) * alpha, view.h + turn * alpha)
		end
	end
	for id, target in fadeTargets do
		local view = views[id]
		if view and view.visible and view.x then
			local turn = TankMove.wrapAngle(target.h - view.h)
			view:setPose(view.x + (target.x - view.x) * alpha, view.z + (target.z - view.z) * alpha, view.h + turn * alpha)
		end
	end
	for id, target in ghostTargets do
		local ghost = views[id]
		if ghost and ghost.visible and ghost.x then
			local turn = TankMove.wrapAngle(target.h - ghost.h)
			ghost:setPose(ghost.x + (target.x - ghost.x) * alpha, ghost.z + (target.z - ghost.z) * alpha, ghost.h + turn * alpha)
		end
	end
	if own.inMatch then
		CameraRig.setTarget(own.x, own.z, own.h)
	end
	local fighting = own.inMatch and own.alive and not film.active and state.phase == "Battle"
	-- kendi tankımız (sadece bizim ekranımızda): yarı saydam; ateş edince tam görünür, donma bitince yavaşça saydamlaşır
	local ownView = youId and views[youId]
	if ownView and own.alive and not film.active then
		local cfg = Config.Match
		local transparency = cfg.OwnTransparency
		local now = workspace:GetServerTimeNow()
		if state.phase == "Ended" or now < own.frozenUntil then
			transparency = 0
		elseif now < ownShieldUntil(now) then
			-- kalkanımız var (Barrier ya da yeniden doğma): herkes bizi görüyor; kalkan bitmeden yanıp söneriz
			local left = ownShieldUntil(now) - now
			transparency = if left < cfg.ShieldBlinkSeconds and math.floor(now * 8) % 2 == 1 then cfg.OwnTransparency else 0
		elseif now < own.frozenUntil + cfg.OwnFadeSeconds then
			transparency = cfg.OwnTransparency * (now - own.frozenUntil) / cfg.OwnFadeSeconds
		end
		ownView:setTransparency(transparency)
		ownView:setBarrier(state.phase ~= "Ended" and now < ownShieldUntil(now)) -- kalkan balonu (Barrier ya da yeniden doğma)
	end
	local serverNow = workspace:GetServerTimeNow()
	Hud.setFireState(if not fighting then "hidden" elseif serverNow < own.brokenUntil then "broken" elseif isFrozen() then "cooldown" else "ready")
	Hud.setHeat(heatNow(serverNow) / Config.Match.OverheatShots)
	refreshOpponents()
	Sfx.setEngine(moving)
	EngineSounds.update(dt)
	-- kulak maçta kendi tankımızda (elenince ve menüde kamerada)
	if own.inMatch and own.alive and state.phase ~= "Ended" then
		EngineSounds.setListener(own.x, own.z, own.h)
	else
		EngineSounds.setListener(nil, nil)
	end
	PowerCrates.update(dt)
	MapVote.tick()
	-- Genel bakışta isimler tankları kapatmasın: tankta numaralı rozet, adlar sol üst listede
	local wantOverview = own.inMatch and CameraRig.getMode() == "Overview"
	if wantOverview ~= overview then
		overview = wantOverview
		for _, tankView in views do
			tankView:setCompactTag(overview)
		end
		TankList.setVisible(overview)
	end
	CameraRig.update(dt)
	Hud.update()
end

-- hooks: { onMatchStarted(), onMatchEnded(info) }
function MatchClient.start(hooks)
	callbacks = hooks
	local remotes = ReplicatedStorage:WaitForChild(Net.FolderName)
	matchEvent = remotes:WaitForChild(Net.MatchEvent)
	tankInput = remotes:WaitForChild(Net.TankInput)

	local gui = Hud.init(player:WaitForChild("PlayerGui"), fire)
	TankList.init(gui)
	MapVote.init(player:WaitForChild("PlayerGui"))
	Controls.init(gui, fire)
	CameraRig.init()
	Hud.setVisible(false)

	matchEvent.OnClientEvent:Connect(function(kind, payload)
		local handler = handlers[kind]
		if handler then
			local ok, err = pcall(handler, payload)
			if not ok then
				warn(`[MatchClient] {kind} failed: {err}`)
			end
		end
	end)
	RunService.RenderStepped:Connect(onFrame)
end

return MatchClient
