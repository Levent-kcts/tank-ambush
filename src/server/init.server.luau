-- Sunucu giriş noktası: modülleri sırayla başlatır.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayerData = require(script.PlayerData)
local MatchServer = require(script.MatchServer)
local ShopServer = require(script.ShopServer)
local DevTools = require(script.DevTools)

print(`[Server] {Config.GameName} v{Config.Version} started`)
PlayerData.start()
MatchServer.start()
ShopServer.start()
DevTools.start()
