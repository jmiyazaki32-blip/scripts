-- ============================================================
--  Hover ВЫШЕ модели (7 studs) + смотрит вниз + КЛИКАЕТ В ЦЕНТР
--  Держится за цель, пока модель СУЩЕСТВУЕТ (HP=0 не переключает).
--  Новая цель = та, у кого БОЛЬШЕ ВСЕГО HP.
--  НИЗКОЕ HP → телепорт к зелью → назад.
--  Pickup_Weapon → телепорт к оружию → назад, НЕЗАВИСИМО ОТ HP.
--  Fireball в бэкпаке → берёт в руки → нажимает AutoAttack.
--  ЖДЁТ ПОЛНОЙ ЗАГРУЗКИ (2с) перед стартом.
--  Toy пропал → турбо-перепроверка 2с → если не вернулся, реджоин.
--  NPC отсутствует > NPC_GONE_DELAY → реджоин.
--  K — вкл/выкл | J — ручной реджоин | R — сброс цели | N — сброс Auto
-- ============================================================

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VIM         = game:GetService("VirtualInputManager")
local Teleport    = game:GetService("TeleportService")

local player = Players.LocalPlayer

-- !!! ЗАПОЛНИ ДЛЯ АВТОЗАГРУЗКИ ПОСЛЕ РЕДЖОИНА !!!
local LOADER_URL  = "https://raw.githubusercontent.com/jmiyazaki32-blip/scripts/refs/heads/main/as.lua"
local LOADER_CODE = ""

-- === ХОВЕР ===
local HEIGHT_ABOVE   = 7
local PREFERRED_NAME = nil
local RESELECT_DELAY = 0.2
local CLICK_RATE     = 0.1
local CLICK_ENABLED  = true

-- === ЗЕЛЬЕ ===
local LOW_HP_PERCENT  = 0.30
local POTION_DURATION = 1.0
local POTION_COOLDOWN = 3.0
local POTION_OFFSET_Y = 3

-- === ОРУЖИЕ ===
local WEAPON_ENABLED   = true
local WEAPON_DURATION  = 1.0
local WEAPON_COOLDOWN  = 5.0
local WEAPON_OFFSET_Y  = 3

-- === FIREBALL / AUTOATTACK ===
local FIREBALL_ENABLED     = true
local FIREBALL_NAME        = "Fireball"
local FIREBALL_EQUIP_RETRY = 0.2

-- === TOY-МОНИТОР ===
local TOY_MONITOR_ENABLED = true
local TOY_PLAYER_NAME     = "1thAprilJoke"
local TOY_STRING          = "Toy"
local TOY_CHECK_DELAY     = 0.5
local TOY_RECHECK_DELAY   = 0.15
local TOY_GONE_DELAY      = 2.0
local TOY_LABEL_NIL_GRACE = 5.0
local REJOIN_RETRY_COOLDOWN = 5.0
local REJOIN_RESET_TIMEOUT  = 15.0

-- === NPC-МОНИТОР ===
local NPC_MONITOR_ENABLED = true
local NPC_CHECK_DELAY     = 0.5    -- частота проверки
local NPC_GONE_DELAY      = 10.0   -- сколько NPC может отсутствовать (сек)
local NPC_START_GRACE     = 15.0   -- сколько ждать NPC после старта перед тревогой

-- === ЗАГРУЗКА ===
local LOAD_TIMEOUT       = 60
local LOAD_STARTUP_DELAY = 2.0

-- === STATE ===
local state = getgenv().HoverTargetState
if not state then
    state = {
        enabled        = false,
        target         = nil,
        humanoid       = nil,
        conns          = {},
        loopThread     = nil,
        clickThread    = nil,
        pickupThread   = nil,
        autoThread     = nil,
        renderConn     = nil,
        atPickup       = false,
        lastPotionTime = 0,
        lastWeaponTime = 0,
        rejoining      = false,
        toySeen        = false,
        autoClicked    = false,
    }
    getgenv().HoverTargetState = state
