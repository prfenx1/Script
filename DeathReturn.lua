local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-- ===== reload guard =====
local running = true
local drawings = {}
local prevStop = rawget(getfenv(), "__DR_STOP")
if prevStop then pcall(prevStop) end

-- ===== state =====
local S = {
    lastAlive = nil, deathPos = nil, wasAlive = false, pendingAuto = false, busy = false,
    status = "Waiting for character...", dist = nil, tpInfo = "-",
    auto = false, hotkey = true, marker = true, delay = 0.5,
    collapsed = false, mouseSrc = "none",
}

local function opt(id, default)
    local ok, v = pcall(UI.GetValue, id)
    if ok and v ~= nil then return v end
    return default
end

-- ===== core (unchanged) =====
local function getParts()
    local char = LocalPlayer.Character
    if not char then return nil, nil end
    return char:FindFirstChild("HumanoidRootPart"), char:FindFirstChild("Humanoid")
end

local function teleportTo(cf)
    local hrp = getParts()
    if not hrp then return false, "no character" end
    local target = cf.Position
    pcall(function() hrp.CFrame = cf end)
    wait(0.05)
    local ok, p = pcall(function() return hrp.Position end)
    if ok and (p - target).Magnitude < 6 then return true, "CFrame" end
    pcall(function() hrp.Position = target end)
    wait(0.05)
    ok, p = pcall(function() return hrp.Position end)
    if ok and (p - target).Magnitude < 6 then return true, "Position" end
    return false, "writes had no effect"
end

local function returnToDeath()
    if S.busy then return end
    if not S.deathPos then S.status = "No death saved yet"; return end
    S.busy = true
    local good, how = teleportTo(S.deathPos)
    S.busy = false
    S.status = good and ("Returned (" .. how .. ")") or "Teleport failed"
    S.tpInfo = good and ("OK via " .. how) or how
end

local function clearDeath()
    S.deathPos, S.pendingAuto, S.dist = nil, false, nil
    S.status = "Cleared"
end

local function saveHere()
    local hrp = getParts()
    if hrp then S.deathPos = hrp.CFrame; S.status = "Saved current position" end
end

local function testTeleport()
    local hrp = getParts()
    if not hrp then S.status = "No character"; return end
    local good, how = teleportTo(hrp.CFrame + Vector3.new(0, 15, 0))
    S.tpInfo = good and ("Test OK via " .. how) or ("Test failed: " .. how)
end

local function track()
    local hrp, hum = getParts()
    local alive = hrp ~= nil and hum ~= nil and hum.Health > 0
    if alive then
        if not S.wasAlive then
            S.wasAlive = true
            S.status = "Alive"
            if S.pendingAuto and S.deathPos and S.auto then
                task.spawn(function() wait(S.delay); returnToDeath() end)
            end
            S.pendingAuto = false
        end
        S.lastAlive = hrp.CFrame
        if S.deathPos then
            S.dist = math.floor((hrp.Position - S.deathPos.Position).Magnitude)
        end
    elseif S.wasAlive then
        S.wasAlive = false
        if S.lastAlive then
            S.deathPos, S.pendingAuto = S.lastAlive, true
            S.status = "Died - position saved"
        end
    end
end

-- ===== config (tweak if text looks off in your build) =====
local FONT = nil          -- try 0, 1, 2 or 3 if you want a different font
local CHAR_W = 0.52       -- average char width / font size, used to centre text

-- ===== palette =====
local PAL = {
    bg = {16, 17, 22},     header = {24, 26, 34},  box = {26, 28, 38},   boxHi = {38, 41, 56},
    line = {58, 62, 82},   accent = {96, 132, 255}, accentHi = {128, 160, 255},
    btn = {34, 37, 50},    btnHi = {50, 55, 78},
    danger = {52, 28, 34}, dangerHi = {110, 40, 52},
    text = {232, 234, 244}, dim = {130, 136, 160}, faint = {86, 90, 112},
    on = {70, 210, 120},   red = {238, 80, 90},    amber = {240, 184, 60},
    white = {255, 255, 255}, black = {0, 0, 0},
}

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end
local function cut(s, n) s = tostring(s); if #s > n then return s:sub(1, n - 2) .. ".." end return s end

