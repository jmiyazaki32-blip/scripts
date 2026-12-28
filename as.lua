-- ============================================================
--  Animal Simulator + Данж — автофарм (production-ready, refactored)
--  • CONFIG вверху, уровневое логирование + DEBUG-трассировка
--  • Guard-функции против фальш-старта и pre/during/post валидация
--  • Проверка Ice в данже (iceDungeonMonitor) + state machine
--  • Идемпотентный fullRestartCycle, защита от гонок и утечек
--  • FIX: убран двойной pickupLock в brazierMonitor, отключён/ослаблен кеш Braziers,
--         восстановлена работа Fireball / AutoAttack / clickLoop
-- ============================================================

-- === CONFIG ===
local CONFIG = {
    DEBUG = false,
    LOG_LEVEL = "INFO", -- FIX: DEBUG | INFO | WARN | ERROR

    GAME = {
        ANIMAL_SIM_PLACE_ID = 5712833750,
        LOADER_URL = "https://raw.githubusercontent.com/jmiyazaki32-blip/scripts/refs/heads/main/as.lua",
    },

    HOVER = {
        HEIGHT_ABOVE = 6.2,
        RESELECT_DELAY = 0.2,
        CLICK_RATE = 0.5,
        CLICK_ENABLED = true,
        RENDER_THROTTLE = 0.03, -- OPT: троттлинг позиционирования в Heartbeat
        MAX_TARGET_DIST = 2500,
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
        PICKUP_NAME_WEAPON = "Pickup_Weapon", -- FIX: вынесено из магии
        PICKUP_NAME_POTION = "Pickup_Potion", -- FIX: вынесено из магии
        FOLDER_NAME = "DungeonPickups",
        HITBOX_NAME = "Hitbox",
        LOOP_DELAY = 0.15,
    },

    FIREBALL = {
        NAME = "Fireball",
        EQUIP_RETRY = 0.2,
        EQUIP_CONFIRM_WAIT = 0.3,
        AUTO_CLICK_COOLDOWN = 0.8,
        AUTO_POST_WAIT = 0.3,
        LOOP_DELAY = 0.1,
    },

    WAVE = {
        ENABLED = true,
        CHECK_DELAY = 0.5,
        RECHECK_DELAY = 0.15,
        LABEL_NIL_GRACE = 5.0,
        HUD_NAME = "DungeonHUD",
        WAVE_BAR_NAME = "WaveBar",
        LABEL_NAME = "TextLabel",
    },

    FIRE_CRYSTAL = {
        ENABLED = true,
        STRING = "Find the fire crystal",
        STRING_LOWER = "find the fire crystal", -- OPT: предвычислено
        CHECK_DELAY = 0.5,
        CACHE_TTL = 2.0,
    },

    NPC = {
        ENABLED = true,
        CHECK_DELAY = 0.5,
        GONE_DELAY = 10.0,
        START_GRACE = 15.0,
        NAME_FILTER = nil,
        FOLDER_NAME = "NPC",
        CACHE_TTL = 0.4,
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
        MAP_ROOT = "DungeonMap",
        BIOME_NAME = "Ice",
        SWITCHES_PATH = { "DungeonMap", "Ice", "Goals", "Switches" },
        BUILD_PATH = { "DungeonMap", "Ice", "Area2Build", "Build" },
        BUILD_INDEX = 125,
        CACHE_TTL = 0, -- FIX: не держим устаревший TextLabel в кеше
    },

    -- FIX: новая секция проверки Ice в данже
    ICE_CHECK = {
        ENABLED = true,
        CHECK_DELAY = 0.5,
        POLL_DELAY = 0.75,
        WAIT_TIMEOUT = 300.0,
        STRING = "Ice",
        STRING_LOWER = "ice", -- OPT
        LOG_EVERY = 10.0,
        CACHE_TTL = 3.0,
        SEARCH_PATHS = {
            { "PlayerGui", "DungeonHUD" },
            { "PlayerGui", "DungeonPartyGui", "Panel" },
            { "Workspace", "DungeonMap" },
        },
        KNOWN_BAD_LOWER = { "toy", "city", "candy", "lava", "magma", "desert" },
    },

    PLAYER_COUNT = {
        ENABLED = true,
        CHECK_DELAY = 2.0,
        MAX_PLAYERS = 1,
        PAUSE_POLL_DELAY = 1.0,
        PAUSE_TIMEOUT = 300.0,
    },

    ANTI_AFK = {
        ENABLED = true,
        INTERVAL = 60.0,
    },

    DUNGEON_SELECT = {
        SLOT_INDEX = 7,
        BAD_STRING = "Toy",
        GOOD_STRING = "Ice",
        GOOD_STRING_LOWER = "ice", -- OPT
        MAX_NEXT_CLICKS = 15,
        NEXT_WAIT = 0.6,
        POST_START_WAIT = 0.3,
        GUI_NAME = "DungeonPartyGui",
        PANEL_NAME = "Panel",
        START_NAME = "Start",
        NEXT_NAME = "Next",
        CACHE_TTL = 1.5,
    },

    LOAD = {
        TIMEOUT = 60,
        ANIMAL_STARTUP_DELAY = 2.0,
        DUNGEON_STARTUP_DELAY = 5.0,
        RESPAWN_TIMEOUT = 15.0,
        DUNGEON_POS = Vector3.new(-141, 644, 456),
        WALK_TIMEOUT = 20.0,
        WALK_THRESHOLD = 6.5,
        WALK_REISSUE_INTERVAL = 2.0,
        ANIMAL_POST_WAIT = 2.0,
        HRP_TIMEOUT = 30.0,
        POST_WALK_WAIT = 0.5,
        POST_SELECT_WAIT = 0.3,
    },

    TELEPORT = {
        REJOINING_TIMEOUT = 30.0,
        RETRY_COOLDOWN = 5.0,
        METHOD_TIMEOUT = 5.0,
        PLACE_POLL_INTERVAL = 0.3,
    },

    SMALL_SERVER = {
        ENABLED = true,
        MAX_PLAYERS_ON_SERVER = 3,
        API_TIMEOUT = 5.0,
        RETRY_ON_LARGE = true,
        REJOIN_DELAY = 2.0,
        MAX_PAGES = 3,
        PAGE_DELAY = 0.2,
    },

    -- FIX: настройки валидации и retry/backoff
    VALIDATION = {
        DEFAULT_INTERVAL = 0.15,
        MAX_RETRIES = 3,
        BASE_BACKOFF = 0.25,
        MAX_BACKOFF = 2.0,
        BUTTON_TIMEOUT = 5.0,
        TELEPORT_MAX_ATTEMPTS = 3,
    },

    UI = {
        CENTER_NOTIF = "CenterNotification",
        AUTO_ATTACK_STATE = "AutoAttackState",
        CLICK_HOLD_SEC = 0.03,
        MOUSE_MOVE_SEC = 0.02,
    },
}

-- === ЛОГГЕР ===
local LOG_LEVELS = { DEBUG = 1, INFO = 2, WARN = 3, ERROR = 4 }
local function currentLogLevel()
    if CONFIG.DEBUG then return LOG_LEVELS.DEBUG end
    return LOG_LEVELS[CONFIG.LOG_LEVEL] or LOG_LEVELS.INFO
end

local function logMsg(level, ...)
    local lvl = LOG_LEVELS[level] or LOG_LEVELS.INFO
    if lvl < currentLogLevel() then return end
    local prefix = "[Farm][" .. level .. "]"
    if level == "WARN" or level == "ERROR" then
        warn(prefix, ...)
    else
        print(prefix, ...)
    end
end

local function log(...) logMsg("DEBUG", ...) end

