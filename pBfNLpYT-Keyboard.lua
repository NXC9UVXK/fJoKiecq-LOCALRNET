--[[
        =====================================================================
         Ro-Netrium  |  Delta Mobile Keyboard  —  REMAKE V2.1
        =====================================================================
         Original : "Delta Mobile | Keyboard Script" by Chillz#0348 &
                    Lxnny (DeltaTeam)
         Remake   : Full rebuild — modern UI, effects & config system
        ---------------------------------------------------------------------
         PERBAIKAN V2.1 / V2.1 FIXES:
          1. Garis warna (rainbow rail) di pinggir kanan & kiri UI dihapus
          2. Foto profile dihapus dari Title Bar — kini hanya tampil di
             Mini-Box / Floating Icon (saat keyboard di-Hide)
          3. Tag "V2" di samping kanan Title dihapus
          4. Teks "Ro-Netrium V2" di pojok kanan bawah dihapus
          5. Tombol Save & Load dipindah ke pojok kanan bawah (bekas
             tempat teks Ro-Netrium V2), berdampingan di kanan
          6. Tombol Close (X) Floating Key kini DI LUAR tombol key — jadi
             badge merah kecil menempel di pojok kanan-atas key
          7. Floating Key drag bebas tanpa batasan — tidak ada lagi
             auto-return ke tempat aman saat digeser terlalu ke atas
          8. Drag Mini-Box / Floating Icon (hide/show) kini bebas tanpa
             clamp — icon bisa diletakkan di mana saja, posisi tetap
             tersimpan otomatis
        ---------------------------------------------------------------------
         FITUR V2 / V2 FEATURES:
          1. Kontrol mobile (joystick & tombol jump) TIDAK hilang lagi saat
             menekan tombol keyboard  (TouchGui Keeper + auto-restore)
          2. Frame "A+ | Select Key" — pilih key dari keyboard atau ketik
             nama key untuk dibuat jadi floating key
          3. Frame toggle "Enable Shift" (pill switch + knob animasi smooth)
          4. Partikel naik, bintang berkedip, sheen bergerak, animasi smooth
             (pop / press / ripple / hover) di background
          5. Semua tombol diperbesar (25px -> 34px) agar mudah di-tap
          6. Border rainbow di seluruh key & jendela utama (bisa toggle RGB)
          7. Save / Load config otomatis: posisi keyboard, posisi icon,
             posisi floating key (seperti key A), toggle RGB & Shift
          8. Perbaikan bug lama: tombol Enter, ' , " , { , } , | kini
             berfungsi (memakai kombinasi Shift+base yang valid)
        ---------------------------------------------------------------------
         Config file : RoNetrium/KeyboardV2.json  (auto-save + auto-load)
        =====================================================================
]]

-- =====================================================================
--  SERVICES & COMPATIBILITY
-- =====================================================================
local game = game
local enum = Enum
local instance = Instance.new
local spawn = task.spawn
local delay = task.delay
local pcall = pcall
local rgb = Color3.fromRGB
local hsv = Color3.fromHSV
local u2 = UDim2.new
local u = UDim.new
local fn = Font.new
local v2 = Vector2.new
local KeyCode = enum.KeyCode

local math_abs = math.abs
local math_max = math.max
local math_min = math.min
local math_sin = math.sin
local math_random = math.random
local string_lower = string.lower
local string_gsub = string.gsub
local table_insert = table.insert

local cloneref = cloneref or function(ref)
        return ref
end

local plrs = cloneref(game:GetService("Players"))
local ts = cloneref(game:GetService("TweenService"))
local uis = cloneref(game:GetService("UserInputService"))
local rs = cloneref(game:GetService("RunService"))
local http = cloneref(game:GetService("HttpService"))

local lp = plrs.LocalPlayer
if not lp then
        repeat
                task.wait(0.05)
                lp = plrs.LocalPlayer
        until lp
end

-- Delta always messes up key functions, so use the engine-provided one
local VirtualInput = uis:CreateVirtualInput()
if not VirtualInput then
        return print("[Keyboard]: CreateVirtualInput could not be created")
end
local SendKey = VirtualInput.SendKey

local function simulatekeypress(keycode)
        pcall(SendKey, VirtualInput, true, keycode, false)
end

local function simulatekeyrelease(keycode)
        pcall(SendKey, VirtualInput, false, keycode, false)
end

-- =====================================================================
--  THEME & FONTS
-- =====================================================================
local THEME = {
        Bg        = rgb(17, 17, 23),
        BgDark    = rgb(13, 13, 18),
        Key       = rgb(32, 32, 40),
        KeyHover  = rgb(46, 46, 57),
        KeyDown   = rgb(118, 44, 198),
        Stroke    = rgb(158, 0, 255),
        Text      = rgb(238, 238, 246),
        TextDim   = rgb(158, 158, 175),
        Green     = rgb(46, 204, 113),
        Red       = rgb(231, 76, 60),
        PillOn    = rgb(46, 175, 100),
        PillOff   = rgb(110, 44, 52),
        BtnBg     = rgb(34, 34, 44),
        BtnHover  = rgb(52, 52, 66),
}

local F_KEY = fn("rbxasset://fonts/families/SourceSansPro.json", enum.FontWeight.Bold, enum.FontStyle.Normal)
local F_SMALL = fn("rbxasset://fonts/families/SourceSansPro.json", enum.FontWeight.Regular, enum.FontStyle.Normal)
local F_SMALL_BOLD = fn("rbxasset://fonts/families/SourceSansPro.json", enum.FontWeight.Bold, enum.FontStyle.Normal)
local F_TITLE = fn("rbxasset://fonts/families/Nunito.json", enum.FontWeight.Bold, enum.FontStyle.Normal)
local F_FLOAT = fn("rbxasset://fonts/families/TitilliumWeb.json", enum.FontWeight.Bold, enum.FontStyle.Normal)
local F_GLYPH = fn("rbxasset://fonts/families/FredokaOne.json", enum.FontWeight.Regular, enum.FontStyle.Normal)

local TITLE_BASE = "Ro-Netrium Keyboard"

-- =====================================================================
--  STATE  (forward declarations)
-- =====================================================================
local gui, main, mainScale, topBar, bgFrame, bottomBar, icon, iconScale
local picker, pickerScale, pickerBox, keysFolder, toastHolder
local mainStroke, iconStroke, pickerStroke, aplusStroke

