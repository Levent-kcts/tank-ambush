-- Haritalar ve MazeGrid: her harita kurallara uyuyor mu (kenar duvar, yeterli ve uzak doğma noktası, bağlantılı yollar,
-- küçülmeden sonra yer kalıyor mu), çarpışma, halka ve itme hesapları doğru mu.
local Config = require("./Config")
local Maps = require("./Maps")
local MazeGrid = require("./MazeGrid")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

-- Açık hücrelerin hepsi birbirine bağlı mı (BFS)
local function connected(grid, ringsClosed)
	local open = grid:openCells(ringsClosed)
	if #open == 0 then
		return false
	end
	local seen = { [open[1].cz * 1000 + open[1].cx] = true }
	local queue = { open[1] }
	local count = 0
	while #queue > 0 do
		local cell = table.remove(queue, 1)
		count += 1
		for _, dir in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local nx, nz = cell.cx + dir[1], cell.cz + dir[2]
			local key = nz * 1000 + nx
			if not seen[key] and not grid:isWall(nx, nz, ringsClosed) then
				seen[key] = true
				table.insert(queue, { cx = nx, cz = nz })
			end
		end
	end
	return count == #open
end

for _, id in Maps.Order do
	local map = Maps[id]
	local grid = MazeGrid.new(map, Config.Maze.CellSize)
	for cx = 1, grid.W do
		check(grid.walls[1][cx] and grid.walls[grid.H][cx], `{id}: top/bottom edge must be wall (col {cx})`)
	end
	for cz = 1, grid.H do
		check(grid.walls[cz][1] and grid.walls[cz][grid.W], `{id}: left/right edge must be wall (row {cz})`)
	end
	check(#grid.spawns >= Config.Match.PlayersPerMatch, `{id}: needs {Config.Match.PlayersPerMatch} spawns, has {#grid.spawns}`)
	for i = 1, #grid.spawns do
		for j = i + 1, #grid.spawns do
			local a, b = grid.spawns[i], grid.spawns[j]
			check(math.abs(a.cx - b.cx) + math.abs(a.cz - b.cz) >= 8, `{id}: spawns {i} and {j} are too close`)
		end
		-- doğma yönü açık bir hücreye bakmalı
		local spawn = grid.spawns[i]
		local h = grid:spawnHeading(spawn)
		local x, z = grid:cellCenter(spawn.cx, spawn.cz)
		check(not grid:pointInWall(x - math.sin(h) * Config.Maze.CellSize, z - math.cos(h) * Config.Maze.CellSize, 0), `{id}: spawn {i} faces a wall`)
	end
	check(connected(grid, 0), `{id}: maze is not fully connected`)
	local maxClosed = grid.maxRings
	check(connected(grid, maxClosed), `{id}: inner area is not connected after shrinking`)
	check(#grid:openCells(maxClosed) >= Config.Match.PlayersPerMatch, `{id}: too little room after shrinking`)
	for ring = 1, maxClosed do
		check(#grid:openCells(ring) < #grid:openCells(ring - 1), `{id}: closing ring {ring} removes no cells`)
		-- her küçülmeden sonra içine girilemeyen cep kalmamalı (cepler halkayla birlikte kapanır)
		check(connected(grid, ring), `{id}: unreachable pocket left after closing ring {ring}`)
	end
end

-- Hücre <-> dünya dönüşümü
local grid = MazeGrid.new(Maps.ConcreteMaze, 10)
for _, cell in { { 1, 1 }, { 7, 7 }, { 13, 2 } } do
	local x, z = grid:cellCenter(cell[1], cell[2])
	local cx, cz = grid:worldToCell(x + 4.9, z - 4.9)
	check(cx == cell[1] and cz == cell[2], `worldToCell roundtrip failed for {cell[1]},{cell[2]}`)
end
check(grid:cellCenter(7, 7) == 0, "maze center must be at 0")

-- Halka: dış duvar 0, merkez en büyük; kapanan halka duvar sayılır
check(grid:ring(1, 5) == 0 and grid:ring(2, 2) == 1 and grid:ring(7, 7) == 6, "ring numbers wrong")
check(not grid:isWall(2, 2, 0) and grid:isWall(2, 2, 1), "closed ring must count as wall")
-- 2. halka kapanınca köşelerdeki L biçimli cep (4,4)-(5,4)-(4,5) ana alandan kopar ve aynı adımda kapanır
check(grid:closeStepOf(4, 4) == 2 and grid:closeStepOf(5, 4) == 2 and grid:closeStepOf(4, 5) == 2, "cut-off corner pocket must close with ring 2")
check(grid:closeStepOf(7, 4) == 3, "cell still connected to the center closes with its own ring")
check(grid:closeStepOf(1, 1) == nil, "border wall has no close step")
-- Son alan: 4 adım sonra ortadaki kutu iner, tam 3x3 = 9 açık kare kalır (sahibin isteği)
local final = grid.maxRings
check(grid:isWall(7, 7, final - 1) and not grid:isWall(7, 7, final), "center box drops at the last step")
check(#grid:openCells(final) == 9, `final arena must be 9 cells ({#grid:openCells(final)})`)
for _, cell in grid:openCells(final) do
	check(math.abs(cell.cx - 7) <= 1 and math.abs(cell.cz - 7) <= 1, "final arena is the 3x3 center")
end

-- Çarpışma: duvara gömülen tank dışarı itilir
local x, z = grid:cellCenter(2, 2)
local wallX = grid:cellCenter(1, 2)
local px, pz = grid:collideCircle(wallX + 6, z, 2.7, 0) -- duvar kenarına 1 stud yakın
check(px - (wallX + 5) >= 2.69, `collideCircle did not push out of wall ({px})`)
local inside = grid:collideCircle(wallX + 4, z, 2.7, 0) -- merkez duvarın içinde
check(not grid:pointInWall(inside, z, 0), "collideCircle left center inside wall")

-- Duvardan geçen doğru reddedilir
local x2 = grid:cellCenter(8, 2) -- (7,2) duvar
local x1 = grid:cellCenter(6, 2)
check(not grid:segmentClear(x1, z, x2, z, 0), "segment through wall must not be clear")
check(grid:segmentClear(x, z, x1, z, 0), "open corridor segment must be clear")

-- Kapanan halkadaki nokta en yakın açık hücreye itilir
local nx, nz = grid:nearestOpenCell(x, z, 1)
check(not grid:pointInWall(nx, nz, 1), "nearestOpenCell returned a wall")
check(math.sqrt((nx - x) ^ 2 + (nz - z) ^ 2) <= 3 * 10, "nearestOpenCell is too far")

print("DONE")
