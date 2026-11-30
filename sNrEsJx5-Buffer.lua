-- ==========================================
-- Services
-- ==========================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")

local lp = Players.LocalPlayer

-- ==========================================
-- Namespaced State (CFRAME / RANDOM / HOOK / GLIDE)
-- ==========================================
local cframe = {
	isWalkspeedEnabled = false,
	isJumpPowerEnabled = false,
	isFlyEnabled = false,
	currentWalkSpeedValue = 16,
	currentJumpPowerValue = 50,
	flySpeed = 50,
}

local random = {
	isWalkspeedEnabled = false,
	isJumpPowerEnabled = false,
	currentWalkSpeedValue = 16,
	currentJumpPowerValue = 50,
	config = {
		walkVariation = 0.10,
		jumpVariation = 0.10,
		minInterval = 0.3,
		maxInterval = 0.8,
		useRandomization = true,
	}
}

local hookm = {
	isWalkspeedEnabled = false,
	isJumpPowerEnabled = false,
	currentWalkSpeedValue = 16,
	currentJumpPowerValue = 50,
}

--// [NEW] GLIDE / PHYSICS STATE (Plutonium method)
local glide = {
	isWalkspeedEnabled = false,
	isFlyEnabled = false,
	walkValue = 100,        -- Plutonium scale: 100 = 108 studs/s
	flySpeed = 45,
	walkConn = nil,
	flyConn = nil,
	gui = nil,
	up = false,
	down = false,
	flyToggle = nil,
}

local DEFAULT_WALKSPEED = 16
local DEFAULT_JUMPPOWER = 50

local hooks = {
	walkspeed = DEFAULT_WALKSPEED,
	jumppower = DEFAULT_JUMPPOWER,
}

-- ==========================================
-- Hook Metamethod Setup (ONE TIME, shared by all methods)
-- ==========================================
local old_index, old_newindex

if hookmetamethod and checkcaller then
	old_index = hookmetamethod(game, "__index", function(self, property)
		if not checkcaller() and self:IsA("Humanoid") and self:IsDescendantOf(lp.Character) and hooks[property:lower()] then
			return hooks[property:lower()]
		end
		return old_index(self, property)
	end)

	old_newindex = hookmetamethod(game, "__newindex", function(self, property, value)
		if not checkcaller() and self:IsA("Humanoid") and self:IsDescendantOf(lp.Character) and hooks[property:lower()] then
			return
		end
		return old_newindex(self, property, value)
	end)
end

-- ==========================================
-- Sync Hooks (priority: HOOK > RANDOM > CFRAME)
-- ==========================================
local function syncHooks()
	if hookm.isWalkspeedEnabled then
		hooks.walkspeed = hookm.currentWalkSpeedValue
	elseif random.isWalkspeedEnabled then
		-- left to the randomization loop
	elseif cframe.isWalkspeedEnabled then
		hooks.walkspeed = cframe.currentWalkSpeedValue
	else
		hooks.walkspeed = DEFAULT_WALKSPEED
	end
	if hookm.isJumpPowerEnabled then
		hooks.jumppower = hookm.currentJumpPowerValue
	elseif random.isJumpPowerEnabled then
		-- left to the randomization loop
	elseif cframe.isJumpPowerEnabled then
		hooks.jumppower = cframe.currentJumpPowerValue
	else
		hooks.jumppower = DEFAULT_JUMPPOWER
	end
end

-- ==========================================
-- CFrame Fly Logic
-- ==========================================
local flyConnection = nil

