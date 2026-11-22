-- Yükleme ekranı başlatıcısı (ReplicatedFirst). Adım 0: Roblox'un varsayılan ekranını kaldırır, oyun yüklenince kendi ekranını kapatır.
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
ReplicatedFirst:RemoveDefaultLoadingScreen()

local gui = Instance.new("ScreenGui")
gui.Name = "LoadingGui"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(120, 190, 255)
backdrop.Parent = gui

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.5)
label.Size = UDim2.fromOffset(400, 60)
label.BackgroundTransparency = 1
label.Font = Enum.Font.FredokaOne
label.TextSize = 40
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.Text = "Loading..."
label.Parent = backdrop

local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Parent = label

gui.Parent = player:WaitForChild("PlayerGui")
if not game:IsLoaded() then
	game.Loaded:Wait()
end
gui:Destroy()
