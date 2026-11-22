-- Elle tasarlanmış sabit labirentler (rastgele üretim YOK). Yeni harita: buraya bir giriş ekle.
-- Rows: satır dizgileri (kuzeyden güneye). '#' duvar, '.' zemin, 'S' doğma noktası (zemin).
-- Preview: harita oylamasında kartta görünen fotoğraf (yoksa ızgaradan küçük resim çizilir).
-- OpenAtStep: [küçülme adımı] = { {sütun, satır} } o adımda yere inen (açılan) duvarlar. Son alan engelsiz kalsın diye.
-- Her satır aynı uzunlukta olmalı; dış kenar tamamen duvar olmalı. Adil olsun diye haritalar simetrik çizilir.
-- Boyut haritadan haritaya değişir (kare, tek sayı): kapanan halka sayısı boyuttan gelir (MazeGrid.maxRings), ortada 3x3 kalır.
local Maps = {}

Maps.ConcreteMaze = {
	Name = "Concrete Maze",
	Preview = "rbxassetid://109384561000302", -- oylama kartı fotoğrafı (çapraz, hafif uzaktan; assets/icons/maps)
	Rows = {
		"#############",
		"#S....#....S#",
		"#.##.....##.#",
		"#.#..#.#..#.#",
		"#...##.##...#",
		"##.#.....#.##",
		"#.....#.....#",
		"##.#.....#.##",
		"#...##.##...#",
		"#.#..#.#..#.#",
		"#.##.....##.#",
		"#S....#....S#",
		"#############",
	},
	-- Son adımda (4) ortadaki kutu iner: son alan tam 3x3 = 9 kare (sahibin isteği)
	OpenAtStep = { [4] = { { 7, 7 } } },
	Palette = {
		Wall = Color3.fromRGB(184, 174, 160), -- yumuşak sıcak beton
		WallTop = Color3.fromRGB(228, 222, 210),
		Floor = Color3.fromRGB(150, 176, 204), -- yumuşak mavi-gri
		ClosingWall = Color3.fromRGB(240, 170, 120), -- kapanan halka (uyarı tonu)
	},
}

-- Oyuncak odası (sahibin seçtiği tema, 2026-10-22): EN BÜYÜK harita (17x17). Renkli oyuncak blokları (üstte tırtıklar), halı zemin
Maps.ToyRoom = {
	Name = "Toy Room",
	Preview = "rbxassetid://84226895219994", -- oylama kartı fotoğrafı (çapraz, hafif uzaktan; assets/icons/maps)
	Rows = {
		"#################",
		"#S...#.....#...S#",
		"#.##...#.#...##.#",
		"#.##.#.#.#.#.##.#",
		"#....#.....#....#",
		"#.##...###...##.#",
		"#...#.#...#.#...#",
		"##.#.........#.##",
		"#...#.#.#.#.#...#",
		"##.#.........#.##",
		"#...#.#...#.#...#",
		"#.##...###...##.#",
		"#....#.....#....#",
		"#.##.#.#.#.#.##.#",
		"#.##...#.#...##.#",
		"#S...#.....#...S#",
		"#################",
	},
	OpenAtStep = { [6] = { { 9, 9 } } }, -- 17x17: 6 halka kapanır, son adımda merkez kutu iner (3x3)
	Palette = {
		WallColors = { Color3.fromRGB(235, 80, 70), Color3.fromRGB(70, 140, 235), Color3.fromRGB(250, 200, 50), Color3.fromRGB(90, 190, 90) },
		Wall = Color3.fromRGB(235, 80, 70),
		WallTop = Color3.fromRGB(235, 80, 70),
		Floor = Color3.fromRGB(215, 190, 150), -- sıcak bej halı (mavi bloklar zeminle karışmasın)
		FloorMaterial = "Fabric",
		ClosingWall = Color3.fromRGB(240, 170, 120),
		Decor = "Studs", -- blok üstünde oyuncak tırtıkları
	},
}

-- Kar kalesi: EN KÜÇÜK harita (11x11, hızlı maç). Buz mavisi duvarlar, kalın kar kapakları
Maps.SnowFort = {
	Name = "Snow Fort",
	Preview = "rbxassetid://94703554213398", -- oylama kartı fotoğrafı (çapraz, hafif uzaktan; assets/icons/maps)
	Rows = {
		"###########",
		"#S.......S#",
		"#.##.#.##.#",
		"#.#.....#.#",
		"#..#...#..#",
		"#.#..#..#.#",
		"#..#...#..#",
		"#.#.....#.#",
		"#.##.#.##.#",
		"#S.......S#",
		"###########",
	},
	OpenAtStep = { [3] = { { 6, 6 } } }, -- 11x11: 3 halka kapanır, son adımda merkez kutu iner (3x3)
	Palette = {
		Wall = Color3.fromRGB(120, 172, 222), -- buz mavisi (beyaz zeminden ayrışsın)
		WallTop = Color3.fromRGB(250, 252, 255), -- kar
		CapHeight = 1.4, -- kalın kar kapağı
		Floor = Color3.fromRGB(214, 226, 240), -- gölgeli kar (beyaz kapaklardan ayrışsın; Snow malzemesi maviye kaçıyordu)
		ClosingWall = Color3.fromRGB(240, 170, 120),
	},
}

-- Şeker diyarı: orta-büyük harita (15x15). Pastel bloklar, taşan kapaklar, krema zemin
Maps.CandyLand = {
	Name = "Candy Land",
	Preview = "rbxassetid://121396576962838", -- oylama kartı fotoğrafı (çapraz, hafif uzaktan; assets/icons/maps)
	Rows = {
		"###############",
		"#S..#.....#..S#",
		"#.#...#.#...#.#",
		"#...#.....#...#",
		"#.#...###...#.#",
		"#...#.....#...#",
		"##.#.#...#.#.##",
		"#..#...#...#..#",
		"##.#.#...#.#.##",
		"#...#.....#...#",
		"#.#...###...#.#",
		"#...#.....#...#",
		"#.#...#.#...#.#",
		"#S..#.....#..S#",
		"###############",
	},
	OpenAtStep = { [5] = { { 8, 8 } } }, -- 15x15: 5 halka kapanır, son adımda merkez kutu iner (3x3)
	Palette = {
		-- canlı pasteller; kapak duvarla aynı renk ve taşar (şekerleme/krema görünümü), zemin krema
		WallColors = { Color3.fromRGB(255, 130, 180), Color3.fromRGB(90, 210, 170), Color3.fromRGB(170, 130, 240), Color3.fromRGB(250, 205, 80) },
		Wall = Color3.fromRGB(255, 130, 180),
		WallTop = Color3.fromRGB(255, 130, 180),
		CapOverhang = 0.8,
		Floor = Color3.fromRGB(255, 238, 222),
		ClosingWall = Color3.fromRGB(240, 170, 120),
	},
}

Maps.Order = { "ConcreteMaze", "ToyRoom", "SnowFort", "CandyLand" }

return Maps
