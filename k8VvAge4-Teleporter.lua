-- ==========================================
-- RO-NETRIUM TELEPORTER (English)
-- Method: Plutonium underground CFrame glide
--   • Noclip + Humanoid Physics state
--   • RenderStepped glide @ 70.5 studs/s
--   • Down -> slide underground -> up
--   • NO ClickDetector, NO return trip (one-way)
-- Destinations: Ro-netrium dropdown areas
-- ==========================================

-- ==========================================
-- SERVICES
-- ==========================================
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local lp = Players.LocalPlayer

-- ==========================================
-- FIX: DRAIN "MoveBodyPart" REMOTE QUEUE
-- The server spams this event while the character is underground /
-- ragdolled. An empty client handler keeps the queue drained so we
-- never hit the "events dropped" limit.
-- ==========================================
task.spawn(function()
	local remote = ReplicatedStorage:FindFirstChild("MoveBodyPart")
	if not remote then
		local t0 = tick()
		while not remote and (tick() - t0) < 15 do
			task.wait(0.5)
			remote = ReplicatedStorage:FindFirstChild("MoveBodyPart")
		end
	end
	if remote and remote:IsA("RemoteEvent") then
		remote.OnClientEvent:Connect(function() end)
	end
end)

-- ==========================================
-- TELEPORT DESTINATIONS (3 categories)
-- ==========================================
local LOCATIONS = {
	Tools = {
		["Axe"]         = Vector3.new(206, 3, -611),
		["PoliceBaton"] = Vector3.new(148, 3, -109),
		["Shovel"]      = Vector3.new(292, 3, 40),
		["Pipe"]        = Vector3.new(259, -27, -441),
		["Knife"]       = Vector3.new(216, 16, -223),
		["Crowbar"]     = Vector3.new(316, 4, -48),
		["Bat"]         = Vector3.new(411, 19, -94),
		["Musket"]      = Vector3.new(322, 3, -459),
		["StopSign"]    = Vector3.new(551, 5, -380),
		["AK-47"]       = Vector3.new(42, 3, -89),
		["SprayPaint"]  = Vector3.new(335, -27, -426),
		["Taser"]       = Vector3.new(42, 3, -93),
		["Screwdriver"] = Vector3.new(459, -6, -88),
		["Pliers"]      = Vector3.new(459, -6, -88),
		["Handsaw"]     = Vector3.new(459, -6, -88),
		["Hammer"]      = Vector3.new(459, -6, -88),
		["Pickaxe"]     = Vector3.new(140, 4, -29),
	},
	Food = {
		["Hamburger"] = Vector3.new(257, 3, -601),
		["Doughnut"]  = Vector3.new(589, 3, -326),
		["Subway"]    = Vector3.new(394, -26, -301),
		["Drink"]     = Vector3.new(459, 5, 32),
		["Food"]      = Vector3.new(105, 3, -48),
	},
	Other = {
		["KeyCard"]              = Vector3.new(217, 31, -222),
		["BallNChainTool"]       = Vector3.new(135, 1, -27),
		["Broom"]                = Vector3.new(63, 3, 15),
		["BlindFold"]            = Vector3.new(51, 3, -113),
		["Rope"]                 = Vector3.new(54, 3, -141),
		["Handcuffs (fugitive)"] = Vector3.new(415, 19, -96),
		["Flashlight"]           = Vector3.new(432, 19, -99),
		["Board"]                = Vector3.new(274, 3, -104),
	},
}

local function buildOptions(list)
	local opts = {}
	for name, _ in pairs(list) do table.insert(opts, name) end
	table.sort(opts)
	return opts
end

local OPTIONS = {
	Tools = buildOptions(LOCATIONS.Tools),
	Food  = buildOptions(LOCATIONS.Food),
	Other = buildOptions(LOCATIONS.Other),
}

-- ==========================================
-- TELEPORT STATE & CONTROL
-- ==========================================
local GLIDE_SPEED = 70.5          -- Plutonium glide speed (studs / second)
local UNDERGROUND_OFFSET = 70     -- how far below start/target we slide
local isTeleporting = false
local noclipConnection = nil
local selections = { Tools = nil, Food = nil, Other = nil }

-- ==========================================
-- CANCEL / CLEANUP (restores collision + state)
-- ==========================================
local function cancelTeleport()
	isTeleporting = false
	if noclipConnection then
		noclipConnection:Disconnect()
		noclipConnection = nil
	end
	local char = lp.Character
	if char then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then part.CanCollide = true end
		end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
		end
	end
end

