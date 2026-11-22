-- Rakip motor sesleri (sahibin isteği, 2026-10-24): hareket eden rakip yakındaysa motoru YÖNLÜ duyulur.
-- Sunucu "Hear" ile sadece Config.Hearing.HearRadius içindeki hareketli rakiplerin yaklaşık konumunu yollar; burada her rakip
-- için görünmez bir parçaya bağlı 3B döngü sesi o noktaya kayar (Roblox sesi kameraya göre sağdan/soldan ve uzaklığa göre kısık çalar).
-- Bilgi gelmeyen ses hızla kısılır (rakip durdu ya da uzaklaştı).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sfx = require(script.Parent.Sfx)

local EngineSounds = {}

local SILENT_AFTER = 0.5 -- sn: bu kadar bilgi gelmezse kısılır
local HEIGHT = 2 -- ses kaynağının yerden yüksekliği

local folder: Folder? = nil
local emitters = {} -- [id] = { part, sound, x, z, tx, tz, heardAt, level }

local function soundInfo()
	local enemy = Config.Sounds.EnemyEngine
	local id = if enemy.Id ~= "" then enemy.Id else Config.Sounds.Engine.Id
	return id, enemy
end

local function emitterFor(id: string)
	local emitter = emitters[id]
	if emitter then
		return emitter
	end
	local soundId, info = soundInfo()
	if soundId == "" then
		return nil -- ses dosyası yok: sessiz
	end
	if not folder or not folder.Parent then
		local created = Instance.new("Folder")
		created.Name = "EngineSounds"
		created.Parent = workspace
		folder = created
	end
	local part = Instance.new("Part")
	part.Name = "Engine_" .. id
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Parent = folder
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Looped = true
	sound.PlaybackSpeed = info.Speed or 1
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12 -- bu yakınlıkta tam ses, sonra HearRadius'a kadar kısılır
	sound.RollOffMaxDistance = Config.Hearing.HearRadius + 5
	sound.Volume = 0
	sound.Parent = part
	sound:Play()
	emitter = { part = part, sound = sound, x = 0, z = 0, tx = 0, tz = 0, heardAt = -math.huge, level = 0, placed = false }
	emitters[id] = emitter
	return emitter
end

-- Sunucudan: { tanks = { {id, x, z} } }
function EngineSounds.hear(payload)
	local now = os.clock()
	for _, tank in payload.tanks do
		local emitter = emitterFor(tank.id)
		if emitter then
			emitter.tx, emitter.tz = tank.x, tank.z
			if not emitter.placed or now - emitter.heardAt > SILENT_AFTER then
				emitter.x, emitter.z = tank.x, tank.z -- uzun sessizlikten sonra ışınlanır (kayarak gelmesin)
				emitter.placed = true
			end
			emitter.heardAt = now
		end
	end
end

-- Her karede: konumlar yumuşakça kayar, ses açılır/kısılır
function EngineSounds.update(dt: number)
	local now = os.clock()
	local volume = Config.Sounds.EnemyEngine.Volume * Sfx.volume()
	local alpha = math.clamp(dt * 6, 0, 1)
	for _, emitter in emitters do
		emitter.x += (emitter.tx - emitter.x) * alpha
		emitter.z += (emitter.tz - emitter.z) * alpha
		emitter.part.CFrame = CFrame.new(emitter.x, HEIGHT, emitter.z)
		local target = if now - emitter.heardAt <= SILENT_AFTER then 1 else 0
		emitter.level += (target - emitter.level) * math.clamp(dt * 8, 0, 1)
		emitter.sound.Volume = volume * emitter.level
	end
end

-- Kulak: Roblox varsayılanda kameradan dinler; kamera tankın ~25 stud arkasında ve yukarısında olduğu için yakındaki rakip
-- bile RollOffMaxDistance dışında kalıp duyulmuyordu (sahibin bildirimi, 2026-10-24). Maçta kulak kendi tankımızın üstüne,
-- tankın baktığı yöne konur (takip kamerası da oraya bakar: sağ/sol ekranla uyumlu). x nil ise kameraya geri döner.
local listenerOnTank = false
function EngineSounds.setListener(x: number?, z: number?, heading: number?)
	if x and z then
		local h = heading or 0
		local position = Vector3.new(x, HEIGHT, z)
		SoundService:SetListener(Enum.ListenerType.CFrame, CFrame.lookAt(position, position + Vector3.new(-math.sin(h), 0, -math.cos(h))))
		listenerOnTank = true
	elseif listenerOnTank then
		SoundService:SetListener(Enum.ListenerType.Camera)
		listenerOnTank = false
	end
end

function EngineSounds.clear()
	for _, emitter in emitters do
		emitter.part:Destroy()
	end
	table.clear(emitters)
end

return EngineSounds
