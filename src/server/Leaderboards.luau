-- Sıralama panoları (OrderedDataStore): sezon puanı ve tüm zamanların galibiyetleri. Botlar HİÇ yazılmaz.
-- Okuma önbelleklidir (RefreshSeconds); hata verirse (ör. Studio'da API kapalı) boş liste ve "unavailable" döner.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Leaderboards = {}

local cache = {} -- [anahtar] = { at, entries, ok }
local names = {} -- [UserId] = görünen ad

local function boardName(kind: string, season: number): string
	return if kind == "season" then `Season_{season}` else "AllTime_Wins"
end

local function readOnly(): boolean
	return Config.Save.StudioReadOnly and RunService:IsStudio()
end

-- Maç sonunda gerçek oyuncu için yazılır (kayıt verisinden)
function Leaderboards.submit(userId: number, data)
	if readOnly() then
		return
	end
	task.spawn(function()
		pcall(function()
			DataStoreService:GetOrderedDataStore(boardName("season", data.Season)):SetAsync(tostring(userId), math.max(0, math.floor(data.Rating)))
		end)
		pcall(function()
			DataStoreService:GetOrderedDataStore(boardName("alltime", 0)):SetAsync(tostring(userId), data.Stats.Wins)
		end)
	end)
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		names[userId] = online.DisplayName
		return names[userId]
	end
	local ok, result = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	names[userId] = if ok and result then result else "Player"
	return names[userId]
end

-- kind: "season" | "alltime". Döner: { ok, entries = { {rank, name, value, userId} } }
function Leaderboards.top(kind: string, season: number)
	local key = boardName(kind, season)
	local cached = cache[key]
	if cached and os.clock() - cached.at < Config.Leaderboards.RefreshSeconds then
		return cached
	end
	local entries = {}
	local ok = pcall(function()
		local pages = DataStoreService:GetOrderedDataStore(key):GetSortedAsync(false, Config.Leaderboards.Size)
		for index, item in pages:GetCurrentPage() do
			local userId = tonumber(item.key) or 0
			table.insert(entries, { rank = index, userId = userId, name = nameOf(userId), value = item.value })
		end
	end)
	cached = { at = os.clock(), ok = ok, entries = entries }
	cache[key] = cached
	return cached
end

return Leaderboards