local function safeCall(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then logMsg("WARN", "safeCall error:", result) end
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

-- === LOCALPLAYER ===
local player = Players.LocalPlayer
if not player then
    logMsg("INFO", "LocalPlayer не готов — жду...")
    local t0 = os.clock()
    while not Players.LocalPlayer and (os.clock() - t0) < 30 do task.wait(0.1) end
    player = Players.LocalPlayer
    if not player then error("[Farm] LocalPlayer нет за 30с") end
end
logMsg("INFO", "LocalPlayer:", player.Name)

local ANIMAL_SIM_PLACE_ID = CONFIG.GAME.ANIMAL_SIM_PLACE_ID
local IS_ANIMAL_SIM = (game.PlaceId == ANIMAL_SIM_PLACE_ID)
logMsg("INFO", ("PlaceId=%d | режим: %s"):format(game.PlaceId, IS_ANIMAL_SIM and "ANIMAL_SIM" or "DUNGEON"))

-- === STATE & STATE MACHINE ===
local MODE = {
    IDLE = "IDLE",
    FARMING = "FARMING",
    PAUSED_MANY_PLAYERS = "PAUSED_MANY_PLAYERS",
    PAUSED_NO_ICE = "PAUSED_NO_ICE",
    REJOINING = "REJOINING",
    FAILED = "FAILED",
}

local state = getgenv().AutoFarmState or {}
state.enabled              = state.enabled              or false
state.paused               = state.paused               or false
state.mode                 = state.mode                 or MODE.IDLE
state.target               = state.target               or nil
state.humanoid             = state.humanoid             or nil
state.conns                = state.conns                or {}
state.loopThread           = state.loopThread           or nil
state.clickThread          = state.clickThread          or nil
state.pickupThread         = state.pickupThread         or nil
state.autoThread           = state.autoThread           or nil
state.renderConn           = state.renderConn           or nil
state.teleportFailedConn   = state.teleportFailedConn   or nil
state.atPickup             = state.atPickup             or false
state.pickupLock           = state.pickupLock           or false -- FIX: атомарный lock для пикапов
state.lastPotionTime       = state.lastPotionTime       or 0
state.lastWeaponTime       = state.lastWeaponTime       or 0
state.rejoining            = state.rejoining            or false
state.restartToken         = state.restartToken         or 0 -- FIX: токен отмены устаревших таймеров
state.smallServerSearching = state.smallServerSearching or false
state.iceWaitActive        = state.iceWaitActive        or false -- FIX
state.iceWaitSince         = state.iceWaitSince         or 0     -- FIX
state.iceCachedPath        = state.iceCachedPath        or nil
state.iceCachedAt          = state.iceCachedAt          or 0
state.npcCached            = state.npcCached            or nil
state.npcCachedAt          = state.npcCachedAt          or 0
state.panelCached          = state.panelCached          or nil
state.panelCachedAt        = state.panelCachedAt        or 0
state.lastLoggedTargetPath = state.lastLoggedTargetPath or nil
getgenv().AutoFarmState = state

local function setMode(newMode, reason)
    if state.mode == newMode then return end
    local prev = state.mode
    state.mode = newMode
    -- FIX: единая синхронизация paused/rejoining с state machine
    if newMode == MODE.REJOINING then
        state.paused = true
    elseif newMode == MODE.PAUSED_NO_ICE or newMode == MODE.PAUSED_MANY_PLAYERS then
        state.paused = true
    elseif newMode == MODE.FARMING then
        state.paused = false
        state.iceWaitActive = false
        state.iceWaitSince = 0
    elseif newMode == MODE.IDLE then
        state.paused = false
    end
    log(("Mode %s -> %s (%s)"):format(prev, newMode, reason or ""))
end

local function cancelThreadSafe(thread)
    -- FIX: безопасная отмена корутины без падения на мёртвом/завершённом потоке
    if not thread then return end
    pcall(function()
        if coroutine.status(thread) ~= "dead" then
            task.cancel(thread)
        end
    end)
end

-- === VALIDATION HELPERS ===
local function waitForCondition(predicate, timeout, interval)
    -- VALIDATE: ожидание фактического условия с таймаутом
    timeout = timeout or 5.0
    interval = interval or CONFIG.VALIDATION.DEFAULT_INTERVAL
    local deadline = os.clock() + timeout
    while os.clock() < deadline do
        local ok, res = pcall(predicate)
        if ok and res then return true, res end
        task.wait(interval)
    end
    local ok, res = pcall(predicate)
    if ok and res then return true, res end
    return false, nil
end

local function validateAction(name, preFn, actionFn, postFn, retryCfg)
    -- VALIDATE: pre -> action -> post с retry, backoff и rollback
    retryCfg = retryCfg or {}
    local maxRetries = retryCfg.maxRetries or CONFIG.VALIDATION.MAX_RETRIES
    local baseBackoff = retryCfg.baseBackoff or CONFIG.VALIDATION.BASE_BACKOFF
    local maxBackoff = retryCfg.maxBackoff or CONFIG.VALIDATION.MAX_BACKOFF
    local rollbackFn = retryCfg.rollbackFn

    for attempt = 1, maxRetries do
        if preFn then
            local preOk, preErr = pcall(preFn)
            if not preOk or not preErr then
                log(("validateAction[%s] pre failed (attempt %d/%d): %s"):format(name, attempt, maxRetries, tostring(preErr)))
            else
                local actOk, actRes = pcall(actionFn)
                if actOk and actRes ~= false then
                    local postOk, postRes = pcall(postFn)
                    if postOk and postRes then
                        log(("validateAction[%s] OK (attempt %d)"):format(name, attempt))
                        return true, postRes
                    end
                    log(("validateAction[%s] post failed (attempt %d/%d): %s"):format(name, attempt, maxRetries, tostring(postRes)))
                else
                    log(("validateAction[%s] action failed (attempt %d/%d): %s"):format(name, attempt, maxRetries, tostring(actRes)))
                end
            end
        end

        if rollbackFn then
            pcall(rollbackFn, attempt)
        end

        if attempt < maxRetries then
            local backoff = math.min(maxBackoff, baseBackoff * (2 ^ (attempt - 1)))
            task.wait(backoff)
        end
    end

    logMsg("WARN", ("validateAction[%s] FAILED after %d attempts"):format(name, maxRetries))
    return false, nil
end

-- === GUARD-ФУНКЦИИ (АНТИ-ФАЛЬШ-СТАРТ) ===
local function getCharacterParts()
    local char = player.Character
    if not char or not char.Parent then return nil, nil, nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hrp:IsA("BasePart") or not hrp:IsDescendantOf(workspace) then
        return char, nil, hum
    end
    if not hum or hum.Health <= 0 then
        return char, hrp, nil
    end
    local stOk, humState = pcall(function() return hum:GetState() end)
    if stOk and humState == Enum.HumanoidStateType.Dead then
        return char, hrp, nil
    end
    return char, hrp, hum
end

local function getNPC(forceRefresh)
    -- OPT: кеширование NPC с TTL
    local now = os.clock()
    if not forceRefresh and state.npcCached and (now - state.npcCachedAt) < CONFIG.NPC.CACHE_TTL then
        if state.npcCached.Parent == workspace then
            return state.npcCached
        end
    end
    local npc = workspace:FindFirstChild(CONFIG.NPC.FOLDER_NAME)
    state.npcCached = npc
    state.npcCachedAt = now
    return npc
end

local function isPlayerGuiReady()
    local pg = player:FindFirstChild("PlayerGui")
    return pg ~= nil and pg.Parent == player
end

local function isReadyToFarm()
    -- GUARD: проверка готовности к запуску фарма
    if state.rejoining or state.iceWaitActive then return false, "rejoining/iceWait" end
    if not isPlayerGuiReady() then return false, "PlayerGui not ready" end
    local char, hrp, hum = getCharacterParts()
    if not char or not hrp or not hum then return false, "Character/HRP/Humanoid not ready" end
    local npc = getNPC()
    if not npc then return false, "NPC folder missing" end
    return true, "ok"
end

-- === TELEPORT INIT FAILED ===
local function bindTeleportInitFailed()
    if state.teleportFailedConn then
        pcall(function() state.teleportFailedConn:Disconnect() end)
        state.teleportFailedConn = nil
    end
    local ok, conn = pcall(function()
        return Teleport.TeleportInitFailed:Connect(function(plr, errCode, msg)
            if plr == player then
                logMsg("WARN", ("TeleportInitFailed: %s — %s"):format(tostring(errCode), tostring(msg)))
                state.restartToken += 1 -- FIX: отменяем старый таймер сброса
                state.rejoining = false
                if state.mode == MODE.REJOINING then
                    setMode(MODE.IDLE, "TeleportInitFailed")
                end
            end
        end)
    end)
    if ok then state.teleportFailedConn = conn end
end
bindTeleportInitFailed()

-- === КЛИКИ ===
local function clickAt(x, y)
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize
    if not vp or vp.X <= 0 or vp.Y <= 0 then
        logMsg("WARN", "clickAt: invalid ViewportSize")
        return false
    end

    local pos = Vector2.new(x, y)
    -- OPT: первый успешный метод с ранним выходом
    local okVU = pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:Button1Down(pos)
        task.wait(CONFIG.UI.CLICK_HOLD_SEC)
        VirtualUser:Button1Up(pos)
    end)
    if okVU then return true end

    local okVIM = pcall(function()
        VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
        task.wait(CONFIG.UI.CLICK_HOLD_SEC)
        VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end)
    if okVIM then return true end

    local okExploit = pcall(function()
        if type(mousemove) == "function" then
            mousemove(x, y)
            task.wait(CONFIG.UI.MOUSE_MOVE_SEC)
        end
        if type(mouse1click) == "function" then
            mouse1click()
        else
            error("mouse1click unavailable")
        end
    end)
    if okExploit then return true end

    logMsg("WARN", "clickAt: все методы клика не сработали")
    return false
