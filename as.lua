-- ============================================================
--  Hover + AutoAttack + Toy/NPC мониторинг
--  ПРИ ПАДЕНИИ TOY ИЛИ NPC:
--    1. Ресет персонажа (Health = 0)
--    2. Телепорт в Animal Simulator (PlaceId: 5712833750)
--    3. Пешком идёт к точке (-141, 644, 456)
--    4. Нажимает кнопку Start в DungeonPartyGui
--    5. Перезапускает весь скрипт
-- ============================================================

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local Teleport    = game:GetService("TeleportService")

local player = Players.LocalPlayer

-- === НАСТРОЙКИ ===
local LOADER_URL  = "https://raw.githubusercontent.com/jmiyazaki32-blip/scripts/refs/heads/main/as.lua"

local HEIGHT_ABOVE   = 7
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

local TOY_MONITOR_ENABLED = true
local TOY_PLAYER_NAME     = "1thAprilJoke"
local TOY_STRING          = "Toy"
local TOY_CHECK_DELAY     = 0.5
local TOY_RECHECK_DELAY   = 0.15
local TOY_GONE_DELAY      = 2.0
local TOY_LABEL_NIL_GRACE = 5.0
local REJOIN_RETRY_COOLDOWN = 5.0

local NPC_MONITOR_ENABLED = true
local NPC_CHECK_DELAY     = 0.5
local NPC_GONE_DELAY      = 10.0
local NPC_START_GRACE     = 15.0

local LOAD_TIMEOUT       = 60
local LOAD_STARTUP_DELAY = 2.0

-- === КООРДИНАТЫ ДЛЯ ПОДЗЕМЕЛЬЯ ===
local DUNGEON_POS = Vector3.new(-141, 644, 456)
local DUNGEON_WALK_TIMEOUT = 15.0  -- максимум секунд на ходьбу

-- === STATE ===
local state = getgenv().HoverTargetState or {}
state.enabled        = state.enabled or false
state.target         = state.target or nil
state.humanoid       = state.humanoid or nil
state.conns          = state.conns or {}
state.loopThread     = state.loopThread or nil
state.clickThread    = state.clickThread or nil
state.pickupThread   = state.pickupThread or nil
state.autoThread     = state.autoThread or nil
state.renderConn     = state.renderConn or nil
state.atPickup       = state.atPickup or false
state.lastPotionTime = state.lastPotionTime or 0
state.lastWeaponTime = state.lastWeaponTime or 0
state.rejoining      = state.rejoining or false
state.toySeen        = state.toySeen or false
state.autoClicked    = state.autoClicked or false
getgenv().HoverTargetState = state

local function getNPC() return workspace:FindFirstChild("NPC") end

-- ============================================================
--  ХЕЛПЕРЫ
-- ============================================================
local function isValidTarget(h)
    if not h or not h.Parent then return false end
    return h.Parent:IsDescendantOf(workspace)
end

local function findBestHumanoid()
    local npc = getNPC()
    if not npc then return nil end
    local bestAny, bestAnyHP
    for _, d in ipairs(npc:GetDescendants()) do
        if d:IsA("Humanoid") and d.Parent and d.Parent:IsDescendantOf(workspace) then
            local hp = d.Health
            if not bestAnyHP or hp > bestAnyHP then bestAny, bestAnyHP = d, hp end
        end
    end
    return bestAny
end

local function setTarget(h)
    state.humanoid = h
    state.target   = h and h.Parent or nil
    if state.target then
        print(("[Hover] Новая цель: %s | HP: %s/%s")
            :format(state.target:GetFullName(), h.Health, h.MaxHealth))
    else
        print("[Hover] Цель сброшена")
    end
end

local function clickCenter()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    pcall(function()
        VirtualUser:Button1Down(center)
        VirtualUser:Button1Up(center)
    end)
end

local function getPickupHitbox(name)
    local dp = workspace:FindFirstChild("DungeonPickups")
    if not dp then return nil end
    local p = dp:FindFirstChild(name)
    if not p or not p:IsDescendantOf(workspace) then return nil end
    return p:FindFirstChild("Hitbox")
end

-- ============================================================
--  FIREBALL
-- ============================================================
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

-- ============================================================
--  AUTOATTACK
-- ============================================================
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
        if auto then
            return auto:FindFirstChild("ClickRegion", true)
        end
    end
    return nil
end

local function clickGuiButton(btn)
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
    return ok
end

-- ============================================================
--  ОСНОВНЫЕ ЦИКЛЫ ХОВЕРА
-- ============================================================
local function watchLoop()
    while state.enabled do
        if not isValidTarget(state.humanoid) then
            setTarget(nil)
            while state.enabled and not isValidTarget(state.humanoid) do
                local h = findBestHumanoid()
                if isValidTarget(h) then
                    setTarget(h)
                    break
                end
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

