-- Eşleştirme kararı (saf; zamanı ve kuyruğu dışarıdan alır, test edilir). Kuyruk kaydı: { userId, rating, since }.
-- Kural: en uzun bekleyenden başlanır. Puan aralığı = Start + PerSecond * bekleme (en çok Max).
--   * Aralıkta PlayersPerMatch kişi varsa: puanı en yakın olanlarla dolu maç.
--   * Yoksa ama en uzun bekleyen BotFillSeconds'ı geçtiyse: aralıktakilerle + eksikler bot.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Matchmaker = {}

function Matchmaker.window(waitedSeconds: number): number
	local cfg = Config.Matchmaking
	return math.min(cfg.RatingWindowMax, cfg.RatingWindowStart + cfg.RatingWindowPerSecond * math.max(0, waitedSeconds))
end

-- entries: { {userId, rating, since} }, now: sunucu zamanı. Döner: { { userIds = {...}, bots = n } }
function Matchmaker.group(entries, now: number, botFillSeconds: number?)
	local size = Config.Match.PlayersPerMatch
	local fill = botFillSeconds or Config.Matchmaking.BotFillSeconds
	local waiting = table.clone(entries)
	table.sort(waiting, function(a, b)
		if a.since ~= b.since then
			return a.since < b.since
		end
		return a.userId < b.userId
	end)
	local taken = {}
	local groups = {}
	for _, anchor in waiting do
		if not taken[anchor.userId] then
			local waited = now - anchor.since
			local window = Matchmaker.window(waited)
			local candidates = {}
			for _, other in waiting do
				if not taken[other.userId] and math.abs(other.rating - anchor.rating) <= window then
					table.insert(candidates, other)
				end
			end
			-- puanı en yakın olanlar önce (en uzun bekleyen her zaman içeride: farkı 0)
			table.sort(candidates, function(a, b)
				local da, db = math.abs(a.rating - anchor.rating), math.abs(b.rating - anchor.rating)
				if da ~= db then
					return da < db
				end
				return a.since < b.since
			end)
			if #candidates >= size or waited >= fill then
				local userIds = {}
				for index = 1, math.min(size, #candidates) do
					local entry = candidates[index]
					taken[entry.userId] = true
					table.insert(userIds, entry.userId)
				end
				table.insert(groups, { userIds = userIds, bots = size - #userIds })
			end
		end
	end
	return groups
end

return Matchmaker