end

local function isGuiButtonReady(btn)
    if not btn or not btn:IsDescendantOf(player) then return false end
    if btn:IsA("GuiObject") then
        if not btn.Visible then return false end
        if btn.AbsoluteSize.X <= 1 or btn.AbsoluteSize.Y <= 1 then return false end
        if btn:IsA("GuiButton") and btn.Active == false then return false end
    end
    return true
end

local function clickGuiButton(btn)
    if not btn or not btn:IsDescendantOf(player) then return false end
    local fired = false
    if btn:IsA("GuiButton") and type(firesignal) == "function" then
        local ok1 = pcall(function() firesignal(btn.MouseButton1Click) end)
        local ok2 = pcall(function() firesignal(btn.Activated) end)
        fired = ok1 or ok2
    end
    local pos = btn.AbsolutePosition + btn.AbsoluteSize / 2
    local clicked = clickAt(pos.X, pos.Y)
    return fired or clicked
end

local function clickCenter()
    local cam = workspace.CurrentCamera
    if not cam then return false end
    local vp = cam.ViewportSize
    if vp.X <= 0 or vp.Y <= 0 then return false end
    return clickAt(vp.X / 2, vp.Y / 2)
end

-- === ANTI-AFK ===
local antiAfkStarted = false
local function startAntiAfk()
    if not CONFIG.ANTI_AFK.ENABLED or antiAfkStarted then return end
    antiAfkStarted = true
    task.spawn(function()
        while true do
            task.wait(CONFIG.ANTI_AFK.INTERVAL)
            safeCall(function()
                VirtualUser:CaptureController()
                VirtualUser:KeyDown(Enum.KeyCode.Space)
                task.wait(0.1)
                VirtualUser:KeyUp(Enum.KeyCode.Space)
            end)
            safeCall(function()
                if type(mousemove) == "function" then
                    mousemove(math.random(100, 800), math.random(100, 600))
                end
            end)
            log("AntiAFK tick")
        end
    end)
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
        queued = select(1, safeCall(queue_on_teleport, loaderStr))
    end
    if not queued and syn and type(syn.queue_on_teleport) == "function" then
        queued = select(1, safeCall(syn.queue_on_teleport, loaderStr))
    end
    if not queued and fluxus and type(fluxus.queue_on_teleport) == "function" then
        queued = select(1, safeCall(fluxus.queue_on_teleport, loaderStr))
    end
    log("setupQueueOnTeleport:", queued)
    return queued
end

-- === WAIT FOR LOAD ===
local function waitForFullLoad(startupDelay)
    startupDelay = startupDelay or 2.0
    if not game:IsLoaded() then
        local loaded = false
        local conn
        conn = game.Loaded:Connect(function()
            loaded = true
            if conn then conn:Disconnect() end
        end)
        waitForCondition(function() return loaded or game:IsLoaded() end, CONFIG.LOAD.TIMEOUT, 0.2)
        if conn then pcall(function() conn:Disconnect() end) end
    end

    local okGui = waitForCondition(isPlayerGuiReady, CONFIG.LOAD.TIMEOUT, 0.2)
    if not okGui then
        logMsg("WARN", "PlayerGui не загрузился за " .. CONFIG.LOAD.TIMEOUT .. "с")
        return false
    end

    local okChar = waitForCondition(function()
        return player.Character ~= nil and player.Character.Parent ~= nil
    end, CONFIG.LOAD.TIMEOUT, 0.2)
    if not okChar then
        logMsg("WARN", "Персонаж не появился за " .. CONFIG.LOAD.TIMEOUT .. "с")
        return false
    end

    local okHrp = waitForCondition(function()
        local char = player.Character
        return char and char:FindFirstChild("HumanoidRootPart") ~= nil
    end, CONFIG.LOAD.TIMEOUT, 0.2)
    if not okHrp then
        logMsg("WARN", "HumanoidRootPart не появился за " .. CONFIG.LOAD.TIMEOUT .. "с")
        return false
    end

    log(("Load пауза %.1fс..."):format(startupDelay))
    task.wait(startupDelay)
    local char, hrp, hum = getCharacterParts()
    if not char or not hrp or not hum or not isPlayerGuiReady() then
        logMsg("WARN", "Load пост-проверка не пройдена")
        return false
    end
    log("Load готов")
    return true
end

-- === ХОДЬБА ===
local function walkToPoint(targetPos, timeout)
    if typeof(targetPos) ~= "Vector3" then return false end
    timeout = timeout or CONFIG.LOAD.WALK_TIMEOUT
    local char, hrp, hum = getCharacterParts()
    if not char or not hrp or not hum then return false end

    log(("Walk → %s"):format(tostring(targetPos)))
    local okMove = pcall(function() hum:MoveTo(targetPos) end)
    if not okMove then return false end

    local t0 = os.clock()
    local lastReissue = t0
    local threshold = CONFIG.LOAD.WALK_THRESHOLD
    while (os.clock() - t0) < timeout do
        local c, r, h = getCharacterParts()
        if not c or not r or not h then return false end
        local dist = (r.Position - targetPos).Magnitude
        if dist < threshold then
            pcall(function() h:MoveTo(r.Position) end)
            return true
        end
        if (os.clock() - lastReissue) > CONFIG.LOAD.WALK_REISSUE_INTERVAL then
            lastReissue = os.clock()
            pcall(function() h:MoveTo(targetPos) end)
        end
        task.wait(0.2)
    end
    local _, r = getCharacterParts()
    return r ~= nil and (r.Position - targetPos).Magnitude < threshold
end

-- === NPC ===
local function isValidTarget(h)
    if not h or not h:IsA("Humanoid") then return false end
    if not h.Parent or not h.Parent:IsDescendantOf(workspace) then return false end
    if h.Health <= 0 then return false end
    local ok, st = pcall(function() return h:GetState() end)
    if ok and st == Enum.HumanoidStateType.Dead then return false end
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
    return ok and pos or nil
end

