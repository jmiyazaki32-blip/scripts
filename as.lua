-- ============================================================
--  Универсальный скрипт с определением игры:
--   • ANIMAL SIMULATOR (5712833750) → ходьба к точке + клик Start
--   • ДАНЖ → hover + auto-attack + Toy/NPC мониторинг
--  При падении Toy/NPC: reset → телепорт на VIP-сервер → автозагрузка
-- ============================================================

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local Teleport    = game:GetService("TeleportService")

-- === ЖДЁМ LocalPlayer (важно после queue_on_teleport) ===
local player = Players.LocalPlayer
if not player then
    print("[Init] LocalPlayer не готов — жду...")
    local t0 = tick()
    while not Players.LocalPlayer and (tick() - t0) < 30 do
        task.wait(0.1)
    end
    player = Players.LocalPlayer
    if not player then
        error("[Init] LocalPlayer не появился за 30с. Перезапусти скрипт.")
    end
    print("[Init] LocalPlayer появился:", player.Name)
end

-- === ОПРЕДЕЛЕНИЕ ИГРЫ ===
local ANIMAL_SIM_PLACE_ID = 5712833750
local IS_ANIMAL_SIM = (game.PlaceId == ANIMAL_SIM_PLACE_ID)

print(("[Init] PlaceId=%d | режим: %s")
    :format(game.PlaceId, IS_ANIMAL_SIM and "ANIMAL_SIM" or "DUNGEON"))

-- === ССЫЛКА НА СЕБЯ ===
local LOADER_URL  = "https://raw.githubusercontent.com/jmiyazaki32-blip/scripts/refs/heads/main/as.lua"
local LOADER_CODE = ""

-- === VIP-СЕРВЕР ===
-- Вставь сюда код из ссылки (параметр code=...)
local VIP_ACCESS_CODE = "1cef346df6d76d4a8f9aad862a64b240"
-- Если известен PrivateServerId (game.PrivateServerId на том сервере) — можно указать его:
local VIP_SERVER_ID   = "" -- например, "abc123..." (опционально)

-- === НАСТРОЙКИ ДАНЖА ===
local HEIGHT_ABOVE   = 7
local RESELECT_DELAY = 0.2
local CLICK_RATE     = 0.1
local CLICK_ENABLED  = true

local LOW_HP_PERCENT  = 0.30
local POTION_DURATION = 1.0
local POTION_COOLDOWN = 3.0
local POTION_OFFSET_Y = 3
local WEAPON_ENABLED   = true
local WEAPON_DURATION  = 1.0
local WEAPON_COOLDOWN  = 5.0
local WEAPON_OFFSET_Y  = 3

local FIREBALL_ENABLED     = true
local FIREBALL_NAME        = "Fireball"
local FIREBALL_EQUIP_RETRY = 0.2

local TOY_MONITOR_ENABLED   = true
local TOY_PLAYER_NAME       = "1thAprilJoke"
local TOY_STRING            = "Toy"
local TOY_CHECK_DELAY       = 0.5
local TOY_RECHECK_DELAY     = 0.15
local TOY_GONE_DELAY        = 2.0
local TOY_LABEL_NIL_GRACE   = 5.0
local REJOIN_RETRY_COOLDOWN = 5.0

local NPC_MONITOR_ENABLED = true
local NPC_CHECK_DELAY     = 0.5
local NPC_GONE_DELAY      = 10.0
local NPC_START_GRACE     = 15.0

local LOAD_TIMEOUT       = 60
local LOAD_STARTUP_DELAY = 2.0

-- === НАСТРОЙКИ ANIMAL SIM ===
local DUNGEON_POS          = Vector3.new(-141, 644, 456)
local DUNGEON_WALK_TIMEOUT = 20.0
local ANIMAL_SIM_POST_WAIT = 2.0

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
state.toySeen        = state.toySeen        or false
state.autoClicked    = state.autoClicked    or false
getgenv().HoverTargetState = state

local function getNPC() return workspace:FindFirstChild("NPC") end

-- ============================================================
--  ОБЩИЕ ХЕЛПЕРЫ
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
        warn("[Queue] LOADER_URL/LOADER_CODE пуст — автозагрузка недоступна")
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
    if queued then
        print("[Queue] Автозагрузка поставлена в очередь")
    else
        warn("[Queue] queue_on_teleport недоступен")
    end
    return queued
end

