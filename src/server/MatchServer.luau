-- Maçları sunucuda koşturur: remote'lar, arama, Match durum makinesinin döngüsü, botlar, labirent küçülmesi.
-- Sunucu modu (workspace "ServerMode" özniteliği):
--   Local     : Studio ya da sunucular arası kapalı. Oyuncu menüde PLAY ile bu sunucunun kuyruğuna girer; aynı anda tek maç.
--   Lobby     : canlı genel sunucu. Arayanlar MemoryStore kuyruğuna (server/CrossServer) yazılır, maç özel sunucuda oynanır.
--               Kuyruğa yazılamayan ya da ışınlanamayan oyuncu bu sunucunun yerel kuyruğuna düşer (tek sunucu yedeği).
--   MatchHost : oyunun ayırdığı özel sunucu. Beklenen oyuncuları bekler, maçı oynatır, sonra herkesi lobiye geri ışınlar.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Maps = require(Shared:WaitForChild("Maps"))
local MazeGrid = require(Shared:WaitForChild("MazeGrid"))
local Net = require(Shared:WaitForChild("Net"))
local Match = require(script.Parent.Match)
local MazeBuilder = require(script.Parent.MazeBuilder)
local BotBrain = require(script.Parent.BotBrain)
local BotNames = require(script.Parent.BotNames)
local BotDifficulty = require(script.Parent.BotDifficulty)
local PlayerData = require(script.Parent.PlayerData)
local MatchResults = require(script.Parent.MatchResults)
local Leaderboards = require(script.Parent.Leaderboards)
local Analytics = require(script.Parent.Analytics)
local Inventory = require(script.Parent.Inventory)
local CrossServer = require(script.Parent.CrossServer)

local MatchServer = {}

local TICK = 0.1 -- maç döngüsü aralığı (her karede değil)

local matchEvent: RemoteEvent
local tankInput: RemoteEvent
local lobbyInput: RemoteEvent
local getLeaderboard: RemoteFunction
local current = nil -- çalışan maç
local queue = {} -- { {player, since, cross} } arama sırası (cross = MemoryStore kuyruğunda)
local mode = "Local" -- "Local" | "Lobby" | "MatchHost"
local playersById = {} -- [katılımcı kimliği] = Player
local idByPlayer = {} -- [Player] = katılımcı kimliği
local buckets = {} -- [Player] = { tokens, at } remote hız sınırı
local resultsDone = {} -- [katılımcı kimliği] = true: sonucu işlendi (maçtan çıkan oyuncu çıkarken işlenir)
local matchStartedAt = 0
local rng = Random.new()
local busy = false -- oylama ya da maç sürüyor (aynı anda tek maç)
local vote = nil -- { options, votes = { [Player] = mapId }, voters = { Player }, endsAt }
local lastMapId: string? = nil
local grids = {} -- [mapId] = MazeGrid (önbellek)
-- Film maçı (sadece Studio, DEV "Film match"; sahibin isteği: tanıtım videosu): 4 zor bot oynar, izleyici maçta YOKTUR,
-- bir botu kendi tankıymış gibi onun gözünden izler (YourTank/Powers ve konum akışı "Film" o bota gider).
local film = nil -- { viewer: Player, id: string }

local function now(): number
	return workspace:GetServerTimeNow()
end

local function makeRemotes()
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName) or Instance.new("Folder")
	folder.Name = Net.FolderName
	folder.Parent = ReplicatedStorage
	matchEvent = folder:FindFirstChild(Net.MatchEvent) or Instance.new("RemoteEvent")
	matchEvent.Name = Net.MatchEvent
	matchEvent.Parent = folder
	tankInput = folder:FindFirstChild(Net.TankInput) or Instance.new("RemoteEvent")
	tankInput.Name = Net.TankInput
	tankInput.Parent = folder
	lobbyInput = folder:FindFirstChild(Net.LobbyInput) or Instance.new("RemoteEvent")
	lobbyInput.Name = Net.LobbyInput
	lobbyInput.Parent = folder
	getLeaderboard = folder:FindFirstChild(Net.GetLeaderboard) or Instance.new("RemoteFunction")
	getLeaderboard.Name = Net.GetLeaderboard
	getLeaderboard.Parent = folder