local function setupCFrameFly(char)
	if flyConnection then
		flyConnection:Disconnect()
		flyConnection = nil
	end

	local hrp = char:WaitForChild("HumanoidRootPart", 5)
	if not hrp then return end

	flyConnection = RunService.RenderStepped:Connect(function(dt)
		if not cframe.isFlyEnabled then return end

		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end

		hrp.Velocity = Vector3.new(0, 0, 0)

		local camCF = workspace.CurrentCamera.CFrame
		local moveVector = Vector3.new()

		if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveVector = moveVector + camCF.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveVector = moveVector - camCF.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveVector = moveVector - camCF.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveVector = moveVector + camCF.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveVector = moveVector + Vector3.new(0, 1, 0) end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveVector = moveVector - Vector3.new(0, 1, 0) end

		moveVector = Vector3.new(moveVector.X, moveVector.Y, moveVector.Z)
		if moveVector.Magnitude > 0 then
			moveVector = moveVector.Unit * cframe.flySpeed * dt
		end

		hrp.CFrame = hrp.CFrame + moveVector
	end)
end

-- ==========================================
-- CFrame Walkspeed Loop
-- ==========================================
local cfWalkConnection = nil

local function setupCFrameWalkspeed(char)
	if cfWalkConnection then
		cfWalkConnection:Disconnect()
		cfWalkConnection = nil
	end

	local hrp = char:WaitForChild("HumanoidRootPart", 5)
	if not hrp then return end

	cfWalkConnection = RunService.Heartbeat:Connect(function(dt)
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end

		if cframe.isWalkspeedEnabled and cframe.currentWalkSpeedValue > DEFAULT_WALKSPEED then
			local moveDir = hum.MoveDirection
			if moveDir.Magnitude > 0 and not hum.Sit and not hum.PlatformStand then
				local extraSpeed = cframe.currentWalkSpeedValue - DEFAULT_WALKSPEED
				local offset = moveDir * (extraSpeed * dt)
				hrp.CFrame = hrp.CFrame + Vector3.new(offset.X, 0, offset.Z)
			end
		end
	end)
end

-- ==========================================
-- [NEW] GLIDE / PHYSICS STATE (Plutonium method)
-- ==========================================
local setGlideFly -- forward declaration

local function destroyGlideFlyGui()
	if glide.gui then
		pcall(function() glide.gui:Destroy() end)
		glide.gui = nil
	end
	glide.up = false
	glide.down = false
end

local function createGlideFlyGui()
	destroyGlideFlyGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GlideFlyGui"
	gui.ResetOnSpawn = false
	gui.Parent = lp:WaitForChild("PlayerGui")
	glide.gui = gui

	local function makeButton(text, pos, color)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0, 65, 0, 65)
		b.Position = pos
		b.BackgroundColor3 = color or Color3.fromRGB(25, 25, 25)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = text
		b.TextScaled = true
		b.Font = Enum.Font.GothamBold
		b.Parent = gui
		Instance.new("UICorner", b).CornerRadius = UDim.new(1, 0)
		return b
	end

	makeButton("STOP", UDim2.new(1, -90, 1, -180), Color3.fromRGB(180, 0, 0)).MouseButton1Click:Connect(function()
		if glide.flyToggle then
			glide.flyToggle:Set(false)
		else
			setGlideFly(false)
		end
	end)

	local up = makeButton("▲", UDim2.new(1, -90, 1, -255))
	local down = makeButton("▼", UDim2.new(1, -90, 1, -105))
	up.MouseButton1Down:Connect(function() glide.up = true end)
	up.MouseButton1Up:Connect(function() glide.up = false end)
	down.MouseButton1Down:Connect(function() glide.down = true end)
	down.MouseButton1Up:Connect(function() glide.down = false end)
end

--// Glide WalkSpeed: Heartbeat + MoveDirection (WalkSpeed property stays 16 = stealth)
local function setupGlideWalk(char)
	if glide.walkConn then
		glide.walkConn:Disconnect()
		glide.walkConn = nil
	end
	local hrp = char:WaitForChild("HumanoidRootPart", 5)
	if not hrp then return end

	glide.walkConn = RunService.Heartbeat:Connect(function(dt)
		if not glide.isWalkspeedEnabled then return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end
		if hum.MoveDirection.Magnitude > 0 then
			hrp.CFrame = hrp.CFrame + hum.MoveDirection * (glide.walkValue / 100 * 108) * dt
		end
	end)
end

