-- DECAY adaptation: исправлено отображение табличек игроков.
-- Табличка создаётся прямо на Head, перепривязывается после респавна,
-- имеет маленький размер и тонкую полоску HP.

local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TextService = game:GetService("TextService")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local hasDrawing = (type(Drawing) == "table" or type(Drawing) == "userdata") and pcall(function()
    local t = Drawing.new("Text")
    t:Remove()
end) or false

-- Очистка старых объектов ESP
if getgenv()._EspCache then
    for _, v in pairs(getgenv()._EspCache) do
        if v.NameBillboard then pcall(function() v.NameBillboard:Destroy() end) end
        if v.Highlight then pcall(function() v.Highlight:Destroy() end) end
    end
end
getgenv()._EspCache = {}
local espObjects = getgenv()._EspCache
local lootHighlights = {}

-- Настройки
local aimbotEnabled = false
local lockedAimTarget = nil
local aimButtonHeld = false -- удержание ПКМ на ПК
local mobileAimOptionEnabled = false
local mobileAimActive = false
local mobileAimHasBeenUsed = false
local isFriend, isTeammate
local mobileAimTarget = nil
local mobileAimGui = nil
local mobileAimButton = nil
local mobileFreecamOptionEnabled = false
local mobileFreecamGui = nil
local mobileFreecamButton = nil
local aimSmoothness = 1
local aimFov = 150
local espPlayers = true
local espHighlight = true
local espLoot = true
local lootMaxDistance = 200
local lootScanInterval = 5
local ignoreFriends = true
local ignoreTeam = true
local forceNoFog = true
local forceFullbright = true
local lockFov = true
local forcedFov = 70
local speedEnabled = false
local speedValue = 16
local noFallEnabled = false
local noFallMaxDownSpeed = 35

-- Постоянные компактные размеры таблички
local PLAYER_TAG_TEXT_SIZE = 9
local PLAYER_TAG_MIN_WIDTH = 64
local PLAYER_TAG_MAX_WIDTH = 160
local PLAYER_TAG_HEIGHT = 28
local PLAYER_TAG_HP_HEIGHT = 2

local ambientValue = 150
local lightingBrightness = 2

-- Прыжок
local infJumpEnabled = false
local jumpForce = 50

local thirdPersonEnabled = false
local tpDistance = 12.5

local freecamEnabled = false
local freecamSpeed = 100
local freecamSensitivity = 0.005
local freecamCFrame = nil
local freecamTouchDelta = Vector2.zero
local freecamMobileControls = nil

-- Фиксирует персонажа на месте, пока свободная камера активна.
-- Исходные параметры сохраняются и восстанавливаются при выключении Freecam.
local freecamSavedMovement = nil
local freecamFrozenCharacter = nil

local function freezeCharacterForFreecam()
    local character = LocalPlayer.Character
    if not character then return end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root then return end

    -- После респавна сохраняем состояние нового персонажа отдельно.
    if freecamFrozenCharacter ~= character then
        freecamFrozenCharacter = character
        freecamSavedMovement = {
            Character = character,
            Humanoid = humanoid,
            Root = root,
            WalkSpeed = humanoid.WalkSpeed,
            JumpPower = humanoid.JumpPower,
            JumpHeight = humanoid.JumpHeight,
            AutoRotate = humanoid.AutoRotate,
            RootAnchored = root.Anchored
        }
    end

    humanoid.WalkSpeed = 0
    humanoid.JumpPower = 0
    humanoid.JumpHeight = 0
    humanoid.AutoRotate = false
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.Anchored = true
end

local function restoreCharacterAfterFreecam()
    local saved = freecamSavedMovement
    if saved then
        local humanoid = saved.Humanoid
        local root = saved.Root

        if root and root.Parent then
            root.Anchored = saved.RootAnchored
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end

        if humanoid and humanoid.Parent then
            humanoid.WalkSpeed = saved.WalkSpeed
            humanoid.JumpPower = saved.JumpPower
            humanoid.JumpHeight = saved.JumpHeight
            humanoid.AutoRotate = saved.AutoRotate
        end
    end

    freecamSavedMovement = nil
    freecamFrozenCharacter = nil
end

-- ==================== TRIGGER BOT ====================
local triggerBotEnabled = false
local triggerBotWallCheck = true
local triggerBotCooldown = 0.15
local triggerBotAimTolerance = 0.995
local lastTriggerClick = 0

-- ==================== 🐝 ПЧЕЛА (ТОЛЬКО ЗВУК) ====================
local beeMusicEnabled = false
local beeSoundReady = false

local beeMusic = Instance.new("Sound")
beeMusic.Name = "BeeSongLoop"
beeMusic.Looped = true
beeMusic.Volume = 3
beeMusic.SoundId = "rbxassetid://1837879082"
beeMusic.Parent = SoundService

task.spawn(function()
    local rawAudioUrl = "https://www.myinstants.com/media/sounds/kto-pchelok-uvazhaet-kto-k-nim-ne-pristaet-pesnia.mp3"
    local audioFile = "bee_meme_song.mp3"

    if getcustomasset and writefile and isfile then
        local okAudio = pcall(function()
            if not isfile(audioFile) then
                writefile(audioFile, game:HttpGet(rawAudioUrl))
            end
            beeMusic.SoundId = getcustomasset(audioFile)
        end)
        if not okAudio then
            beeMusic.SoundId = "rbxassetid://1837879082"
        end
    end

    beeSoundReady = true
    if beeMusicEnabled then
        beeMusic.Looped = true
        beeMusic:Play()
    end
end)

-- ==================== ЛОКАЛЬНЫЙ ФОНК MUTILATOR ====================
-- MP3 загружается на клиент и воспроизводится локально через SoundService.
-- Другим игрокам этот звук не реплицируется.
local fonkMusicEnabled = false
local fonkSoundReady = false
local previousFonkMusic = SoundService:FindFirstChild("DecayMutilatorFonk")
if previousFonkMusic then
    previousFonkMusic:Destroy()
end

local fonkMusic = Instance.new("Sound")
fonkMusic.Name = "DecayMutilatorFonk"
fonkMusic.Looped = true
fonkMusic.Volume = 2
fonkMusic.Parent = SoundService