end

-- Jeton kovası: saniyede InputPerSecond istek
local function allow(player: Player): boolean
	local rate = Config.Net.InputPerSecond
	local bucket = buckets[player]
	local t = os.clock()
	if not bucket then
		bucket = { tokens = rate, at = t }
		buckets[player] = bucket
	end
	bucket.tokens = math.min(rate, bucket.tokens + (t - bucket.at) * rate)
	bucket.at = t
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- "all" = bu maçtaki bütün oyuncular (menüdekiler maç olaylarını almaz)
local function send(target: string, kind: string, payload)
	if target == "all" then
		for _, player in playersById do
			if player.Parent then
				matchEvent:FireClient(player, kind, payload)
			end
		end
		if film and film.viewer.Parent then
			matchEvent:FireClient(film.viewer, kind, payload)
		end
	else
		local player = playersById[target] or (film and film.id == target and film.viewer)
		if player and player.Parent then
			matchEvent:FireClient(player, kind, payload)
		end
	end
end

-- Kaydı yüklenmemiş oyuncu için geçici varsayılan (normalde PLAY yükleme bitmeden kabul edilmez)
local function dataOf(player: Player)
	local profile = PlayerData.get(player)
	return if profile then profile.data else PlayerData.defaultData()
end

local function botFillSeconds(): number
	if RunService:IsStudio() and Config.DevTools.Enabled then
		return Config.DevTools.StudioBotFillSeconds
	end
	return Config.Matchmaking.BotFillSeconds
end

local function queueIndex(player: Player): number?
	for index, entry in queue do
		if entry.player == player then
			return index
		end
	end
	return nil
end

local function leaveQueue(player: Player)
	local index = queueIndex(player)
	if index then
		if queue[index].cross then
			CrossServer.dequeue(player.UserId)
		end
		table.remove(queue, index)
	end
end

-- Katılımcılar: oyuncular + eksik yerlere botlar. Sıra karıştırılır ve kimlikler yuva tabanlıdır (kim bot belli olmasın).
local function buildParticipants(humans: { Player })
	local levels, ratingSum = {}, 0
	for _, player in humans do
		local data = dataOf(player)
		table.insert(levels, data.Bot.level)
		ratingSum += data.Rating
	end
	local botLevel = BotDifficulty.matchLevel(levels)
	-- Botların puanı oyuncuların ortalamasına yakın: isim etiketindeki rütbeleri gerçek oyuncu gibi görünür
	local averageRating = if #humans > 0 then ratingSum / #humans else Config.Rating.Start

	local entries = {}
	local usedNames = {}
	for _, player in humans do
		usedNames[player.DisplayName] = true
		table.insert(entries, { name = player.DisplayName, player = player, rating = dataOf(player).Rating, skins = table.clone(dataOf(player).Equipped) })
	end
	while #entries < Config.Match.PlayersPerMatch do
		local spread = Config.Rating.BotSpread
		local rating = math.max(Config.Rating.Min, math.floor(averageRating + rng:NextInteger(-spread, spread)))
		-- botlar rastgele skin'lerle gelir (avatar/skin rastgele: gerçek oyuncu gibi)
		table.insert(entries, { name = BotNames.generate(rng, usedNames), isBot = true, rating = rating, skins = Inventory.botEquipped(rng) })
	end
	for index = #entries, 2, -1 do
		local swap = rng:NextInteger(1, index)
		entries[index], entries[swap] = entries[swap], entries[index]
	end

	table.clear(playersById)
	table.clear(idByPlayer)
	local participants = {}
	for slot, entry in entries do
		local id = "t" .. slot
		if entry.player then
			playersById[id] = entry.player
			idByPlayer[entry.player] = id
		end
		table.insert(participants, { id = id, name = entry.name, isBot = entry.isBot, rating = entry.rating, skins = entry.skins })
	end
	return participants, botLevel
end

