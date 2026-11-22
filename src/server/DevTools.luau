-- Test komutları (DEV paneli): SADECE Studio'da ve Config.DevTools.Enabled açıkken çalışır; canlı oyunda remote bile kurulmaz.
-- İstemci paneli (client/DevPanel) ya da komut çubuğu: ReplicatedStorage.Remotes.DevCommand:FireServer("AddCoins").
-- Studio'da API erişimi AÇIKSA bu değişiklikler gerçek kayda yazılır (önlemek için Config.Save.StudioReadOnly = true).
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Progression = require(Shared:WaitForChild("Progression"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerData = require(script.Parent.PlayerData)
local Inventory = require(script.Parent.Inventory)

local DevTools = {}

-- Kayıt komutları: (data) -> istemciye gösterilecek kısa sonuç
local PROFILE_COMMANDS = {
	AddCoins = function(data)
		data.Coins += 1000
		return "+1000 Coins"
	end,
	AddXp = function(data)
		local progress = { level = data.Level, xp = data.Xp }
		local result = Progression.addXp(progress, 500)
		data.Level, data.Xp = progress.level, progress.xp
		data.Coins += result.coins
		Inventory.grantLevelRewards(data, result.levels)
		return `+500 XP (Level {data.Level})`
	end,
	RatingUp = function(data)
		data.Rating += 150
		data.SeasonPeak = math.max(data.SeasonPeak, data.Rating)
		return `Rating {data.Rating} ({Progression.rankOf(data.Rating).name})`
	end,
	RatingDown = function(data)
		data.Rating = math.max(Config.Rating.Min, data.Rating - 150)
		return `Rating {data.Rating} ({Progression.rankOf(data.Rating).name})`
	end,
	BotLevel = function(data)
		data.Bot.level = data.Bot.level % Config.Bots.MaxLevel + 1
		return `Bot level {data.Bot.level}`
	end,
	UnlockAll = function(data)
		for _, item in Catalog.Items do
			data.Skins[item.id] = true
		end
		return "All skins unlocked"
	end,
	ResetSkins = function(data)
		table.clear(data.Skins)
		table.clear(data.Equipped)
		return "Skins reset"
	end,
	-- Sezon sonunu dener: en yüksek rütbe ödülü + puan yarı yarıya 1000'e (gerçek tarih değişmez, sadece sezon numarası ilerler)
	EndSeason = function(data)
		local finished = data.Season
		data.SeasonRewards[tostring(finished)] = Progression.rankOf(data.SeasonPeak).base
		data.Rating = Progression.softReset(data.Rating)
		data.Season += 1
		data.SeasonPeak = data.Rating
		return `Season {finished} ended: {data.SeasonRewards[tostring(finished)]} skin`
	end,
	ResetProfile = function(data)
		local fresh = PlayerData.defaultData()
		for key in data do
			if key ~= "Lock" then
				data[key] = nil
			end
		end
		for key, value in fresh do
			data[key] = value
		end
		return "Profile reset"
	end,
}

-- Maç komutları MatchServer'a gider: SkipPhase, WinMatch, LoseMatch, CrateNearMe, HitMe/HitBot (isabet denemesi), Power*, FilmMatch (video için bot maçı)
local MATCH_COMMANDS = { SkipPhase = true, WinMatch = true, LoseMatch = true, CrateNearMe = true, HitMe = true, HitBot = true, PowerSpeed = true, PowerBarrier = true, PowerTriple = true, PowerRicochet = true, FilmMatch = true }

DevTools.ProfileCommands = PROFILE_COMMANDS -- test erişimi

function DevTools.enabled(): boolean
	return Config.DevTools.Enabled and RunService:IsStudio()
end

-- Komutu çalıştırır, sonuç metnini döner (istemciye bildirim için)
function DevTools.run(player: Player, command: string): string
	if MATCH_COMMANDS[command] then
		return require(script.Parent.MatchServer).devAction(player, command)
	end
	local run = PROFILE_COMMANDS[command]
	local profile = PlayerData.get(player)
	if not run or not profile then
		return "Unknown command"
	end
	local message = run(profile.data)
	Inventory.ensure(profile.data)
	PlayerData.publish(player)
	return message
end

function DevTools.start()
	if not DevTools.enabled() then
		return -- canlı oyunda remote bile kurulmaz
	end
	local folder = ReplicatedStorage:WaitForChild(Net.FolderName)
	local remote = Instance.new("RemoteEvent")
	remote.Name = Net.DevCommand
	remote.Parent = folder
	remote.OnServerEvent:Connect(function(player, command)
		if type(command) ~= "string" or not DevTools.enabled() then
			return
		end
		local message = DevTools.run(player, command)
		print(`[Dev] {player.Name}: {command} -> {message}`)
		remote:FireClient(player, message)
	end)
end

return DevTools