local function goToPickup(hitbox, offsetY, duration, label)
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root or not hitbox then return end
    state.atPickup = true
    local pos = hitbox.Position + Vector3.new(0, offsetY, 0)
    root.CFrame = CFrame.new(pos)
    root.AssemblyLinearVelocity  = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    task.wait(duration)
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
                        goToPickup(hb, WEAPON_OFFSET_Y, WEAPON_DURATION, "оружию")
                    end
                end
                if not state.atPickup and ph.MaxHealth > 0 then
                    local ratio = ph.Health / ph.MaxHealth
                    if ratio <= LOW_HP_PERCENT and (tick() - state.lastPotionTime) > POTION_COOLDOWN then
                        local hb = getPickupHitbox("Pickup_Potion")
                        if hb then
                            state.lastPotionTime = tick()
                            goToPickup(hb, POTION_OFFSET_Y, POTION_DURATION, "зелью")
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
                local tool, equipped = findFireballTool()
                if tool and not equipped then
                    pcall(function() hum:EquipTool(tool) end)
                    task.wait(0.1)
                    tool, equipped = findFireballTool()
                end
                if equipped then
                    if not state.autoClicked then
                        local btn = getAutoAttackButton()
                        if btn then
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
--  СТАРТ / СТОП ХОВЕРА
-- ============================================================
local function stop()
    if not state.enabled then return end
    state.enabled  = false
    state.atPickup = false
    if state.renderConn  then state.renderConn:Disconnect();  state.renderConn  = nil end
    if state.loopThread  then task.cancel(state.loopThread);  state.loopThread  = nil end
    if state.clickThread then task.cancel(state.clickThread); state.clickThread = nil end
    if state.pickupThread then task.cancel(state.pickupThread); state.pickupThread = nil end
    if state.autoThread  then task.cancel(state.autoThread);  state.autoThread  = nil end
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
--  ПОЛНЫЙ ЦИКЛ ПЕРЕЗАПУСКА
-- ============================================================
local function resetCharacter()
    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        print("[Restart] Сброс персонажа...")
        hum.Health = 0
        -- Ждём респавна
        local timeout = tick() + 10
        while player.Character == char and tick() < timeout do
            task.wait(0.2)
        end
        task.wait(1) -- пауза чтобы модель прогрузилась
        print("[Restart] Персонаж переродился")
    end
end

local function fullRestartCycle()
    if state.rejoining then return end
    state.rejoining = true
    print("[Restart] НАЧАЛО ПОЛНОГО ЦИКЛА ПЕРЕЗАПУСКА")
    pcall(stop)

    -- 1. Ресет персонажа
    resetCharacter()

    -- 2. Телепорт в Animal Simulator
    local TARGET_PLACE_ID = 5712833750
    print(("[Restart] Телепорт в Animal Simulator (%d)..."):format(TARGET_PLACE_ID))
    local teleported = pcall(function()
        Teleport:TeleportAsync(TARGET_PLACE_ID, { player })
    end)
    if not teleported then
        warn("[Restart] TeleportAsync не сработал, пробую Teleport...")
        pcall(function()
            Teleport:Teleport(TARGET_PLACE_ID, player)
        end)
    end
    -- Ждём телепорта (скрипт обычно умирает здесь, если телепорт успешен)
    task.wait(5)
    state.rejoining = false
    print("[Restart] Если ты видишь это — телепорт не удался. Цикл прерван.")
end

-- ============================================================
--  ФУНКЦИЯ ВЫПОЛНЕНИЯ ПОСЛЕ ТЕЛЕПОРТА (ЗАПУСКАЕТСЯ ИЗВНЕ)
-- ============================================================
-- Эта функция должна быть вызвана после того, как игрок оказался в Animal Simulator.
-- Обычно её вызывает основной скрипт после автозагрузки.
local function doPostTeleportStartup()
    print("[PostTeleport] Ожидание полной загрузки...")
    -- waitForFullLoad() -- если есть, используем
    task.wait(2)

    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")

    if not hum or not root then
        warn("[PostTeleport] Персонаж не готов")
        return
    end

    -- 3. Идём к точке
    print("[PostTeleport] Иду к точке " .. tostring(DUNGEON_POS))
    hum:MoveTo(DUNGEON_POS)
    local startTime = tick()
    local reached = false
    while tick() - startTime < DUNGEON_WALK_TIMEOUT do
        local r = char:FindFirstChild("HumanoidRootPart")
        if not r then break end
        if (r.Position - DUNGEON_POS).Magnitude < 5 then
            reached = true
            break
        end
        task.wait(0.2)
    end
    if reached then
        print("[PostTeleport] Дошёл до точки")
    else
        warn("[PostTeleport] Не дошёл до точки за " .. DUNGEON_WALK_TIMEOUT .. "с, но продолжаю...")
    end

    -- 4. Нажимаем кнопку Start в DungeonPartyGui
    task.wait(1)
    local pg = player:FindFirstChild("PlayerGui")
    if pg then
        local gui = pg:FindFirstChild("DungeonPartyGui")
        if gui then
            local panel = gui:FindFirstChild("Panel")
            if panel then
                local startBtn = panel:FindFirstChild("Start")
                if startBtn then
                    print("[PostTeleport] Нажимаю Start в DungeonPartyGui")
                    clickGuiButton(startBtn)
                    task.wait(1)
                else
                    warn("[PostTeleport] Кнопка Start не найдена")
                end
            else
                warn("[PostTeleport] Panel не найден")
            end
        else
            warn("[PostTeleport] DungeonPartyGui не найден")
        end
    end

    -- 5. Запускаем основной скрипт
    print("[PostTeleport] Запускаю основной скрипт...")
    -- Здесь должен быть вызов функции, которая загружает основной скрипт
    -- Например, если основной скрипт загружается через LOADER_URL:
    if LOADER_URL ~= "" then
        pcall(function()
            loadstring(game:HttpGet(LOADER_URL))()
        end)
    end
