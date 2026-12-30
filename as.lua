-- ============================================================
--  Animal Simulator + Данж — автофарм (production-ready)
--  • CONFIG вверху, DEBUG-логирование
--  • Мгновенное переключение цели при Humanoid.Health == 0
--  • Если в данже >1 игрока: пауза + ждём + ресет
--  • Вход на маленький сервер (список + watchdog 3с)
--  • Производительность: слабая графика + белый экран + FPS cap 30
--  • Ник не хардкодится, TeleportInitFailed, без VIP, без Anti-AFK
-- ============================================================

-- === CONFIG ===
local CONFIG = {
    DEBUG = false,

    GAME = {
        ANIMAL_SIM_PLACE_ID = 5712833750,
        LOADER_URL = "https://raw.githubusercontent.com/jmiyazaki32-blip/scripts/refs/heads/main/as.lua",
    },

    HOVER = {
        HEIGHT_ABOVE = 6.2,
        RESELECT_DELAY = 0.5,
        CLICK_RATE = 2.5,
        CLICK_ENABLED = true,
    },

    PICKUPS = {
        LOW_HP_PERCENT = 0.30,
        POTION_DURATION = 1.0,
        POTION_COOLDOWN = 1.0,
        POTION_OFFSET_Y = 3,
        WEAPON_ENABLED = true,
        WEAPON_DURATION = 1.0,
        WEAPON_COOLDOWN = 1.0,
        WEAPON_OFFSET_Y = 3,
    },

    FIREBALL = {
        NAME = "Fireball",
        EQUIP_RETRY = 1,
        EQUIP_CONFIRM_WAIT = 0.5,
    },

    WAVE = {
        ENABLED = true,
        CHECK_DELAY = 2,
        RECHECK_DELAY = 1,
        LABEL_NIL_GRACE = 5.0,
    },

    FIRE_CRYSTAL = {
        ENABLED = true,
        STRING = "Find the fire crystal",
        CHECK_DELAY = 1,
    },

    NPC = {
        ENABLED = true,
        CHECK_DELAY = 0.5,
        GONE_DELAY = 10.0,
        START_GRACE = 15.0,
        NAME_FILTER = nil,
    },

    BRAZIERS = {
        ENABLED = true,
        BASE_STRING = "light the braziers",
        PROGRESS_STRING = "0/3",
        CHECK_DELAY = 1.0,
        COOLDOWN = 10.0,
        PROMPT_HOLD = 0.1,
        BEFORE_TP_WAIT = 0.3,
        TP_DELAY = 0.3,
        POST_FIRE_WAIT = 0.3,
        POST_LIGHT_WAIT = 3.0,
        FINAL_WAIT = 1.0,
    },

    PLAYER_COUNT = {
        ENABLED = true,
        CHECK_DELAY = 1.0,
        MAX_PLAYERS = 1,
        PAUSE_POLL_DELAY = 1.0,
        PAUSE_TIMEOUT = 300.0,
    },

    DUNGEON_SELECT = {
        SLOT_INDEX = 7,
        BAD_STRING = "Toy",
        GOOD_STRING = "Ice",
        MAX_NEXT_CLICKS = 15,
        NEXT_WAIT = 0.6,
    },

    LOAD = {
        TIMEOUT = 60,
        ANIMAL_STARTUP_DELAY = 2.0,
        DUNGEON_STARTUP_DELAY = 5.0,
        RESPAWN_TIMEOUT = 15.0,
        DUNGEON_POS = Vector3.new(-141, 644, 456),
        WALK_TIMEOUT = 20.0,
        ANIMAL_POST_WAIT = 2.0,
    },

    TELEPORT = {
        REJOINING_TIMEOUT = 30.0,
        RETRY_COOLDOWN = 5.0,
        METHOD_TIMEOUT = 5.0,
    },

    SMALL_SERVER = {
        ENABLED = true,
        MAX_PLAYERS_ON_SERVER = 3,
        API_TIMEOUT = 5.0,
        RETRY_ON_LARGE = true,
        REJOIN_DELAY = 2.0,
        TP_WATCHDOG = 3.0,
        TP_MAX_ATTEMPTS = 5,
    },

    PERFORMANCE = {
        ENABLED            = true,
        WHITE_SCREEN       = true,
        WHITE_SCREEN_MODE  = "under",
        LOW_GRAPHICS       = true,
        QUALITY_LEVEL      = 1,
        DISABLE_SHADOWS    = true,
        DISABLE_EFFECTS    = true,
        DISABLE_LIGHTING   = true,
        DISABLE_PARTICLES  = true,
        DISABLE_HIGHLIGHTS = true,
        FPS_CAP            = 30,
    },
}

-- === УТИЛИТЫ ===
local function log(...)
    if CONFIG.DEBUG then print("[Farm]", ...) end
end