local function clickGuiButton(btn)
    if not btn then return false end
    local ok = pcall(function()
        local pos = btn.AbsolutePosition + btn.AbsoluteSize / 2
        VirtualUser:Button1Down(pos)
        task.wait(0.03)
        VirtualUser:Button1Up(pos)
    end)
    if btn:IsA("GuiButton") then
        if type(firesignal) == "function" then
            pcall(function() firesignal(btn.MouseButton1Click) end)
            pcall(function() firesignal(btn.Activated) end)
        end
    end
    if type(getconnections) == "function" then
        pcall(function()
            for _, c in ipairs(getconnections(btn.InputBegan)) do c:Fire() end
        end)
        pcall(function()
            for _, c in ipairs(getconnections(btn.MouseButton1Click)) do c:Fire() end
        end)
    end
    return ok
end

local function clickCenter()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    local c = Vector2.new(vp.X / 2, vp.Y / 2)
    pcall(function()
        VirtualUser:Button1Down(c)
        VirtualUser:Button1Up(c)
    end)
end

local function waitForFullLoad()
    local t0 = tick()
    print("[Load] Жду загрузки...")

    if not game:IsLoaded() then
        local done = false
        task.spawn(function() game.Loaded:Wait(); done = true end)
        while not done and (tick() - t0) < LOAD_TIMEOUT do task.wait(0.2) end
    end
    print("[Load] Игра загружена")

    if not player.Character then
        print("[Load] Жду персонажа...")
        player.CharacterAdded:Wait()
    end
    if player.Character and not player.Character:FindFirstChild("HumanoidRootPart") then
        player.Character:WaitForChild("HumanoidRootPart", 30)
    end
    print("[Load] Персонаж готов")

    task.wait(LOAD_STARTUP_DELAY)
    print("[Load] Завершено")
end

local function walkToPoint(targetPos, timeout)
    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then
        warn("[Walk] Humanoid не найден")
        return false
    end

    print(("[Walk] Иду к %s"):format(tostring(targetPos)))
    hum:MoveTo(targetPos)

    local t0 = tick()
    local lastReissue = t0
    while tick() - t0 < timeout do
        char = player.Character
        if not char then break end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then
            task.wait(0.2)
            continue
        end

        local dist = (root.Position - targetPos).Magnitude
        if dist < 6 then
            print(("[Walk] Дошёл (осталось %.1f studs)"):format(dist))
            pcall(function() hum:MoveTo(root.Position) end)
            return true
        end

        if tick() - lastReissue > 2 then
            lastReissue = tick()
            pcall(function() hum:MoveTo(targetPos) end)
        end

        task.wait(0.2)
    end

    local finalDist = -1
    pcall(function()
        finalDist = (player.Character.HumanoidRootPart.Position - targetPos).Magnitude
    end)
    warn(("[Walk] Таймаут. Осталось %.1f studs"):format(finalDist))
    return false
end

-- ============================================================
--  ДАНЖ: ХЕЛПЕРЫ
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
            if not bestHP or d.Health > bestHP then
                best, bestHP = d, d.Health
            end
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
        if c:IsA("Tool") and string.find(c.Name, FIREBALL_NAME, 1, true) then
            return c, true
        end
    end
    local bp = player:FindFirstChild("Backpack")
    if bp then
        for _, c in ipairs(bp:GetChildren()) do
            if c:IsA("Tool") and string.find(c.Name, FIREBALL_NAME, 1, true) then
                return c, false
            end
        end
    end
    return nil, false
end

-- === ИНДИКАТОР AUTOATTACKSTATE ===
local function getAutoAttackStateIndicator()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local cn = pg:FindFirstChild("CenterNotification")
    if not cn then return nil end
    return cn:FindFirstChild("AutoAttackState")
end

-- === СТАРАЯ КНОПКА (Topbar) ===
local function getAutoAttackButton()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local ok, btn = pcall(function()
        return pg.TopbarStandard.Holders.Left.AutoAttack.IconButton.Menu.IconSpot.ClickRegion
    end)
    if ok and btn then return btn end
    local aa = pg:FindFirstChild("TopbarStandard", true)
    if aa then
        local auto = aa:FindFirstChild("AutoAttack", true)
        if auto then return auto:FindFirstChild("ClickRegion", true) end
    end
    return nil
end

-- ============================================================
--  ДАНЖ: ЦИКЛЫ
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

local function goToPickup(hitbox, offY, dur, label)
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root or not hitbox then return end
    state.atPickup = true
    local pos = hitbox.Position + Vector3.new(0, offY, 0)
    root.CFrame = CFrame.new(pos)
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
                        goToPickup(hb, WEAPON_OFFSET_Y, WEAPON_DURATION, "оружие")
                    end
                end
                if not state.atPickup and ph.MaxHealth > 0 then
                    if (ph.Health / ph.MaxHealth) <= LOW_HP_PERCENT
                       and (tick() - state.lastPotionTime) > POTION_COOLDOWN then
                        local hb = getPickupHitbox("Pickup_Potion")
                        if hb then
                            state.lastPotionTime = tick()
                            goToPickup(hb, POTION_OFFSET_Y, POTION_DURATION, "зелье")
                        end
                    end
                end
            end
        end
        task.wait(0.15)
    end
