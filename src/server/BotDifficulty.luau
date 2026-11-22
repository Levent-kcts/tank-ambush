-- Bot zorluğu: oyuncunun son maçlarındaki kazanma oranına göre 1-5 arası seviye. Saf hesap (kayıt adım 5'te bağlanacak).
-- Kural (sahibin kararı): son 10 maçta kazanma oranı %50'yi geçerse seviye 1 artar, altında kalırsa 1 azalır; yeni oyuncu en kolaydan başlar.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local BotDifficulty = {}

function BotDifficulty.newProfile()
	return { level = Config.Bots.StartLevel, history = {} }
end

-- Maç sonucu ekle (won: 1. olduysa true) ve seviyeyi güncelle. Profili yerinde değiştirir, yeni seviyeyi döner.
function BotDifficulty.record(profile, won: boolean): number
	table.insert(profile.history, won)
	while #profile.history > Config.Bots.HistorySize do
		table.remove(profile.history, 1)
	end
	local wins = 0
	for _, result in profile.history do
		if result then
			wins += 1
		end
	end
	local rate = wins / #profile.history
	if rate > 0.5 then
		profile.level = math.min(profile.level + 1, Config.Bots.MaxLevel)
	elseif rate < 0.5 then
		profile.level = math.max(profile.level - 1, 1)
	end
	return profile.level
end

-- Birden çok gerçek oyuncu varsa botların seviyesi oyuncu seviyelerinin yuvarlanmış ortalaması
function BotDifficulty.matchLevel(levels: { number }): number
	if #levels == 0 then
		return Config.Bots.StartLevel
	end
	local total = 0
	for _, level in levels do
		total += level
	end
	return math.clamp(math.floor(total / #levels + 0.5), 1, Config.Bots.MaxLevel)
end

return BotDifficulty
