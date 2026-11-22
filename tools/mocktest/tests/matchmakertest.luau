-- Eşleştirme: puan aralığı bekledikçe genişler, dolu maç puanı en yakın oyuncularla kurulur, BotFillSeconds sonra botla dolar,
-- sunucular arası akış (MemoryStore kuyruğu -> lider -> özel sunucu -> atama -> ışınlama) ve hata yedekleri.
local S = require("./stubs")
local Config = require("./Config")
local Matchmaker = require("./Matchmaker")
local CrossServer = require("./CrossServer")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

local cfg = Config.Matchmaking
local size = Config.Match.PlayersPerMatch

-- ===== Puan aralığı
check(Matchmaker.window(0) == cfg.RatingWindowStart, "window starts at RatingWindowStart")
check(Matchmaker.window(10) == cfg.RatingWindowStart + 10 * cfg.RatingWindowPerSecond, "window widens with waiting")
check(Matchmaker.window(10000) == cfg.RatingWindowMax, "window is capped")

local function entry(userId, rating, since)
	return { userId = userId, rating = rating, since = since }
end

-- ===== Dolu maç: yakın puanlı 4 kişi hemen eşleşir
local groups = Matchmaker.group({ entry(1, 1000, 0), entry(2, 1050, 0), entry(3, 980, 1), entry(4, 1100, 1) }, 2)
check(#groups == 1 and #groups[1].userIds == size and groups[1].bots == 0, "4 close players -> full match")

-- ===== Uzak puanlı oyuncular başta eşleşmez, bekledikçe eşleşir
local spread = { entry(1, 1000, 0), entry(2, 1400, 0), entry(3, 1800, 0), entry(4, 2200, 0) }
check(#Matchmaker.group(spread, 2) == 0, "far ratings do not match at first")
local later = Matchmaker.group(spread, cfg.BotFillSeconds + 60)
check(#later >= 1, "waiting long enough always produces a match")

-- ===== Tek oyuncu: BotFillSeconds dolmadan bekler, sonra botlarla
check(#Matchmaker.group({ entry(7, 1000, 0) }, cfg.BotFillSeconds - 1) == 0, "solo player waits before bot fill")
local solo = Matchmaker.group({ entry(7, 1000, 0) }, cfg.BotFillSeconds)
check(#solo == 1 and solo[1].userIds[1] == 7 and solo[1].bots == size - 1, "solo player gets bots after BotFillSeconds")

-- ===== 6 oyuncu: en uzun bekleyen + puanı en yakın 3 kişi bir maç, kalanlar bekler
local six = Matchmaker.group({
	entry(1, 1000, 0), entry(2, 1010, 1), entry(3, 1020, 1), entry(4, 1030, 1), entry(5, 1500, 1), entry(6, 1005, 1),
}, 3)
check(#six == 1 and table.find(six[1].userIds, 1) and table.find(six[1].userIds, 6) and not table.find(six[1].userIds, 5), "closest ratings grouped first")

-- ===== Sunucular arası akış
check(not CrossServer.isMatchHost(), "public server is not a match host")
for userId = 101, 104 do
	check(CrossServer.enqueue(userId, 1000, 0), "enqueue works")
end
local made = CrossServer.leaderTick(1)
check(made == 1 and #S.reserved == 1, "leader reserves one server for a full group")
check(next(S.memory.TA_Queue_v1) == nil, "grouped players are removed from the queue")
local assigned = {}
CrossServer.tick(2, { 101, 102, 103, 104 }, function(userId, assignment)
	assigned[userId] = assignment
end)
check(assigned[101] and assigned[101].code == "code-1" and #assigned[101].userIds == 4, "lobby receives the assignment")
check(next(S.memory.TA_Assign_v1) == nil, "assignments are consumed once")

-- ışınlama: özel sunucu kodu ve oyuncu listesi gider
local player = S.newInstance("Player")
check(CrossServer.teleportToMatch({ player }, assigned[101]), "teleport to match")
local sent = S.teleports[#S.teleports]
check(sent.code == "code-1" and sent.data.matchKey == assigned[101].matchKey and #sent.data.userIds == 4, "teleport carries code and match data")
check(CrossServer.teleportToLobby({ player }, true) and S.teleports[#S.teleports].data.autoPlay == true, "return to lobby with autoPlay")

-- hatalar: kuyruğa yazılamazsa false (yerel yedeğe geçilir), ışınlanamazsa false
S.memoryFailures = 1
check(not CrossServer.enqueue(200, 1000, 0), "enqueue failure is reported")
S.teleportFails = true
check(not CrossServer.teleportToMatch({ player }, assigned[101]), "teleport failure is reported")
S.teleportFails = false

print("DONE")
