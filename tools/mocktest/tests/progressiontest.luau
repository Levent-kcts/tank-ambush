-- İlerleme hesapları: puan değişimi (Elo, eşitlik, çıkan oyuncu, alt sınır), rütbe sınırları, XP/seviye/Coin, sezon numarası ve bitişi, yumuşak sıfırlama.
local Config = require("./Config")
local Progression = require("./Progression")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

-- ===== Puan: eşit puanlı 4 kişilik maç
local function deltaFor(place, places)
	local others = {}
	for index, otherPlace in places do
		if index ~= place then
			table.insert(others, { rating = 1000, place = otherPlace })
		end
	end
	return Progression.ratingDelta({ rating = 1000, place = places[place] }, others)
end
local order = { 1, 2, 3, 4 }
local deltas = { deltaFor(1, order), deltaFor(2, order), deltaFor(3, order), deltaFor(4, order) }
check(deltas[1] == 20 and deltas[2] == 7 and deltas[3] == -7 and deltas[4] == -20, `4-player deltas wrong: {table.concat(deltas, ",")}`)
check(deltas[1] + deltas[2] + deltas[3] + deltas[4] == 0, "equal-rating match must be zero-sum")
-- Aynı sırayı paylaşanlar aynı değişimi alır
local shared = { 1, 2, 2, 4 }
check(deltaFor(2, shared) == deltaFor(3, shared), "shared place must give the same delta")
-- Herkes berabere: değişim yok
check(deltaFor(1, { 1, 1, 1, 1 }) == 0, "full draw must not change rating")
-- Güçlü rakibi yenmek daha çok kazandırır
local upset = Progression.ratingDelta({ rating = 900, place = 1 }, { { rating = 1300, place = 2 } })
local expected = Progression.ratingDelta({ rating = 1300, place = 1 }, { { rating = 900, place = 2 } })
check(upset > expected, "beating a stronger player must give more rating")
-- Çıkan oyuncu: henüz elenmemiş rakipler (place nil) ondan önde sayılır
local leaver = Progression.ratingDelta({ rating = 1000, place = 4 }, { { rating = 1000 }, { rating = 1000 }, { rating = 1000, place = 3 } })
check(leaver == -20, `leaver should lose like 4th place ({leaver})`)
-- Alt sınır
check(Progression.ratingDelta({ rating = 5, place = 2 }, { { rating = 5, place = 1 } }) == -5, "rating never goes below Min")

-- ===== Rütbe
check(Progression.rankOf(0).name == "Bronze III" and Progression.rankOf(0).nextAt == 850, "0 = Bronze III, next 850")
check(Progression.rankOf(999).name == "Bronze I", "999 = Bronze I")
check(Progression.rankOf(Config.Rating.Start).name == "Silver III", "start rating = Silver III")
check(Progression.rankOf(1376).name == "Gold I", "1376 = Gold I")
check(Progression.rankOf(2500).name == "Master" and Progression.rankOf(2500).nextAt == nil, "2500 = Master, no next")
check(Progression.rankOf(1700).index > Progression.rankOf(1699).index, "rank index grows with rating")

-- ===== XP, seviye, Coin
check(Progression.xpToNext(1) == 100 and Progression.xpToNext(3) == 200, "xpToNext formula")
check(Progression.xpForMatch(1, 2) == 120 and Progression.xpForMatch(4, 0) == 35, "xpForMatch")
local cfg = Config.Progression
check(Progression.coinsForPlace(1) == cfg.CoinsByPlace[1] and Progression.coinsForPlace(4) == cfg.CoinsByPlace[4], "coinsForPlace")
local profile = { level = 1, xp = 0 }
local result = Progression.addXp(profile, 100 + 150 + 10)
check(profile.level == 3 and profile.xp == 10, `addXp should reach level 3 with 10 xp (got {profile.level}/{profile.xp})`)
check(#result.levels == 2 and result.coins == (cfg.LevelUpCoinsBase + cfg.LevelUpCoinsPerLevel * 2) + (cfg.LevelUpCoinsBase + cfg.LevelUpCoinsPerLevel * 3), "level-up coins")
local skin = { level = 4, xp = 0 }
check(table.find(Progression.addXp(skin, Progression.xpToNext(4)).skinLevels, 5) ~= nil, "level 5 grants a skin")

-- ===== Sezon
local oct = os.time({ year = 2026, month = 10, day = 15, hour = 12 })
local nov = os.time({ year = 2026, month = 11, day = 15, hour = 12 })
local jan = os.time({ year = 2027, month = 1, day = 15, hour = 12 })
check(Progression.seasonIndex(oct) == 1 and Progression.seasonIndex(nov) == 2 and Progression.seasonIndex(jan) == 4, "season index per month")
local ends = os.date("!*t", Progression.seasonEndsAt(1))
check(ends.year == 2026 and ends.month == 11 and ends.day == 1 and ends.hour == 0, "season 1 ends 2026-11-01 00:00 UTC")
local ends3 = os.date("!*t", Progression.seasonEndsAt(3))
check(ends3.year == 2027 and ends3.month == 1 and ends3.day == 1, "season 3 ends 2027-01-01")
check(Progression.softReset(1400) == 1200 and Progression.softReset(800) == 900, "soft reset halves the distance to start")

print("DONE")
