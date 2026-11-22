-- Ekran akışı: Menü (garaj) -> PLAY -> Searching... -> Maç -> Maç sonu (PLAY AGAIN / MENU).
-- Maçın kendisi MatchClient'ta; burası sadece hangi ekranın görüneceğini ve arama isteklerini yönetir.
-- Maç sunucusunda (ServerMode = "MatchHost") menü yoktur: "Joining match..." yazar; maç sonu düğmeleri lobiye döndürür.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local MatchClient = require(script.Parent.MatchClient)
local MenuUi = require(script.Parent.MenuUi)
local EndScreen = require(script.Parent.EndScreen)
local LevelUpPopup = require(script.Parent.LevelUpPopup)
local MenuPanels = require(script.Parent.MenuPanels)
local ShopUi = require(script.Parent.ShopUi)
local DevPanel = require(script.Parent.DevPanel)
local UIKit = require(script.Parent.UIKit)
local Sfx = require(script.Parent.Sfx)
local MusicPlayer = require(script.Parent.MusicPlayer)
local Hud = require(script.Parent.Hud)
local Garage = require(script.Parent.Garage)
local CameraRig = require(script.Parent.CameraRig)

local App = {}

local lobbyInput: RemoteEvent
local inMenu = true
local statusGui: ScreenGui
local statusLabel: TextLabel

local function isHost(): boolean
	return workspace:GetAttribute("ServerMode") == "MatchHost"
end

-- Maç sunucusunda üstte durum yazısı ("Joining match...", "Returning to lobby...")
local function setStatus(text: string)
	statusLabel.Text = text
	statusGui.Enabled = text ~= ""
end

local function goMenu()
	inMenu = true
	MatchClient.leaveMatch()
	EndScreen.hide()
	MenuUi.setVisible(true)
	MenuUi.refresh()
	MusicPlayer.setMode("Menu")
	CameraRig.setGarage(Garage.cameraCFrame())
	CameraRig.setMode("Garage")
end

local function play()
	if MenuUi.isSearching() then
		return
	end
	MenuUi.setSearching(workspace:GetServerTimeNow()) -- hemen göster; sunucu gerçek başlangıcı Search ile bildirir
	lobbyInput:FireServer("Play")
end

local function cancel()
	MenuUi.setSearching(nil)
	lobbyInput:FireServer("Cancel")
end

local function onSearch(payload)
	if payload.searching then
		MenuUi.setSearching(payload.since)
	else
		MenuUi.setSearching(nil)
	end
end

function App.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	Sfx.init()
	MusicPlayer.init()
	UIKit.onButtonClick = function()
		Sfx.play("Click", 0.05)
	end
	local remotes = ReplicatedStorage:WaitForChild(Net.FolderName)
	lobbyInput = remotes:WaitForChild(Net.LobbyInput)
	local matchEvent = remotes:WaitForChild(Net.MatchEvent)

	MatchClient.start({
		onMatchStarted = function()
			inMenu = false
			setStatus("")
			MusicPlayer.setMode("Match")
			MenuPanels.close()
			ShopUi.close()
			MenuUi.setVisible(false)
			MenuUi.setSearching(nil)
			EndScreen.hide()
		end,
		onMatchEnded = function(info)
			EndScreen.show(info)
		end,
	})
	Garage.init()
	MenuUi.init(playerGui, {
		onPlay = play,
		onCancel = cancel,
		onFeature = function(name)
			MenuPanels.close()
			ShopUi.close()
			if not ShopUi.open(name) and not MenuPanels.open(name) then
				MenuUi.toast(`{name}: coming soon!`)
			end
		end,
	})
	MenuPanels.init(playerGui)
	LevelUpPopup.init(playerGui)
	ShopUi.init(playerGui)
	task.spawn(DevPanel.init, playerGui) -- sadece Studio; remote beklerken akışı durdurmasın
	-- Garajdaki tank kuşanılı skin'leri gösterir
	local function syncGarage()
		local ok, equipped = pcall(function()
			return HttpService:JSONDecode(Players.LocalPlayer:GetAttribute("Equipped") or "{}")
		end)
		Garage.setEquipped(if ok and type(equipped) == "table" then equipped else {})
	end
	Players.LocalPlayer:GetAttributeChangedSignal("Equipped"):Connect(syncGarage)
	syncGarage()
	-- Ayarlardaki düğme boyutu FIRE'a uygulanır
	local function syncSettings()
		local ok, settings = pcall(function()
			return HttpService:JSONDecode(Players.LocalPlayer:GetAttribute("Settings") or "{}")
		end)
		local scale = if ok and type(settings) == "table" and type(settings.ButtonSize) == "number" then settings.ButtonSize else 1
		Hud.setButtonScale(scale)
	end
	Players.LocalPlayer:GetAttributeChangedSignal("Settings"):Connect(syncSettings)
	syncSettings()
	statusGui = Instance.new("ScreenGui")
	statusGui.Name = "Status"
	statusGui.ResetOnSpawn = false
	statusGui.Enabled = false
	statusLabel = UIKit.label("Text", UDim2.fromOffset(600, 50), UDim2.new(0.5, 0, 0, 60), 40, statusGui)
	UIKit.autoScale(statusGui)
	statusGui.Parent = playerGui

	EndScreen.init(playerGui, {
		onPlayAgain = function()
			if isHost() then
				EndScreen.hide()
				setStatus("Returning to lobby...")
				lobbyInput:FireServer("Play") -- lobide arama kendiliğinden başlar
				return
			end
			goMenu()
			play()
		end,
		onMenu = function()
			if isHost() then
				EndScreen.hide()
				setStatus("Returning to lobby...")
				lobbyInput:FireServer("Menu")
				return
			end
			lobbyInput:FireServer("Menu") -- erken elendiysen sunucu seni maçtan ayırır
			goMenu()
		end,
	})

	matchEvent.OnClientEvent:Connect(function(kind, payload)
		if kind == "Search" then
			onSearch(payload)
		elseif kind == "Rewards" then
			EndScreen.setRewards(payload)
			-- seviye atlandıysa kısa süre sonra ortada seviye ekranı (ödülüyle)
			task.delay(1.2, LevelUpPopup.show, payload)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		if inMenu then
			Garage.update(dt)
			MenuUi.update()
		end
	end)
	-- sunucu modunu bekle (sunucu açılışta yazar)
	local deadline = os.clock() + 5
	while workspace:GetAttribute("ServerMode") == nil and os.clock() < deadline do
		task.wait(0.1)
	end
	if isHost() then
		inMenu = false
		MenuUi.setVisible(false)
		CameraRig.setMode("Overview")
		setStatus("Joining match...")
	else
		goMenu()
		-- Maç sunucusundan PLAY AGAIN ile gelindiyse arama hemen başlar (canlı denemede sunucunun Search olayı
		-- istemci dinlemeden önce gidiyordu: arama başlamadı). Sunucu aynı oyuncuyu ikinci kez kuyruğa almaz.
		local ok, data = pcall(function()
			return TeleportService:GetLocalPlayerTeleportData()
		end)
		if ok and type(data) == "table" and data.autoPlay then
			play()
		end
	end
end

return App
