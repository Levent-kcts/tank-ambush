-- Kamera: kendi tankının arkasından üçüncü şahıs takip; hesaplaşmada ve izlerken labirentin üstünden genel bakış; menüde garaj.
local CameraRig = {}

-- Yüksek ve dik açı: duvarlar (9 stud) tankın önünü kapatmasın
local FOLLOW_BACK = 13
local FOLLOW_UP = 22
local LOOK_AHEAD = 6
local FOLLOW_FOCUS_Y = 4.5 -- 1.5 idi (2026-10-24: telefonda "FIGHT!" duyurusu tankın etiketine biniyordu)
-- Genel bakış: labirent ekranı doldurur (sahibinin isteği: kenarlarda boşluk kalmasın), ama üstteki faz yazısı
-- ve sayaç bandına (OVERVIEW_TOP) girmez. Uzaklık, haritanın köşeleri ekrana izdüşürülerek hesaplanır.
local OVERVIEW_PITCH = math.rad(64) -- yere bakış açısı
local OVERVIEW_TOP = 0.2 -- ekranın üst %20'si yazılara
local OVERVIEW_MARGIN = 0.025 -- diğer kenarlarda pay
local WALL_HEIGHT = 9
local mapSize = 130
local overviewGoal: CFrame? = nil
local overviewKey = ""

local mode = "Follow"
local target = { x = 0, z = 0, h = 0 }
local current: CFrame? = nil
local garage = CFrame.new()

function CameraRig.init()
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 70
end

function CameraRig.setTarget(x: number, z: number, heading: number)
	target.x, target.z, target.h = x, z, heading
end

-- "Follow", "Overview" ya da "Garage"
function CameraRig.setMode(newMode: string)
	if newMode == "Garage" and mode ~= "Garage" then
		current = nil -- garaja geçişte süzülme değil, doğrudan kesme
	end
	mode = newMode
end

-- Haritanın genişliği (stud): genel bakış bütün labirenti kadraja alsın
function CameraRig.setMapSize(size: number)
	mapSize = size
end

-- Haritayı (duvar üstleri dahil) ekrana sığdıran genel bakış konumu. Kamera haritanın ortasına, sabit açıyla bakar;
-- bakılan nokta z'de kaydırılarak harita yazı bandının altındaki alana ortalanır, uzaklık ikili aramayla en yakın sığan değer.
local function fitOverview(camera: Camera): CFrame
	local viewport = camera.ViewportSize
	local aspect = viewport.X / math.max(1, viewport.Y)
	local tanY = math.tan(math.rad(camera.FieldOfView) / 2)
	local tanX = tanY * aspect
	-- kamera eksenleri (x'te bileşeni yok; sağ = +x): ileri (0, fy, fz), yukarı (0, uy, uz)
	local fy, fz = -math.sin(OVERVIEW_PITCH), -math.cos(OVERVIEW_PITCH)
	local uy, uz = math.cos(OVERVIEW_PITCH), -math.sin(OVERVIEW_PITCH)
	local half = mapSize / 2
	local corners = {} -- { x, y, z }
	for _, x in { -half, half } do
		for _, z in { -half, half } do
			for _, y in { 0, WALL_HEIGHT } do
				table.insert(corners, { x, y, z })
			end
		end
	end
	local top = 1 - 2 * OVERVIEW_TOP
	local bottom = -(1 - 2 * OVERVIEW_MARGIN)
	local side = 1 - 2 * OVERVIEW_MARGIN
	-- göz (0, eyeY, eyeZ) iken ekran koordinatları (-1..1): en alt, en üst y ve en geniş |x|
	local function extent(eyeY: number, eyeZ: number): (number, number, number)
		local minY, maxY, maxX = math.huge, -math.huge, 0
		for _, corner in corners do
			local ry, rz = corner[2] - eyeY, corner[3] - eyeZ
			local depth = ry * fy + rz * fz
			local sx = corner[1] / depth / tanX
			local sy = (ry * uy + rz * uz) / depth / tanY
			minY, maxY, maxX = math.min(minY, sy), math.max(maxY, sy), math.max(maxX, math.abs(sx))
		end
		return minY, maxY, maxX
	end
	-- d uzaklığında haritayı bandın ortasına getiren göz konumu (y, z)
	local function eyeAt(distance: number): (number, number)
		local low, high = -mapSize, mapSize
		local eyeY, eyeZ = 0, 0
		for _ = 1, 24 do
			local lookZ = (low + high) / 2
			eyeY, eyeZ = -fy * distance, lookZ - fz * distance
			local minY, maxY = extent(eyeY, eyeZ)
			if (minY + maxY) / 2 > (top + bottom) / 2 then
				high = lookZ -- harita ekranda fazla yukarıda: bakış noktası öne
			else
				low = lookZ
			end
		end
		return eyeY, eyeZ
	end
	local near, far = 10, mapSize * 6
	for _ = 1, 24 do
		local distance = (near + far) / 2
		local minY, maxY, maxX = extent(eyeAt(distance))
		if maxY - minY <= top - bottom and maxX <= side then
			far = distance
		else
			near = distance
		end
	end
	local eyeY, eyeZ = eyeAt(far)
	return CFrame.lookAt(Vector3.new(0, eyeY, eyeZ), Vector3.new(0, eyeY + fy, eyeZ + fz))
end

function CameraRig.getMode(): string
	return mode
end

function CameraRig.setGarage(cframe: CFrame)
	garage = cframe
end

function CameraRig.update(dt: number)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local goal
	if mode == "Garage" then
		goal = garage
	elseif mode == "Overview" then
		-- harita ya da pencere boyutu değişince yeniden hesapla
		local key = `{mapSize}:{camera.ViewportSize.X}x{camera.ViewportSize.Y}:{camera.FieldOfView}`
		if key ~= overviewKey or not overviewGoal then
			overviewKey = key
			overviewGoal = fitOverview(camera)
		end
		goal = overviewGoal
	else
		local forwardX, forwardZ = -math.sin(target.h), -math.cos(target.h)
		local eye = Vector3.new(target.x - forwardX * FOLLOW_BACK, FOLLOW_UP, target.z - forwardZ * FOLLOW_BACK)
		-- bakış noktası biraz yukarıda (FOLLOW_FOCUS_Y): tank ekranda aşağıda kalır, üstteki sayaç ve duyurular etiketine binmez (telefonda da)
		local focus = Vector3.new(target.x + forwardX * LOOK_AHEAD, FOLLOW_FOCUS_Y, target.z + forwardZ * LOOK_AHEAD)
		goal = CFrame.lookAt(eye, focus)
	end
	if not current then
		current = goal
	else
		local speed = if mode == "Overview" then 5 else 9
		current = current:Lerp(goal, math.clamp(dt * speed, 0, 1))
	end
	camera.CFrame = current
end

return CameraRig
