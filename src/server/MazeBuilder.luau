-- Labirenti kodla kurar (Workspace.Maze): zemin, duvarlar (satır boyunca birleştirilmiş, az parça), kapanacak halkaların blokları.
-- Tema (Maps[..].Palette): WallColors (duvar parçalarına sırayla renk), FloorMaterial, CapHeight (kapak kalınlığı),
-- CapOverhang (kapak duvardan taşar), Decor = "Studs" (oyuncak blok tırtıkları). Süsler çarpışmaz, gölge düşürmez.
-- Kapanma blokları zeminin altında bekler; closeRing(r) o halkayı yükseltir, reset() geri indirir.
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local MazeBuilder = {}

local function part(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local block = Instance.new("Part")
	block.Name = name
	block.Anchored = true
	block.Size = size
	block.CFrame = cframe
	block.Color = color
	block.Material = Enum.Material.SmoothPlastic
	block.TopSurface = Enum.SurfaceType.Smooth
	block.BottomSurface = Enum.SurfaceType.Smooth
	block.Parent = parent
	return block
end

-- Aydınlık, yumuşak sahne (karanlık/mavi hava istenmiyor)
function MazeBuilder.setupLighting()
	Lighting.ClockTime = 14
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(95, 95, 100)
	Lighting.OutdoorAmbient = Color3.fromRGB(125, 125, 130)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.2
end

function MazeBuilder.build(grid, map)
	local old = workspace:FindFirstChild("Maze")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Maze"
	local size = grid.CellSize
	local height = Config.Maze.WallHeight
	local palette = map.Palette
	local capHeight = palette.CapHeight or 0.6
	local overhang = palette.CapOverhang or 0
	local wallIndex = 0
	-- Duvar parçasının rengi: WallColors varsa sırayla (komşu parçalar farklı renk), yoksa tek renk
	local function wallColor(): Color3
		local colors = palette.WallColors
		if not colors then
			return palette.Wall
		end
		wallIndex += 1
		return colors[(wallIndex - 1) % #colors + 1]
	end
	local function decorPart(name: string, partSize: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
		local piece = part(name, partSize, cframe, color, parent)
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CastShadow = false
		return piece
	end
	-- Hücre duvar mı (kapak taşması için): harita dışı açık sayılır (dış kenarda krema dışarı taşar)
	local function isWallCell(cx: number, cz: number): boolean
		return grid.walls[cz] ~= nil and grid.walls[cz][cx] == true
	end
	-- Kapak sadece AÇIK zemine bakan kenarlardan taşar: komşu duvarın kapağıyla aynı yükseklikte üst üste binip
	-- titremesin (z-fighting; sahibinin Candy Land ekran görüntüsü). Kalan köşe çakışmaları için kapaklar
	-- sırayla çok az farklı yükseklikte (CAP_STEP).
	local CAP_STEP = 0.04
	local capIndex = 0
	-- Duvar üstü: kapak (taşabilir) ve Decor süsü. Kapak rengi WallTop; oyuncak bloklarında duvarla aynı renk.
	-- first..last: satır cz'deki duvar hücreleri
	local function wallTop(first: number, last: number, cz: number, color: Color3, parent: Instance, name: string): { Part }
		local x1 = grid:cellCenter(first, cz)
		local x2, z = grid:cellCenter(last, cz)
		local length = (last - first + 1) * size
		local midX = (x1 + x2) / 2
		local half = overhang / 2
		local left = if overhang > 0 and not isWallCell(first - 1, cz) then half else 0
		local right = if overhang > 0 and not isWallCell(last + 1, cz) then half else 0
		local up, down = half, half
		for cx = first, last do
			if isWallCell(cx, cz - 1) then
				up = 0
			end
			if isWallCell(cx, cz + 1) then
				down = 0
			end
		end
		if overhang == 0 then
			up, down = 0, 0
		end
		-- sadece taşan kapaklar (köşede komşu kapağa binebilir) azıcık yükselir; taşmayanlar aynı hizada kalır (dikiş çizgisi olmasın)
		local overhangs = left + right + up + down > 0
		capIndex += if overhangs then 1 else 0
		local lift = if overhangs then (1 + capIndex % 2) * CAP_STEP else 0
		local capSize = Vector3.new(length + left + right, capHeight, size + up + down)
		local capCenter = CFrame.new(midX + (right - left) / 2, height - capHeight / 2 + lift, z + (down - up) / 2)
		local topColor = if palette.WallColors and palette.WallTop == palette.Wall then color else palette.WallTop
		local pieces = { part(name, capSize, capCenter, topColor, parent) }
		if palette.Decor == "Studs" then
			local cells = math.floor(length / size + 0.5)
			for index = 1, cells do
				local cellX = midX - length / 2 + (index - 0.5) * size
				for _, offset in { { -2.5, -2.5 }, { 2.5, -2.5 }, { -2.5, 2.5 }, { 2.5, 2.5 } } do
					local stud = decorPart("Stud", Vector3.new(0.9, 3.2, 3.2), CFrame.new(cellX + offset[1], height + 0.45, z + offset[2]) * CFrame.Angles(0, 0, math.rad(90)), topColor, parent)
					stud.Shape = Enum.PartType.Cylinder
					table.insert(pieces, stud)
				end
			end
		end
		return pieces
	end

	local floor = part("Floor", Vector3.new(grid.W * size, 1, grid.H * size), CFrame.new(0, -0.5, 0), palette.Floor, folder)
	if palette.FloorMaterial then
		floor.Material = (Enum.Material :: any)[palette.FloorMaterial]
	end

	-- Duvarlar: her satırdaki ardışık duvar hücrelerini tek parça yap (sonradan açılan duvarlar hariç: onlar ayrı parça)
	local function fixedWall(cx: number, cz: number): boolean
		return grid.walls[cz][cx] and not grid.opens[cz][cx]
	end
	for cz = 1, grid.H do
		local cx = 1
		while cx <= grid.W do
			if fixedWall(cx, cz) then
				local first = cx
				while cx + 1 <= grid.W and fixedWall(cx + 1, cz) do
					cx += 1
				end
				local x1 = grid:cellCenter(first, cz)
				local x2, z = grid:cellCenter(cx, cz)
				local length = (cx - first + 1) * size
				local midX = (x1 + x2) / 2
				local color = wallColor()
				part("Wall", Vector3.new(length, height - capHeight, size), CFrame.new(midX, (height - capHeight) / 2, z), color, folder)
				wallTop(first, cx, cz, color, folder, "WallTop")
			end
			cx += 1
		end
	end

	-- Kapanacak hücrelerin blokları (zeminin altında gizli): halka hücreleri ve o adımda ana alandan kopan cepler birlikte yükselir
	local blocks = {} -- [adım] = { part }
	for cz = 1, grid.H do
		for cx = 1, grid.W do
			local step = grid:closeStepOf(cx, cz)
			if step and step <= grid.maxRings then
				local x, z = grid:cellCenter(cx, cz)
				local block = part("Closing", Vector3.new(size, height, size), CFrame.new(x, -height / 2 - 1.5, z), palette.ClosingWall, folder)
				block:SetAttribute("Step", step)
				blocks[step] = blocks[step] or {}
				table.insert(blocks[step], block)
			end
		end
	end

	-- Küçülmenin bir adımında yere inen duvarlar (ör. son alanda ortadaki kutu)
	local openings = {} -- [adım] = { { wall, top } }
	for step = 1, grid.maxRings do
		for _, cell in grid:opensAt(step) do
			local x, z = grid:cellCenter(cell.cx, cell.cz)
			local color = wallColor()
			local wall = part("Opening", Vector3.new(size, height - capHeight, size), CFrame.new(x, (height - capHeight) / 2, z), color, folder)
			local pieces = wallTop(cell.cx, cell.cx, cell.cz, color, folder, "OpeningTop")
			table.insert(pieces, 1, wall)
			openings[step] = openings[step] or {}
			table.insert(openings[step], pieces)
		end
	end

	for _, list in openings do
		for _, pieces in list do
			for _, piece in pieces do
				piece:SetAttribute("HomeY", piece.Position.Y) -- reset için yerinin yüksekliği
			end
		end
	end
	folder.Parent = workspace
	workspace:SetAttribute("RingsClosed", 0)

	local maze = { folder = folder }

	function maze.closeRing(ring: number)
		workspace:SetAttribute("RingsClosed", ring)
		local info = TweenInfo.new(Config.Maze.ShrinkRiseSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for _, block in blocks[ring] or {} do
			local position = block.Position
			TweenService:Create(block, info, { CFrame = CFrame.new(position.X, height / 2, position.Z) }):Play()
		end
		-- açılan duvarlar zeminin altına iner
		for _, pair in openings[ring] or {} do
			for _, piece in pair do
				local position = piece.Position
				TweenService:Create(piece, info, { CFrame = CFrame.new(position.X, position.Y - height - 2.5, position.Z) * piece.CFrame.Rotation }):Play()
			end
		end
	end

	function maze.reset()
		workspace:SetAttribute("RingsClosed", 0)
		for _, list in blocks do
			for _, block in list do
				local position = block.Position
				block.CFrame = CFrame.new(position.X, -height / 2 - 1.5, position.Z)
			end
		end
		for _, list in openings do
			for _, pieces in list do
				for _, piece in pieces do
					local home = piece:GetAttribute("HomeY")
					if home then
						piece.CFrame = CFrame.new(piece.Position.X, home, piece.Position.Z) * piece.CFrame.Rotation
					end
				end
			end
		end
	end

	return maze
end

return MazeBuilder