local function safeCall(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then log("safeCall error:", result) end
    return ok, result
end

-- === SERVICES ===
local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VIM         = game:GetService("VirtualInputManager")
local Teleport    = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local CoreGui     = game:GetService("CoreGui")
local Lighting    = game:GetService("Lighting")

-- === LOCALPLAYER ===
local player = Players.LocalPlayer
if not player then
    log("LocalPlayer не готов — жду...")
    local t0 = tick()
    while not Players.LocalPlayer and (tick() - t0) < 30 do task.wait(0.1) end
    player = Players.LocalPlayer
    if not player then error("[Farm] LocalPlayer нет за 30с") end
end
log("LocalPlayer:", player.Name)

local ANIMAL_SIM_PLACE_ID = CONFIG.GAME.ANIMAL_SIM_PLACE_ID
local IS_ANIMAL_SIM = (game.PlaceId == ANIMAL_SIM_PLACE_ID)
log(("PlaceId=%d | режим: %s"):format(game.PlaceId, IS_ANIMAL_SIM and "ANIMAL_SIM" or "DUNGEON"))

-- === STATE ===
local state = getgenv().AutoFarmState or {}
state.enabled        = state.enabled        or false
state.paused         = state.paused         or false
state.target         = state.target         or nil
state.humanoid       = state.humanoid       or nil
state.conns          = state.conns          or {}
state.loopThread     = state.loopThread     or nil
state.clickThread    = state.clickThread    or nil
state.pickupThread   = state.pickupThread   or nil
state.autoThread     = state.autoThread     or nil
state.renderConn     = state.renderConn     or nil
state.atPickup       = state.atPickup       or false
state.lastPotionTime = state.lastPotionTime or 0
state.lastWeaponTime = state.lastWeaponTime or 0
state.rejoining      = state.rejoining      or false
state.smallServerSearching = state.smallServerSearching or false
state.smallServerCandidates = state.smallServerCandidates or nil
state.smallServerAttempted  = state.smallServerAttempted  or nil
state.whiteScreenGui = state.whiteScreenGui or nil
state.fpsApplied     = state.fpsApplied     or false
getgenv().AutoFarmState = state

local function getNPC() return workspace:FindFirstChild("NPC") end

-- ============================================================
--  ПРОИЗВОДИТЕЛЬНОСТЬ
-- ============================================================
local function applyLowGraphics()
    local P = CONFIG.PERFORMANCE
    if not P.ENABLED or not P.LOW_GRAPHICS then return end

    pcall(function()
        local US = UserSettings()
        if US then
            if US.SavedQualityLevel then US.SavedQualityLevel = P.QUALITY_LEVEL end
            if US.ReducedMotionEnabled then US.ReducedMotionEnabled = true end
            if US.MasterVolume then US.MasterVolume = 0 end
        end
    end)

    if type(settings) == "function" then
        if P.DISABLE_SHADOWS then
            pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
            pcall(function() settings().Rendering.Shadowmap.Enabled = false end)
        end
        if P.DISABLE_EFFECTS then
            pcall(function() settings().Rendering.Sun.Shadows = false end)
            pcall(function() settings().Rendering.Atmosphere.Enabled = false end)
            pcall(function() settings().Rendering.Sky.Enabled = false end)
            pcall(function() settings().Rendering.Bloom.Enabled = false end)
        end
        pcall(function() settings().Rendering.MouseIconEnabled = false end)
    end

    pcall(function()
        local cam = workspace.CurrentCamera
        if cam then cam.FieldOfView = 20 end
    end)
end

local function disableLightingEffects()
    local P = CONFIG.PERFORMANCE
    if not P.ENABLED or not P.DISABLE_LIGHTING then return end

    local function kill(x)
        if x and x:IsA("PostEffect") then
            pcall(function() x.Enabled = false end)
        elseif x and (x:IsA("Atmosphere") or x:IsA("Sky") or x:IsA("Clouds")) then
            pcall(function() x.Enabled = false end)
        end
    end

    for _, ch in ipairs(Lighting:GetChildren()) do kill(ch) end
    for _, ch in ipairs(Lighting:GetDescendants()) do
        if ch ~= Lighting then kill(ch) end
    end
end

local function disableParticles()
    local P = CONFIG.PERFORMANCE
    if not P.ENABLED or not P.DISABLE_PARTICLES then return end

    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") then
            pcall(function() d.Enabled = false end)
        end
    end
end

local function disableHighlights()
    local P = CONFIG.PERFORMANCE
    if not P.ENABLED or not P.DISABLE_HIGHLIGHTS then return end

    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Highlight") then
            pcall(function() d.Enabled = false end)
        end
    end
end

local function createWhiteScreen()
    local P = CONFIG.PERFORMANCE
    if not P.ENABLED or not P.WHITE_SCREEN then return end

    if state.whiteScreenGui then
        pcall(function() state.whiteScreenGui:Destroy() end)
        state.whiteScreenGui = nil
    end
    local old = CoreGui:FindFirstChild("FarmWhiteScreen")
    if old then pcall(function() old:Destroy() end) end
    local pgOld = player:FindFirstChild("PlayerGui")
    if pgOld then
        local old2 = pgOld:FindFirstChild("FarmWhiteScreen")
        if old2 then pcall(function() old2:Destroy() end) end
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "FarmWhiteScreen"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 1, 0)
    frame.Position = UDim2.new(0, 0, 0, 0)
    frame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    frame.BorderSizePixel = 0
    frame.Active = false
    frame.Parent = gui

    if P.WHITE_SCREEN_MODE == "over" then
        gui.DisplayOrder = 999999
        local ok = pcall(function() gui.Parent = CoreGui end)
        if not ok then pcall(function() gui.Parent = player:FindFirstChild("PlayerGui") end) end
    else
        gui.DisplayOrder = -1
        local pg = player:FindFirstChild("PlayerGui")
        if pg then
            pcall(function() gui.Parent = pg end)
        else
            local ok = pcall(function() gui.Parent = CoreGui end)
            if ok then gui.DisplayOrder = 999999 end
        end
    end

    state.whiteScreenGui = gui
    log("Белый экран создан (" .. P.WHITE_SCREEN_MODE .. ")")
end

local function applyFpsCap()
    local P = CONFIG.PERFORMANCE
    if not P.ENABLED or not P.FPS_CAP or P.FPS_CAP <= 0 then return end
    if state.fpsApplied then return end
    state.fpsApplied = true

    if type(setfpscap) == "function" then
        pcall(function()
            setfpscap(P.FPS_CAP)
            log("setfpscap применён: " .. P.FPS_CAP)
        end)
        return
    end

    if syn and type(syn.setfpscap) == "function" then
        pcall(function()
            syn.setfpscap(P.FPS_CAP)
            log("syn.setfpscap применён: " .. P.FPS_CAP)
        end)
        return
    end
    if fluxus and type(fluxus.setfpscap) == "function" then
        pcall(function()
            fluxus.setfpscap(P.FPS_CAP)
            log("fluxus.setfpscap применён: " .. P.FPS_CAP)
        end)
        return
    end

    if type(settings) == "function" then
        pcall(function()
            settings().FrameRate = P.FPS_CAP
            log("settings().FrameRate = " .. P.FPS_CAP)
        end)
    end
