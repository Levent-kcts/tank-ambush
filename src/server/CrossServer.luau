-- Sunucular arası eşleşme: MemoryStore kuyruğu, lider sunucu, özel (reserved) maç sunucusu, ışınlama.
-- Mimari (tek place): lobi = genel sunucular; maç = AYNI place'in özel sunucusu (ReserveServer). İkinci place gerekmez.
--   1) Arayan oyuncu kuyruğa yazılır (QUEUE, anahtar UserId).
--   2) Her saniye lobilerden BİRİ lider olur (kısa süreli kilit) ve Matchmaker.group ile grupları kurar,
--      her grup için özel sunucu ayırır ve atamayı (ASSIGN) yazar; oyuncuyu kuyruktan siler.
--   3) Her lobi kendi arayan oyuncularının atamasını okur ve onları maç sunucusuna ışınlar.
-- Studio'da çalışmaz (ReserveServer/Teleport yok): Studio'da ya da hata olursa MatchServer tek sunucu yedeğini kullanır.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Matchmaker = require(script.Parent.Matchmaker)

local CrossServer = {}

local QUEUE, ASSIGN, LOCK = "TA_Queue_v1", "TA_Assign_v1", "TA_Leader_v1"
local maps = {}

local function map(name: string)
	if not maps[name] then
		maps[name] = MemoryStoreService:GetSortedMap(name)
	end
	return maps[name]
end

local function jobId(): string
	return if game.JobId ~= "" then game.JobId else "studio"
end

-- Bu sunucu bir maç sunucusu mu (oyuncunun değil, oyunun ayırdığı özel sunucu)
function CrossServer.isMatchHost(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

function CrossServer.enabled(): boolean
	return Config.Matchmaking.CrossServer and not RunService:IsStudio()
end

-- Kuyruğa yaz / tazele. Döner: başarılı mı (değilse çağıran tek sunucu yedeğine geçer)
function CrossServer.enqueue(userId: number, rating: number, since: number): boolean
	local ok, err = pcall(function()
		map(QUEUE):SetAsync(tostring(userId), { userId = userId, rating = rating, since = since, server = jobId() }, Config.Matchmaking.QueueTtlSeconds)
	end)
	if not ok then
		warn(`[Cross] enqueue failed: {err}`)
	end
	return ok
end

function CrossServer.dequeue(userId: number)
	pcall(function()
		map(QUEUE):RemoveAsync(tostring(userId))
	end)
end

-- Lider kilidi: süresi dolmuşsa ya da zaten bizdeyse alınır
local function lead(): boolean
	local ok, holder = pcall(function()
		return map(LOCK):UpdateAsync("leader", function(old)
			if old == nil or old == jobId() then
				return jobId()
			end
			return nil
		end, Config.Matchmaking.LeaderTtlSeconds)
	end)
	return ok and holder == jobId()
end

-- Lider adımı: kuyruğu oku, grupla, her gruba özel sunucu ayır ve atamaları yaz
function CrossServer.leaderTick(now: number): number
	local ok, items = pcall(function()
		return map(QUEUE):GetRangeAsync(Enum.SortDirection.Ascending, 200)
	end)
	if not ok or not items then
		return 0
	end
	local entries = {}
	for _, item in items do
		if type(item.value) == "table" and item.value.userId then
			table.insert(entries, item.value)
		end
	end
	local made = 0
	for _, group in Matchmaker.group(entries, now) do
		local reserved, code = pcall(function()
			return TeleportService:ReserveServer(game.PlaceId)
		end)
		if reserved and code then
			local assignment = { code = code, matchKey = HttpService:GenerateGUID(false), userIds = group.userIds, bots = group.bots }
			for _, userId in group.userIds do
				pcall(function()
					map(ASSIGN):SetAsync(tostring(userId), assignment, Config.Matchmaking.AssignTtlSeconds)
					map(QUEUE):RemoveAsync(tostring(userId))
				end)
			end
			made += 1
		else
			warn(`[Cross] ReserveServer failed: {code}`)
		end
	end
	return made
end

-- Bu sunucudaki arayanların atamalarını oku (bulunanı siler). Döner: { [userId] = atama }
function CrossServer.pollAssignments(userIds: { number })
	local found = {}
	for _, userId in userIds do
		local ok, assignment = pcall(function()
			return map(ASSIGN):GetAsync(tostring(userId))
		end)
		if ok and type(assignment) == "table" and assignment.code then
			found[userId] = assignment
			pcall(function()
				map(ASSIGN):RemoveAsync(tostring(userId))
			end)
		end
	end
	return found
end

-- Her PollSeconds: liderse eşleştir, sonra kendi oyuncularının atamalarını bildir
function CrossServer.tick(now: number, searchingUserIds: { number }, onAssigned: (number, any) -> ())
	if lead() then
		CrossServer.leaderTick(now)
	end
	if #searchingUserIds > 0 then
		for userId, assignment in CrossServer.pollAssignments(searchingUserIds) do
			onAssigned(userId, assignment)
		end
	end
end

local function teleport(players: { Player }, options: TeleportOptions): boolean
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, players, options)
	end)
	if not ok then
		warn(`[Cross] teleport failed: {err}`)
	end
	return ok
end

function CrossServer.teleportToMatch(players: { Player }, assignment): boolean
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = assignment.code
	options:SetTeleportData({ matchKey = assignment.matchKey, userIds = assignment.userIds, bots = assignment.bots })
	return teleport(players, options)
end

-- Maç sunucusundan genel lobiye dönüş. autoPlay: lobide hemen yeni arama başlasın (PLAY AGAIN)
function CrossServer.teleportToLobby(players: { Player }, autoPlay: boolean): boolean
	local options = Instance.new("TeleportOptions")
	options:SetTeleportData({ autoPlay = autoPlay })
	return teleport(players, options)
end

-- Oyuncunun geldiği ışınlamanın verisi (yoksa boş tablo)
function CrossServer.joinData(player: Player)
	local ok, data = pcall(function()
		return player:GetJoinData().TeleportData
	end)
	return if ok and type(data) == "table" then data else {}
end

CrossServer._players = Players -- (test)

return CrossServer
