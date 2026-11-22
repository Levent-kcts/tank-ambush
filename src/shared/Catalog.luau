-- Skin kataloğu (sadece kozmetik). Türler: Paint (tank boyası), Trail (mermi izi), Explosion (vurulunca patlama).
-- Gövde biçimi skin'i YOK (sahibin kararı): herkes aynı tank biçimini kullanır, görünüş farkı avantaj gibi algılanmasın.
-- rarity: Config.Rarities sırası (1 Common .. 5 Mythic). default = herkeste bedava var. crate = kasadan çıkabilir.
-- productId: Developer Product (0 = henüz yok, düğme "Coming soon" der). Sezon skin'leri dinamik: "season<n>_<rank>".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Catalog = {}

Catalog.Kinds = { "Paint", "Trail", "Explosion" }

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Görünüm alanları: Paint { main, accent, pattern = "solid"|"stripe"|"camo"|"dots"|"neon", material?, motif? }
-- motif: adına uygun süs (client/TankMotifs; sahibin isteği 2026-10-24: üzüm deseni, bulutlar, yıldızlar...)
-- Trail { color, color2?, width, puffs? = "cloud"|"bubble" (mermi arkasında bulut/baloncuk bırakır) }, Explosion { style, color }
Catalog.Items = {
	-- ===== Boyalar
	{ id = "paint_factory", kind = "Paint", name = "Factory Red", rarity = 1, default = true, main = rgb(255, 92, 92), accent = rgb(220, 60, 60), pattern = "solid", motif = "star" },
	{ id = "paint_ocean", kind = "Paint", name = "Ocean Blue", rarity = 1, crate = true, main = rgb(80, 160, 255), accent = rgb(50, 120, 230), pattern = "solid", motif = "waves" },
	{ id = "paint_lime", kind = "Paint", name = "Lime", rarity = 1, crate = true, main = rgb(120, 215, 90), accent = rgb(80, 175, 60), pattern = "solid", motif = "lime" },
	{ id = "paint_sunny", kind = "Paint", name = "Sunny", rarity = 1, crate = true, main = rgb(255, 210, 70), accent = rgb(240, 170, 40), pattern = "solid", motif = "sun" },
	{ id = "paint_grape", kind = "Paint", name = "Grape", rarity = 1, crate = true, main = rgb(170, 110, 240), accent = rgb(130, 80, 210), pattern = "solid", motif = "grapes" },
	{ id = "paint_bubblegum", kind = "Paint", name = "Bubblegum", rarity = 1, crate = true, main = rgb(255, 150, 205), accent = rgb(240, 110, 175), pattern = "solid", motif = "bubbles" },
	{ id = "paint_snow", kind = "Paint", name = "Snow", rarity = 1, crate = true, main = rgb(240, 244, 250), accent = rgb(190, 200, 215), pattern = "solid", motif = "snow" },
	{ id = "paint_tiger", kind = "Paint", name = "Tiger Stripe", rarity = 2, crate = true, main = rgb(255, 150, 50), accent = rgb(50, 45, 45), pattern = "stripe", motif = "tiger" },
	{ id = "paint_skycamo", kind = "Paint", name = "Sky Camo", rarity = 2, crate = true, main = rgb(130, 190, 240), accent = rgb(70, 120, 190), pattern = "camo", motif = "clouds" },
	{ id = "paint_mintdots", kind = "Paint", name = "Mint Dots", rarity = 2, crate = true, main = rgb(150, 235, 200), accent = rgb(255, 255, 255), pattern = "dots", motif = "dots" },
	{ id = "paint_navy", kind = "Paint", name = "Navy Two-Tone", rarity = 2, crate = true, main = rgb(60, 80, 150), accent = rgb(240, 240, 240), pattern = "stripe", motif = "navystars" },
	{ id = "paint_lava", kind = "Paint", name = "Lava", rarity = 3, crate = true, main = rgb(70, 50, 50), accent = rgb(255, 110, 30), pattern = "neon", motif = "lava" },
	{ id = "paint_galaxy", kind = "Paint", name = "Galaxy", rarity = 3, crate = true, main = rgb(60, 40, 120), accent = rgb(255, 240, 180), pattern = "dots", motif = "galaxy" },
	{ id = "paint_candy", kind = "Paint", name = "Candy Stripe", rarity = 3, crate = true, main = rgb(255, 255, 255), accent = rgb(255, 80, 110), pattern = "stripe", motif = "candy" },
	{ id = "paint_golden", kind = "Paint", name = "Golden", rarity = 4, crate = true, main = rgb(255, 205, 70), accent = rgb(255, 240, 160), pattern = "solid", material = "Foil", motif = "crown" },
	{ id = "paint_rainbow", kind = "Paint", name = "Rainbow", rarity = 4, crate = true, main = rgb(255, 120, 120), accent = rgb(110, 200, 255), pattern = "camo", motif = "rainbow" },
	{ id = "paint_diamond", kind = "Paint", name = "Diamond", rarity = 5, crate = true, main = rgb(185, 238, 255), accent = rgb(120, 200, 255), pattern = "solid", material = "Glass", motif = "crystal" },
	-- seviye ödülleri (kasadan çıkmaz, satılmaz)
	{ id = "paint_mint", kind = "Paint", name = "Fresh Mint", rarity = 2, main = rgb(120, 230, 190), accent = rgb(60, 180, 150), pattern = "solid", reward = "Level 5", motif = "leaves" },
	{ id = "paint_racer", kind = "Paint", name = "Racing Stripe", rarity = 3, main = rgb(40, 120, 220), accent = rgb(255, 255, 255), pattern = "stripe", reward = "Level 20", motif = "checker" },

	-- ===== Mermi izleri
	{ id = "trail_basic", kind = "Trail", name = "Basic", rarity = 1, default = true, color = rgb(255, 230, 120), width = 0.5 },
	{ id = "trail_white", kind = "Trail", name = "Cloud", rarity = 1, crate = true, color = rgb(255, 255, 255), width = 0.6, puffs = "cloud" },
	{ id = "trail_blue", kind = "Trail", name = "Ice", rarity = 1, crate = true, color = rgb(120, 200, 255), width = 0.6 },
	{ id = "trail_fire", kind = "Trail", name = "Fire", rarity = 2, crate = true, color = rgb(255, 140, 40), color2 = rgb(255, 60, 30), width = 0.8 },
	{ id = "trail_mint", kind = "Trail", name = "Mint", rarity = 2, crate = true, color = rgb(120, 255, 190), width = 0.8 },
	{ id = "trail_laser", kind = "Trail", name = "Pink Laser", rarity = 3, crate = true, color = rgb(255, 90, 200), color2 = rgb(255, 200, 240), width = 1 },
	{ id = "trail_gold", kind = "Trail", name = "Golden Spark", rarity = 4, crate = true, color = rgb(255, 215, 80), color2 = rgb(255, 255, 220), width = 1.1 },
	{ id = "trail_rainbow", kind = "Trail", name = "Rainbow", rarity = 5, crate = true, color = rgb(255, 80, 80), color2 = rgb(80, 160, 255), width = 1.3 },
	{ id = "trail_bubble", kind = "Trail", name = "Bubbles", rarity = 2, color = rgb(160, 230, 255), color2 = rgb(255, 255, 255), width = 0.9, reward = "Level 10", puffs = "bubble" },

	-- ===== Patlamalar
	{ id = "boom_classic", kind = "Explosion", name = "Classic Boom", rarity = 1, default = true, style = "Classic", color = rgb(255, 170, 60) },
	{ id = "boom_smoke", kind = "Explosion", name = "Smoke Puff", rarity = 1, crate = true, style = "Smoke", color = rgb(200, 200, 205) },
	{ id = "boom_pixel", kind = "Explosion", name = "Pixel Pop", rarity = 2, crate = true, style = "Pixel", color = rgb(120, 220, 255) },
	{ id = "boom_confetti", kind = "Explosion", name = "Confetti", rarity = 3, crate = true, style = "Confetti", color = rgb(255, 120, 200) },
	{ id = "boom_lightning", kind = "Explosion", name = "Lightning", rarity = 4, crate = true, style = "Lightning", color = rgb(130, 200, 255) },
	{ id = "boom_starburst", kind = "Explosion", name = "Starburst", rarity = 5, crate = true, style = "Starburst", color = rgb(255, 230, 120) },
	{ id = "boom_hearts", kind = "Explosion", name = "Hearts", rarity = 3, style = "Confetti", color = rgb(255, 110, 150), reward = "Level 30" },
}

