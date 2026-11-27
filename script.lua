-- DECAY adaptation based on the supplied script. Loot detection uses object names and may need game-specific keywords.
-- Загрузка Rayfield
local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local hasDrawing = (type(Drawing) == "table" or type(Drawing) == "userdata") and pcall(function() local t = Drawing.new("Text"); t:Remove() end) or false
local function safeNewSquare()
    if not hasDrawing then return nil end
    local ok, square = pcall(function() return Drawing.new("Square") end)
    if ok then return square end
    return nil
end

-- Очистка
if getgenv()._EspCache then
    for _, v in pairs(getgenv()._EspCache) do
        if v.Text then v.Text:Remove() end
        if v.NameBillboard then v.NameBillboard:Destroy() end
        if v.HpBg then v.HpBg:Remove() end
        if v.HpFill then v.HpFill:Remove() end
        if v.Highlight then v.Highlight:Destroy() end
    end
end
getgenv()._EspCache = {}
local espObjects = getgenv()._EspCache
local lootHighlights = {}

-- Настройки
local aimbotEnabled = false
local lockedAimTarget = nil
local aimButtonHeld = false
local aimSmoothness = 1
local aimFov = 150
local maxDistance = math.huge -- без лимита дистанции для ESP игроков
local espPlayers = true
local showInventory = true
local espLoot = true
local lootMaxDistance = 200
local lootScanInterval = 5
local inventoryCache = {}
local ignoreFriends = true 
local ignoreTeam = true    
local forceNoFog = true
local forceFullbright = true 
local lockFov = true
local forcedFov = 70
local speedEnabled = false
local speedValue = 16
local noFallEnabled = false
local noFallMaxDownSpeed = 35 -- локальный предел скорости падения

-- ИСПРАВЛЕННЫЙ БЕСКОНЕЧНЫЙ ПРЫЖОК
local infJumpEnabled = false
local jumpForce = 50 -- Сила подкидывания

local thirdPersonEnabled = false
local tpDistance = 12.5

-- Freecam
local freecamEnabled = false
local freecamSpeed = 100
local freecamSensitivity = 0.005
local freecamCFrame = nil

-- ==================== ОКНО RAYFIELD ====================
local Window = Rayfield:CreateWindow({
   Name = "free decay",
   Icon = 0,
   LoadingTitle = "Загрузка...",
   LoadingSubtitle = "by AI",
   ShowText = "free decay", 
   Theme = "Ocean",
   ConfigurationSaving = { Enabled = false }
})