end

local function applyPerformance()
    applyLowGraphics()
    disableLightingEffects()
    disableParticles()
    disableHighlights()
    createWhiteScreen()
    applyFpsCap()
end

-- === TELEPORT INIT FAILED ===
safeCall(function()
    Teleport.TeleportInitFailed:Connect(function(plr, errCode, msg)
        if plr == player then
            warn(("[Farm] TeleportInitFailed: %s — %s"):format(tostring(errCode), tostring(msg)))
            state.rejoining = false
        end
    end)
end)

-- === КЛИКИ ===
local function clickAt(x, y)
    local done = false
    local pos = Vector2.new(x, y)
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:Button1Down(pos)
        task.wait(0.03)
        VirtualUser:Button1Up(pos)
        done = true
    end)
    pcall(function()
        VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
        task.wait(0.03)
        VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
        done = true
    end)
    pcall(function()
        if type(mousemove) == "function" then mousemove(x, y); task.wait(0.02) end
        if type(mouse1click) == "function" then mouse1click(); done = true end
    end)
    return done
end

local function clickGuiButton(btn)
    if not btn then return false end
    if btn:IsA("GuiButton") and type(firesignal) == "function" then
        pcall(function() firesignal(btn.MouseButton1Click) end)
        pcall(function() firesignal(btn.Activated) end)
    end
    local pos = btn.AbsolutePosition + btn.AbsoluteSize / 2
    return clickAt(pos.X, pos.Y)
end

local function clickCenter()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    clickAt(vp.X / 2, vp.Y / 2)
end

-- === QUEUE ON TELEPORT ===
local function buildLoaderString()
    if CONFIG.GAME.LOADER_URL ~= "" then
        return string.format('loadstring(game:HttpGet("%s"))()', CONFIG.GAME.LOADER_URL)
    end
    return nil
end

local function setupQueueOnTeleport()
    local loaderStr = buildLoaderString()
    if not loaderStr then return false end
    local queued = false
    if type(queue_on_teleport) == "function" then
        pcall(function() queue_on_teleport(loaderStr); queued = true end)
    end
    if not queued and syn and type(syn.queue_on_teleport) == "function" then
        pcall(function() syn.queue_on_teleport(loaderStr); queued = true end)
    end
    if not queued and fluxus and type(fluxus.queue_on_teleport) == "function" then
        pcall(function() fluxus.queue_on_teleport(loaderStr); queued = true end)
    end
    return queued
end

-- === WAIT FOR LOAD ===
local function waitForFullLoad(startupDelay)
    startupDelay = startupDelay or 2.0
    local t0 = tick()
    if not game:IsLoaded() then
        local done = false
        task.spawn(function() game.Loaded:Wait(); done = true end)
        while not done and (tick() - t0) < CONFIG.LOAD.TIMEOUT do task.wait(0.2) end
    end
    if not player.Character then
        local charTimeout = tick() + CONFIG.LOAD.TIMEOUT
        while not player.Character and tick() < charTimeout do task.wait(0.2) end
    end
    if not player.Character then
        warn("[Farm] Персонаж не появился за " .. CONFIG.LOAD.TIMEOUT .. "с")
        return false
    end
    if not player.Character:FindFirstChild("HumanoidRootPart") then
        player.Character:WaitForChild("HumanoidRootPart", 30)
    end
    log(("Load пауза %.1fс..."):format(startupDelay))
    task.wait(startupDelay)
    log("Load готов")
    return true
end

-- === ХОДЬБА ===
local function walkToPoint(targetPos, timeout)
    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    log(("Walk → %s"):format(tostring(targetPos)))
    hum:MoveTo(targetPos)
    local t0 = tick()
    local lastReissue = t0
    while tick() - t0 < timeout do
        char = player.Character
        if not char then break end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then task.wait(0.2); continue end
        if (root.Position - targetPos).Magnitude < 6 then
            pcall(function() hum:MoveTo(root.Position) end)
            return true
        end
        if tick() - lastReissue > 2 then
            lastReissue = tick()
            pcall(function() hum:MoveTo(targetPos) end)
        end
        task.wait(0.2)
    end
    return false
end

-- === NPC ===
local function isValidTarget(h)
    if not h then return false end
    if not h.Parent then return false end
    if not h.Parent:IsDescendantOf(workspace) then return false end
    if h.Health <= 0 then return false end
    return true
end

local function safePosition(model)
    if not model then return nil end
    if model:IsA("BasePart") then return model.Position end
    local ok, pos = pcall(function()
        if model.PrimaryPart then return model.PrimaryPart.Position end
        local hrp = model:FindFirstChild("HumanoidRootPart")
        if hrp then return hrp.Position end
        return model:GetPivot().Position
    end)
    if ok then return pos end
    return nil
end

local function findBestHumanoid()
    local npc = getNPC()
    if not npc then return nil end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local myPos = root and root.Position
    local filter = CONFIG.NPC.NAME_FILTER
    local best, bestScore
    for _, d in ipairs(npc:GetDescendants()) do
        if d:IsA("Humanoid") and d.Parent and d.Parent:IsDescendantOf(workspace) and d.Health > 0 then
            local match = true
            if filter and not string.find(d.Parent.Name, filter, 1, true) then
                match = false
            end
            if match then
                local score
                if myPos then
                    local pos = safePosition(d.Parent)
                    score = pos and (pos - myPos).Magnitude or math.huge
                else
                    score = d.Health
                end
                if not bestScore or score < bestScore then
                    best, bestScore = d, score
                end
            end
        end
    end
    return best
