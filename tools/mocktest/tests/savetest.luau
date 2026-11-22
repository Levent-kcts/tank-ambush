-- Kayıt (PlayerData): yeni oyuncu varsayılanları + kilit, eski kayıt göçü, başka sunucunun taze kilidi (yüklenmez, veri bozulmaz),
-- bayat kilidin devralınması, yükleme hatasında KAYDETMEME, kilidi kaybedince kaydı bırakma, çıkışta kilidi bırakma,
-- sezon devri ve maç sonucu (puan, XP, seviye, Coin, istatistik, bot zorluğu).
local S = require("./stubs")
local Config = require("./Config")
local PlayerData = require("./PlayerData")
local MatchResults = require("./MatchResults")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

S.task.wait = function() end -- yeniden deneme beklemeleri testte anında geçsin

local nextId = 100
local function newPlayer()
	nextId += 1
	local player = S.newInstance("Player")
	player.Name = "P" .. nextId
	player.UserId = nextId
	player.DisplayName = "P" .. nextId
	rawset(player, "Parent", S.newInstance("Players"))
	return player
end
local function key(player)
	return "Player_" .. player.UserId
end

-- ===== Yeni oyuncu
local fresh = newPlayer()
PlayerData.onPlayerAdded(fresh)
local profile = PlayerData.get(fresh)
check(profile and profile.loaded and profile.canSave, "new player loads and can save")
check(profile.data.Rating == Config.Rating.Start and profile.data.Level == 1 and profile.data.Coins == Config.Progression.StartCoins, "defaults")
check(S.datastore[key(fresh)].Lock and S.datastore[key(fresh)].Lock.id == PlayerData._serverId, "load takes the session lock")
check(fresh:GetAttribute("DataLoaded") == true and fresh:GetAttribute("RankName") == "Silver III", "published attributes")

-- ===== Eski kayıt: eksik alanlar dolar, var olanlar korunur
local old = newPlayer()
S.datastore[key(old)] = { Rating = 1312, Coins = 77, Stats = { Wins = 3 }, Junk = true }
PlayerData.onPlayerAdded(old)
local migrated = PlayerData.get(old).data
check(migrated.Rating == 1312 and migrated.Coins == 77 and migrated.Stats.Wins == 3 and migrated.Stats.Matches == 0, "migration keeps old values, fills new")
check(migrated.Junk == nil and migrated.Settings.Music ~= nil, "unknown keys dropped, new keys added")

-- ===== Başka sunucunun TAZE kilidi: LockWaitSeconds beklenir (o sunucu çıkış kaydında bırakır), sonra devralınır; veri korunur
local busy = newPlayer()
S.datastore[key(busy)] = { Rating = 1500, Lock = { id = "other-server", t = os.time() } }
PlayerData.onPlayerAdded(busy)
local busyProfile = PlayerData.get(busy)
check(busyProfile and busyProfile.canSave and busyProfile.data.Rating == 1500, "after waiting, foreign lock is taken over and data kept")
check(S.datastore[key(busy)].Lock.id == PlayerData._serverId, "lock now belongs to this server")

-- ===== Bayat kilit devralınır
local stale = newPlayer()
S.datastore[key(stale)] = { Rating = 1100, Lock = { id = "dead-server", t = os.time() - Config.Save.LockStaleSeconds - 5 } }
PlayerData.onPlayerAdded(stale)
check(PlayerData.get(stale).canSave and S.datastore[key(stale)].Lock.id == PlayerData._serverId, "stale lock is taken over")

-- ===== Yükleme hatası: varsayılanla oynar, KAYDETMEZ
local broken = newPlayer()
S.datastore[key(broken)] = { Rating = 1700 }
S.datastoreFailures = 3
PlayerData.onPlayerAdded(broken)
S.datastoreFailures = 0
local brokenProfile = PlayerData.get(broken)
check(brokenProfile and not brokenProfile.loaded and not brokenProfile.canSave, "load failure: no saving")
check(broken:GetAttribute("SaveEnabled") == false, "client is told saving is off")
brokenProfile.data.Coins = 999
check(not PlayerData.saveNow(broken), "saveNow refused after failed load")
check(S.datastore[key(broken)].Rating == 1700 and S.datastore[key(broken)].Coins == nil, "old progress not overwritten")

-- ===== Kilidi kaybeden sunucu kaydetmeyi bırakır
local taken = newPlayer()
PlayerData.onPlayerAdded(taken)
S.datastore[key(taken)].Lock = { id = "new-server", t = os.time() }
check(not PlayerData.saveNow(taken), "save must fail when lock was taken")
check(PlayerData.get(taken).canSave == false, "server stops saving after losing the lock")

-- ===== Çıkış: son kayıt kilidi bırakır, profil silinir
local leaving = newPlayer()
PlayerData.onPlayerAdded(leaving)
PlayerData.get(leaving).data.Coins = 42
PlayerData.release(leaving)
check(S.datastore[key(leaving)].Coins == 42 and S.datastore[key(leaving)].Lock == nil, "final save writes data and releases lock")
check(PlayerData.get(leaving) == nil, "profile removed after release")

-- ===== Sezon devri
local data = PlayerData.defaultData()
data.Season, data.Rating, data.SeasonPeak = 1, 1300, 1400
check(PlayerData.rollSeason(data, os.time({ year = 2026, month = 11, day = 2, hour = 12 })), "season rolls over")
check(data.Season == 2 and data.Rating == 1150 and data.SeasonPeak == 1150 and data.SeasonRewards["1"] == "Gold", "season reward + soft reset")
check(not PlayerData.rollSeason(data, os.time({ year = 2026, month = 11, day = 20, hour = 12 })), "no double rollover")

-- ===== Maç sonucu
local result = PlayerData.defaultData()
result.Season = 1
local rewards = MatchResults.apply(result, { place = 1, hits = 2 }, {
	{ rating = 1000, place = 2 },
	{ rating = 1000, place = 3 },
	{ rating = 1000, place = 4 },
}, os.time({ year = 2026, month = 10, day = 20, hour = 12 }))
check(rewards.rating == 20 and result.Rating == 1020 and result.SeasonPeak == 1020, "winner +20 rating")
check(rewards.xp == 120 and result.Level == 2 and result.Xp == 20 and #rewards.levelUps == 1, "xp and level up")
local cfg = Config.Progression
local levelCoins = cfg.LevelUpCoinsBase + cfg.LevelUpCoinsPerLevel * 2
check(rewards.coins == cfg.CoinsByPlace[1] and rewards.levelCoins == levelCoins and result.Coins == cfg.StartCoins + cfg.CoinsByPlace[1] + levelCoins, "coins incl. level-up bonus")
check(result.Stats.Matches == 1 and result.Stats.Wins == 1 and result.Stats.Hits == 2, "stats")
check(result.Bot.level == 2, "bot difficulty goes up after a win")
local loss = MatchResults.apply(result, { place = 4, hits = 0 }, {
	{ rating = 1000, place = 1 },
	{ rating = 1000, place = 2 },
	{ rating = 1000, place = 3 },
}, os.time({ year = 2026, month = 10, day = 20, hour = 12 }))
check(loss.rating < 0 and result.Stats.Wins == 1 and result.Stats.Matches == 2, "loss lowers rating, keeps wins")

print("DONE")