-- Звук запуска в стиле Windows 10 (мелодия Vista/Windows 7)
local startupSound = Instance.new("Sound")
startupSound.Name = "DecayWindowsStartup"
startupSound.SoundId = "rbxassetid://80994273424452"
startupSound.Volume = 0.55
startupSound.Looped = false
startupSound.Parent = SoundService
task.spawn(function()
    pcall(function()
        startupSound:Play()
    end)
    startupSound.Ended:Connect(function()
        startupSound:Destroy()
    end)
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
TabAim:CreateToggle({Name = "Игнорировать Друзей", CurrentValue = true, Flag = "IgnoreFriends", Callback = function(v) ignoreFriends = v end})
TabAim:CreateSlider({Name = "Плавность", Range = {1, 20}, Increment = 1, Suffix = "", CurrentValue = 1, Flag = "AimSmooth", Callback = function(v) aimSmoothness = v end})
TabAim:CreateSlider({Name = "Размер FOV", Range = {50, 600}, Increment = 10, Suffix = " studs", CurrentValue = 150, Flag = "AimFOV", Callback = function(v) aimFov = v end})

local TabEsp = Window:CreateTab("ESP & Visuals", 4483362458)
-- ESP игроков не ограничен дистанцией; лимиты применяются только к ESP лута.
TabEsp:CreateToggle({Name = "ESP Игроков", CurrentValue = true, Flag = "EspPlr", Callback = function(v) 
    espPlayers = v 
    if not v then
        for _, d in pairs(espObjects) do
            if d.Text then d.Text.Visible = false end
            if d.HpBg then d.HpBg.Visible = false end
            if d.HpFill then d.HpFill.Visible = false end
            if d.Highlight then d.Highlight.Enabled = false end
        end
    end
end})
TabEsp:CreateToggle({Name = "ESP Лута DECAY (название + дистанция)", CurrentValue = true, Flag = "EspLoot", Callback = function(v) 
    espLoot = v
    if not v then
        for _, entry in pairs(lootHighlights) do
            if entry.Highlight then entry.Highlight:Destroy() end
            if entry.Billboard then entry.Billboard:Destroy() end
        end
        lootHighlights = {}
    end
end})
TabEsp:CreateSlider({Name = "Дистанция ESP шкафов/сундуков", Range = {50, 200}, Increment = 10, Suffix = " studs", CurrentValue = 200, Flag = "LootDistance", Callback = function(v) lootMaxDistance = v end})
TabEsp:CreateToggle({Name = "Показывать доступный инвентарь игрока", CurrentValue = true, Flag = "ShowInv", Callback = function(v) showInventory = v inventoryCache = {} end})
TabEsp:CreateToggle({Name = "Убрать Туман", CurrentValue = true, Flag = "ForceNoFog", Callback = function(v) forceNoFog = v end})
TabEsp:CreateToggle({Name = "Fullbright (Свет)", CurrentValue = true, Flag = "ForceFullbright", Callback = function(v) 
    forceFullbright = v 
    if not v then
        Lighting.Ambient = Color3.fromRGB(0, 0, 0)
        Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
        Lighting.Brightness = 2
        Lighting.GlobalShadows = true
    end
end})
TabEsp:CreateSlider({Name = "Расширенный FOV (Зум)", Range = {70, 120}, Increment = 1, Suffix = "°", CurrentValue = 70, Flag = "CamFOV", Callback = function(v) forcedFov = v if lockFov then Camera.FieldOfView = v end end})
TabEsp:CreateToggle({Name = "Блокировать сброс FOV", CurrentValue = true, Flag = "LockFov", Callback = function(v) lockFov = v end})

local TabMove = Window:CreateTab("Движение", 4483362458)
TabMove:CreateSlider({Name = "Скорость", Range = {16, 200}, Increment = 1, Suffix = " studs/s", CurrentValue = 16, Flag = "SpeedValue", Callback = function(v) speedValue = v end})
TabMove:CreateToggle({Name = "Включить скорость", CurrentValue = false, Flag = "SpeedToggle", Callback = function(v) speedEnabled = v end})
TabMove:CreateToggle({Name = "NoFall", CurrentValue = false, Flag = "NoFallToggle", Callback = function(v) noFallEnabled = v end})

-- НОВАЯ ФИЧА: ПРЫЖОК-ПАРЕНИЕ
TabMove:CreateToggle({Name = "Бесконечный прыжок (Зажми Пробел)", CurrentValue = false, Flag = "InfJumpToggle", Callback = function(v) infJumpEnabled = v end})
TabMove:CreateSlider({Name = "Сила подъема", Range = {10, 150}, Increment = 5, Suffix = "", CurrentValue = 50, Flag = "JumpForce", Callback = function(v) jumpForce = v end})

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
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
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
    else
        Camera.CameraType = Enum.CameraType.Custom
        local char = LocalPlayer.Character
        if char then Camera.CameraSubject = char:FindFirstChild("Humanoid") end
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        if thirdPersonEnabled then
            LocalPlayer.CameraMode = Enum.CameraMode.Classic
            LocalPlayer.CameraMinZoomDistance = tpDistance
            LocalPlayer.CameraMaxZoomDistance = tpDistance
        end
    end
end})
TabCam:CreateSlider({Name = "Скорость полета", Range = {10, 300}, Increment = 5, Suffix = "", CurrentValue = 100, Flag = "FreecamSpeed", Callback = function(v) freecamSpeed = v end})
TabCam:CreateSlider({Name = "Чувствительность", Range = {0.001, 0.01}, Increment = 0.001, Suffix = "", CurrentValue = 0.005, Flag = "FreecamSens", Callback = function(v) freecamSensitivity = v end})
TabCam:CreateLabel("Мобильная версия интерфейса DECAY")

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
            Lighting.Ambient = Color3.fromRGB(255, 255, 255)
            Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
            Lighting.Brightness = 3
            Lighting.GlobalShadows = false
        end
    end
end)

-- ==================== ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ====================
local function isFriend(player)
    if not player or player == LocalPlayer then return false end
    local success, result = pcall(function() return LocalPlayer:IsFriendsWith(player.UserId) end)
    return success and result
end
local function isTeammate(player)
    if not player or player == LocalPlayer then return false end
    return player.Team ~= nil and LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team
end