--// Glide Fly: Physics state + RenderStepped + camera follow + mobile buttons
setGlideFly = function(state)
	glide.isFlyEnabled = state
	if state then
		local char = lp.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
		end

		if glide.flyConn then glide.flyConn:Disconnect() end
		glide.flyConn = RunService.RenderStepped:Connect(function(dt)
			if not glide.isFlyEnabled then return end
			local c = lp.Character
			local hrp = c and c:FindFirstChild("HumanoidRootPart")
			local hu = c and c:FindFirstChildOfClass("Humanoid")
			if not hrp or not hu or hu.Health <= 0 then return end

			hrp.Velocity = Vector3.zero
			hrp.RotVelocity = Vector3.zero

			local move = hu.MoveDirection * (glide.flySpeed * dt)
			local vert = (glide.up and glide.flySpeed * dt or 0) - (glide.down and glide.flySpeed * dt or 0)
			local delta = move + Vector3.new(0, vert, 0)
			hrp.CFrame = hrp.CFrame + delta + Vector3.new(0, 0.05, 0)
			if delta.Magnitude > 0 then
				workspace.CurrentCamera.CFrame = workspace.CurrentCamera.CFrame + delta
			end
		end)

		createGlideFlyGui()
	else
		if glide.flyConn then glide.flyConn:Disconnect() glide.flyConn = nil end
		destroyGlideFlyGui()
		local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
		end
		glide.up = false
		glide.down = false
	end
end

--// Anti-ragdoll loop (active only while glide walk / fly is on)
task.spawn(function()
	while task.wait(0.1) do
		if glide.isWalkspeedEnabled or glide.isFlyEnabled then
			local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				pcall(function()
					hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
					hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
					if hum:GetState() == Enum.HumanoidStateType.Ragdoll
						or hum:GetState() == Enum.HumanoidStateType.FallingDown then
						hum:ChangeState(Enum.HumanoidStateType.GettingUp)
					end
				end)
			end
		end
	end
end)

-- ==========================================
-- Apply Functions - CFRAME
-- ==========================================
local function applyCFrameWalkSpeed()
	local char = lp.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	syncHooks()
	hum.WalkSpeed = DEFAULT_WALKSPEED
end

local function applyCFrameJumpPower()
	local char = lp.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	if cframe.isJumpPowerEnabled then
		hum.JumpPower = cframe.currentJumpPowerValue
		hum.UseJumpPower = true
		hooks.jumppower = cframe.currentJumpPowerValue
	else
		hum.JumpPower = DEFAULT_JUMPPOWER
		hum.UseJumpPower = false
		hooks.jumppower = DEFAULT_JUMPPOWER
	end
end

-- ==========================================
-- Apply Functions - RANDOMIZATION
-- ==========================================
local function getRandomizedValue(baseValue, variationPercent)
	if not random.config.useRandomization then
		return baseValue
	end
	local variation = baseValue * variationPercent
	local minVal = baseValue - variation
	local maxVal = baseValue + variation
	return math.random(minVal * 10, maxVal * 10) / 10
end

local function applyRandomWalkSpeed()
	local char = lp.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	if random.isWalkspeedEnabled then
		if random.currentWalkSpeedValue > DEFAULT_WALKSPEED then
			local finalSpeed = getRandomizedValue(random.currentWalkSpeedValue, random.config.walkVariation)
			hum.WalkSpeed = finalSpeed
			hooks.walkspeed = finalSpeed
		else
			hum.WalkSpeed = DEFAULT_WALKSPEED
			hooks.walkspeed = DEFAULT_WALKSPEED
		end
	else
		hum.WalkSpeed = DEFAULT_WALKSPEED
		hooks.walkspeed = DEFAULT_WALKSPEED
	end
end