local rgbOn = true          -- rainbow mode
local enableShift = true    -- Shift buttons act as real Shift keys
local symbolLayer = false   -- symbol layer ( ! @ # ... ) visible
local selecting = false     -- A+ selection mode armed
local collapsed = false     -- window collapsed to title bar
local keyboardVisible = true
local typing = false        -- user is typing in the picker TextBox
local hue = 0
local strokeAcc = 0
local rainbowConn = nil
local dragConn = nil

local keyBtns = {}          -- { {btn, spec, stroke} }
local keyMeta = {}          -- [btn] = {w, h}
local layerButtons = {}     -- { {btn, layer="base"/"sym"} }
local rainbowStrokes = {}   -- { {stroke, phase} }
local floatingKeys = {}     -- { {btn, name, text, sym, scale, stroke, rs} }

-- =====================================================================
--  CONFIG FILE SYSTEM (writefile / readfile)
-- =====================================================================
local CFG_FILE = nil
local fileOk = false

local function initFiles()
        if type(writefile) ~= "function" or type(readfile) ~= "function" then
                return false
        end
        if type(isfolder) == "function" and type(makefolder) == "function" then
                if not isfolder("RoNetrium") then
                        pcall(makefolder, "RoNetrium")
                end
                if isfolder("RoNetrium") then
                        CFG_FILE = "RoNetrium/Keyboard.json"
                        return true
                end
        end
        CFG_FILE = "RoNetrium-Keyboard.json"
        return true
end

fileOk = initFiles()

-- =====================================================================
--  SMALL UTILITIES
-- =====================================================================
local function corner(obj, px)
        local c = instance("UICorner")
        c.CornerRadius = u(0, px or 6)
        c.Parent = obj
        return c
end

local function circleCorner(obj)
        local c = instance("UICorner")
        c.CornerRadius = u(1, 0)
        c.Parent = obj
        return c
end

local function stroke(obj, color, thickness, transparency)
        local s = instance("UIStroke")
        s.Color = color or rgb(255, 255, 255)
        s.Thickness = thickness or 1
        s.Transparency = transparency or 0
        s.ApplyStrokeMode = enum.ApplyStrokeMode.Border
        s.Parent = obj
        return s
end

local function gradient(obj, colorA, colorB, rotation)
        local g = instance("UIGradient")
        g.Color = ColorSequence.new(colorA, colorB)
        g.Rotation = rotation or 90
        g.Parent = obj
        return g
end

local function tween(obj, t, props, style, direction)
        local ti = TweenInfo.new(t, style or enum.EasingStyle.Quad, direction or enum.EasingDirection.Out)
        local tw = ts:Create(obj, ti, props)
        tw:Play()
        return tw
end

local function removeValue(t, value)
        for i = 1, #t do
                if t[i] == value then
                        table.remove(t, i)
                        return true
                end
        end
        return false
end

-- Keep a frame fully inside the viewport (with a small margin)
local function clampToScreen(frame)
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize
        if not vp then
                return
        end
        local ap = frame.AbsolutePosition
        local asz = frame.AbsoluteSize
        if asz.X < 2 or asz.Y < 2 then
                return
        end
        local tx = math_max(4, math_min(ap.X, vp.X - asz.X - 4))
        local ty = math_max(4, math_min(ap.Y, vp.Y - asz.Y - 4))
        local dx = tx - ap.X
        local dy = ty - ap.Y
        if math_abs(dx) < 1 and math_abs(dy) < 1 then
                return
        end
        local p = frame.Position
        frame.Position = u2(p.X.Scale, p.X.Offset + dx, p.Y.Scale, p.Y.Offset + dy)
end

-- =====================================================================
--  TOAST NOTIFICATIONS
-- =====================================================================
local function toast(message, color)
        spawn(function()
                pcall(function()
                        local holder = toastHolder
                        if not holder or not holder.Parent then
                                return
                        end
                        local t = instance("Frame")
                        t.Size = u2(0, 252, 0, 30)
                        t.BackgroundColor3 = rgb(18, 18, 25)
                        t.BorderSizePixel = 0
                        corner(t, 8)
                        stroke(t, color or THEME.Stroke, 1)

                        local lbl = instance("TextLabel")
                        lbl.BackgroundTransparency = 1
                        lbl.Size = u2(1, -14, 1, 0)
                        lbl.Position = u2(0, 7, 0, 0)
                        lbl.FontFace = F_SMALL_BOLD
                        lbl.TextSize = 13
                        lbl.TextColor3 = THEME.Text
                        lbl.TextTruncate = enum.TextTruncate.AtEnd
                        lbl.Text = message
                        lbl.Parent = t

                        local sc = instance("UIScale")
                        sc.Scale = 0.7
                        sc.Parent = t
                        t.BackgroundTransparency = 0.35
                        t.Parent = holder

                        tween(sc, 0.25, { Scale = 1 }, enum.EasingStyle.Back)
                        tween(t, 0.25, { BackgroundTransparency = 0 })
                        delay(1.55, function()
                                pcall(function()
                                        tween(t, 0.25, { BackgroundTransparency = 1 })
                                        tween(sc, 0.25, { Scale = 0.75 })
                                        for _, ch in ipairs(t:GetChildren()) do
                                                if ch:IsA("TextLabel") then
                                                        tween(ch, 0.25, { TextTransparency = 1 })
                                                elseif ch:IsA("UIStroke") then
                                                        tween(ch, 0.25, { Transparency = 1 })
                                                end
                                        end
                                        delay(0.28, function()
                                                t:Destroy()
                                        end)
                                end)
                        end)
                end)
        end)
end

-- =====================================================================
--  DRAG SYSTEM (shared input tracker, tap-vs-drag aware)
-- =====================================================================
local dragRegistry = {}

dragConn = uis.InputChanged:Connect(function(input)
        if input.UserInputType ~= enum.UserInputType.MouseMovement
                and input.UserInputType ~= enum.UserInputType.Touch then
                return
        end
        for handle, d in pairs(dragRegistry) do
                if d.input == input then
                        local delta = input.Position - d.start
                        if not d.moved and (math_abs(delta.X) > d.threshold or math_abs(delta.Y) > d.threshold) then
                                d.moved = true
                                if d.onMoved then
                                        d.onMoved()
                                end
                        end
                        if d.moved then
                                d.target.Position = u2(
                                        d.orig.X.Scale, d.orig.X.Offset + delta.X,
                                        d.orig.Y.Scale, d.orig.Y.Offset + delta.Y
                                )
                        end
                end
        end
end)

--[[
        handle   : GuiObject that receives the input (drag area)
        target   : GuiObject that actually moves
        opts     : { threshold = px, onBegan = fn, onMoved = fn, onEnd = fn(moved) }
]]
local function dragify(handle, target, opts)
        opts = opts or {}
        local threshold = opts.threshold or 0
        handle.InputBegan:Connect(function(input)
                if input.UserInputType == enum.UserInputType.MouseButton1
                        or input.UserInputType == enum.UserInputType.Touch then
                        if dragRegistry[handle] then
                                return
                        end
                        dragRegistry[handle] = {
                                input = input,
                                start = input.Position,
                                orig = target.Position,
                                target = target,
                                moved = false,
                                threshold = threshold,
                                onMoved = opts.onMoved,
                        }
                        if opts.onBegan then
                                opts.onBegan()
                        end
                        local conn
                        conn = input.Changed:Connect(function()
                                if input.UserInputState == enum.UserInputState.End then
                                        conn:Disconnect()
                                        local d = dragRegistry[handle]
                                        dragRegistry[handle] = nil
                                        if opts.onEnd then
                                                opts.onEnd(d and d.moved or false)
                                        end
                                end
                        end)
                end
        end)
end

-- =====================================================================
--  GUI BUILD
-- =====================================================================
local K, G, P = 34, 4, 8 -- key size, gap, padding
local MAIN_W, MAIN_H = 591, 303
local BG_W, BG_H = 573, 232

gui = instance("ScreenGui")
gui.Name = "RnetKeyboard"
gui.ZIndexBehavior = enum.ZIndexBehavior.Sibling
gui.ResetOnSpawn = false
gui.DisplayOrder = 999999

-- ------------------------------------------------ toast holder
toastHolder = instance("Frame")
toastHolder.Name = "Toasts"
toastHolder.AnchorPoint = v2(0.5, 0)
toastHolder.Position = u2(0.5, 0, 0, 12)
toastHolder.Size = u2(0, 320, 0, 40)
toastHolder.BackgroundTransparency = 1
toastHolder.ZIndex = 100
toastHolder.Parent = gui

local toastLayout = instance("UIListLayout")
toastLayout.FillDirection = enum.FillDirection.Vertical
toastLayout.SortOrder = enum.SortOrder.LayoutOrder
toastLayout.Padding = u(0, 6)
toastLayout.HorizontalAlignment = enum.HorizontalAlignment.Center
toastLayout.Parent = toastHolder

-- ------------------------------------------------ main window
main = instance("Frame")
main.Name = "Main"
main.AnchorPoint = v2(0.5, 0)
main.Position = u2(0.5, 0, 0.5, -150)
main.Size = u2(0, MAIN_W, 0, MAIN_H)
main.BackgroundColor3 = THEME.Bg
main.BorderSizePixel = 0
main.Active = true
main.ClipsDescendants = true
main.ZIndex = 1
corner(main, 10)
gradient(main, rgb(20, 20, 27), rgb(15, 15, 21), 90)
mainStroke = stroke(main, THEME.Stroke, 1.4)
mainScale = instance("UIScale")
mainScale.Parent = main
main.Parent = gui

-- ------------------------------------------------ top bar
topBar = instance("Frame")
topBar.Name = "TopBar"
topBar.Size = u2(1, 0, 0, 30)
topBar.BackgroundTransparency = 1
topBar.Active = true
topBar.Parent = main

local sepT = instance("Frame")
sepT.Size = u2(1, -12, 0, 1)
sepT.Position = u2(0, 6, 0, 29)
sepT.BackgroundColor3 = rgb(72, 72, 98)
sepT.BackgroundTransparency = 0.35
sepT.BorderSizePixel = 0
sepT.Parent = topBar

-- player avatar — used ONLY for the floating icon (mini-box / hidden state)
local avatarUrl = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(lp.UserId) .. "&w=150&h=150"

local titleText = instance("TextLabel")
titleText.Name = "Title"
titleText.Position = u2(0, 8, 0, 0)
titleText.Size = u2(0, 320, 0, 30)
titleText.BackgroundTransparency = 1
titleText.FontFace = F_TITLE
titleText.TextSize = 15
titleText.TextColor3 = THEME.Text
titleText.TextXAlignment = enum.TextXAlignment.Left
titleText.Text = TITLE_BASE
titleText.Parent = topBar

local function topBtn(x, text, hoverColor)
        local b = instance("TextButton")
        b.Size = u2(0, 36, 0, 22)
        b.Position = u2(0, x, 0, 4)
        b.BackgroundColor3 = THEME.BtnBg
        b.FontFace = F_GLYPH
        b.TextSize = 14
        b.TextColor3 = THEME.TextDim
        b.Text = text
        b.AutoButtonColor = false
        b.BorderSizePixel = 0
        corner(b, 6)
        b.MouseEnter:Connect(function()
                tween(b, 0.1, { BackgroundColor3 = hoverColor, TextColor3 = rgb(255, 255, 255) })
        end)
        b.MouseLeave:Connect(function()
                tween(b, 0.15, { BackgroundColor3 = THEME.BtnBg, TextColor3 = THEME.TextDim })
        end)
        b.Parent = topBar
        return b
end

local minBtn = topBtn(465, "-", rgb(72, 72, 98))
local winBtn = topBtn(507, "☐", rgb(72, 72, 98))
local closeBtn = topBtn(549, "X", rgb(202, 42, 42))

-- ------------------------------------------------ keyboard background
bgFrame = instance("Frame")
bgFrame.Name = "Keyboard"
bgFrame.Position = u2(0, 9, 0, 33)
bgFrame.Size = u2(0, BG_W, 0, BG_H)
bgFrame.BackgroundColor3 = THEME.BgDark
bgFrame.BorderSizePixel = 0
bgFrame.ClipsDescendants = true
corner(bgFrame, 6)
gradient(bgFrame, rgb(16, 16, 22), rgb(22, 22, 30), 90)
bgFrame.Parent = main

local particleLayer = instance("Frame")
particleLayer.Name = "Particles"
particleLayer.Size = u2(1, 0, 1, 0)
particleLayer.BackgroundTransparency = 1
particleLayer.ClipsDescendants = true
particleLayer.ZIndex = 1
particleLayer.Parent = bgFrame

-- moving sheen (light sweep) across the background
local sheen = instance("Frame")
sheen.Name = "Sheen"
sheen.Size = u2(1, 0, 1, 0)
sheen.BackgroundColor3 = rgb(255, 255, 255)
sheen.BorderSizePixel = 0
sheen.ZIndex = 1
sheen.Parent = bgFrame

local sheenGrad = instance("UIGradient")
sheenGrad.Rotation = 18
sheenGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.42, 1),
        NumberSequenceKeypoint.new(0.5, 0.93),
        NumberSequenceKeypoint.new(0.58, 1),
        NumberSequenceKeypoint.new(1, 1),
})
sheenGrad.Offset = v2(-1.5, 0)
sheenGrad.Parent = sheen