local function GetDecayInventory(player, character)
    if not showInventory or not player then return "" end
    local now = os.clock()
    local cached = inventoryCache[player]
    if cached and now - cached.Time < 2 then return cached.Text end

    local items = {}
    local function addTool(tool)
        if tool and tool:IsA("Tool") and tool.Name ~= "Hands" and tool.Name ~= "Fists" then
            if not table.find(items, tool.Name) then table.insert(items, tool.Name) end
        end
    end
    local characterTool = character and character:FindFirstChildOfClass("Tool")
    addTool(characterTool)
    local backpack = player:FindFirstChildOfClass("Backpack") or player:FindFirstChild("Backpack")
    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do addTool(tool) end
    end
    local result = #items > 0 and (" | [" .. table.concat(items, ", ") .. "]") or ""
    inventoryCache[player] = {Time = now, Text = result}
    return result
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
    else
        hasDrawing = false
    end
end

Camera:GetPropertyChangedSignal("FieldOfView"):Connect(function() if lockFov and not freecamEnabled then Camera.FieldOfView = forcedFov end end)
LocalPlayer:GetPropertyChangedSignal("CameraMode"):Connect(function() if thirdPersonEnabled and not freecamEnabled then LocalPlayer.CameraMode = Enum.CameraMode.Classic end end)
LocalPlayer:GetPropertyChangedSignal("CameraMaxZoomDistance"):Connect(function() if thirdPersonEnabled and not freecamEnabled then LocalPlayer.CameraMaxZoomDistance = tpDistance LocalPlayer.CameraMinZoomDistance = tpDistance end end)

-- Горячие клавиши: V — третье лицо, B — Freecam.
UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end

    if input.KeyCode == Enum.KeyCode.V then
        if thirdPersonToggle then
            thirdPersonToggle:Set(not thirdPersonEnabled)
        end
    elseif input.KeyCode == Enum.KeyCode.B then
        if freecamToggle then
            freecamToggle:Set(not freecamEnabled)
        end
    end
end)

-- Прыжок срабатывает один раз на каждое нажатие/запрос прыжка, а не каждый кадр.
UserInputService.JumpRequest:Connect(function()
    if not infJumpEnabled or freecamEnabled then return end
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health > 0 then
        humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end)

-- ==================== ГЛАВНЫЙ ЦИКЛ (ПРЫЖОК И FREECAM) ====================
RunService.RenderStepped:Connect(function(dt)
    
    -- Infinite Jump is handled by JumpRequest below; no per-frame velocity forcing here.

    -- ЛОГИКА СКОРОСТИ
    if speedEnabled and not freecamEnabled then
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.WalkSpeed ~= speedValue then hum.WalkSpeed = speedValue end
    end

    -- NoFall: ограничивает скорость снижения персонажа, когда он в воздухе.
    -- Это локальная защита; серверная система урона игры может её не учитывать.
    if noFallEnabled and not freecamEnabled then
        local character = LocalPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if humanoid and root and humanoid.Health > 0
            and humanoid.FloorMaterial == Enum.Material.Air then
            local velocity = root.AssemblyLinearVelocity
            if velocity.Y < -noFallMaxDownSpeed then
                root.AssemblyLinearVelocity = Vector3.new(
                    velocity.X,
                    -noFallMaxDownSpeed,
                    velocity.Z
                )
            end
        end
    end

    -- FREECAM
    if freecamEnabled then
        Camera.CameraType = Enum.CameraType.Scriptable
        Camera.CameraSubject = nil
        
        if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
            UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
        end

        local mouseDelta = UserInputService:GetMouseDelta()
        if mouseDelta.Magnitude > 0 then
            freecamCFrame = freecamCFrame * CFrame.Angles(0, -mouseDelta.X * freecamSensitivity, 0) * CFrame.Angles(-mouseDelta.Y * freecamSensitivity, 0, 0)
        end

        local moveDir = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += freecamCFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= freecamCFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= freecamCFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += freecamCFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir += Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir -= Vector3.yAxis end

        if moveDir.Magnitude > 0 then
            freecamCFrame = freecamCFrame + moveDir.Unit * dt * freecamSpeed
        end

        Camera.CFrame = freecamCFrame
        
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then hum:Move(Vector3.zero, false) end
    else
        if thirdPersonEnabled then
            LocalPlayer.CameraMode = Enum.CameraMode.Classic
            LocalPlayer.CameraMaxZoomDistance = tpDistance
            LocalPlayer.CameraMinZoomDistance = tpDistance
        end
    end
end)