end
state.enabled        = (state.enabled ~= nil) and state.enabled or false
state.conns          = state.conns          or {}
state.atPickup       = state.atPickup       or false
state.lastPotionTime = state.lastPotionTime or 0
state.lastWeaponTime = state.lastWeaponTime or 0
state.rejoining      = state.rejoining      or false
state.toySeen        = state.toySeen        or false
state.autoClicked    = (state.autoClicked ~= nil) and state.autoClicked or false

local function getNPC() return workspace:FindFirstChild("NPC") end

-- ============================================================
--  ХЕЛПЕРЫ
-- ============================================================
local function isValidTarget(h)
    if not h then return false end
    local m = h.Parent
    if not m or not m:IsDescendantOf(workspace) then return false end
    return true
end

local function findBestHumanoid()
    local npc = getNPC()
    if not npc then return nil end
    local bestPref, bestPrefHP
    local bestAny,  bestAnyHP
    for _, d in ipairs(npc:GetDescendants()) do
        if d:IsA("Humanoid") and d.Parent and d.Parent:IsDescendantOf(workspace) then
            local hp = d.Health
            if PREFERRED_NAME and d.Parent.Name == PREFERRED_NAME then
                if not bestPrefHP or hp > bestPrefHP then bestPref, bestPrefHP = d, hp end
            end
            if not bestAnyHP or hp > bestAnyHP then bestAny, bestAnyHP = d, hp end
        end
    end
    return bestPref or bestAny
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

local function getPickupHitbox(pickupName)
    local dp = workspace:FindFirstChild("DungeonPickups")
    if not dp then return nil end
    local p = dp:FindFirstChild(pickupName)
    if not p or not p:IsDescendantOf(workspace) then return nil end
    return p:FindFirstChild("Hitbox")
end

-- ============================================================
--  ЖДЁМ ПОЛНОЙ ЗАГРУЗКИ
-- ============================================================
local function waitForFullLoad()
    local t0 = tick()
    print("[Load] Жду загрузки игры...")

    if not game:IsLoaded() then
        local done = false
        task.spawn(function() game.Loaded:Wait(); done = true end)
        while not done do
            if (tick() - t0) > LOAD_TIMEOUT then
                warn("[Load] Таймаут ожидания game.Loaded")
                break
            end
            task.wait(0.2)
        end
    end
    print("[Load] Игра загружена (IsLoaded).")

    if not player.Character then
        print("[Load] Жду появления персонажа...")
        player.CharacterAdded:Wait()
    end
    print("[Load] Персонаж есть:", player.Character and player.Character.Name)

    if player.Character and not player.Character:FindFirstChild("HumanoidRootPart") then
        print("[Load] Жду HumanoidRootPart...")
        player.Character:WaitForChild("HumanoidRootPart", 30)
    end
    print("[Load] HumanoidRootPart на месте.")

    print(("[Load] Пауза %.1fс перед стартом (для GUI/NPC)..."):format(LOAD_STARTUP_DELAY))
    task.wait(LOAD_STARTUP_DELAY)
    print("[Load] Полная загрузка + пауза завершены.")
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
    if type(getconnections) == "function" then
        pcall(function()
            for _, c in ipairs(getconnections(btn.InputBegan)) do c:Fire() end
        end)
    end
    return ok
end

-- ============================================================
--  ОСНОВНЫЕ ЦИКЛЫ
-- ============================================================
local function watchLoop()
    while state.enabled do
        if not isValidTarget(state.humanoid) then
            if state.humanoid then
                print("[Hover] Модель исчезла — выбираю новую (с макс. HP)...")
            end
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
    print(("[Hover] Лечу к %s"):format(label))
    local pos = hitbox.Position + Vector3.new(0, offsetY, 0)
    root.CFrame = CFrame.new(pos)
    root.AssemblyLinearVelocity  = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    task.wait(duration)
    if not state.enabled then state.atPickup = false; return end
    state.atPickup = false
    print(("[Hover] Возвращаюсь с %s"):format(label))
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
                    if ratio <= LOW_HP_PERCENT
                       and (tick() - state.lastPotionTime) > POTION_COOLDOWN then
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
                    if not equipped and tool then
                        pcall(function() tool.Parent = char end)
                        task.wait(0.1)
                        tool, equipped = findFireballTool()
                    end
                end
                if equipped then
                    if not state.autoClicked then
                        local btn = getAutoAttackButton()
                        if btn then
                            print("[Auto] Fireball в руках. Включаю AutoAttack...")
                            clickGuiButton(btn)
                            state.autoClicked = true
                        end
                    end
                else
                    if state.autoClicked then
                        state.autoClicked = false
                        print("[Auto] Fireball потерян. Флаг Auto сброшен.")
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

