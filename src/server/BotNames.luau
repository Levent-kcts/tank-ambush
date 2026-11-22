-- Bot adları: oyuncu adına BENZEYEN uydurma adlar (ör. "TankMaster_482"). Gerçek bir kullanıcı adı listesinden KOPYALANMAZ;
-- parçalar birleştirilerek üretilir. Roblox kullanıcı adı kuralları: 3-20 karakter, harf/rakam/alt çizgi, en çok bir alt çizgi.
local BotNames = {}

local FIRST = {
	"Tank", "Steel", "Iron", "Turbo", "Shadow", "Rocket", "Pixel", "Blaze", "Frost", "Mega",
	"Ninja", "Boom", "Sneaky", "Lucky", "Cosmic", "Thunder", "Crispy", "Fuzzy", "Silent", "Rapid",
}
local SECOND = {
	"Master", "King", "Hunter", "Boss", "Rider", "Shot", "Pro", "Ace", "Fox", "Wolf",
	"Gamer", "Blast", "Tiger", "Byte", "Storm", "Knight", "Panda", "Dash", "Viper", "Bean",
}

-- rng: Random; used: zaten verilmiş adlar (aynı maçta tekrar olmasın)
function BotNames.generate(rng, used: { [string]: boolean }?): string
	for _ = 1, 20 do
		local first = FIRST[rng:NextInteger(1, #FIRST)]
		local second = SECOND[rng:NextInteger(1, #SECOND)]
		local style = rng:NextInteger(1, 4)
		local name
		if style == 1 then
			name = `{first}{second}_{rng:NextInteger(10, 999)}`
		elseif style == 2 then
			name = `{first}{second}{rng:NextInteger(1, 99)}`
		elseif style == 3 then
			name = `{string.lower(first)}_{second}{rng:NextInteger(100, 9999)}`
		else
			name = `{first}{second}`
		end
		if #name <= 20 and not (used and used[name]) then
			if used then
				used[name] = true
			end
			return name
		end
	end
	return `Tank_{rng:NextInteger(1000, 99999)}`
end

return BotNames
