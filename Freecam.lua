return function(G)
	local Camera = G.Camera
	local LocalPlayer = G.LocalPlayer
	local Maid = G.Maid
	local Runtime = G.Runtime
	local UserInputService = G.UserInputService
	local Vector3_zero = G.Vector3_zero
	local addToggle = G.addToggle
	local getCharacterRefs = G.getCharacterRefs
	local math_clamp = G.math_clamp
	local newMaid = G.newMaid
	local parentGui = G.parentGui
	local setToggle = G.setToggle

	local RENDER_KEY = "ZenraFreecamRender"
	local UI_NAME = "ZenraFreecamUi"
	local ACTION_NAMES = {
		"ZenraFreecamKeyboard",
		"ZenraFreecamMousePan",
		"ZenraFreecamMouseWheel",
		"ZenraFreecamGamepadButton",
		"ZenraFreecamGamepadTrigger",
		"ZenraFreecamGamepadThumbstick"
	}
	local CORE_GUIS = {"Backpack", "Chat", "Health", "PlayerList"}
	local NAV_GAIN = 64
	local PAN_GAIN = Vector2.new(0.75, 1) * 8
	local FOV_GAIN = 300
	local PITCH_LIMIT = math.rad(90)

	local ContextActionService = game:GetService("ContextActionService")
	local StarterGui = game:GetService("StarterGui")

	local Spring = {}
	Spring.__index = Spring

	function Spring.new(freq, pos)
		return setmetatable({f = freq, p = pos, v = pos * 0}, Spring)
	end

	function Spring:Update(dt, goal)
		local f = self.f * 2 * math.pi
		local offset = goal - self.p
		local decay = math.exp(-f * dt)
		local p1 = goal + (self.v * dt - offset * (f * dt + 1)) * decay
		local v1 = (f * dt * (offset * f - self.v) + self.v) * decay

		self.p = p1
		self.v = v1

		return p1
	end

	function Spring:Reset(pos)
		self.p = pos
		self.v = pos * 0
	end

	local Freecam = {
		Name = "Freecam",
		Active = false,
		Toggle = nil,
		State = {Speed = 50, GuiHidden = true},
		Pos = Vector3_zero,
		Rot = Vector2.new(),
		Fov = 70,
		NavSpeed = 1,
		Anchored = nil,
		Ui = nil,
		Saved = nil,
		SavedState = nil,
		Keys = {
			W = 0, A = 0, S = 0, D = 0, E = 0, Q = 0,
			U = 0, H = 0, J = 0, K = 0, I = 0, Y = 0,
			Up = 0, Down = 0
		},
		Dpad = {
			Up = 0, Down = 0, Left = 0, Right = 0,
			ZoomIn = 0, ZoomOut = 0
		},
		Pad = {
			ButtonX = 0, ButtonY = 0,
			ButtonL2 = 0, ButtonR2 = 0,
			Thumbstick1 = Vector2.new(),
			Thumbstick2 = Vector2.new()
		},
		Mouse = {
			Delta = Vector2.new(),
			Wheel = 0
		},
		VelSpring = Spring.new(1.5, Vector3.new()),
		PanSpring = Spring.new(1.0, Vector2.new()),
		FovSpring = Spring.new(4.0, 0),
		Maid = newMaid()
	}

	local function thumbstickCurve(x)
		local value = (math.abs(x) - 0.15) / 0.85
		local curved = (math.exp(2 * value) - 1) / (math.exp(2) - 1)

		return math.sign(x) * math_clamp(curved, 0, 1)
	end

	local function zeroTable(tbl)
		for key, value in pairs(tbl) do
			tbl[key] = value * 0
		end
	end

	function Freecam.ReadMove(dt)
		local keys, pad, dpad = Freecam.Keys, Freecam.Pad, Freecam.Dpad

		Freecam.NavSpeed = math_clamp(Freecam.NavSpeed + dt * (keys.Up - keys.Down) * 0.75, 0.01, 4)

		local gamepad = Vector3.new(
			thumbstickCurve(pad.Thumbstick1.X),
			thumbstickCurve(pad.ButtonR2) - thumbstickCurve(pad.ButtonL2),
			thumbstickCurve(-pad.Thumbstick1.Y)
		)

		local keyboard = Vector3.new(
			keys.D - keys.A + keys.K - keys.H + dpad.Right - dpad.Left,
			keys.E - keys.Q + keys.I - keys.Y,
			keys.S - keys.W + keys.J - keys.U + dpad.Down - dpad.Up
		)

		local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)

		return (gamepad + keyboard) * (Freecam.NavSpeed * (shift and 0.25 or 1))
	end

	function Freecam.ReadPan()
		local pad, mouse = Freecam.Pad, Freecam.Mouse

		local gamepad = Vector2.new(
			thumbstickCurve(pad.Thumbstick2.Y),
			thumbstickCurve(-pad.Thumbstick2.X)
		) * (math.pi / 8)

		local pointer = mouse.Delta * (math.pi / 64)
		mouse.Delta = Vector2.new()

		return gamepad + pointer
	end

	function Freecam.ReadFov()
		local pad, mouse, dpad = Freecam.Pad, Freecam.Mouse, Freecam.Dpad

		local gamepad = (pad.ButtonX - pad.ButtonY) * 0.25
		local buttons = (dpad.ZoomOut - dpad.ZoomIn) * 0.25
		local wheel = mouse.Wheel
		mouse.Wheel = 0

		return gamepad + buttons + wheel
	end

	function Freecam.Step(dt)
		local camera = workspace.CurrentCamera

		if not camera then
			return
		end

		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end

		local _, _, root = getCharacterRefs()

		if root and not root.Anchored then
			root.Anchored = true
			Freecam.Anchored = root
		end

		local vel = Freecam.VelSpring:Update(dt, Freecam.ReadMove(dt))
		local pan = Freecam.PanSpring:Update(dt, Freecam.ReadPan())
		local fov = Freecam.FovSpring:Update(dt, Freecam.ReadFov())

		local zoomFactor = math.sqrt(math.tan(math.rad(35)) / math.tan(math.rad(Freecam.Fov / 2)))

		Freecam.Fov = math_clamp(Freecam.Fov + fov * FOV_GAIN * (dt / zoomFactor), 1, 120)

		local rot = Freecam.Rot + pan * PAN_GAIN * (dt / zoomFactor)
		Freecam.Rot = Vector2.new(
			math_clamp(rot.X, -PITCH_LIMIT, PITCH_LIMIT),
			rot.Y % (2 * math.pi)
		)

		local gain = NAV_GAIN * (Freecam.State.Speed / 50)
		local cframe = CFrame.new(Freecam.Pos)
			* CFrame.fromOrientation(Freecam.Rot.X, Freecam.Rot.Y, 0)
			* CFrame.new(vel * gain * dt)

		Freecam.Pos = cframe.Position

		camera.CFrame = cframe
		camera.Focus = cframe
		camera.FieldOfView = Freecam.Fov
	end

	function Freecam.BindInput()
		local keys, pad, mouse = Freecam.Keys, Freecam.Pad, Freecam.Mouse
		local priority = Enum.ContextActionPriority.High.Value
		local sink = Enum.ContextActionResult.Sink

		local function keypress(_, state, input)
			keys[input.KeyCode.Name] = state == Enum.UserInputState.Begin and 1 or 0
			return sink
		end

		local function gamepadButton(_, state, input)
			pad[input.KeyCode.Name] = state == Enum.UserInputState.Begin and 1 or 0
			return sink
		end

		local function mousePan(_, _, input)
			local delta = input.Delta
			mouse.Delta = mouse.Delta + Vector2.new(-delta.Y, -delta.X)
			return sink
		end

		local function thumbstick(_, _, input)
			pad[input.KeyCode.Name] = input.Position
			return sink
		end

		local function trigger(_, _, input)
			pad[input.KeyCode.Name] = input.Position.Z
			return sink
		end

		local function mouseWheel(_, _, input)
			mouse.Wheel = -input.Position.Z
			return sink
		end

		ContextActionService:BindActionAtPriority(
			ACTION_NAMES[1], keypress, false, priority,
			Enum.KeyCode.W, Enum.KeyCode.U,
			Enum.KeyCode.A, Enum.KeyCode.H,
			Enum.KeyCode.S, Enum.KeyCode.J,
			Enum.KeyCode.D, Enum.KeyCode.K,
			Enum.KeyCode.E, Enum.KeyCode.I,
			Enum.KeyCode.Q, Enum.KeyCode.Y,
			Enum.KeyCode.Up, Enum.KeyCode.Down
		)

		ContextActionService:BindActionAtPriority(
			ACTION_NAMES[2], mousePan, false, priority,
			Enum.UserInputType.MouseMovement
		)

		ContextActionService:BindActionAtPriority(
			ACTION_NAMES[3], mouseWheel, false, priority,
			Enum.UserInputType.MouseWheel
		)

		ContextActionService:BindActionAtPriority(
			ACTION_NAMES[4], gamepadButton, false, priority,
			Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY
		)

		ContextActionService:BindActionAtPriority(
			ACTION_NAMES[5], trigger, false, priority,
			Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL2
		)

		ContextActionService:BindActionAtPriority(
			ACTION_NAMES[6], thumbstick, false, priority,
			Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2
		)
	end

	function Freecam.UnbindInput()
		for _, name in ipairs(ACTION_NAMES) do
			pcall(ContextActionService.UnbindAction, ContextActionService, name)
		end

		zeroTable(Freecam.Keys)
		zeroTable(Freecam.Dpad)
		zeroTable(Freecam.Pad)
		zeroTable(Freecam.Mouse)
		Freecam.NavSpeed = 1
	end

	function Freecam.SaveGuis()
		local saved = {Core = {}, Guis = {}}

		for _, name in ipairs(CORE_GUIS) do
			local ok, enabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType[name])
			saved.Core[name] = ok and enabled
		end

		local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")

		if playerGui then
			for _, gui in ipairs(playerGui:GetChildren()) do
				if gui:IsA("ScreenGui")
					and gui.Enabled
					and gui ~= Freecam.Ui
					and not string.find(gui.Name, "Zenra", 1, true) then
					table.insert(saved.Guis, gui)
				end
			end
		end

		Freecam.Saved = saved
	end

	function Freecam.ApplyGuis()
		local saved = Freecam.Saved

		if not saved then
			return
		end

		local hidden = Freecam.State.GuiHidden

		for name, enabled in pairs(saved.Core) do
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType[name], enabled and not hidden)
		end

		for _, gui in ipairs(saved.Guis) do
			if gui.Parent then
				gui.Enabled = not hidden and gui.Name ~= "TouchGui"
			end
		end
	end

	function Freecam.RestoreGuis()
		local saved = Freecam.Saved
		Freecam.Saved = nil

		if not saved then
			return
		end

		for name, enabled in pairs(saved.Core) do
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType[name], enabled)
		end

		for _, gui in ipairs(saved.Guis) do
			if gui.Parent then
				gui.Enabled = true
			end
		end
	end

	function Freecam.RefreshGuis()
		local saved = Freecam.Saved

		if not Freecam.Active or not saved then
			return
		end

		local known, guis = {}, {}

		for _, gui in ipairs(saved.Guis) do
			if gui.Parent then
				known[gui] = true
				guis[#guis + 1] = gui
			end
		end

		local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")

		if playerGui then
			for _, gui in ipairs(playerGui:GetChildren()) do
				if gui:IsA("ScreenGui")
					and gui.Enabled
					and gui ~= Freecam.Ui
					and not known[gui]
					and not string.find(gui.Name, "Zenra", 1, true) then
					guis[#guis + 1] = gui
				end
			end
		end

		saved.Guis = guis
		Freecam.ApplyGuis()
	end

	function Freecam.BuildTouchUi()
		local gui = Instance.new("ScreenGui")
		gui.Name = UI_NAME
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 998
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

		parentGui(gui)
		Freecam.Ui = gui
		Freecam.Maid:Give(gui)

		local held = {}

		local function container(position, size, anchor)
			local frame = Instance.new("Frame")
			frame.BackgroundTransparency = 1
			frame.AnchorPoint = anchor
			frame.Position = position
			frame.Size = size
			frame.Parent = gui

			return frame
		end

		local function makeButton(parent, text, position, size, key)
			local button = Instance.new("TextButton")
			button.AutoButtonColor = false
			button.BackgroundColor3 = Color3.fromRGB(150, 150, 150)
			button.BackgroundTransparency = 0.35
			button.BorderSizePixel = 0
			button.Font = Enum.Font.GothamBold
			button.Text = text
			button.TextColor3 = Color3.new(1, 1, 1)
			button.TextSize = 24
			button.Position = position
			button.Size = size
			button.Parent = parent

			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 4)
			corner.Parent = button

			if key then
				Freecam.Maid:Connect(button.InputBegan, function(input)
					local inputType = input.UserInputType

					if inputType == Enum.UserInputType.Touch or inputType == Enum.UserInputType.MouseButton1 then
						held[input] = key
						Freecam.Dpad[key] = 1
					end
				end)
			end

			return button
		end

		Freecam.Maid:Connect(UserInputService.InputEnded, function(input)
			local key = held[input]

			if key then
				held[input] = nil
				Freecam.Dpad[key] = 0
			end
		end)

		local pad = container(UDim2.new(0, 32, 1, -24), UDim2.fromOffset(148, 148), Vector2.new(0, 1))
		local buttonSize = UDim2.fromOffset(48, 48)

		makeButton(pad, "^", UDim2.fromOffset(50, 0), buttonSize, "Up")
		makeButton(pad, "<", UDim2.fromOffset(0, 50), buttonSize, "Left")
		makeButton(pad, ">", UDim2.fromOffset(100, 50), buttonSize, "Right")
		makeButton(pad, "v", UDim2.fromOffset(50, 100), buttonSize, "Down")

		local side = container(UDim2.new(1, -24, 1, -8), UDim2.fromOffset(88, 132), Vector2.new(1, 1))
		local zoomSize = UDim2.fromOffset(44, 44)

		makeButton(side, "+", UDim2.fromOffset(44, 0), zoomSize, "ZoomIn")
		makeButton(side, "-", UDim2.fromOffset(44, 48), zoomSize, "ZoomOut")

		local close = makeButton(side, "X", UDim2.fromOffset(6, 100), UDim2.fromOffset(32, 32), nil)
		close.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
		close.BackgroundTransparency = 0
		close.TextColor3 = Color3.fromRGB(140, 20, 20)

		local eye = makeButton(side, utf8.char(0x1F441), UDim2.fromOffset(50, 100), UDim2.fromOffset(38, 32), nil)
		eye.BackgroundTransparency = 1
		eye.TextSize = 22

		Freecam.Maid:Connect(close.Activated, function()
			Freecam.Stop()
		end)

		Freecam.Maid:Connect(eye.Activated, function()
			Freecam.State.GuiHidden = not Freecam.State.GuiHidden
			Freecam.ApplyGuis()
		end)
	end

	function Freecam.Start()
		if Freecam.Active then
			return true
		end

		local camera = workspace.CurrentCamera

		if not Runtime.Active or not camera then
			return false
		end

		Camera.Claim(Freecam.Name, Freecam.Stop)

		Freecam.Active = true
		Freecam.State.GuiHidden = true

		local pitch, yaw = camera.CFrame:ToOrientation()
		Freecam.Rot = Vector2.new(pitch, yaw)
		Freecam.Pos = camera.CFrame.Position
		Freecam.Fov = camera.FieldOfView
		Freecam.NavSpeed = 1

		Freecam.VelSpring:Reset(Vector3.new())
		Freecam.PanSpring:Reset(Vector2.new())
		Freecam.FovSpring:Reset(0)

		Freecam.SavedState = {
			Fov = camera.FieldOfView,
			MouseIcon = UserInputService.MouseIconEnabled,
			MouseBehavior = UserInputService.MouseBehavior
		}

		if UserInputService.TouchEnabled then
			Freecam.BuildTouchUi()
		end

		Freecam.SaveGuis()
		Freecam.ApplyGuis()

		local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")

		if playerGui then
			Freecam.Maid:Connect(playerGui.ChildAdded, function(child)
				if child:IsA("ScreenGui") then
					task.defer(Freecam.RefreshGuis)
				end
			end)
		end

		UserInputService.MouseIconEnabled = false

		pcall(function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end)

		Freecam.BindInput()

		Freecam.Maid:Connect(UserInputService.InputChanged, function(input, processed)
			if input.UserInputType == Enum.UserInputType.Touch and not processed then
				local delta = input.Delta
				Freecam.Mouse.Delta = Freecam.Mouse.Delta + Vector2.new(-delta.Y, -delta.X)
			end
		end)

		Freecam.Maid:BindRenderStep(
			RENDER_KEY,
			Enum.RenderPriority.Camera.Value + 1,
			Freecam.Step
		)

		return true
	end

	function Freecam.Stop()
		if not Freecam.Active then
			return
		end

		Freecam.Active = false
		Freecam.Maid:Clean()
		Freecam.UnbindInput()
		Freecam.RestoreGuis()
		Freecam.Ui = nil

		local state = Freecam.SavedState
		Freecam.SavedState = nil

		if state then
			UserInputService.MouseIconEnabled = state.MouseIcon

			pcall(function()
				UserInputService.MouseBehavior = state.MouseBehavior
			end)
		end

		local anchored = Freecam.Anchored
		Freecam.Anchored = nil

		if anchored and anchored.Parent then
			pcall(function()
				anchored.Anchored = false
			end)
		end

		local camera = workspace.CurrentCamera

		if camera and state then
			camera.FieldOfView = state.Fov
		end

		Camera.Release(Freecam.Name)
		setToggle(Freecam.Toggle, false)
		Camera.Restore()
	end

	function Freecam.Shutdown()
		pcall(Freecam.Stop)
	end

	function Freecam.BuildUi(section)
		Freecam.Toggle = addToggle(section, "Freecam", "Freecam_Enabled", function(value)
			if not value then
				Freecam.Stop()
				return
			end

			if not Freecam.Start() then
				setToggle(Freecam.Toggle, false)
			end
		end)
	end

	Runtime.OnShutdown(Freecam.Shutdown)

	G.Freecam = Freecam
end
