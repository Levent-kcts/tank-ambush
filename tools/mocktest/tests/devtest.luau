-- DEV komutları: canlıda kapalı (Studio dışı), kayıt komutları doğru değiştirir, maç komutları (faz atla, kazan, kaybet) kuralları bozmaz.
local S = require("./stubs")
local Config = require("./Config")
local Maps = require("./Maps")
local MazeGrid = require("./MazeGrid")
local Match = require("./Match")
local Catalog = require("./Catalog")
local PlayerData = require("./PlayerData")
local Inventory = require("./Inventory")
local DevTools = require("./DevTools")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

-- Studio dışında (taklitte IsStudio false) kapalı: remote kurulmaz
check(not DevTools.enabled(), "DEV must be off outside Studio")
DevTools.start()

-- ===== Kayıt komutları
local commands = DevTools.ProfileCommands
local data = PlayerData.defaultData()
Inventory.ensure(data)
local coins = data.Coins
commands.AddCoins(data)
check(data.Coins == coins + 1000, "AddCoins")
commands.AddXp(data)
check(data.Level > 1, "AddXp levels up")
commands.RatingUp(data)
check(data.Rating == Config.Rating.Start + 150 and data.SeasonPeak == data.Rating, "RatingUp")
commands.RatingDown(data)
commands.RatingDown(data)
check(data.Rating == Config.Rating.Start - 150, "RatingDown")
for _ = 1, Config.Bots.MaxLevel do
	commands.BotLevel(data)
end
check(data.Bot.level == Config.Bots.StartLevel, "BotLevel cycles 1..Max")
commands.UnlockAll(data)
for _, item in Catalog.Items do
	check(data.Skins[item.id], `UnlockAll misses {item.id}`)
end
commands.ResetSkins(data)
Inventory.ensure(data)
check(not data.Skins.paint_golden and data.Skins.paint_factory, "ResetSkins keeps only defaults")
data.Season, data.SeasonPeak = 1, 1400
commands.EndSeason(data)
Inventory.ensure(data)
check(data.Season == 2 and data.Skins[Catalog.seasonSkinId(1, "Gold")], "EndSeason grants season skin")
data.Lock = { id = "x", t = 1 }
commands.ResetProfile(data)
check(data.Coins == Config.Progression.StartCoins and data.Level == 1 and data.Season ~= nil and data.Lock and data.Lock.id == "x", "ResetProfile keeps the lock")

-- ===== Maç komutları
local grid = MazeGrid.new(Maps.ConcreteMaze, Config.Maze.CellSize)
local function newMatch()
	local match = Match.new({
		grid = grid,
		config = Config,
		mapId = "ConcreteMaze",
		participants = {
			{ id = "t1", name = "Me" },
			{ id = "t2", name = "B", isBot = true },
			{ id = "t3", name = "C", isBot = true },
			{ id = "t4", name = "D", isBot = true },
		},
		now = 0,
		emit = function() end,
	})
	return match
end

local match = newMatch()
match:devSkipPhase()
match:update(0.1)
check(match.phase == "Battle", "SkipPhase advances Intro -> Battle")
check(match:devWin("t1"), "WinMatch works mid-match")
match:update(0.2)
check(match.phase == "Ended" and match.tanks.t1.place == 1 and match.tanks.t2.place == 2, "WinMatch ends the match with you 1st")

match = newMatch()
match:update(Config.Match.IntroSeconds)
check(match:devLose("t1") and not match.tanks.t1.alive and match.tanks.t1.place == 4, "LoseMatch eliminates you last")
local spectators = match:spectatorIds()
check(#spectators == 1 and spectators[1] == "t1", "LoseMatch makes you a spectator")
check(not match:devLose("t1"), "cannot lose twice")

print("DONE")