-- Bir gerçek oyuncunun maç sonucunu kayda işler, kaydeder, panoya yazar ve ödülü istemciye yollar.
-- Maç bitince herkes için; maçtan çıkan oyuncu için çıkarken (yerine bot girmez, kaybetmiş sayılır).
local function applyResult(match, id: string, player: Player)
	if resultsDone[id] then
		return
	end
	resultsDone[id] = true
	local tank = match.tanks[id]
	local profile = PlayerData.get(player)
	if not tank or not tank.place or not profile then
		return
	end
	local others = {}
	for _, other in match.order do
		if other.id ~= id then
			table.insert(others, { rating = other.rating, place = other.place })
		end
	end
	local data = profile.data
	local coinsBefore = data.Coins
	local rewards = MatchResults.apply(data, { place = tank.place, hits = tank.hits }, others, os.time())
	PlayerData.publish(player)
	PlayerData.saveSoon(player)
	Leaderboards.submit(player.UserId, data)
	Analytics.custom(player, "MatchFinished", tank.place, { Rounds = tostring(match.round), Left = tostring(tank.left == true) })
	Analytics.coinsEarned(player, coinsBefore + rewards.coins, rewards.coins, "MatchReward")
	Analytics.coinsEarned(player, data.Coins, rewards.levelCoins, "LevelUp")
	if data.Stats.Matches == 1 then
		Analytics.funnel(player, data, "FirstMatchFinished")
	end
	if player.Parent then
		matchEvent:FireClient(player, "Rewards", rewards)
	end
end

local function recordResults(match)
	for id, player in playersById do
		applyResult(match, id, player)
	end
end

local function matchRunning(): boolean
	return current ~= nil and current.phase ~= "Ended" and current.phase ~= "Done"
end

-- Oyuncunun tankı bu maçta elendi mi (sonucu belli, maçtan ayrılabilir)
local function isOut(player: Player): boolean
	local id = idByPlayer[player]
	local tank = current and id and current.tanks[id]
	return tank ~= nil and not tank.alive and tank.place ~= nil
end

-- Erken elenen (sahibin isteği, 2026-10-23: diğerlerini beklemesin): patlamadan Config.Match.OutPanelDelaySeconds sonra
-- sonucu işlenir ve maç sonu paneli ("Out": o anki sıralama, sonra "Rewards") açılır. İsterse izlemeye devam eder.
local function recordEliminated(match, t: number)
	if match.phase == "Ended" or match.phase == "Done" then
		return
	end
	for id, player in playersById do
		local tank = match.tanks[id]
		local ready = tank and tank.outAt and t >= tank.outAt + Config.Match.OutPanelDelaySeconds
		if tank and not tank.alive and tank.place and ready and not resultsDone[id] and player.Parent then
			matchEvent:FireClient(player, "Out", { placements = match:standings() })
			applyResult(match, id, player)
		end
	end
end

-- Elenen oyuncu maçtan ayrılır (PLAY AGAIN / MENU): bu maçın olayları artık ona gitmez, yeniden aranabilir
local function detach(player: Player)
	local id = idByPlayer[player]
	if id then
		playersById[id] = nil
		idByPlayer[player] = nil
	end
end

-- Maçı izleyen gerçek oyuncu kaldı mı (yoksa botlar boşuna oynamasın)
local function hasAudience(): boolean
	if film and film.viewer.Parent then
		return true
	end
	for _, player in playersById do
		if player.Parent then
			return true
		end
	end
	return false
end

local function gridOf(mapId: string)
	if not grids[mapId] then
		grids[mapId] = MazeGrid.new(Maps[mapId], Config.Maze.CellSize)
	end
	return grids[mapId]
end