end

local function setTarget(h)
    state.humanoid = h
    state.target   = h and h.Parent or nil
    if state.target then
        log(("[Hover] Цель: %s (HP %d/%d)")
            :format(state.target:GetFullName(), h.Health, h.MaxHealth))
    else
        log("[Hover] Цель сброшена")
    end
end

-- === ПИКАПЫ ===
local function getPickupHitbox(name)
    local dp = workspace:FindFirstChild("DungeonPickups")
    if not dp then return nil end
    local p = dp:FindFirstChild(name)
    if not p or not p:IsDescendantOf(workspace) then return nil end
    return p:FindFirstChild("Hitbox")
end

-- === FIREBALL ===
local function findFireballTool()
    local char = player.Character
    if not char then return nil, false end
    for _, c in ipairs(char:GetChildren()) do
        if c:IsA("Tool") and string.find(c.Name, CONFIG.FIREBALL.NAME, 1, true) then
            return c, true
        end
    end
    local bp = player:FindFirstChild("Backpack")
    if bp then
        for _, c in ipairs(bp:GetChildren()) do
            if c:IsA("Tool") and string.find(c.Name, CONFIG.FIREBALL.NAME, 1, true) then
                return c, false
            end
        end
    end
    return nil, false
end

-- === AUTO ATTACK ===
local function getAutoAttackState()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local cn = pg:FindFirstChild("CenterNotification")
    if not cn then return nil end
    return cn:FindFirstChild("AutoAttackState")
end

local function getAutoAttackButton()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local ok, btn = pcall(function()
        return pg.TopbarStandard.Holders.Left.AutoAttack.IconButton.Menu.IconSpot.ClickRegion
    end)
    if ok and btn then return btn end
    return nil
end

local function makeAutoAttackStateVisible()
    local s = getAutoAttackState()
    if not s then return false end
    if s:IsA("GuiObject") then pcall(function() s.Visible = true end) end
    for _, d in ipairs(s:GetDescendants()) do
        if d:IsA("GuiObject") then pcall(function() d.Visible = true end) end
    end
    return true
end

-- === ЦИКЛЫ ФАРМА ===
local function watchLoop()
    while state.enabled do
        if not state.paused then
            if not isValidTarget(state.humanoid) then
                setTarget(nil)
                while state.enabled and not state.paused and not isValidTarget(state.humanoid) do
                    local h = findBestHumanoid()
                    if isValidTarget(h) then
                        setTarget(h)
                        break
                    end
                    task.wait(CONFIG.HOVER.RESELECT_DELAY)
                end
            end
        end
        task.wait(CONFIG.HOVER.RESELECT_DELAY)
    end
end

local function clickLoop()
    while state.enabled do
        if CONFIG.HOVER.CLICK_ENABLED and state.target
           and not state.atPickup and not state.rejoining and not state.paused then
            local char = player.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                clickCenter()
            end
        end
        task.wait(CONFIG.HOVER.CLICK_RATE)
    end
end

local function trySetPickup(fn, ...)
    if state.atPickup then return false end
    state.atPickup = true
    local ok, result = pcall(fn, ...)
    state.atPickup = false
    if not ok then log("Pickup error:", result) end
    return ok and result
end

local function goToPickup(hitbox, offY, dur)
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root or not hitbox then return end
    root.CFrame = CFrame.new(hitbox.Position + Vector3.new(0, offY, 0))
    root.AssemblyLinearVelocity  = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    task.wait(dur)
end

local function pickupLoop()
    while state.enabled do
        if not state.atPickup and not state.rejoining and not state.paused then
            local char = player.Character
            local ph   = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if ph and root then
                local P = CONFIG.PICKUPS
                if P.WEAPON_ENABLED and (tick() - state.lastWeaponTime) > P.WEAPON_COOLDOWN then
                    local hb = getPickupHitbox("Pickup_Weapon")
                    if hb then
                        state.lastWeaponTime = tick()
                        trySetPickup(goToPickup, hb, P.WEAPON_OFFSET_Y, P.WEAPON_DURATION)
                    end
                end
                if not state.atPickup and ph.MaxHealth > 0 then
                    if (ph.Health / ph.MaxHealth) <= P.LOW_HP_PERCENT
                       and (tick() - state.lastPotionTime) > P.POTION_COOLDOWN then
                        local hb = getPickupHitbox("Pickup_Potion")
                        if hb then
                            state.lastPotionTime = tick()
                            trySetPickup(goToPickup, hb, P.POTION_OFFSET_Y, P.POTION_DURATION)
                        end
                    end
                end
            end
        end
        task.wait(0.15)
    end
end

local function autoLoop()
    local nextCheck, lastClickAt = 0, 0
    while state.enabled do
        if not state.rejoining and not state.paused and tick() >= nextCheck then
            nextCheck = tick() + CONFIG.FIREBALL.EQUIP_RETRY
            local char = player.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            if hum then
                local tool, equipped = findFireballTool()
                if tool and not equipped then
                    pcall(function() hum:EquipTool(tool) end)
                    task.wait(CONFIG.FIREBALL.EQUIP_CONFIRM_WAIT)
                end
                local stateGui  = getAutoAttackState()
                local isVisible = stateGui and stateGui:IsA("GuiObject") and stateGui.Visible
                if not isVisible and (tick() - lastClickAt) > 0.8 then
                    local btn = getAutoAttackButton()
                    if btn then
                        log("[Auto] AutoAttackState OFF — клик Topbar")
                        clickGuiButton(btn)
                        lastClickAt = tick()
                        task.wait(0.3)
                        makeAutoAttackStateVisible()
                    end
                end
            end
        end
        task.wait(0.1)
    end
end