end

local function autoLoop()
    local nextCheck = 0
    while state.enabled do
        if not state.rejoining and tick() >= nextCheck then
            nextCheck = tick() + FIREBALL_EQUIP_RETRY
            local char = player.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            if hum then
                -- Fireball
                local tool, equipped = findFireballTool()
                if tool and not equipped then
                    pcall(function() hum:EquipTool(tool) end)
                    task.wait(0.1)
                    tool, equipped = findFireballTool()
                end

                -- 1) Проверяем CenterNotification.AutoAttackState.Visible
                local indicator = getAutoAttackStateIndicator()
                if indicator and indicator:IsA("GuiObject") and not indicator.Visible then
                    print("[Auto] AutoAttackState.Visible == false — включаю авто")
                    clickGuiButton(indicator)
                    task.wait(0.3)
                end

                -- 2) Если Fireball в руках и авто ещё не нажато — жмём Topbar-кнопку
                if equipped then
                    if not state.autoClicked then
                        local btn = getAutoAttackButton()
                        if btn then
                            print("[Auto] Fireball в руках — включаю AutoAttack (Topbar)")
                            clickGuiButton(btn)
                            state.autoClicked = true
                        end
                    end
                else
                    state.autoClicked = false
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

-- ============================================================
--  ДАНЖ: СТАРТ / СТОП
-- ============================================================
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
--  ДАНЖ: RESET → TELEPORT на VIP
-- ============================================================
local function doVipTeleport()
    local placeId = game.PlaceId
    print("[VipTeleport] Пробую VIP-телепорт...")

    -- Попытка 1: ReservedServerAccessCode (код из ссылки)
    local ok = pcall(function()
        local options = Instance.new("TeleportOptions")
        options.ReservedServerAccessCode = VIP_ACCESS_CODE
        Teleport:TeleportAsync(placeId, { player }, options)
    end)
    if ok then
        print("[VipTeleport] TeleportAsync с ReservedServerAccessCode запущен")
        task.wait(1)
        return true
    end
    warn("[VipTeleport] ReservedServerAccessCode не сработал")

    -- Попытка 2: VipServerId (если известен PrivateServerId)
    if VIP_SERVER_ID ~= "" then
        local ok2 = pcall(function()
            local options = Instance.new("TeleportOptions")
            options.VipServerId = VIP_SERVER_ID
            Teleport:TeleportAsync(placeId, { player }, options)
        end)
        if ok2 then
            print("[VipTeleport] TeleportAsync с VipServerId запущен")
            task.wait(1)
            return true
        end
        warn("[VipTeleport] VipServerId не сработал")
    end

    -- Fallback: вернуться на тот же сервер через JobId
    local ok3 = pcall(function()
        Teleport:TeleportToPlaceInstance(placeId, game.JobId, player)
    end)
    if ok3 then
        print("[VipTeleport] Fallback TeleportToPlaceInstance(game.JobId) запущен")
        task.wait(1)
        return true
    end

    -- Последний fallback: обычный Teleport (может кинуть на другой сервер)
    pcall(function()
        Teleport:Teleport(placeId, player)
    end)
    print("[VipTeleport] Последний fallback Teleport запущен")
    return false
end

local function fullRestartCycle(reason)
    if state.rejoining then return false end
    state.rejoining = true
    print(("[Restart] %s"):format(reason or "manual"))
    pcall(stop)

    setupQueueOnTeleport()

    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        print("[Restart] Сброс персонажа")
        hum.Health = 0
        local t0 = tick()
        while player.Character == char and (tick() - t0) < 8 do task.wait(0.2) end
        task.wait(1)
    end

    doVipTeleport()

    task.delay(15, function() state.rejoining = false end)
    return true
end

-- ============================================================
--  ДАНЖ: МОНИТОРЫ
-- ============================================================
local function getToyLabel()
    local p = Players:FindFirstChild(TOY_PLAYER_NAME)
    if not p then return nil end
    local gui = p:FindFirstChild("PlayerGui")
    if not gui then return nil end
    local hud = gui:FindFirstChild("DungeonHUD")
    if not hud then return nil end
    local wb = hud:FindFirstChild("WaveBar")
    if not wb then return nil end
    return wb:FindFirstChild("TextLabel")
