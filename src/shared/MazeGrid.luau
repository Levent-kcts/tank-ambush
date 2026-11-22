-- Labirent ızgarası: hücre/dünya dönüşümü, duvar sorgusu, halka (küçülme), daire çarpışması, ışın.
-- Sunucu ve istemci AYNI hesapları kullanır. Sadece sayılarla çalışır (Vector3 yok): Roblox'suz test edilebilir.
-- Koordinat: sütun cx -> dünya X, satır cz -> dünya Z; labirentin ortası (0, 0).
local MazeGrid = {}
MazeGrid.__index = MazeGrid

function MazeGrid.new(map, cellSize: number)
	local self = setmetatable({}, MazeGrid)
	self.H = #map.Rows
	self.W = #map.Rows[1]
	self.CellSize = cellSize
	self.walls = {} -- [cz][cx] = true ise duvar
	self.opens = {} -- [cz][cx] = adım: bu küçülme adımında yere inen (açılan) duvar
	self.spawns = {} -- { {cx, cz} }
	for cz, row in map.Rows do
		assert(#row == self.W, `map row {cz} has wrong width`)
		self.walls[cz] = {}
		self.opens[cz] = {}
		for cx = 1, self.W do
			local ch = string.sub(row, cx, cx)
			self.walls[cz][cx] = ch == "#"
			if ch == "S" then
				table.insert(self.spawns, { cx = cx, cz = cz })
			end
		end
	end
	for step, cells in map.OpenAtStep or {} do
		for _, cell in cells do
			local cx, cz = cell[1], cell[2]
			assert(self.walls[cz] and self.walls[cz][cx], `OpenAtStep cell {cx},{cz} is not a wall`)
			self.opens[cz][cx] = step
		end
	end
	-- Kaç halka kapanır (sonra ani ölüm): haritalar kare ve tek boyutlu, ortada 3x3 kalana kadar (13x13 -> 4, 17x17 -> 6)
	self.maxRings = map.MaxRingsClosed or math.floor((math.min(self.W, self.H) - 1) / 2) - 2
	self:_computeCloseSteps()
	return self
end

-- Haritanın kendi duvarı mı (küçülme adımı step'e kadar açılanlar hariç)
function MazeGrid:_baseWall(cx: number, cz: number, step: number): boolean
	if not self.walls[cz][cx] then
		return false
	end
	local opens = self.opens[cz][cx]
	return not (opens and opens <= step)
end

-- Bu adımda açılan (yere inen) duvar hücreleri
function MazeGrid:opensAt(step: number)
	local list = {}
	for cz = 1, self.H do
		for cx = 1, self.W do
			if self.opens[cz][cx] == step then
				table.insert(list, { cx = cx, cz = cz })
			end
		end
	end
	return list
end

local NEIGHBORS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Her açık hücrenin kaçıncı küçülmede kapanacağı (closeStep). k. adımda:
--   1) k. halkadaki hücreler kapanır,
--   2) kalan açık hücrelerden ana alana (ortaya en yakın bağlantılı bölge) bağlı OLMAYAN cepler de aynı anda kapanır
--      (içine girilemeyen çukur kalmasın; içindeki tank zaten ana alana itilir).
function MazeGrid:_computeCloseSteps()
	self.closeStep = {} -- [cz][cx] = adım (yoksa hiç kapanmaz)
	for cz = 1, self.H do
		self.closeStep[cz] = {}
	end
	local centerX, centerZ = (self.W + 1) / 2, (self.H + 1) / 2
	local maxRing = math.floor((math.min(self.W, self.H) - 1) / 2)
	for step = 1, maxRing do
		local open = {}
		for cz = 1, self.H do
			for cx = 1, self.W do
				if not self:_baseWall(cx, cz, step) and not self.closeStep[cz][cx] then
					if self:ring(cx, cz) <= step then
						self.closeStep[cz][cx] = step
					else
						table.insert(open, { cx = cx, cz = cz })
					end
				end
			end
		end
		-- Bağlantılı bölgeler; ortaya en yakın hücreyi içeren bölge ana alandır
		local region = {} -- [cz * 1000 + cx] = bölge no
		local mainRegion, mainDistance = nil, math.huge
		local regionCount = 0
		for _, start in open do
			local startKey = start.cz * 1000 + start.cx
			if not region[startKey] then
				regionCount += 1
				region[startKey] = regionCount
				local queue, head = { start }, 1
				while head <= #queue do
					local cell = queue[head]
					head += 1
					local distance = (cell.cx - centerX) ^ 2 + (cell.cz - centerZ) ^ 2
					if distance < mainDistance then
						mainRegion, mainDistance = regionCount, distance
					end
					for _, dir in NEIGHBORS do
						local nx, nz = cell.cx + dir[1], cell.cz + dir[2]
						local key = nz * 1000 + nx
						if nx >= 1 and nx <= self.W and nz >= 1 and nz <= self.H and not region[key]
							and not self:_baseWall(nx, nz, step) and not self.closeStep[nz][nx] then
							region[key] = regionCount
							table.insert(queue, { cx = nx, cz = nz })
						end
					end
				end
			end
		end
		for _, cell in open do
			if region[cell.cz * 1000 + cell.cx] ~= mainRegion then
				self.closeStep[cell.cz][cell.cx] = step
			end
		end
	end
