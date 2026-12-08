-- ============================================================
--  Универсальный скрипт: Animal Sim + Данж
--  • Anti-AFK
--  • В Animal Sim: ходьба → выбор данжа (Toy→Ice через Next) → Start
--  • В данже (ждём 5с после загрузки):
--      - Hover над NPC + AutoAttack + Pickups
--      - Wave: "Ice" в WaveBar.TextLabel (2с → рестарт)
--      - Wave: "Wave 4/7" → рестарт (прошли данж)
--      - NPC: отсутствует 10с → рестарт
--      - Traffic: "Turn on the traffic switches" → рестарт
--      - Braziers: "Light the braziers 0/3" → свитчи (2с перед каждым) → пауза 3с → Build[125]
--      - PlayerCount > 1 → выход в основную игру
--  • Клики: VirtualUser + VIM + mousemove (PC + Mobile)
-- ============================================================

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VIM         = game:GetService("VirtualInputManager")
local Teleport    = game:GetService("TeleportService")

-- === ЖДЁМ LocalPlayer ===
local player = Players.LocalPlayer
if not player then
    print("[Init] LocalPlayer не готов — жду...")
    local t0 = tick()
    while not Players.LocalPlayer and (tick() - t0) < 30 do task.wait(0.1) end
    player = Players.LocalPlayer
    if not player then error("[Init] LocalPlayer не появился за 30с.") end
    print("[Init] LocalPlayer:", player.Name)
end

-- === ОПРЕДЕЛЕНИЕ ИГРЫ ===
local ANIMAL_SIM_PLACE_ID = 5712833750
local IS_ANIMAL_SIM = (game.PlaceId == ANIMAL_SIM_PLACE_ID)
print(("[Init] PlaceId=%d | режим: %s")
    :format(game.PlaceId, IS_ANIMAL_SIM and "ANIMAL_SIM" or "DUNGEON"))

-- === ССЫЛКА НА СЕБЯ ===
local LOADER_URL  = "https://raw.githubusercontent.com/jmiyazaki32-blip/scripts/refs/heads/main/as.lua"
local LOADER_CODE = ""

-- === НАСТРОЙКИ ХОВЕРА ===
local HEIGHT_ABOVE   = 7
local RESELECT_DELAY = 0.2
local CLICK_RATE     = 0.1
local CLICK_ENABLED  = true

-- === НАСТРОЙКИ ПИКАПОВ ===
local LOW_HP_PERCENT  = 0.30
local POTION_DURATION = 1.0
local POTION_COOLDOWN = 3.0
local POTION_OFFSET_Y = 3
local WEAPON_ENABLED   = true
local WEAPON_DURATION  = 1.0
local WEAPON_COOLDOWN  = 5.0
local WEAPON_OFFSET_Y  = 3

-- === FIREBALL ===
local FIREBALL_NAME        = "Fireball"
local FIREBALL_EQUIP_RETRY = 0.2

-- === WAVE (Ice + финиш Wave 4/7) ===
local WAVE_MONITOR_ENABLED  = true
local WAVE_TARGET_STRING    = "Ice"
local WAVE_FINISH_STRING    = "Wave 4/7"
local WAVE_CHECK_DELAY      = 0.5
local WAVE_RECHECK_DELAY    = 0.15
local WAVE_GONE_DELAY       = 2.0
local WAVE_LABEL_NIL_GRACE  = 5.0
local WAVE_START_GRACE      = 30.0
local REJOIN_RETRY_COOLDOWN = 5.0

-- === NPC ===
local NPC_MONITOR_ENABLED = true
local NPC_CHECK_DELAY     = 0.5
local NPC_GONE_DELAY      = 10.0
local NPC_START_GRACE     = 15.0

-- === TRAFFIC ===
local TRAFFIC_MONITOR_ENABLED = true
local TRAFFIC_STRING          = "Turn on the traffic switches"
local TRAFFIC_CHECK_DELAY     = 1.0
local TRAFFIC_COOLDOWN        = 5.0