-- ===== drawing helpers (object-keyed caches: writes only on change) =====
local function put(o, k, v) if o then pcall(function() o[k] = v end) end end
local function make(kind, props)
    local ok, o = pcall(Drawing.new, kind)
    if not ok or not o then return nil end
    for k, v in pairs(props) do put(o, k, v) end
    drawings[#drawings + 1] = o
    return o
end

local pc = {}   -- pc[obj][prop] = last value
local function setp(o, prop, v)
    if not o then return end
    local t = pc[o]
    if not t then t = {}; pc[o] = t end
    if t[prop] ~= v then t[prop] = v; put(o, prop, v) end
end
local function setc(o, c)
    if not o then return end
    local key = math.floor(c[1]) * 65536 + math.floor(c[2]) * 256 + math.floor(c[3])
    local t = pc[o]
    if not t then t = {}; pc[o] = t end
    if t.col ~= key then t.col = key; put(o, "Color", Color3.fromRGB(math.floor(c[1]), math.floor(c[2]), math.floor(c[3]))) end
end

local function rect(col, z, filled, w, h)
    local o = make("Square", { Color = rgb(col), Filled = filled ~= false, ZIndex = z,
        Transparency = 1, Thickness = 1, Visible = false })
    if w then put(o, "Size", Vector2.new(w, h)) end
    return o
end
local function text(size, col, z)
    local props = { Size = size, FontSize = size, Color = rgb(col), Outline = false,
        Center = false, ZIndex = z or 6, Transparency = 1, Visible = false }
    if FONT then props.Font = FONT end
    return make("Text", props)
end

-- left-aligned text, vertically centred in a row of height h
local function textY(size, by, h) return by + math.floor((h - size) / 2) - 1 end
-- horizontally centred position for a static string
local function centerX(str, size, bx, w)
    return bx + math.floor((w - #str * size * CHAR_W) / 2)
end

-- ===== geometry =====
local P = { x = opt("dr_x", 60), y = opt("dr_y", 220), w = 280 }
local HEAD_H, FULL_H = 30, 392
local INFO_Y, INFO_H = 40, 82
local curH = FULL_H

-- chrome
local shadow = rect(PAL.black, 1, true)
put(shadow, "Transparency", 0.45)
local bg = rect(PAL.bg, 2, true)
local border = rect(PAL.line, 4, false)
local header = rect(PAL.header, 3, true, P.w, HEAD_H)
local accentLine = rect(PAL.accent, 4, true, P.w, 2)
local titleTxt = text(14, PAL.text); put(titleTxt, "Text", "DEATH RETURN")
local stSq = rect(PAL.amber, 5, true, 8, 8)
local stTxt = text(12, PAL.dim)

-- info box
local infoBox = rect(PAL.box, 3, true, P.w - 20, INFO_H)
local infoBd = rect(PAL.line, 4, false, P.w - 20, INFO_H)
local infoBar = rect(PAL.amber, 5, true, 3, INFO_H - 2)
local infoLbl, infoVal = {}, {}
local labels = { "STATUS", "SAVED", "DIST", "TELEPORT" }
for i = 1, 4 do
    infoLbl[i] = text(11, PAL.dim); put(infoLbl[i], "Text", labels[i])
    infoVal[i] = text(13, PAL.text)
end

-- widgets
local widgets = {}
local function addW(o)
    o.parts = {}
    local function add(d) o.parts[#o.parts + 1] = d; return d end
    if o.kind == "button" then
        o.rect = add(rect(o.base, 3, true, o.w, o.h))
        o.bd = add(rect(PAL.line, 4, false, o.w, o.h))
        o.txt = add(text(o.fs or 13, o.tc or PAL.text)); put(o.txt, "Text", o.label)
    elseif o.kind == "toggle" then
        o.rect = add(rect(PAL.box, 3, true, o.w, o.h))
        o.bd = add(rect(PAL.line, 4, false, o.w, o.h))
        o.cb1 = add(rect(PAL.line, 4, false, 14, 14))
        o.cb2 = rect(PAL.on, 5, true, 8, 8)   -- visibility handled separately
        o.txt = add(text(13, PAL.text)); put(o.txt, "Text", o.label)
    elseif o.kind == "row" then
        o.rect = add(rect(PAL.box, 3, true, o.w, o.h))
        o.bd = add(rect(PAL.line, 4, false, o.w, o.h))
        o.txt = add(text(13, PAL.text))
    else -- label
        o.txt = add(text(o.fs or 11, o.tc or PAL.faint)); put(o.txt, "Text", o.label)
    end
    widgets[#widgets + 1] = o
    return o
end

local btnMin = addW({ kind = "button", label = "-", fs = 14, ox = P.w - 26, oy = 5, w = 20, h = 20,
    cb = function() S.collapsed = not S.collapsed end, body = false, base = PAL.btn, hover = PAL.btnHi })

addW({ kind = "button", label = "RETURN TO DEATH POSITION", ox = 10, oy = 132, w = P.w - 20, h = 36,
    cb = function() task.spawn(returnToDeath) end, body = true,
    base = PAL.accent, hover = PAL.accentHi, tc = PAL.white, fs = 14 })
addW({ kind = "button", label = "Save here", ox = 10, oy = 176, w = 125, h = 30,
    cb = saveHere, body = true, base = PAL.btn, hover = PAL.btnHi })
addW({ kind = "button", label = "Clear", ox = 145, oy = 176, w = 125, h = 30,
    cb = clearDeath, body = true, base = PAL.danger, hover = PAL.dangerHi })
addW({ kind = "button", label = "Test teleport (+15 up)", ox = 10, oy = 214, w = P.w - 20, h = 30,
    cb = function() task.spawn(testTeleport) end, body = true, base = PAL.btn, hover = PAL.btnHi })
addW({ kind = "label", label = "OPTIONS", ox = 12, oy = 254, w = 100, h = 12, body = true })
addW({ kind = "toggle", label = "Auto return on respawn", ox = 10, oy = 270, w = P.w - 20, h = 26,
    cb = function() S.auto = not S.auto end, state = function() return S.auto end, body = true })
addW({ kind = "toggle", label = "Hotkey (G)", ox = 10, oy = 300, w = P.w - 20, h = 26,
    cb = function() S.hotkey = not S.hotkey end, state = function() return S.hotkey end, body = true })
addW({ kind = "toggle", label = "World marker", ox = 10, oy = 330, w = P.w - 20, h = 26,
    cb = function() S.marker = not S.marker end, state = function() return S.marker end, body = true })
local delayRow = addW({ kind = "row", ox = 10, oy = 360, w = P.w - 20, h = 26, body = true })
addW({ kind = "button", label = "-", fs = 14, ox = P.w - 74, oy = 363, w = 28, h = 20,
    cb = function() S.delay = math.max(0, math.floor((S.delay - 0.1) * 10 + 0.5) / 10) end,
    body = true, base = PAL.btn, hover = PAL.btnHi })
addW({ kind = "button", label = "+", fs = 14, ox = P.w - 42, oy = 363, w = 28, h = 20,
    cb = function() S.delay = math.min(5, math.floor((S.delay + 0.1) * 10 + 0.5) / 10) end,
    body = true, base = PAL.btn, hover = PAL.btnHi })

-- world marker (square reticle)
local mBox = make("Square", { Size = Vector2.new(14, 14), Thickness = 2, Filled = false,
    Color = rgb(PAL.red), ZIndex = 5, Visible = false })
local mDot = make("Square", { Size = Vector2.new(4, 4), Filled = true,
    Color = rgb(PAL.red), ZIndex = 5, Visible = false })
local mLabel = text(13, PAL.text, 6)

local function layoutW(wd)
    local bx, by = P.x + wd.ox, P.y + wd.oy
    if wd.rect then put(wd.rect, "Position", Vector2.new(bx, by)) end
    if wd.bd then put(wd.bd, "Position", Vector2.new(bx, by)) end
    if wd.kind == "button" then
        local fs = wd.fs or 13
        put(wd.txt, "Position", Vector2.new(centerX(wd.label, fs, bx, wd.w), textY(fs, by, wd.h)))
    elseif wd.kind == "toggle" then
        local cy = by + (wd.h - 14) / 2
        put(wd.cb1, "Position", Vector2.new(bx + 6, cy))
        put(wd.cb2, "Position", Vector2.new(bx + 9, cy + 3))
        put(wd.txt, "Position", Vector2.new(bx + 28, textY(13, by, wd.h)))
    elseif wd.kind == "row" then
        put(wd.txt, "Position", Vector2.new(bx + 8, textY(13, by, wd.h)))
    else
        put(wd.txt, "Position", Vector2.new(bx, by))
    end
end

local function layout()
    local x, y = P.x, P.y
    put(shadow, "Position", Vector2.new(x + 4, y + 4))
    put(bg, "Position", Vector2.new(x, y)); put(border, "Position", Vector2.new(x, y))
    put(header, "Position", Vector2.new(x, y))
    put(accentLine, "Position", Vector2.new(x, y + HEAD_H - 2))
    put(titleTxt, "Position", Vector2.new(x + 10, textY(14, y, HEAD_H - 2)))
    put(stSq, "Position", Vector2.new(x + P.w - 96, y + 11))
    put(stTxt, "Position", Vector2.new(x + P.w - 83, textY(12, y, HEAD_H - 2)))
    put(infoBox, "Position", Vector2.new(x + 10, y + INFO_Y))
    put(infoBd, "Position", Vector2.new(x + 10, y + INFO_Y))
    put(infoBar, "Position", Vector2.new(x + 11, y + INFO_Y + 1))
    for i = 1, 4 do
        local ry = y + INFO_Y + 6 + (i - 1) * 18
        put(infoLbl[i], "Position", Vector2.new(x + 22, ry + 1))
        put(infoVal[i], "Position", Vector2.new(x + 86, ry))
    end
    for _, wd in ipairs(widgets) do layoutW(wd) end
end

local function applyHeight(h)
    if pc.ah ~= h then
        pc.ah = h
        put(bg, "Size", Vector2.new(P.w, h)); put(border, "Size", Vector2.new(P.w, h))
        put(shadow, "Size", Vector2.new(P.w, h))
    end
end

-- ===== mouse (unchanged) =====
local getMouse
do
    local function try(f)
        local ok, a, b = pcall(f)
        if ok and a ~= nil then
            if type(a) == "number" and type(b) == "number" then return a, b end
            local ok2, x, y = pcall(function() return a.X, a.Y end)
            if ok2 and type(x) == "number" then return x, y end
        end
    end
    local srcs = {
        { "GetMouseLocation", function() return UIS:GetMouseLocation() end, 0 },
        { "Player:GetMouse", function() local m = LocalPlayer:GetMouse(); return m.X, m.Y end, 36 },
    }
    getMouse = function()
        for _, s in ipairs(srcs) do
            local x, y = try(s[2])
            if x then S.mouseSrc = s[1]; return x, y + (opt("dr_moy", 0)) end
        end
        S.mouseSrc = "none"
        return nil, nil
    end
end

local function inside(mx, my, x, y, w, h)
    return mx >= x and mx <= x + w and my >= y and my <= y + h
end

-- ===== native backup tab (unchanged) =====
UI.AddTab("Death Return", function(tab)
    local s = tab:Section("Panel", "Left")
    s:Toggle("dr_show", "Show panel", true)
    s:Toggle("dr_hud", "Show world marker", true)
    s:Button("Reset panel position", function() P.x, P.y = 60, 220; layout() end)
    s:SliderInt("dr_moy", "Mouse Y offset (calibrate)", -60, 60, 0)
    s:Text("Mouse source: " .. S.mouseSrc)
    s:Text("If clicks land off-target, adjust the offset.")
end)

-- ===== main loop =====
local prevDown, dragging, prevKey = false, false, false
local dragX, dragY = 0, 0
local nextTrack, lastSig = 0, nil
applyHeight(FULL_H)
layout()

local function setGroupVis(wd, v)
    for _, o in ipairs(wd.parts) do setp(o, "Visible", v) end
end

task.spawn(function()
    while running do
        local ok, err = pcall(function()
            local now = tick()
            if now >= nextTrack then nextTrack = now + 0.1; track() end

            local dp = S.deathPos
            local show = opt("dr_show", true) == true
            local collapsed = S.collapsed

            -- hotkey
            local kd = S.hotkey and iskeypressed(0x47) and isrbxactive()
            if kd and not prevKey then task.spawn(returnToDeath) end
            prevKey = kd

            -- world marker
            if S.marker and dp and opt("dr_hud", true) == true then
                local sp, on = WorldToScreen(dp.Position)
                if on then
                    put(mBox, "Position", Vector2.new(sp.X - 7, sp.Y - 7))
                    put(mDot, "Position", Vector2.new(sp.X - 2, sp.Y - 2))
                    local str = "DEATH" .. (S.dist and (" " .. S.dist .. "m") or "")
                    setp(mLabel, "Text", str)
                    put(mLabel, "Position", Vector2.new(sp.X - math.floor(#str * 13 * CHAR_W / 2), sp.Y - 28))
                end
                setp(mBox, "Visible", on); setp(mDot, "Visible", on); setp(mLabel, "Visible", on)
            else
                setp(mBox, "Visible", false); setp(mDot, "Visible", false); setp(mLabel, "Visible", false)
            end

            -- visibility: only re-applied when show/collapse state changes
            curH = collapsed and HEAD_H or FULL_H
            local sig = (show and 1 or 0) + (collapsed and 2 or 0)
            if sig ~= lastSig then
                lastSig = sig
                applyHeight(curH)
                for _, o in ipairs({ shadow, bg, border, header, accentLine, titleTxt, stSq, stTxt }) do
                    setp(o, "Visible", show)
                end
                local infoV = show and not collapsed
                for _, o in ipairs({ infoBox, infoBd, infoBar }) do setp(o, "Visible", infoV) end
                for i = 1, 4 do setp(infoLbl[i], "Visible", infoV); setp(infoVal[i], "Visible", infoV) end
                for _, wd in ipairs(widgets) do
                    setGroupVis(wd, show and (not wd.body or not collapsed))
                end
                if not (show and not collapsed) then
                    for _, wd in ipairs(widgets) do if wd.cb2 then setp(wd.cb2, "Visible", false) end end
                end
                setp(btnMin.txt, "Text", collapsed and "+" or "-")
                put(btnMin.txt, "Position", Vector2.new(
                    centerX(collapsed and "+" or "-", 14, P.x + btnMin.ox, btnMin.w), textY(14, P.y + btnMin.oy, btnMin.h)))
            end
            if not show then prevDown, dragging = false, false; return end

            -- status
            local dotC, stT
            if S.wasAlive then dotC, stT = PAL.on, "ALIVE"
            elseif dp and S.pendingAuto then dotC, stT = PAL.red, "DEAD"
            else dotC, stT = PAL.amber, "IDLE" end
            setc(stSq, dotC); setc(infoBar, dotC)
            setp(stTxt, "Text", stT)

            -- input
            local mx, my = getMouse()
            local down = ismouse1pressed() and isrbxactive()
            local clicked = down and not prevDown
            prevDown = down

            if mx then
                if clicked and inside(mx, my, P.x, P.y, P.w - 32, HEAD_H) then
                    dragging, dragX, dragY = true, mx - P.x, my - P.y
                end
                if not down then dragging = false end
                if dragging then
                    local nx, ny = mx - dragX, my - dragY
                    if nx ~= P.x or ny ~= P.y then
                        P.x, P.y = nx, ny; layout()
                        put(btnMin.txt, "Position", Vector2.new(
                            centerX(collapsed and "+" or "-", 14, P.x + btnMin.ox, btnMin.w), textY(14, P.y + btnMin.oy, btnMin.h)))
                    end
                end
            end

            if collapsed then
                if mx and clicked and inside(mx, my, P.x + btnMin.ox, P.y + btnMin.oy, btnMin.w, btnMin.h) then
                    task.spawn(btnMin.cb)
                end
                return
            end

            -- info text (writes only on change)
            setp(infoVal[1], "Text", cut(S.status, 24))
            setp(infoVal[2], "Text", dp and string.format("%d, %d, %d",
                dp.Position.X, dp.Position.Y, dp.Position.Z) or "none")
            setp(infoVal[3], "Text", S.dist and (S.dist .. " m") or "--")
            setp(infoVal[4], "Text", cut(mx and S.tpInfo or "Mouse API unavailable!", 24))
            setp(delayRow.txt, "Text", string.format("Auto delay: %.1fs", S.delay))

            -- widgets
            for _, wd in ipairs(widgets) do
                if wd.cb then
                    local hover = mx and not dragging and inside(mx, my, P.x + wd.ox, P.y + wd.oy, wd.w, wd.h)
                    if wd.kind == "button" then
                        local c = hover and (down and PAL.btn or wd.hover) or wd.base
                        if hover and down and wd.base == PAL.accent then c = PAL.accent end
                        setc(wd.rect, c)
                        setc(wd.bd, hover and PAL.accentHi or PAL.line)
                    elseif wd.kind == "toggle" then
                        local st = wd.state() == true
                        setc(wd.rect, hover and PAL.boxHi or PAL.box)
                        setc(wd.bd, hover and PAL.accentHi or PAL.line)
                        setc(wd.cb1, st and PAL.on or PAL.line)
                        setp(wd.cb2, "Visible", st)
                    end
                    if clicked and hover then task.spawn(wd.cb) end
                elseif wd.kind == "toggle" then
                    setp(wd.cb2, "Visible", wd.state() == true)
                end
            end
        end)
        if not ok then S.status = "Error: " .. tostring(err) end
        wait(0.03)
    end
end)

getfenv().__DR_STOP = function()
    running = false
    for _, d in ipairs(drawings) do pcall(function() d:Remove() end) end
end

notify("Death Return loaded. Drag the header.", "Death Return", 3)
