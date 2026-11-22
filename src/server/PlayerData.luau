-- Oyuncu kaydı (DataStore): yükleme, oturum kilidi, otomatik/anlık/çıkış kaydı, sezon devri, istemciye özet (Player öznitelikleri).
-- Rehber §4 kuralları:
--   * Kayıt YÜKLENEMEZSE o oturumda KAYDETMEZ (eski ilerleme boş veriyle ezilmesin); oyuncu varsayılan veriyle oynar.
--   * Kayıtta Lock = { id, t }. Başka sunucunun TAZE kilidi varsa girişte en çok LockWaitSeconds beklenir; LockStaleSeconds'tan eski kilit devralınır;
--     kilidi kaybeden sunucu o oyuncu için kaydetmeyi bırakır.
--   * Çıkış/kapanış kaydı 4, anlık kayıt 3 kez dener; otomatik kayıt AutoSaveSeconds'ta bir.
--   * Config.Save.StudioReadOnly: Studio kaydı okur, YAZMAZ (çekim / test sırasında gerçek kayıt değişmesin).
-- StoreName YAYINDAN SONRA ASLA değişmez.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Progression = require(Shared:WaitForChild("Progression"))
local Inventory = require(script.Parent.Inventory)

local PlayerData = {}

local SERVER_ID = HttpService:GenerateGUID(false)
local DATA_VERSION = 1

