-- Ses efektleri (istemcide çalar: ağ gecikmesi olmaz). Config.Sounds'tan; ses düzeyi = temel * ayarlardaki Effects.
-- Hatalı/boş kimlik sessizce atlanır. Motor uğultusu sadece tank hareket ederken, çok kısık.
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Sfx = {}

local folder: Folder
local templates = {} -- [ad] = Sound
local engine: Sound? = nil
local lastPlayed = {} -- [ad] = os.clock() (aynı sesin üst üste yığılmasını önler)

local function settingsVolume(): number
	local ok, settings = pcall(function()
		return HttpService:JSONDecode(Players.LocalPlayer:GetAttribute("Settings") or "{}")
	end)
	local value = if ok and type(settings) == "table" then settings.Sfx else nil
	return if type(value) == "number" then math.clamp(value, 0, 1) else 0.8
end

function Sfx.init()
	folder = Instance.new("Folder")
	folder.Name = "Sfx"
	folder.Parent = SoundService
	for name, info in Config.Sounds do
		if info.Id ~= "" then
			local sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = info.Id
			sound.PlaybackSpeed = info.Speed or 1
			sound.Parent = folder
			templates[name] = sound
		end
	end
	if templates.Engine then
		local loop = templates.Engine:Clone()
		loop.Looped = true
		loop.Volume = 0
		loop.Parent = folder
		loop:Play()
		engine = loop
	end
end

-- Bir sesi bir kez çalar (minGap: aynı sesin en az aralığı, sn)
function Sfx.play(name: string, minGap: number?)
	local template = templates[name]
	if not template then
		return
	end
	local now = os.clock()
	if minGap and lastPlayed[name] and now - lastPlayed[name] < minGap then
		return
	end
	lastPlayed[name] = now
	local volume = Config.Sounds[name].Volume * settingsVolume()
	if volume <= 0 then
		return
	end
	local sound = template:Clone()
	sound.Volume = volume
	sound.Parent = folder
	sound:Play()
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	task.delay(8, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

-- Ayarlardaki Effects düzeyi (0-1): başka modüllerin sesleri de buna uysun
function Sfx.volume(): number
	return settingsVolume()
end

-- Motor uğultusu: hareket ederken açık
function Sfx.setEngine(moving: boolean)
	if engine then
		engine.Volume = if moving then Config.Sounds.Engine.Volume * settingsVolume() else 0
	end
end

return Sfx