local function findBestHumanoid()
    local npc = getNPC()
    if not npc then return nil end
    local _, root = getCharacterParts()
    local myPos = root and root.Position
    local filter = CONFIG.NPC.NAME_FILTER
    local best, bestScore

    for _, d in ipairs(npc:GetDescendants()) do
        if d:IsA("Humanoid") and isValidTarget(d) then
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
        local path = state.target.Name
        if state.lastLoggedTargetPath ~= path then
            state.lastLoggedTargetPath = path
            log(("[Hover] Цель: %s (HP %d/%d)"):format(path, h.Health, h.MaxHealth))
        end
    else
        state.lastLoggedTargetPath = nil
        log("[Hover] Цель сброшена")
    end
end

-- === ПИКАПЫ ===
local function getPickupHitbox(name)
    local dp = workspace:FindFirstChild(CONFIG.PICKUPS.FOLDER_NAME)
    if not dp then return nil end
    local p = dp:FindFirstChild(name)
    if not p or not p:IsDescendantOf(workspace) then return nil end
    local hb = p:FindFirstChild(CONFIG.PICKUPS.HITBOX_NAME)
    if hb and hb:IsA("BasePart") and hb:IsDescendantOf(workspace) then
        return hb
    end
    return nil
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
    local cn = pg:FindFirstChild(CONFIG.UI.CENTER_NOTIF)
    if not cn then return nil end
    return cn:FindFirstChild(CONFIG.UI.AUTO_ATTACK_STATE)
end

local function getAutoAttackButton()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local ok, btn = pcall(function()
        return pg.TopbarStandard.Holders.Left.AutoAttack.IconButton.Menu.IconSpot.ClickRegion
    end)
    return ok and btn or nil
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

-- === ПРОВЕРКА ICE В ДАНЖЕ ===
local function resolvePath(pathList)
    local curr = game
    for i, seg in ipairs(pathList) do
        if i == 1 and seg == "PlayerGui" then
            curr = player:FindFirstChild("PlayerGui")
        elseif i == 1 and seg == "Workspace" then
            curr = workspace
        else
            curr = curr and curr:FindFirstChild(seg)
        end
        if not curr then return nil end
    end
    return curr
end

local function matchIceInObject(obj)
    if not obj then return nil end
    local needle = CONFIG.ICE_CHECK.STRING_LOWER

    local okAttr, attrs = pcall(function() return obj:GetAttributes() end)
    if okAttr and type(attrs) == "table" then
        for k, v in pairs(attrs) do
            if type(v) == "string" and string.find(string.lower(v), needle, 1, true) then
                return ("Attr:%s=%s"):format(tostring(k), v)
            end
        end
    end

    if obj:IsA("TextLabel") or obj:IsA("TextButton") then
        local txt = obj.Text
        if type(txt) == "string" and string.find(string.lower(txt), needle, 1, true) then
            return ("Text=%q"):format(txt)
        end
    elseif obj:IsA("StringValue") then
        if string.find(string.lower(obj.Value), needle, 1, true) then
            return ("StringValue=%q"):format(obj.Value)
        end
    elseif obj:IsA("ObjectValue") and obj.Value then
        if string.find(string.lower(obj.Value.Name), needle, 1, true) then
            return ("ObjectValue=%s"):format(obj.Value.Name)
        end
    end

    if obj.Parent and obj.Parent.Name == CONFIG.BRAZIERS.MAP_ROOT then
        if string.find(string.lower(obj.Name), needle, 1, true) then
            return ("Folder=%s"):format(obj.Name)
        end
    end

    return nil
end

local function findIceIndicator(forceRefresh)
    if not CONFIG.ICE_CHECK.ENABLED then return true, "disabled" end
    local now = os.clock()

    if not forceRefresh and state.iceCachedPath and (now - state.iceCachedAt) < CONFIG.ICE_CHECK.CACHE_TTL then
        local obj = state.iceCachedPath
        if obj and obj.Parent then
            local reason = matchIceInObject(obj)
            if reason then return true, obj:GetFullName() .. " (" .. reason .. ")" end
        end
    end

    for _, pathList in ipairs(CONFIG.ICE_CHECK.SEARCH_PATHS) do
        local root = resolvePath(pathList)
        if root then
            local reason = matchIceInObject(root)
            if reason then
                state.iceCachedPath, state.iceCachedAt = root, now
                return true, root:GetFullName() .. " (" .. reason .. ")"
            end
            for _, d in ipairs(root:GetDescendants()) do
                local r = matchIceInObject(d)
                if r then
                    state.iceCachedPath, state.iceCachedAt = d, now
                    return true, d:GetFullName() .. " (" .. r .. ")"
                end
            end
        end
    end

    local map = workspace:FindFirstChild(CONFIG.BRAZIERS.MAP_ROOT)
    if map then
        for _, child in ipairs(map:GetChildren()) do
            local r = matchIceInObject(child)
            if r then
                state.iceCachedPath, state.iceCachedAt = child, now
                return true, child:GetFullName() .. " (" .. r .. ")"
            end
        end
    end

    local pg = player:FindFirstChild("PlayerGui")
    if pg then
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextLabel") or d:IsA("StringValue") then
                local r = matchIceInObject(d)
                if r then
                    state.iceCachedPath, state.iceCachedAt = d, now
                    return true, d:GetFullName() .. " (" .. r .. ")"
                end
            end
        end
    end

    return false, nil
end

-- === ЦИКЛЫ ФАРМА ===
local function watchLoop()
    while state.enabled do
        if not state.paused and not state.rejoining then
            if not isValidTarget(state.humanoid) then
                setTarget(nil)
                while state.enabled and not state.paused and not state.rejoining and not isValidTarget(state.humanoid) do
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
    -- FIX: не блокируем клики/фаерболлы жёстким state.mode == MODE.FARMING
    while state.enabled do
        if CONFIG.HOVER.CLICK_ENABLED and state.target
           and not state.atPickup and not state.rejoining and not state.paused then
            local _, root = getCharacterParts()
            if root then
                clickCenter()
                local char = player.Character
                local tool = char and char:FindFirstChildOfClass("Tool")
                if tool and string.find(tool.Name, CONFIG.FIREBALL.NAME, 1, true) then
                    pcall(function() tool:Activate() end)
                end
            end
        end
        task.wait(CONFIG.HOVER.CLICK_RATE)
    end
end

local function trySetPickup(fn, ...)
    -- FIX: атомарный lock без окна между проверкой и установкой
    if state.pickupLock or state.atPickup then return false end
    state.pickupLock = true
    state.atPickup = true
    local ok, result = pcall(fn, ...)
    state.atPickup = false
    state.pickupLock = false
    if not ok then logMsg("WARN", "Pickup error:", result) end
    return ok and result
end

local function goToPickup(hitbox, offY, dur)
    if not hitbox or not hitbox:IsDescendantOf(workspace) then return false end
    local _, root = getCharacterParts()
    if not root then return false end
    local prevAnchored = root.Anchored
    local ok = pcall(function()
        root.CFrame = CFrame.new(hitbox.Position + Vector3.new(0, offY, 0))
        root.AssemblyLinearVelocity  = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end)
    if not ok then return false end
    task.wait(dur)
    local _, rootAfter = getCharacterParts()
    if rootAfter and rootAfter.Anchored ~= prevAnchored then
        pcall(function() rootAfter.Anchored = prevAnchored end)
    end
    return true
end

