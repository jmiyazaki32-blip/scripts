-- ============================================================
--  Детектор Toy: если пропадёт → перезаход + автозагрузка
-- ============================================================
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer

-- === ВАЖНО: сюда вставь URL скрипта для автозагрузки после реджоина ===
-- Например: "https://raw.githubusercontent.com/user/repo/main/script.lua"
local LOADER_URL = "https://raw.githubusercontent.com/jmiyazaki32-blip/scripts/refs/heads/main/as.lua"

-- Или можно указать полный код на Lua:
local LOADER_CODE = [[
-- код для автозагрузки (если URL не используется)
]]

-- ... rest of the previous script ...

-- === ДЕТЕКТОР TOY ===
local function getToyLabel()
    local p = Players:FindFirstChild("1thAprilJoke")
    if not p then return nil end
    local gui = p:FindFirstChild("PlayerGui")
    if not gui then return nil end
    local hud = gui:FindFirstChild("DungeonHUD")
    if not hud then return nil end
    local wb = hud:FindFirstChild("WaveBar")
    if not wb then return nil end
    return wb:FindFirstChild("TextLabel")
end

local function doRejoin()
    print("[Rejoin] Toy пропал — перезаходим...")
    
    local loaderStr
    if LOADER_URL ~= "" then
        loaderStr = string.format('loadstring(game:HttpGet("%s"))()', LOADER_URL)
    elseif LOADER_CODE ~= "" then
        loaderStr = LOADER_CODE
    else
        warn("[Rejoin] Не задан LOADER_URL / LOADER_CODE — скрипт не загрузится автоматически")
    end
    
    if loaderStr then
        if queue_on_teleport then
            queue_on_teleport(loaderStr)
        elseif syn and syn.queue_on_teleport then
            syn.queue_on_teleport(loaderStr)
        end
    end
    
    task.wait(0.5)
    -- телепорт в тот же сервер
    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
    end)
    if not ok then
        pcall(function()
            TeleportService:Teleport(game.PlaceId, player)
        end)
    end
end

-- Мониторинг TextLabel на "Toy"
local toyGone = false
local monitorThread = task.spawn(function()
    while true do
        if not toyGone then
            local label = getToyLabel()
            if label then
                local text = label.Text or ""
                -- Если в тексте есть "Toy" — всё ок, ждём
                -- Если "Toy" нет — реджоин
                if not string.find(text, "Toy") then
                    toyGone = true
                    doRejoin()
                    break
                end
            end
            -- если label ещё не существует — не считаем это как "пропал", ждём
        end
        task.wait(0.5)
    end
end)
