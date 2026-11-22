-- Tüm denge sayıları ve ayarlar burada (koda sayı gömme). Sunucu ve istemci aynı tabloyu okur.
local Config = {}

Config.GameName = "Tank Ambush: Maze Royale"
Config.Version = "0.1.0"

-- Test paneli: Studio'da açık, canlı oyunda false (yetki kontrolü sunucuda)
-- StudioBotFillSeconds: SADECE Studio'da botlar bu kadar saniye sonra gelir (canlıda Matchmaking.BotFillSeconds)
Config.DevTools = { Enabled = true, StudioBotFillSeconds = 3 }

-- Kayıt: StoreName YAYINDAN SONRA ASLA değişmez (değişirse herkesin kaydı sıfırlanır)
Config.Save = {
	StoreName = "TankAmbush_dev_v1",
	StudioReadOnly = false, -- video çekimi / DEV sıfırlama sırasında true: Studio kaydı okur, yazmaz
	AutoSaveSeconds = 30,
	MinSaveInterval = 10, -- önemli olaydan sonraki kayıtlar arası en az süre
	LockStaleSeconds = 120, -- bu kadar süredir kayıt yapmayan sunucunun kilidi geçersizdir
	LockWaitSeconds = 24, -- başka sunucunun taze kilidi için girişte en çok bu kadar beklenir (Studio'da beklenmez)
}

-- Puan (rating): çok oyunculu Elo. Her rakiple ikili karşılaştırma (önde = 1, eşit = 0.5, geride = 0), K / (N - 1) ile ölçeklenir.
-- Eşit puanlı 4 kişilik maçta: 1. +20, 2. +7, 3. -7, 4. -20.
Config.Rating = {
	Start = 1000,
	K = 40,
	Spread = 400, -- Elo ölçeği
	Min = 0,
	BotSpread = 60, -- botların puanı: gerçek oyuncuların ortalaması +- bu kadar (gerçek oyuncu gibi görünsünler)
}

-- Rütbeler: Min puandan itibaren. Master hariç her rütbenin III (en düşük), II, I kademesi var.
-- Icon: rozet görseli (tools/blender/ranks.py -> assets/icons/ranks, Roblox'a yüklenmiş; boşsa renkli daire çizilir)
Config.Ranks = {
	{ Name = "Bronze", Color = Color3.fromRGB(205, 127, 50), Tiers = { 0, 850, 925 }, Icon = "rbxassetid://101759873368179" },
	{ Name = "Silver", Color = Color3.fromRGB(200, 208, 220), Tiers = { 1000, 1075, 1150 }, Icon = "rbxassetid://100529137285536" },
	{ Name = "Gold", Color = Color3.fromRGB(255, 205, 60), Tiers = { 1225, 1300, 1375 }, Icon = "rbxassetid://135440548723055" },
	{ Name = "Platinum", Color = Color3.fromRGB(90, 225, 205), Tiers = { 1450, 1525, 1600 }, Icon = "rbxassetid://99023532499831" },
	{ Name = "Diamond", Color = Color3.fromRGB(110, 170, 255), Tiers = { 1700, 1800, 1900 }, Icon = "rbxassetid://120091724720270" },
	{ Name = "Master", Color = Color3.fromRGB(195, 95, 255), Tiers = { 2000 }, Icon = "rbxassetid://90261386428481" },
}

-- Sezon: her ay (UTC) biter. Sezon 1 = EpochYear/EpochMonth. Sezon sonunda puan Start'a doğru ResetFactor oranında çekilir.
Config.Season = {
	EpochYear = 2026,
	EpochMonth = 10,
	ResetFactor = 0.5, -- yeni puan = Start + (eski - Start) * ResetFactor
}

-- XP, seviye ve Coin (Coin Robux ile SATILMAZ)
Config.Progression = {
	StartCoins = 60, -- yeni oyuncunun Coin'i: ilk kasa ilk birkaç maçta açılsın
	XpByPlace = { 100, 70, 50, 35 }, -- 1., 2., 3., 4. (kaybeden de alır)
	XpPerHit = 10,
	-- sahibin kararı (2026-10-24, kasa 600): 1. olan 4 maçta, 2. olan 10 maçta, 3. olan ~18 maçta, 4. olan 50 maçta bir kasa açar
	CoinsByPlace = { 150, 60, 33, 12 },
	LevelXpBase = 100, -- seviye L'den L+1'e: Base + Step * (L - 1)
	LevelXpStep = 50,
	LevelUpCoinsBase = 30, -- seviye atlama ödülü: Base + PerLevel * yeni seviye
	LevelUpCoinsPerLevel = 2,
	SkinLevels = { 5, 10, 20, 30 }, -- bu seviyelerde ücretsiz skin (adım 6'da verilecek; hak şimdiden kaydedilir)
}

-- Nadirlik (sadece kozmetik; skinler HİÇBİR güç vermez). Weight = kasa şansı (%), Refund = tekrar çıkınca verilen Coin,
-- CoinPrice = Shop'ta Coin ile fiyat (nil = Coin ile satılmaz), Robux = önerilen Developer Product fiyatı (nil = Robux ile satılmaz).
Config.Rarities = {
	{ Name = "Common", Color = Color3.fromRGB(170, 175, 185), Weight = 60, Refund = 60, CoinPrice = 1000, Robux = nil },
	{ Name = "Rare", Color = Color3.fromRGB(80, 160, 255), Weight = 25, Refund = 120, CoinPrice = 2500, Robux = 25 },
	{ Name = "Epic", Color = Color3.fromRGB(175, 95, 255), Weight = 10, Refund = 280, CoinPrice = 6000, Robux = 49 },
	{ Name = "Legendary", Color = Color3.fromRGB(255, 195, 50), Weight = 4, Refund = 600, CoinPrice = nil, Robux = 79 },
	{ Name = "Mythic", Color = Color3.fromRGB(255, 70, 70), Weight = 1, Refund = 1600, CoinPrice = nil, Robux = 99 },
}

-- Kasa (Coin ile açılır; Coin Robux ile SATILMAZ, bu yüzden "ücretli rastgele ürün" değildir)
Config.Crates = {
	Price = 600, -- sahibin kararı (2026-10-24; 150 idi). Shop Coin fiyatları ve Refund da ~4 kat arttı
	ReelCards = 48, -- açılış şeridindeki kart sayısı
	ResultIndex = 40, -- sonucun durduğu kart
	SpinSeconds = 5.5,
	-- Coin bir gün Robux ile satılırsa kasa ücretli rastgele ürün olur: PolicyService kısıtlı hesaplarda kasa kapanır
	CoinsPurchasableWithRobux = false,
}

-- Sesler: Roblox istemcisiyle gelen yerleşik sesler (yükleme gerekmez). Kendi seslerimiz yüklenince Id değişir.
-- Volume: temel ses (ayarlardaki Effects ile çarpılır). Sürekli/tekrarlı sesler KISIK (sahibin önceki oyundaki geri bildirimi).
Config.Sounds = {
	-- Roblox eski yerleşik sesleri (rbxasset://sounds/*.wav) kaldırdı: yüklenmiyorlardı (sahibin Studio çıktısı, 2026-10-24).
	-- Yerine Roblox'un lisanslı kütüphanesi (ProSoundEffects, Creator Store) kullanılır; patlama hâlâ yerleşik.
	Fire = { Id = "rbxassetid://9114729252", Volume = 0.35, Speed = 0.7 }, -- "Gun Single Shots 11", kalın: top atışı
	Explosion = { Id = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 0.45, Speed = 1.1 },
	Tick = { Id = "rbxassetid://9117060347", Volume = 0.25, Speed = 1 }, -- "Nasa Transmission Beep 1"
	CrateTick = { Id = "rbxassetid://9119717523", Volume = 0.15, Speed = 1.4 }, -- "Switch Click ... Toggle Button 2"
	Rare = { Id = "rbxassetid://9116395089", Volume = 0.55, Speed = 1 }, -- "Magic Glows ... Chiming Hits 4"
	Win = { Id = "rbxassetid://9113137529", Volume = 0.6, Speed = 1 }, -- alkış ("Applause Nightclub 1", 6.5 sn; sahibin isteği 2026-10-24)
	Click = { Id = "rbxassetid://9119717523", Volume = 0.2, Speed = 1.1 }, -- "Switch Click ... Toggle Button 2"
	PowerUp = { Id = "rbxassetid://9126073318", Volume = 0.45, Speed = 1 }, -- biri güç kutusu aldı (herkes duyar): "Synth Sparkle ... Bell Tone Ding"
	Block = { Id = "rbxassetid://9119072660", Volume = 0.4, Speed = 1 }, -- mermi kalkana çarptı: "Shield Clang ... 1"
	Bounce = { Id = "rbxassetid://9118168612", Volume = 0.35, Speed = 1 }, -- seken mermi duvara değdi: "Ricochet Metal 1"
	-- Motor: "medium tank engine driving loop" (Creator Store 8213082259, 29 sn döngü; sahibin isteği 2026-10-24: tank sesi duyulsun)
	Engine = { Id = "rbxassetid://8213082259", Volume = 0.35, Speed = 1.15 }, -- kendi tankımızın motoru (hareket ederken, 2B); maçta müzik yok, tank sesleri tam (sahibin isteği)
	EnemyEngine = { Id = "rbxassetid://8213082259", Volume = 1.2, Speed = 1 },
	Overheat = { Id = "rbxassetid://9116495977", Volume = 0.5, Speed = 0.9 }, -- namlu aşırı ısındı, tank bozuldu: "Medium Pressure Air Release 4" (buhar)
	Spark = { Id = "rbxassetid://9116279561", Volume = 0.3, Speed = 1 }, -- bozulan tankın kıvılcımı: "Lightning Flashes Quick Electrical Bursts 55" -- rakip motoru: 3B, yönlü (Config.Hearing); kendi motorumuzdan yüksek
}

-- Duyma (sahibin isteği, 2026-10-24): hareket eden rakibin motor sesi yakından ve YÖNLÜ duyulur (durursan sessizsin).
-- Sunucu her oyuncuya SADECE HearRadius içindeki, son MovingSeconds'ta hareket etmiş rakiplerin yaklaşık (Jitter kadar
-- sapmalı) konumunu Hz sıklıkla gönderir; istemci o noktada 3B ses çalar. Uzaktaki ya da duran tank hakkında bilgi gitmez.
-- Arayüz görselleri (Roblox'a yüklü). Kaynak: assets/icons/ (kalp Gemini, sönmüş kalp tools/icons/heart_empty.py)
Config.Icons = {
	Heart = "rbxassetid://131468223851509", -- can (HUD, alt orta)
	HeartEmpty = "rbxassetid://102367802798777", -- giden can (gri)
}

Config.Hearing = {
	HearRadius = 30, -- stud (~3 hücre)
	MovingSeconds = 0.4, -- bu kadar süredir hareket etmeyen tank sessiz
	Jitter = 2, -- konum sapması (stud): hileli istemci kesin konumu bilmesin
	Hz = 5,
}

-- Müzik (APM Music, Roblox'un lisanslı kütüphanesi). Menüde neşeli, maçta sinsi/gergin; sırayla döner.
Config.Music = {
	Volume = 0.4, -- temel ses (ayarlardaki Music ile çarpılır)
	FadeSeconds = 1.2,
	Menu = { "rbxassetid://1835450912", "rbxassetid://1842285773", "rbxassetid://1838941661" }, -- Crazy Games, The Cactus Kid, Jolly Pranks
	Match = {}, -- maçta müzik YOK (sahibin isteği, 2026-10-24): tank sesleri duyulsun; menü müziği maç başlayınca kısılarak biter.
}

-- Ayarlar (kayıtta data.Settings). Değer aralıkları sunucuda da denetlenir.
Config.Settings = {
	Music = { Min = 0, Max = 1, Step = 0.1 },
	Sfx = { Min = 0, Max = 1, Step = 0.1 },
	ButtonSize = { Min = 0.8, Max = 1.4, Step = 0.1 }, -- telefonda FIRE ve joystick boyutu
}

-- Sıralama panoları (OrderedDataStore). Botlar hiç yazılmaz.
Config.Leaderboards = {
	Size = 50,
	RefreshSeconds = 60,
}

-- Maç kuralları (sahibin kararları; sayılar ayarlanabilir)
-- GERÇEK ZAMANLI, TURSUZ (sahibin kararı, 2026-10-24; gizli faz/hesaplaşma ve sonra denenen tur sistemi kalktı):
--   herkes HER ZAMAN görünmez; ateş eden FreezeSeconds donar ve o süre herkese görünür, sonra yine hareket eder.
--   Vurulan elenir, maç kesintisiz sürer; tek tank kalınca biter. Alan sadece süreyle küçülür (Config.Zone).
Config.Match = {
	PlayersPerMatch = 4,
	LobbyCountdownSeconds = 5,
	IntroSeconds = 4, -- doğduktan sonra "Get ready" (hareket yok)
	-- 3 CAN (sahibin kararı, 2026-11-10: maçlar çok hızlı bitiyordu): vurulan 1 can kaybeder, kimsenin bilmediği uzak bir
	-- hücreye ışınlanır ve RespawnShieldSeconds vurulamaz; son canında vurulan elenir
	Lives = 3,
	RespawnShieldSeconds = 2,
	RelocateTopFraction = 0.2, -- ışınlanma: rakiplere en uzak hücrelerin bu kadarından rastgele biri
	ShieldBlinkSeconds = 1.5, -- kalkanlı tank herkese görünür; kalkanın son bu kadar saniyesinde yanıp söner, sonra görünmez olur
	WreckSeconds = 8, -- vurulan tankın enkazı vurulduğu yerde bu kadar kalır (herkes görür, sonra söner)
	FreezeSeconds = 0.6, -- ateş eden bu kadar donar ve herkese görünür (aynı zamanda ateş bekleme süresi; 1.5 idi: seri ateş)
	-- AŞIRI ISINMA (sahibin kararı, 2026-11-10): her atış 1 ısı; ısı HeatCoolSeconds'ta 1 azalır. Isı OverheatShots'a varırsa
	-- tank bozulur: StunSeconds boyunca hareket ve ateş yok, duman çıkarır ve herkese görünür. Güvenli tempo: HeatCoolSeconds'ta 1 atış.
	-- daha hızlı ısınır (sahibin isteği, 2026-11-18; 4 / 1.6 idi): sürekli ateşte 4. atışta bozulur.
	OverheatShots = 3,
	HeatCoolSeconds = 2.4,
	StunSeconds = 3,
	FadeSeconds = 0.5, -- donma bitince bu kadar sürede saydamlaşıp kaybolur; bu sırada hareket edebilir ve konumu herkese gider (sahibin isteği, 2026-10-24)
	-- Kendi tankımız (sadece kendi ekranımızda, sahibin isteği 2026-10-24): hep yarı saydam ("görünmezsin" hissi), ateş edince tam görünür,
	-- donma bitince OwnFadeSeconds içinde yavaşça OwnTransparency'ye döner
	OwnTransparency = 0.55,
	OwnFadeSeconds = 1.5,
	OutPanelDelaySeconds = 1.5, -- elenenin maç sonu paneli patlamadan bu kadar sonra açılır
	FinaleSeconds = 2, -- son rakip vurulunca maç sonu ekranından önce bekleme: takip kamerasında patlama görünsün (sahibin isteği, 2026-10-24)
	EndedSeconds = 8, -- maç sonu ekranı, sonra yeni maç
	MaxMatchSeconds = 480, -- sonsuz maç koruması: bu süreden sonra kalanlar berabere 1.
	BulletSpeed = 110, -- stud/sn (sadece görsel; isabet ateş anında hesaplanır)
	MaxShotDistance = 250,
}

-- Alan kapanması (sahibin kararı, 2026-10-24: SADECE süreyle). Kapanan halka sayısı haritanın boyutundan (MazeGrid.maxRings; ortada 3x3 kalır).
-- Savaş başladıktan CloseAfterSeconds sonra dış halka kapanır, sonra her CloseEverySeconds'ta bir halka daha.
-- Her kapanmadan WarningSeconds önce uyarı.
Config.Zone = {
	CloseAfterSeconds = 30, -- 3 canla maçlar uzadı: alan daha geç ve yavaş kapanır (20/15 idi)
	CloseEverySeconds = 25,
	WarningSeconds = 3,
}

-- Güç kutuları (sahibin tasarımı, 2026-10-22; 2026-10-24: süreler SANİYE). Alan tanka 4 güçten biri TAMAMEN rastgele (eşit şans) gelir.
-- Durations: saniye. Triple süreli değil: bir kez (sonraki atışta) kullanılır.
-- Kutu alınınca HERKES görür (ses + yazı + alınan yerde ışık): alanın konumu ele verilir.
Config.PowerUps = {
	Enabled = true,
	Kinds = { "Speed", "Barrier", "Triple", "Ricochet" },
	Durations = { Speed = 10, Barrier = 10, Ricochet = 10 },
	SpeedMultiplier = 1.4, -- Speed: ileri/geri hız çarpanı (dönüş aynı)
	TripleSpreadDegrees = 12, -- Triple: ortadaki merminin iki yanına bu açıyla birer mermi
	-- Barrier: süresince kalkana İLK varan mermiyi durdurur ve kırılır (sahibin kararı); mermi kalkanda biter, arkadaki tanka geçmez
	RicochetBounces = 2, -- Ricochet: mermi duvardan bu kadar seker; atan tanka ZARAR VERMEZ (sahibin isteği)
	FirstAfterSeconds = 5, -- savaş başladıktan bu kadar sonra ilk kutu
	SpawnEverySeconds = 12, -- sonra bu aralıkla birer kutu
	MaxActive = 3, -- labirentte en çok bu kadar kutu kalır; doluysa en eskisi kalkar, yenisi yine çıkar
	MinTankDistanceCells = 2, -- kutu hiçbir tankın bu kadar hücre yakınına çıkmaz
	PickupRadius = 3.5, -- tank merkezinin kutuya bu kadar yaklaşması yeter (stud)
	BotCrateBonus = 7, -- botun hedef hücre puanına kutulu hücre için eklenen değer
}

-- Tank
Config.Tank = {
	Speed = 14, -- stud/sn
	ReverseFactor = 0.6,
	TurnSpeed = 2.4, -- radyan/sn (~140°/sn)
	CollideRadius = 2.7, -- duvar çarpışması
	HitRadius = 3.4, -- mermi isabeti (2.6 idi; sahibin isteği 2026-10-24: tutturmak zordu, koridorda biraz kaçan atış da vurur)
}

-- Harita oylaması (sahibin kararı, 2026-10-22: oyuncular oylar). Maç bulununca gerçek oyunculara VoteOptions harita sunulur;
-- herkes oy verince ya da VoteSeconds dolunca en çok oy alan kazanır (eşitlikte ve hiç oy yoksa rastgele). Botlar oy vermez.
-- Bir önceki maçın haritası seçenekte olmaz (harita sayısı yetiyorsa).
Config.MapVote = {
	VoteSeconds = 8,
	VoteOptions = 3,
	ResultSeconds = 1.8, -- kazanan gösterilir, sonra maç kurulur
}

-- Labirent
Config.Maze = {
	MapId = "ConcreteMaze", -- varsayılan (menü arka planı, oylama yoksa)
	CellSize = 10,
	WallHeight = 9, -- tankı tamamen saklar (tank ~4 stud)
	ShrinkRiseSeconds = 1.2,
}

-- Ağ
Config.Net = {
	MoveSendHz = 15,
	MoveTolerance = 1.35, -- izin verilen hız/dönüş payı (gecikme için)
	MoveSlackSeconds = 0.15,
	PushSlideSeconds = 0.35, -- halka kapanınca itilen tank yeni yerine bu sürede kayar; sunucu bu sürede eski konumlu hareketleri yok sayar
	InputPerSecond = 40, -- remote hız sınırı (jeton kovası)
	SpectatorHz = 6, -- elenen oyunculara (izleyen) rakip konumu gönderme sıklığı
}

-- Eşleşme
Config.Matchmaking = {
	BotFillSeconds = 15, -- maç aramasından bu kadar sonra eksik yerler botla dolar
	-- Sunucular arası eşleşme (MemoryStore kuyruğu + aynı place'in özel sunucusu). Studio'da ya da hata olursa tek sunucu yedeği.
	CrossServer = true,
	RatingWindowStart = 150, -- başta puan farkı en çok bu kadar olan oyuncular eşleşir
	RatingWindowPerSecond = 25, -- bekledikçe aralık genişler
	RatingWindowMax = 1500,
	QueueTtlSeconds = 120, -- kuyruk kaydı (arayan tazeler)
	AssignTtlSeconds = 60, -- maç ataması
	LeaderTtlSeconds = 8, -- eşleştirmeyi yapan lider sunucunun kilidi
	PollSeconds = 1,
	HostWaitSeconds = 15, -- maç sunucusu beklenen oyuncuları en çok bu kadar bekler, gelmeyenin yerine bot girer
	ReturnTries = 3, -- maç sonunda lobiye ışınlama denemesi
}

-- Botlar (sunucuda çalışır; gerçek oyuncu gibi görünür, sıralamaya girmez)
-- Seviye: oyuncunun son HistorySize maçındaki kazanma oranı %50'nin üstündeyse her maçtan sonra 1 artar, altındaysa 1 azalır.
-- Bot bilgisi: rakipleri SADECE herkesin gördüğü yerden bilir (doğma noktası, son hesaplaşma konumu); canlı konumu bilmez.
Config.Bots = {
	HistorySize = 10,
	StartLevel = 1,
	MaxLevel = 5,
	PlanSeconds = 6, -- bir planda en çok bu kadar saniyelik yol
	Levels = {
		-- Gerçek zamanlı (2026-10-24). Bot rakipleri SADECE herkese açık bilgiden bilir (Match.lastSeen: ateş, kutu alma, ilk turda doğma).
		-- Reaction: duyduğu atışa / yeni bilgiye tepki gecikmesi (sn); AimErrorDegrees: nişan sapması; PredictionError: tahmin sapması (stud)
		-- HideWeight: saklanmaya verilen önem (0-1); Randomness: hedef hücre seçimindeki rastgelelik; MoveBudget: kullanılan yol bütçesi
		-- FireDelay: nişanlıyken ateşten önce bekleme (sn, rastgele 0.5x-1.5x); WaitSeconds: hedef yokken pusuda bekleme (sn)
		-- BlindFireChance: hedef yokken uzun koridora körlemesine ateş olasılığı (kendini ele verir)
		{ Reaction = 2.2, AimErrorDegrees = 16, PredictionError = 14, HideWeight = 0.1, Randomness = 6, MoveBudget = 0.5, FireDelay = 2.0, WaitSeconds = 3, BlindFireChance = 0.5 },
		{ Reaction = 1.6, AimErrorDegrees = 10, PredictionError = 10, HideWeight = 0.35, Randomness = 4, MoveBudget = 0.65, FireDelay = 1.5, WaitSeconds = 4, BlindFireChance = 0.35 },
		{ Reaction = 1.1, AimErrorDegrees = 6, PredictionError = 7, HideWeight = 0.6, Randomness = 2.5, MoveBudget = 0.8, FireDelay = 1.0, WaitSeconds = 5, BlindFireChance = 0.2 },
		{ Reaction = 0.7, AimErrorDegrees = 3, PredictionError = 4, HideWeight = 0.8, Randomness = 1.5, MoveBudget = 0.9, FireDelay = 0.7, WaitSeconds = 6, BlindFireChance = 0.1 },
		{ Reaction = 0.4, AimErrorDegrees = 1.5, PredictionError = 2, HideWeight = 1, Randomness = 0.8, MoveBudget = 1, FireDelay = 0.4, WaitSeconds = 7, BlindFireChance = 0.05 },
	},
}

return Config