-- === BRAZIERS ===
local BRAZIER_MONITOR_ENABLED    = true
local BRAZIER_BASE_STRING        = "light the braziers"
local BRAZIER_PROGRESS_STRING    = "0/3"
local BRAZIER_CHECK_DELAY        = 1.0
local BRAZIER_COOLDOWN           = 10.0
local BRAZIER_PROMPT_HOLD        = 0.1
local BRAZIER_BEFORE_TP_WAIT     = 2.0   -- пауза ПЕРЕД каждым телепортом к свитчу
local BRAZIER_TP_DELAY           = 0.3   -- пауза ПОСЛЕ телепорта (settle)
local BRAZIER_POST_FIRE_WAIT     = 0.3   -- пауза после fireproximityprompt
local BRAZIER_POST_LIGHT_WAIT    = 3.0   -- пауза после зажигания всех
local BRAZIER_FINAL_WAIT         = 1.0

-- === PLAYER COUNT ===
local PLAYER_COUNT_MONITOR_ENABLED = true
local PLAYER_COUNT_CHECK_DELAY     = 2.0
local MAX_PLAYERS_IN_DUNGEON       = 1
local REJOINING_TIMEOUT            = 30.0

-- === ANTI-AFK ===
local ANTI_AFK_ENABLED  = true
local ANTI_AFK_INTERVAL = 60.0

-- === ВЫБОР ДАНЖА (Toy → Ice) ===
local TARGET_PLAYER_NAME      = "1thAprilJoke"
local DUNGEON_SLOT_INDEX      = 7
local DUNGEON_BAD_STRING      = "Toy"
local DUNGEON_GOOD_STRING     = "Ice"
local DUNGEON_MAX_NEXT_CLICKS = 15
local DUNGEON_NEXT_WAIT       = 0.6

-- === LOAD ===
local LOAD_TIMEOUT               = 60
local LOAD_STARTUP_DELAY_ANIMAL  = 2.0
local LOAD_STARTUP_DELAY_DUNGEON = 5.0
local RESTART_RESPAWN_TIMEOUT    = 15.0
local RESTART_POST_WAIT          = 1.5
local DUNGEON_POS                = Vector3.new(-141, 644, 456)
local DUNGEON_WALK_TIMEOUT       = 20.0
local ANIMAL_SIM_POST_WAIT       = 2.0

-- === STATE ===
local state = getgenv().HoverTargetState or {}
state.enabled        = state.enabled        or false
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
state.waveSeen       = state.waveSeen       or false
getgenv().HoverTargetState = state

local function getNPC() return workspace:FindFirstChild("NPC") end

-- ============================================================
--  КРОССПЛАТФОРМЕННЫЙ КЛИК
-- ============================================================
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
        if type(mousemove) == "function" then
            mousemove(x, y)
            task.wait(0.02)
        end
        if type(mouse1click) == "function" then
            mouse1click()
            done = true
        end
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

-- ============================================================
--  ANTI-AFK
-- ============================================================
local function startAntiAfk()
    if not ANTI_AFK_ENABLED then return end
    task.spawn(function()
        while true do
            task.wait(ANTI_AFK_INTERVAL)
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:KeyDown(Enum.KeyCode.Space)
                task.wait(0.1)
                VirtualUser:KeyUp(Enum.KeyCode.Space)
            end)
            pcall(function()
                if type(mousemove) == "function" then
                    mousemove(math.random(100, 800), math.random(100, 600))
                end
            end)
            print("[AntiAFK] tick")
        end
    end)
end

-- ============================================================
--  QUEUE ON TELEPORT
-- ============================================================
local function buildLoaderString()
    if LOADER_URL ~= "" then
        return string.format('loadstring(game:HttpGet("%s"))()', LOADER_URL)
    end
    if LOADER_CODE ~= "" then return LOADER_CODE end
    return nil
end

local function setupQueueOnTeleport()
    local loaderStr = buildLoaderString()
    if not loaderStr then
        warn("[Queue] LOADER_URL/LOADER_CODE пуст")
        return false
    end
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
    if queued then print("[Queue] Автозагрузка в очереди")
    else warn("[Queue] queue_on_teleport недоступен") end
    return queued
end

