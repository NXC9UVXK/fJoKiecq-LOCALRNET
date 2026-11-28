-- ==========================================
-- Load UI Library (Monke UI)
-- ==========================================
local UI = loadstring(game:HttpGet('https://raw.githubusercontent.com/IOERHUB/Remake-UI/refs/heads/main/Working'))()

UI.Title.Text = "TLK PRISON [Teleporter]"
UI.newTab("Main")

-- ==========================================
-- Services
-- ==========================================
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local lp = Players.LocalPlayer

-- ==========================================
-- LOKASI TELEPORT
-- ==========================================
local locations = {
    ["Prison"]      = CFrame.new(79, 3, -103),
    ["Outside"]     = CFrame.new(250, 45, -130),
    ["Basement"]    = CFrame.new(467, -6, -89),
    ["Subway"]      = CFrame.new(343, -27, -383),
    ["Burger"]      = CFrame.new(207, 3, -593),
    ["Gas Station"] = CFrame.new(600, 3, -401),
    ["Graveyard"]   = CFrame.new(367, 3, 29),
    ["Secret Room"] = CFrame.new(24, 3, -136),
    ["Boundary"]    = CFrame.new(164, 70, -105),
    ["Rooftop"]     = CFrame.new(391, 3, -80),
}

-- ==========================================
-- Variabel kontrol spam per lokasi
-- ==========================================
local spamStates = {}

-- ==========================================
-- FUNGSI: Restore Stats Karakter
-- ==========================================
local function restoreCharacterStats()
    local char = lp.Character
    local hum = char and char:FindFirstChild("Humanoid")
    if not hum then return end
    
    pcall(function()
        hum.WalkSpeed = 16
        hum.JumpPower = 50
        hum.JumpHeight = 7.2
        hum.AutoRotate = true
    end)
end

-- ==========================================
-- FUNGSI: Stop Spam Teleport
-- ==========================================
local function stopSpam(locationName)
    if spamStates[locationName] then
        spamStates[locationName].active = false
        if spamStates[locationName].currentTween then
            pcall(function()
                spamStates[locationName].currentTween:Cancel()
            end)
            spamStates[locationName].currentTween = nil
        end
    end
    restoreCharacterStats()
end

-- ==========================================
-- FUNGSI: Start Spam Teleport
-- ==========================================
local function startSpam(locationName, targetCFrame, duration)
    -- Stop spam lain yang sedang berjalan agar tidak bentrok
    for name, _ in pairs(spamStates) do
        if name ~= locationName then
            stopSpam(name)
        end
    end
    
    spamStates[locationName] = {
        active = true,
        currentTween = nil
    }
    
    duration = duration or 1.2
    
    task.spawn(function()
        while spamStates[locationName] and spamStates[locationName].active do
            local char = lp.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChild("Humanoid")
            
            if not hrp or not hum then
                task.wait(0.3)
                continue
            end
            
            -- Disable kontrol karakter selama tween
            pcall(function()
                hum.WalkSpeed = 0
                hum.JumpPower = 0
                hum.JumpHeight = 0
                hum.AutoRotate = false
            end)
            
            -- Buat tween
            local tweenInfo = TweenInfo.new(
                duration,
                Enum.EasingStyle.Quad,
                Enum.EasingDirection.Out,
                0, false, 0
            )
            
            local tween = TweenService:Create(hrp, tweenInfo, {CFrame = targetCFrame})
            spamStates[locationName].currentTween = tween
            
            tween:Play()
            
            -- Tunggu tween selesai atau spam dimatikan
            local completed = false
            local conn
            conn = tween.Completed:Connect(function()
                completed = true
                conn:Disconnect()
            end)
            
            while not completed and spamStates[locationName] and spamStates[locationName].active do
                task.wait(0.05)
                if not hrp.Parent or not hum.Parent then
                    conn:Disconnect()
                    break
                end
            end
            
            conn:Disconnect()
            
            if not spamStates[locationName] or not spamStates[locationName].active then
                break
            end
            
            task.wait(0.1)
        end
        
        -- Restore stats setelah loop berhenti
        restoreCharacterStats()
    end)
end

-- ==========================================
-- UI TOGGLES (Monke UI)
-- ==========================================
UI.newLabel(UI.Main, "Teleport Locations")

-- Fungsi helper untuk membuat Toggle
local function addTeleportToggle(displayName, locationKey)
    UI.newCheckBox(UI.Main, displayName, function(state)
        if state then
            startSpam(locationKey, locations[locationKey], 1.2)
        else
            stopSpam(locationKey)
        end
    end)
end

-- Membuat Toggle untuk setiap lokasi
addTeleportToggle("Prison", "Prison")
addTeleportToggle("Outside", "Outside")
addTeleportToggle("Basement", "Basement")
addTeleportToggle("Subway", "Subway")
addTeleportToggle("Burger", "Burger")
addTeleportToggle("Gas Station", "Gas Station")
addTeleportToggle("Graveyard", "Graveyard")
addTeleportToggle("Secret Room", "Secret Room")
addTeleportToggle("Boundary", "Boundary")
addTeleportToggle("Bush/House (Fugitives)", "Rooftop")
