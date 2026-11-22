-- Maç sonucunu oyuncu kaydına işler (saf hesap; kayıt tablosunu yerinde değiştirir): puan, XP/seviye, Coin, istatistik, sezon zirvesi.
-- Bot zorluğu da burada güncellenir. Döner: istemciye gidecek ödül özeti.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Progression = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Progression"))
local BotDifficulty = require(script.Parent.BotDifficulty)
local Inventory = require(script.Parent.Inventory)

local MatchResults = {}

-- data: oyuncu kaydı; me: { place, hits, left? }; others: { {rating, place?} } (place nil = henüz elenmemiş)
function MatchResults.apply(data, me, others, nowTime: number)
	local season = Progression.seasonIndex(nowTime)
	if data.Season < season then
		-- maç sırasında sezon döndüyse önce devret
		data.SeasonRewards[tostring(data.Season)] = Progression.rankOf(data.SeasonPeak).base
		data.Rating = Progression.softReset(data.Rating)
		data.Season = season
		data.SeasonPeak = data.Rating
		Inventory.grantSeasonRewards(data)
	end
	local oldRank = Progression.rankOf(data.Rating)
	local delta = Progression.ratingDelta({ rating = data.Rating, place = me.place }, others)
	data.Rating += delta
	data.SeasonPeak = math.max(data.SeasonPeak, data.Rating)
	local newRank = Progression.rankOf(data.Rating)

	local xp = Progression.xpForMatch(me.place, me.hits)
	local progress = { level = data.Level, xp = data.Xp }
	local levelUp = Progression.addXp(progress, xp)
	data.Level, data.Xp = progress.level, progress.xp
	local newSkins = Inventory.grantLevelRewards(data, levelUp.levels)

	local coins = Progression.coinsForPlace(me.place)
	data.Coins += coins + levelUp.coins

	data.Stats.Matches += 1
	data.Stats.Hits += me.hits
	if me.place == 1 then
		data.Stats.Wins += 1
	end
	BotDifficulty.record(data.Bot, me.place == 1)

	return {
		place = me.place,
		rating = delta,
		newRating = data.Rating,
		rankName = newRank.name,
		rankUp = newRank.index > oldRank.index,
		rankDown = newRank.index < oldRank.index,
		xp = xp,
		coins = coins,
		levelCoins = levelUp.coins,
		levelUps = levelUp.levels,
		newSkins = newSkins, -- seviye ödülü skin'leri
		level = data.Level,
		xpInLevel = data.Xp,
		xpToNext = Progression.xpToNext(data.Level),
	}
end

return MatchResults
