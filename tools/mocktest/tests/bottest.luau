-- Botlar: ad üretimi (kullanıcı adı kurallarına uygun, tekrar yok), zorluk seviyesi kuralı, bot beyni (duvara girmez, hız sınırını aşmaz,
-- yüksek seviye duran hedefi 30 sn içinde çoğunlukla vurur ve düşük seviyeden daha isabetlidir), 4 botlu maçlar hatasız biter.
local Config = require("./Config")
local Maps = require("./Maps")
local MazeGrid = require("./MazeGrid")
local Match = require("./Match")
local BotBrain = require("./BotBrain")
local BotNames = require("./BotNames")
local BotDifficulty = require("./BotDifficulty")
local S = require("./stubs")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

-- ===== Adlar
local used = {}
local rng = S.Random.new(7)
for _ = 1, 200 do
	local name = BotNames.generate(rng, used)
	check(#name >= 3 and #name <= 20, `bad name length: {name}`)
	check(string.match(name, "^[%w_]+$") ~= nil, `bad characters: {name}`)
	local _, underscores = string.gsub(name, "_", "")
	check(underscores <= 1, `too many underscores: {name}`)
	check(string.sub(name, 1, 1) ~= "_" and string.sub(name, -1) ~= "_", `underscore at edge: {name}`)
end
local count = 0
for _ in used do
	count += 1
end
check(count == 200, `names must be unique in a match ({count}/200)`)

-- ===== Zorluk
local profile = BotDifficulty.newProfile()
check(profile.level == 1, "new player starts at easiest level")
check(BotDifficulty.record(profile, true) == 2, "100% wins -> level up")
check(BotDifficulty.record(profile, false) == 2, "exactly 50% -> stays")
check(BotDifficulty.record(profile, false) == 1, "below 50% -> level down")
check(BotDifficulty.record(profile, false) == 1, "level never below 1")
for _ = 1, 20 do
	BotDifficulty.record(profile, true)
end
check(profile.level == Config.Bots.MaxLevel, "level capped at MaxLevel")
check(#profile.history == Config.Bots.HistorySize, "history keeps only the last matches")
for _ = 1, 6 do
	BotDifficulty.record(profile, false) -- son 10: 4 galibiyet 6 yenilgi -> her maçta iner
end
check(profile.level < Config.Bots.MaxLevel, "losing streak lowers the level")
check(BotDifficulty.matchLevel({}) == 1 and BotDifficulty.matchLevel({ 2, 5 }) == 4 and BotDifficulty.matchLevel({ 1, 2 }) == 2, "matchLevel = rounded average")

-- ===== Bot beyni (gerçek zamanlı): duran hedefe karşı düello. Bot hedefin doğma noktasını bilir (ilk tur, herkese açık).
local grid = MazeGrid.new(Maps.ConcreteMaze, Config.Maze.CellSize)
local DUEL_SECONDS = 30
local function duel(level, seed)
	local match = Match.new({
		grid = grid,
		config = Config,
		mapId = "ConcreteMaze",
		participants = { { id = "t1", name = "Target" }, { id = "t2", name = "Bot", isBot = true } },
		now = 0,
		lives = 1,
		emit = function() end,
	})
	local brain = BotBrain.new(match, "t2", level, S.Random.new(seed))
	local t = Config.Match.IntroSeconds
	match:update(t)
	local bot = match.tanks.t2
	local px, pz = bot.x, bot.z
	local maxStep = Config.Tank.Speed * Config.PowerUps.SpeedMultiplier * 0.1 + 0.01
	while match.phase == "Battle" and t < Config.Match.IntroSeconds + DUEL_SECONDS do
		t += 0.1
		local rings = match.ringsClosed
		brain:update(t, 0.1)
		local moved = math.sqrt((bot.x - px) ^ 2 + (bot.z - pz) ^ 2)
		check(moved <= maxStep, `bot moved too fast ({moved})`)
		check(not grid:pointInWall(bot.x, bot.z, match.ringsClosed), "bot drove into a wall")
		match:update(t)
		px, pz = bot.x, bot.z
		if match.ringsClosed ~= rings then
			px, pz = bot.x, bot.z -- halka kapanınca itilmiş olabilir
		end
	end
	return not match.tanks.t1.alive
end

local function hitRate(level)
	local hits = 0
	for seed = 1, 30 do
		if duel(level, seed * 13) then
			hits += 1
		end
	end
	return hits / 30
end
local easy, hard = hitRate(1), hitRate(5)
print(`hit rate vs stationary target in {DUEL_SECONDS} s: level 1 = {easy}, level 5 = {hard}`)
check(hard >= 0.7, `level 5 should usually hit a stationary target ({hard})`)
check(easy < hard, `level 1 must be weaker than level 5 ({easy} vs {hard})`)

-- ===== 4 botlu maçlar baştan sona
local decided = 0
for seed = 1, 8 do
	local match = Match.new({
		grid = grid,
		config = Config,
		mapId = "ConcreteMaze",
		participants = {
			{ id = "t1", name = "A", isBot = true },
			{ id = "t2", name = "B", isBot = true },
			{ id = "t3", name = "C", isBot = true },
			{ id = "t4", name = "D", isBot = true },
		},
		now = 0,
		lives = 1,
		emit = function() end,
	})
	local brains = {}
	for index = 1, 4 do
		table.insert(brains, BotBrain.new(match, "t" .. index, 3, S.Random.new(seed * 100 + index)))
	end
	local t, guard = 0, 0
	while match.phase ~= "Done" and guard < 10000 do
		guard += 1
		t += 0.1
		match:update(t)
		for _, brain in brains do
			brain:update(t, 0.1)
		end
	end
	check(match.phase == "Done", `bot match {seed} did not finish`)
	local winners = 0
	for _, entry in match.placements do
		if entry.place == 1 then
			winners += 1
		end
	end
	if winners == 1 then
		decided += 1
	end
end
print(`4-bot matches with a single winner: {decided}/8`)
check(decided >= 6, "most bot matches should have a single winner")

print("DONE")