-- === РЕНДЕР ===
local lastHoverPos, lastLookPos
local function onRender()
    if not state.enabled or state.atPickup or state.rejoining or state.paused then return end
    local char = player.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    if state.target and state.target.Parent and isValidTarget(state.humanoid) then
        local ok, pivot = pcall(function() return state.target:GetPivot() end)
        if ok and pivot then
            lastLookPos  = pivot.Position
            lastHoverPos = pivot.Position + Vector3.new(0, CONFIG.HOVER.HEIGHT_ABOVE, 0)
        end
    end
    if not lastHoverPos or not lastLookPos then return end
    root.CFrame = CFrame.new(lastHoverPos, lastLookPos)
    root.AssemblyLinearVelocity  = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
end

-- === STOP / START ===
local function stop()
    if not state.enabled then return end
    state.enabled  = false
    state.atPickup = false
    state.paused   = false
    if state.renderConn   then state.renderConn:Disconnect();   state.renderConn   = nil end
    if state.loopThread   then task.cancel(state.loopThread);   state.loopThread   = nil end
    if state.clickThread  then task.cancel(state.clickThread);  state.clickThread  = nil end
    if state.pickupThread then task.cancel(state.pickupThread); state.pickupThread = nil end
    if state.autoThread   then task.cancel(state.autoThread);   state.autoThread   = nil end
    lastHoverPos, lastLookPos = nil, nil
    setTarget(nil)
    log("Hover ВЫКЛЮЧЕНО")
end

local function start()
    if state.enabled then return end
    state.enabled  = true
    state.atPickup = false
    local h = findBestHumanoid()
    if isValidTarget(h) then setTarget(h) end
    state.loopThread   = task.spawn(watchLoop)
    state.clickThread  = task.spawn(clickLoop)
    state.pickupThread = task.spawn(pickupLoop)
    state.autoThread   = task.spawn(autoLoop)
    state.renderConn   = RunService.RenderStepped:Connect(onRender)
    log("Hover ВКЛЮЧЕНО")
end

-- === ВЫБОР ДАНЖА ===
local DSEL = CONFIG.DUNGEON_SELECT

local function getDungeonPanel()
    local myPG = player:FindFirstChild("PlayerGui")
    if myPG then
        local gui = myPG:FindFirstChild("DungeonPartyGui")
        if gui then
            local panel = gui:FindFirstChild("Panel")
            if panel then return panel end
        end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        local pg = plr:FindFirstChild("PlayerGui")
        if pg then
            local gui = pg:FindFirstChild("DungeonPartyGui")
            if gui then
                local panel = gui:FindFirstChild("Panel")
                if panel then return panel end
            end
        end
    end
    return nil
end

local function getSlotText(panel)
    if not panel then return nil end
    local kids = panel:GetChildren()
    local slot = kids[DSEL.SLOT_INDEX]
    local ok, txt = pcall(function() return slot and slot.Text end)
    if ok and type(txt) == "string" and txt ~= "" then return txt end
    for _, name in ipairs({
        "Selected","SelectedLabel","SelectedDungeon","DungeonLabel",
        "DungeonName","CurrentDungeon","NameLabel","Name","Value",
        "ValueLabel","Slot","SlotLabel","TextLabel"
    }) do
        local obj = panel:FindFirstChild(name, true)
        if obj and obj:IsA("TextLabel") then
            local t = obj.Text
            if type(t) == "string"
               and (string.find(t,"Ice",1,true) or string.find(t,"Toy",1,true)
                    or string.find(t,"City",1,true) or string.find(t,"Candy",1,true)) then
                return t
            end
        end
    end
    return nil
end

local function selectDungeonType()
    local panel = getDungeonPanel()
    if not panel then
        warn("[Farm] DungeonPanel не найден")
        return false
    end
    local txt = getSlotText(panel)
    if not txt then
        warn("[Farm] Не удалось прочитать слот данжа")
        return false
    end
    log(("Слот = %q"):format(txt))
    if string.find(txt, DSEL.GOOD_STRING, 1, true) then
        log("Уже Ice")
        return true
    end
    local nextBtn = panel:FindFirstChild("Next", true)
    if not nextBtn then
        warn("[Farm] Кнопка Next не найдена")
        return false
    end
    for i = 1, DSEL.MAX_NEXT_CLICKS do
        clickGuiButton(nextBtn)
        task.wait(DSEL.NEXT_WAIT)
        txt = getSlotText(panel)
        log(("Клик %d/%d → %q"):format(i, DSEL.MAX_NEXT_CLICKS, txt or "nil"))
        if txt and string.find(txt, DSEL.GOOD_STRING, 1, true) then
            log("Дошли до Ice")
            return true
        end
    end
    warn(("[Farm] За %d кликов Ice не найден"):format(DSEL.MAX_NEXT_CLICKS))
    return false
end

-- === ТЕЛЕПОРТ ===
local function waitForPlaceChange(timeout)
    local t0 = tick()
    while tick() - t0 < timeout do
        task.wait(0.3)
        if game.PlaceId == ANIMAL_SIM_PLACE_ID then
            return true
        end
        if not state.rejoining then
            break
        end
    end
    return game.PlaceId == ANIMAL_SIM_PLACE_ID
end