local function waitForFullLoad(startupDelay)
    startupDelay = startupDelay or 2.0
    local t0 = tick()
    if not game:IsLoaded() then
        local done = false
        task.spawn(function() game.Loaded:Wait(); done = true end)
        while not done and (tick() - t0) < LOAD_TIMEOUT do task.wait(0.2) end
    end
    if not player.Character then player.CharacterAdded:Wait() end
    if player.Character and not player.Character:FindFirstChild("HumanoidRootPart") then
        player.Character:WaitForChild("HumanoidRootPart", 30)
    end
    print(("[Load] Пауза %.1fс перед стартом..."):format(startupDelay))
    task.wait(startupDelay)
    print("[Load] Готово")
end

-- ============================================================
--  ХОДЬБА
-- ============================================================
local function walkToPoint(targetPos, timeout)
    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    print(("[Walk] → %s"):format(tostring(targetPos)))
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

-- ============================================================
--  ХЕЛПЕРЫ ДАНЖА
-- ============================================================
local function isValidTarget(h)
    if not h or not h.Parent then return false end
    return h.Parent:IsDescendantOf(workspace)
end

local function findBestHumanoid()
    local npc = getNPC()
    if not npc then return nil end
    local best, bestHP
    for _, d in ipairs(npc:GetDescendants()) do
        if d:IsA("Humanoid") and d.Parent and d.Parent:IsDescendantOf(workspace) then
            if not bestHP or d.Health > bestHP then best, bestHP = d, d.Health end
        end
    end
    return best
end

local function setTarget(h)
    state.humanoid = h
    state.target   = h and h.Parent or nil
    if state.target then
        print(("[Hover] Цель: %s (HP %d/%d)")
            :format(state.target:GetFullName(), h.Health, h.MaxHealth))
    else
        print("[Hover] Цель сброшена")
    end
end

local function getPickupHitbox(name)
    local dp = workspace:FindFirstChild("DungeonPickups")
    if not dp then return nil end
    local p = dp:FindFirstChild(name)
    if not p or not p:IsDescendantOf(workspace) then return nil end
    return p:FindFirstChild("Hitbox")
end

local function findFireballTool()
    local char = player.Character
    if not char then return nil, false end
    for _, c in ipairs(char:GetChildren()) do
        if c:IsA("Tool") and string.find(c.Name, FIREBALL_NAME, 1, true) then return c, true end
    end
    local bp = player:FindFirstChild("Backpack")
    if bp then
        for _, c in ipairs(bp:GetChildren()) do
            if c:IsA("Tool") and string.find(c.Name, FIREBALL_NAME, 1, true) then return c, false end
        end
    end
    return nil, false
end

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

-- ============================================================
--  ЦИКЛЫ
-- ============================================================
local function watchLoop()
    while state.enabled do
        if not isValidTarget(state.humanoid) then
            setTarget(nil)
            while state.enabled and not isValidTarget(state.humanoid) do
                local h = findBestHumanoid()
                if isValidTarget(h) then setTarget(h); break end
                task.wait(RESELECT_DELAY)
            end
        end
        task.wait(RESELECT_DELAY)
    end
end

local function clickLoop()
    while state.enabled do
        if CLICK_ENABLED and state.target and not state.atPickup and not state.rejoining then
            clickCenter()
        end
        task.wait(CLICK_RATE)
    end
end

local function goToPickup(hitbox, offY, dur)
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root or not hitbox then return end
    state.atPickup = true
    root.CFrame = CFrame.new(hitbox.Position + Vector3.new(0, offY, 0))
    root.AssemblyLinearVelocity  = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    task.wait(dur)
    state.atPickup = false
end