local function applyRandomJumpPower()
	local char = lp.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	if random.isJumpPowerEnabled then
		if random.currentJumpPowerValue > DEFAULT_JUMPPOWER then
			local finalPower = getRandomizedValue(random.currentJumpPowerValue, random.config.jumpVariation)
			hum.JumpPower = finalPower
			hum.UseJumpPower = true
			hooks.jumppower = finalPower
		else
			hum.JumpPower = DEFAULT_JUMPPOWER
			hum.UseJumpPower = true
			hooks.jumppower = DEFAULT_JUMPPOWER
		end
	else
		hum.JumpPower = DEFAULT_JUMPPOWER
		hum.UseJumpPower = false
		hooks.jumppower = DEFAULT_JUMPPOWER
	end
end

-- ==========================================
-- Apply Functions - HOOK METAMETHOD
-- ==========================================
local function applyHookWalkSpeed()
	local char = lp.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	if hookm.isWalkspeedEnabled then
		hooks.walkspeed = hookm.currentWalkSpeedValue
		hum.WalkSpeed = hookm.currentWalkSpeedValue
	else
		hooks.walkspeed = DEFAULT_WALKSPEED
		hum.WalkSpeed = DEFAULT_WALKSPEED
	end
end

local function applyHookJumpPower()
	local char = lp.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	if hookm.isJumpPowerEnabled then
		hooks.jumppower = hookm.currentJumpPowerValue
		hum.JumpPower = hookm.currentJumpPowerValue
		hum.UseJumpPower = true
	else
		hooks.jumppower = DEFAULT_JUMPPOWER
		hum.JumpPower = DEFAULT_JUMPPOWER
		hum.UseJumpPower = false
	end
end

-- ==========================================
-- Randomization Loop
-- ==========================================
local lastWalkApplyTime = 0
local lastJumpApplyTime = 0
local nextWalkInterval = math.random(random.config.minInterval * 10, random.config.maxInterval * 10) / 10
local nextJumpInterval = math.random(random.config.minInterval * 10, random.config.maxInterval * 10) / 10

RunService.Heartbeat:Connect(function()
	local now = tick()

	if random.isWalkspeedEnabled and random.currentWalkSpeedValue > DEFAULT_WALKSPEED then
		if now - lastWalkApplyTime >= nextWalkInterval then
			applyRandomWalkSpeed()
			lastWalkApplyTime = now
			nextWalkInterval = math.random(random.config.minInterval * 10, random.config.maxInterval * 10) / 10
		end
	end

	if random.isJumpPowerEnabled and random.currentJumpPowerValue > DEFAULT_JUMPPOWER then
		if now - lastJumpApplyTime >= nextJumpInterval then
			applyRandomJumpPower()
			lastJumpApplyTime = now
			nextJumpInterval = math.random(random.config.minInterval * 10, random.config.maxInterval * 10) / 10
		end
	end
end)

-- ==========================================
-- CLEANUP & REJOIN FUNCTION
-- ==========================================
local isCleaning = false

local function cleanupAndRejoin()
	if isCleaning then return end
	isCleaning = true

	pcall(function()
		if lp and lp.Character then
			local hum = lp.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.WalkSpeed = DEFAULT_WALKSPEED
				hum.JumpPower = DEFAULT_JUMPPOWER
				hum.UseJumpPower = false
				pcall(function()
					hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
					hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
					hum:ChangeState(Enum.HumanoidStateType.GettingUp)
				end)
			end
		end

		hooks.walkspeed = DEFAULT_WALKSPEED
		hooks.jumppower = DEFAULT_JUMPPOWER

		if cfWalkConnection then cfWalkConnection:Disconnect() cfWalkConnection = nil end
		if flyConnection then flyConnection:Disconnect() flyConnection = nil end

		--// [NEW] glide cleanup
		glide.isWalkspeedEnabled = false
		glide.isFlyEnabled = false
		if glide.walkConn then glide.walkConn:Disconnect() glide.walkConn = nil end
		if glide.flyConn then glide.flyConn:Disconnect() glide.flyConn = nil end
		destroyGlideFlyGui()

		task.wait(0.3)
		TeleportService:Teleport(game.PlaceId, lp)
	end)
end

