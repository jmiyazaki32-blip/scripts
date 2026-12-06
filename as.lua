-- ============================================================
--  Универсальный скрипт с определением игры:
--   • ANIMAL SIMULATOR → ходьба к точке + клик Start (1 раз)
--   • ДАНЖ → hover + auto-attack + Wave/NPC/Traffic/PlayerCount мониторинг
--  Триггеры ресета:
--   • Toy пропал из WaveBar (или label исчез > 5с)
--   • NPC отсутствует > 10с (или не появился > 15с)
--   • В GUI найдено "Turn on the traffic switches"
--   • В данже больше 1 игрока (не соло)
--  Клик: firesignal (для GuiButton) → VirtualUser (фолбэк)
-- ============================================================

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local Teleport    = game:GetService("TeleportService")

-- === ЖДЁМ LocalPlayer ===
local player = Players.LocalPlayer
if not player then
    print("[Init] LocalPlayer не готов — жду...")
    local t0 = tick()
    while not Players.LocalPlayer and (tick() - t0) < 30 do
        task.wait(0.1)
    end
    player = Players.LocalPlayer
    if not player then
        error("[Init] LocalPlayer не появился за 30с.")
    end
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

-- === МОНИТОР WAVEBAR ===
local WAVE_MONITOR_ENABLED = true
local WAVE_TARGET_STRING   = "City  ·  Wave 2/7"
local WAVE_FALLBACK_PARTS  = { "City", "Wave 2/7" }
local WAVE_CHECK_DELAY     = 0.5
local WAVE_RECHECK_DELAY   = 0.15
local WAVE_GONE_DELAY      = 2.0
local WAVE_LABEL_NIL_GRACE = 5.0
local REJOIN_RETRY_COOLDOWN = 5.0

-- === МОНИТОР NPC ===
local NPC_MONITOR_ENABLED = true
local NPC_CHECK_DELAY     = 0.5
local NPC_GONE_DELAY      = 10.0
local NPC_START_GRACE     = 15.0

-- === МОНИТОР TRAFFIC SWITCHES ===
local TRAFFIC_MONITOR_ENABLED = true
local TRAFFIC_STRING          = "Turn on the traffic switches"
local TRAFFIC_CHECK_DELAY     = 1.0
local TRAFFIC_COOLDOWN        = 5.0

-- === МОНИТОР КОЛИЧЕСТВА ИГРОКОВ ===
local PLAYER_COUNT_MONITOR_ENABLED = true
local PLAYER_COUNT_CHECK_DELAY     = 2.0
local MAX_PLAYERS_IN_DUNGEON       = 1

local LOAD_TIMEOUT       = 60
local LOAD_STARTUP_DELAY = 2.0

local RESTART_RESPAWN_TIMEOUT = 15.0
local RESTART_POST_WAIT       = 1.5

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
state.waveSeen       = state.waveSeen       or false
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

-- firesignal → если GuiButton; VirtualUser → всегда (фолбэк/страховка)
local function clickGuiButton(btn)
    if not btn then return false end

    local signaled = false
    if btn:IsA("GuiButton") and type(firesignal) == "function" then
        pcall(function() firesignal(btn.MouseButton1Click) end)
        pcall(function() firesignal(btn.Activated) end)
        signaled = true
    end

    local ok = pcall(function()
        local pos = btn.AbsolutePosition + btn.AbsoluteSize / 2
        VirtualUser:Button1Down(pos)
        task.wait(0.03)
        VirtualUser:Button1Up(pos)
    end)

    return ok or signaled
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
    if not hum then warn("[Walk] Humanoid не найден"); return false end
    print(("[Walk] Иду к %s"):format(tostring(targetPos)))
    hum:MoveTo(targetPos)
    local t0 = tick()
    local lastReissue = t0
    while tick() - t0 < timeout do
        char = player.Character
        if not char then break end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then task.wait(0.2); continue end
        local dist = (root.Position - targetPos).Magnitude
        if dist < 6 then
            print(("[Walk] Дошёл (%.1f studs)"):format(dist))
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
    local aa = pg:FindFirstChild("TopbarStandard", true)
    if aa then
        local auto = aa:FindFirstChild("AutoAttack", true)
        if auto then return auto:FindFirstChild("ClickRegion", true) end
    end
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
                        print("[Auto] AutoAttackState OFF — клик (firesignal + VirtualUser)")
                        clickGuiButton(btn)
                        lastClickAt = tick()
                        task.wait(0.3)
                        if makeAutoAttackStateVisible() then
                            print("[Auto] AutoAttackState.Visible = true")
                        end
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
--  ДАНЖ: RESET → TELEPORT в Animal Sim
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
        print("[Restart] Сброс персонажа")
        hum.Health = 0
        local t0 = tick()
        while player.Character == char and (tick() - t0) < RESTART_RESPAWN_TIMEOUT do
            task.wait(0.2)
        end
        task.wait(1)
    end

    print("[Restart] Телепорт в Animal Simulator")
    local ok = pcall(function()
        Teleport:TeleportAsync(ANIMAL_SIM_PLACE_ID, { player })
    end)
    if not ok then
        pcall(function() Teleport:Teleport(ANIMAL_SIM_PLACE_ID, player) end)
    end

    task.delay(15, function() state.rejoining = false end)
    return true
end

-- ============================================================
--  ДАНЖ: МОНИТОР WAVEBAR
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