task.spawn(function()
    local rawFonkUrl = "https://nmuz.net/load/35e7d20a1c23c16c.mp3"
    local audioFile = "decay_mutilator_slowed.mp3"

    if type(getcustomasset) ~= "function" or type(writefile) ~= "function" or type(isfile) ~= "function" then
        warn("[DECAY] Этот executor не поддерживает загрузку MP3 через getcustomasset/writefile/isfile.")
        return
    end

    local ok, result = pcall(function()
        -- Берём актуальный MP3 по прямой ссылке и сохраняем в папке executor-а.
        local audioData = game:HttpGet(rawFonkUrl)
        assert(type(audioData) == "string" and #audioData > 1000, "Сервер не вернул MP3-файл")
        assert(not string.find(string.lower(string.sub(audioData, 1, 200)), "<html", 1, true), "Вместо MP3 пришла HTML-страница")
        writefile(audioFile, audioData)
        return getcustomasset(audioFile)
    end)

    if ok and type(result) == "string" and result ~= "" then
        fonkMusic.SoundId = result
        fonkSoundReady = true
        if fonkMusicEnabled then
            fonkMusic.Looped = true
            fonkMusic:Play()
        end
    else
        warn("[DECAY] Не удалось загрузить MUTILATOR MP3: " .. tostring(result))
    end
end)

-- ==================== ЛОКАЛЬНЫЙ ЗВУК РЯДОМ ПРИ СМЕРТИ ИГРОКА ====================
-- Звук создаётся в SoundService на клиенте: другие игроки его не слышат.
local nearbyDeathSoundEnabled = true
local nearbyDeathSoundRadius = 500 -- Roblox studs
local nearbyDeathSoundReady = false

-- Удаляем звук от предыдущего запуска скрипта, если он остался.
local previousNearbyDeathSound = SoundService:FindFirstChild("DecayNearbyPlayerDeathSound")
if previousNearbyDeathSound then
    previousNearbyDeathSound:Destroy()
end

local nearbyDeathSound = Instance.new("Sound")
nearbyDeathSound.Name = "DecayNearbyPlayerDeathSound"
nearbyDeathSound.Looped = false
nearbyDeathSound.Volume = 2
nearbyDeathSound.Parent = SoundService

task.spawn(function()
    local rawAudioUrl = "https://www.myinstants.com/media/sounds/na-koleni-na-koleni.mp3"
    local audioFile = "decay_nearby_death_na_koleni.mp3"

    if not (getcustomasset and writefile and isfile) then
        warn("[DECAY] Для локального MP3 нужны getcustomasset, writefile и isfile.")
        return
    end

    local okAudio, err = pcall(function()
        if not isfile(audioFile) then
            local audioData = game:HttpGet(rawAudioUrl)
            assert(type(audioData) == "string" and #audioData > 1000, "MP3 download returned no audio data")
            writefile(audioFile, audioData)
        end
        nearbyDeathSound.SoundId = getcustomasset(audioFile)
        nearbyDeathSoundReady = true
    end)

    if not okAudio then
        warn("[DECAY] Не удалось загрузить звук смерти: " .. tostring(err))
    end
end)

-- ==================== ОКНО RAYFIELD ====================
local Window = Rayfield:CreateWindow({
    Name = "free decay",
    Icon = 0,
    LoadingTitle = "Загрузка...",
    LoadingSubtitle = "by bytetixi.lua",
    ShowText = "free decay",
    Theme = "Ocean",
    ConfigurationSaving = { Enabled = false }
})

local startupSound = Instance.new("Sound")
startupSound.Name = "DecayWindowsStartup"
startupSound.SoundId = "rbxassetid://80994273424452"
startupSound.Volume = 0.55
startupSound.Looped = false
startupSound.Parent = SoundService

task.spawn(function()
    pcall(function() startupSound:Play() end)
    task.delay(12, function()
        if startupSound and startupSound.Parent then
            startupSound:Destroy()
        end
    end)
end)

-- ==================== ВКЛАДКИ ====================
local TabAim = Window:CreateTab("Aimbot", 4483362458)
TabAim:CreateToggle({Name = "Включить Aimbot (ПКМ)", CurrentValue = false, Flag = "AimToggle", Callback = function(v)
    aimbotEnabled = v
    if not v then
        aimButtonHeld = false
        lockedAimTarget = nil
    end
end})
TabAim:CreateToggle({Name = "Добавить мобильную Aim-кнопку", CurrentValue = false, Flag = "MobileAimButton", Callback = function(v)
    mobileAimOptionEnabled = v
    mobileAimActive = false
    mobileAimHasBeenUsed = false
    mobileAimTarget = nil

    if mobileAimGui then
        pcall(function() mobileAimGui:Destroy() end)
        mobileAimGui = nil
        mobileAimButton = nil
    end

    local currentPlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not currentPlayerGui then
        currentPlayerGui = LocalPlayer:WaitForChild("PlayerGui", 5)
    end

    if v and currentPlayerGui then
        local oldGui = currentPlayerGui:FindFirstChild("DECAY_MobileAim")
        if oldGui then
            oldGui:Destroy()
        end

        -- Не используем TouchEnabled как условие: некоторые executor-ы
        -- на телефонах возвращают false, и кнопка не создаётся.
        local gui = Instance.new("ScreenGui")
        gui.Name = "DECAY_MobileAim"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 10000
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.Enabled = true
        gui.Parent = currentPlayerGui

        local button = Instance.new("TextButton")
        button.Name = "AimButton"
        button.Size = UDim2.fromOffset(58, 58)
        button.AnchorPoint = Vector2.new(1, 1)
        button.Position = UDim2.new(1, -22, 1, -155)
        button.BackgroundColor3 = Color3.fromRGB(190, 55, 55)
        button.BackgroundTransparency = 0.12
        button.BorderSizePixel = 0
        button.Text = "AIM"
        button.TextColor3 = Color3.fromRGB(255, 255, 255)
        button.TextSize = 15
        button.Font = Enum.Font.GothamBold
        button.AutoButtonColor = true
        button.Active = true
        button.Selectable = true
        button.Visible = true
        button.ZIndex = 10001
        button.Parent = gui

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = button

        local stroke = Instance.new("UIStroke")
        stroke.Thickness = 2
        stroke.Transparency = 0.08
        stroke.Color = Color3.fromRGB(235, 235, 235)
        stroke.Parent = button

        local function refreshMobileAimButton()
            if not button or not button.Parent then return end
            if mobileAimActive then
                button.BackgroundColor3 = Color3.fromRGB(45, 170, 85)
            elseif mobileAimHasBeenUsed then
                button.BackgroundColor3 = Color3.fromRGB(190, 55, 55)
            else
                button.BackgroundColor3 = Color3.fromRGB(190, 55, 55)
            end
        end

        button.Activated:Connect(function()
            if not mobileAimOptionEnabled or freecamEnabled then
                return
            end

            if mobileAimActive then
                mobileAimActive = false
                mobileAimTarget = nil
                mobileAimHasBeenUsed = true
                refreshMobileAimButton()
                return
            end

            mobileAimHasBeenUsed = true
            local currentCamera = workspace.CurrentCamera
            if not currentCamera then
                refreshMobileAimButton()
                return
            end

            -- Захват игрока, ближайшего к центру экрана.
            local center = Vector2.new(currentCamera.ViewportSize.X / 2, currentCamera.ViewportSize.Y / 2)
            local bestDistance = aimFov
            local selectedTarget = nil

            for _, candidate in ipairs(Players:GetPlayers()) do
                if candidate ~= LocalPlayer and candidate.Character then
                    local head = candidate.Character:FindFirstChild("Head")
                    local hum = candidate.Character:FindFirstChildOfClass("Humanoid")
                    if head and hum and hum.Health > 0
                        and not (ignoreFriends and isFriend(candidate))
                        and not (ignoreTeam and isTeammate(candidate)) then
                        local point, onScreen = currentCamera:WorldToViewportPoint(head.Position)
                        if onScreen and point.Z > 0 then
                            local distance = (Vector2.new(point.X, point.Y) - center).Magnitude
                            if distance < bestDistance then
                                bestDistance = distance
                                selectedTarget = candidate
                            end
                        end
                    end
                end
            end

            mobileAimTarget = selectedTarget
            mobileAimActive = selectedTarget ~= nil
            refreshMobileAimButton()
        end)

        mobileAimGui = gui
        mobileAimButton = button
        refreshMobileAimButton()
    end
end})

TabAim:CreateToggle({Name = "Игнорировать Друзей", CurrentValue = true, Flag = "IgnoreFriends", Callback = function(v)
    ignoreFriends = v
end})
TabAim:CreateSlider({Name = "Плавность", Range = {1, 20}, Increment = 1, Suffix = "", CurrentValue = 1, Flag = "AimSmooth", Callback = function(v)
    aimSmoothness = v
end})
TabAim:CreateSlider({Name = "Размер FOV", Range = {50, 600}, Increment = 10, Suffix = " studs", CurrentValue = 150, Flag = "AimFOV", Callback = function(v)
    aimFov = v
end})

TabAim:CreateToggle({Name = "Trigger Bot (авто-ЛКМ)", CurrentValue = false, Flag = "TriggerToggle", Callback = function(v)
    triggerBotEnabled = v
    if not v then lastTriggerClick = 0 end
end})
TabAim:CreateToggle({Name = "Wall Check (стены)", CurrentValue = true, Flag = "TriggerWall", Callback = function(v)
    triggerBotWallCheck = v
end})
TabAim:CreateSlider({Name = "Кулдаун выстрела", Range = {30, 500}, Increment = 10, Suffix = "ms", CurrentValue = 150, Flag = "TriggerCooldown", Callback = function(v)
    triggerBotCooldown = v / 1000
end})
TabAim:CreateSlider({Name = "Точность наведения", Range = {95, 100}, Increment = 1, Suffix = "%", CurrentValue = 99, Flag = "TriggerTolerance", Callback = function(v)
    triggerBotAimTolerance = 1 - (100 - v) / 100
end})

local TabEsp = Window:CreateTab("ESP & Visuals", 4483362458)
TabEsp:CreateToggle({Name = "ESP Игроков", CurrentValue = true, Flag = "EspPlr", Callback = function(v)
    espPlayers = v
    if not v then
        for _, d in pairs(espObjects) do
            if d.NameBillboard then d.NameBillboard.Enabled = false end
            if d.Highlight then d.Highlight.Enabled = false end
        end
    end
end})
TabEsp:CreateToggle({Name = "3D-Обводка (Без лимита)", CurrentValue = true, Flag = "EspHighlight", Callback = function(v)
    espHighlight = v
end})
-- Ползунок размера плашек удалён: размер всегда компактный автоматически.
TabEsp:CreateToggle({Name = "ESP Лута DECAY", CurrentValue = true, Flag = "EspLoot", Callback = function(v)
    espLoot = v
end})
TabEsp:CreateSlider({Name = "Дистанция ESP шкафов", Range = {50, 200}, Increment = 10, Suffix = " studs", CurrentValue = 200, Flag = "LootDistance", Callback = function(v)
    lootMaxDistance = v
end})
-- Проверка инвентаря отключена: над игроком показываются только имя, HP и дистанция.
TabEsp:CreateToggle({Name = "Убрать Туман", CurrentValue = true, Flag = "ForceNoFog", Callback = function(v)
    forceNoFog = v
end})

TabEsp:CreateToggle({Name = "Fullbright (Свет)", CurrentValue = true, Flag = "ForceFullbright", Callback = function(v)
    forceFullbright = v
    if not v then
        Lighting.Ambient = Color3.fromRGB(0, 0, 0)
        Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
        Lighting.Brightness = 2
        Lighting.GlobalShadows = true
    end
end})
TabEsp:CreateSlider({Name = "Освещение", Range = {50, 255}, Increment = 5, Suffix = "", CurrentValue = 150, Flag = "AmbientValue", Callback = function(v)
    ambientValue = v
end})
TabEsp:CreateSlider({Name = "Яркость", Range = {1, 5}, Increment = 0.1, Suffix = "", CurrentValue = 2, Flag = "BrightnessValue", Callback = function(v)
    lightingBrightness = v
end})
TabEsp:CreateSlider({Name = "Зум (FOV)", Range = {70, 120}, Increment = 1, Suffix = "°", CurrentValue = 70, Flag = "CamFOV", Callback = function(v)
    forcedFov = v
    if lockFov then Camera.FieldOfView = v end
end})
TabEsp:CreateToggle({Name = "Блокировать сброс FOV", CurrentValue = true, Flag = "LockFov", Callback = function(v)
    lockFov = v
end})

local TabMove = Window:CreateTab("Движение", 4483362458)
TabMove:CreateSlider({Name = "Скорость", Range = {16, 200}, Increment = 1, Suffix = " studs/s", CurrentValue = 16, Flag = "SpeedValue", Callback = function(v)
    speedValue = v
end})
TabMove:CreateToggle({Name = "Включить скорость", CurrentValue = false, Flag = "SpeedToggle", Callback = function(v)
    speedEnabled = v
end})
TabMove:CreateToggle({Name = "NoFall", CurrentValue = false, Flag = "NoFallToggle", Callback = function(v)
    noFallEnabled = v
end})
TabMove:CreateToggle({Name = "Бесконечный прыжок", CurrentValue = false, Flag = "InfJumpToggle", Callback = function(v)
    infJumpEnabled = v
end})
TabMove:CreateSlider({Name = "Сила подъема", Range = {10, 200}, Increment = 5, Suffix = "", CurrentValue = 50, Flag = "JumpForce", Callback = function(v)
    jumpForce = v
end})

local TabCam = Window:CreateTab("Камера", 4483362458)
local thirdPersonToggle
thirdPersonToggle = TabCam:CreateToggle({Name = "Третье лицо (V)", CurrentValue = false, Flag = "ThirdPersonToggle", Callback = function(v)
    thirdPersonEnabled = v
    if not freecamEnabled then
        LocalPlayer.CameraMode = Enum.CameraMode.Classic
        if v then
            LocalPlayer.CameraMinZoomDistance = tpDistance
            LocalPlayer.CameraMaxZoomDistance = tpDistance
        else
            LocalPlayer.CameraMinZoomDistance = 0.5
            LocalPlayer.CameraMaxZoomDistance = 128
        end
    end
end})
TabCam:CreateSlider({Name = "Дистанция 3-го лица", Range = {5, 25}, Increment = 0.5, Suffix = " studs", CurrentValue = 12.5, Flag = "ThirdPersonZoom", Callback = function(v)
    tpDistance = v
    if thirdPersonEnabled and not freecamEnabled then
        LocalPlayer.CameraMinZoomDistance = v
        LocalPlayer.CameraMaxZoomDistance = v
    end
end})

local freecamToggle
freecamToggle = TabCam:CreateToggle({Name = "Freecam / Камера (B)", CurrentValue = false, Flag = "FreecamToggle", Callback = function(v)
    freecamEnabled = v
    if freecamEnabled then
        freecamCFrame = Camera.CFrame
        freezeCharacterForFreecam()
        if not freecamMobileControls then
            pcall(function()
                local playerScripts = LocalPlayer:WaitForChild("PlayerScripts", 5)
                local moduleScript = playerScripts and playerScripts:WaitForChild("PlayerModule", 5)
                if moduleScript then
                    local playerModule = require(moduleScript)
                    freecamMobileControls = playerModule:GetControls()
                end
            end)
        end
    else
        restoreCharacterAfterFreecam()
        Camera.CameraType = Enum.CameraType.Custom
        local char = LocalPlayer.Character
        if char then Camera.CameraSubject = char:FindFirstChildOfClass("Humanoid") end
        if thirdPersonEnabled then
            LocalPlayer.CameraMode = Enum.CameraMode.Classic
            LocalPlayer.CameraMinZoomDistance = tpDistance
            LocalPlayer.CameraMaxZoomDistance = tpDistance
        end
    end
end})
-- Мобильная кнопка Freecam включается отдельной настройкой, как Aim-кнопка.
local function setMobileFreecamButtonEnabled(enabled)
    mobileFreecamOptionEnabled = enabled

    if mobileFreecamGui then
        pcall(function() mobileFreecamGui:Destroy() end)
        mobileFreecamGui = nil
        mobileFreecamButton = nil
    end

    if not enabled then return end

    local currentPlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        or LocalPlayer:WaitForChild("PlayerGui", 5)
    if not currentPlayerGui then return end

    local oldGui = currentPlayerGui:FindFirstChild("DECAY_FreecamButton")
    if oldGui then oldGui:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "DECAY_FreecamButton"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 10001
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = currentPlayerGui

    local button = Instance.new("TextButton")
    button.Name = "FreecamButton"
    button.Size = UDim2.fromOffset(58, 58)
    button.AnchorPoint = Vector2.new(1, 1)
    button.Position = UDim2.new(1, -22, 1, -230)
    button.BackgroundColor3 = Color3.fromRGB(35, 105, 145)
    button.BackgroundTransparency = 0.12
    button.BorderSizePixel = 0
    button.Text = "FREECAM"
    button.TextColor3 = Color3.new(1, 1, 1)
    button.TextScaled = true
    button.Font = Enum.Font.GothamBold
    button.AutoButtonColor = true
    button.Active = true
    button.Selectable = true
    button.ZIndex = 10002
    button.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = button

    button.Activated:Connect(function()
        if freecamToggle then
            freecamToggle:Set(not freecamEnabled)
        end
    end)

    RunService.RenderStepped:Connect(function()
        if button.Parent then
            button.BackgroundColor3 = freecamEnabled
                and Color3.fromRGB(35, 165, 105)
                or Color3.fromRGB(35, 105, 145)
        end
    end)

    mobileFreecamGui = gui
    mobileFreecamButton = button
end

TabCam:CreateToggle({Name = "Добавить мобильную Freecam-кнопку", CurrentValue = false, Flag = "MobileFreecamButton", Callback = function(v)
    setMobileFreecamButtonEnabled(v)
end})

TabCam:CreateSlider({Name = "Скорость полета", Range = {10, 300}, Increment = 5, Suffix = "", CurrentValue = 100, Flag = "FreecamSpeed", Callback = function(v)
    freecamSpeed = v
end})

-- ==================== ВКЛАДКА ПЧЕЛА ====================
local TabBee = Window:CreateTab("🐝 Пчела", 4483362458)
TabBee:CreateLabel("КТО ПЧЁЛОК УВАЖАЕТ 😎🐝")
TabBee:CreateLabel("Кто к ним не пристаёт...")
TabBee:CreateToggle({Name = "🐝 Включить песню БЕЗ КОНЦА", CurrentValue = false, Flag = "BeeMusicToggle", Callback = function(v)
    beeMusicEnabled = v
    if v then
        beeMusic.Looped = true
        if beeSoundReady then beeMusic:Play() end
    else
        beeMusic:Stop()
        beeMusic.TimePosition = 0
    end
end})
TabBee:CreateSlider({Name = "Громкость песни", Range = {0, 5}, Increment = 0.1, Suffix = "", CurrentValue = 3, Flag = "BeeVol", Callback = function(v)
    beeMusic.Volume = v
end})
TabBee:CreateToggle({Name = "☠️ Фонк MUTILATOR — бесконечно", CurrentValue = false, Flag = "FonkMusicToggle", Callback = function(v)
    fonkMusicEnabled = v
    if v then
        fonkMusic.Looped = true
        if fonkSoundReady then
            fonkMusic:Play()
        else
            pcall(function()
                Rayfield:Notify({Title = "DECAY", Content = "Не удалось загрузить MP3. Проверь поддержку HttpGet/writefile/getcustomasset и доступность ссылки.", Duration = 6})
            end)
        end
    else
        fonkMusic:Stop()
        fonkMusic.TimePosition = 0
    end
end})
TabBee:CreateSlider({Name = "Громкость фонка", Range = {0, 5}, Increment = 0.1, Suffix = "", CurrentValue = 2, Flag = "FonkMusicVolume", Callback = function(v)
    fonkMusic.Volume = v
end})
TabBee:CreateLabel("MUTILATOR MP3 | повтор без конца | звук только тебе")
TabBee:CreateToggle({Name = "Звук при смерти игрока рядом (до 500 м)", CurrentValue = true, Flag = "NearbyDeathSoundToggle", Callback = function(v)
    nearbyDeathSoundEnabled = v
end})
TabBee:CreateSlider({Name = "Громкость звука смерти", Range = {0, 5}, Increment = 0.1, Suffix = "", CurrentValue = 2, Flag = "NearbyDeathSoundVolume", Callback = function(v)
    nearbyDeathSound.Volume = v
end})

-- Фонк загружается по прямой MP3-ссылке и воспроизводится локально через SoundService;
-- браузер и Apple Music не открываются.

-- ==================== ВИЗУАЛ ====================
task.spawn(function()
    while task.wait(0.1) do
        if forceNoFog then
            Lighting.FogEnd = 1000000
            Lighting.FogStart = 0
            for _, effect in ipairs(Lighting:GetChildren()) do
                if effect:IsA("Atmosphere") then
                    effect.Density = 0
                    effect.Haze = 0
                    effect.Glare = 0
                end
            end
        end
        if forceFullbright then
            local c = Color3.fromRGB(ambientValue, ambientValue, ambientValue)
            Lighting.Ambient = c
            Lighting.OutdoorAmbient = c
            Lighting.Brightness = lightingBrightness
            Lighting.GlobalShadows = false
        end
    end
end)

-- ==================== ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ====================
isFriend = function(player)
    if not player or player == LocalPlayer then return false end
    local success, result = pcall(function()
        return LocalPlayer:IsFriendsWith(player.UserId)
    end)
    return success and result
end

isTeammate = function(player)
    if not player or player == LocalPlayer then return false end
    return player.Team ~= nil and LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team
end

-- Следим за смертью других игроков. Проверяется расстояние в момент смерти.
-- Все соединения предыдущего запуска отключаются, чтобы звук не дублировался.
local deathWatchConnections = {}
if getgenv()._DecayDeathWatchConnections then
    for _, connection in ipairs(getgenv()._DecayDeathWatchConnections) do
        pcall(function() connection:Disconnect() end)
    end
end
getgenv()._DecayDeathWatchConnections = deathWatchConnections

local watchedDeathHumanoids = setmetatable({}, {__mode = "k"})

local function getCharacterRoot(character)
    if not character then return nil end
    return character:FindFirstChild("HumanoidRootPart")
        or character:FindFirstChild("Head")
        or character.PrimaryPart
end

local function watchPlayerCharacterDeath(player, character)
    if not player or player == LocalPlayer or not character then return end

    task.spawn(function()
        local humanoid = character:FindFirstChildOfClass("Humanoid")
            or character:WaitForChild("Humanoid", 10)
        if not humanoid or watchedDeathHumanoids[humanoid] then return end
        watchedDeathHumanoids[humanoid] = true

        local connection = humanoid.Died:Connect(function()
            if not nearbyDeathSoundEnabled or not nearbyDeathSoundReady then return end

            local deadRoot = getCharacterRoot(character)
            local myCharacter = LocalPlayer.Character
            local myRoot = getCharacterRoot(myCharacter)
            if not deadRoot or not myRoot then return end

            local distance = (deadRoot.Position - myRoot.Position).Magnitude
            if distance <= nearbyDeathSoundRadius then
                pcall(function()
                    nearbyDeathSound:Stop()
                    nearbyDeathSound.TimePosition = 0
                    nearbyDeathSound:Play()
                end)
            end
        end)
        table.insert(deathWatchConnections, connection)
    end)
end

local function watchPlayerDeath(player)
    if not player or player == LocalPlayer then return end

    if player.Character then
        watchPlayerCharacterDeath(player, player.Character)
    end

    local connection = player.CharacterAdded:Connect(function(character)
        watchPlayerCharacterDeath(player, character)
    end)
    table.insert(deathWatchConnections, connection)
end

for _, player in ipairs(Players:GetPlayers()) do
    watchPlayerDeath(player)
end

table.insert(deathWatchConnections, Players.PlayerAdded:Connect(watchPlayerDeath))

-- Создаёт табличку прямо на Head. Так она гарантированно привязана
-- к голове персонажа и может быть пересоздана при смене персонажа.
local function createPlayerNameplate(anchor, esp)
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "DecayPlayerTag"
    billboard.Adornee = anchor
    billboard.StudsOffset = anchor.Name == "Head" and Vector3.new(0, 1.45, 0) or Vector3.new(0, 3.1, 0)
    billboard.AlwaysOnTop = true
    billboard.LightInfluence = 0
    billboard.MaxDistance = 0
    billboard.Size = UDim2.fromOffset(PLAYER_TAG_MIN_WIDTH, PLAYER_TAG_HEIGHT)
    billboard.Enabled = true
    -- BillboardGui lives in the local PlayerGui and points at the other player's part.
    billboard.Parent = PlayerGui

    local frame = Instance.new("Frame")
    frame.Name = "TagBackground"
    frame.BackgroundColor3 = Color3.fromRGB(15, 20, 25)
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    frame.Size = UDim2.fromScale(1, 1)
    frame.Visible = true
    frame.Parent = billboard

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "PlayerName"
    nameLabel.BackgroundTransparency = 1
    nameLabel.Size = UDim2.new(1, -6, 0, 12)
    nameLabel.Position = UDim2.fromOffset(3, 1)
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextSize = PLAYER_TAG_TEXT_SIZE
    nameLabel.TextXAlignment = Enum.TextXAlignment.Center
    nameLabel.TextYAlignment = Enum.TextYAlignment.Center
    nameLabel.TextWrapped = false
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
    nameLabel.TextStrokeTransparency = 0
    nameLabel.TextColor3 = Color3.new(1, 1, 1)
    nameLabel.Visible = true
    nameLabel.ZIndex = 2
    nameLabel.Parent = frame

    local statsLabel = Instance.new("TextLabel")
    statsLabel.Name = "PlayerStats"
    statsLabel.BackgroundTransparency = 1
    statsLabel.Size = UDim2.new(1, -6, 0, 11)
    statsLabel.Position = UDim2.fromOffset(3, 13)
    statsLabel.Font = Enum.Font.Gotham
    statsLabel.TextSize = 8
    statsLabel.TextXAlignment = Enum.TextXAlignment.Center
    statsLabel.TextYAlignment = Enum.TextYAlignment.Center
    statsLabel.TextWrapped = false
    statsLabel.TextTruncate = Enum.TextTruncate.AtEnd
    statsLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
    statsLabel.TextStrokeTransparency = 0.15
    statsLabel.TextColor3 = Color3.fromRGB(230, 230, 230)
    statsLabel.Visible = true
    statsLabel.ZIndex = 2
    statsLabel.Parent = frame

    local hpBg = Instance.new("Frame")
    hpBg.Name = "HealthBackground"
    hpBg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    hpBg.BorderSizePixel = 0
    hpBg.Size = UDim2.new(1, 0, 0, PLAYER_TAG_HP_HEIGHT)
    hpBg.Position = UDim2.new(0, 0, 1, -PLAYER_TAG_HP_HEIGHT)
    hpBg.ZIndex = 3
    hpBg.Parent = frame

    local hpFill = Instance.new("Frame")
    hpFill.Name = "HealthFill"
    hpFill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
    hpFill.BorderSizePixel = 0
    hpFill.Size = UDim2.fromScale(1, 1)
    hpFill.ZIndex = 4
    hpFill.Parent = hpBg

    esp.NameBillboard = billboard
    esp.NameLabel = nameLabel
    esp.StatsLabel = statsLabel
    esp.HpBg = hpBg
    esp.HpFill = hpFill
end

local function fireClick()
    local cx = math.floor(Camera.ViewportSize.X / 2)
    local cy = math.floor(Camera.ViewportSize.Y / 2)
    local ok = pcall(function()
        VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 0)
    end)
    if ok then
        task.delay(0.02, function()
            pcall(function()
                VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 0)
            end)
        end)
        return
    end
    if mouse1press and mouse1release then
        pcall(mouse1press)
        task.delay(0.02, function() pcall(mouse1release) end)
        return
    end
    if mouse1click then pcall(mouse1click) end