ts:Create(sheenGrad, TweenInfo.new(9, enum.EasingStyle.Linear, enum.EasingDirection.Out, -1), { Offset = v2(1.5, 0) }):Play()

-- ------------------------------------------------ key layout
-- spec: n = KeyCode name | t = display text | w = width | ts = text size
--       s = shifted symbol text | sk = real Shift key
local ROWS = {
        { y = 6, h = 26, keys = {
                { n = "Escape", t = "Esc", w = 35, ts = 13 },
                { n = "F1", w = 34, ts = 13 }, { n = "F2", w = 34, ts = 13 },
                { n = "F3", w = 34, ts = 13 }, { n = "F4", w = 34, ts = 13 },
                { n = "F5", w = 34, ts = 13 }, { n = "F6", w = 34, ts = 13 },
                { n = "F7", w = 34, ts = 13 }, { n = "F8", w = 34, ts = 13 },
                { n = "F9", w = 34, ts = 13 }, { n = "F10", w = 34, ts = 13 },
                { n = "F11", w = 34, ts = 13 }, { n = "F12", w = 34, ts = 13 },
                { n = "Delete", t = "Del", w = 62, ts = 13 },
        }},
        { y = 38, h = 34, keys = {
                { n = "Backquote", t = "`", w = 34, ts = 18, s = "~" },
                { n = "One", t = "1", w = 34, ts = 18, s = "!" },
                { n = "Two", t = "2", w = 34, ts = 18, s = "@" },
                { n = "Three", t = "3", w = 34, ts = 18, s = "#" },
                { n = "Four", t = "4", w = 34, ts = 18, s = "$" },
                { n = "Five", t = "5", w = 34, ts = 18, s = "%" },
                { n = "Six", t = "6", w = 34, ts = 18, s = "^" },
                { n = "Seven", t = "7", w = 34, ts = 18, s = "&" },
                { n = "Eight", t = "8", w = 34, ts = 18, s = "*" },
                { n = "Nine", t = "9", w = 34, ts = 18, s = "(" },
                { n = "Zero", t = "0", w = 34, ts = 18, s = ")" },
                { n = "Minus", t = "-", w = 34, ts = 18, s = "_" },
                { n = "Equals", t = "=", w = 34, ts = 18, s = "+" },
                { n = "Backspace", t = "Bksp", w = 63, ts = 14 },
        }},
        { y = 76, h = 34, keys = {
                { n = "Tab", t = "Tab", w = 52, ts = 14 },
                { n = "Q" }, { n = "W" }, { n = "E" }, { n = "R" }, { n = "T" },
                { n = "Y" }, { n = "U" }, { n = "I" }, { n = "O" }, { n = "P" },
                { n = "LeftBracket", t = "[", w = 34, ts = 18, s = "{" },
                { n = "RightBracket", t = "]", w = 34, ts = 18, s = "}" },
                { n = "BackSlash", t = "\\", w = 45, ts = 18, s = "|" },
        }},
        { y = 114, h = 34, keys = {
                { n = "CapsLock", t = "Caps", w = 58, ts = 14 },
                { n = "A" }, { n = "S" }, { n = "D" }, { n = "F" }, { n = "G" },
                { n = "H" }, { n = "J" }, { n = "K" }, { n = "L" },
                { n = "Semicolon", t = ";", w = 34, ts = 18, s = ":" },
                { n = "Quote", t = "'", w = 34, ts = 18, s = '"' },
                { n = "Return", t = "Enter", w = 77, ts = 14 },
        }},
        { y = 152, h = 34, keys = {
                { n = "LeftShift", t = "Shift", w = 76, ts = 14, sk = true },
                { n = "Z" }, { n = "X" }, { n = "C" }, { n = "V" }, { n = "B" },
                { n = "N" }, { n = "M" },
                { n = "Comma", t = ",", w = 34, ts = 18, s = "<" },
                { n = "Period", t = ".", w = 34, ts = 18, s = ">" },
                { n = "Slash", t = "/", w = 34, ts = 18, s = "?" },
                { n = "RightShift", t = "Shift", w = 97, ts = 14, sk = true },
        }},
        { y = 190, h = 34, keys = {
                { n = "LeftControl", t = "Ctrl", w = 52, ts = 14 },
                { n = "LeftAlt", t = "Alt", w = 44, ts = 14 },
                { n = "Space", t = "Space", w = 189, ts = 13 },
                { n = "RightAlt", t = "Alt", w = 40, ts = 14 },
                { n = "RightControl", t = "Ctrl", w = 40, ts = 14 },
                { n = "Left", t = "<", w = 40, ts = 16 },
                { n = "Up", t = "Up", w = 40, ts = 16 },
                { n = "Down", t = "Down", w = 40, ts = 16 },
                { n = "Right", t = ">", w = 40, ts = 16 },
        }},
}

