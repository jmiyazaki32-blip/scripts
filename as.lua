-- ============================================================
--  Hover ВЫШЕ модели (7 studs) + смотрит вниз + КЛИКАЕТ В ЦЕНТР
--  Держится за цель, пока модель СУЩЕСТВУЕТ (HP=0 не переключает).
--  Новая цель = та, у кого БОЛЬШЕ ВСЕГО HP.
--  НИЗКОЕ HP → телепорт к зелью → назад.
--  Pickup_Weapon → телепорт к оружию → назад, НЕЗАВИСИМО ОТ HP.
--  Fireball в бэкпаке → берёт в руки.
--  Ищет GUI-кнопку с текстом "Auto" и нажимает её РОВНО ОДИН РАЗ.
--  Toy пропал из WaveBar.TextLabel → перезаход + автозагрузка + АВТОСТАРТ.
--  K — вкл/выкл | J — ручной реджоин | R — сброс цели | N — сбросить Auto-клик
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

-- === FIREBALL / AUTO ===
local FIREBALL_ENABLED     = true
local FIREBALL_NAME        = "Fireball"
local FIREBALL_EQUIP_RETRY = 1.0
local AUTO_BUTTON_TEXT     = "Auto"      -- ищется в .Text кнопки (регистронезависимо)
local AUTO_SEARCH_DELAY    = 0.3         -- как часто искать кнопку, пока не найдём

-- === TOY-МОНИТОР ===
local TOY_MONITOR_ENABLED = true
local TOY_PLAYER_NAME     = "1thAprilJoke"
local TOY_STRING          = "Toy"
local TOY_CHECK_DELAY     = 0.5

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
        fireballThread = nil,
        renderConn     = nil,
        atPickup       = false,
        lastPotionTime = 0,
        lastWeaponTime = 0,
        rejoining      = false,
        toySeen        = false,
        fireballEquipped = false,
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
state.fireballEquipped = state.fireballEquipped or false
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
--  FIREBALL (экипировка)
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
--  AUTO-КНОПКА: поиск GUI с текстом "Auto" и клик по ней
-- ============================================================
local function getGuiRoots()
    local roots = {}
    local pg = player:FindFirstChild("PlayerGui")
    if pg then table.insert(roots, pg) end
    -- CoreGui (если экзекутор разрешает)
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then table.insert(roots, cg) end
    return roots
end

local function findAutoButton()
    local needle = string.lower(AUTO_BUTTON_TEXT)
    for _, root in ipairs(getGuiRoots()) do
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("GuiButton") and d.Visible then
                local txt = ""
                pcall(function() txt = d.Text or "" end)
                if string.find(string.lower(txt), needle, 1, true) then
                    return d
                end
            end
        end
    end
    return nil
end

local function clickGuiButton(btn)
    -- 1) VirtualUser по позиции (работает почти везде)
    local ok = pcall(function()
        local pos = btn.AbsolutePosition + btn.AbsoluteSize / 2
        VirtualUser:Button1Down(pos)
        task.wait(0.03)
        VirtualUser:Button1Up(pos)
    end)

    -- 2) firesignal
    if type(firesignal) == "function" then
        pcall(function() firesignal(btn.MouseButton1Click) end)
        pcall(function() firesignal(btn.Activated) end)
    end

    -- 3) getconnections
    if type(getconnections) == "function" then
        pcall(function()
            for _, c in ipairs(getconnections(btn.MouseButton1Click)) do c:Fire() end
        end)
        pcall(function()
            for _, c in ipairs(getconnections(btn.Activated)) do c:Fire() end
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

-- Fireball: (1) экипировка, (2) НАЙТИ Auto-кнопку и нажать ОДИН раз
local function fireballLoop()
    local nextEquipAttempt = 0
    local nextAutoSearch   = 0
    while state.enabled do
        if FIREBALL_ENABLED and not state.rejoining then

            -- Экипировка Fireball (не блокирует поиск Auto-кнопки)
            local char = player.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            if hum then
                local tool, equipped = findFireballTool()
                if tool and not equipped and tick() >= nextEquipAttempt then
                    nextEquipAttempt = tick() + FIREBALL_EQUIP_RETRY
                    print("[Fireball] Беру в руки:", tool.Name)
                    pcall(function() hum:EquipTool(tool) end)
                    if not state.fireballEquipped then
                        pcall(function() tool.Parent = char end)
                    end
                end
                state.fireballEquipped = tool and equipped or false
            end

            -- Auto-кнопка: ищем и кликаем РОВНО ОДИН РАЗ
            if not state.autoClicked and tick() >= nextAutoSearch then
                nextAutoSearch = tick() + AUTO_SEARCH_DELAY
                local btn = findAutoButton()
                if btn then
                    print("[Auto] Нашёл кнопку:", btn:GetFullName())
                    clickGuiButton(btn)
                    state.autoClicked = true
                    print("[Auto] Нажал. Повторно кликать не буду (сброс: клавиша N).")
                end
            end
        end
        task.wait(0.05)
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
    if state.fireballThread then task.cancel(state.fireballThread); state.fireballThread = nil end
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
    state.fireballThread = task.spawn(fireballLoop)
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

local function doRejoin(reason)
    if state.rejoining then return end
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
        if queued then print("[Rejoin] Автозагрузка поставлена в очередь.")
        else warn("[Rejoin] queue_on_teleport недоступен — скрипт НЕ загрузится сам.") end
    else
        warn("[Rejoin] LOADER_URL / LOADER_CODE не задан — скрипт НЕ загрузится сам.")
    end
    task.wait(0.5)
    local ok = pcall(function() Teleport:Teleport(game.PlaceId, player) end)
    if not ok then
        pcall(function() Teleport:TeleportToPlaceInstance(game.PlaceId, game.JobId, player) end)
    end
    task.delay(10, function() state.rejoining = false end)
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
    while true do
        if TOY_MONITOR_ENABLED and not state.rejoining then
            local label = getToyLabel()
            if label then
                local text = label.Text or ""
                if string.find(text, TOY_STRING, 1, true) then
                    state.toySeen = true
                elseif state.toySeen then
                    doRejoin("Toy пропал из WaveBar")
                    return
                end
            end
        end
        task.wait(TOY_CHECK_DELAY)
    end
end

-- ============================================================
--  КЛАВИШИ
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

getgenv().HoverToggle = { start = start, stop = stop, toggle = toggle, rejoin = doRejoin, state = state }

-- ============================================================
--  АВТОСТАРТ
-- ============================================================
task.spawn(toyMonitor)
start()
