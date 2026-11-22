-- Güç kutuları: sunucu ve istemcinin ortak bilgisi (ad, renk, hızlı tank ayarı). Kurallar server/Match'te.
-- powers (özet): { Speed = kalan tur?, Barrier = kalan tur?, Ricochet = kalan tur?, Triple = true? }
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local PowerUps = {}

PowerUps.Info = {
	Speed = { Label = "SPEED", Color = Color3.fromRGB(255, 200, 60) },
	Barrier = { Label = "BARRIER", Color = Color3.fromRGB(90, 200, 255) },
	Triple = { Label = "TRIPLE SHOT", Color = Color3.fromRGB(255, 110, 90) },
	Ricochet = { Label = "RICOCHET", Color = Color3.fromRGB(130, 235, 110) },
}

local boosted = setmetatable({}, { __mode = "k" }) -- [temel tank ayarı] = hızlı kopyası

-- Hareket için tank ayarı: Speed gücü varsa hızlandırılmış kopya (TankMove ve sunucu doğrulaması aynısını kullanır)
function PowerUps.tankConfig(base, powers)
	if not (powers and powers.Speed) then
		return base
	end
	local copy = boosted[base]
	if not copy then
		copy = table.clone(base)
		copy.Speed = base.Speed * Config.PowerUps.SpeedMultiplier
		boosted[base] = copy
	end
	return copy
end

return PowerUps
