-- Analitik (AnalyticsService): ilk maç hunisi, maç başladı/bitti (sıra, süre), Coin kaynakları. Hata verirse oyunu durdurmaz.
-- Huni adımları oyuncu başına bir kez gönderilir (kayıtta Funnel).
local AnalyticsService = game:GetService("AnalyticsService")

local Analytics = {}

-- Huni: oyuncu ilk dakikada nerede kopuyor?
Analytics.Funnel = { "Joined", "PressedPlay", "MatchStarted", "FirstMatchFinished", "SecondMatchStarted" }

function Analytics.funnel(player: Player, data, stepName: string)
	local step = table.find(Analytics.Funnel, stepName)
	if not step or not data or data.Funnel[step] then
		return
	end
	data.Funnel[step] = true
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, stepName)
	end)
end

function Analytics.custom(player: Player, name: string, value: number?, fields)
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value or 1, fields)
	end)
end

-- Coin kazancı (kaynak: maç ödülü "MatchReward", seviye ödülü "LevelUp")
function Analytics.coinsEarned(player: Player, balance: number, amount: number, source: string)
	if amount <= 0 then
		return
	end
	pcall(function()
		AnalyticsService:LogEconomyEvent(player, Enum.AnalyticsEconomyFlowType.Source, "Coins", amount, balance, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, source)
	end)
end

-- Coin harcaması (Skin satın alma, Crate açma)
function Analytics.coinsSpent(player: Player, balance: number, amount: number, sink: string, sku: string?)
	if amount <= 0 then
		return
	end
	pcall(function()
		AnalyticsService:LogEconomyEvent(player, Enum.AnalyticsEconomyFlowType.Sink, "Coins", amount, balance, Enum.AnalyticsEconomyTransactionType.Shop.Name, sku or sink)
	end)
end

return Analytics