-- Фиксация цели: выбирается один раз при нажатии ПКМ и не меняется до отпускания.
UserInputService.InputBegan:Connect(function(input, processed)
    if processed or input.UserInputType ~= Enum.UserInputType.MouseButton2 or not aimbotEnabled or freecamEnabled then return end
    aimButtonHeld = true
    lockedAimTarget = nil
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local bestDistance = aimFov
    for _, candidate in ipairs(Players:GetPlayers()) do
        if candidate ~= LocalPlayer and candidate.Character then
            local character = candidate.Character
            local head = character:FindFirstChild("Head")
            local hum = character:FindFirstChildOfClass("Humanoid")
            if head and hum and hum.Health > 0
                and not (ignoreFriends and isFriend(candidate))
                and not (ignoreTeam and isTeammate(candidate)) then
                local point, onScreen = Camera:WorldToViewportPoint(head.Position)
                if onScreen and point.Z > 0 then
                    local distance = (Vector2.new(point.X, point.Y) - center).Magnitude
                    if distance < bestDistance then bestDistance = distance; lockedAimTarget = candidate end
                end
            end
        end
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        aimButtonHeld = false
        lockedAimTarget = nil
    end
end)

-- ==================== ESP И АИМБОТ ====================
RunService.RenderStepped:Connect(function(dt)
    if hasDrawing and FovCircle then
        FovCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        FovCircle.Radius = aimFov
        FovCircle.Visible = aimbotEnabled and not freecamEnabled
        local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        local validModels = {}
        
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then table.insert(validModels, p.Character) end
        end
        for _, obj in ipairs(workspace:GetChildren()) do
            if obj:IsA("Model") and obj:FindFirstChild("HumanoidRootPart") and obj:FindFirstChildOfClass("Humanoid") then
                if not Players:GetPlayerFromCharacter(obj) then table.insert(validModels, obj) end
            end
        end
        
        for _, model in ipairs(validModels) do
            local hrp = model:FindFirstChild("HumanoidRootPart")
            local head = model:FindFirstChild("Head")
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local player = Players:GetPlayerFromCharacter(model)
            
            if hrp and head and humanoid then
                local dist = (Camera.CFrame.Position - hrp.Position).Magnitude
                local isSleeping = (player == nil) or model:GetAttribute("Sleeping") or humanoid.Health <= 0
                
                if not espObjects[model] then
                    local billboard = Instance.new("BillboardGui")
                    billboard.Name = "DecayPlayerTag"
                    billboard.Size = UDim2.fromOffset(150, 22)
                    billboard.StudsOffset = Vector3.new(0, 2.8, 0)
                    billboard.AlwaysOnTop = true
                    billboard.Enabled = false
                    billboard.Parent = LocalPlayer:WaitForChild("PlayerGui")
                    local nameLabel = Instance.new("TextLabel")
                    nameLabel.BackgroundTransparency = 1
                    nameLabel.Size = UDim2.fromScale(1, 1)
                    nameLabel.Font = Enum.Font.GothamBold
                    nameLabel.TextSize = 10
                    nameLabel.TextStrokeTransparency = 0.25
                    nameLabel.TextColor3 = Color3.new(1, 1, 1)
                    nameLabel.Parent = billboard
                    local text = nil
                    local hpBg = safeNewSquare()
                    if hpBg then hpBg.Visible = false; hpBg.Filled = true; hpBg.Color = Color3.fromRGB(0, 0, 0); hpBg.Thickness = 0 end
                    local hpFill = safeNewSquare()
                    if hpFill then hpFill.Visible = false; hpFill.Filled = true; hpFill.Thickness = 0 end
                    local highlight = Instance.new("Highlight")
                    highlight.Adornee = model
                    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    highlight.FillTransparency = 1 
                    highlight.OutlineTransparency = 0
                    highlight.Parent = model
                    espObjects[model] = { Text = text, NameBillboard = billboard, NameLabel = nameLabel, HpBg = hpBg, HpFill = hpFill, Highlight = highlight }
                end
                
                local esp = espObjects[model]

                if espPlayers then
                    local topPos, topOn = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 1.5, 0))
                    local botPos, botOn = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))
                    if (topOn or botOn) and topPos.Z > 0 then
                        local h = math.clamp(math.abs(topPos.Y - botPos.Y), 15, 600)
                        local w = math.clamp(h / 2, 8, 300)
                        
                        local textColor = Color3.fromRGB(255, 255, 255)
                        local hpColor = Color3.fromRGB(0, 255, 0)
                        local bodyOutlineColor = Color3.fromRGB(255, 0, 0)
                        
                        if isSleeping then
                            textColor = Color3.fromRGB(0, 150, 255)
                            hpColor = Color3.fromRGB(0, 150, 255)
                            bodyOutlineColor = Color3.fromRGB(0, 150, 255)
                        elseif player and (isFriend(player) or isTeammate(player)) then
                            textColor = Color3.fromRGB(0, 255, 0)
                            bodyOutlineColor = Color3.fromRGB(0, 255, 0)
                        end

                        esp.Highlight.Enabled = true
                        esp.Highlight.OutlineColor = bodyOutlineColor
                        local hpPercent = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
                        local barHeight = 3
                        
                        if esp.HpBg and esp.HpFill then
                            esp.HpBg.Size = Vector2.new(w, barHeight)
                            esp.HpBg.Position = Vector2.new(topPos.X - w/2, topPos.Y - 8)
                            esp.HpBg.Visible = true
                            esp.HpFill.Size = Vector2.new(w * hpPercent, barHeight)
                            esp.HpFill.Position = Vector2.new(topPos.X - w/2, topPos.Y - 8)
                            esp.HpFill.Color = hpColor
                            esp.HpFill.Visible = true
                        end

                        local displayName = player and player.DisplayName or model.Name
                        local invString = GetDecayInventory(player, model) 
                        esp.NameBillboard.Adornee = head
                        esp.NameBillboard.Enabled = true
                        if isSleeping then
                            esp.NameLabel.Text = displayName .. " [СПИТ] | " .. math.floor(dist) .. "m" .. invString
                        else
                            esp.NameLabel.Text = displayName .. " | " .. math.floor(humanoid.Health) .. " HP | " .. math.floor(dist) .. "m" .. invString
                        end
                        esp.NameLabel.TextColor3 = textColor

                        if aimbotEnabled and aimButtonHeld and lockedAimTarget == player and player and not isSleeping and not freecamEnabled then
                            local targetCFrame = CFrame.lookAt(Camera.CFrame.Position, head.Position)
                            if aimSmoothness > 1 then
                                Camera.CFrame = Camera.CFrame:Lerp(targetCFrame, 1 / (aimSmoothness * 1.5))
                            else
                                Camera.CFrame = targetCFrame
                            end
                        end
                    else
                        esp.NameBillboard.Enabled = false; if esp.HpBg then esp.HpBg.Visible = false end; if esp.HpFill then esp.HpFill.Visible = false end; esp.Highlight.Enabled = false
                    end
                else
                    esp.NameBillboard.Enabled = false; if esp.HpBg then esp.HpBg.Visible = false end; if esp.HpFill then esp.HpFill.Visible = false end; esp.Highlight.Enabled = false
                end
            end
        end
        
        for model, esp in pairs(espObjects) do
            if not model.Parent or not model:FindFirstChild("HumanoidRootPart") then
                if esp.NameBillboard then esp.NameBillboard:Destroy() end
                if esp.Text then esp.Text:Remove() end
                if esp.HpBg then pcall(function() esp.HpBg:Remove() end) end
                if esp.HpFill then pcall(function() esp.HpFill:Remove() end) end
                if esp.Highlight then esp.Highlight:Destroy() end
                espObjects[model] = nil
            end
        end
    end