end

local function hasWallClear(targetModel, targetPos)
    if not targetPos or not Camera then return true end
    local ignore = {LocalPlayer.Character, targetModel}
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = ignore
    rayParams.IgnoreWater = true
    local origin = Camera.CFrame.Position
    local ok, result = pcall(function()
        return workspace:Raycast(origin, targetPos - origin, rayParams)
    end)
    return not ok or result == nil
end

local FovCircle = nil
if hasDrawing then
    local ok, circle = pcall(function() return Drawing.new("Circle") end)
    if ok then
        FovCircle = circle
        FovCircle.Visible = false
        FovCircle.Radius = aimFov
        FovCircle.Color = Color3.fromRGB(255, 255, 255)
        FovCircle.Thickness = 1.5
        FovCircle.Filled = false
        FovCircle.Transparency = 0.8
    end
end

Camera:GetPropertyChangedSignal("FieldOfView"):Connect(function()
    if lockFov and not freecamEnabled then
        Camera.FieldOfView = forcedFov
    end
end)
LocalPlayer:GetPropertyChangedSignal("CameraMode"):Connect(function()
    if thirdPersonEnabled and not freecamEnabled then
        LocalPlayer.CameraMode = Enum.CameraMode.Classic
    end
end)

-- На телефоне свайп справа вращает свободную камеру; левая зона остаётся джойстику Roblox.
UserInputService.InputChanged:Connect(function(input, processed)
    if freecamEnabled and input.UserInputType == Enum.UserInputType.Touch then
        local viewport = Camera.ViewportSize
        if input.Position.X >= viewport.X * 0.45 then
            freecamTouchDelta += Vector2.new(input.Delta.X, input.Delta.Y)
        end
    end
end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if input.KeyCode == Enum.KeyCode.V and thirdPersonToggle then
            thirdPersonToggle:Set(not thirdPersonEnabled)
        end
        if input.KeyCode == Enum.KeyCode.B and freecamToggle then
            freecamToggle:Set(not freecamEnabled)
        end
    end
end)