local function pickupLoop()
    while state.enabled do
        if not state.atPickup and not state.rejoining then
            local char = player.Character
            local ph   = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if ph and root then
                if WEAPON_ENABLED and (tick() - state.lastWeaponTime) > WEAPON_COOLDOWN then
                    local hb = getPickupHitbox("Pickup_Weapon")
                    if hb then
                        state.lastWeaponTime = tick()
                        goToPickup(hb, WEAPON_OFFSET_Y, WEAPON_DURATION)
                    end
                end
                if not state.atPickup and ph.MaxHealth > 0 then
                    if (ph.Health / ph.MaxHealth) <= LOW_HP_PERCENT
                       and (tick() - state.lastPotionTime) > POTION_COOLDOWN then
                        local hb = getPickupHitbox("Pickup_Potion")
                        if hb then
                            state.lastPotionTime = tick()
                            goToPickup(hb, POTION_OFFSET_Y, POTION_DURATION)
                        end
                    end
                end
            end
        end
        task.wait(0.15)
    end
end

local function autoLoop()
    local nextCheck   = 0
    local lastClickAt = 0
    while state.enabled do
        if not state.rejoining and tick() >= nextCheck then
            nextCheck = tick() + FIREBALL_EQUIP_RETRY
            local char = player.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            if hum then
                local tool, equipped = findFireballTool()
                if tool and not equipped then
                    pcall(function() hum:EquipTool(tool) end)
                    task.wait(0.1)
                end
                local stateGui  = getAutoAttackState()
                local isVisible = stateGui and stateGui:IsA("GuiObject") and stateGui.Visible
                if not isVisible and (tick() - lastClickAt) > 0.8 then
                    local btn = getAutoAttackButton()
                    if btn then
                        print("[Auto] AutoAttackState OFF — клик Topbar")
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

local lastHoverPos, lastLookPos
local function onRender()
    if not state.enabled or state.atPickup or state.rejoining then return end
    local char = player.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    if state.target and state.target.Parent then
        local ok, pivot = pcall(function() return state.target:GetPivot() end)
        if ok and pivot then
            lastLookPos  = pivot.Position
            lastHoverPos = pivot.Position + Vector3.new(0, HEIGHT_ABOVE, 0)
        end
    end
    if not lastHoverPos or not lastLookPos then return end
    root.CFrame = CFrame.new(lastHoverPos, lastLookPos)
    root.AssemblyLinearVelocity  = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
end

local function stop()
    if not state.enabled then return end
    state.enabled  = false
    state.atPickup = false
    if state.renderConn   then state.renderConn:Disconnect();   state.renderConn   = nil end
    if state.loopThread   then task.cancel(state.loopThread);   state.loopThread   = nil end
    if state.clickThread  then task.cancel(state.clickThread);  state.clickThread  = nil end
    if state.pickupThread then task.cancel(state.pickupThread); state.pickupThread = nil end
    if state.autoThread   then task.cancel(state.autoThread);   state.autoThread   = nil end
    lastHoverPos, lastLookPos = nil, nil
    setTarget(nil)
    print("[Hover] ВЫКЛЮЧЕНО")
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
    print("[Hover] ВКЛЮЧЕНО")
end

-- ============================================================
--  ВЫБОР ДАНЖА (Toy → Ice через Next)
-- ============================================================
local function getDungeonPanel()
    local owner = Players:FindFirstChild(TARGET_PLAYER_NAME) or player
    if not owner then return nil end
    local pg = owner:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local gui = pg:FindFirstChild("DungeonPartyGui")
    if not gui then return nil end
    return gui:FindFirstChild("Panel")
end

local function getSlotText(panel)
    if not panel then return nil end
    local kids = panel:GetChildren()
    local slot = kids[DUNGEON_SLOT_INDEX]
    if not slot then return nil end
    local ok, txt = pcall(function() return slot.Text end)
    if ok and type(txt) == "string" then return txt end
    return nil
end