end

local function toyMonitor()
    local labelNil, toyGone, lastAttempt = 0, 0, 0
    while true do
        local sleepFor = TOY_CHECK_DELAY
        if TOY_MONITOR_ENABLED then
            local label = getToyLabel()
            if not label then
                if labelNil == 0 then labelNil = tick() end
                if state.toySeen then sleepFor = TOY_RECHECK_DELAY end
                if state.toySeen
                   and (tick() - labelNil) > TOY_LABEL_NIL_GRACE
                   and not state.rejoining
                   and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                    lastAttempt = tick()
                    fullRestartCycle("Toy label пропал")
                end
            else
                labelNil = 0
                local text = ""
                pcall(function() text = label.Text or "" end)
                local hasToy = string.find(text, TOY_STRING, 1, true) ~= nil
                if hasToy then
                    if not state.toySeen then
                        print("[Toy] Toy появился")
                    elseif toyGone ~= 0 then
                        print(("[Toy] Toy вернулся через %.2fс"):format(tick() - toyGone))
                    end
                    toyGone = 0
                    state.toySeen = true
                elseif state.toySeen then
                    sleepFor = TOY_RECHECK_DELAY
                    if toyGone == 0 then
                        toyGone = tick()
                        print("[Toy] Toy пропал — проверка...")
                    end
                    if tick() - toyGone >= TOY_GONE_DELAY
                       and not state.rejoining
                       and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("Toy не вернулся за 2с")
                    end
                end
            end
        end
        task.wait(sleepFor)
    end
end

local function npcMonitor()
    local startupStart = tick()
    local npcGone, lastAttempt = 0, 0
    local everSaw = false
    while true do
        if NPC_MONITOR_ENABLED then
            local npc = getNPC()
            if npc then
                if not everSaw then
                    print("[NPC] NPC появился")
                    everSaw = true
                elseif npcGone ~= 0 then
                    print(("[NPC] NPC вернулся через %.2fс"):format(tick() - npcGone))
                end
                npcGone = 0
            else
                if not everSaw then
                    if (tick() - startupStart) > NPC_START_GRACE
                       and not state.rejoining
                       and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("NPC не появился")
                    end
                else
                    if npcGone == 0 then
                        npcGone = tick()
                        print("[NPC] NPC пропал — проверка...")
                    end
                    if tick() - npcGone >= NPC_GONE_DELAY
                       and not state.rejoining
                       and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle("NPC отсутствует долго")
                    end
                end
            end
        end
        task.wait(NPC_CHECK_DELAY)
    end
end

-- ============================================================
--  ANIMAL SIM: ХОДЬБА + START
-- ============================================================
local function runAnimalSimMode()
    print("[AnimalSim] Режим Animal Simulator")
    task.spawn(function()
        waitForFullLoad()
        task.wait(ANIMAL_SIM_POST_WAIT)

        setupQueueOnTeleport()

        walkToPoint(DUNGEON_POS, DUNGEON_WALK_TIMEOUT)

        task.wait(0.5)
        local pg = player:FindFirstChild("PlayerGui")
        local startBtn
        if pg then
            local gui = pg:WaitForChild("DungeonPartyGui", 10)
            if gui then
                local panel = gui:WaitForChild("Panel", 5)
                if panel then
                    startBtn = panel:WaitForChild("Start", 5)
                end
            end
        end

        if startBtn then
            print("[AnimalSim] Жму Start")
            clickGuiButton(startBtn)
            task.wait(1.5)
            if game.PlaceId == ANIMAL_SIM_PLACE_ID then
                print("[AnimalSim] Ещё не телепортировало — жму повторно")
                clickGuiButton(startBtn)
            end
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

    table.insert(state.conns, player.CharacterAdded:Connect(function()
        state.autoClicked = false
    end))

    task.spawn(function()
        waitForFullLoad()
        if state.rejoining then
            print("[Load] Реджоин активен — пропуск автостарта")
            return
        end
        print("[Init] Запуск мониторов и ховера")
        task.spawn(toyMonitor)
        task.spawn(npcMonitor)
        start()
    end)
end

getgenv().HoverToggle = {
    start = start,
    stop = stop,
    restart = fullRestartCycle,
    state = state,
    isAnimalSim = IS_ANIMAL_SIM,
    doVipTeleport = doVipTeleport
}

-- ============================================================
--  ГЛАВНЫЙ ВЫБОР
-- ============================================================
if IS_ANIMAL_SIM then
    runAnimalSimMode()
else
    runDungeonMode()
end