UserInputService.JumpRequest:Connect(function()
    if not infJumpEnabled or freecamEnabled then return end
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if humanoid and humanoid.Health > 0 then
        humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        if root then
            root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, jumpForce, root.AssemblyLinearVelocity.Z)
        end
    end
end)

-- ==================== ГЛАВНЫЙ ЦИКЛ ====================
RunService.RenderStepped:Connect(function(dt)
    if speedEnabled and not freecamEnabled then
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum and hum.WalkSpeed ~= speedValue then
            hum.WalkSpeed = speedValue
        end
    end

    if noFallEnabled and not freecamEnabled then
        local character = LocalPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if humanoid and root and humanoid.Health > 0 and humanoid.FloorMaterial == Enum.Material.Air then
            local velocity = root.AssemblyLinearVelocity
            if velocity.Y < -noFallMaxDownSpeed then
                root.AssemblyLinearVelocity = Vector3.new(velocity.X, -noFallMaxDownSpeed, velocity.Z)
            end
        end
    end

    if freecamEnabled then
        -- Повторная фиксация нужна, если во время Freecam персонаж респавнится.
        freezeCharacterForFreecam()
        Camera.CameraType = Enum.CameraType.Scriptable
        Camera.CameraSubject = nil
        local mouseDelta = UserInputService:GetMouseDelta()
        local touchDelta = freecamTouchDelta
        freecamTouchDelta = Vector2.zero
        local lookDelta = mouseDelta + touchDelta
        if lookDelta.Magnitude > 0 then
            freecamCFrame = freecamCFrame
                * CFrame.Angles(0, -lookDelta.X * freecamSensitivity, 0)
                * CFrame.Angles(-lookDelta.Y * freecamSensitivity, 0, 0)
        end
        local moveDir = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += freecamCFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= freecamCFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= freecamCFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += freecamCFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir += Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir -= Vector3.yAxis end

        -- Берём направление стандартного мобильного джойстика через Humanoid.MoveDirection.
        -- Персонаж остаётся зафиксированным, а его ввод управляет только свободной камерой.
        -- Читаем ввод штатного экранного джойстика Roblox даже при
        -- зафиксированном персонаже: Humanoid.MoveDirection здесь всегда пустой.
        if freecamMobileControls then
            local moveOk, moveVector = pcall(function()
                return freecamMobileControls:GetMoveVector()
            end)
            if moveOk and typeof(moveVector) == "Vector3" and moveVector.Magnitude > 0 then
                moveDir += freecamCFrame.RightVector * moveVector.X
                moveDir += freecamCFrame.LookVector * (-moveVector.Z)
            end
        end

        if moveDir.Magnitude > 0 then
            freecamCFrame = freecamCFrame + moveDir.Unit * dt * freecamSpeed
        end
        Camera.CFrame = freecamCFrame
    elseif thirdPersonEnabled then
        LocalPlayer.CameraMode = Enum.CameraMode.Classic
        LocalPlayer.CameraMaxZoomDistance = tpDistance
        LocalPlayer.CameraMinZoomDistance = tpDistance
    end
end)