-- ==========================================
-- DETECTION: Script Close/Delete
-- ==========================================
pcall(function()
	if script then
		script.AncestryChanged:Connect(function(child, parent)
			if child == script and parent == nil then
				cleanupAndRejoin()
			end
		end)
	end
end)

pcall(function()
	if script and script.Destroying then
		script.Destroying:Connect(function()
			cleanupAndRejoin()
		end)
	end
end)

if hookmetamethod and checkcaller then
	pcall(function()
		local mt = getrawmetatable(game)
		local old_namecall = mt.__namecall

		setreadonly(mt, false)
		mt.__namecall = newcclosure(function(self, ...)
			local method = getnamecallmethod()
			if method == "Teleport" or method == "TeleportToPlaceInstance" then
				cleanupAndRejoin()
			end
			return old_namecall(self, ...)
		end)
		setreadonly(mt, true)
	end)
end

local lastHeartbeat = tick()
local watchdogConnection = RunService.Heartbeat:Connect(function()
	lastHeartbeat = tick()
end)

task.spawn(function()
	while task.wait(5) do
		if tick() - lastHeartbeat > 10 then
			watchdogConnection:Disconnect()
			break
		end
	end
end)

-- ==========================================
-- UI SETUP (LIBRARY V4.2 • MIDNIGHT • TAG MODIFICATION)
-- ==========================================
local Lib = loadstring(game:HttpGet("https://raw.githubusercontent.com/NXC9UVXK/LEKz4VKd-BASERNET/refs/heads/main/Uzn2kX7R-Monke.luau"))()

Lib:SetTheme("Midnight")
Lib:SetRainbow(false)
Lib.ToggleKey = Enum.KeyCode.K

local Win = Lib:CreateWindow({
	Title = "Ro-Netrium",
	Subtitle = "By Zaycapcay & Externimate0 | Mini-Version Interface",
	Tag = "MODIFICATION",
	TagColor = Color3.fromRGB(124, 96, 255),
})

-- ========================================================================
-- TAB 1: CFRAME METHOD
-- ========================================================================
local TabCFrame = Win:CreateTab("CFRAME")

TabCFrame:CreateSection("WalkSpeed (CFrame Method)")
TabCFrame:CreateLabel("Speed 70 is recommended")

TabCFrame:CreateToggle({
	Title = "Turn ON/OFF",
	Default = false,
	Callback = function(state)
		cframe.isWalkspeedEnabled = state
		if state and (random.isWalkspeedEnabled or hookm.isWalkspeedEnabled) then
			Lib:Notify("Disable Random/Hook WalkSpeed first!", 4, "Warning")
		end
		applyCFrameWalkSpeed()
	end
})

TabCFrame:CreateSlider({
	Title = "WalkSpeed Value",
	Min = 1,
	Max = 100,
	Default = cframe.currentWalkSpeedValue,
	Callback = function(value)
		cframe.currentWalkSpeedValue = value
		if cframe.isWalkspeedEnabled then
			applyCFrameWalkSpeed()
		end
	end
})

TabCFrame:CreateSection("JumpPower (Hook Method)")
TabCFrame:CreateLabel("140-160 is recommended")

TabCFrame:CreateToggle({
	Title = "Turn ON/OFF",
	Default = false,
	Callback = function(state)
		cframe.isJumpPowerEnabled = state
		if state and (random.isJumpPowerEnabled or hookm.isJumpPowerEnabled) then
			Lib:Notify("Disable Random/Hook JumpPower first!", 4, "Warning")
		end
		applyCFrameJumpPower()
	end
})

TabCFrame:CreateSlider({
	Title = "JumpPower Value",
	Min = 50,
	Max = 200,
	Default = cframe.currentJumpPowerValue,
	Callback = function(value)
		cframe.currentJumpPowerValue = value
		if cframe.isJumpPowerEnabled then
			applyCFrameJumpPower()
		end
	end
})

TabCFrame:CreateSection("Fly (CFrame Method)")
TabCFrame:CreateLabel("Speed 60 is recommended")