local function textMatchesWaveTarget(text)
    if not text or text == "" then return false end
    if string.find(text, WAVE_TARGET_STRING, 1, true) then return true end
    for _, part in ipairs(WAVE_FALLBACK_PARTS) do
        if not string.find(text, part, 1, true) then return false end
    end
    return true
end

local function waveMonitor()
    local labelNil, waveGone, lastAttempt = 0, 0, 0
    while true do
        local sleepFor = WAVE_CHECK_DELAY
        if WAVE_MONITOR_ENABLED then
            local label = getWaveLabel()
            if not label then
                if labelNil == 0 then labelNil = tick() end
                if state.waveSeen then sleepFor = WAVE_RECHECK_DELAY end
                if state.waveSeen
                   and (tick() - labelNil) > WAVE_LABEL_NIL_GRACE
                   and not state.rejoining
                   and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                    lastAttempt = tick()
                    fullRestartCycle("Wave label пропал")
                end
            else
                labelNil = 0
                local text = ""
                pcall(function() text = label.Text or "" end)
                local hasWave = textMatchesWaveTarget(text)
                if hasWave then
                    if not state.waveSeen then
                        print(("[Wave] Цель найдена: %q"):format(text))
                    elseif waveGone ~= 0 then
                        print(("[Wave] Цель вернулась через %.2fс"):format(tick() - waveGone))
                    end
                    waveGone = 0
                    state.waveSeen = true
                elseif state.waveSeen then
                    sleepFor = WAVE_RECHECK_DELAY
                    if waveGone == 0 then
                        waveGone = tick()
                        print(("[Wave] Цель пропала (текст: %q) — проверка..."):format(text))
                    end
                    if tick() - waveGone >= WAVE_GONE_DELAY
                       and not state.rejoining
                       and (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                        lastAttempt = tick()
                        fullRestartCycle(("Wave не вернулся за %.1fс"):format(WAVE_GONE_DELAY))
                    end
                end
            end
        end
        task.wait(sleepFor)
    end
end

-- ============================================================
--  ДАНЖ: МОНИТОР NPC
-- ============================================================
local function npcMonitor()
    local startupStart = tick()
    local npcGone, lastAttempt = 0, 0
    local everSaw = false
    while true do
        if NPC_MONITOR_ENABLED then
            local npc = getNPC()
            if npc then
                if not everSaw then print("[NPC] NPC появился"); everSaw = true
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
                    if npcGone == 0 then npcGone = tick(); print("[NPC] NPC пропал — проверка...") end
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
--  ДАНЖ: МОНИТОР "Turn on the traffic switches"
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
            if string.find(d.Name, TRAFFIC_STRING, 1, true) then
                return d
            end
        end
    end
    return nil
end

local function trafficMonitor()
    local lastAttempt = 0
    while true do
        if TRAFFIC_MONITOR_ENABLED and not state.rejoining then
            if (tick() - lastAttempt) > TRAFFIC_COOLDOWN then
                local found = findTrafficText()
                if found then
                    print(("[Traffic] Нашёл '%s' в %s — рестарт")
                        :format(TRAFFIC_STRING, found:GetFullName()))
                    lastAttempt = tick()
                    fullRestartCycle("traffic switches")
                end
            end
        end
        task.wait(TRAFFIC_CHECK_DELAY)
    end
end

-- ============================================================
--  ДАНЖ: МОНИТОР КОЛИЧЕСТВА ИГРОКОВ
-- ============================================================
local function playerCountMonitor()
    local lastAttempt = 0
    while true do
        if PLAYER_COUNT_MONITOR_ENABLED and not state.rejoining then
            if (tick() - lastAttempt) > REJOIN_RETRY_COOLDOWN then
                local plrs = Players:GetPlayers()
                local count = #plrs
                if count > MAX_PLAYERS_IN_DUNGEON then
                    local names = {}
                    for _, p in ipairs(plrs) do
                        table.insert(names, p.Name)
                    end
                    print(("[Players] В данже %d игроков (%s) > %d — рестарт")
                        :format(count, table.concat(names, ", "), MAX_PLAYERS_IN_DUNGEON))
                    lastAttempt = tick()
                    fullRestartCycle(("В данже %d игроков"):format(count))
                end
            end
        end
        task.wait(PLAYER_COUNT_CHECK_DELAY)
    end
end

-- ============================================================
--  ANIMAL SIM: ХОДЬБА + START (1 КЛИК)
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
                if panel then startBtn = panel:WaitForChild("Start", 5) end
            end
        end

        if startBtn then
            print("[AnimalSim] Жму Start (firesignal + VirtualUser)")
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
        waitForFullLoad()
        if state.rejoining then
            print("[Load] Рестарт активен — пропуск")
            return
        end
        print("[Init] Запуск мониторов и ховера")
        task.spawn(waveMonitor)
        task.spawn(npcMonitor)
        task.spawn(trafficMonitor)
        task.spawn(playerCountMonitor)
        start()
    end)
end

getgenv().HoverToggle = {
    start = start,
    stop = stop,
    restart = fullRestartCycle,
    state = state,
    isAnimalSim = IS_ANIMAL_SIM,
    textMatchesWaveTarget = textMatchesWaveTarget,
    findTrafficText = findTrafficText,
}

if IS_ANIMAL_SIM then
    runAnimalSimMode()
else
    runDungeonMode()
end
