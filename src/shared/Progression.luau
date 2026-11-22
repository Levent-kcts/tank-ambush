-- İlerleme hesapları (saf; sunucu ve istemci aynı fonksiyonları kullanır): puan değişimi, rütbe, XP/seviye, Coin, sezon.
-- Sadece sayılarla çalışır, Roblox'suz test edilir (tools/mocktest/tests/progressiontest.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Progression = {}

-- ===== Puan
-- me: { rating, place }, others: { {rating, place?} } (place nil = henüz bitmedi: oyundan çıkan için ondan geride sayılır)
function Progression.ratingDelta(me, others): number
	if #others == 0 then
		return 0
	end
	local cfg = Config.Rating
	local total = 0
	for _, other in others do
		local expected = 1 / (1 + 10 ^ ((other.rating - me.rating) / cfg.Spread))
		local actual
		if other.place == nil or other.place < me.place then
			actual = 0
		elseif other.place == me.place then
			actual = 0.5
		else
			actual = 1
		end
		total += actual - expected
	end
	local delta = cfg.K / #others * total
	-- yuvarla (0.5 sıfırdan uzağa), puan Min'in altına inmez
	delta = if delta >= 0 then math.floor(delta + 0.5) else -math.floor(-delta + 0.5)
	return math.max(delta, cfg.Min - me.rating)
end

-- ===== Rütbe
local ROMAN = { "III", "II", "I" }

-- Döner: { name = "Gold II", base = "Gold", color, index (1 = en düşük kademe), nextAt? }
function Progression.rankOf(rating: number)
	local index = 0
	local result
	local ranks = Config.Ranks
	for rankIndex, rank in ranks do
		for tier, minimum in rank.Tiers do
			index += 1
			if rating >= minimum then
				local label = if #rank.Tiers > 1 then `{rank.Name} {ROMAN[tier]}` else rank.Name
				result = { name = label, base = rank.Name, color = rank.Color, index = index, rankIndex = rankIndex }
			else
				if result and not result.nextAt then
					result.nextAt = minimum
				end
				return result or { name = ranks[1].Name, base = ranks[1].Name, color = ranks[1].Color, index = 1, rankIndex = 1 }
			end
		end
	end
	return result
end

-- ===== XP ve seviye
function Progression.xpToNext(level: number): number
	local cfg = Config.Progression
	return cfg.LevelXpBase + cfg.LevelXpStep * (level - 1)
end

function Progression.xpForMatch(place: number, hits: number): number
	local cfg = Config.Progression
	return (cfg.XpByPlace[place] or cfg.XpByPlace[#cfg.XpByPlace]) + cfg.XpPerHit * hits
end

function Progression.coinsForPlace(place: number): number
	local cfg = Config.Progression
	return cfg.CoinsByPlace[place] or cfg.CoinsByPlace[#cfg.CoinsByPlace]
end

-- Profile XP ekler (profile.level, profile.xp = seviye içi XP). Döner: { levels = {yeni seviyeler}, coins = seviye ödülü, skinLevels = {...} }
function Progression.addXp(profile, amount: number)
	local cfg = Config.Progression
	local result = { levels = {}, coins = 0, skinLevels = {} }
	profile.xp += amount
	while profile.xp >= Progression.xpToNext(profile.level) do
		profile.xp -= Progression.xpToNext(profile.level)
		profile.level += 1
		table.insert(result.levels, profile.level)
		result.coins += cfg.LevelUpCoinsBase + cfg.LevelUpCoinsPerLevel * profile.level
		if table.find(cfg.SkinLevels, profile.level) then
			table.insert(result.skinLevels, profile.level)
		end
	end
	return result
end

-- ===== Sezon (aylık, UTC)
function Progression.seasonIndex(unixTime: number): number
	local date = os.date("!*t", unixTime)
	local cfg = Config.Season
	return (date.year - cfg.EpochYear) * 12 + (date.month - cfg.EpochMonth) + 1
end

-- Sezonun bittiği an (sonraki ayın ilk saniyesi, UTC)
function Progression.seasonEndsAt(index: number): number
	local cfg = Config.Season
	local months = cfg.EpochMonth - 1 + index -- bitişteki ay (0 tabanlı, epoch yılından)
	local year = cfg.EpochYear + months // 12
	local month = months % 12 + 1
	-- os.time yerel saati kullanır; UTC için gün sayısıyla hesapla
	local days = 0
	for y = 1970, year - 1 do
		days += if (y % 4 == 0 and y % 100 ~= 0) or y % 400 == 0 then 366 else 365
	end
	local monthDays = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
	if (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0 then
		monthDays[2] = 29
	end
	for m = 1, month - 1 do
		days += monthDays[m]
	end
	return days * 86400
end

function Progression.softReset(rating: number): number
	local start = Config.Rating.Start
	return math.floor(start + (rating - start) * Config.Season.ResetFactor + 0.5)
end

return Progression