-- ПК: фиксация цели на время удержания ПКМ. Мобильная Aim работает отдельно.
UserInputService.InputBegan:Connect(function(input, processed)
    if processed or input.UserInputType ~= Enum.UserInputType.MouseButton2 or not aimbotEnabled or freecamEnabled then
        return
    end
    aimButtonHeld = true
    lockedAimTarget = nil
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local bestDistance = aimFov
    for _, candidate in ipairs(Players:GetPlayers()) do
        if candidate ~= LocalPlayer and candidate.Character then
            local head = candidate.Character:FindFirstChild("Head")
            local hum = candidate.Character:FindFirstChildOfClass("Humanoid")
            if head and hum and hum.Health > 0
                and not (ignoreFriends and isFriend(candidate))
                and not (ignoreTeam and isTeammate(candidate)) then
                local point, onScreen = Camera:WorldToViewportPoint(head.Position)
                if onScreen and point.Z > 0 then
                    local distance = (Vector2.new(point.X, point.Y) - center).Magnitude
                    if distance < bestDistance then
                        bestDistance = distance
                        lockedAimTarget = candidate
                    end
                end
            end
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        aimButtonHeld = false
        lockedAimTarget = nil
        lastTriggerClick = 0
    end
end)

-- Сбрасываем мобильную фиксацию, если цель вышла или больше недоступна.
local function clearMobileAimTarget()
    mobileAimTarget = nil
    mobileAimActive = false
    mobileAimHasBeenUsed = true
    if mobileAimButton and mobileAimButton.Parent then
        mobileAimButton.BackgroundColor3 = Color3.fromRGB(190, 55, 55)
    end
