-- İstemci: init.client (App: menü, garaj, arama, maç sonu) tüm modülleriyle açılmalı, sonra arama ve bir maçın bütün olayları
-- (Search -> Intro -> Hidden -> Reveal/Showdown -> Shrink -> Ended -> ikinci maç) ve kare döngüsü hatasız işlenmeli. Görünümü ve özellik adlarını DOĞRULAMAZ.
local S = require("../cstubs")
S.workspace:SetAttribute("ServerMode", "Local") -- sunucu açılışta yazar (tek sunucu modu)
local ok, err = pcall(require, "./clientMain")
print("client boot:", ok, err)
if not ok then
	print("ERROR client boot failed: " .. tostring(err))
end

local function frames(count)
	for _ = 1, count do
		for index, step in S.renderStepped do
			local stepped, message = pcall(step, 1 / 60)
			if not stepped then
				print("ERROR frame " .. index .. ": " .. tostring(message))
			end
		end
	end
end

local matchEvent = S.replicated:WaitForChild("Remotes"):WaitForChild("MatchEvent")
local handlers = rawget(matchEvent, "_handlers")
local onEvent = handlers and handlers.OnClientEvent
if not onEvent then
	print("ERROR client did not listen to MatchEvent")
	return
end

local function send(kind, payload)
	local sent, message = pcall(onEvent, kind, payload)
	if not sent then
		print("ERROR " .. kind .. ": " .. tostring(message))
	end
	frames(3)
end

local tanks = {
	{ id = "p1", name = "Me", slot = 1, alive = true },
	{ id = "d1", name = "Dummy 1", slot = 2, alive = true },
}
local function state(phase, extra)
	local payload = { matchId = 1, mapId = "ConcreteMaze", phase = phase, endsAt = os.time() + 5, ringsClosed = 0, maxRings = 4, tanks = tanks }
	for key, value in extra or {} do
		payload[key] = value
	end
	return payload
end

frames(2)
-- Menü: PLAY sonrası arama, sonra maç bulundu
send("Search", { searching = true, since = os.time() })
send("Search", { searching = false })
send("Search", { searching = true, since = os.time() })
send("Search", { searching = false, found = true })
-- Sunucu önce YourTank (kimliğimizle), sonra State gönderir
send("YourTank", { id = "p1", matchId = 1, x = -50, z = -50, h = -math.pi / 2, alive = true, frozenUntil = 0 })
send("State", state("Intro"))
send("State", state("Battle", { zoneAt = os.time() + 20 }))
send("Correct", { x = -49, z = -50, h = -math.pi / 2 })
-- Rakip ateş etti ve ıskaladı: donduğu süre görünür, sonra saydamlaşırken konumu gelir
send("Shot", { id = "d1", x = -20, z = -50, h = 0, frozenUntil = os.time() + 1.5, shots = { { shooterId = "d1", fromX = -20, fromZ = -50, toX = -20, toZ = -65 } }, victims = {}, blocked = {} })
send("Fading", { tanks = { { id = "d1", x = -21, z = -50, h = 0 } } })
send("Hear", { tanks = { { id = "d1", x = -22, z = -51 } } })
-- Rakip çok sık ateş edip bozuldu (duman, sarsıntı); sonra bizi vurdu ama 1 canımız gitti: gizli yere ışınlandık
send("Shot", { id = "d1", x = -21, z = -50, h = 0, frozenUntil = os.time() + 3, overheated = true, heat = 0, heatAt = os.time(), shots = {}, victims = {}, hurt = {}, blocked = {} })
frames(20)
send("Shot", {
	id = "d1",
	x = -21,
	z = -50,
	h = 0,
	frozenUntil = os.time() + 0.6,
	heat = 1,
	heatAt = os.time(),
	shots = { { shooterId = "d1", fromX = -21, fromZ = -50, toX = -49, toZ = -50, hitId = "p1" } },
	victims = {},
	hurt = { { id = "p1", x = -49, z = -50, h = 0, lives = 2 } },
	blocked = {},
})
send("YourTank", { id = "p1", matchId = 1, x = 30, z = 30, h = 0, alive = true, frozenUntil = 0, lives = 2, shieldUntil = os.time() + 2, heat = 0, heatAt = os.time() })
tanks[1].lives, tanks[2].lives = 2, 3
-- rakip kalkanlı: görünür, kalkan bitmeden yanıp söner
send("Shielded", { tanks = { { id = "d1", x = -30, z = -40, h = 0, untilAt = os.time() + 1 } } })
frames(30)
send("State", state("Battle", { zoneAt = os.time() + 20 }))
frames(60)
send("ZoneWarning", { ring = 1, closeAt = os.time() + 3 })
send("Shrink", { ringsClosed = 1 })
-- Biz ateş ettik ve vurduk
send("Shot", {
	id = "p1",
	x = -49,
	z = -50,
	h = -math.pi / 2,
	frozenUntil = os.time() + 1.5,
	shots = { { shooterId = "p1", fromX = -49, fromZ = -50, toX = -22.4, toZ = -50, hitId = "d1" } },
	victims = { { id = "d1", x = -20, z = -50, h = 0 } },
	blocked = {},
})
tanks[2].alive = false
send("State", state("Battle", { ringsClosed = 1 }))
-- Elenmişken gelen hayalet konumları (canlıyken yok sayılır)
send("Ghosts", { tanks = { { id = "d1", x = -10, z = -40, h = 1, frozen = false } } })
send("Left", { id = "d1" })
send("Ended", {
	placements = { { id = "p1", name = "Me", slot = 1, place = 1 }, { id = "d1", name = "Dummy 1", slot = 2, place = 2 } },
	tanks = { { id = "p1", x = -49, z = -50, h = 0, alive = true }, { id = "d1", x = -20, z = -50, h = 0, alive = false } },
})
send("State", state("Ended"))
-- Sunucunun ödül özeti (MatchResults.apply sonucu) maç sonu ekranına işlenir
send("Rewards", { place = 1, rating = 20, newRating = 1020, rankName = "Silver III", rankUp = false, rankDown = false, xp = 120, coins = 60, levelCoins = 70, levelUps = { 2 }, level = 2, xpInLevel = 20, xpToNext = 150 })
-- İkinci maç (PLAY AGAIN): yeni kimlik ve matchId ile baştan kurulur
send("YourTank", { id = "t3", matchId = 2, x = 50, z = 50, h = 0, alive = true, frozenUntil = 0 })
send("State", state("Intro", { matchId = 2, tanks = { { id = "t3", name = "Me", slot = 3, alive = true }, { id = "t1", name = "Bot", slot = 1, alive = true } } }))
send("Unknown", {})

-- Shop ve kasa: paneller açılır (4 sekme), sunucu sonucu ile açılış şeridi oynar
local ShopUi = require("./ShopUi")
S.jsonData = { "paint_factory", "trail_basic", "boom_classic" }
for _, name in { "Shop", "Crates" } do
	local opened, message = pcall(ShopUi.open, name)
	if not opened then
		print("ERROR ShopUi.open " .. name .. ": " .. tostring(message))
	end
end
local request = S.replicated:WaitForChild("Remotes"):WaitForChild("ShopRequest")
rawset(request, "InvokeServer", function()
	return { ok = true, result = { id = "paint_golden", rarity = 4, duplicate = false, refund = 0 } }
end)
local spun, spinError = pcall(ShopUi.openCrate)
if not spun then
	print("ERROR crate reel: " .. tostring(spinError))
end
pcall(ShopUi.close)
print("DONE")