local function makeKey(parent, name, text, x, y, w, h, textSize)
        local b = instance("TextButton")
        b.Name = name
        b.Text = text
        b.AnchorPoint = v2(0.5, 0.5)
        b.Position = u2(0, x + w / 2, 0, y + h / 2)
        b.Size = u2(0, w, 0, h)
        b.BackgroundColor3 = THEME.Key
        b.TextColor3 = THEME.Text
        b.FontFace = F_KEY
        b.TextSize = textSize or 20
        b.AutoButtonColor = false
        b.BorderSizePixel = 0
        b.ZIndex = 2
        corner(b, 7)
        local st = stroke(b, rgb(255, 255, 255), 1)
        b.Parent = parent
        return b, st
end

for _, row in ipairs(ROWS) do
        local x = P
        for _, spec in ipairs(row.keys) do
                local w = spec.w or K
                local h = row.h
                local baseName = spec.n

                local btn, st = makeKey(bgFrame, baseName, spec.t or baseName, x, row.y, w, h, spec.ts or 20)
                keyMeta[btn] = { w = w, h = h }
                table_insert(keyBtns, { btn = btn, spec = spec, stroke = st })
                table_insert(rainbowStrokes, { stroke = st, phase = ((x + w / 2) / BG_W) * 0.45 })

                if spec.s then
                        local sbtn, sst = makeKey(bgFrame, "Sym_" .. baseName, spec.s, x, row.y, w, h, spec.ts or 18)
                        sbtn.Visible = false
                        keyMeta[sbtn] = { w = w, h = h }
                        table_insert(keyBtns, { btn = sbtn, spec = { n = baseName, t = spec.s, ts = spec.ts, sym = true }, stroke = sst })
                        table_insert(rainbowStrokes, { stroke = sst, phase = ((x + w / 2) / BG_W) * 0.45 })
                        table_insert(layerButtons, { btn = btn, layer = "base" })
                        table_insert(layerButtons, { btn = sbtn, layer = "sym" })
                end

                x = x + w + G
        end
end

-- ------------------------------------------------ bottom bar
bottomBar = instance("Frame")
bottomBar.Name = "BottomBar"
bottomBar.Position = u2(0, 9, 0, 268)
bottomBar.Size = u2(0, BG_W, 0, 32)
bottomBar.BackgroundTransparency = 1
bottomBar.Parent = main

local sepB = instance("Frame")
sepB.Size = u2(1, -12, 0, 1)
sepB.Position = u2(0, 6, 0, 0)
sepB.BackgroundColor3 = rgb(72, 72, 98)
sepB.BackgroundTransparency = 0.35
sepB.BorderSizePixel = 0
sepB.Parent = bottomBar

local function bottomBtn(x, w, text, accent)
        local b = instance("TextButton")
        b.Size = u2(0, w, 0, 26)
        b.Position = u2(0, x, 0, 3)
        b.BackgroundColor3 = accent and rgb(44, 30, 74) or THEME.BtnBg
        b.FontFace = F_SMALL_BOLD
        b.TextSize = 13
        b.TextColor3 = THEME.Text
        b.Text = text
        b.AutoButtonColor = false
        b.BorderSizePixel = 0
        corner(b, 6)
        local st = stroke(b, accent and THEME.Stroke or rgb(96, 96, 118), 1)
        b.MouseEnter:Connect(function()
                tween(b, 0.1, { BackgroundColor3 = THEME.BtnHover })
        end)
        b.MouseLeave:Connect(function()
                tween(b, 0.15, { BackgroundColor3 = accent and rgb(44, 30, 74) or THEME.BtnBg })
        end)
        b.Parent = bottomBar
        return b, st
end

-- [A+ | Select Key] frame button
local aplusBtn, aplusSt = bottomBtn(0, 116, "A+  Select Key", true)
aplusStroke = aplusSt

-- pill toggle factory (Enable Shift / RGB)
local function makePill(x, w, label, isOn, onToggle)
        local pill = instance("TextButton")
        pill.Name = label
        pill.Position = u2(0, x, 0, 3)
        pill.Size = u2(0, w, 0, 26)
        pill.BackgroundColor3 = isOn and THEME.PillOn or THEME.PillOff
        pill.Text = ""
        pill.AutoButtonColor = false
        pill.BorderSizePixel = 0
        corner(pill, 13)

        local lbl = instance("TextLabel")
        lbl.BackgroundTransparency = 1
        lbl.Position = u2(0, 10, 0, 0)
        lbl.Size = u2(1, -36, 1, 0)
        lbl.FontFace = F_SMALL_BOLD
        lbl.TextSize = 13
        lbl.TextColor3 = rgb(255, 255, 255)
        lbl.TextXAlignment = enum.TextXAlignment.Left
        lbl.Text = label
        lbl.Parent = pill

        local knob = instance("Frame")
        knob.Size = u2(0, 20, 0, 20)
        knob.Position = isOn and u2(1, -23, 0, 3) or u2(0, 3, 0, 3)
        knob.BackgroundColor3 = rgb(255, 255, 255)
        knob.BorderSizePixel = 0
        corner(knob, 10)
        knob.Parent = pill

        local state = isOn
        local setState
        local function render()
                tween(pill, 0.2, { BackgroundColor3 = state and THEME.PillOn or THEME.PillOff })
                tween(knob, 0.25, { Position = state and u2(1, -23, 0, 3) or u2(0, 3, 0, 3) }, enum.EasingStyle.Quint)
        end

        pill.MouseButton1Click:Connect(function()
                state = not state
                render()
                if onToggle then
                        onToggle(state)
                end
        end)

        setState = function(s)
                if s == state then
                        return
                end
                state = s
                render()
        end

        return pill, setState
end

-- ------------------------------------------------ floating icon (minimized state)
icon = instance("ImageButton")
icon.Name = "FloatingIcon"
icon.AnchorPoint = v2(0.5, 0.5)
icon.Position = u2(0.05, 0, 0.16, 0)
icon.Size = u2(0, 46, 0, 46)
icon.BackgroundColor3 = rgb(24, 24, 32)
icon.Image = avatarUrl
icon.AutoButtonColor = false
icon.BorderSizePixel = 0
icon.Visible = false
icon.ZIndex = 60
corner(icon, 12)
iconStroke = stroke(icon, THEME.Stroke, 1.4)
iconScale = instance("UIScale")
iconScale.Parent = icon
icon.Parent = gui

-- ------------------------------------------------ A+ | Select Key frame (modal)
picker = instance("Frame")
picker.Name = "KeyPicker"
picker.AnchorPoint = v2(0.5, 0.5)
picker.Position = u2(0.5, 0, 0.5, 0)
picker.Size = u2(0, 320, 0, 230)
picker.BackgroundColor3 = rgb(20, 20, 27)
picker.BorderSizePixel = 0
picker.Visible = false
picker.ZIndex = 50
picker.Active = true
corner(picker, 10)
pickerStroke = stroke(picker, THEME.Stroke, 1.2)
pickerScale = instance("UIScale")
pickerScale.Parent = picker
picker.Parent = gui

local pickerTitleBar = instance("Frame")
pickerTitleBar.Name = "TitleBar"
pickerTitleBar.Size = u2(1, 0, 0, 28)
pickerTitleBar.BackgroundTransparency = 1
pickerTitleBar.Active = true
pickerTitleBar.Parent = picker

local pickerTitle = instance("TextLabel")
pickerTitle.Position = u2(0, 10, 0, 0)
pickerTitle.Size = u2(0, 200, 0, 28)
pickerTitle.BackgroundTransparency = 1
pickerTitle.FontFace = F_TITLE
pickerTitle.TextSize = 15
pickerTitle.TextColor3 = THEME.Text
pickerTitle.TextXAlignment = enum.TextXAlignment.Left
pickerTitle.Text = "A+ | Select Key"
pickerTitle.Parent = pickerTitleBar