TabCFrame:CreateToggle({
	Title = "Enable Fly",
	Default = false,
	Callback = function(state)
		cframe.isFlyEnabled = state
		local char = lp.Character
		if char and state then
			setupCFrameFly(char)
		end
		if state then
			Lib:Notify("Fly enabled! WASD + Space/Shift", 3, "Fly")
		end
	end
})

TabCFrame:CreateSlider({
	Title = "Fly Speed",
	Min = 10,
	Max = 200,
	Default = cframe.flySpeed,
	Callback = function(value)
		cframe.flySpeed = value
	end
})

TabCFrame:CreateSection("Server")

TabCFrame:CreateButton({
	Title = "Rejoin Server (Refresh Character)",
	Callback = function()
		Lib:Notify("Cleaning up & rejoining...", 3, "Rejoin")
		cleanupAndRejoin()
	end
})

TabCFrame:CreateKeybind({
	Title = "Toggle UI Key",
	Default = Enum.KeyCode.K,
	Callback = function(k)
		Lib.ToggleKey = k
		Lib:Notify("Toggle key set: " .. k.Name, 2, "Settings")
	end
})

-- ========================================================================
-- TAB 2: RANDOMIZATION METHOD
-- ========================================================================
local TabRandom = Win:CreateTab("RANDOM")

TabRandom:CreateSection("WalkSpeed (Randomized)")
TabRandom:CreateLabel("Anti-pattern: value fluctuates every interval")

TabRandom:CreateToggle({
	Title = "Turn ON/OFF",
	Default = false,
	Callback = function(state)
		random.isWalkspeedEnabled = state
		if state and (cframe.isWalkspeedEnabled or hookm.isWalkspeedEnabled) then
			Lib:Notify("Disable CFrame/Hook WalkSpeed first!", 4, "Warning")
		end
		if state then
			applyRandomWalkSpeed()
			Lib:Notify("Random WalkSpeed enabled", 3, "Randomization")
		else
			local char = lp.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then hum.WalkSpeed = DEFAULT_WALKSPEED hooks.walkspeed = DEFAULT_WALKSPEED end
			end
		end
	end
})

TabRandom:CreateSlider({
	Title = "WalkSpeed Value (Base)",
	Min = 1,
	Max = 100,
	Default = random.currentWalkSpeedValue,
	Callback = function(value)
		random.currentWalkSpeedValue = value
		if random.isWalkspeedEnabled then
			applyRandomWalkSpeed()
		end
	end
})

TabRandom:CreateSection("JumpPower (Randomized)")

TabRandom:CreateToggle({
	Title = "Turn ON/OFF",
	Default = false,
	Callback = function(state)
		random.isJumpPowerEnabled = state
		if state and (cframe.isJumpPowerEnabled or hookm.isJumpPowerEnabled) then
			Lib:Notify("Disable CFrame/Hook JumpPower first!", 4, "Warning")
		end
		if state then
			applyRandomJumpPower()
			Lib:Notify("Random JumpPower enabled", 3, "Randomization")
		else
			local char = lp.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then hum.JumpPower = DEFAULT_JUMPPOWER hum.UseJumpPower = false hooks.jumppower = DEFAULT_JUMPPOWER end
			end
		end
	end
})

TabRandom:CreateSlider({
	Title = "JumpPower Value (Base)",
	Min = 50,
	Max = 200,
	Default = random.currentJumpPowerValue,
	Callback = function(value)
		random.currentJumpPowerValue = value
		if random.isJumpPowerEnabled then
			applyRandomJumpPower()
		end
	end
})

TabRandom:CreateSection("Anti-Pattern Configuration")

TabRandom:CreateToggle({
	Title = "Enable Randomization",
	Default = random.config.useRandomization,
	Callback = function(state)
		random.config.useRandomization = state
		if state then
			Lib:Notify("Randomization active: values fluctuate", 3, "Config")
		else
			Lib:Notify("Randomization disabled: static values", 3, "Config")
		end
	end
})