local function pickupLoop()
    local P = CONFIG.PICKUPS
    while state.enabled do
        if not state.atPickup and not state.pickupLock
           and not state.rejoining and not state.paused then
            local _, root, ph = getCharacterParts()
            if ph and root then
                if P.WEAPON_ENABLED and (os.clock() - state.lastWeaponTime) > P.WEAPON_COOLDOWN then
                    local hb = getPickupHitbox(P.PICKUP_NAME_WEAPON)
                    if hb then
                        state.lastWeaponTime = os.clock()
                        trySetPickup(goToPickup, hb, P.WEAPON_OFFSET_Y, P.WEAPON_DURATION)
                    end
                end
                if not state.atPickup and ph.MaxHealth > 0 then
                    if (ph.Health / ph.MaxHealth) <= P.LOW_HP_PERCENT
                       and (os.clock() - state.lastPotionTime) > P.POTION_COOLDOWN then
                        local hb = getPickupHitbox(P.PICKUP_NAME_POTION)
                        if hb then
                            state.lastPotionTime = os.clock()
                            trySetPickup(goToPickup, hb, P.POTION_OFFSET_Y, P.POTION_DURATION)
                        end
                    end
                end
            end
        end
        task.wait(P.LOOP_DELAY)
    end
end

local function autoLoop()
    -- FIX: не блокируем экипировку Fireball и клик AutoAttack по state.mode
    local F = CONFIG.FIREBALL
    local nextCheck, lastClickAt = 0, 0
    while state.enabled do
        if not state.rejoining and not state.paused and os.clock() >= nextCheck then
            nextCheck = os.clock() + F.EQUIP_RETRY
            local _, _, hum = getCharacterParts()
            if hum then
                local tool, equipped = findFireballTool()
                if tool and not equipped then
                    pcall(function() hum:EquipTool(tool) end)
                    task.wait(F.EQUIP_CONFIRM_WAIT)
                end
                local stateGui  = getAutoAttackState()
                local isVisible = stateGui and stateGui:IsA("GuiObject") and stateGui.Visible
                if not isVisible and (os.clock() - lastClickAt) > F.AUTO_CLICK_COOLDOWN then
                    local btn = getAutoAttackButton()
                    if btn then
                        log("[Auto] AutoAttackState OFF — клик Topbar")
                        local pos = btn.AbsolutePosition + btn.AbsoluteSize / 2
                        local clicked = clickAt(pos.X, pos.Y) or clickGuiButton(btn)
                        if clicked then
                            lastClickAt = os.clock()
                            task.wait(F.AUTO_POST_WAIT)
                            makeAutoAttackStateVisible()
                        end
                    end
                end
            end
        end
        task.wait(F.LOOP_DELAY)
    end
end

-- === РЕНДЕР / HEARTBEAT ===
local lastHoverPos, lastLookPos, cachedTargetRoot
local lastRenderTick = 0

local function onHeartbeat()
    local now = os.clock()
    if (now - lastRenderTick) < CONFIG.HOVER.RENDER_THROTTLE then return end
    lastRenderTick = now

    if not state.enabled or state.atPickup or state.rejoining or state.paused then
        return
    end
    local _, root = getCharacterParts()
    if not root then return end

    local tgt = state.target
    if tgt and tgt.Parent and isValidTarget(state.humanoid) then
        if not cachedTargetRoot or not cachedTargetRoot.Parent or not cachedTargetRoot:IsDescendantOf(tgt) then
            cachedTargetRoot = (tgt:IsA("Model") and (tgt.PrimaryPart or tgt:FindFirstChild("HumanoidRootPart"))) or nil
        end
        local pos
        if cachedTargetRoot then
            pos = cachedTargetRoot.Position
        else
            local ok, pivot = pcall(function() return tgt:GetPivot() end)
            if ok and pivot then pos = pivot.Position end
        end
        if pos then
            lastLookPos  = pos
            lastHoverPos = pos + Vector3.new(0, CONFIG.HOVER.HEIGHT_ABOVE, 0)
        end
    else
        cachedTargetRoot = nil
    end

    if not lastHoverPos or not lastLookPos then return end
    local ok = pcall(function()
        root.CFrame = CFrame.new(lastHoverPos, lastLookPos)
        root.AssemblyLinearVelocity  = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end)
    if not ok then
        lastHoverPos, lastLookPos = nil, nil
    end
end

-- === STOP / START ===
local function stop()
    if not state.enabled and not state.renderConn then return end
    state.enabled    = false
    state.atPickup   = false
    state.pickupLock = false
    if state.mode == MODE.FARMING then
        setMode(MODE.IDLE, "stop()")
    end
    if state.renderConn then
        pcall(function() state.renderConn:Disconnect() end)
        state.renderConn = nil
    end
    cancelThreadSafe(state.loopThread);   state.loopThread   = nil
    cancelThreadSafe(state.clickThread);  state.clickThread  = nil
    cancelThreadSafe(state.pickupThread); state.pickupThread = nil
    cancelThreadSafe(state.autoThread);   state.autoThread   = nil
    lastHoverPos, lastLookPos, cachedTargetRoot = nil, nil, nil
    setTarget(nil)
    log("Hover ВЫКЛЮЧЕНО")
end

local function start()
    if state.enabled then return true end
    local ready, reason = isReadyToFarm()
    if not ready then
        logMsg("WARN", "start() отклонён guard-проверкой:", reason)
        return false
    end
    state.enabled    = true
    state.atPickup   = false
    state.pickupLock = false
    setMode(MODE.FARMING, "start()")
    local h = findBestHumanoid()
    if isValidTarget(h) then setTarget(h) end
    state.loopThread   = task.spawn(watchLoop)
    state.clickThread  = task.spawn(clickLoop)
    state.pickupThread = task.spawn(pickupLoop)
    state.autoThread   = task.spawn(autoLoop)
    state.renderConn   = RunService.Heartbeat:Connect(onHeartbeat)
    log("Hover ВКЛЮЧЕНО")
    return true
end

-- === ВЫБОР ДАНЖА ===
local DSEL = CONFIG.DUNGEON_SELECT

local function getDungeonPanel(forceRefresh)
    local now = os.clock()
    if not forceRefresh and state.panelCached and (now - state.panelCachedAt) < DSEL.CACHE_TTL then
        if state.panelCached:IsDescendantOf(player) then
            return state.panelCached
        end
    end
    local myPG = player:FindFirstChild("PlayerGui")
    if myPG then
        local gui = myPG:FindFirstChild(DSEL.GUI_NAME)
        local panel = gui and gui:FindFirstChild(DSEL.PANEL_NAME)
        if panel then
            state.panelCached, state.panelCachedAt = panel, now
            return panel
        end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        local pg = plr:FindFirstChild("PlayerGui")
        local gui = pg and pg:FindFirstChild(DSEL.GUI_NAME)
        local panel = gui and gui:FindFirstChild(DSEL.PANEL_NAME)
        if panel then
            state.panelCached, state.panelCachedAt = panel, now
            return panel
        end
    end
    return nil
end

local function isPanelReady(panel)
    if not panel or not panel:IsDescendantOf(player) then return false end
    if panel:IsA("GuiObject") and not panel.Visible then return false end
    return true
end

local function getSlotText(panel)
    if not isPanelReady(panel) then return nil end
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

local function isSlotIce(panel)
    local txt = getSlotText(panel)
    return txt ~= nil and string.find(string.lower(txt), DSEL.GOOD_STRING_LOWER, 1, true) ~= nil, txt
end

local function isReadyToStartDungeon(panel)
    if not isPanelReady(panel) then return false, "panel not ready" end
    local okIce, txt = isSlotIce(panel)
    if not okIce then return false, "slot is not Ice: " .. tostring(txt) end
    local startBtn = panel:FindFirstChild(DSEL.START_NAME, true)
    if not isGuiButtonReady(startBtn) then return false, "Start button not ready" end
    return true, startBtn
end

