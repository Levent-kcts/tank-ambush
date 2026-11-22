-- Shop ve kasalar: katalog bütünlüğü, kasa oranları (çok sayıda çekilişle %60/25/10/4/1), envanter kuralları (varsayılanlar, kuşanma,
-- Coin ile alma, Coin ile satılmayanlar, tekrar çıkan skin'in Coin'e dönmesi), seviye/sezon ödülleri, bot skin'leri,
-- Shop istekleri ve Robux makbuzu (kayda geçmeden "verildi" yok, aynı makbuz iki kez ödül vermez, kayıt hatasında geri alma).
local S = require("./stubs")
local Config = require("./Config")
local Catalog = require("./Catalog")
local Inventory = require("./Inventory")
local PlayerData = require("./PlayerData")
local ShopServer = require("./ShopServer")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

S.task.wait = function() end

-- ===== Katalog
local seen = {}
for _, item in Catalog.Items do
	check(not seen[item.id], `duplicate skin id {item.id}`)
	seen[item.id] = true
	check(table.find(Catalog.Kinds, item.kind) ~= nil, `{item.id}: unknown kind`)
	check(Config.Rarities[item.rarity] ~= nil, `{item.id}: bad rarity`)
	check(not (item.crate and item.reward), `{item.id}: reward skins must not drop from crates`)
end
local defaults = Catalog.defaults()
for _, kind in Catalog.Kinds do
	check(defaults[kind] ~= nil, `no default {kind}`)
