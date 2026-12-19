--[[
    LAG FIX: DESTROY STARTER CHARACTER SCRIPTS
    Target: CheckBackpack, CheckPlayer, CheckSwitch, CheckUnlock
    Mode: Aggressive (Template + Active Character + Loop Guard)
]]

local TARGETS = {
    "CheckBackpack",
    "CheckPlayer",
    "CheckSwitch", -- Folder/Container
    "CheckUnlock",
    "MoneyScript"
}

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")
local LocalPlayer = Players.LocalPlayer

-- // 1. HAPUS DI TEMPLATE (StarterCharacterScripts)
-- Efek: Mencegah script muncul lagi saat respawn
local template = StarterPlayer:FindFirstChild("StarterCharacterScripts")
if template then
    for _, name in ipairs(TARGETS) do
        local obj = template:FindFirstChild(name)
        if obj then
            pcall(function() obj:Destroy() end)
            print("[LagFix] Template destroyed: " .. name)
        end
    end
    
    -- Khusus CheckSwitch punya anak script tambahan
    local cs = template:FindFirstChild("CheckSwitch")
    if cs then
        for _, child in ipairs(cs:GetChildren()) do
            pcall(function() child:Destroy() end)
        end
    end
end

-- // 2. HAPUS DI KARAKTER AKTIF (Langsung Hilangkan Lag)
-- Efek: Menghentikan script yang SEDANG BERJALAN sekarang
local function cleanActiveChar(char)
    if not char then return end
    for _, name in ipairs(TARGETS) do
        local obj = char:FindFirstChild(name)
        if obj then
            pcall(function() obj:Destroy() end)
        end
    end
    -- Bersihkan sisa CheckSwitch kalau masih ada
    local cs = char:FindFirstChild("CheckSwitch")
    if cs then
        for _, child in ipairs(cs:GetChildren()) do
            pcall(function() child:Destroy() end)
        end
    end
end

cleanActiveChar(LocalPlayer.Character)

-- // 3. GUARD LOOP (Anti-Respawn / Anti-Replicate)
-- Kadang server men-spawn ulang script ini. Loop ini memastikan
-- karakter baru selalu bersih dari script penyebab lag.
task.spawn(function()
    while task.wait(0.5) do
        local char = LocalPlayer.Character
        if char then
            -- Cek cepat: hanya masuk kalau ada target
            local needsClean = false
            for _, name in ipairs(TARGETS) do
                if char:FindFirstChild(name) then
                    needsClean = true
                    break
                end
            end
            if needsClean then
                cleanActiveChar(char)
            end
        end
    end
end)

print("[LagFix] Done. Script penyebab lag telah dimusnahkan.")
