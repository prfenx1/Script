-- Classic Sword Reach v4.2 | Matcha
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local S = {
    enabled = false, length = 12, width = 1, thickness = 2,
    showBox = true, axis = 3, -- axis: 1=X, 2=Y, 3=Z (which handle axis is the blade)
    px = 300, py = 120,
}
local AXIS_NAME = {"X", "Y", "Z"}

local okV, vp = pcall(function() return workspace.CurrentCamera.ViewportSize end)
if okV and vp and vp.X > 0 then
    S.px = math.floor(vp.X * 0.65)
    S.py = math.floor(vp.Y * 0.2)
end

local running = true
local originals = {} -- [handle] = real original Size, captured once, never overwritten
local lastErr, writeStatus, mouseMethod = "none", "no sword", "?"
local allDrawings = {}

local function set(obj, props)
    for k, v in pairs(props) do pcall(function() obj[k] = v end) end
end
local function D(kind)
    local d = Drawing.new(kind)
    table.insert(allDrawings, d)
    return d
end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

---------------------------------------------------------------- sword helpers
local function getSword()
    local char = LocalPlayer.Character
    if not char then return nil end
    for _, c in ipairs(char:GetChildren()) do
        local ok, cls = pcall(function() return c.ClassName end)
        if ok and cls == "Tool" then
            local h = c:FindFirstChild("Handle")
            if h then return c, h end
        end
    end
end

local function targetSize(o)
    if S.axis == 3 then return Vector3.new(S.width, o.Y, S.length)
    elseif S.axis == 2 then return Vector3.new(S.width, S.length, o.Z)
    else return Vector3.new(S.length, o.Y, S.width) end
end

local function restoreAll()
    for h, size in pairs(originals) do
        pcall(function()
            if (h.Size - size).Magnitude > 0.01 then h.Size = size end
        end)
    end
end

local function getMouse()
    local ok, p = pcall(function() return UIS:GetMouseLocation() end)
    if ok and p and (p.X ~= 0 or p.Y ~= 0) then mouseMethod = "UIS"; return p end
    local ok2, x, y = pcall(function()
        local m = LocalPlayer:GetMouse()
        return m.X, m.Y
    end)
    if ok2 and x and y and (x ~= 0 or y ~= 0) then mouseMethod = "Mouse"; return Vector2.new(x, y) end
    mouseMethod = "none"
    return nil
end

---------------------------------------------------------------- single hitbox
local edges = {}
for i = 0, 7 do
    for _, bit in ipairs({1, 2, 4}) do
        if math.floor(i / bit) % 2 == 0 then table.insert(edges, {i, i + bit}) end
    end
end

local boxLines = {}
for i = 1, #edges do
    local l = D("Line")
    set(l, {Color = Color3.fromRGB(0, 255, 100), Thickness = S.thickness, Transparency = 1, Visible = false, ZIndex = 10})
    boxLines[i] = l
end
local smooth = {}

local function hideBox() for _, l in ipairs(boxLines) do l.Visible = false end end

local function drawBox(cf, size, color)
    local pts, vis = {}, {}
    for i = 0, 7 do
        local sx = (i % 2 == 0) and -1 or 1
        local sy = (math.floor(i / 2) % 2 == 0) and -1 or 1
        local sz = (math.floor(i / 4) % 2 == 0) and -1 or 1
        local p, v = WorldToScreen(cf * Vector3.new(sx * size.X / 2, sy * size.Y / 2, sz * size.Z / 2))
        -- smooth the point to reduce jitter
        local prev = smooth[i]
        if prev and (p - prev).Magnitude < 150 then
            p = prev + (p - prev) * 0.5
        end
        smooth[i] = p
        pts[i], vis[i] = p, v
    end
    for idx, e in ipairs(edges) do
        local l = boxLines[idx]
        l.Color = color
        l.Thickness = S.thickness
        if vis[e[1]] and vis[e[2]] then
            l.From = pts[e[1]]; l.To = pts[e[2]]; l.Visible = true
        else
            l.Visible = false
        end
    end
end

