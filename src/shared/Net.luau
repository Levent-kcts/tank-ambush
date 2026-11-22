-- Ağ adları (sunucu ve istemci aynı adları kullanır)
local Net = {}

Net.FolderName = "Remotes"
Net.MatchEvent = "MatchEvent" -- sunucu -> istemci: (tür, veri)
Net.TankInput = "TankInput" -- istemci -> sunucu: ("Move", x, z, h) | ("Fire")
Net.LobbyInput = "LobbyInput" -- istemci -> sunucu: ("Play") | ("Cancel") | ("Vote", mapId)
Net.ShopRequest = "ShopRequest" -- RemoteFunction: ("Equip" | "BuyCoins", skinId) | ("OpenCrate") -> { ok, error?, result? }
Net.DevCommand = "DevCommand" -- RemoteEvent (sadece Studio + DevTools): ("AddCoins") | ("ResetSkins")
Net.SetSetting = "SetSetting" -- RemoteEvent: (ad, değer) Music | Sfx | ButtonSize
Net.GetLeaderboard = "GetLeaderboard" -- RemoteFunction: ("season" | "alltime") -> { ok, entries }

return Net
