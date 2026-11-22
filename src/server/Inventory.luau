-- Skin envanteri (saf hesap; oyuncu kaydını yerinde değiştirir): sahiplik, kuşanma, Coin ile alma, kasa çekilişi,
-- seviye/sezon ödülleri, bot görünümü. Sunucu dışında çağrılmaz; istemci sadece ister.
-- data.Skins = { [skinId] = true }, data.Equipped = { Paint, Trail, Explosion }
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))

local Inventory = {}

function Inventory.owns(data, id: string): boolean
	return data.Skins[id] == true
end

-- Döner: yeni mi kazanıldı
function Inventory.grant(data, id: string): boolean
	if not Catalog.get(id) or data.Skins[id] then
		return false
	end
	data.Skins[id] = true
	return true
end

-- Seviye ödülleri (Catalog.LevelRewards). Döner: yeni kazanılan skin kimlikleri
function Inventory.grantLevelRewards(data, levels: { number }): { string }
	local granted = {}
	for _, level in levels do
		local id = Catalog.LevelRewards[level]
		if id and Inventory.grant(data, id) then
			table.insert(granted, id)
		end
	end
	return granted
end

-- Sezon sonu rütbe skin'leri (data.SeasonRewards[sezon] = rütbe adı). Döner: yeni kazanılanlar
function Inventory.grantSeasonRewards(data): { string }
	local granted = {}
	for season, rankBase in data.SeasonRewards do
		local id = Catalog.seasonSkinId(tonumber(season) or 0, rankBase)
		if Inventory.grant(data, id) then
			table.insert(granted, id)
		end
	end
	return granted
end

-- Girişte: varsayılanlar sahipli ve kuşanılı, bekleyen ödüller verilir, sahip olunmayan kuşanılı skin varsayılana döner
function Inventory.ensure(data)
	-- katalogdan kaldırılan skin'ler (ör. eski gövde skin'leri) ve türler kayıttan silinir
	for id in data.Skins do
		if not Catalog.get(id) then
			data.Skins[id] = nil
		end
	end
	for kind in data.Equipped do
		if not table.find(Catalog.Kinds, kind) then
			data.Equipped[kind] = nil
		end
	end
	for kind, id in Catalog.defaults() do
		data.Skins[id] = true
		if not data.Equipped[kind] then
			data.Equipped[kind] = id
		end
	end
	for kind, id in data.Equipped do
		local item = Catalog.get(id)
		if not item or item.kind ~= kind or not data.Skins[id] then
			data.Equipped[kind] = Catalog.defaults()[kind]
		end
	end
	if #data.PendingSkinLevels > 0 then
		Inventory.grantLevelRewards(data, data.PendingSkinLevels)
		table.clear(data.PendingSkinLevels)
	end
	Inventory.grantSeasonRewards(data)
end

function Inventory.equip(data, id: string): (boolean, string?)
	local item = Catalog.get(id)
	if not item then
		return false, "Unknown skin"
	end
	if not data.Skins[id] then
		return false, "You don't own this skin"
	end
	data.Equipped[item.kind] = id
	return true, nil
end

function Inventory.buyWithCoins(data, id: string): (boolean, string?)
	local item = Catalog.get(id)
	if not item then
		return false, "Unknown skin"
	end
	if data.Skins[id] then
		return false, "Already owned"
	end
	local price = Catalog.coinPrice(item)
	if not price then
		return false, "Not sold for Coins"
	end
	if data.Coins < price then
		return false, "Not enough Coins"
	end
	data.Coins -= price
	data.Skins[id] = true
	return true, nil
end

-- Nadirlik çekilişi (Config.Rarities Weight): rng:NextNumber() 0..1
function Inventory.rollRarity(rng): number
	local total = 0
	for _, rarity in Config.Rarities do
		total += rarity.Weight
	end
	local roll = rng:NextNumber() * total
	for index, rarity in Config.Rarities do
		roll -= rarity.Weight
		if roll < 0 then
			return index
		end
	end
	return #Config.Rarities
end

-- Kasa: SONUCU SUNUCU seçer. Döner: ok, sonuç { id, rarity, duplicate, refund } ya da hata
function Inventory.openCrate(data, rng): (boolean, any)
	local price = Config.Crates.Price
	if data.Coins < price then
		return false, "Not enough Coins"
	end
	local pool = Catalog.cratePool()
	local rarity = Inventory.rollRarity(rng)
	while #pool[rarity] == 0 and rarity > 1 do
		rarity -= 1 -- o nadirlikte skin yoksa bir alta düş (katalog boşsa)
	end
	local list = pool[rarity]
	local item = list[rng:NextInteger(1, #list)]
	data.Coins -= price
	local duplicate = data.Skins[item.id] == true
	local refund = 0
	if duplicate then
		refund = Config.Rarities[rarity].Refund
		data.Coins += refund
	else
		data.Skins[item.id] = true
	end
	return true, { id = item.id, rarity = rarity, duplicate = duplicate, refund = refund }
end

-- Bot görünümü: her türden kasa skin'i ya da varsayılan (çoğunlukla yaygın olanlar: gerçek oyuncu gibi)
function Inventory.botEquipped(rng)
	local equipped = Catalog.defaults()
	local pool = Catalog.cratePool()
	for _, kind in Catalog.Kinds do
		if rng:NextNumber() < 0.7 then
			local rarity = Inventory.rollRarity(rng)
			local candidates = {}
			for _, item in pool[rarity] do
				if item.kind == kind then
					table.insert(candidates, item.id)
				end
			end
			if #candidates > 0 then
				equipped[kind] = candidates[rng:NextInteger(1, #candidates)]
			end
		end
	end
	return equipped
end

return Inventory
