-- Ekonomi simülasyonu: oyunun GERÇEK Config / Progression / Inventory kodunu kullanır (tools/simulate.py kurar ve çalıştırır).
-- Oyuncu maç oynar (sıra rastgele), Coin biriktirir, parası yettikçe kasa açar. Ölçülen: ilk kasa, ilk Epic+, bütün Common+Rare.
local S = require("./stubs")
local Config = require("./Config")
local Catalog = require("./Catalog")
local Progression = require("./Progression")
local Inventory = require("./Inventory")

local PLAYERS = 300
local MATCH_MINUTES = 1.75 -- ortalama maç + menü süresi
local MAX_MATCHES = 2000
local PLACE_WEIGHTS = { 25, 25, 25, 25 } -- 4 kişilik maçta sıra dağılımı (botlar zorluğa göre ayarlanır: ~eşit)

local pool = Catalog.cratePool()
local commonRare = {}
for rarity = 1, 2 do
	for _, item in pool[rarity] do
		table.insert(commonRare, item.id)
	end
end

local function pick(rng, weights)
	local total = 0
	for _, w in weights do
		total += w
	end
	local roll = rng:NextNumber() * total
	for index, w in weights do
		roll -= w
		if roll < 0 then
			return index
		end
	end
	return #weights
end

local function median(list)
	table.sort(list)
	return list[math.max(1, math.floor(#list / 2 + 0.5))]
end

local firstCrate, firstEpic, allCommonRare, coinsPerHour = {}, {}, {}, {}
for player = 1, PLAYERS do
	local rng = S.Random.new(player * 7919)
	local data = {
		Level = 1, Xp = 0, Coins = Config.Progression.StartCoins, Skins = {}, Equipped = {}, PendingSkinLevels = {}, SeasonRewards = {},
	}
	Inventory.ensure(data)
	local crates, earned = 0, 0
	local gotCrate, gotEpic, gotAll = nil, nil, nil
	for match = 1, MAX_MATCHES do
		local place = pick(rng, PLACE_WEIGHTS)
		local hits = if rng:NextNumber() < 0.45 then 1 else 0
		local progress = { level = data.Level, xp = data.Xp }
		local levelUp = Progression.addXp(progress, Progression.xpForMatch(place, hits))
		data.Level, data.Xp = progress.level, progress.xp
		Inventory.grantLevelRewards(data, levelUp.levels)
		local coins = Progression.coinsForPlace(place) + levelUp.coins
		data.Coins += coins
		if match <= 34 then
			earned += coins -- ilk ~1 saat
		end
		while data.Coins >= Config.Crates.Price do
			local _, result = Inventory.openCrate(data, rng)
			crates += 1
			gotCrate = gotCrate or match
			if result.rarity >= 3 and not gotEpic then
				gotEpic = match
			end
		end
		if not gotAll then
			local done = true
			for _, id in commonRare do
				if not data.Skins[id] then
					done = false
					break
				end
			end
			if done then
				gotAll = match
			end
		end
		if gotEpic and gotAll then
			break
		end
	end
	table.insert(firstCrate, gotCrate or MAX_MATCHES)
	table.insert(firstEpic, gotEpic or MAX_MATCHES)
	table.insert(allCommonRare, gotAll or MAX_MATCHES)
	table.insert(coinsPerHour, earned)
end

local function minutes(matches)
	return matches * MATCH_MINUTES
end
print(string.format("crate price %d, players %d, match %.2f min", Config.Crates.Price, PLAYERS, MATCH_MINUTES))
print(string.format("coins in first hour (median): %d", median(coinsPerHour)))
print(string.format("first crate: median %d matches (%.0f min)   target 3-5 matches", median(firstCrate), minutes(median(firstCrate))))
print(string.format("first Epic+: median %d matches (%.0f min)   target ~60 min", median(firstEpic), minutes(median(firstEpic))))
print(string.format("all Common+Rare (%d skins): median %d matches (%.1f h)   target ~10 h", #commonRare, median(allCommonRare), minutes(median(allCommonRare)) / 60))
print("DONE")