end

-- Hücrenin kapanacağı küçülme adımı (hiç kapanmıyorsa ya da zaten duvarsa nil)
function MazeGrid:closeStepOf(cx: number, cz: number): number?
	return self.closeStep[cz] and self.closeStep[cz][cx]
end

-- Kenara uzaklık: dış duvar 0, ilk oynanabilir halka 1 ...
function MazeGrid:ring(cx: number, cz: number): number
	return math.min(cx - 1, self.W - cx, cz - 1, self.H - cz)
end

-- ringsClosed adım küçülme olduysa o adımlarda kapanan hücreler (halka + kopan cepler) de duvar sayılır
function MazeGrid:isWall(cx: number, cz: number, ringsClosed: number): boolean
	if cx < 1 or cx > self.W or cz < 1 or cz > self.H then
		return true
	end
	if self:_baseWall(cx, cz, ringsClosed) then
		return true
	end
	local step = self.closeStep[cz][cx]
	return step ~= nil and step <= ringsClosed
end

function MazeGrid:cellCenter(cx: number, cz: number): (number, number)
	local size = self.CellSize
	return (cx - (self.W + 1) / 2) * size, (cz - (self.H + 1) / 2) * size
end

function MazeGrid:worldToCell(x: number, z: number): (number, number)
	local size = self.CellSize
	return math.floor(x / size + (self.W + 1) / 2 + 0.5), math.floor(z / size + (self.H + 1) / 2 + 0.5)
end

function MazeGrid:pointInWall(x: number, z: number, ringsClosed: number): boolean
	local cx, cz = self:worldToCell(x, z)
	return self:isWall(cx, cz, ringsClosed)
end

-- Daireyi (tank) çevresindeki duvar hücrelerinin dışına iter
function MazeGrid:collideCircle(x: number, z: number, radius: number, ringsClosed: number): (number, number)
	local half = self.CellSize / 2
	for _ = 1, 3 do
		local moved = false
		local cx, cz = self:worldToCell(x, z)
		for dz = -1, 1 do
			for dx = -1, 1 do
				if self:isWall(cx + dx, cz + dz, ringsClosed) then
					local mx, mz = self:cellCenter(cx + dx, cz + dz)
					local minX, maxX, minZ, maxZ = mx - half, mx + half, mz - half, mz + half
					local px = math.clamp(x, minX, maxX)
					local pz = math.clamp(z, minZ, maxZ)
					local ddx, ddz = x - px, z - pz
					local distance = math.sqrt(ddx * ddx + ddz * ddz)
					if distance < radius then
						if distance > 1e-6 then
							local push = (radius - distance) / distance
							x += ddx * push
							z += ddz * push
						else
							-- merkez duvarın içinde: en yakın kenardan dışarı çıkar
							local left, right, down, up = x - minX, maxX - x, z - minZ, maxZ - z
							local smallest = math.min(left, right, down, up)
							if smallest == left then
								x = minX - radius
							elseif smallest == right then
								x = maxX + radius
							elseif smallest == down then
								z = minZ - radius
							else
								z = maxZ + radius
							end
						end
						moved = true
					end
				end
			end
		end
		if not moved then
			break
		end
	end
	return x, z
