-- Müzik: menüde neşeli liste, maçta sinsi/gergin liste; parça bitince sıradaki, mod değişince yumuşak geçiş.
-- Ses düzeyi = Config.Music.Volume * ayarlardaki Music (0 ise sessiz).
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local MusicPlayer = {}

local mode: string? = nil
local current: Sound? = nil
local index = { Menu = 0, Match = 0 }

local function volume(): number
	local ok, settings = pcall(function()
		return HttpService:JSONDecode(Players.LocalPlayer:GetAttribute("Settings") or "{}")
	end)
	local value = if ok and type(settings) == "table" then settings.Music else nil
	return Config.Music.Volume * (if type(value) == "number" then math.clamp(value, 0, 1) else 0.5)
end

local function fadeOut(sound: Sound)
	local tween = TweenService:Create(sound, TweenInfo.new(Config.Music.FadeSeconds), { Volume = 0 })
	tween:Play()
	tween.Completed:Connect(function()
		sound:Destroy()
	end)
end

local function playNext()
	local list = Config.Music[mode or "Menu"]
	if not list or #list == 0 then
		return
	end
	index[mode] = index[mode] % #list + 1
	local sound = Instance.new("Sound")
	sound.Name = "Music"
	sound.SoundId = list[index[mode]]
	sound.Volume = 0
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(Config.Music.FadeSeconds), { Volume = volume() }):Play()
	local playingMode = mode
	sound.Ended:Connect(function()
		if current == sound and mode == playingMode then
			sound:Destroy()
			current = nil
			playNext()
		end
	end)
	current = sound
end

-- "Menu" ya da "Match"
function MusicPlayer.setMode(newMode: string)
	if mode == newMode then
		return
	end
	mode = newMode
	if current then
		fadeOut(current)
		current = nil
	end
	playNext()
end

-- Ayar değişince ses düzeyini uygula
function MusicPlayer.refreshVolume()
	if current then
		current.Volume = volume()
	end
end

function MusicPlayer.init()
	Players.LocalPlayer:GetAttributeChangedSignal("Settings"):Connect(MusicPlayer.refreshVolume)
end

return MusicPlayer