local store = nil -- ilk kullanımda açılır (Studio'da API kapalıysa hata verir, yakalanır)
local profiles = {} -- [Player] = { data, loaded, canSave, lastSave, dirty }

local function getStore()
	if not store then
		store = DataStoreService:GetDataStore(Config.Save.StoreName)
	end
	return store
end

local function readOnly(): boolean
	return Config.Save.StudioReadOnly and RunService:IsStudio()
end

local function lockWait(): number
	-- Studio'da beklenmez: Stop ile kapatılan test oturumları kilidi bırakamayabilir
	return if RunService:IsStudio() then 0 else Config.Save.LockWaitSeconds
end

local function lockedByOther(record): boolean
	local lock = type(record) == "table" and record.Lock
	return type(lock) == "table" and lock.id ~= SERVER_ID and os.time() - (tonumber(lock.t) or 0) < Config.Save.LockStaleSeconds
end

-- Varsayılan kayıt
function PlayerData.defaultData()
	local season = Progression.seasonIndex(os.time())
	return {
		Version = DATA_VERSION,
		Rating = Config.Rating.Start,
		Season = season,
		SeasonPeak = Config.Rating.Start,
		SeasonRewards = {}, -- [sezon no (dizgi)] = ulaşılan en yüksek rütbe adı (skin adım 6'da verilir)
		Level = 1,
		Xp = 0, -- seviye içindeki XP
		Coins = Config.Progression.StartCoins,
		Stats = { Matches = 0, Wins = 0, Hits = 0 },
		Bot = { level = Config.Bots.StartLevel, history = {} }, -- bot zorluğu (BotDifficulty)
		PendingSkinLevels = {}, -- eski kayıtlardan kalan seviye ödülü hakları (Inventory.ensure verir ve boşaltır)
		Skins = {}, -- [skinId] = true
		Equipped = {}, -- { Paint, Trail, Explosion }
		Receipts = {}, -- işlenmiş Robux makbuzları (aynı makbuz ikinci kez ödül vermesin), en çok 50
		Settings = { Music = 0.5, Sfx = 0.8, CameraSensitivity = 1, ButtonSize = 1 },
		Funnel = {}, -- ilk maç hunisi adımları (Analytics)
	}
end

-- Eksik alanları varsayılanla doldurur (eski kayıtlar yeni sürümde bozulmasın)
local function migrate(record)
	local data = PlayerData.defaultData()
	if type(record) ~= "table" then
		return data
	end
	for key, value in record do
		if key ~= "Lock" and data[key] ~= nil and type(value) == type(data[key]) then
			if type(value) == "table" and (key == "Stats" or key == "Settings" or key == "Bot" or key == "Equipped") then
				for subKey, subValue in value do
					data[key][subKey] = subValue
				end
			else
				data[key] = value
			end
		end
	end
	data.Version = DATA_VERSION
	return data
end

-- Sezon değiştiyse: biten sezonun en yüksek rütbesi ödül olarak kaydedilir, puan Start'a doğru yarı yarıya çekilir
function PlayerData.rollSeason(data, nowTime: number): boolean
	local season = Progression.seasonIndex(nowTime)
	if data.Season >= season then
		return false
	end
	data.SeasonRewards[tostring(data.Season)] = Progression.rankOf(data.SeasonPeak).base
	data.Rating = Progression.softReset(data.Rating)
	data.Season = season
	data.SeasonPeak = data.Rating
	return true
end

-- İstemcinin gösterdiği özet (menü kartı, profil, rütbe paneli)
function PlayerData.publish(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	local data = profile.data
	local rank = Progression.rankOf(data.Rating)
	player:SetAttribute("Rating", data.Rating)
	player:SetAttribute("RankName", rank.name)
	player:SetAttribute("SeasonPeak", data.SeasonPeak)
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("Xp", data.Xp)
	player:SetAttribute("XpToNext", Progression.xpToNext(data.Level))
	player:SetAttribute("Coins", data.Coins)
	player:SetAttribute("Matches", data.Stats.Matches)
	player:SetAttribute("Wins", data.Stats.Wins)
	player:SetAttribute("Hits", data.Stats.Hits)
	player:SetAttribute("Season", data.Season)
	player:SetAttribute("SeasonEndsAt", Progression.seasonEndsAt(data.Season))
	player:SetAttribute("BotLevel", data.Bot.level)
	player:SetAttribute("SaveEnabled", profile.canSave)
	-- Envanter (Shop ve garaj için): JSON dizgileri
	local owned = {}
	for id in data.Skins do
		table.insert(owned, id)
	end
	table.sort(owned)
	player:SetAttribute("Skins", HttpService:JSONEncode(owned))
	player:SetAttribute("Equipped", HttpService:JSONEncode(data.Equipped))
	player:SetAttribute("Settings", HttpService:JSONEncode(data.Settings))
	player:SetAttribute("PaidRandomRestricted", profile.paidRandomRestricted == true)
	player:SetAttribute("DataLoaded", true)
end

local function load(player: Player)
	local key = `Player_{player.UserId}`
	local failures, waited = 0, 0
	while true do
		-- Okuma ve KİLİT ALMA tek atomik işlemdir (UpdateAsync)
		local blocked = false
		local ok, result = pcall(function()
			return getStore():UpdateAsync(key, function(old)
				blocked = false -- (işlev yeniden denenebilir)
				if lockedByOther(old) and waited < lockWait() then
					blocked = true
					return nil -- iptal: başka sunucu hâlâ kullanıyor
				end
				if readOnly() then
					return nil -- çekim modu: kilit de yazılmaz
				end
				local record = if type(old) == "table" then old else {}
				record.Lock = { id = SERVER_ID, t = os.time() }
				return record
			end)
		end)
		if ok and not blocked then
			return true, result
		end
		if blocked then
			if not player.Parent then
				return false, nil
			end
			warn(`[Save] {player.Name}'s data is still locked by another server, waiting...`)
			task.wait(3)
			waited += 3
		else
			failures += 1
			warn(`[Save] Load failed (attempt {failures}): {result}`)
			-- Studio'da API erişimi kapalıysa / yer yayınlanmamışsa tekrar denemek boşuna
			local message = string.lower(tostring(result))
			if failures >= 3 or string.find(message, "studio", 1, true) or string.find(message, "publish", 1, true) then
				return false, nil
			end
			task.wait(2 * failures)
		end
	end
end

-- mode: "auto" (1 deneme), "now" (3 deneme), "final" (4 deneme, kilidi bırakır)
local function save(player: Player, mode: string): boolean
	local profile = profiles[player]
	if not profile or not profile.canSave then
		return false
	end
	if readOnly() then
		return true
	end
	local data = table.clone(profile.data)
	profile.lastSave = os.clock()
	profile.dirty = false
	local attempts = if mode == "final" then 4 elseif mode == "now" then 3 else 1
	for attempt = 1, attempts do
		local lost = false
		local ok, err = pcall(function()
			return getStore():UpdateAsync(`Player_{player.UserId}`, function(old)
				lost = false
				if lockedByOther(old) then
					lost = true
					return nil -- kilit başka sunucuya geçti: onun verisinin üstüne yazma
				end
				data.Lock = if mode == "final" then nil else { id = SERVER_ID, t = os.time() }
				return data
			end)
		end)
		if ok and not lost then
			return true
		end
		if lost then
			profile.canSave = false
			player:SetAttribute("SaveEnabled", false)
			warn(`[Save] {player.Name}'s data was taken over by another server: this server will not save it anymore.`)
			return false
		end
		warn(`[Save] Could not save ({player.Name}, attempt {attempt}/{attempts}): {err}`)
		if attempt < attempts then
			task.wait(attempt * 1.5)
		end
	end
	profile.dirty = true
	return false
end

-- Önemli olaydan sonra: en az MinSaveInterval aralıkla kaydeder
function PlayerData.saveSoon(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.dirty = true
	local waitFor = Config.Save.MinSaveInterval - (os.clock() - profile.lastSave)
	if waitFor <= 0 then
		task.spawn(save, player, "now")
	elseif not profile.saveQueued then
		profile.saveQueued = true
		task.delay(waitFor, function()
			profile.saveQueued = false
			if profiles[player] == profile and profile.dirty then
				save(player, "now")
			end
		end)
	end
end

function PlayerData.saveNow(player: Player): boolean
	return save(player, "now")
end

-- Oyuncunun profili (yüklenmediyse nil)
function PlayerData.get(player: Player)
	return profiles[player]
end

-- Yükleme bitene kadar bekler (en çok timeout sn)
function PlayerData.waitFor(player: Player, timeout: number?)
	local deadline = os.clock() + (timeout or 30)
	while not profiles[player] and player.Parent and os.clock() < deadline do
		task.wait(0.2)
	end
	return profiles[player]
end

function PlayerData.onPlayerAdded(player: Player)
	local ok, record = load(player)
	if not player.Parent then
		return
	end
	local data = migrate(if ok then record else nil)
	local profile = { data = data, loaded = ok, canSave = ok and not readOnly(), lastSave = os.clock(), dirty = false }
	if not ok then
		warn(`[Save] {player.Name}: data could not be loaded, playing with defaults and NOT saving this session.`)
	end
	profiles[player] = profile
	if PlayerData.rollSeason(data, os.time()) then
		profile.dirty = true
	end
	Inventory.ensure(data) -- varsayılan skin'ler, bekleyen seviye/sezon ödülleri
	PlayerData.publish(player)
end

-- Çıkış: son kayıt (kilidi bırakır), sonra profil silinir
function PlayerData.release(player: Player)
	if profiles[player] then
		save(player, "final")
		profiles[player] = nil
	end
end

function PlayerData.start()
	for _, player in Players:GetPlayers() do
		task.spawn(PlayerData.onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(PlayerData.onPlayerAdded)
	-- Otomatik kayıt (kilidi de tazeler)
	task.spawn(function()
		while true do
			task.wait(Config.Save.AutoSaveSeconds)
			for player in profiles do
				task.spawn(save, player, "auto")
			end
		end
	end)
	-- Sunucu kapanırken herkes paralel kaydedilir
	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				save(player, "final")
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

PlayerData._profiles = profiles -- test erişimi
PlayerData._serverId = SERVER_ID

return PlayerData