end

Players.PlayerRemoving:Connect(function(player)
    if mobileAimTarget == player then
        clearMobileAimTarget()
    end
end)

-- Сброс мобильной фиксации, если цель умерла, потеряла Head или сменила персонажа.
RunService.Heartbeat:Connect(function()
    if not mobileAimActive or not mobileAimTarget then return end
    local character = mobileAimTarget.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local head = character and character:FindFirstChild("Head")
    if not character or not humanoid or humanoid.Health <= 0 or not head then
        clearMobileAimTarget()
    end
end)

-- ==================== ESP И АИМБОТ ====================
RunService.RenderStepped:Connect(function(dt)
    if hasDrawing and FovCircle then
        FovCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        FovCircle.Radius = aimFov
        FovCircle.Visible = aimbotEnabled and not freecamEnabled
    end

    if not espPlayers then return end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local char = player.Character
            local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
            local head = char:FindFirstChild("Head")
            local humanoid = char:FindFirstChildOfClass("Humanoid")
            -- Some custom rigs do not expose Head immediately; use a body part as a fallback.
            local anchor = head or hrp or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")

            if anchor then
                local distancePart = hrp or anchor
                local dist = (Camera.CFrame.Position - distancePart.Position).Magnitude
                local health = humanoid and humanoid.Health or 0
                local maxHealth = humanoid and humanoid.MaxHealth or 0
                local isSleeping = player:GetAttribute("Sleeping") or (humanoid ~= nil and humanoid.Health <= 0)

                local esp = espObjects[player]
                if not esp then
                    esp = {}
                    espObjects[player] = esp
                end

                -- ВАЖНО: если персонаж сменился или старый GUI удалён,
                -- пересоздаём табличку и цепляем её непосредственно к новой Head.
                if not esp.NameBillboard
                    or not esp.NameBillboard.Parent
                    or esp.NameBillboard.Parent ~= PlayerGui
                    or esp.NameBillboard.Adornee ~= anchor
                    or not esp.NameLabel
                    or not esp.StatsLabel
                    or not esp.HpBg
                    or not esp.HpFill then
                    if esp.NameBillboard then
                        pcall(function() esp.NameBillboard:Destroy() end)
                    end
                    createPlayerNameplate(anchor, esp)
                end

                -- Создаём/перепривязываем Highlight к текущему персонажу.
                if not esp.Highlight or not esp.Highlight.Parent or esp.Highlight.Parent ~= char then
                    if esp.Highlight then
                        pcall(function() esp.Highlight:Destroy() end)
                    end
                    local highlight = Instance.new("Highlight")
                    highlight.Name = "DecayPlayerHighlight"
                    highlight.Adornee = char
                    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    highlight.FillTransparency = 1
                    highlight.OutlineTransparency = 0
                    highlight.Parent = char
                    esp.Highlight = highlight
                end

                local textColor = Color3.fromRGB(255, 255, 255)
                local hpColor = Color3.fromRGB(0, 255, 0)
                local bodyOutlineColor = Color3.fromRGB(255, 0, 0)

                if isSleeping then
                    textColor = Color3.fromRGB(0, 150, 255)
                    hpColor = Color3.fromRGB(0, 150, 255)
                    bodyOutlineColor = Color3.fromRGB(0, 150, 255)
                elseif isFriend(player) or isTeammate(player) then
                    textColor = Color3.fromRGB(0, 255, 0)
                    hpColor = Color3.fromRGB(0, 255, 0)
                    bodyOutlineColor = Color3.fromRGB(0, 255, 0)
                end

                esp.Highlight.Adornee = char
                esp.Highlight.Enabled = espHighlight and humanoid ~= nil and humanoid.Health > 0
                esp.Highlight.OutlineColor = bodyOutlineColor

                local hpPercent = 0
                if maxHealth > 0 then
                    hpPercent = math.clamp(health / maxHealth, 0, 1)
                end
                esp.HpFill.Size = UDim2.fromScale(hpPercent, 1)
                esp.HpFill.BackgroundColor3 = hpColor

                -- Только ник, дистанция и здоровье. Без @username и инвентаря.
                local displayName = player.DisplayName
                if not displayName or displayName == "" then
                    displayName = player.Name
                end
                local identityText = displayName
                local statsText
                if humanoid then
                    statsText = math.floor(dist) .. "m | " .. math.floor(health) .. " HP"
                else
                    statsText = math.floor(dist) .. "m | HP --"
                end

                esp.NameLabel.Text = identityText
                esp.NameLabel.TextColor3 = textColor
                esp.NameLabel.Visible = true
                esp.StatsLabel.Text = statsText
                esp.StatsLabel.TextColor3 = textColor
                esp.StatsLabel.Visible = true

                -- Табличка плавно уменьшается с расстоянием, чтобы вдали не закрывала обзор.
                -- Вблизи остаётся компактной, на дальней дистанции уменьшается примерно до 55%.
                local distanceScale = math.clamp(1 - (dist / 300) * 0.45, 0.55, 1)
                local nameTextSize = math.max(7, math.floor(PLAYER_TAG_TEXT_SIZE * distanceScale + 0.5))
                local statsTextSize = math.max(7, math.floor(8 * distanceScale + 0.5))
                local nameLineHeight = nameTextSize + 3
                local statsLineHeight = statsTextSize + 3
                local hpBarHeight = math.max(1, math.floor(PLAYER_TAG_HP_HEIGHT * distanceScale + 0.5))

                esp.NameLabel.TextSize = nameTextSize
                esp.NameLabel.Size = UDim2.new(1, -6, 0, nameLineHeight)
                esp.NameLabel.Position = UDim2.fromOffset(3, 1)
                esp.StatsLabel.TextSize = statsTextSize
                esp.StatsLabel.Size = UDim2.new(1, -6, 0, statsLineHeight)
                esp.StatsLabel.Position = UDim2.fromOffset(3, 1 + nameLineHeight)
                esp.HpBg.Size = UDim2.new(1, 0, 0, hpBarHeight)
                esp.HpBg.Position = UDim2.new(0, 0, 1, -hpBarHeight)

                local nameBounds = TextService:GetTextSize(
                    identityText,
                    nameTextSize,
                    Enum.Font.GothamBold,
                    Vector2.new(1000, 20)
                )
                local statsBounds = TextService:GetTextSize(
                    statsText,
                    statsTextSize,
                    Enum.Font.Gotham,
                    Vector2.new(1000, 20)
                )
                local minWidth = math.max(52, math.floor(PLAYER_TAG_MIN_WIDTH * distanceScale))
                local maxWidth = math.max(88, math.floor(PLAYER_TAG_MAX_WIDTH * distanceScale))
                local finalW = math.clamp(math.max(nameBounds.X, statsBounds.X) + 8, minWidth, maxWidth)
                local finalH = 1 + nameLineHeight + statsLineHeight + hpBarHeight + 3
                esp.NameBillboard.Size = UDim2.fromOffset(finalW, finalH)
                esp.NameBillboard.Adornee = anchor
                esp.NameBillboard.StudsOffset = anchor == head and Vector3.new(0, 1.45, 0) or Vector3.new(0, 3.1, 0)
                esp.NameBillboard.MaxDistance = 0
                esp.NameBillboard.Enabled = true

                local pcAimActive = aimbotEnabled and aimButtonHeld and lockedAimTarget == player
                local phoneAimActive = mobileAimActive and mobileAimTarget == player
                if (pcAimActive or phoneAimActive) and head and not isSleeping and not freecamEnabled then
                    local targetCFrame = CFrame.lookAt(Camera.CFrame.Position, head.Position)
                    if aimSmoothness > 1 then
                        Camera.CFrame = Camera.CFrame:Lerp(targetCFrame, 1 / (aimSmoothness * 1.5))
                    else
                        Camera.CFrame = targetCFrame
                    end

                    if triggerBotEnabled then
                        local now = os.clock()
                        if now - lastTriggerClick >= triggerBotCooldown then
                            local camPos = Camera.CFrame.Position
                            local toTarget = head.Position - camPos
                            if toTarget.Magnitude > 0.1 then
                                local dot = Camera.CFrame.LookVector:Dot(toTarget.Unit)
                                if dot >= triggerBotAimTolerance then
                                    local canFire = true
                                    if triggerBotWallCheck then
                                        canFire = hasWallClear(char, head.Position)
                                    end
                                    if canFire then
                                        lastTriggerClick = now
                                        fireClick()
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Очистка объектов игроков, которые вышли или удалили персонажа
    for p, esp in pairs(espObjects) do
        if not p.Parent or not p.Character then
            if esp.NameBillboard then pcall(function() esp.NameBillboard:Destroy() end) end
            if esp.Highlight then pcall(function() esp.Highlight:Destroy() end) end
            espObjects[p] = nil
        end
    end
end)