end
local pool = Catalog.cratePool()
for index, rarity in Config.Rarities do
	check(#pool[index] > 0, `crate has no {rarity.Name} skins`)
end
for level, id in Catalog.LevelRewards do
	check(Catalog.get(id) ~= nil and table.find(Config.Progression.SkinLevels, level) ~= nil, `level reward {level} mismatch`)
end
check(Catalog.coinPrice(Catalog.get("paint_golden")) == nil and Catalog.coinPrice(Catalog.get("paint_diamond")) == nil, "Legendary/Mythic not sold for Coins")
check(Catalog.coinPrice(Catalog.get("paint_tiger")) == Config.Rarities[2].CoinPrice, "Rare coin price")
check(Catalog.coinPrice(Catalog.get("paint_mint")) == nil and Catalog.robuxPrice(Catalog.get("paint_mint")) == nil, "reward skins are not sold")
local season = Catalog.get(Catalog.seasonSkinId(3, "Gold"))
check(season and season.kind == "Paint" and season.reward == "Season 3", "season skin is generated")
check(Catalog.appearance({ Paint = "nope", Trail = "paint_ocean" }).Trail.id == "trail_basic", "bad equipped ids fall back to defaults")
-- Eski kayıttaki gövde skin'leri (kaldırıldı) girişte temizlenir
local legacy = PlayerData.defaultData()
legacy.Skins.body_twin = true
legacy.Equipped.Body = "body_twin"
Inventory.ensure(legacy)
check(legacy.Skins.body_twin == nil and legacy.Equipped.Body == nil, "removed body skins are cleaned from saves")

-- ===== Kasa oranları (çok çekiliş)
local rng = S.Random.new(12345)
local counts = { 0, 0, 0, 0, 0 }
local rolls = 40000
for _ = 1, rolls do
	local rarity = Inventory.rollRarity(rng)
	counts[rarity] += 1
end
for index, rarity in Config.Rarities do
	local share = counts[index] / rolls * 100
	local tolerance = math.max(0.6, rarity.Weight * 0.08)
	check(math.abs(share - rarity.Weight) <= tolerance, `{rarity.Name}: {share}% vs {rarity.Weight}%`)
end
print(`crate shares: {counts[1] / rolls * 100} / {counts[2] / rolls * 100} / {counts[3] / rolls * 100} / {counts[4] / rolls * 100} / {counts[5] / rolls * 100}`)

-- ===== Envanter
local data = PlayerData.defaultData()
Inventory.ensure(data)
for kind, id in defaults do
	check(data.Skins[id] and data.Equipped[kind] == id, `default {kind} owned and equipped`)
end
check(not Inventory.equip(data, "paint_tiger"), "cannot equip unowned skin")
local startCoins = Config.Rarities[2].CoinPrice + 100 -- fiyat Config'ten: fiyat değişince test bozulmasın
data.Coins = startCoins
local bought = Inventory.buyWithCoins(data, "paint_tiger")
check(bought and data.Coins == startCoins - Config.Rarities[2].CoinPrice and data.Skins.paint_tiger, "buy Rare with Coins")
check(not Inventory.buyWithCoins(data, "paint_tiger"), "cannot buy twice")
check(not Inventory.buyWithCoins(data, "paint_golden"), "cannot buy Legendary with Coins")
data.Coins = 10
check(not Inventory.buyWithCoins(data, "paint_ocean"), "not enough Coins")
check(Inventory.equip(data, "paint_tiger") and data.Equipped.Paint == "paint_tiger", "equip owned skin")
data.Equipped.Paint = "paint_diamond" -- sahip olunmayan (bozuk kayıt) -> girişte varsayılana döner
Inventory.ensure(data)
check(data.Equipped.Paint == "paint_factory", "unowned equipped skin resets on load")

-- Kasa: fiyat düşer, yeni skin eklenir; tekrar çıkarsa Coin'e döner
local crate = PlayerData.defaultData()
Inventory.ensure(crate)
crate.Coins = Config.Crates.Price - 1
check(not Inventory.openCrate(crate, rng), "crate needs enough Coins")
crate.Coins = Config.Crates.Price * 400
local newCount, dupes = 0, 0
for _ = 1, 400 do
	local before = crate.Coins
	local ok, result = Inventory.openCrate(crate, rng)
	check(ok and Catalog.get(result.id).crate, "crate result comes from the crate pool")
	if result.duplicate then
		dupes += 1
		check(crate.Coins == before - Config.Crates.Price + Config.Rarities[result.rarity].Refund, "duplicate refund by rarity")
	else
		newCount += 1
	end
end
check(newCount > 10 and dupes > 0, "crates give new skins and duplicates")
for _, list in pool do
	for _, item in list do
		if item.rarity <= 2 then
			check(crate.Skins[item.id], `400 crates should collect all Common/Rare ({item.id})`)
		end
	end
end

-- Seviye ve sezon ödülleri
local reward = PlayerData.defaultData()
check(#Inventory.grantLevelRewards(reward, { 4, 5, 6 }) == 1 and reward.Skins.paint_mint, "level 5 reward")
reward.SeasonRewards["2"] = "Platinum"
local seasonal = Inventory.grantSeasonRewards(reward)
check(#seasonal == 1 and reward.Skins.season2_platinum, "season reward skin")
check(#Inventory.grantSeasonRewards(reward) == 0, "season reward only once")
reward.PendingSkinLevels = { 10 }
Inventory.ensure(reward)
check(reward.Skins.trail_bubble and #reward.PendingSkinLevels == 0, "pending level skins granted on load")

-- Bot skin'leri geçerli
for seed = 1, 30 do
	local equipped = Inventory.botEquipped(S.Random.new(seed))
	for _, kind in Catalog.Kinds do
		local item = Catalog.get(equipped[kind])
		check(item and item.kind == kind, "bot skin valid")
	end
end

-- ===== Shop istekleri ve makbuz
local player = S.newInstance("Player")
player.Name, player.UserId, player.DisplayName = "Buyer", 777, "Buyer"
rawset(player, "Parent", S.newInstance("Players"))
S.playersById[777] = player
PlayerData.onPlayerAdded(player)
local profile = PlayerData.get(player)
profile.data.Coins = Config.Rarities[1].CoinPrice + Config.Crates.Price + 100
check(ShopServer._handle(player, "BuyCoins", "paint_ocean").ok and profile.data.Equipped.Paint == "paint_ocean", "BuyCoins equips")
check(not ShopServer._handle(player, "Equip", "paint_diamond").ok, "Equip unowned refused")
local opened = ShopServer._handle(player, "OpenCrate")
check(opened.ok and opened.result and Catalog.get(opened.result.id), "OpenCrate returns a server result")
check(not ShopServer._handle(player, "Hack", "x").ok, "unknown action refused")

Catalog.ProductIds.paint_rainbow = 4242
local receipt = { PlayerId = 777, PurchaseId = "r-1", ProductId = 4242, CurrencySpent = 79 }
check(ShopServer._processReceipt(receipt) == "PurchaseGranted" and profile.data.Skins.paint_rainbow, "Robux receipt grants skin")
check(S.datastore["Player_777"].Skins.paint_rainbow, "granted skin was saved BEFORE PurchaseGranted")
check(ShopServer._processReceipt(receipt) == "PurchaseGranted" and #profile.data.Receipts == 1, "same receipt not granted twice")
-- kayıt hatası: ödül geri alınır, Roblox tekrar dener
Catalog.ProductIds.trail_rainbow = 4343
S.datastoreFailures = 3
local failing = { PlayerId = 777, PurchaseId = "r-2", ProductId = 4343, CurrencySpent = 99 }
check(ShopServer._processReceipt(failing) == "NotProcessedYet", "save failure -> NotProcessedYet")
S.datastoreFailures = 0
check(not profile.data.Skins.trail_rainbow and not table.find(profile.data.Receipts, "r-2"), "failed receipt rolled back")
check(ShopServer._processReceipt(failing) == "PurchaseGranted" and profile.data.Skins.trail_rainbow, "retry grants once saved")
check(ShopServer._processReceipt({ PlayerId = 999, PurchaseId = "x", ProductId = 4242 }) == "NotProcessedYet", "offline player -> NotProcessedYet")

print("DONE")