local function selectDungeonType()
    local panel = getDungeonPanel()
    if not panel then
        warn("[Dungeon] Panel не найден — пропускаю выбор")
        return false
    end

    local txt = getSlotText(panel)
    if not txt then
        warn("[Dungeon] Слот " .. DUNGEON_SLOT_INDEX .. " без .Text")
        return false
    end
    print(("[Dungeon] Слот[%d] = %q"):format(DUNGEON_SLOT_INDEX, txt))

    if string.find(txt, DUNGEON_GOOD_STRING, 1, true) then
        print(("[Dungeon] Уже %s — стартую без перелистывания"):format(DUNGEON_GOOD_STRING))
        return true
    end
    if not string.find(txt, DUNGEON_BAD_STRING, 1, true) then
        print(("[Dungeon] Слот не содержит %s — оставляю текущий"):format(DUNGEON_BAD_STRING))
        return true
    end

    local nextBtn = panel:FindFirstChild("Next")
    if not nextBtn then
        warn("[Dungeon] Кнопка Next не найдена")
        return false
    end

    print(("[Dungeon] %s → листаю до %s"):format(DUNGEON_BAD_STRING, DUNGEON_GOOD_STRING))
    for i = 1, DUNGEON_MAX_NEXT_CLICKS do
        clickGuiButton(nextBtn)
        task.wait(DUNGEON_NEXT_WAIT)
        txt = getSlotText(panel)
        print(("[Dungeon] Клик %d/%d → %q"):format(i, DUNGEON_MAX_NEXT_CLICKS, txt or "nil"))
        if txt and string.find(txt, DUNGEON_GOOD_STRING, 1, true) then
            print(("[Dungeon] Дошли до %s — готово"):format(DUNGEON_GOOD_STRING))
            return true
        end
    end
    warn(("[Dungeon] За %d кликов не дошли до %s")
        :format(DUNGEON_MAX_NEXT_CLICKS, DUNGEON_GOOD_STRING))
    return false
end

-- ============================================================
--  RESET → TELEPORT (критические)
-- ============================================================
local function fullRestartCycle(reason)
    if state.rejoining then return false end
    state.rejoining = true
    print(("[Restart] %s"):format(reason or "manual"))
    pcall(stop)
    setupQueueOnTeleport()

    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.Health = 0
        local t0 = tick()
        while player.Character == char and (tick() - t0) < RESTART_RESPAWN_TIMEOUT do task.wait(0.2) end
        task.wait(1)
    end

    local ok = pcall(function()
        local opts = Instance.new("TeleportOptions")
        Teleport:TeleportAsync(ANIMAL_SIM_PLACE_ID, { player }, opts)
    end)
    if not ok then
        pcall(function() Teleport:Teleport(ANIMAL_SIM_PLACE_ID, player) end)
    end

    task.delay(15, function()
        if state.rejoining then
            warn("[Restart] Телепорт не удался — сброс флага")
            state.rejoining = false
        end
    end)
    return true
end

-- ============================================================
--  LEAVE TO MAIN (>1 игроков)
-- ============================================================
local function tryClickExitButton()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return false end
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiButton") and d.Visible then
            local txt = ""
            pcall(function() txt = string.lower(d.Text or "") end)
            local name = string.lower(d.Name or "")
            if string.find(txt, "leave") or string.find(txt, "exit")
               or string.find(txt, "quit") or string.find(txt, "return")
               or string.find(txt, "main menu") or string.find(txt, "lobby")
               or string.find(name, "leave") or string.find(name, "exit")
               or string.find(name, "quit") then
                print(("[Leave] Кнопка выхода: %s | text=%q"):format(d:GetFullName(), txt))
                clickGuiButton(d)
                return true
            end
        end
    end
    return false
end

local function leaveToMainGame(reason)
    if state.rejoining then return false end
    state.rejoining = true
    print(("[Leave] %s — выходим в основную игру"):format(reason or ">1 игрока"))
    pcall(stop)
    setupQueueOnTeleport()

    local leftSuccessfully = false

    if tryClickExitButton() then
        print("[Leave] Клик по кнопке выхода, жду 5с...")
        local t0 = tick()
        while tick() - t0 < 5 do
            task.wait(0.5)
            if game.PlaceId ~= ANIMAL_SIM_PLACE_ID then
                leftSuccessfully = true
                break
            end
        end
    end

    if not leftSuccessfully then
        print("[Leave] Пробую TeleportAsync...")
        pcall(function()
            local opts = Instance.new("TeleportOptions")
            Teleport:TeleportAsync(ANIMAL_SIM_PLACE_ID, { player }, opts)
        end)
        task.wait(3)
        if game.PlaceId == ANIMAL_SIM_PLACE_ID then
            leftSuccessfully = true
        end
    end

    if not leftSuccessfully then
        print("[Leave] Пробую Teleport...")
        pcall(function() Teleport:Teleport(ANIMAL_SIM_PLACE_ID, player) end)
        task.wait(3)
        if game.PlaceId == ANIMAL_SIM_PLACE_ID then
            leftSuccessfully = true
        end
    end

    if not leftSuccessfully then
        warn("[Leave] Не удалось телепортироваться — перезапускаю скрипт")
        state.rejoining = false
        start()
        return false
    end

    task.delay(15, function()
        if state.rejoining then state.rejoining = false end
    end)
    return true