end

-- ============================================================
--  МОНИТОР TOY (ТЕПЕРЬ ВЫЗЫВАЕТ fullRestartCycle)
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
    local labelNilSince = 0
    local toyGoneSince  = 0
    local lastAttempt   = 0

    while true do
        local sleepFor = TOY_CHECK_DELAY
        if TOY_MONITOR_ENABLED then
            local label = getToyLabel()
            if not label then
                if labelNilSince == 0 then labelNilSince = tick() end
                if state.toySeen then sleepFor = TOY_RECHECK_DELAY end
                if state.toySeen and (tick() - labelNilSince) > TOY_LABEL_NIL_GRACE
                   and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                    lastAttempt = tick()
                    print("[Toy] Label пропал — ЗАПУСК ЦИКЛА ПЕРЕЗАПУСКА")
                    fullRestartCycle()
                end
            else
                labelNilSince = 0
                local text = ""
                pcall(function() text = label.Text or "" end)
                local hasToy = string.find(text, TOY_STRING, 1, true) ~= nil
                if hasToy then
                    if not state.toySeen then
                        print("[Toy] Toy появился")
                    elseif toyGoneSince ~= 0 then
                        print(("[Toy] Toy вернулся через %.2fс"):format(tick() - toyGoneSince))
                    end
                    toyGoneSince = 0
                    state.toySeen = true
                elseif state.toySeen then
                    sleepFor = TOY_RECHECK_DELAY
                    if toyGoneSince == 0 then
                        toyGoneSince = tick()
                        print("[Toy] Toy пропал — проверка...")
                    end
                    if tick() - toyGoneSince >= TOY_GONE_DELAY
                       and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        print("[Toy] Toy не вернулся — ЗАПУСК ЦИКЛА ПЕРЕЗАПУСКА")
                        fullRestartCycle()
                    end
                end
            end
        end
        task.wait(sleepFor)
    end
end

-- ============================================================
--  NPC-МОНИТОР (ТЕПЕРЬ ВЫЗЫВАЕТ fullRestartCycle)
-- ============================================================
local function npcMonitor()
    local startupStart = tick()
    local npcGoneSince = 0
    local lastAttempt  = 0
    local everSawNpc   = false

    while true do
        if NPC_MONITOR_ENABLED then
            local npc = getNPC()
            if npc then
                if not everSawNpc then
                    print("[NPC] NPC появился")
                    everSawNpc = true
                elseif npcGoneSince ~= 0 then
                    print(("[NPC] NPC вернулся через %.2fс"):format(tick() - npcGoneSince))
                end
                npcGoneSince = 0
            else
                if not everSawNpc then
                    if (tick() - startupStart) > NPC_START_GRACE
                       and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        warn("[NPC] NPC не появился — ЗАПУСК ЦИКЛА ПЕРЕЗАПУСКА")
                        fullRestartCycle()
                    end
                else
                    if npcGoneSince == 0 then
                        npcGoneSince = tick()
                        print("[NPC] NPC пропал — проверка...")
                    end
                    if tick() - npcGoneSince >= NPC_GONE_DELAY
                       and not state.rejoining and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        warn("[NPC] NPC отсутствует — ЗАПУСК ЦИКЛА ПЕРЕЗАПУСКА")
                        fullRestartCycle()
                    end
                end
            end
        end
        task.wait(NPC_CHECK_DELAY)
    end
end

-- ============================================================
--  КЛАВИШИ
-- ============================================================
for _, c in ipairs(state.conns) do pcall(function() c:Disconnect() end) end
state.conns = {}

table.insert(state.conns, UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.K then
        if state.enabled then stop() else start() end
    elseif input.KeyCode == Enum.KeyCode.J then
        fullRestartCycle()
    end
end))

-- ============================================================
--  АВТОСТАРТ
-- ============================================================
task.spawn(function()
    task.wait(LOAD_STARTUP_DELAY)
    print("[Init] Запуск мониторов и ховера...")
    task.spawn(toyMonitor)
    task.spawn(npcMonitor)
    start()
end)

-- Экспортируем функцию для вызова после телепорта
getgenv().HoverToggle = {
    start = start,
    stop = stop,
    state = state,
    restart = fullRestartCycle,
    postTeleportStartup = doPostTeleportStartup
}
