-- Harita ve güç dengesi: her haritada 4 botlu (seviye 3) maçlar baştan sona oynatılır.
-- Ölçer: ortalama tur, berabere oranı, doğma noktasına göre kazanma oranı (adalet: her biri ~%25 olmalı),
-- maç başına alınan kutu, güç alan tankların ortalama sırası (güçler fazla güçlü mü?).
local S = require("./stubs")
local Config = require("./Config")
local Maps = require("./Maps")
local MazeGrid = require("./MazeGrid")
local Match = require("./Match")
local BotBrain = require("./BotBrain")

local MATCHES = 600
local LEVEL = 3

-- Testteki basit Random taklidi (LCG) ardışık çağrılarda kalıplı sayı verir; kutu yerleri için Luau'nun math.random'ı (PCG) kullanılır
local function goodRandom(seed: number)
	math.randomseed(seed)
	local r = {}
	function r:NextInteger(a: number, b: number): number
		return math.random(a, b)
	end
	function r:NextNumber(): number
		return math.random()
	end
	return r
end

local function pct(value: number): string
	return string.format("%5.1f%%", value * 100)
end

for _, mapId in Maps.Order do
	local grid = MazeGrid.new(Maps[mapId], Config.Maze.CellSize)
	local draws, unfinished, seconds = 0, 0, 0
	local winsBySpawn = { 0, 0, 0, 0 }
	local pickups = 0
	local pickedPlace, pickedCount, plainPlace, plainCount = 0, 0, 0, 0
	local winsByKind, kindCount = {}, {}
	for seed = 1, MATCHES do
		local picked = {} -- [id] = { kind = true }
		local match = Match.new({
			grid = grid,
			config = Config,
			mapId = mapId,
			participants = {
				{ id = "t1", name = "A", isBot = true },
				{ id = "t2", name = "B", isBot = true },
				{ id = "t3", name = "C", isBot = true },
				{ id = "t4", name = "D", isBot = true },
			},
			now = 0,
			rng = goodRandom(seed * 7919),
			emit = function(_target, kind, payload)
				if kind == "PowerPickup" then
					pickups += 1
					picked[payload.id] = picked[payload.id] or {}
					picked[payload.id][payload.kind] = true
				end
			end,
		})
		local brains = {}
		for index = 1, 4 do
			table.insert(brains, BotBrain.new(match, "t" .. index, LEVEL, goodRandom(seed * 100 + index)))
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
		if match.phase ~= "Done" then
			unfinished += 1
			continue
		end

		seconds += t
		local winners = {}
		for _, entry in match.placements do
			if entry.place == 1 then
				table.insert(winners, entry)
			end
		end
		if #winners > 1 then
			draws += 1
		else
			winsBySpawn[winners[1].slot] += 1
		end
		for _, entry in match.placements do
			if picked[entry.id] then
				pickedPlace += entry.place
				pickedCount += 1
				for kind in picked[entry.id] do
					kindCount[kind] = (kindCount[kind] or 0) + 1
					if entry.place == 1 then
						winsByKind[kind] = (winsByKind[kind] or 0) + 1
					end
				end
			else
				plainPlace += entry.place
				plainCount += 1
			end
		end
	end
	local played = MATCHES - unfinished
	local decided = played - draws
	print(`== {Maps[mapId].Name} ({played} matches, bot level {LEVEL})`)
	print(`   avg length {string.format("%.0f", seconds / math.max(1, played))} s, draws {pct(draws / math.max(1, played))}, unfinished {unfinished}`)
	local spawnLine = {}
	for slot = 1, 4 do
		table.insert(spawnLine, `S{slot} {pct(winsBySpawn[slot] / math.max(1, decided))}`)
	end
	print(`   wins by spawn: {table.concat(spawnLine, "  ")}`)
	print(`   crates picked per match {string.format("%.2f", pickups / math.max(1, played))}`)
	print(`   avg place: with power {string.format("%.2f", pickedPlace / math.max(1, pickedCount))}, without {string.format("%.2f", plainPlace / math.max(1, plainCount))}`)
	local kindLine = {}
	for _, kind in Config.PowerUps.Kinds do
		local count = kindCount[kind] or 0
		table.insert(kindLine, `{kind} win {pct((winsByKind[kind] or 0) / math.max(1, count))} (n={count})`)
	end
	print(`   {table.concat(kindLine, "  ")}`)
end
print("DONE")