end

-- ============================================================
--  МОНИТОР WAVE (Ice + Wave 4/7)
-- ============================================================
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
    local labelNil, waveGone, lastAttempt = 0, 0, 0
    local startTime = tick()
    while true do
        local sleepFor = WAVE_CHECK_DELAY
        if WAVE_MONITOR_ENABLED then
            local label = getWaveLabel()
            if not label then
                if labelNil == 0 then labelNil = tick() end
                if state.waveSeen then sleepFor = WAVE_RECHECK_DELAY end
                if state.waveSeen and (tick() - labelNil) > WAVE_LABEL_NIL_GRACE
                   and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                    lastAttempt = tick()
                    fullRestartCycle("Wave label пропал")
                end
            else
                labelNil = 0
                local text = ""
                pcall(function() text = label.Text or "" end)

                if string.find(text, WAVE_FINISH_STRING, 1, true) then
                    if not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        print(("[Wave] Достигли %s — рестарт в новый данж"):format(WAVE_FINISH_STRING))
                        fullRestartCycle(("Достигли %s"):format(WAVE_FINISH_STRING))
                    end
                    waveGone = 0
                    state.waveSeen = true
                    task.wait(sleepFor)
                    continue
                end

                local hasIce = string.find(text, WAVE_TARGET_STRING, 1, true) ~= nil
                if hasIce then
                    if not state.waveSeen then print(("[Wave] Ice найдено: %q"):format(text))
                    elseif waveGone ~= 0 then print(("[Wave] Ice вернулся через %.2fс"):format(tick() - waveGone)) end
                    waveGone = 0
                    state.waveSeen = true
                elseif state.waveSeen then
                    sleepFor = WAVE_RECHECK_DELAY
                    if waveGone == 0 then
                        waveGone = tick()
                        print(("[Wave] Ice пропал (текст: %q)"):format(text))
                    end
                    if tick() - waveGone >= WAVE_GONE_DELAY
                       and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("Ice не вернулся за 2с")
                    end
                else
                    if (tick() - startTime) > WAVE_START_GRACE
                       and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        warn("[Wave] Ice так и не появился за " .. WAVE_START_GRACE .. "с — рестарт")
                        fullRestartCycle("Ice не появился")
                    end
                end
            end
        end
        task.wait(sleepFor)
    end
end

-- ============================================================
--  МОНИТОР NPC
-- ============================================================
local function npcMonitor()
    local startupStart = tick()
    local npcGone, lastAttempt = 0, 0
    local everSaw = false
    while true do
        if NPC_MONITOR_ENABLED then
            if getNPC() then
                if not everSaw then print("[NPC] появился"); everSaw = true
                elseif npcGone ~= 0 then print(("[NPC] вернулся через %.2fс"):format(tick() - npcGone)) end
                npcGone = 0
            else
                if not everSaw then
                    if (tick() - startupStart) > NPC_START_GRACE
                       and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("NPC не появился")
                    end
                else
                    if npcGone == 0 then npcGone = tick(); print("[NPC] пропал") end
                    if tick() - npcGone >= NPC_GONE_DELAY
                       and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("NPC отсутствует")
                    end
                end
            end
        end
        task.wait(NPC_CHECK_DELAY)
    end
end

-- ============================================================
--  МОНИТОР TRAFFIC
-- ============================================================
local function findTrafficText()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiObject") then
            local ok, txt = pcall(function() return d.Text end)
            if ok and type(txt) == "string" and string.find(txt, TRAFFIC_STRING, 1, true) then
                return d
            end
            if string.find(d.Name, TRAFFIC_STRING, 1, true) then return d end
        end
    end
    return nil