-- ============================================================
--  СТАРТ / СТОП
-- ============================================================
local function stop()
    if not state.enabled then return end
    state.enabled  = false
    state.atPickup = false
    if state.renderConn     then state.renderConn:Disconnect();     state.renderConn     = nil end
    if state.loopThread     then task.cancel(state.loopThread);     state.loopThread     = nil end
    if state.clickThread    then task.cancel(state.clickThread);    state.clickThread    = nil end
    if state.pickupThread   then task.cancel(state.pickupThread);   state.pickupThread   = nil end
    if state.autoThread     then task.cancel(state.autoThread);     state.autoThread     = nil end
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
    state.loopThread     = task.spawn(watchLoop)
    state.clickThread    = task.spawn(clickLoop)
    state.pickupThread   = task.spawn(pickupLoop)
    state.autoThread     = task.spawn(autoLoop)
    state.renderConn     = RunService.RenderStepped:Connect(onRender)
    print("[Hover] ВКЛЮЧЕНО (автостарт)")
end

local function toggle()
    if state.rejoining then return end
    if state.enabled then stop() else start() end
end

-- ============================================================
--  РЕДЖОИН + АВТОЗАГРУЗКА
-- ============================================================
local function buildLoaderString()
    if LOADER_URL ~= "" then
        return string.format('loadstring(game:HttpGet("%s"))()', LOADER_URL)
    end
    if LOADER_CODE ~= "" then return LOADER_CODE end
    return nil
end

pcall(function()
    Teleport.TeleportInitFailed:Connect(function(plr, errCode, msg)
        if plr == player then
            warn(("[Rejoin] TeleportInitFailed: %s — %s")
                :format(tostring(errCode), tostring(msg)))
            state.rejoining = false
        end
    end)
end)

local function doRejoin(reason)
    if state.rejoining then return false end
    state.rejoining = true
    print(("[Rejoin] Причина: %s — перезаходим..."):format(reason or "manual"))
    pcall(stop)

    local loaderStr = buildLoaderString()
    if loaderStr then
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
        if queued then print("[Rejoin] Автозагрузка в очереди.")
        else warn("[Rejoin] queue_on_teleport недоступен — скрипт не загрузится сам.") end
    else
        warn("[Rejoin] LOADER_URL / LOADER_CODE не задан.")
    end

    task.wait(0.5)

    local ok = pcall(function() Teleport:Teleport(game.PlaceId, player) end)
    if not ok then
        ok = pcall(function()
            Teleport:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
        end)
    end
    if not ok then
        pcall(function()
            Teleport:TeleportAsync(game.PlaceId, { player })
        end)
    end

    task.delay(REJOIN_RESET_TIMEOUT, function()
        if state.rejoining then
            warn("[Rejoin] Прошло " .. REJOIN_RESET_TIMEOUT .. "с — сброс для повтора.")
            state.rejoining = false
        end
    end)

    return true
end

-- ============================================================
--  МОНИТОР TOY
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

                if state.toySeen
                   and (tick() - labelNilSince) > TOY_LABEL_NIL_GRACE
                   and not state.rejoining
                   and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                    lastAttempt = tick()
                    print("[Toy] Label пропал > " .. TOY_LABEL_NIL_GRACE .. "с — реджоин")
                    doRejoin("Toy label пропал")
                end
            else
                labelNilSince = 0
                local text = ""
                pcall(function() text = label.Text or "" end)
                local hasToy = string.find(text, TOY_STRING, 1, true) ~= nil

                if hasToy then
                    if not state.toySeen then
                        print("[Toy] Toy появился в WaveBar")
                    elseif toyGoneSince ~= 0 then
                        local backAfter = tick() - toyGoneSince
                        print(("[Toy] Toy вернулся через %.2fс — отмена реджоина"):format(backAfter))
                    end
                    toyGoneSince = 0
                    state.toySeen = true
                elseif state.toySeen then
                    sleepFor = TOY_RECHECK_DELAY
                    if toyGoneSince == 0 then
                        toyGoneSince = tick()
                        print("[Toy] Toy пропал — турбо-перепроверка " ..
                              TOY_GONE_DELAY .. "с (каждые " .. TOY_RECHECK_DELAY .. "с)")
                    end

                    local goneFor = tick() - toyGoneSince
                    if goneFor >= TOY_GONE_DELAY
                       and not state.rejoining
                       and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        print(("[Toy] Подтверждено: Toy отсутствует %.2fс — реджоин"):format(goneFor))
                        doRejoin("Toy пропал (подтверждено 2с)")
                    end
                end
            end
        end

        task.wait(sleepFor)
    end