local pickerClose = instance("TextButton")
pickerClose.Size = u2(0, 26, 0, 22)
pickerClose.Position = u2(1, -32, 0, 3)
pickerClose.BackgroundColor3 = THEME.BtnBg
pickerClose.FontFace = F_GLYPH
pickerClose.TextSize = 12
pickerClose.TextColor3 = THEME.TextDim
pickerClose.Text = "X"
pickerClose.AutoButtonColor = false
pickerClose.BorderSizePixel = 0
corner(pickerClose, 6)
pickerClose.MouseEnter:Connect(function()
        tween(pickerClose, 0.1, { BackgroundColor3 = rgb(202, 42, 42), TextColor3 = rgb(255, 255, 255) })
end)
pickerClose.MouseLeave:Connect(function()
        tween(pickerClose, 0.15, { BackgroundColor3 = THEME.BtnBg, TextColor3 = THEME.TextDim })
end)
pickerClose.Parent = pickerTitleBar

local pickerHint = instance("TextLabel")
pickerHint.Position = u2(0, 12, 0, 34)
pickerHint.Size = u2(1, -24, 0, 40)
pickerHint.BackgroundTransparency = 1
pickerHint.FontFace = F_SMALL
pickerHint.TextSize = 13
pickerHint.TextColor3 = THEME.TextDim
pickerHint.TextWrapped = true
pickerHint.TextXAlignment = enum.TextXAlignment.Left
pickerHint.TextYAlignment = enum.TextYAlignment.Top
pickerHint.Text = "Tap any key on the keyboard to create a floating key, or type a key name below (A, LeftShift, Space, Enter ...)."
pickerHint.Parent = picker

local pickerBoxStroke
pickerBox = instance("TextBox")
pickerBox.Position = u2(0, 60, 0, 82)
pickerBox.Size = u2(0, 200, 0, 40)
pickerBox.BackgroundColor3 = rgb(12, 12, 17)
pickerBox.FontFace = F_SMALL_BOLD
pickerBox.TextSize = 16
pickerBox.TextColor3 = THEME.Text
pickerBox.PlaceholderText = "Key name, e.g.  A"
pickerBox.PlaceholderColor3 = rgb(110, 110, 130)
pickerBox.Text = ""
pickerBox.ClearTextOnFocus = false
pickerBox.BorderSizePixel = 0
corner(pickerBox, 8)
pickerBoxStroke = stroke(pickerBox, rgb(96, 96, 118), 1)
pickerBox.Parent = picker

local pickerCreate = instance("TextButton")
pickerCreate.Position = u2(0, 24, 0, 134)
pickerCreate.Size = u2(0, 130, 0, 34)
pickerCreate.BackgroundColor3 = THEME.BtnBg
pickerCreate.FontFace = F_SMALL_BOLD
pickerCreate.TextSize = 14
pickerCreate.TextColor3 = THEME.Text
pickerCreate.Text = "Create Key"
pickerCreate.AutoButtonColor = false
pickerCreate.BorderSizePixel = 0
corner(pickerCreate, 7)
stroke(pickerCreate, rgb(96, 96, 118), 1)
pickerCreate.MouseEnter:Connect(function()
        tween(pickerCreate, 0.1, { BackgroundColor3 = THEME.BtnHover })
end)
pickerCreate.MouseLeave:Connect(function()
        tween(pickerCreate, 0.15, { BackgroundColor3 = THEME.BtnBg })
end)
pickerCreate.Parent = picker

local pickerPick = instance("TextButton")
pickerPick.Position = u2(0, 166, 0, 134)
pickerPick.Size = u2(0, 130, 0, 34)
pickerPick.BackgroundColor3 = rgb(74, 34, 140)
pickerPick.FontFace = F_SMALL_BOLD
pickerPick.TextSize = 14
pickerPick.TextColor3 = rgb(255, 255, 255)
pickerPick.Text = "Pick on Keyboard"
pickerPick.AutoButtonColor = false
pickerPick.BorderSizePixel = 0
corner(pickerPick, 7)
stroke(pickerPick, THEME.Stroke, 1)
pickerPick.MouseEnter:Connect(function()
        tween(pickerPick, 0.1, { BackgroundColor3 = rgb(96, 48, 170) })
end)
pickerPick.MouseLeave:Connect(function()
        tween(pickerPick, 0.15, { BackgroundColor3 = rgb(74, 34, 140) })
end)
pickerPick.Parent = picker

local pickerTip = instance("TextLabel")
pickerTip.Position = u2(0, 12, 0, 180)
pickerTip.Size = u2(1, -24, 0, 42)
pickerTip.BackgroundTransparency = 1
pickerTip.FontFace = F_SMALL
pickerTip.TextSize = 12
pickerTip.TextColor3 = rgb(120, 120, 140)
pickerTip.TextWrapped = true
pickerTip.TextXAlignment = enum.TextXAlignment.Left
pickerTip.TextYAlignment = enum.TextYAlignment.Top
pickerTip.Text = "Tip: floating keys can be dragged anywhere without limits and are saved automatically. Hold to press, drag to move. Tap the red X badge to delete."
pickerTip.Parent = picker

-- ------------------------------------------------ floating keys folder
keysFolder = instance("Folder")
keysFolder.Name = "FloatingKeys"
keysFolder.Parent = gui