end

local function trafficMonitor()
    local lastAttempt = 0
    while true do
        if TRAFFIC_MONITOR_ENABLED and not state.rejoining
           and (tick() - lastAttempt) > TRAFFIC_COOLDOWN then
            local found = findTrafficText()
            if found then
                print(("[Traffic] '%s' в %s — рестарт"):format(TRAFFIC_STRING, found:GetFullName()))
                lastAttempt = tick()
                fullRestartCycle("traffic switches")
            end
        end
        task.wait(TRAFFIC_CHECK_DELAY)
    end
end

-- ============================================================
--  МОНИТОР BRAZIERS (Light the braziers 0/3 → свитчи → Build[125])
-- ============================================================
local function textMatchesBraziers(text)
    if not text or text == "" then return false end
    local lower = string.lower(text)
    if string.find(lower, BRAZIER_BASE_STRING, 1, true)
       and string.find(text, BRAZIER_PROGRESS_STRING, 1, true) then
        return true
    end
    return false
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
    if state.rejoining or state.atPickup then return false end
    state.atPickup = true
    print("[Braziers] Найдено 'Light the braziers 0/3' — запускаю сценарий")

    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        state.atPickup = false
        return false
    end

    local switches
    pcall(function()
        switches = workspace.DungeonMap.Ice.Goals.Switches
    end)
    if not switches then
        warn("[Braziers] workspace.DungeonMap.Ice.Goals.Switches не найден")
        state.atPickup = false
        return false
    end

    local prompts = {}
    for _, d in ipairs(switches:GetDescendants()) do
        if d:IsA("ProximityPrompt") then
            pcall(function() d.HoldDuration = BRAZIER_PROMPT_HOLD end)
            table.insert(prompts, d)
        end
    end
    print(("[Braziers] Найдено промптов: %d"):format(#prompts))

    for i, prompt in ipairs(prompts) do
        local pos = getPromptPosition(prompt)
        if pos then
            -- === ПАУЗА 2с ПЕРЕД КАЖДЫМ ТЕЛЕПОРТОМ ===
            print(("[Braziers] %d/%d — пауза %.1fс перед телепортом")
                :format(i, #prompts, BRAZIER_BEFORE_TP_WAIT))
            task.wait(BRAZIER_BEFORE_TP_WAIT)

            root.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
            root.AssemblyLinearVelocity  = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            task.wait(BRAZIER_TP_DELAY)

            local fired = pcall(function() fireproximityprompt(prompt) end)
            print(("[Braziers] %d/%d %s | fired=%s")
                :format(i, #prompts, prompt:GetFullName(), tostring(fired)))
            task.wait(BRAZIER_POST_FIRE_WAIT)
        else
            warn(("[Braziers] Не смог получить позицию для %s"):format(prompt:GetFullName()))
        end
    end

    -- === ПАУЗА 3 СЕКУНДЫ ПОСЛЕ ЗАЖИГАНИЯ ===
    print(("[Braziers] Все зажжены — жду %.1fс перед телепортом к Build[125]")
        :format(BRAZIER_POST_LIGHT_WAIT))
    task.wait(BRAZIER_POST_LIGHT_WAIT)

    local buildIndex = 125
    local buildChild
    pcall(function()
        buildChild = workspace.DungeonMap.Ice.Area2Build.Build:GetChildren()[buildIndex]
    end)
    if buildChild then
        local pos
        if buildChild:IsA("BasePart") then
            pos = buildChild.Position
        else
            local ok, pivot = pcall(function() return buildChild:GetPivot() end)
            if ok and pivot then pos = pivot.Position end
        end
        if pos then
            root.CFrame = CFrame.new(pos + Vector3.new(0, 5, 0))
            root.AssemblyLinearVelocity  = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            print(("[Braziers] Телепорт к Build[%d]: %s"):format(buildIndex, buildChild:GetFullName()))
        else
            warn("[Braziers] Не смог получить позицию Build[125]")
        end
    else
        warn("[Braziers] Build[125] не найден")
    end

    task.wait(BRAZIER_FINAL_WAIT)
    state.atPickup = false
    print("[Braziers] Сценарий завершён — продолжаю атаку NPC")
    return true
end

local function brazierMonitor()
    local lastAttempt = 0
    while true do
        if BRAZIER_MONITOR_ENABLED and not state.rejoining and not state.atPickup
           and (tick() - lastAttempt) > BRAZIER_COOLDOWN then
            local found, txt = findBrazierText()
            if found then
                print(("[Braziers] '%s' в %s"):format(txt or "", found:GetFullName()))
                lastAttempt = tick()
                task.spawn(handleBraziers)
            end
        end
        task.wait(BRAZIER_CHECK_DELAY)
    end
end

-- ============================================================
--  МОНИТОР КОЛИЧЕСТВА ИГРОКОВ
-- ============================================================
local function playerCountMonitor()
    local lastAttempt = 0
    local rejoiningSince = 0
    while true do
        if state.rejoining then
            if rejoiningSince == 0 then rejoiningSince = tick() end
            if (tick() - rejoiningSince) > REJOINING_TIMEOUT then
                warn("[Players] state.rejoining висит >30с — сброс")
                state.rejoining = false
                rejoiningSince = 0
            end
        else
            rejoiningSince = 0
        end

        if PLAYER_COUNT_MONITOR_ENABLED and not state.rejoining
           and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
            local plrs = Players:GetPlayers()
            if #plrs > MAX_PLAYERS_IN_DUNGEON then
                local names = {}
                for _, p in ipairs(plrs) do table.insert(names, p.Name) end
                print(("[Players] %d игроков (%s) > %d — выход в основную игру")
                    :format(#plrs, table.concat(names, ", "), MAX_PLAYERS_IN_DUNGEON))
                lastAttempt = tick()
                leaveToMainGame(("В данже %d игроков"):format(#plrs))
            end
        end
        task.wait(PLAYER_COUNT_CHECK_DELAY)
    end
end

-- ============================================================
--  ANIMAL SIM: ХОДЬБА → ВЫБОР ДАНЖА → START
-- ============================================================
local function runAnimalSimMode()
    print("[AnimalSim] Режим Animal Simulator")
    task.spawn(function()
        waitForFullLoad(LOAD_STARTUP_DELAY_ANIMAL)
        task.wait(ANIMAL_SIM_POST_WAIT)
        setupQueueOnTeleport()

        walkToPoint(DUNGEON_POS, DUNGEON_WALK_TIMEOUT)
        task.wait(0.5)

        selectDungeonType()
        task.wait(0.5)

        local pg = player:FindFirstChild("PlayerGui")
        local startBtn
        if pg then
            local gui = pg:WaitForChild("DungeonPartyGui", 10)
            if gui then
                local panel = gui:WaitForChild("Panel", 5)
                if panel then startBtn = panel:WaitForChild("Start", 5) end
            end
        end

        if startBtn then
            print("[AnimalSim] Жму Start")
            clickGuiButton(startBtn)
        else
            warn("[AnimalSim] Кнопка Start не найдена")
        end
    end)
end

-- ============================================================
--  ДАНЖ: ЗАПУСК
-- ============================================================
local function runDungeonMode()
    print("[Dungeon] Режим данжа")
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
        waitForFullLoad(LOAD_STARTUP_DELAY_DUNGEON)
        if state.rejoining then return end
        task.spawn(waveMonitor)
        task.spawn(npcMonitor)
        task.spawn(trafficMonitor)
        task.spawn(brazierMonitor)
        task.spawn(playerCountMonitor)
        start()
    end)
end

-- ============================================================
--  START
-- ============================================================
getgenv().HoverToggle = {
    start = start,
    stop = stop,
    restart = fullRestartCycle,
    leave = leaveToMainGame,
    selectDungeonType = selectDungeonType,
    handleBraziers = handleBraziers,
    state = state,
    isAnimalSim = IS_ANIMAL_SIM,
}

startAntiAfk()

if IS_ANIMAL_SIM then
    runAnimalSimMode()
else
    runDungeonMode()
end