-- Oylama seçenekleri: önceki harita hariç rastgele VoteOptions tane
local function voteOptions(): { string }
	local pool = {}
	for _, id in Maps.Order do
		if id ~= lastMapId or #Maps.Order <= Config.MapVote.VoteOptions then
			table.insert(pool, id)
		end
	end
	for index = #pool, 2, -1 do
		local swap = rng:NextInteger(1, index)
		pool[index], pool[swap] = pool[swap], pool[index]
	end
	local options = {}
	for index = 1, math.min(Config.MapVote.VoteOptions, #pool) do
		table.insert(options, pool[index])
	end
	return options
end

local function voteCounts()
	local counts = {}
	for _, id in vote.options do
		counts[id] = 0
	end
	for _, mapId in vote.votes do
		counts[mapId] += 1
	end
	return counts
end

local function sendVote(kind: string, payload)
	for _, player in vote.voters do
		if player.Parent then
			matchEvent:FireClient(player, kind, payload)
		end
	end
end

-- Oyuncular haritayı oylar; kazanan döner (eşitlikte rastgele, oy yoksa seçeneklerden rastgele)
local function chooseMap(humans: { Player }): string
	local options = voteOptions()
	if #options <= 1 then
		return options[1] or Config.Maze.MapId
	end
	vote = { options = options, votes = {}, voters = humans, endsAt = now() + Config.MapVote.VoteSeconds }
	sendVote("Vote", { options = options, endsAt = vote.endsAt, counts = voteCounts() })
	while now() < vote.endsAt do
		local everyone = true
		for _, player in humans do
			if player.Parent and not vote.votes[player] then
				everyone = false
			end
		end
		if everyone then
			break
		end
		task.wait(0.1)
	end
	local counts = voteCounts()
	local best, winners = -1, {}
	for _, id in options do
		if counts[id] > best then
			best, winners = counts[id], { id }
		elseif counts[id] == best then
			table.insert(winners, id)
		end
	end
	local mapId = winners[rng:NextInteger(1, #winners)]
	sendVote("VoteResult", { mapId = mapId, counts = counts })
	vote = nil
	task.wait(Config.MapVote.ResultSeconds)
	return mapId
end

-- Oy (LobbyInput "Vote"): sadece oylamadaki oyuncu, sadece seçeneklerden biri; fikir değiştirilebilir
local function castVote(player: Player, mapId)
	if not vote or type(mapId) ~= "string" or not table.find(vote.voters, player) or not table.find(vote.options, mapId) then
		return
	end
	vote.votes[player] = mapId
	sendVote("VoteUpdate", { counts = voteCounts() })
end

-- filmViewer: film maçı (oyuncu yok, 4 zor bot; izleyici bir botu onun gözünden izler)
local function runMatch(humans: { Player }, filmViewer: Player?)
	busy = true
	local mapId = if filmViewer then Maps.Order[rng:NextInteger(1, #Maps.Order)] else chooseMap(humans)
	lastMapId = mapId
	-- oylama sırasında çıkanlar maça girmez
	local present = {}
	for _, player in humans do
		if player.Parent then
			table.insert(present, player)
		end
	end
	humans = present
	if #humans == 0 and not filmViewer then
		busy = false
		return
	end
	local grid = gridOf(mapId)
	local maze = MazeBuilder.build(grid, Maps[mapId])
	table.clear(resultsDone)
	matchStartedAt = os.clock()
	local participants, botLevel = buildParticipants(humans)
	if filmViewer then
		botLevel = Config.Bots.MaxLevel
		film = { viewer = filmViewer, id = participants[rng:NextInteger(1, #participants)].id }
	end
	current = Match.new({
		filmId = film and film.id,
		grid = grid,
		config = Config,
		mapId = mapId,
		participants = participants,
		now = now(),
		emit = function(target, kind, payload)
			if kind == "Shrink" then
				maze.closeRing(payload.ringsClosed)
			end
			send(target, kind, payload)
		end,
	})
	local brains = {}
	for _, participant in participants do
		if participant.isBot then
			table.insert(brains, BotBrain.new(current, participant.id, botLevel, Random.new()))
		end
	end
	print(`[Match] #{current.matchId} started: {#participants - #brains} player(s), {#brains} bot(s) at level {botLevel}`)
	for _, player in humans do
		local profile = PlayerData.get(player)
		if profile then
			Analytics.funnel(player, profile.data, if profile.data.Stats.Matches >= 1 then "SecondMatchStarted" else "MatchStarted")
		end
	end

	local lastTick = now()
	local lastGhostAt = 0
	local lastHearAt = 0
	while current.phase ~= "Done" do
		local t = now()
		current:update(t)
		if current.phase == "Ended" then
			recordResults(current) -- bitiş ekranı açılır açılmaz ödüller gelsin (oyuncu başına bir kez)
		else
			recordEliminated(current, t)
		end
		if not hasAudience() then
			break -- herkes çıktı ya da elenip ayrıldı: maç sessizce biter
		end
		for _, brain in brains do
			brain:update(t, t - lastTick)
		end
		if current.phase == "Battle" then
			-- donması biten tank saydamlaşırken herkes onun hareketini görür
			local fading = current:fadingSnapshot(t)
			if #fading > 0 then
				send("all", "Fading", { tanks = fading })
			end
			-- kalkanlı (Barrier ya da yeniden doğma koruması) tanklar herkese görünür
			local shielded = current:shieldSnapshot(t)
			if #shielded > 0 then
				send("all", "Shielded", { tanks = shielded })
			end
			-- duyma: her hayattaki gerçek oyuncu (ve film izleyicisi) sadece yakındaki hareketli motorları duyar
			if t - lastHearAt >= 1 / Config.Hearing.Hz then
				lastHearAt = t
				for _, tank in current:aliveTanks() do
					if not tank.isBot or (film and film.id == tank.id) then
						local heard = current:hearing(tank.id, t)
						if #heard > 0 then
							send(tank.id, "Hear", { tanks = heard })
						end
					end
				end
			end
		end
		-- Elenenler rakipleri saydam izler (yalnız onlara gönderilir)
		if current.phase == "Battle" and t - lastGhostAt >= 1 / Config.Net.SpectatorHz then
			lastGhostAt = t
			local spectators = current:spectatorIds()
			if #spectators > 0 then
				local payload = current:ghostSnapshot()
				for _, id in spectators do
					send(id, "Ghosts", payload)
				end
			end
		end
		-- Film: izlenen botun konumu her adımda izleyiciye (istemci yumuşatır)
		if film then
			local tank = current.tanks[film.id]
			if tank and tank.alive then
				send(film.id, "Film", { x = tank.x, z = tank.z, h = tank.h })
			end
		end
		lastTick = t
		task.wait(TICK)
	end
	recordResults(current)
	local winners = {}
	for _, entry in current.placements or {} do
		if entry.place == 1 then
			table.insert(winners, entry.name .. (if current.tanks[entry.id].isBot then " (bot)" else ""))
		end
	end
	print(`[Match] #{current.matchId} on {mapId} finished after {current.round} rounds ({math.floor(os.clock() - matchStartedAt)} s), winner(s): {if #winners > 0 then table.concat(winners, ", ") else "none (no players left)"}`)
	current = nil
	film = nil
	busy = false
end

-- Arama sırası: maç yokken sıra dolarsa ya da ilk arayan BotFillSeconds beklediyse maçı başlat
local function lobbyLoop()
	while true do
		for index = #queue, 1, -1 do
			if not queue[index].player.Parent then
				table.remove(queue, index)
			end
		end
		local localEntries = {}
		for _, entry in queue do
			if not entry.cross then
				table.insert(localEntries, entry)
			end
		end
		if not current and not busy and #localEntries > 0 then
			local ready = #localEntries >= Config.Match.PlayersPerMatch or now() >= localEntries[1].since + botFillSeconds()
			if ready then
				local humans = {}
				for _, entry in localEntries do
					if #humans >= Config.Match.PlayersPerMatch then
						break
					end
					leaveQueue(entry.player)
					table.insert(humans, entry.player)
					matchEvent:FireClient(entry.player, "Search", { searching = false, found = true })
				end
				busy = true -- oylama başlamadan ikinci maç kurulmasın
				task.spawn(runMatch, humans)
			end
		end
		task.wait(0.25)
	end
end

-- Arama başlat (PLAY ya da lobiye PLAY AGAIN ile dönüş). Lobby modunda önce MemoryStore kuyruğu denenir.
local function startSearch(player: Player)
	local profile = PlayerData.get(player)
	if not profile then
		return -- kaydı yüklenmeden aramaya girilmez (istemci PLAY'i "Loading..." gösterir)
	end
	Analytics.funnel(player, profile.data, "PressedPlay")
	-- maçtaki (bitmemiş) oyuncu tekrar aramaya giremez
	local id = idByPlayer[player]
	local tank = current and id and current.tanks[id]
	if tank and current.phase ~= "Ended" and current.phase ~= "Done" then
		return
	end
	if vote and table.find(vote.voters, player) then
		return -- harita oylamasında
	end
	local index = queueIndex(player)
	if not index then
		local entry = { player = player, since = now(), cross = false }
		if mode == "Lobby" then
			entry.cross = CrossServer.enqueue(player.UserId, profile.data.Rating, entry.since)
		end
		table.insert(queue, entry)
		index = #queue
	end
	matchEvent:FireClient(player, "Search", { searching = true, since = queue[index].since })
end

-- Lobby: sunucular arası eşleşme döngüsü (lider eşleştirir; atanan oyuncular özel maç sunucusuna ışınlanır)
local function crossLoop()
	local lastRefresh = os.clock()
	while true do
		local searching = {}
		for _, entry in queue do
			if entry.cross and entry.player.Parent then
				table.insert(searching, entry.player.UserId)
			end
		end
		-- kuyruk kayıtlarının süresi dolmasın
		if os.clock() - lastRefresh > Config.Matchmaking.QueueTtlSeconds / 4 then
			lastRefresh = os.clock()
			for _, entry in queue do
				if entry.cross then
					local profile = PlayerData.get(entry.player)
					CrossServer.enqueue(entry.player.UserId, if profile then profile.data.Rating else Config.Rating.Start, entry.since)
				end
			end
		end
		local byCode = {}
		CrossServer.tick(now(), searching, function(userId, assignment)
			local player = Players:GetPlayerByUserId(userId)
			if player then
				byCode[assignment.code] = byCode[assignment.code] or { assignment = assignment, players = {} }
				table.insert(byCode[assignment.code].players, player)
			end
		end)
		for _, batch in byCode do
			for _, player in batch.players do
				local index = queueIndex(player)
				if index then
					table.remove(queue, index)
				end
				matchEvent:FireClient(player, "Search", { searching = false, found = true })
			end
			if not CrossServer.teleportToMatch(batch.players, batch.assignment) then
				-- ışınlanamadı: bu sunucuda yerel maça (tek sunucu yedeği)
				for _, player in batch.players do
					table.insert(queue, { player = player, since = now() - botFillSeconds(), cross = false })
				end
			end
		end
		task.wait(Config.Matchmaking.PollSeconds)
	end
end

-- MatchHost: ışınlanan oyuncuları bekle, maçı oynat, sonra lobiye geri gönder
local function hostLoop()
	local expected = nil
	while not expected do
		local first = Players:GetPlayers()[1]
		if first then
			expected = CrossServer.joinData(first).userIds or {}
		else
			task.wait(0.25)
		end
	end
	local deadline = os.clock() + Config.Matchmaking.HostWaitSeconds
	while os.clock() < deadline and #Players:GetPlayers() < #expected do
		task.wait(0.25)
	end
	local humans = {}
	for _, player in Players:GetPlayers() do
		if PlayerData.waitFor(player, 25) and #humans < Config.Match.PlayersPerMatch then
			table.insert(humans, player)
		end
	end
	if #humans > 0 then
		runMatch(humans) -- gelmeyenlerin yerine bot girer
	end
	-- Maç bitti: PLAY AGAIN/MENU'ye basmayanlar da kısa süre sonra lobiye döner
	task.wait(20)
	for _ = 1, Config.Matchmaking.ReturnTries do
		local remaining = Players:GetPlayers()
		if #remaining == 0 then
			break
		end
		CrossServer.teleportToLobby(remaining, false)
		task.wait(10)
	end
end

-- DEV paneli maç komutları (server/DevTools çağırır; sadece Studio)
function MatchServer.devAction(player: Player, action: string): string
	if action == "FilmMatch" then
		if busy or current then
			return "A match is already running"
		end
		leaveQueue(player)
		busy = true
		task.spawn(runMatch, {}, player)
		return "Filming: 4 hard bots, you watch one of them"
	end
	local id = idByPlayer[player]
	if not current or not id or not current.tanks[id] then
		return "Not in a match"
	end
	if action == "SkipPhase" then
		current:devSkipPhase()
		return `Skipped {current.phase}`
	elseif action == "WinMatch" then
		return if current:devWin(id) then "You win" else "Can't win now"
	elseif action == "LoseMatch" then
		return if current:devLose(id) then "You are out (spectating)" else "Can't lose now"
	elseif action == "HitMe" or action == "HitBot" then
		return if current:devHit(id, action == "HitMe") then "Hit!" else "Can't hit now"
	elseif action == "CrateNearMe" then
		return if current:devCrateNear(id) then "Crate placed next to you" else "No free cell next to you"
	elseif action:sub(1, 5) == "Power" then
		local kind = action:sub(6)
		return if current:devGivePower(id, kind) then `You got {kind}` else "Can't give power now"
	end
	return "Unknown command"
end

function MatchServer.start()
	Players.CharacterAutoLoads = false -- karakter yok: avatar konumu gizli fazı ele verirdi
	makeRemotes()
	MazeBuilder.setupLighting()
	-- menüdeyken arka planda varsayılan harita durur; her maç kendi haritasını kurar
	MazeBuilder.build(gridOf(Config.Maze.MapId), Maps[Config.Maze.MapId])

	tankInput.OnServerEvent:Connect(function(player, action, x, z, h)
		local id = idByPlayer[player]
		if not current or not id or not allow(player) then
			return
		end
		if action == "Move" then
			current:onMove(id, x, z, h, now())
		elseif action == "Fire" then
			current:onFire(id, now())
		end
	end)

	lobbyInput.OnServerEvent:Connect(function(player, action, arg)
		if not allow(player) then
			return
		end
		if action == "Vote" then
			castVote(player, arg)
			return
		end
		if mode == "MatchHost" then
			-- maç sunucusunda PLAY AGAIN / MENU: lobiye dön (PLAY AGAIN'de lobide arama hemen başlar). Maç sürerken sadece elenen.
			if (action == "Play" or action == "Menu") and (not matchRunning() or not idByPlayer[player] or isOut(player)) then
				CrossServer.teleportToLobby({ player }, action == "Play")
			end
			return
		end
		if (action == "Play" or action == "Menu") and isOut(player) then
			detach(player) -- elenen oyuncu maçtan ayrılıp menüye / yeni aramaya geçer
		end
		if action == "Play" then
			startSearch(player)
		elseif action == "Cancel" then
			leaveQueue(player)
			matchEvent:FireClient(player, "Search", { searching = false })
		end
	end)

	getLeaderboard.OnServerInvoke = function(player, kind)
		if not allow(player) or (kind ~= "season" and kind ~= "alltime") then
			return { ok = false, entries = {} }
		end
		local profile = PlayerData.get(player)
		local season = if profile then profile.data.Season else 1
		local board = Leaderboards.top(kind, season)
		return { ok = board.ok, entries = board.entries }
	end

	Players.PlayerAdded:Connect(function(player)
		local profile = PlayerData.waitFor(player)
		if profile then
			Analytics.funnel(player, profile.data, "Joined")
		end
		-- maç sunucusundan PLAY AGAIN ile gelen oyuncu: arama kendiliğinden başlar
		if profile and mode ~= "MatchHost" and CrossServer.joinData(player).autoPlay then
			startSearch(player)
		end
		-- maç başladıktan sonra gelen (geç kalan) oyuncu lobiye geri gönderilir
		if mode == "MatchHost" and current and not idByPlayer[player] then
			CrossServer.teleportToLobby({ player }, true)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
		leaveQueue(player)
		local id = idByPlayer[player]
		if current and id then
			-- maç ortasında çıkan kaybetmiş sayılır: puanı şimdi işlenir, sonra son kayıt
			current:onLeave(id, now())
			if current.tanks[id] and current.tanks[id].place then
				applyResult(current, id, player)
			end
		end
		idByPlayer[player] = nil
		PlayerData.release(player)
	end)

	if CrossServer.isMatchHost() then
		mode = "MatchHost"
	elseif CrossServer.enabled() then
		mode = "Lobby"
	end
	workspace:SetAttribute("ServerMode", mode)
	print(`[Server] mode: {mode}`)
	if mode == "MatchHost" then
		task.spawn(hostLoop)
	else
		task.spawn(lobbyLoop) -- Local ya da Lobby'nin yerel yedeği
		if mode == "Lobby" then
			task.spawn(crossLoop)
		end
	end
end

return MatchServer