-- ==================== DECAY CONTAINER ESP ====================
do
    local containerKeywords = {
        "locker", "cabinet", "chest", "crate", "storage", "stash", "supplybox",
        "шкаф", "сундук", "ящик", "контейнер", "хранилище"
    }

    local function isContainerName(name)
        name = string.lower(name or "")
        for _, keyword in ipairs(containerKeywords) do
            if string.find(name, keyword, 1, true) then
                return true
            end
        end
        return false
    end

    local function getContainerPart(obj)
        if obj:IsA("BasePart") then return obj end
        if obj:IsA("Model") then
            return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        end
        return nil
    end

    local function clearEntry(obj)
        local entry = lootHighlights[obj]
        if not entry then return end
        if entry.Highlight then entry.Highlight:Destroy() end
        if entry.Billboard then entry.Billboard:Destroy() end
        lootHighlights[obj] = nil
    end

    local function addContainer(obj, root)
        if not espLoot or lootHighlights[obj] or not (obj:IsA("Model") or obj:IsA("BasePart")) then
            return
        end
        if obj:IsDescendantOf(LocalPlayer.Character or Instance.new("Folder")) or not isContainerName(obj.Name) then
            return
        end
        local part = getContainerPart(obj)
        if not part then return end
        local distance = (part.Position - root.Position).Magnitude
        if distance > lootMaxDistance then return end

        local highlight = Instance.new("Highlight")
        highlight.Name = "DecayContainerESP_Highlight"
        highlight.Adornee = obj
        highlight.DepthMode = Enum.HighlightDepthMode.Occluded
        highlight.FillColor = Color3.fromRGB(255, 205, 65)
        highlight.OutlineColor = Color3.fromRGB(255, 145, 35)
        highlight.FillTransparency = 0.88
        highlight.OutlineTransparency = 0.12
        highlight.Parent = workspace

        local billboard = Instance.new("BillboardGui")
        billboard.Name = "DecayContainerESP_Label"
        billboard.Adornee = part
        billboard.AlwaysOnTop = false
        billboard.Size = UDim2.fromOffset(140, 24)
        billboard.StudsOffset = Vector3.new(0, 2.2, 0)
        billboard.MaxDistance = lootMaxDistance
        billboard.Parent = game:GetService("CoreGui")

        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Size = UDim2.fromScale(1, 1)
        label.Font = Enum.Font.GothamBold
        label.TextSize = 12
        label.TextColor3 = Color3.fromRGB(255, 225, 145)
        label.TextStrokeTransparency = 0.35
        label.Text = obj.Name .. " [" .. math.floor(distance) .. "m]"
        label.Parent = billboard
        lootHighlights[obj] = {Highlight = highlight, Billboard = billboard, Label = label, Part = part}
    end

    local candidates = {}
    local function rememberCandidate(obj)
        if (obj:IsA("Model") or obj:IsA("BasePart")) and isContainerName(obj.Name) then
            candidates[obj] = true
        end
    end

    task.spawn(function()
        local descendants = workspace:GetDescendants()
        for i, obj in ipairs(descendants) do
            rememberCandidate(obj)
            if i % 250 == 0 then task.wait() end
        end
    end)
    workspace.DescendantAdded:Connect(rememberCandidate)

    task.spawn(function()
        while task.wait(lootScanInterval) do
            for obj in pairs(lootHighlights) do
                if not obj.Parent then clearEntry(obj) end
            end
            if not espLoot then continue end

            local character = LocalPlayer.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not root then continue end

            for obj in pairs(candidates) do
                if not obj.Parent then
                    candidates[obj] = nil
                else
                    addContainer(obj, root)
                end
            end

            for obj, entry in pairs(lootHighlights) do
                local part = entry.Part
                if part and part.Parent then
                    local distance = (part.Position - root.Position).Magnitude
                    local visible = distance <= lootMaxDistance
                    if entry.Label then
                        entry.Label.Text = obj.Name .. " [" .. math.floor(distance) .. "m]"
                    end
                    if entry.Highlight then entry.Highlight.Enabled = visible end
                    if entry.Billboard then entry.Billboard.Enabled = visible end
                else
                    clearEntry(obj)
                end
            end
        end
    end)
end