end

-- İki nokta arasındaki doğru duvardan geçiyor mu? (sunucu hareket doğrulaması)
function MazeGrid:segmentClear(x1: number, z1: number, x2: number, z2: number, ringsClosed: number): boolean
	local dx, dz = x2 - x1, z2 - z1
	local steps = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / 0.5))
	for index = 0, steps do
		local t = index / steps
		if self:pointInWall(x1 + dx * t, z1 + dz * t, ringsClosed) then
			return false
		end
	end
	return true
end

-- Işının ilk duvara kadar olan uzunluğu
function MazeGrid:rayToWall(x: number, z: number, dirX: number, dirZ: number, maxDistance: number, ringsClosed: number): number
	local step = 0.2
	local travelled = 0
	while travelled < maxDistance do
		if self:pointInWall(x + dirX * travelled, z + dirZ * travelled, ringsClosed) then
			return travelled
		end
		travelled += step
	end
	return maxDistance
end

-- Açık (duvar olmayan) hücrelerin listesi
function MazeGrid:openCells(ringsClosed: number)
	local list = {}
	for cz = 1, self.H do
		for cx = 1, self.W do
			if not self:isWall(cx, cz, ringsClosed) then
				table.insert(list, { cx = cx, cz = cz })
			end
		end
	end
	return list
end

-- Noktaya en yakın açık hücrenin merkezi (kapanan halkada kalan tankı içeri itmek için).
-- isFree(x, z) verilirse önce o koşula uyan hücreler denenir (ör. başka tankın olmadığı hücre); hiçbiri uymazsa en yakın açık hücre.
function MazeGrid:nearestOpenCell(x: number, z: number, ringsClosed: number, isFree: ((number, number) -> boolean)?): (number, number)
	local bestX, bestZ, bestDistance = x, z, math.huge
	local bestFreeX, bestFreeZ, bestFreeDistance = nil, nil, math.huge
	for _, cell in self:openCells(ringsClosed) do
		local cx, cz = self:cellCenter(cell.cx, cell.cz)
		local distance = (cx - x) ^ 2 + (cz - z) ^ 2
		if isFree and distance < bestFreeDistance and isFree(cx, cz) then
			bestFreeX, bestFreeZ, bestFreeDistance = cx, cz, distance
		end
		if distance < bestDistance then
			bestX, bestZ, bestDistance = cx, cz, distance
		end
	end
	if bestFreeX then
		return bestFreeX, bestFreeZ
	end
	return bestX, bestZ
end

-- Yön -> açı. İleri yön (-sin h, -cos h): Roblox CFrame.Angles(0, h, 0).LookVector ile aynı
function MazeGrid.headingFromDirection(dx: number, dz: number): number
	return math.atan2(-dx, -dz)
end

-- Doğma noktasında tankın bakacağı yön: labirent ortasına en çok yaklaştıran açık komşu
function MazeGrid:spawnHeading(spawn): number
	local best, bestDistance = { 0, -1 }, math.huge
	local centerX, centerZ = (self.W + 1) / 2, (self.H + 1) / 2
	for _, dir in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local nx, nz = spawn.cx + dir[1], spawn.cz + dir[2]
		if not self:isWall(nx, nz, 0) then
			local distance = (nx - centerX) ^ 2 + (nz - centerZ) ^ 2
			if distance < bestDistance then
				best, bestDistance = dir, distance
			end
		end
	end
	return MazeGrid.headingFromDirection(best[1], best[2])
end

return MazeGrid