---------------------------------------------------------------- panel
local PW, PH = 280, 384
local panel = D("Square")
set(panel, {Filled = true, Color = Color3.fromRGB(25, 25, 30), Size = Vector2.new(PW, PH), ZIndex = 1})
local border = D("Square")
set(border, {Filled = false, Color = Color3.fromRGB(120, 200, 120), Size = Vector2.new(PW, PH), ZIndex = 2})
local titleBar = D("Square")
set(titleBar, {Filled = true, Color = Color3.fromRGB(40, 90, 50), Size = Vector2.new(PW, 24), ZIndex = 2})
local title = D("Text")
set(title, {Text = "Sword Reach", Color = Color3.fromRGB(255, 255, 255), Outline = true, ZIndex = 4})

local function mkText(color)
    local t = D("Text")
    set(t, {Color = color, Outline = true, ZIndex = 4, Text = ""})
    return t
end
local sSize  = mkText(Color3.fromRGB(255, 255, 255))
local sWrite = mkText(Color3.fromRGB(255, 200, 80))
local sMouse = mkText(Color3.fromRGB(180, 180, 255))
local sErr   = mkText(Color3.fromRGB(255, 120, 120))

local buttons = {}
local function addButton(rx, ry, w, h, textFn, onClick, colorFn)
    local sq = D("Square")
    set(sq, {Filled = true, Size = Vector2.new(w, h), ZIndex = 3})
    local tx = D("Text")
    set(tx, {Center = true, Outline = true, ZIndex = 4, Color = Color3.fromRGB(255, 255, 255)})
    table.insert(buttons, {sq = sq, tx = tx, rx = rx, ry = ry, w = w, h = h, textFn = textFn, onClick = onClick, colorFn = colorFn})
end

local ON, OFF, NEUTRAL = Color3.fromRGB(45, 120, 60), Color3.fromRGB(120, 45, 45), Color3.fromRGB(55, 55, 65)

addButton(10, 34, 260, 26, function() return "Reach: " .. (S.enabled and "ON [G]" or "OFF [G]") end,
    function() S.enabled = not S.enabled end, function() return S.enabled and ON or OFF end)

local function stepper(y, label, key, lo, hi)
    addButton(10, y, 40, 26, function() return "-" end, function() S[key] = clamp(S[key] - 1, lo, hi) end)
    addButton(55, y, 170, 26, function() return label .. ": " .. S[key] end, function() end)
    addButton(230, y, 40, 26, function() return "+" end, function() S[key] = clamp(S[key] + 1, lo, hi) end)
end
stepper(68, "Length", "length", 2, 60)
stepper(102, "Width", "width", 1, 20)
stepper(136, "Line", "thickness", 1, 6)

addButton(10, 170, 260, 26, function() return "Hitbox: " .. (S.showBox and "SHOWN" or "HIDDEN") end,
    function() S.showBox = not S.showBox end, function() return S.showBox and ON or OFF end)
addButton(10, 204, 260, 26, function() return "Blade axis: " .. AXIS_NAME[S.axis] .. " (click to change)" end,
    function() S.axis = (S.axis % 3) + 1 end)
addButton(10, 238, 260, 26, function() return "Restore original size" end, function() restoreAll() end)
addButton(10, 272, 260, 26, function() return "Unload script" end, function() running = false end,
    function() return Color3.fromRGB(140, 50, 50) end)

local function inRect(m, x, y, w, h) return m.X >= x and m.X <= x + w and m.Y >= y and m.Y <= y + h end
local wasDown, dragging, dragOff, gWas = false, false, Vector2.new(0, 0), false

local function updatePanel()
    local m = getMouse()
    local down = ismouse1pressed()

    if m then
        if down and not wasDown then
            if inRect(m, S.px, S.py, PW, 24) then
                dragging = true
                dragOff = Vector2.new(m.X - S.px, m.Y - S.py)
            else
                for _, b in ipairs(buttons) do
                    if inRect(m, S.px + b.rx, S.py + b.ry, b.w, b.h) then b.onClick(); break end
                end
            end
        end
        if not down then dragging = false end
        if dragging then S.px = m.X - dragOff.X; S.py = m.Y - dragOff.Y end
    end
    wasDown = down

    if iskeypressed(0x4D) then -- hold M + arrows to move panel
        if iskeypressed(0x25) then S.px = S.px - 6 end
        if iskeypressed(0x27) then S.px = S.px + 6 end
        if iskeypressed(0x26) then S.py = S.py - 6 end
        if iskeypressed(0x28) then S.py = S.py + 6 end
    end

    local g = iskeypressed(0x47) and isrbxactive()
    if g and not gWas then S.enabled = not S.enabled end
    gWas = g

    local o = Vector2.new(S.px, S.py)
    panel.Position = o; border.Position = o; titleBar.Position = o
    title.Position = o + Vector2.new(8, 5)
    for _, b in ipairs(buttons) do
        b.sq.Position = o + Vector2.new(b.rx, b.ry)
        b.tx.Position = o + Vector2.new(b.rx + b.w / 2, b.ry + 6)
        b.tx.Text = b.textFn()
        b.sq.Color = b.colorFn and b.colorFn() or NEUTRAL
        b.sq.Visible = true; b.tx.Visible = true
    end
    sSize.Position  = o + Vector2.new(10, 308)
    sWrite.Position = o + Vector2.new(10, 326)
    sMouse.Position = o + Vector2.new(10, 344)
    sErr.Position   = o + Vector2.new(10, 362)
    for _, d in ipairs({panel, border, titleBar, title, sSize, sWrite, sMouse, sErr}) do d.Visible = true end