end)

-- ==================== DECAY CONTAINER ESP (LOW LOAD) ====================
-- Ограниченный поиск только шкафов/сундуков/ящиков; не сканирует каждый кадр.
do
    local containerKeywords = {
        "locker", "cabinet", "chest", "crate", "storage", "stash", "supplybox",
        "шкаф", "сундук", "ящик", "контейнер", "хранилище"
    }

    local function isContainerName(name)
        name = string.lower(name or "")
        for _, keyword in ipairs(containerKeywords) do
            if string.find(name, keyword, 1, true) then return true end
        end
        return false
    end

    local function getContainerPart(obj)
        if obj:IsA("BasePart") then return obj end
        if obj:IsA("Model") then return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true) end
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
        if not espLoot or lootHighlights[obj] or not (obj:IsA("Model") or obj:IsA("BasePart")) then return end
        if obj:IsDescendantOf(LocalPlayer.Character or Instance.new("Folder")) or not isContainerName(obj.Name) then return end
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
        billboard.Size = UDim2.fromOffset(160, 28)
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

    -- Однократный начальный сбор с уступкой кадра; дальше только событие DescendantAdded.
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
                    if entry.Label then entry.Label.Text = obj.Name .. " [" .. math.floor(distance) .. "m]" end
                    if entry.Highlight then entry.Highlight.Enabled = visible end
                    if entry.Billboard then entry.Billboard.Enabled = visible end
                else
                    clearEntry(obj)
                end
            end
        end
    end)
end