-- === ПОИСК МАЛЕНЬКИХ СЕРВЕРОВ ===
local function findSmallServers()
    local placeId = ANIMAL_SIM_PLACE_ID
    local maxPlayers = CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER
    local timeout = CONFIG.SMALL_SERVER.API_TIMEOUT

    local function requestServers(cursor)
        local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100")
            :format(placeId)
        if cursor then url = url .. "&cursor=" .. HttpService:UrlEncode(cursor) end
        local ok, raw = pcall(function()
            return game:HttpGet(url, false, { ["Accept"] = "application/json" })
        end)
        if not ok or type(raw) ~= "string" or raw == "" then return nil end
        local decoded
        local ok2, d = pcall(function() return HttpService:JSONDecode(raw) end)
        if ok2 then decoded = d end
        return decoded
    end

    local candidates = {}
    local cursor = nil
    local pages = 0
    local t0 = tick()

    while pages < 3 and (tick() - t0) < timeout do
        local data = requestServers(cursor)
        if not data or not data.data then break end
        for _, srv in ipairs(data.data) do
            local playing = tonumber(srv.playing) or 0
            local maxPl  = tonumber(srv.maxPlayers) or 0
            local id     = srv.id
            if id and srv.isPrivate ~= true and playing < maxPl then
                table.insert(candidates, {
                    jobId = id,
                    playing = playing,
                    maxPlayers = maxPl,
                })
            end
        end
        cursor = data.nextPageCursor
        pages = pages + 1
        if not cursor then break end
        task.wait(0.2)
    end

    table.sort(candidates, function(a, b)
        local aSmall = a.playing <= maxPlayers
        local bSmall = b.playing <= maxPlayers
        if aSmall ~= bSmall then return aSmall end
        return a.playing < b.playing
    end)

    if #candidates > 0 then
        print(("[Farm] [SmallServer] Кандидатов: %d | лучший: %d игр. (%s)")
            :format(#candidates, candidates[1].playing, candidates[1].jobId))
    else
        warn("[Farm] [SmallServer] API не вернул серверов")
    end
    return candidates
end

local function teleportToSmallServer()
    if not CONFIG.SMALL_SERVER.ENABLED then return false end
    if state.smallServerSearching then return false end
    state.smallServerSearching = true

    if not state.smallServerCandidates
       or not state.smallServerAttempted
       or #state.smallServerAttempted >= #state.smallServerCandidates then
        state.smallServerCandidates = findSmallServers()
        state.smallServerAttempted = {}
    end

    local candidates = state.smallServerCandidates
    if not candidates or #candidates == 0 then
        state.smallServerSearching = false
        return false
    end

    local nextJob, nextPlaying
    for _, c in ipairs(candidates) do
        if not state.smallServerAttempted[c.jobId] then
            nextJob = c.jobId
            nextPlaying = c.playing
            break
        end
    end

    if not nextJob then
        state.smallServerCandidates = findSmallServers()
        state.smallServerAttempted = {}
        candidates = state.smallServerCandidates
        if candidates and #candidates > 0 then
            nextJob = candidates[1].jobId
            nextPlaying = candidates[1].playing
        end
    end

    if not nextJob then
        state.smallServerSearching = false
        return false
    end

    state.smallServerAttempted[nextJob] = true
    print(("[Farm] [SmallServer] Пробую JobId=%s | игроков=%d")
        :format(nextJob, nextPlaying or -1))

    local ok = pcall(function()
        Teleport:TeleportToPlaceInstance(ANIMAL_SIM_PLACE_ID, nextJob, player)
    end)
    state.smallServerSearching = false
    if not ok then
        warn("[Farm] [SmallServer] TeleportToPlaceInstance упал")
        return false
    end
    return true
end

local function teleportToSmallServerWithRetry(timeout)
    timeout = timeout or CONFIG.SMALL_SERVER.TP_WATCHDOG
    local maxAttempts = CONFIG.SMALL_SERVER.TP_MAX_ATTEMPTS

    for attempt = 1, maxAttempts do
        local ok = teleportToSmallServer()
        if not ok then
            warn(("[Farm] [SmallServer] Не удалось запустить телепорт (попытка %d/%d)")
                :format(attempt, maxAttempts))
            task.wait(0.5)
        else
            local t0 = tick()
            local changed = false
            while tick() - t0 < timeout do
                task.wait(0.3)
                if game.PlaceId == ANIMAL_SIM_PLACE_ID then
                    print(("[Farm] [SmallServer] Телепорт удался за %.1fс"):format(tick() - t0))
                    changed = true
                    break
                end
                if not state.rejoining then
                    break
                end
            end
            if changed then
                return true
            end
            print(("[Farm] [SmallServer] Таймаут %.1fс — пробую следующий сервер"):format(timeout))
            state.rejoining = false
        end
    end
    warn(("[Farm] [SmallServer] Все %d попыток исчерпаны"):format(maxAttempts))
    return false
end

-- === RESET → TELEPORT в Animal Simulator ===
local function fullRestartCycle(reason)
    if state.rejoining then return false end
    state.rejoining = true
    log(("[Restart] %s"):format(reason or "manual"))
    pcall(stop)
    setupQueueOnTeleport()

    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function() hum.Health = 0 end)
        local t0 = tick()
        while player.Character == char and (tick() - t0) < CONFIG.LOAD.RESPAWN_TIMEOUT do
            task.wait(0.2)
        end
        task.wait(1)
    end

    log("[Restart] Телепорт в Animal Simulator")
    local okSmall = false
    if CONFIG.SMALL_SERVER.ENABLED then
        okSmall = teleportToSmallServerWithRetry(CONFIG.SMALL_SERVER.TP_WATCHDOG)
    end

    if not okSmall then
        local ok = pcall(function()
            local opts = Instance.new("TeleportOptions")
            Teleport:TeleportAsync(ANIMAL_SIM_PLACE_ID, { player }, opts)
        end)
        if not ok then
            pcall(function() Teleport:Teleport(ANIMAL_SIM_PLACE_ID, player) end)
        end
    end

    task.delay(CONFIG.LOAD.RESPAWN_TIMEOUT, function()
        if state.rejoining then
            warn("[Farm] Рестарт не удался за 15с — сброс флага")
            state.rejoining = false
        end
    end)
    return true
end

-- === МОНИТОР WAVE ===
local function getWaveLabel()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local hud = pg:FindFirstChild("DungeonHUD")
    if not hud then return nil end
    local wb = hud:FindFirstChild("WaveBar")
    if not wb then return nil end
    return wb:FindFirstChild("TextLabel")
end

local function waveMonitor()
    local labelNil, lastAttempt = 0, 0
    while true do
        local sleepFor = CONFIG.WAVE.CHECK_DELAY
        if CONFIG.WAVE.ENABLED and not state.paused then
            local label = getWaveLabel()
            if not label then
                if labelNil == 0 then labelNil = tick() end
                sleepFor = CONFIG.WAVE.RECHECK_DELAY
                if (tick() - labelNil) > CONFIG.WAVE.LABEL_NIL_GRACE
                   and not state.rejoining and (tick() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
                    lastAttempt = tick()
                    log("[Wave] WaveBar исчез — рестарт")
                    fullRestartCycle("Wave label пропал")
                end
            else
                labelNil = 0
            end
        end
        task.wait(sleepFor)
    end
end

-- === МОНИТОР FIRE CRYSTAL ===
local function findFireCrystalText()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local needle = string.lower(CONFIG.FIRE_CRYSTAL.STRING)
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiObject") then
            local ok, txt = pcall(function() return d.Text end)
            if ok and type(txt) == "string" then
                if string.find(string.lower(txt), needle, 1, true) then
                    return d, txt
                end
            end
        end
    end
    return nil
end

local function fireCrystalMonitor()
    local lastAttempt = 0
    while true do
        if CONFIG.FIRE_CRYSTAL.ENABLED and not state.rejoining and not state.paused
           and (tick() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
            local found, txt = findFireCrystalText()
            if found then
                log(("[FireCrystal] %q — рестарт"):format(txt or ""))
                lastAttempt = tick()
                fullRestartCycle(("FireCrystal: %q"):format(txt or ""))
            end
        end
        task.wait(CONFIG.FIRE_CRYSTAL.CHECK_DELAY)
    end
end

-- === МОНИТОР NPC ===
local function npcMonitor()
    local startupStart = tick()
    local npcGone, lastAttempt = 0, 0
    local everSaw = false
    while true do
        if CONFIG.NPC.ENABLED and not state.paused then
            if getNPC() then
                if not everSaw then log("[NPC] появился"); everSaw = true
                elseif npcGone ~= 0 then log(("[NPC] вернулся через %.2fс"):format(tick() - npcGone)) end
                npcGone = 0
            else
                if not everSaw then
                    if (tick() - startupStart) > CONFIG.NPC.START_GRACE
                       and not state.rejoining and (tick() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("NPC не появился")
                    end
                else
                    if npcGone == 0 then npcGone = tick(); log("[NPC] пропал") end
                    if tick() - npcGone >= CONFIG.NPC.GONE_DELAY
                       and not state.rejoining and (tick() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("NPC отсутствует")
                    end
                end
            end
        end
        task.wait(CONFIG.NPC.CHECK_DELAY)
    end
end

-- === МОНИТОР BRAZIERS ===
local BR = CONFIG.BRAZIERS

local function textMatchesBraziers(text)
    if not text or text == "" then return false end
    local lower = string.lower(text)
    return string.find(lower, BR.BASE_STRING, 1, true) ~= nil
       and string.find(text, BR.PROGRESS_STRING, 1, true) ~= nil
end

local function findBrazierText()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiObject") then
            local ok, txt = pcall(function() return d.Text end)
            if ok and type(txt) == "string" and textMatchesBraziers(txt) then
                return d, txt
            end
        end
    end
    return nil
end

local function getPromptPosition(prompt)
    local parent = prompt.Parent
    if not parent then return nil end
    if parent:IsA("BasePart") then return parent.Position end
    local ok, pivot = pcall(function() return parent:GetPivot() end)
    if ok and pivot then return pivot.Position end
    return nil
end

local function handleBraziers()
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return false end

    local switches
    pcall(function() switches = workspace.DungeonMap.Ice.Goals.Switches end)
    if not switches then
        warn("[Farm] Switches не найден")
        return false
    end

    local prompts = {}
    for _, d in ipairs(switches:GetDescendants()) do
        if d:IsA("ProximityPrompt") then
            pcall(function() d.HoldDuration = BR.PROMPT_HOLD end)
            table.insert(prompts, d)
        end
    end
    log(("Промптов: %d"):format(#prompts))

    for i, prompt in ipairs(prompts) do
        local pos = getPromptPosition(prompt)
        if pos then
            task.wait(BR.BEFORE_TP_WAIT)
            root.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
            root.AssemblyLinearVelocity  = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            task.wait(BR.TP_DELAY)
            pcall(function() fireproximityprompt(prompt) end)
            log(("Braziers %d/%d"):format(i, #prompts))
            task.wait(BR.POST_FIRE_WAIT)
        end
    end

    task.wait(BR.POST_LIGHT_WAIT)

    local buildChild
    pcall(function()
        buildChild = workspace.DungeonMap.Ice.Area2Build.Build:GetChildren()[125]
    end)
    if buildChild then
        local pos
        if buildChild:IsA("BasePart") then pos = buildChild.Position
        else
            local ok, pivot = pcall(function() return buildChild:GetPivot() end)
            if ok and pivot then pos = pivot.Position end
        end
        if pos then
            root.CFrame = CFrame.new(pos + Vector3.new(0, 5, 0))
            root.AssemblyLinearVelocity  = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            log("Телепорт к Build[125]")
        end
    else
        warn("[Farm] Build[125] не найден")
    end

    task.wait(BR.FINAL_WAIT)
    return true
end

local function brazierMonitor()
    local lastAttempt = 0
    while true do
        if CONFIG.BRAZIERS.ENABLED and not state.rejoining and not state.atPickup and not state.paused
           and (tick() - lastAttempt) > BR.COOLDOWN then
            local found, txt = findBrazierText()
            if found then
                log(("Braziers %q"):format(txt or ""))
                lastAttempt = tick()
                task.spawn(function()
                    trySetPickup(handleBraziers)
                end)
            end
        end
        task.wait(BR.CHECK_DELAY)
    end
end

-- === МОНИТОР ИГРОКОВ В ДАНЖЕ ===
local PC = CONFIG.PLAYER_COUNT

local function playerCountMonitor()
    local waitingSince = 0

    while true do
        local count = #Players:GetPlayers()

        if count > PC.MAX_PLAYERS then
            if not state.paused and not state.rejoining then
                state.paused = true
                waitingSince = tick()
                setTarget(nil)
                print(("[Farm] В данже %d игроков > %d — ФАРМ НА ПАУЗЕ, ждём выхода")
                    :format(count, PC.MAX_PLAYERS))
            end
            task.wait(PC.PAUSE_POLL_DELAY)
        else
            if state.paused then
                local waited = tick() - waitingSince
                print(("[Farm] Игроков стало %d — выходим из паузы, ресет (ждали %.1fс)")
                    :format(count, waited))
                state.paused = false
                if waited <= PC.PAUSE_TIMEOUT then
                    fullRestartCycle("Игроки вышли")
                else
                    warn("[Farm] Ждали >" .. PC.PAUSE_TIMEOUT .. "с — продолжаем фарм без ресета")
                end
            end
            task.wait(PC.CHECK_DELAY)
        end
    end
end

-- === МОНИТОР МАЛЕНЬКОГО СЕРВЕРА ===
local function smallServerMonitor()
    if not CONFIG.SMALL_SERVER.ENABLED then return end
    if not IS_ANIMAL_SIM then return end

    task.spawn(function()
        task.wait(5)
        while true do
            task.wait(5)
            if state.rejoining or state.smallServerSearching then
                -- уже телепортимся
            else
                local count = #Players:GetPlayers()
                if count > CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER then
                    print(("[Farm] [SmallServer] На сервере %d игроков (лимит %d) — ищем маленький")
                        :format(count, CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER))
                    local ok = teleportToSmallServerWithRetry(CONFIG.SMALL_SERVER.TP_WATCHDOG)
                    if not ok then
                        print("[Farm] [SmallServer] Не нашли — повтор через "
                            .. CONFIG.SMALL_SERVER.REJOIN_DELAY .. "с")
                        task.wait(CONFIG.SMALL_SERVER.REJOIN_DELAY)
                    end
                end
            end
        end
    end)
end

-- === ANIMAL SIM: ХОДЬБА → ВЫБОР ДАНЖА → START ===
local function runAnimalSimMode()
    log("Режим Animal Simulator")
    task.spawn(function()
        waitForFullLoad(CONFIG.LOAD.ANIMAL_STARTUP_DELAY)
        task.wait(CONFIG.LOAD.ANIMAL_POST_WAIT)
        setupQueueOnTeleport()

        if CONFIG.SMALL_SERVER.ENABLED then
            local count = #Players:GetPlayers()
            if count > CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER then
                print(("[Farm] [SmallServer] В Animal Sim %d игроков > %d — ищем маленький")
                    :format(count, CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER))
                local okSmall = teleportToSmallServerWithRetry(CONFIG.SMALL_SERVER.TP_WATCHDOG)
                if okSmall then
                    return
                end
                print("[Farm] [SmallServer] Не удалось — продолжаем на этом сервере")
            end
        end

        walkToPoint(CONFIG.LOAD.DUNGEON_POS, CONFIG.LOAD.WALK_TIMEOUT)
        task.wait(0.5)

        if not selectDungeonType() then
            warn("[Farm] Ice не выбран — рестарт")
            fullRestartCycle("Ice не выбран")
            return
        end
        task.wait(0.3)

        local panel = getDungeonPanel()
        local finalTxt = getSlotText(panel)
        if not finalTxt or not string.find(finalTxt, DSEL.GOOD_STRING, 1, true) then
            warn(("[Farm] Перед Start слот не Ice (%q) — рестарт"):format(tostring(finalTxt)))
            fullRestartCycle("Слот не Ice перед Start")
            return
        end

        local startBtn
        if panel then
            startBtn = panel:FindFirstChild("Start", true)
        end
        if startBtn then
            log("Жму Start")
            clickGuiButton(startBtn)
        else
            warn("[Farm] Start не найдена")
        end
    end)
end

-- === ДАНЖ: ЗАПУСК ===
local function runDungeonMode()
    log("Режим данжа")

    for _, c in ipairs(state.conns) do pcall(function() c:Disconnect() end) end
    state.conns = {}
    table.insert(state.conns, UIS.InputBegan:Connect(function(input, gp)
        if gp then return end
        if input.KeyCode == Enum.KeyCode.K then
            if state.enabled then stop() else start() end
        elseif input.KeyCode == Enum.KeyCode.J then
            fullRestartCycle("manual (J)")
        end
    end))

    task.spawn(function()
        waitForFullLoad(CONFIG.LOAD.DUNGEON_STARTUP_DELAY)
        if state.rejoining then return end
        task.spawn(waveMonitor)
        task.spawn(fireCrystalMonitor)
        task.spawn(npcMonitor)
        task.spawn(brazierMonitor)
        task.spawn(playerCountMonitor)
        start()
    end)
end

-- === EXPORT ===
getgenv().AutoFarm = {
    start = start,
    stop = stop,
    restart = fullRestartCycle,
    selectDungeonType = selectDungeonType,
    getSlotText = getSlotText,
    findBestHumanoid = findBestHumanoid,
    isValidTarget = isValidTarget,
    findSmallServers = findSmallServers,
    teleportToSmallServer = teleportToSmallServer,
    teleportToSmallServerWithRetry = teleportToSmallServerWithRetry,
    applyPerformance = applyPerformance,
    state = state,
    CONFIG = CONFIG,
    isAnimalSim = IS_ANIMAL_SIM,
}

-- === BOOT ===
applyPerformance()

if IS_ANIMAL_SIM then
    runAnimalSimMode()
    smallServerMonitor()
else
    runDungeonMode()
end