TabRandom:CreateSlider({
	Title = "Walk Variation %",
	Min = 0,
	Max = 50,
	Default = math.floor(random.config.walkVariation * 100),
	Callback = function(value)
		random.config.walkVariation = value / 100
		Lib:Notify("Walk variation: ±" .. value .. "%", 2, "Config")
	end
})

TabRandom:CreateSlider({
	Title = "Jump Variation %",
	Min = 0,
	Max = 50,
	Default = math.floor(random.config.jumpVariation * 100),
	Callback = function(value)
		random.config.jumpVariation = value / 100
		Lib:Notify("Jump variation: ±" .. value .. "%", 2, "Config")
	end
})

TabRandom:CreateSlider({
	Title = "Min Interval (×0.1s)",
	Min = 1,
	Max = 20,
	Default = math.floor(random.config.minInterval * 10),
	Callback = function(value)
		random.config.minInterval = value / 10
		Lib:Notify("Min interval: " .. (value/10) .. "s", 2, "Config")
	end
})

TabRandom:CreateSlider({
	Title = "Max Interval (×0.1s)",
	Min = 1,
	Max = 20,
	Default = math.floor(random.config.maxInterval * 10),
	Callback = function(value)
		random.config.maxInterval = value / 10
		Lib:Notify("Max interval: " .. (value/10) .. "s", 2, "Config")
	end
})

TabRandom:CreateSection("Server")

TabRandom:CreateButton({
	Title = "Rejoin Server (Refresh Character)",
	Callback = function()
		Lib:Notify("Cleaning up & rejoining...", 3, "Rejoin")
		cleanupAndRejoin()
	end
})

-- ========================================================================
-- TAB 3: HOOK METAMETHOD
-- ========================================================================
local TabHook = Win:CreateTab("HOOK")

TabHook:CreateSection("WalkSpeed (Hook Metamethod)")
TabHook:CreateLabel("Real property changed, anti-cheat reset blocked by hook")

TabHook:CreateToggle({
	Title = "Turn ON/OFF",
	Default = false,
	Callback = function(state)
		hookm.isWalkspeedEnabled = state
		if state and (cframe.isWalkspeedEnabled or random.isWalkspeedEnabled) then
			Lib:Notify("Disable CFrame/Random WalkSpeed first!", 4, "Warning")
		end
		applyHookWalkSpeed()
		if state then
			Lib:Notify("Hook WalkSpeed enabled", 3, "HookMethod")
		end
	end
})

TabHook:CreateSlider({
	Title = "WalkSpeed Value",
	Min = 1,
	Max = 100,
	Default = hookm.currentWalkSpeedValue,
	Callback = function(value)
		hookm.currentWalkSpeedValue = value
		if hookm.isWalkspeedEnabled then
			applyHookWalkSpeed()
		end
	end
})

TabHook:CreateSection("JumpPower (Hook Metamethod)")
TabHook:CreateLabel("140-160 is recommended")

TabHook:CreateToggle({
	Title = "Turn ON/OFF",
	Default = false,
	Callback = function(state)
		hookm.isJumpPowerEnabled = state
		if state and (cframe.isJumpPowerEnabled or random.isJumpPowerEnabled) then
			Lib:Notify("Disable CFrame/Random JumpPower first!", 4, "Warning")
		end
		applyHookJumpPower()
		if state then
			Lib:Notify("Hook JumpPower enabled", 3, "HookMethod")
		end
	end
})

TabHook:CreateSlider({
	Title = "JumpPower Value",
	Min = 50,
	Max = 200,
	Default = hookm.currentJumpPowerValue,
	Callback = function(value)
		hookm.currentJumpPowerValue = value
		if hookm.isJumpPowerEnabled then
			applyHookJumpPower()
		end
	end
})

TabHook:CreateSection("Server")

TabHook:CreateButton({
	Title = "Rejoin Server (Refresh Character)",
	Callback = function()
		Lib:Notify("Cleaning up & rejoining...", 3, "Rejoin")
		cleanupAndRejoin()
	end
})

