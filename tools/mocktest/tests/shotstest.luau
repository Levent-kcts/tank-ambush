-- Atış isabeti (Shots.fire, tek atan): düz mermi, ilk duvarda biter, ilk tankta durur, arkadakini vurmaz, kalkan, üçlü.
local MazeGrid = require("./MazeGrid")
local Shots = require("./Shots")

local function check(condition, message)
	if not condition then
		print("ERROR " .. message)
	end
end

-- Küçük deneme haritası (sütun 3, satır 4 duvar)
local grid = MazeGrid.new({ Rows = {
	"#########",
	"#.......#",
	"#.......#",
	"#.#.....#",
	"#########",
} }, 10)
local EAST = -math.pi / 2

local function tank(id, cx, cz, h)
	local x, z = grid:cellCenter(cx, cz)
	return { id = id, x = x, z = z, h = h or 0 }
end

-- 1) A doğuya bakıyor, B önünde: B vurulur, mermi B'nin kenarında biter
local shots, hits = Shots.fire(grid, 0, tank("A", 2, 2, EAST), { tank("B", 6, 2) }, 2.6, 250)
check(hits.B, "A should hit B")
check(#shots == 1 and shots[1].hitId == "B" and math.abs(shots[1].toX - (grid:cellCenter(6, 2) - 2.6)) < 0.01, "shot should end at B's edge")

-- 2) Arada başka tank: yalnız ilk tank vurulur, mermi orada durur
_, hits = Shots.fire(grid, 0, tank("A", 2, 2, EAST), { tank("C", 4, 2), tank("B", 7, 2) }, 2.6, 250)
check(hits.C and not hits.B, "bullet must stop at the first tank")

-- 3) Arada duvar: kimse vurulmaz, mermi duvarda biter
shots, hits = Shots.fire(grid, 0, tank("A", 2, 4, EAST), { tank("B", 5, 4) }, 2.6, 250)
check(next(hits) == nil, "wall must block the bullet")
local wallEdge = grid:cellCenter(3, 4) - 5
check(math.abs(shots[1].toX - wallEdge) <= 0.25, `shot should end at the wall ({shots[1].toX} vs {wallEdge})`)

-- 4) Arkadaki tank vurulmaz; iç içe tank (aynı yerde) vurulur
_, hits = Shots.fire(grid, 0, tank("A", 5, 2, EAST), { tank("B", 3, 2) }, 2.6, 250)
check(not hits.B, "tank behind the shooter must not be hit")
_, hits = Shots.fire(grid, 0, tank("A", 5, 3, EAST), { tank("B", 5, 3) }, 2.6, 250)
check(hits.B, "overlapping tank is hit point blank")

-- 5) Kapanan halka duvar sayılır
_, hits = Shots.fire(grid, 1, tank("A", 3, 3, EAST), { tank("B", 8, 3) }, 2.6, 250)
check(not hits.B, "closed ring must block the bullet")

-- 6) Kalkan: ilk mermi kalkanda durur, kalkan kırılır
do
	local target = tank("B", 6, 2)
	target.powers = { Barrier = 99 }
	shots, hits = Shots.fire(grid, 0, tank("A", 2, 2, EAST), { target }, 2.6, 250)
	local blocked
	shots, hits, blocked = Shots.fire(grid, 0, tank("A", 2, 2, EAST), { target }, 2.6, 250)
	check(not hits.B and blocked.B and shots[1].blockedId == "B", "barrier must stop the bullet")
end

-- 7) Üçlü atış 3 mermi; aynı hedefe birden çok mermi isabeti tek isabet sayılır
do
	local shooter = tank("A", 2, 2, EAST)
	shooter.powers = { Triple = true }
	shots, hits = Shots.fire(grid, 0, shooter, { tank("B", 3, 2) }, 2.6, 250, { tripleSpread = math.rad(12) })
	check(#shots == 3, "triple shot fires 3 bullets")
	check(hits.B, "close target is hit by the triple shot")
end

print("DONE")