-- ==========================================
-- PLUTONIUM-STYLE GLIDE (one-way, no pickup, no return)
-- ==========================================
local function teleportTo(category, name)
	if not LOCATIONS[category] or not LOCATIONS[category][name] then return end
	if isTeleporting then
		notify("Teleport already in progress!", 3, "Warning")
		return
	end

	local char = lp.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end

	local targetPos = LOCATIONS[category][name]
	local startPos = hrp.Position

	-- Slide below BOTH start and target so we never clip through walls.
	local safeY = math.min(startPos.Y, targetPos.Y) - UNDERGROUND_OFFSET

	isTeleporting = true

	-- Noclip while gliding (Plutonium method)
	noclipConnection = RunService.Stepped:Connect(function()
		if char and char.Parent then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then part.CanCollide = false end
			end
		end
	end)

	-- Physics state prevents ragdoll / server correction while underground
	pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)

	-- Frame-by-frame CFrame glide (Plutonium method)
	local function glideTo(destination)
		while isTeleporting and hrp.Parent and hum.Parent and hum.Health > 0 do
			local dt = RunService.RenderStepped:Wait()
			if not hrp.Parent then return false end

			local delta = destination - hrp.Position
			if delta.Magnitude <= 1.5 then
				hrp.CFrame = CFrame.new(destination)
				return true
			end

			local step = delta.Unit * (GLIDE_SPEED * dt)
			if step.Magnitude > delta.Magnitude then
				hrp.CFrame = CFrame.new(destination)
			else
				hrp.CFrame = hrp.CFrame + step
			end

			hrp.Velocity = Vector3.zero
			hrp.RotVelocity = Vector3.zero
		end
		return false
	end

	-- 1) Drop straight down at current X/Z
	local ok1 = glideTo(Vector3.new(startPos.X, safeY, startPos.Z))
	if not ok1 then cancelTeleport() return end

	-- 2) Slide underground to target X/Z
	local ok2 = glideTo(Vector3.new(targetPos.X, safeY, targetPos.Z))
	if not ok2 then cancelTeleport() return end

	-- 3) Rise up to the destination (STAY here, no return trip)
	local ok3 = glideTo(targetPos)

	cancelTeleport()
	if ok3 then
		notify("Arrived at " .. name .. "!", 3, "Success")
	end
end

-- ==========================================
-- UI SETUP (MONKE HUB + CRIMSON)
-- ==========================================
local Lib = loadstring(game:HttpGet("https://raw.githubusercontent.com/NXC9UVXK/LEKz4VKd-BASERNET/refs/heads/main/Uzn2kX7R-Monke.luau"))()

Lib:SetTheme("Crimson")
if Lib.ThemeName ~= "Crimson" then
	Lib:SetTheme("Crimson")
	Lib:SetAccent(Color3.fromRGB(235, 45, 65))
end
Lib:SetRainbow(false)

local function notify(msg, dur, kind)
	pcall(function() Lib:Notify(msg, dur, kind) end)
end

Lib.ToggleKey = Enum.KeyCode.K

local Win = Lib:CreateWindow({
	Title = "Ro-Netrium",
	Subtitle = "By Zaycapcay & Zeutron Team | Mini-Version Interface",
	Tag = "TELEPORTER",
	TagColor = Color3.fromRGB(255, 0, 0),
})

-- Helper: build one teleport tab per category
local function buildTeleportTab(categoryName, description)
	local tab = Win:CreateTab(categoryName:upper())

	tab:CreateSection(categoryName .. " Locations")
	tab:CreateLabel(description)

	tab:CreateDropdown({
		Title = "Select " .. categoryName,
		Options = OPTIONS[categoryName],
		Default = OPTIONS[categoryName][1] or "None",
		Callback = function(opt)
			selections[categoryName] = opt
		end
	})
	selections[categoryName] = OPTIONS[categoryName][1]

	tab:CreateButton({
		Title = "Teleport Now",
		Callback = function()
			local selected = selections[categoryName]
			if not selected or selected == "None" then
				notify("Please select a location first!", 3, "Warning")
				return
			end
			local char = lp.Character
			if not char then
				notify("Character not found!", 3, "Error")
				return
			end
			notify("Teleporting to " .. selected .. "...", 3, "Teleport")
			task.spawn(function() teleportTo(categoryName, selected) end)
		end
	})

	tab:CreateButton({
		Title = "Cancel Teleport",
		Callback = function()
			if isTeleporting then
				cancelTeleport()
				notify("Teleport cancelled", 2, "Info")
			else
				notify("No active teleport", 2, "Info")
			end
		end
	})

	tab:CreateSection("Info")
	tab:CreateLabel("Method: underground CFrame glide (70.5 studs/s).")
	tab:CreateLabel("One-way trip: you stay at the destination (no return).")
	tab:CreateLabel("Travel time depends on distance. Use Cancel to stop mid-travel.")

	tab:CreateSection("Server")
	tab:CreateButton({
		Title = "Rejoin Server",
		Callback = function()
			notify("Rejoining server...", 2, "Server")
			cancelTeleport()
			task.wait(0.3)
			pcall(function() TeleportService:Teleport(game.PlaceId, lp) end)
		end
	})

	return tab
end

-- ========================================================================
-- TAB 1: TOOLS
-- ========================================================================
buildTeleportTab("Tools", "16 tool locations — weapons, melee, ranged")

-- ========================================================================
-- TAB 2: FOOD
-- ========================================================================
buildTeleportTab("Food", "5 food locations — fast food & drinks")

-- ========================================================================
-- TAB 3: OTHER
-- ========================================================================
buildTeleportTab("Other", "8 miscellaneous item locations")

-- ==========================================
-- AUTO-CANCEL ON RESPAWN (safety)
-- ==========================================
lp.CharacterAdded:Connect(function()
	cancelTeleport()
end)

-- ==========================================
-- WELCOME
-- ==========================================
notify("Interface loaded! Select a location & click Teleport", 5, "Welcome")
notify("Thank you for using this script!", 4, "Info")
