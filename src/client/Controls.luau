-- Girdi: PC'de W/S ileri-geri, A/D dönüş (oklar da), Boşluk ateş. Telefonda sol sanal joystick (ATEŞ düğmesi Hud'da).
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Controls = {}

local stick = { active = false, input = nil, origin = nil, x = 0, y = 0 }
local STICK_RADIUS = 60

local function keyAxis(positive: { Enum.KeyCode }, negative: { Enum.KeyCode }): number
	local value = 0
	for _, key in positive do
		if UserInputService:IsKeyDown(key) then
			value += 1
			break
		end
	end
	for _, key in negative do
		if UserInputService:IsKeyDown(key) then
			value -= 1
			break
		end
	end
	return value
end

-- throttle (-1..1), turn (-1 sağ .. 1 sol)
function Controls.getInput(): (number, number)
	local throttle = keyAxis({ Enum.KeyCode.W, Enum.KeyCode.Up }, { Enum.KeyCode.S, Enum.KeyCode.Down })
	local turn = keyAxis({ Enum.KeyCode.A, Enum.KeyCode.Left }, { Enum.KeyCode.D, Enum.KeyCode.Right })
	if stick.active then
		throttle = math.clamp(-stick.y, -1, 1)
		turn = math.clamp(-stick.x, -1, 1)
	end
	local gamepad = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
	for index = 1, #gamepad do
		local state = gamepad[index]
		if state.KeyCode == Enum.KeyCode.Thumbstick1 and state.Position.Magnitude > 0.2 then
			throttle = math.clamp(state.Position.Y, -1, 1)
			turn = math.clamp(-state.Position.X, -1, 1)
		end
	end
	return throttle, turn
end

-- Telefon joystick'i: ekranın sol alt yarısında dokununca açılır
local function buildStick(gui: ScreenGui)
	local base = Instance.new("Frame")
	base.Name = "Joystick"
	base.AnchorPoint = Vector2.new(0.5, 0.5)
	base.Size = UDim2.fromOffset(STICK_RADIUS * 2, STICK_RADIUS * 2)
	base.Position = UDim2.new(0, 120, 1, -130)
	base.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	base.BackgroundTransparency = 0.6
	base.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = base
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(56, 56)
	knob.Position = UDim2.fromScale(0.5, 0.5)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BackgroundTransparency = 0.2
	knob.Parent = base
	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(1, 0)
	knobCorner.Parent = knob

	UserInputService.TouchStarted:Connect(function(touch, processed)
		if processed or stick.active then
			return
		end
		local camera = workspace.CurrentCamera
		if touch.Position.X > camera.ViewportSize.X * 0.5 then
			return
		end
		stick.active = true
		stick.input = touch
		stick.origin = Vector2.new(touch.Position.X, touch.Position.Y)
		base.Position = UDim2.fromOffset(touch.Position.X, touch.Position.Y)
	end)
	UserInputService.TouchMoved:Connect(function(touch)
		if not stick.active or touch ~= stick.input then
			return
		end
		local delta = Vector2.new(touch.Position.X, touch.Position.Y) - stick.origin
		if delta.Magnitude > STICK_RADIUS then
			delta = delta.Unit * STICK_RADIUS
		end
		stick.x, stick.y = delta.X / STICK_RADIUS, delta.Y / STICK_RADIUS
		knob.Position = UDim2.new(0.5, delta.X, 0.5, delta.Y)
	end)
	UserInputService.TouchEnded:Connect(function(touch)
		if touch ~= stick.input then
			return
		end
		stick.active, stick.input, stick.x, stick.y = false, nil, 0, 0
		knob.Position = UDim2.fromScale(0.5, 0.5)
		base.Position = UDim2.new(0, 120, 1, -130)
	end)
end

function Controls.init(gui: ScreenGui, onFire: () -> ())
	ContextActionService:BindAction("TankFire", function(_, state)
		if state == Enum.UserInputState.Begin then
			onFire()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Space, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonA)
	if UserInputService.TouchEnabled then
		buildStick(gui)
	end
end

return Controls