-- Seviye ödülleri (Config.Progression.SkinLevels ile aynı seviyeler)
Catalog.LevelRewards = { [5] = "paint_mint", [10] = "trail_bubble", [20] = "paint_racer", [30] = "boom_hearts" }

-- Developer Product kimlikleri (Creator Hub'da oluşturulunca doldurulur; 0 = "Coming soon")
-- Creator Hub'da 2026-10-23'te oluşturuldu (deneyim 10772392196), Managed pricing KAPALI: fiyat Config.Rarities Robux ile aynı kalsın
Catalog.ProductIds = {
	-- Rare (25 R$)
	paint_tiger = 3721489300,
	paint_skycamo = 3721489447,
	paint_mintdots = 3721489650,
	paint_navy = 3721489708,
	trail_fire = 3721489761,
	trail_mint = 3721489810,
	boom_pixel = 3721490038,
	-- Epic (49 R$)
	paint_lava = 3721490094,
	paint_galaxy = 3721490149,
	paint_candy = 3721490181,
	trail_laser = 3721490399,
	boom_confetti = 3721490469,
	-- Legendary (79 R$)
	paint_golden = 3721490532,
	paint_rainbow = 3721490593,
	trail_gold = 3721490835,
	boom_lightning = 3721490894,
	-- Mythic (99 R$)
	paint_diamond = 3721490944,
	trail_rainbow = 3721491005,
	boom_starburst = 3721491066,
}

local byId = {}
for _, item in Catalog.Items do
	byId[item.id] = item
end

-- Sezon sonu rütbe skin'i (satılmaz): o sezona özel boya, rütbe renginde, neon desenli
local function seasonItem(id: string)
	local season, rankName = string.match(id, "^season(%d+)_(%a+)$")
	if not season then
		return nil
	end
	for index, rank in Config.Ranks do
		if string.lower(rank.Name) == rankName then
			local rarity = math.clamp(index - 1, 1, 5)
			return {
				id = id,
				kind = "Paint",
				name = `S{season} {rank.Name}`,
				rarity = rarity,
				main = rank.Color,
				accent = Color3.fromRGB(255, 255, 255),
				pattern = "neon",
				reward = `Season {season}`,
			}
		end
	end
	return nil
end

function Catalog.seasonSkinId(season: number, rankBase: string): string
	return `season{season}_{string.lower(rankBase)}`
end

function Catalog.get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return byId[id] or seasonItem(id)
end

function Catalog.rarity(item)
	return Config.Rarities[item.rarity]
end

function Catalog.productId(item): number
	return Catalog.ProductIds[item.id] or 0
end

-- Coin fiyatı (nil = Coin ile satılmaz: Legendary/Mythic, ödül skin'leri, varsayılanlar)
function Catalog.coinPrice(item): number?
	if item.default or item.reward or not item.crate then
		return nil
	end
	return Catalog.rarity(item).CoinPrice
end

function Catalog.robuxPrice(item): number?
	if item.default or item.reward or not item.crate then
		return nil
	end
	return Catalog.rarity(item).Robux
end

function Catalog.byProductId(productId: number)
	for itemId, id in Catalog.ProductIds do
		if id == productId and id ~= 0 then
			return byId[itemId]
		end
	end
	return nil
end

-- Kasadan çıkabilecekler, nadirliğe göre
function Catalog.cratePool()
	local pool = {}
	for index = 1, #Config.Rarities do
		pool[index] = {}
	end
	for _, item in Catalog.Items do
		if item.crate then
			table.insert(pool[item.rarity], item)
		end
	end
	return pool
end

function Catalog.defaults()
	local list = {}
	for _, item in Catalog.Items do
		if item.default then
			list[item.kind] = item.id
		end
	end
	return list
end

-- Görünüm: { Paint = item, Trail = item, Explosion = item } (eksik/yanlış kimlik varsayılana düşer)
function Catalog.appearance(equipped)
	local defaults = Catalog.defaults()
	local result = {}
	for _, kind in Catalog.Kinds do
		local item = Catalog.get(equipped and equipped[kind])
		if not item or item.kind ~= kind then
			item = byId[defaults[kind]]
		end
		result[kind] = item
	end
	return result
end

return Catalog
