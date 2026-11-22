-- Shop sunucusu: kuşanma, Coin ile skin alma, kasa açma, Robux makbuzları (ProcessReceipt), ücretli rastgele ürün politikası.
-- İstemci sadece İSTER (ShopRequest); fiyat, sahiplik ve kasa sonucu burada kararlaştırılır.
-- Makbuz kuralı: ödül KAYDA GEÇMEDEN Roblox'a "verildi" denmez; aynı makbuz ikinci kez ödül vermez (data.Receipts).
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerData = require(script.Parent.PlayerData)
local Inventory = require(script.Parent.Inventory)
local Analytics = require(script.Parent.Analytics)

local ShopServer = {}

local RECEIPT_MEMORY = 50
local rng = Random.new()
local lastRequest = {} -- [Player] = os.clock() (istek sıklığı sınırı)

-- Ücretli rastgele ürün kısıtı (bazı ülkeler/yaşlar). Coin Robux ile satılmadığı sürece kasa serbesttir;
-- Config.Crates.CoinsPurchasableWithRobux açılırsa kısıtlı hesaplarda kasa kapanır.
local function checkPolicy(player: Player)
	local ok, info = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	local profile = PlayerData.get(player)
	if profile then
		profile.paidRandomRestricted = ok and info and info.ArePaidRandomItemsRestricted == true
		player:SetAttribute("PaidRandomRestricted", profile.paidRandomRestricted)
	end
end

function ShopServer.cratesAllowed(profile): boolean
	return not (Config.Crates.CoinsPurchasableWithRobux and profile.paidRandomRestricted)
end

local function handle(player: Player, action, id)
	local profile = PlayerData.get(player)
	if not profile then
		return { ok = false, error = "Loading..." }
	end
	local data = profile.data
	if action == "Equip" then
		local ok, err = Inventory.equip(data, id)
		if ok then
			PlayerData.publish(player)
			PlayerData.saveSoon(player)
		end
		return { ok = ok, error = err }
	elseif action == "BuyCoins" then
		local before = data.Coins
		local ok, err = Inventory.buyWithCoins(data, id)
		if ok then
			Analytics.coinsSpent(player, data.Coins, before - data.Coins, "Skin", id)
			Inventory.equip(data, id)
			PlayerData.publish(player)
			PlayerData.saveSoon(player)
		end
		return { ok = ok, error = err }
	elseif action == "OpenCrate" then
		if not ShopServer.cratesAllowed(profile) then
			return { ok = false, error = "Crates are not available in your region" }
		end
		local before = data.Coins
		local ok, result = Inventory.openCrate(data, rng)
		if not ok then
			return { ok = false, error = result }
		end
		Analytics.coinsSpent(player, before - Config.Crates.Price, Config.Crates.Price, "Crate", "Crate")
		if result.refund > 0 then
			Analytics.coinsEarned(player, data.Coins, result.refund, "CrateDuplicate")
		end
		Analytics.custom(player, "CrateOpened", result.rarity, { Skin = result.id, Duplicate = tostring(result.duplicate) })
		PlayerData.publish(player)
		PlayerData.saveSoon(player)
		return { ok = true, result = result }
	end
	return { ok = false, error = "Unknown action" }
end

-- Robux makbuzu: kayda geçirip kaydedebilirsek "verildi", yoksa Roblox sonra tekrar dener
local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = PlayerData.waitFor(player, 15)
	if not profile or not profile.canSave then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- kayıt yoksa ödül verilmiş sayılmaz
	end
	local data = profile.data
	if table.find(data.Receipts, receipt.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- daha önce işlendi
	end
	local item = Catalog.byProductId(receipt.ProductId)
	if not item then
		warn(`[Shop] Unknown product {receipt.ProductId}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local newlyOwned = Inventory.grant(data, item.id)
	table.insert(data.Receipts, receipt.PurchaseId)
	while #data.Receipts > RECEIPT_MEMORY do
		table.remove(data.Receipts, 1)
	end
	if PlayerData.saveNow(player) then
		Inventory.equip(data, item.id)
		PlayerData.publish(player)
		Analytics.custom(player, "RobuxSkin", receipt.CurrencySpent, { Skin = item.id })
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	-- kaydedilemedi: bellekteki ödülü geri al, Roblox tekrar denediğinde yeniden verilir
	table.remove(data.Receipts, table.find(data.Receipts, receipt.PurchaseId) :: number)
	if newlyOwned then
		data.Skins[item.id] = nil
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function ShopServer.start()
	local folder = ReplicatedStorage:WaitForChild(Net.FolderName)
	local request = folder:FindFirstChild(Net.ShopRequest) or Instance.new("RemoteFunction")
	request.Name = Net.ShopRequest
	request.Parent = folder
	request.OnServerInvoke = function(player, action, id)
		local t = os.clock()
		if lastRequest[player] and t - lastRequest[player] < 0.25 then
			return { ok = false, error = "Too fast" }
		end
		lastRequest[player] = t
		if type(action) ~= "string" or (id ~= nil and type(id) ~= "string") then
			return { ok = false, error = "Bad request" }
		end
		return handle(player, action, id)
	end
	-- Ayarlar (müzik, efekt, düğme boyutu): aralık ve adım sunucuda denetlenir
	local setSetting = folder:FindFirstChild(Net.SetSetting) or Instance.new("RemoteEvent")
	setSetting.Name = Net.SetSetting
	setSetting.Parent = folder
	setSetting.OnServerEvent:Connect(function(player, name, value)
		local rule = type(name) == "string" and Config.Settings[name]
		local profile = PlayerData.get(player)
		if not rule or not profile or type(value) ~= "number" or value ~= value then
			return
		end
		local t = os.clock()
		if lastRequest[player] and t - lastRequest[player] < 0.1 then
			return
		end
		lastRequest[player] = t
		profile.data.Settings[name] = math.clamp(math.floor(value / rule.Step + 0.5) * rule.Step, rule.Min, rule.Max)
		PlayerData.publish(player)
		PlayerData.saveSoon(player)
	end)

	MarketplaceService.ProcessReceipt = processReceipt
	Players.PlayerAdded:Connect(function(player)
		if PlayerData.waitFor(player) then
			checkPolicy(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

ShopServer._handle = handle -- test erişimi
ShopServer._processReceipt = processReceipt

return ShopServer