-- =====================================================================
--  KEY PRESS LOGIC
-- =====================================================================
-- Symbol keys ( ! @ # ... ) are sent as Shift + base key, exactly like
-- a real physical keyboard, so every game understands them.
local function smartPress(name, isSym)
        if isSym then
                simulatekeypress(KeyCode.LeftShift)
                simulatekeypress(KeyCode[name])
        else
                local kc = KeyCode[name]
                if kc then
                        simulatekeypress(kc)
                end
        end
end

local function smartRelease(name, isSym)
        if isSym then
                simulatekeyrelease(KeyCode[name])
                simulatekeyrelease(KeyCode.LeftShift)
        else
                local kc = KeyCode[name]
                if kc then
                        simulatekeyrelease(kc)
                end
        end
end

-- =====================================================================
--  PRESS / RELEASE VISUALS + RIPPLE
-- =====================================================================
local function pressVisual(btn)
        local m = keyMeta[btn]
        if not m then
                return
        end
        tween(btn, 0.07, { Size = u2(0, m.w * 0.9, 0, m.h * 0.9), BackgroundColor3 = THEME.KeyDown })
end

local function releaseVisual(btn)
        local m = keyMeta[btn]
        if not m then
                return
        end
        tween(btn, 0.3, { Size = u2(0, m.w, 0, m.h), BackgroundColor3 = THEME.Key }, enum.EasingStyle.Back)
end

local function ripple(btn, color)
        spawn(function()
                pcall(function()
                        local m = keyMeta[btn]
                        if not m or not btn.Parent then
                                return
                        end
                        local r = instance("Frame")
                        r.AnchorPoint = v2(0.5, 0.5)
                        r.Position = u2(0.5, 0, 0.5, 0)
                        r.Size = u2(0, 4, 0, 4)
                        r.BackgroundColor3 = color or rgb(255, 255, 255)
                        r.BackgroundTransparency = 0.45
                        r.BorderSizePixel = 0
                        circleCorner(r)
                        r.Parent = btn
                        local target = math_max(m.w, m.h) * 1.25
                        tween(r, 0.32, { Size = u2(0, target, 0, target), BackgroundTransparency = 1 })
                        delay(0.34, function()
                                r:Destroy()
                        end)
                end)
        end)
end

local function bindHover(btn)
        btn.MouseEnter:Connect(function()
                tween(btn, 0.12, { BackgroundColor3 = THEME.KeyHover })
        end)
        btn.MouseLeave:Connect(function()
                tween(btn, 0.15, { BackgroundColor3 = THEME.Key })
        end)
end

-- =====================================================================
--  SYMBOL LAYER (shift toggles between ` 1 2 ... and ~ ! @ ...)
-- =====================================================================
local function setSymbolLayer(on)
        symbolLayer = on
        for _, e in ipairs(layerButtons) do
                local isSym = (e.layer == "sym")
                e.btn.Visible = (isSym == on)
                if e.btn.Visible then
                        local m = keyMeta[e.btn]
                        e.btn.Size = u2(0, m.w * 0.7, 0, m.h * 0.7)
                        tween(e.btn, 0.22, { Size = u2(0, m.w, 0, m.h) }, enum.EasingStyle.Back)
                end
        end
end

local function toggleSymbolLayer()
        setSymbolLayer(not symbolLayer)
end

-- =====================================================================
--  TOUCH CONTROLS KEEPER (joystick & jump button never disappear)
-- =====================================================================
local touchGui, touchFrame

local function restoreTouchControls()
        if touchGui and not touchGui.Enabled then
                touchGui.Enabled = true
        end
        if touchFrame and not touchFrame.Visible then
                touchFrame.Visible = true
        end
end

local function bindTouchGui(tg)
        touchGui = tg
        touchFrame = tg:FindFirstChild("TouchControlFrame")
        tg:GetPropertyChangedSignal("Enabled"):Connect(function()
                if gui.Parent and not tg.Enabled then
                        tg.Enabled = true
                end
        end)
        if touchFrame then
                touchFrame:GetPropertyChangedSignal("Visible"):Connect(function()
                        if gui.Parent and not touchFrame.Visible then
                                touchFrame.Visible = true
                        end
                end)
        end
        spawn(function()
                while gui.Parent do
                        if not tg.Enabled then
                                tg.Enabled = true
                        end
                        if touchFrame and not touchFrame.Visible then
                                touchFrame.Visible = true
                        end
                        task.wait(0.35)
                end
        end)
end

local function initTouchKeeper()
        local pg = lp:FindFirstChildOfClass("PlayerGui")
        if not pg then
                return
        end
        -- bind every TouchGui that appears (handles destroy + recreate too)
        pg.ChildAdded:Connect(function(child)
                if child.Name == "TouchGui" then
                        bindTouchGui(child)
                end
        end)
        local tg = pg:FindFirstChild("TouchGui")
        if tg then
                bindTouchGui(tg)
        end
end

-- =====================================================================
--  CONFIG SAVE / LOAD
-- =====================================================================
local saveQueued = false

local function packPos(p)
        return { p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset }
end

local function unpackPos(a)
        if type(a) ~= "table" then
                return nil
        end
        local xs, xo, ys, yo = a[1], a[2], a[3], a[4]
        if type(xs) ~= "number" or type(xo) ~= "number" or type(ys) ~= "number" or type(yo) ~= "number" then
                return nil
        end
        return u2(xs, xo, ys, yo)
end

local function collectState()
        local keys = {}
        for _, e in ipairs(floatingKeys) do
                if e.btn.Parent then
                        table_insert(keys, { n = e.name, t = e.text, s = e.sym and true or false, p = packPos(e.btn.Position) })
                end
        end
        return {
                v = 2,
                main = packPos(main.Position),
                icon = packPos(icon.Position),
                picker = packPos(picker.Position),
                rgb = rgbOn,
                shift = enableShift,
                collapsed = collapsed,
                hidden = not keyboardVisible,
                keys = keys,
        }
end

local function saveConfig(manual)
        if not fileOk then
                if manual then
                        toast("Saving is not supported in this executor", THEME.Red)
                end
                return
        end
        local ok = pcall(function()
                writefile(CFG_FILE, http:JSONEncode(collectState()))
        end)
        if manual then
                if ok then
                        toast("Configuration saved", THEME.Green)
                else
                        toast("Save failed", THEME.Red)
                end
        end
end

local function queueSave()
        if not fileOk then
                return
        end
        if saveQueued then
                return
        end
        saveQueued = true
        delay(0.8, function()
                saveQueued = false
                saveConfig(false)
        end)
end

-- =====================================================================
--  FLOATING KEYS (like the "A" key frame)
-- =====================================================================
local createFloatingKey -- forward (used by selection handler)

local function destroyFloatingKey(entry)
        if entry.btn then
                entry.btn:Destroy()
        end
        removeValue(floatingKeys, entry)
        if entry.rs then
                removeValue(rainbowStrokes, entry.rs)
        end
end

createFloatingKey = function(name, display, isSym, pos)
        if not KeyCode[name] then
                return nil
        end
        local btn = instance("TextButton")
        btn.Name = "FloatKey_" .. name
        btn.AnchorPoint = v2(0.5, 0.5)
        if pos then
                btn.Position = pos
        else
                local idx = #floatingKeys
                btn.Position = u2(0.30, 40 + (idx % 7) * 18, 0.62, -20 - (idx % 7) * 16)
        end
        btn.Size = u2(0, 46, 0, 46)
        btn.BackgroundColor3 = rgb(26, 26, 34)
        btn.TextColor3 = THEME.Text
        btn.FontFace = F_FLOAT
        btn.TextSize = 18
        btn.Text = display or name
        btn.AutoButtonColor = false
        btn.BorderSizePixel = 0
        btn.ZIndex = 5
        corner(btn, 10)
        local st = stroke(btn, rgb(255, 255, 255), 1)

        local sc = instance("UIScale")
        sc.Scale = 0
        sc.Parent = btn

        -- close button lives OUTSIDE the key: a small red badge pinned to
        -- the key's top-right corner (still follows the key when dragged)
        local closeBtn = instance("TextButton")
        closeBtn.Name = "Close"
        closeBtn.AnchorPoint = v2(0.5, 0.5)
        closeBtn.Size = u2(0, 18, 0, 18)
        closeBtn.Position = u2(1, 2, 0, -2)
        closeBtn.BackgroundColor3 = rgb(200, 46, 46)
        closeBtn.FontFace = F_GLYPH
        closeBtn.TextSize = 11
        closeBtn.TextColor3 = rgb(255, 255, 255)
        closeBtn.Text = "X"
        closeBtn.AutoButtonColor = false
        closeBtn.BorderSizePixel = 0
        closeBtn.ZIndex = 6
        corner(closeBtn, 9)
        stroke(closeBtn, rgb(30, 30, 40), 1)
        closeBtn.MouseEnter:Connect(function()
                tween(closeBtn, 0.1, { BackgroundColor3 = rgb(232, 78, 66) })
        end)
        closeBtn.MouseLeave:Connect(function()
                tween(closeBtn, 0.15, { BackgroundColor3 = rgb(200, 46, 46) })
        end)
        closeBtn.Parent = btn

        local entry = { btn = btn, name = name, text = display or name, sym = isSym and true or false, scale = sc, stroke = st }
        table_insert(floatingKeys, entry)
        local rs = { stroke = st, phase = math_random() * 0.4 }
        entry.rs = rs
        table_insert(rainbowStrokes, rs)

        closeBtn.MouseButton1Click:Connect(function()
                tween(sc, 0.15, { Scale = 0 }, enum.EasingStyle.Back, enum.EasingDirection.In).Completed:Connect(function()
                        destroyFloatingKey(entry)
                end)
                queueSave()
        end)

        keyMeta[btn] = { w = 46, h = 46 }

        dragify(btn, btn, {
                threshold = 8,
                onBegan = function()
                        pressVisual(btn)
                        ripple(btn)
                        if typing then
                                pickerBox:ReleaseFocus()
                                typing = false
                        end
                        smartPress(entry.name, entry.sym)
                        restoreTouchControls()
                end,
                onMoved = function()
                        smartRelease(entry.name, entry.sym)
                        releaseVisual(btn)
                end,
                onEnd = function(moved)
                        if not moved then
                                smartRelease(entry.name, entry.sym)
                                releaseVisual(btn)
                        else
                                -- free placement: keep the key exactly where
                                -- the user dropped it (no auto-return / clamp)
                                queueSave()
                        end
                end,
        })

        btn.Parent = keysFolder
        tween(sc, 0.3, { Scale = 1 }, enum.EasingStyle.Back)
        return entry
end

-- =====================================================================
--  SELECTION MODE (A+)
-- =====================================================================
local function armSelect()
        selecting = true
        titleText.Text = TITLE_BASE .. "  (Selecting Key)"
        aplusStroke.Color = THEME.Green
        aplusBtn.Text = "Selecting..."
        toast("Tap any key on the keyboard", THEME.Green)
end

local function disarmSelect()
        selecting = false
        titleText.Text = TITLE_BASE
        aplusStroke.Color = THEME.Stroke
        aplusBtn.Text = "A+  Select Key"
end

-- =====================================================================
--  KEY BUTTON WIRING
-- =====================================================================
for _, e in ipairs(keyBtns) do
        local btn, spec = e.btn, e.spec
        bindHover(btn)

        btn.InputBegan:Connect(function(input)
                if input.UserInputType == enum.UserInputType.Touch
                        or input.UserInputType == enum.UserInputType.MouseButton1 then
                        -- selection mode: turn the tapped key into a floating key
                        if selecting then
                                disarmSelect()
                                createFloatingKey(spec.n, spec.t or spec.n, spec.sym, nil)
                                toast('Floating key "' .. (spec.t or spec.n) .. '" created', THEME.Green)
                                return
                        end

                        local function down()
                                if typing then
                                        pickerBox:ReleaseFocus()
                                        typing = false
                                end
                                pressVisual(btn)
                                ripple(btn)
                                if spec.sym then
                                        smartPress(spec.n, true)
                                elseif spec.sk then
                                        if enableShift then
                                                simulatekeypress(KeyCode[spec.n])
                                        end
                                else
                                        smartPress(spec.n, false)
                                end
                                restoreTouchControls()
                        end

                        local function up()
                                releaseVisual(btn)
                                if spec.sym then
                                        smartRelease(spec.n, true)
                                elseif spec.sk then
                                        if enableShift then
                                                simulatekeyrelease(KeyCode[spec.n])
                                        end
                                else
                                        smartRelease(spec.n, false)
                                end
                                -- Shift buttons toggle the symbol layer when "Enable Shift" is off
                                if spec.sk and not enableShift then
                                        toggleSymbolLayer()
                                end
                                restoreTouchControls()
                        end

                        down()
                        local conn
                        conn = input.Changed:Connect(function()
                                if input.UserInputState == enum.UserInputState.End then
                                        conn:Disconnect()
                                        up()
                                end
                        end)
                end
        end)
end

-- =====================================================================
--  TOGGLE PILLS (Enable Shift / RGB)
-- =====================================================================
local function setRGB(on)
        rgbOn = on
        if not on then
                mainStroke.Color = THEME.Stroke
                mainStroke.Transparency = 0
                iconStroke.Color = THEME.Stroke
                pickerStroke.Color = THEME.Stroke
                for _, rsEntry in ipairs(rainbowStrokes) do
                        rsEntry.stroke.Color = rgb(255, 255, 255)
                end
        end
        queueSave()
end

local function setEnableShift(on)
        enableShift = on
        if not on and symbolLayer then
                setSymbolLayer(false)
        end
        queueSave()
end

local shiftPill, shiftPillSet = makePill(124, 118, "Enable Shift", true, function(state)
        setEnableShift(state)
end)
local rgbPill, rgbPillSet = makePill(250, 66, "RGB", true, function(state)
        setRGB(state)
end)

-- =====================================================================
--  KEY PICKER WIRING (A+ frame)
-- =====================================================================
local KEY_ALIASES = {
        enter = "Return", ctrl = "LeftControl", alt = "LeftAlt", shift = "LeftShift",
        esc = "Escape", del = "Delete", capslock = "CapsLock", space = "Space",
        tab = "Tab", win = "Return", left = "Left", right = "Right",
        up = "Up", down = "Down", backquote = "Backquote", grave = "Backquote",
}

local DISPLAY_NAMES = {
        Return = "Enter", LeftControl = "Ctrl", RightControl = "Ctrl",
        LeftAlt = "Alt", RightAlt = "Alt", LeftShift = "Shift", RightShift = "Shift",
        Backquote = "`", Space = "Space",
}

local function tryCreate(raw)
        local name = string_gsub(raw or "", "^%s*(.-)%s*$", "%1")
        if name == "" then
                toast("Enter a key name first", THEME.Red)
                return
        end
        name = KEY_ALIASES[string_lower(name)] or name
        if not KeyCode[name] then
                toast("Unknown key: " .. name, THEME.Red)
                return
        end
        local disp = DISPLAY_NAMES[name] or name
        createFloatingKey(name, disp, false, nil)
        toast('Floating key "' .. disp .. '" created', THEME.Green)
        queueSave()
end

pickerBox.Focused:Connect(function()
        typing = true
        tween(pickerBoxStroke, 0.15, { Color = THEME.Green })
end)

pickerBox.FocusLost:Connect(function(enterPressed)
        typing = false
        tween(pickerBoxStroke, 0.2, { Color = rgb(96, 96, 118) })
        if enterPressed then
                tryCreate(pickerBox.Text)
        end
end)

pickerCreate.MouseButton1Click:Connect(function()
        tryCreate(pickerBox.Text)
end)

pickerPick.MouseButton1Click:Connect(function()
        picker.Visible = false
        armSelect()
end)

pickerClose.MouseButton1Click:Connect(function()
        picker.Visible = false
end)

aplusBtn.MouseButton1Click:Connect(function()
        if selecting then
                disarmSelect()
                return
        end
        local vis = not picker.Visible
        picker.Visible = vis
        if vis then
                pickerScale.Scale = 0.6
                tween(pickerScale, 0.32, { Scale = 1 }, enum.EasingStyle.Back)
        end
end)

-- =====================================================================
--  WINDOW CONTROLS (close / minimize / collapse)
-- =====================================================================
closeBtn.MouseButton1Click:Connect(function()
        saveConfig(false)
        restoreTouchControls()
        tween(mainScale, 0.18, { Scale = 0 }, enum.EasingStyle.Back, enum.EasingDirection.In).Completed:Connect(function()
                gui:Destroy()
        end)
end)

local function showKeyboard()
        keyboardVisible = true
        icon.Visible = false
        main.Visible = true
        mainScale.Scale = 0.55
        tween(mainScale, 0.4, { Scale = 1 }, enum.EasingStyle.Back)
        queueSave()
end

local function hideKeyboard()
        keyboardVisible = false
        local t = tween(mainScale, 0.22, { Scale = 0 }, enum.EasingStyle.Back, enum.EasingDirection.In)
        t.Completed:Connect(function()
                if not keyboardVisible and gui.Parent then
                        main.Visible = false
                        icon.Visible = true
                        iconScale.Scale = 0.4
                        tween(iconScale, 0.35, { Scale = 1 }, enum.EasingStyle.Back)
                end
        end)
        queueSave()
end

minBtn.MouseButton1Click:Connect(function()
        hideKeyboard()
end)

local windowBusy = false

local function setCollapsed(c, instant)
        collapsed = c
        if instant then
                main.Size = c and u2(0, MAIN_W, 0, 38) or u2(0, MAIN_W, 0, MAIN_H)
                bgFrame.Visible = not c
                bottomBar.Visible = not c
                return
        end
        windowBusy = true
        if c then
                local t = tween(main, 0.45, { Size = u2(0, MAIN_W, 0, 38) }, enum.EasingStyle.Quint)
                t.Completed:Connect(function()
                        bgFrame.Visible = false
                        bottomBar.Visible = false
                        windowBusy = false
                end)
        else
                bgFrame.Visible = true
                bottomBar.Visible = true
                local t = tween(main, 0.45, { Size = u2(0, MAIN_W, 0, MAIN_H) }, enum.EasingStyle.Quint)
                t.Completed:Connect(function()
                        windowBusy = false
                end)
        end
        queueSave()
end

winBtn.MouseButton1Click:Connect(function()
        if windowBusy then
                return
        end
        setCollapsed(not collapsed, false)
end)

-- drag: main window (via top bar), floating icon, picker (via its title bar)
dragify(topBar, main, {
        onEnd = function(moved)
                if moved then
                        clampToScreen(main)
                        queueSave()
                end
        end,
})
dragify(icon, icon, {
        threshold = 8,
        onEnd = function(moved)
                if not moved then
                        showKeyboard()
                else
                        -- free placement: keep the mini-box exactly where
                        -- the user dropped it (no auto-return / clamp)
                        queueSave()
                end
        end,
})
dragify(pickerTitleBar, picker, {
        onEnd = function(moved)
                if moved then
                        clampToScreen(picker)
                        queueSave()
                end
        end,
})

-- =====================================================================
--  SAVE / LOAD BUTTONS + CONFIG APPLY
-- =====================================================================
local function applyState(d)
        -- remove existing floating keys first (fresh apply)
        for i = #floatingKeys, 1, -1 do
                destroyFloatingKey(floatingKeys[i])
        end

        local function applyPos(el, key)
                local p = unpackPos(d[key])
                if p and el then
                        el.Position = p
                end
        end
        applyPos(main, "main")
        applyPos(icon, "icon")
        applyPos(picker, "picker")

        if type(d.rgb) == "boolean" then
                rgbOn = d.rgb
                rgbPillSet(d.rgb)
                if not d.rgb then
                        setRGB(false)
                end
        end
        if type(d.shift) == "boolean" then
                enableShift = d.shift
                shiftPillSet(d.shift)
        end
        if type(d.keys) == "table" then
                for _, k in ipairs(d.keys) do
                        if type(k) == "table" and type(k.n) == "string" and KeyCode[k.n] then
                                createFloatingKey(k.n, type(k.t) == "string" and k.t or k.n, k.s == true, unpackPos(k.p))
                        end
                end
        end
        if d.collapsed == true then
                setCollapsed(true, true)
        elseif d.collapsed == false and collapsed then
                setCollapsed(false, true)
        end
        if d.hidden == true then
                keyboardVisible = false
                main.Visible = false
                icon.Visible = true
                iconScale.Scale = 1
        elseif d.hidden == false and not keyboardVisible then
                keyboardVisible = true
                icon.Visible = false
                main.Visible = true
                mainScale.Scale = 1
        end
end

local function loadConfigApply(manual)
        if not fileOk then
                if manual then
                        toast("Config files unsupported in this executor", THEME.Red)
                end
                return
        end
        local ok, data = pcall(function()
                return http:JSONDecode(readfile(CFG_FILE))
        end)
        if not ok or type(data) ~= "table" then
                if manual then
                        toast("No saved config found", THEME.Red)
                end
                return
        end
        pcall(function()
                applyState(data)
        end)
        if manual then
                toast("Configuration loaded", THEME.Green)
        end
end

local saveBtn = bottomBtn(449, 56, "Save", false)
saveBtn.MouseButton1Click:Connect(function()
        saveConfig(true)
end)

local loadBtn = bottomBtn(511, 56, "Load", false)
loadBtn.MouseButton1Click:Connect(function()
        loadConfigApply(true)
end)

-- =====================================================================
--  RAINBOW ENGINE
-- =====================================================================
local mounted = false

rainbowConn = rs.RenderStepped:Connect(function(dt)
        if mounted and not gui.Parent then
                rainbowConn:Disconnect()
                return
        end
        hue = (hue + dt * 0.09) % 1
        if rgbOn then
                mainStroke.Color = hsv(hue, 1, 1)
                iconStroke.Color = hsv((hue + 0.5) % 1, 1, 1)
                pickerStroke.Color = hsv((hue + 0.25) % 1, 1, 1)
                strokeAcc = strokeAcc + dt
                if strokeAcc >= 0.06 then
                        strokeAcc = 0
                        for i = 1, #rainbowStrokes do
                                local rsEntry = rainbowStrokes[i]
                                rsEntry.stroke.Color = hsv((hue + rsEntry.phase) % 1, 1, 1)
                        end
                end
                if selecting then
                        mainStroke.Transparency = 0.25 + 0.35 * (math_sin(os.clock() * 7) + 1) / 2
                elseif mainStroke.Transparency ~= 0 then
                        mainStroke.Transparency = 0
                end
        end
end)

-- =====================================================================
--  BACKGROUND PARTICLES & TWINKLE STARS
-- =====================================================================
local PARTICLE_COLORS = {
        rgb(158, 0, 255), rgb(255, 64, 200), rgb(0, 190, 255),
        rgb(96, 128, 255), rgb(255, 255, 255),
}

local function spawnParticle(startY)
        local p = instance("Frame")
        p.Name = "Particle"
        p.BorderSizePixel = 0
        p.AnchorPoint = v2(0.5, 0.5)
        local size = 3 + math_random() * 5
        p.Size = u2(0, size, 0, size)
        p.BackgroundColor3 = PARTICLE_COLORS[math_random(1, #PARTICLE_COLORS)]
        p.BackgroundTransparency = 1
        p.ZIndex = 1
        circleCorner(p)
        local startX = math_random() * (BG_W - 20) + 10
        p.Position = u2(0, startX, 0, startY or (BG_H + 8))
        p.Parent = particleLayer

        local dur = 4.5 + math_random() * 5
        local drift = math_random() * 60 - 30
        tween(p, 0.6, { BackgroundTransparency = 0.4 + math_random() * 0.25 })
        delay(math_max(0.1, dur - 1.3), function()
                if p.Parent then
                        tween(p, 1.2, { BackgroundTransparency = 1 })
                end
        end)
        local move = tween(p, dur, { Position = u2(0, startX + drift, 0, -8) }, enum.EasingStyle.Linear)
        move.Completed:Connect(function()
                p:Destroy()
                -- do not respawn after the GUI is destroyed
                if particleLayer.Parent then
                        spawnParticle(nil)
                end
        end)
end

for _ = 1, 14 do
        spawnParticle(math_random() * (BG_H - 20) + 6)
end

for _ = 1, 9 do
        local s = 2 + math_random() * 2
        local t = instance("Frame")
        t.Name = "Star"
        t.BorderSizePixel = 0
        t.AnchorPoint = v2(0.5, 0.5)
        t.Size = u2(0, s, 0, s)
        t.BackgroundColor3 = rgb(255, 255, 255)
        t.BackgroundTransparency = 0.5
        t.ZIndex = 1
        circleCorner(t)
        t.Position = u2(math_random() * 0.9 + 0.05, 0, math_random() * 0.85 + 0.07, 0)
        t.Parent = particleLayer
        local dur = 0.9 + math_random() * 1.4
        local ti = TweenInfo.new(dur, enum.EasingStyle.Sine, enum.EasingDirection.InOut, -1, true)
        ts:Create(t, ti, { BackgroundTransparency = 0.12, Size = u2(0, s * 2.2, 0, s * 2.2) }):Play()
end

-- =====================================================================
--  CLEANUP ON DESTROY
-- =====================================================================
gui.Destroying:Connect(function()
        if rainbowConn then
                rainbowConn:Disconnect()
        end
        if dragConn then
                dragConn:Disconnect()
        end
end)

-- =====================================================================
--  PARENT TO COREGUI (executor-safe, same logic as the original script)
-- =====================================================================
do
        local coregui = game:GetService("CoreGui")
        local parent
        local hiddenui = get_hidden_gui or gethui
        if hiddenui then
                parent = hiddenui()
        elseif (not is_sirhurt_closure) and (syn and syn.protect_gui) then
                syn.protect_gui(gui)
                parent = cloneref(coregui)
        elseif coregui then
                parent = cloneref(coregui:FindFirstChild("RobloxGui") or coregui)
        else
                gui.DisplayOrder = 2147483647
                parent = cloneref(lp:FindFirstChildOfClass("PlayerGui"))
        end

        if parent then
                local old = parent:FindFirstChild("DeltaKeyboardV2")
                if old and old ~= gui then
                        old:Destroy()
                end
                gui.Parent = parent
                mounted = true
        end
end

-- =====================================================================
--  AUTO-LOAD + INTRO ANIMATION
-- =====================================================================
if fileOk then
        loadConfigApply(false)
end

initTouchKeeper()

mainScale.Scale = 0
if keyboardVisible then
        delay(0.1, function()
                tween(mainScale, 0.5, { Scale = 1 }, enum.EasingStyle.Back)
        end)
else
        iconScale.Scale = 1
end