local function selectDungeonType()
    local okReady, panel = waitForCondition(function()
        local p = getDungeonPanel(true)
        return isPanelReady(p) and getSlotText(p) ~= nil and p or nil
    end, CONFIG.VALIDATION.BUTTON_TIMEOUT, 0.25)

    if not okReady or not panel then
        logMsg("WARN", "DungeonPanel не готов")
        return false
    end

    local isIce, txt = isSlotIce(panel)
    if isIce then
        log("Уже Ice:", txt)
        return true
    end

    local nextBtn = panel:FindFirstChild(DSEL.NEXT_NAME, true)
    if not isGuiButtonReady(nextBtn) then
        logMsg("WARN", "Кнопка Next не найдена или неактивна")
        return false
    end

    for i = 1, DSEL.MAX_NEXT_CLICKS do
        local prevTxt = getSlotText(panel)
        local clicked = validateAction(
            "NextSlotClick",
            function() return isGuiButtonReady(nextBtn) end,
            function() return clickGuiButton(nextBtn) end,
            function()
                task.wait(DSEL.NEXT_WAIT)
                local curTxt = getSlotText(panel)
                return curTxt ~= nil and curTxt ~= prevTxt
            end,
            { maxRetries = 2, baseBackoff = 0.2 }
        )
        local nowIce, curTxt = isSlotIce(panel)
        log(("Клик %d/%d → %q (clicked=%s)"):format(i, DSEL.MAX_NEXT_CLICKS, curTxt or "nil", tostring(clicked)))
        if nowIce then
            log("Дошли до Ice")
            return true
        end
    end

    logMsg("WARN", ("За %d кликов Ice не найден"):format(DSEL.MAX_NEXT_CLICKS))
    return false
end

-- === ТЕЛЕПОРТ ===
local function waitForPlaceChange(timeout)
    local t0 = os.clock()
    while (os.clock() - t0) < timeout do
        task.wait(CONFIG.TELEPORT.PLACE_POLL_INTERVAL)
        if game.PlaceId == ANIMAL_SIM_PLACE_ID then
            return true
        end
        if not state.rejoining then
            break
        end
    end
    return game.PlaceId == ANIMAL_SIM_PLACE_ID
end

-- === ПОИСК МАЛЕНЬКОГО СЕРВЕРА ===
local function findSmallServer()
    local placeId = ANIMAL_SIM_PLACE_ID
    local maxPlayers = CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER
    local timeout = CONFIG.SMALL_SERVER.API_TIMEOUT

    local function requestServers(cursor)
        local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(placeId)
        if cursor then url = url .. "&cursor=" .. HttpService:UrlEncode(cursor) end
        local ok, raw = pcall(function()
            return game:HttpGet(url, false, { ["Accept"] = "application/json" })
        end)
        if not ok or type(raw) ~= "string" or raw == "" then
            logMsg("WARN", "SmallServer API request failed:", tostring(raw))
            return nil
        end
        local ok2, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
        if not ok2 or type(decoded) ~= "table" then
            logMsg("WARN", "SmallServer JSONDecode failed")
            return nil
        end
        return decoded
    end

    local bestJob, bestCount, cursor, pages = nil, math.huge, nil, 0
    local t0 = os.clock()

    while pages < CONFIG.SMALL_SERVER.MAX_PAGES and (os.clock() - t0) < timeout do
        local data = requestServers(cursor)
        if not data or type(data.data) ~= "table" then break end
        for _, srv in ipairs(data.data) do
            local playing = tonumber(srv.playing) or 0
            local maxPl = tonumber(srv.maxPlayers) or 0
            local id = srv.id
            if type(id) == "string" and id ~= "" and srv.isPrivate ~= true and playing < maxPl then
                if playing <= maxPlayers and playing < bestCount then
                    bestCount, bestJob = playing, id
                elseif playing < bestCount and bestJob == nil then
                    bestCount, bestJob = playing, id
                end
            end
        end
        cursor = data.nextPageCursor
        pages += 1
        if not cursor or cursor == "" then break end
        task.wait(CONFIG.SMALL_SERVER.PAGE_DELAY)
    end

    if bestJob then
        logMsg("INFO", ("[SmallServer] JobId=%s | игроков=%d"):format(bestJob, bestCount))
    else
        logMsg("WARN", "[SmallServer] Не удалось найти сервер через API")
    end
    return bestJob, bestCount
end

local function teleportToSmallServer()
    if not CONFIG.SMALL_SERVER.ENABLED then return false end
    if state.smallServerSearching then return false end
    state.smallServerSearching = true

    local jobId, count = findSmallServer()
    if not jobId then
        state.smallServerSearching = false
        return false
    end

    logMsg("INFO", ("[SmallServer] Телепорт на сервер с %d игроками..."):format(count))
    local ok = pcall(function()
        Teleport:TeleportToPlaceInstance(ANIMAL_SIM_PLACE_ID, jobId, player)
    end)
    state.smallServerSearching = false
    if not ok then
        logMsg("WARN", "[SmallServer] TeleportToPlaceInstance не сработал")
        return false
    end
    return true
end

-- === RESET → TELEPORT в Animal Simulator ===
local function fullRestartCycle(reason)
    if state.rejoining then return false end
    state.rejoining = true
    state.restartToken += 1
    local myToken = state.restartToken
    state.iceWaitActive = false
    state.iceWaitSince = 0
    setMode(MODE.REJOINING, reason or "manual")

    logMsg("INFO", ("[Restart] %s"):format(reason or "manual"))
    safeCall(stop)
    setupQueueOnTeleport()

    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function() hum.Health = 0 end)
        waitForCondition(function() return player.Character ~= char end, CONFIG.LOAD.RESPAWN_TIMEOUT, 0.2)
        task.wait(1.0)
    end

    logMsg("INFO", "[Restart] Телепорт в Animal Simulator")
    local teleportStarted = false
    for attempt = 1, CONFIG.VALIDATION.TELEPORT_MAX_ATTEMPTS do
        if CONFIG.SMALL_SERVER.ENABLED then
            if teleportToSmallServer() then
                if waitForPlaceChange(CONFIG.TELEPORT.METHOD_TIMEOUT) or state.rejoining then
                    teleportStarted = true
                    break
                end
            end
        end
        local okAsync = pcall(function()
            local opts = Instance.new("TeleportOptions")
            Teleport:TeleportAsync(ANIMAL_SIM_PLACE_ID, { player }, opts)
        end)
        if okAsync then
            teleportStarted = true
            break
        end
        local okLegacy = pcall(function()
            Teleport:Teleport(ANIMAL_SIM_PLACE_ID, player)
        end)
        if okLegacy then
            teleportStarted = true
            break
        end
        task.wait(math.min(CONFIG.VALIDATION.MAX_BACKOFF, CONFIG.VALIDATION.BASE_BACKOFF * (2 ^ (attempt - 1))))
    end

    if not teleportStarted then
        logMsg("ERROR", "[Restart] Все методы телепорта упали — переход в FAILED")
        state.rejoining = false
        setMode(MODE.FAILED, "teleport failed")
        return false
    end

    task.delay(CONFIG.TELEPORT.REJOINING_TIMEOUT, function()
        if myToken == state.restartToken and state.rejoining then
            logMsg("WARN", "Рестарт не удался за таймаут — сброс флага")
            state.rejoining = false
            setMode(MODE.IDLE, "rejoin timeout")
        end
    end)
    return true
end

-- === МОНИТОР WAVE ===
local function getWaveLabel()
    local pg = player:FindFirstChild("PlayerGui")
    local hud = pg and pg:FindFirstChild(CONFIG.WAVE.HUD_NAME)
    local wb = hud and hud:FindFirstChild(CONFIG.WAVE.WAVE_BAR_NAME)
    return wb and wb:FindFirstChild(CONFIG.WAVE.LABEL_NAME)
end