end

-- ============================================================
--  NPC-МОНИТОР
-- ============================================================
local function npcMonitor()
    -- Грациозный период при старте: NPC может ещё не заспавниться
    local startupStart = tick()
    local npcGoneSince = 0
    local lastAttempt  = 0
    local everSawNpc   = false

    while true do
        if NPC_MONITOR_ENABLED then
            local npc = getNPC()

            if npc then
                if not everSawNpc then
                    print("[NPC] NPC появился в workspace")
                    everSawNpc = true
                elseif npcGoneSince ~= 0 then
                    local backAfter = tick() - npcGoneSince
                    print(("[NPC] NPC вернулся через %.2fс — отмена реджоина"):format(backAfter))
                end
                npcGoneSince = 0
            else
                -- NPC отсутствует
                if not everSawNpc then
                    -- Ещё ни разу не видели — ждём NPC_START_GRACE с момента старта
                    local sinceStart = tick() - startupStart
                    if sinceStart > NPC_START_GRACE
                       and not state.rejoining
                       and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        warn(("[NPC] NPC так и не появился за %.1fс — реджоин"):format(sinceStart))
                        doRejoin("NPC не заспавнился")
                    end
                else
                    -- NPC был, потом пропал
                    if npcGoneSince == 0 then
                        npcGoneSince = tick()
                        print("[NPC] NPC пропал — жду " .. NPC_GONE_DELAY .. "с перед реджоином...")
                    end

                    local goneFor = tick() - npcGoneSince
                    if goneFor >= NPC_GONE_DELAY
                       and not state.rejoining
                       and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        warn(("[NPC] NPC отсутствует %.1fс — реджоин"):format(goneFor))
                        doRejoin("NPC пропал на длительное время")
                    end
                end
            end
        end
        task.wait(NPC_CHECK_DELAY)
    end
end

-- ============================================================
--  КЛАВИШИ И СОБЫТИЯ
-- ============================================================
for _, c in ipairs(state.conns) do pcall(function() c:Disconnect() end) end
state.conns = {}

table.insert(state.conns, UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if isrbxactive and not isrbxactive() then return end
    if input.KeyCode == Enum.KeyCode.K then
        toggle()
    elseif input.KeyCode == Enum.KeyCode.J then
        doRejoin("manual (J)")
    elseif input.KeyCode == Enum.KeyCode.R then
        print("[Hover] Ручной сброс цели")
        setTarget(nil)
    elseif input.KeyCode == Enum.KeyCode.N then
        state.autoClicked = false
        print("[Auto] Флаг сброшен — при следующей итерации кликну Auto заново")
    end
end))

table.insert(state.conns, player.CharacterAdded:Connect(function()
    state.autoClicked = false
    print("[Auto] Персонаж заспавнился, флаг Auto сброшен.")
end))

getgenv().HoverToggle = { start = start, stop = stop, toggle = toggle, rejoin = doRejoin, state = state }

-- ============================================================
--  АВТОСТАРТ
-- ============================================================
task.spawn(function()
    waitForFullLoad()
    if state.rejoining then
        print("[Load] Реджоин в процессе — пропускаю автостарт.")
        return
    end
    print("[Init] Запускаю toyMonitor, npcMonitor и ховер...")
    task.spawn(toyMonitor)
    task.spawn(npcMonitor)
    start()
end)