-- ========================================================================
-- [NEW] TAB 4: GLIDE / PHYSICS STATE (Plutonium method)
-- ========================================================================
local TabGlide = Win:CreateTab("GLIDE/PHYSICS")

TabGlide:CreateSection("WalkSpeed (Glide / Physics)")
TabGlide:CreateLabel("Plutonium MoveDirection glide. WalkSpeed stays 16 (stealth). 100 = 108 studs/s.")

TabGlide:CreateToggle({
	Title = "Turn ON/OFF",
	Default = false,
	Callback = function(state)
		glide.isWalkspeedEnabled = state
		if state and (cframe.isWalkspeedEnabled or random.isWalkspeedEnabled or hookm.isWalkspeedEnabled) then
			Lib:Notify("Disable CFrame/Random/Hook WalkSpeed first!", 4, "Warning")
		end
		if state then
			local char = lp.Character
			if char then setupGlideWalk(char) end
			Lib:Notify("Glide WalkSpeed enabled", 3, "Glide")
		end
	end
})

TabGlide:CreateSlider({
	Title = "Glide Speed Value",
	Min = 0,
	Max = 100,
	Default = glide.walkValue,
	Callback = function(value)
		glide.walkValue = value
	end
})

TabGlide:CreateSection("Fly (Physics State)")
TabGlide:CreateLabel("Physics state + camera follow. Move with stick/WASD, use ▲ / ▼ / STOP buttons.")

glide.flyToggle = TabGlide:CreateToggle({
	Title = "Enable Glide Fly",
	Default = false,
	Callback = function(state)
		if state and glide.isWalkspeedEnabled then
			Lib:Notify("Disable Glide WalkSpeed before flying!", 4, "Warning")
		end
		setGlideFly(state)
		if state then
			Lib:Notify("Glide Fly enabled! Use ▲ / ▼ buttons", 3, "Glide")
		end
	end
})

TabGlide:CreateSlider({
	Title = "Glide Fly Speed",
	Min = 10,
	Max = 200,
	Default = glide.flySpeed,
	Callback = function(value)
		glide.flySpeed = value
	end
})

TabGlide:CreateSection("Server")

TabGlide:CreateButton({
	Title = "Rejoin Server (Refresh Character)",
	Callback = function()
		Lib:Notify("Cleaning up & rejoining...", 3, "Rejoin")
		cleanupAndRejoin()
	end
})

Lib:Notify("Interface Successfully loaded!", 4, "Welcome")
Lib:Notify("Only enable 1 method don't 2", 6, "Info")

-- ==========================================
-- Auto Re-apply on Respawn
-- ==========================================
local function onCharacterAdded(char)
	char:WaitForChild("HumanoidRootPart")
	char:WaitForChild("Humanoid")
	task.wait(0.2)

	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = DEFAULT_WALKSPEED
		hum.JumpPower = DEFAULT_JUMPPOWER
		hum.UseJumpPower = false
	end

	setupCFrameWalkspeed(char)
	if cframe.isFlyEnabled then
		setupCFrameFly(char)
	end

	--// [NEW] glide re-apply
	setupGlideWalk(char)
	if glide.isFlyEnabled then
		setGlideFly(true)
	end

	syncHooks()
	if cframe.isWalkspeedEnabled then applyCFrameWalkSpeed() end
	if hookm.isWalkspeedEnabled then applyHookWalkSpeed() end
	if random.isWalkspeedEnabled then applyRandomWalkSpeed() end
	if cframe.isJumpPowerEnabled then applyCFrameJumpPower() end
	if hookm.isJumpPowerEnabled then applyHookJumpPower() end
	if random.isJumpPowerEnabled then applyRandomJumpPower() end
end

if lp.Character then
	onCharacterAdded(lp.Character)
end
lp.CharacterAdded:Connect(onCharacterAdded)

-- ==========================================
-- Initial Setup
-- ==========================================
if lp.Character then
	local hum = lp.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = DEFAULT_WALKSPEED
		hum.JumpPower = DEFAULT_JUMPPOWER
		hum.UseJumpPower = false
	end
end