local function waveMonitor()
    local labelNil, lastAttempt = 0, 0
    while true do
        local sleepFor = CONFIG.WAVE.CHECK_DELAY
        if CONFIG.WAVE.ENABLED and not state.paused and not state.rejoining then
            local label = getWaveLabel()
            if not label then
                if labelNil == 0 then labelNil = os.clock() end
                sleepFor = CONFIG.WAVE.RECHECK_DELAY
                if (os.clock() - labelNil) > CONFIG.WAVE.LABEL_NIL_GRACE
                   and not state.rejoining and (os.clock() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
                    lastAttempt = os.clock()
                    logMsg("INFO", "[Wave] WaveBar исчез — рестарт")
                    fullRestartCycle("Wave label пропал")
                end
            else
                labelNil = 0
            end
        else
            labelNil = 0
        end
        task.wait(sleepFor)
    end
end

-- === МОНИТОР FIRE CRYSTAL ===
local fireCrystalCache, fireCrystalCacheAt = nil, 0
local function findFireCrystalText()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local now = os.clock()
    local needle = CONFIG.FIRE_CRYSTAL.STRING_LOWER

    if fireCrystalCache and fireCrystalCache.Parent and (now - fireCrystalCacheAt) < CONFIG.FIRE_CRYSTAL.CACHE_TTL then
        local ok, txt = pcall(function() return fireCrystalCache.Text end)
        if ok and type(txt) == "string" and string.find(string.lower(txt), needle, 1, true) then
            return fireCrystalCache, txt
        end
    end

    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            local txt = d.Text
            if type(txt) == "string" and string.find(string.lower(txt), needle, 1, true) then
                fireCrystalCache, fireCrystalCacheAt = d, now
                return d, txt
            end
        end
    end
    return nil
end

local function fireCrystalMonitor()
    local lastAttempt = 0
    while true do
        if CONFIG.FIRE_CRYSTAL.ENABLED and not state.rejoining and not state.paused
           and (os.clock() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
            local found, txt = findFireCrystalText()
            if found then
                logMsg("INFO", ("[FireCrystal] %q — рестарт"):format(txt or ""))
                lastAttempt = os.clock()
                fullRestartCycle(("FireCrystal: %q"):format(txt or ""))
            end
        end
        task.wait(CONFIG.FIRE_CRYSTAL.CHECK_DELAY)
    end
end

-- === МОНИТОР NPC ===
local function npcMonitor()
    local startupStart = os.clock()
    local npcGone, lastAttempt = 0, 0
    local everSaw = false
    while true do
        if CONFIG.NPC.ENABLED and not state.paused and not state.rejoining then
            if getNPC() then
                if not everSaw then log("[NPC] появился"); everSaw = true
                elseif npcGone ~= 0 then log(("[NPC] вернулся через %.2fс"):format(os.clock() - npcGone)) end
                npcGone = 0
            else
                if not everSaw then
                    if (os.clock() - startupStart) > CONFIG.NPC.START_GRACE
                       and not state.rejoining and (os.clock() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
                        lastAttempt = os.clock()
                        fullRestartCycle("NPC не появился")
                    end
                else
                    if npcGone == 0 then npcGone = os.clock(); log("[NPC] пропал") end
                    if (os.clock() - npcGone) >= CONFIG.NPC.GONE_DELAY
                       and not state.rejoining and (os.clock() - lastAttempt) > CONFIG.TELEPORT.RETRY_COOLDOWN then
                        lastAttempt = os.clock()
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

local brazierCache, brazierCacheAt = nil, 0
local function findBrazierText()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local now = os.clock()
    if BR.CACHE_TTL > 0 and brazierCache and brazierCache.Parent and (now - brazierCacheAt) < BR.CACHE_TTL then
        local ok, txt = pcall(function() return brazierCache.Text end)
        if ok and type(txt) == "string" and textMatchesBraziers(txt) then
            return brazierCache, txt
        end
    end
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiObject") then
            local ok, txt = pcall(function() return d.Text end)
            if ok and type(txt) == "string" and textMatchesBraziers(txt) then
                brazierCache, brazierCacheAt = d, now
                return d, txt
            end
        end
    end
    return nil
end

local function getPromptPosition(prompt)
    local parent = prompt and prompt.Parent
    if not parent or not parent:IsDescendantOf(workspace) then return nil end
    if parent:IsA("BasePart") then return parent.Position end
    local ok, pivot = pcall(function() return parent:GetPivot() end)
    return ok and pivot and pivot.Position or nil
end

local function handleBraziers()
    local _, root = getCharacterParts()
    if not root then return false end

    local switches = resolvePath(BR.SWITCHES_PATH)
    if not switches then
        logMsg("WARN", "Switches не найден")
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
            local _, curRoot = getCharacterParts()
            if not curRoot then return false end
            curRoot.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
            curRoot.AssemblyLinearVelocity  = Vector3.zero
            curRoot.AssemblyAngularVelocity = Vector3.zero
            task.wait(BR.TP_DELAY)
            local fired = pcall(function() fireproximityprompt(prompt) end)
            log(("Braziers %d/%d (fired=%s)"):format(i, #prompts, tostring(fired)))
            task.wait(BR.POST_FIRE_WAIT)
        end
    end

    task.wait(BR.POST_LIGHT_WAIT)

    local buildFolder = resolvePath(BR.BUILD_PATH)
    local buildChild = buildFolder and buildFolder:GetChildren()[BR.BUILD_INDEX]
    if buildChild then
        local pos
        if buildChild:IsA("BasePart") then
            pos = buildChild.Position
        else
            local ok, pivot = pcall(function() return buildChild:GetPivot() end)
            if ok and pivot then pos = pivot.Position end
        end
        local _, curRoot = getCharacterParts()
        if pos and curRoot then
            curRoot.CFrame = CFrame.new(pos + Vector3.new(0, 5, 0))
            curRoot.AssemblyLinearVelocity  = Vector3.zero
            curRoot.AssemblyAngularVelocity = Vector3.zero
            log("Телепорт к Build[" .. BR.BUILD_INDEX .. "]")
        end
    else
        logMsg("WARN", "Build[" .. BR.BUILD_INDEX .. "] не найден")
    end

    task.wait(BR.FINAL_WAIT)
    return true
end

local function brazierMonitor()
    -- FIX: убран двойной pickupLock перед task.spawn и жёсткий фильтр по state.mode
    local lastAttempt = 0
    while true do
        if CONFIG.BRAZIERS.ENABLED and not state.rejoining
           and not state.atPickup and not state.pickupLock and not state.paused
           and (os.clock() - lastAttempt) > BR.COOLDOWN then
            local found, txt = findBrazierText()
            if found then
                logMsg("INFO", ("Braziers %q"):format(txt or ""))
                lastAttempt = os.clock()
                task.spawn(function()
                    trySetPickup(handleBraziers)
                end)
            end
        end
        task.wait(BR.CHECK_DELAY)
    end
end

-- === МОНИТОР ICE В ДАНЖЕ ===
local function iceDungeonMonitor()
    local IC = CONFIG.ICE_CHECK
    if not IC.ENABLED then return end

    local lastLog = 0
    while true do
        if state.rejoining or state.mode == MODE.REJOINING then
            state.iceWaitActive = false
            state.iceWaitSince = 0
            task.wait(IC.CHECK_DELAY)
            continue
        end

        local okIce, reason = findIceIndicator(false)
        if okIce then
            if state.iceWaitActive then
                logMsg("INFO", "[Ice] признак появился, выход из iceWait")
                state.iceWaitActive = false
                state.iceWaitSince = 0
                if state.mode == MODE.PAUSED_NO_ICE then
                    setMode(MODE.FARMING, "Ice restored")
                end
            else
                log(("[Ice] найден: %s"):format(tostring(reason)))
            end
            task.wait(IC.CHECK_DELAY)
        else
            if not state.iceWaitActive then
                state.iceWaitActive = true
                state.iceWaitSince = os.clock()
                setMode(MODE.PAUSED_NO_ICE, "Ice not found")
                setTarget(nil)
                logMsg("WARN", "[Ice] не найден в данже — пауза, ждём выхода игроков")
            end

            local others = math.max(0, #Players:GetPlayers() - 1)
            local waited = os.clock() - state.iceWaitSince

            if (os.clock() - lastLog) >= IC.LOG_EVERY then
                lastLog = os.clock()
                logMsg("WARN", ("[Ice] не найден, ждём выхода игроков: осталось %d (%.0f/%.0fс)"):format(others, waited, IC.WAIT_TIMEOUT))
            end

            if #Players:GetPlayers() <= 1 then
                state.iceWaitActive = false
                state.iceWaitSince = 0
                fullRestartCycle("Ice не найден в данже — ресет")
                task.wait(IC.POLL_DELAY)
                continue
            end

            if waited >= IC.WAIT_TIMEOUT then
                state.iceWaitActive = false
                state.iceWaitSince = 0
                fullRestartCycle("Ice не найден — таймаут ожидания выхода игроков")
                task.wait(IC.POLL_DELAY)
                continue
            end

            task.wait(IC.POLL_DELAY)
        end
    end
end

-- === МОНИТОР ИГРОКОВ В ДАНЖЕ ===
local PC = CONFIG.PLAYER_COUNT

local function playerCountMonitor()
    local waitingSince = 0
    local wasOverLimit = false

    while true do
        if state.rejoining or state.iceWaitActive or state.mode == MODE.PAUSED_NO_ICE then
            wasOverLimit = false
            waitingSince = 0
            task.wait(PC.PAUSE_POLL_DELAY)
            continue
        end

        local count = #Players:GetPlayers()
        if count > PC.MAX_PLAYERS then
            if not wasOverLimit or state.mode ~= MODE.PAUSED_MANY_PLAYERS then
                wasOverLimit = true
                waitingSince = os.clock()
                setMode(MODE.PAUSED_MANY_PLAYERS, "too many players")
                setTarget(nil)
                logMsg("INFO", ("В данже %d игроков > %d — ФАРМ НА ПАУЗЕ, ждём выхода"):format(count, PC.MAX_PLAYERS))
            end
            task.wait(PC.PAUSE_POLL_DELAY)
        else
            if wasOverLimit or state.mode == MODE.PAUSED_MANY_PLAYERS then
                local waited = os.clock() - waitingSince
                logMsg("INFO", ("Игроков стало %d — выходим из паузы (ждали %.1fс)"):format(count, waited))
                wasOverLimit = false
                waitingSince = 0
                if waited <= PC.PAUSE_TIMEOUT then
                    fullRestartCycle("Игроки вышли")
                else
                    logMsg("WARN", "Ждали >" .. PC.PAUSE_TIMEOUT .. "с — продолжаем без ресета")
                    setMode(MODE.FARMING, "pause timeout")
                end
            end
            task.wait(PC.CHECK_DELAY)
        end
    end
end

-- === МОНИТОР МАЛЕНЬКОГО СЕРВЕРА ===
local function smallServerMonitor()
    if not CONFIG.SMALL_SERVER.ENABLED or not IS_ANIMAL_SIM then return end
    task.spawn(function()
        task.wait(5)
        while true do
            task.wait(5)
            if not state.rejoining and not state.smallServerSearching then
                local count = #Players:GetPlayers()
                if count > CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER then
                    logMsg("INFO", ("[SmallServer] На сервере %d игроков (лимит %d) — ищем маленький"):format(count, CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER))
                    if not teleportToSmallServer() then
                        task.wait(CONFIG.SMALL_SERVER.REJOIN_DELAY)
                    end
                end
            end
        end
    end)
end

-- === ANIMAL SIM: ХОДЬБА → ВЫБОР ДАНЖА → START ===
local function runAnimalSimMode()
    logMsg("INFO", "Режим Animal Simulator")
    task.spawn(function()
        if not waitForFullLoad(CONFIG.LOAD.ANIMAL_STARTUP_DELAY) then
            fullRestartCycle("AnimalSim load failed")
            return
        end
        task.wait(CONFIG.LOAD.ANIMAL_POST_WAIT)
        setupQueueOnTeleport()

        if CONFIG.SMALL_SERVER.ENABLED then
            local count = #Players:GetPlayers()
            if count > CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER then
                logMsg("INFO", ("[SmallServer] В Animal Sim %d игроков > %d — ищем маленький"):format(count, CONFIG.SMALL_SERVER.MAX_PLAYERS_ON_SERVER))
                if teleportToSmallServer() then return end
            end
        end

        local walked = validateAction(
            "WalkToDungeon",
            function() return select(2, getCharacterParts()) ~= nil end,
            function() return walkToPoint(CONFIG.LOAD.DUNGEON_POS, CONFIG.LOAD.WALK_TIMEOUT) end,
            function()
                local _, root = getCharacterParts()
                return root ~= nil and (root.Position - CONFIG.LOAD.DUNGEON_POS).Magnitude < (CONFIG.LOAD.WALK_THRESHOLD * 2)
            end,
            { maxRetries = 2, baseBackoff = 0.5 }
        )
        if not walked then
            logMsg("WARN", "Не удалось дойти до точки данжа")
        end
        task.wait(CONFIG.LOAD.POST_WALK_WAIT)

        if not selectDungeonType() then
            logMsg("WARN", "Ice не выбран — рестарт")
            fullRestartCycle("Ice не выбран")
            return
        end
        task.wait(CONFIG.LOAD.POST_SELECT_WAIT)

        local panel = getDungeonPanel(true)
        local ready, startBtnOrReason = isReadyToStartDungeon(panel)
        if not ready then
            logMsg("WARN", ("Перед Start не готово (%s) — рестарт"):format(tostring(startBtnOrReason)))
            fullRestartCycle("Слот не Ice или Start не готова перед стартом")
            return
        end

        local startOk = validateAction(
            "ClickStartDungeon",
            function() return isReadyToStartDungeon(getDungeonPanel(true)) end,
            function() return clickGuiButton(startBtnOrReason) end,
            function()
                task.wait(DSEL.POST_START_WAIT)
                return true
            end,
            { maxRetries = 2, baseBackoff = 0.3 }
        )
        if not startOk then
            logMsg("WARN", "Клик Start не прошёл")
        else
            logMsg("INFO", "Start нажат после валидации")
        end
    end)
end

-- === ДАНЖ: ЗАПУСК ===
local function runDungeonMode()
    logMsg("INFO", "Режим данжа")
    state.iceWaitActive = false
    state.iceWaitSince = 0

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
        if not waitForFullLoad(CONFIG.LOAD.DUNGEON_STARTUP_DELAY) then
            fullRestartCycle("Dungeon load failed")
            return
        end
        if state.rejoining then return end

        local okIce, iceReason = findIceIndicator(true)
        if not okIce then
            logMsg("WARN", "[Ice] не найден после загрузки данжа — запускаем iceDungeonMonitor без фарма")
            setMode(MODE.PAUSED_NO_ICE, "no Ice on enter")
            state.iceWaitActive = true
            state.iceWaitSince = os.clock()
        else
            logMsg("INFO", ("[Ice] найден: %s"):format(tostring(iceReason)))
        end

        task.spawn(waveMonitor)
        task.spawn(fireCrystalMonitor)
        task.spawn(npcMonitor)
        task.spawn(brazierMonitor)
        task.spawn(iceDungeonMonitor)
        task.spawn(playerCountMonitor)

        if state.mode ~= MODE.PAUSED_NO_ICE and not state.rejoining then
            waitForCondition(function() return select(1, isReadyToFarm()) end, 10.0, 0.25)
            start()
        end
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
    findSmallServer = findSmallServer,
    teleportToSmallServer = teleportToSmallServer,
    findIceIndicator = findIceIndicator,
    isReadyToFarm = isReadyToFarm,
    isReadyToStartDungeon = isReadyToStartDungeon,
    state = state,
    CONFIG = CONFIG,
    isAnimalSim = IS_ANIMAL_SIM,
}

-- === BOOT ===
startAntiAfk()

if IS_ANIMAL_SIM then
    runAnimalSimMode()
    smallServerMonitor()
else
    runDungeonMode()
end