end

---------------------------------------------------------------- hitbox update
local function updateHitbox()
    local _, handle = getSword()
    if not handle then
        hideBox()
        writeStatus = "no sword"
        sSize.Text = "Size: -"
        return
    end

    -- capture the real original once, before we ever write to this handle
    if not originals[handle] then originals[handle] = handle.Size end
    local o = originals[handle]
    local target = targetSize(o)

    if S.enabled then
        local cur = handle.Size
        if (cur - target).Magnitude > 0.05 then
            pcall(function() handle.Size = target end)
        end
        local ok, now = pcall(function() return handle.Size end)
        if ok and now then
            writeStatus = ((now - target).Magnitude < 0.1) and "applied OK" or "NOT applied"
        end
    else
        local cur = handle.Size
        if (cur - o).Magnitude > 0.05 then pcall(function() handle.Size = o end) end
        writeStatus = "off"
    end

    if S.showBox then
        -- one box: green preview when off, red when reach is active; follows the sliders live
        drawBox(handle.CFrame, target, S.enabled and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(0, 255, 100))
    else
        hideBox()
    end
    sSize.Text = string.format("Box: %.1f x %.1f x %.1f", target.X, target.Y, target.Z)
end

---------------------------------------------------------------- main loop
task.spawn(function()
    while running do
        wait(0.016)
        local ok, err = pcall(updatePanel)
        if not ok then lastErr = "panel: " .. tostring(err) end
        local ok2, err2 = pcall(updateHitbox)
        if not ok2 then lastErr = "hitbox: " .. tostring(err2) end
        sWrite.Text = "Size write: " .. writeStatus
        sMouse.Text = "Mouse: " .. mouseMethod
        sErr.Text = "Err: " .. string.sub(lastErr, 1, 34)
    end
    restoreAll()
    for _, d in ipairs(allDrawings) do pcall(function() d:Remove() end) end
    notify("Sword Reach unloaded", "Matcha", 2)
end)

---------------------------------------------------------------- native Matcha tab
UI.AddTab("Sword Reach", function(tab)
    local sec = tab:Section("Reach", "Left")
    sec:Toggle("sr_enabled", "Enable Reach", S.enabled, function(v) S.enabled = v end)
    sec:SliderInt("sr_len", "Blade Length", 2, 60, S.length, function(v) S.length = v end)
    sec:SliderInt("sr_wid", "Blade Width", 1, 20, S.width, function(v) S.width = v end)
    sec:Button("Restore Size", function() restoreAll() end)

    local vis = tab:Section("Hitbox", "Right")
    vis:Toggle("sr_box", "Show Hitbox", S.showBox, function(v) S.showBox = v end)
    vis:SliderInt("sr_th", "Line Thickness", 1, 6, S.thickness, function(v) S.thickness = v end)
    vis:SliderInt("sr_axis", "Blade Axis (1=X 2=Y 3=Z)", 1, 3, S.axis, function(v) S.axis = v end)

    local pos = tab:Section("Panel Position", "Left")
    pos:SliderInt("sr_px", "Panel X", 0, 3840, S.px, function(v) S.px = v end)
    pos:SliderInt("sr_py", "Panel Y", 0, 2160, S.py, function(v) S.py = v end)
end)

notify("Sword Reach v4.2 loaded", "Matcha", 3)
