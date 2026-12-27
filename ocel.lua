--[[
    Ocel-hub | Mobile (Delta) | Minimalist Black & White
    Built against dump: Scripts_126434877796399.rbxlx
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

--// Safe GUI parent for Delta
local function getGuiParent()
    local ok, res = pcall(function()
        return (gethui and gethui()) or CoreGui
    end)
    return (ok and res) or LocalPlayer:WaitForChild("PlayerGui")
end

--// Config
local Config = {
    MenuOpen = true,
    ESP = {
        Enabled = false,
        Boxes = true,
        Skeleton = true,
        Names = true,
        Health = true,
        Distance = true,
        Weapon = true,
        WeaponIcon = true,
        Armor = true,
        ArmorIcon = true,
        Bots = true,
        MaxDistance = 600,
        LootEnabled = false,
        LootDistance = 300,
        LootTypes = {
            Airdrop = true,
            Crate = true,
            Military = true,
            Medical = true,
            Backpack = true,
        }
    },
    Aim = {
        Aimbot = false,
        SilentAim = false,
        Prediction = true,
        PredictionFactor = 0.13,
        Triggerbot = false,
        FOV = 140,
        ShowFOV = true,
        Smoothness = 0.25,
        TargetPart = "Head", -- "Head" or "HumanoidRootPart"
        TargetBots = true,
    },
    Misc = {
        NoRecoil = false,
        NoSpread = false,
        Fullbright = false,
        FullbrightColor = Color3.fromRGB(255, 255, 255),
        CustomFog = false,
        FogColor = Color3.fromRGB(180, 180, 180),
        FogEnd = 400,
        FPSBoost = false,
        CustomFOV = false,
        FOVValue = 90,
        Freecam = false,
        FreecamSpeed = 48,
        BulletTracer = false,
        TracerColor = Color3.fromRGB(255, 255, 255),
        AutoHeal = false,
        AutoHealThreshold = 65,
        AutoReload = false,
    },
    Chams = {
        Enemy = false,
        EnemyColor = Color3.fromRGB(255, 255, 255),
        EnemyFillTrans = 0.5,
        Hands = false,
        HandsColor = Color3.fromRGB(255, 255, 255),
        HandsMaterial = Enum.Material.ForceField,
        Weapon = false,
        WeaponColor = Color3.fromRGB(200, 200, 200),
        WeaponMaterial = Enum.Material.Neon,
    },
    QuickButtons = {
        Aimbot = false,
        SilentAim = false,
        Freecam = false,
        Triggerbot = false,
    }
}

--// Dump-verified game modules (safe require)
local function safeRequire(inst)
    if not inst then return nil end
    local ok, mod = pcall(require, inst)
    return ok and mod or nil
end

local BlasterFolder = ReplicatedStorage:FindFirstChild("Blaster")
local ArmorProtection = safeRequire(ReplicatedStorage:FindFirstChild("ArmorProtection"))
local Constants = BlasterFolder and safeRequire(BlasterFolder:FindFirstChild("Constants"))
local HealConfig = BlasterFolder and safeRequire(BlasterFolder:FindFirstChild("HealConfig"))

--// Utility
local function getRoot(char)
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
end

local function isAlive(char)
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0, hum
end

local function getArmorInfo(player, char)
    local slots = { "HeadArmorSlot", "TorsoArmorSlot", "ShirtSlot", "PantsSlot" }
    local names = {}
    local icon = ""
    local totalProt = 0
    for _, slotName in ipairs(slots) do
        local slot = (player and player:FindFirstChild(slotName)) or (char and char:FindFirstChild(slotName))
        if slot then
            local item = slot:FindFirstChildOfClass("Model") or slot:FindFirstChildOfClass("Tool") or slot:GetChildren()[1]
            if item then
                table.insert(names, item.Name)
                if icon == "" and item:IsA("Tool") and item.TextureId ~= "" then
                    icon = item.TextureId
                end
            end
        end
    end
    if ArmorProtection and ArmorProtection.getProtection then
        local ok, p = pcall(ArmorProtection.getProtection, player or char)
        if ok and type(p) == "number" then totalProt = p end
    end
    return (#names > 0 and table.concat(names, ", ") or "None"), totalProt, icon
end

local function getWeaponInfo(char)
    if not char then return "None", "" end
    local tool = char:FindFirstChildOfClass("Tool")
    if tool then
        return tool.Name, (tool.TextureId or "")
    end
    return "None", ""
end

--// Silent Aim & No Spread Hook (Blaster.Utility.getRayDirections)
local SilentTargetPos = nil
do
    local util = BlasterFolder and BlasterFolder:FindFirstChild("Utility")
    local getRayMod = util and util:FindFirstChild("getRayDirections")
    if getRayMod and hookfunction then
        local origFn = safeRequire(getRayMod)
        if type(origFn) == "function" then
            hookfunction(origFn, function(cf, pellets, spread, seed)
                if Config.Misc.NoSpread then
                    spread = 0
                end
                if Config.Aim.SilentAim and SilentTargetPos then
                    cf = CFrame.lookAt(cf.Position, SilentTargetPos)
                end
                return origFn(cf, pellets, spread, seed)
            end)
        end
    end
end

--// No Recoil (CameraRecoiler bind)
local function updateNoRecoil()
    if Config.Misc.NoRecoil and Constants and Constants.RECOIL_BIND_NAME then
        pcall(function()
            RunService:UnbindFromRenderStep(Constants.RECOIL_BIND_NAME)
        end)
    end
end

--// Drawing Pool (Zero-lag reuse)
local DrawingAvailable = (Drawing ~= nil)
local function newDraw(kind, props)
    if not DrawingAvailable then return nil end
    local d = Drawing.new(kind)
    d.Transparency = 1
    for k, v in pairs(props) do
        d[k] = v
    end
    return d
end

local PlayerESP = {}
local BotCache = {}
local LootCache = {}
local LastCacheScan = 0

local R15_BONES = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
}
local R6_BONES = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
}

local function createESPEntry()
    local entry = {
        Box = newDraw("Square", { Thickness = 1, Color = Color3.new(1, 1, 1), Filled = false, Visible = false }),
        BoxOutline = newDraw("Square", { Thickness = 3, Color = Color3.new(0, 0, 0), Filled = false, Visible = false }),
        Name = newDraw("Text", { Size = 13, Center = true, Outline = true, Color = Color3.new(1, 1, 1), Visible = false }),
        Info = newDraw("Text", { Size = 12, Center = true, Outline = true, Color = Color3.fromRGB(210, 210, 210), Visible = false }),
        HealthBg = newDraw("Line", { Thickness = 3, Color = Color3.new(0, 0, 0), Visible = false }),
        HealthBar = newDraw("Line", { Thickness = 1.5, Color = Color3.new(1, 1, 1), Visible = false }),
        Bones = {},
    }
    for i = 1, 14 do
        entry.Bones[i] = newDraw("Line", { Thickness = 1, Color = Color3.new(1, 1, 1), Visible = false })
    end
    return entry
end

local function hideESPEntry(entry)
    if not entry then return end
    local off = Vector2.new(-9999, -9999)
    if entry.Box then entry.Box.Visible = false entry.Box.Position = off end
    if entry.BoxOutline then entry.BoxOutline.Visible = false entry.BoxOutline.Position = off end
    if entry.Name then entry.Name.Visible = false entry.Name.Position = off end
    if entry.Info then entry.Info.Visible = false entry.Info.Position = off end
    if entry.HealthBg then entry.HealthBg.Visible = false entry.HealthBg.From = off entry.HealthBg.To = off end
    if entry.HealthBar then entry.HealthBar.Visible = false entry.HealthBar.From = off entry.HealthBar.To = off end
    for _, b in ipairs(entry.Bones) do
        if b then b.Visible = false b.From = off b.To = off end
    end
end

local function destroyESPEntry(entry)
    if not entry then return end
    for _, k in ipairs({"Box", "BoxOutline", "Name", "Info", "HealthBg", "HealthBar"}) do
        if entry[k] then pcall(function() entry[k]:Remove() end) end
    end
    for _, b in ipairs(entry.Bones) do
        if b then pcall(function() b:Remove() end) end
    end
end

--// Icon overlay container (for weapon & armor photos)
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "OcelHubGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = getGuiParent()

local IconFolder = Instance.new("Folder")
IconFolder.Name = "ESPIcons"
IconFolder.Parent = ScreenGui

local IconPool = {}
local function getIconPair(key)
    if not IconPool[key] then
        local wImg = Instance.new("ImageLabel")
        wImg.Size = UDim2.fromOffset(18, 18)
        wImg.BackgroundTransparency = 1
        wImg.Visible = false
        wImg.Parent = IconFolder

        local aImg = Instance.new("ImageLabel")
        aImg.Size = UDim2.fromOffset(18, 18)
        aImg.BackgroundTransparency = 1
        aImg.Visible = false
        aImg.Parent = IconFolder

        IconPool[key] = { Weapon = wImg, Armor = aImg }
    end
    return IconPool[key]
end

--// Loot & Bot Scanner (throttled every 0.5s)
local LootDrawings = {}
local function classifyLoot(name)
    local low = string.lower(name)
    if string.find(low, "airdrop") or string.find(low, "supply") then return "Airdrop" end
    if string.find(low, "military") then return "Military" end
    if string.find(low, "med") then return "Medical" end
    if string.find(low, "backpack") or string.find(low, "corpse") or string.find(low, "bag") then return "Backpack" end
    if string.find(low, "crate") or string.find(low, "chest") or string.find(low, "loot") or string.find(low, "box") then return "Crate" end
    return nil
end

--// Event-driven Bot & Loot Tracker (Zero FPS drop)
local SeenBots = {}
local function tryAddObject(obj)
    local myChar = LocalPlayer.Character
    if obj:IsA("Humanoid") and obj.Health > 0 then
        local model = obj.Parent
        if model and model:IsA("Model") and model ~= myChar and not SeenBots[model] and not Players:GetPlayerFromCharacter(model) then
            SeenBots[model] = true
            table.insert(BotCache, model)
        end
    elseif obj:IsA("Model") and obj ~= myChar then
        local cat = classifyLoot(obj.Name)
        if cat then
            local part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")
            if part then
                table.insert(LootCache, { Name = obj.Name, Category = cat, Part = part, Model = obj })
            end
        end
    end
end

Workspace.DescendantAdded:Connect(tryAddObject)
Workspace.DescendantRemoving:Connect(function(obj)
    if SeenBots[obj] then
        SeenBots[obj] = nil
        for i = #BotCache, 1, -1 do
            if BotCache[i] == obj then table.remove(BotCache, i) break end
        end
    end
end)

task.spawn(function()
    local list = Workspace:GetDescendants()
    for i, obj in ipairs(list) do
        tryAddObject(obj)
        if i % 400 == 0 then task.wait() end
    end
end)

local function refreshCaches()
    -- No-op: handled by DescendantAdded/Removing
end

--// FOV Circle
local FOVCircle = newDraw("Circle", {
    Thickness = 1,
    NumSides = 48,
    Radius = Config.Aim.FOV,
    Color = Color3.new(1, 1, 1),
    Filled = false,
    Visible = false
})

--// Target Finder (Aimbot + Silent Aim)
local function getClosestTarget()
    local bestPart, bestDist = nil, Config.Aim.FOV
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

    local function checkChar(char)
        local alive = isAlive(char)
        if not alive then return end
        local part = char:FindFirstChild(Config.Aim.TargetPart) or getRoot(char)
        if not part then return end
        local pos, onScreen = Camera:WorldToViewportPoint(part.Position)
        if not onScreen or pos.Z <= 0 then return end
        local dist = (Vector2.new(pos.X, pos.Y) - center).Magnitude
        if dist < bestDist then
            bestDist = dist
            bestPart = part
        end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            checkChar(plr.Character)
        end
    end
    if Config.Aim.TargetBots then
        for _, bot in ipairs(BotCache) do
            checkChar(bot)
        end
    end
    return bestPart
end

--// Chams (Highlight + ViewModel)
local LastChamUpdate = 0
local function updateChams()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            local hl = plr.Character:FindFirstChild("OcelCham")
            if Config.Chams.Enemy then
                if not hl then
                    hl = Instance.new("Highlight")
                    hl.Name = "OcelCham"
                    hl.Parent = plr.Character
                end
                hl.FillColor = Config.Chams.EnemyColor
                hl.FillTransparency = Config.Chams.EnemyFillTrans
                hl.OutlineColor = Color3.new(1, 1, 1)
                hl.OutlineTransparency = 0
            elseif hl then
                hl:Destroy()
            end
        end
    end

    -- ViewModel Hands & Weapon (runs on Camera children & equipped Tool)
    if Config.Chams.Hands or Config.Chams.Weapon then
        for _, child in ipairs(Camera:GetChildren()) do
            if child:IsA("Model") then
                for _, desc in ipairs(child:GetDescendants()) do
                    if desc:IsA("SurfaceAppearance") then
                        desc:Destroy()
                    elseif desc:IsA("BasePart") then
                        local low = string.lower(desc.Name)
                        local isHand = string.find(low, "arm") or string.find(low, "hand") or string.find(low, "sleeve") or string.find(low, "glove")
                        if isHand and Config.Chams.Hands then
                            desc.Color = Config.Chams.HandsColor
                            desc.Material = Config.Chams.HandsMaterial
                            if desc:IsA("MeshPart") then desc.TextureID = "" end
                        elseif not isHand and Config.Chams.Weapon then
                            desc.Color = Config.Chams.WeaponColor
                            desc.Material = Config.Chams.WeaponMaterial
                            if desc:IsA("MeshPart") then desc.TextureID = "" end
                        end
                    end
                end
            end
        end
    end
end

--// Freecam (Mobile-friendly)
local FreecamCF = CFrame.new()
local function toggleFreecam(state)
    Config.Misc.Freecam = state
    local char = LocalPlayer.Character
    local root = getRoot(char)
    if state then
        FreecamCF = Camera.CFrame
        Camera.CameraType = Enum.CameraType.Scriptable
        if root then root.Anchored = true end
    else
        Camera.CameraType = Enum.CameraType.Custom
        if root then root.Anchored = false end
    end
end

--// Bullet Tracer
local function spawnTracer(fromPos, toPos)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide = false
    p.Material = Enum.Material.Neon
    p.Color = Config.Misc.TracerColor
    local dist = (fromPos - toPos).Magnitude
    p.Size = Vector3.new(0.08, 0.08, dist)
    p.CFrame = CFrame.lookAt(fromPos, toPos) * CFrame.new(0, 0, -dist / 2)
    p.Parent = Workspace
    task.delay(0.25, function()
        if p then p:Destroy() end
    end)
end

--// Lighting & FPS Boost
local function applyEnvironment()
    if Config.Misc.Fullbright then
        Lighting.Ambient = Config.Misc.FullbrightColor
        Lighting.OutdoorAmbient = Config.Misc.FullbrightColor
        Lighting.Brightness = 2
        Lighting.GlobalShadows = false
    end
    if Config.Misc.CustomFog then
        Lighting.FogColor = Config.Misc.FogColor
        Lighting.FogEnd = Config.Misc.FogEnd
        Lighting.FogStart = 0
    end
    if Config.Misc.CustomFOV then
        Camera.FieldOfView = Config.Misc.FOVValue
    end
end

local function applyFPSBoost()
    Lighting.GlobalShadows = false
    for _, v in ipairs(Workspace:GetDescendants()) do
        if v:IsA("ParticleEmitter") or v:IsA("Trail") or v:IsA("Beam") then
            v.Enabled = false
        elseif v:IsA("BasePart") then
            v.Material = Enum.Material.SmoothPlastic
            v.CastShadow = false
        end
    end
end

--// Auto Heal & Auto Reload (throttled)
local LastAutoCheck = 0
local function updateAutoActions()
    local now = os.clock()
    if now - LastAutoCheck < 0.35 then return end
    LastAutoCheck = now

    local char = LocalPlayer.Character
    local alive, hum = isAlive(char)
    if not alive then return end

    if Config.Misc.AutoHeal and hum.Health <= Config.Misc.AutoHealThreshold then
        local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
        local healTool = (char:FindFirstChild("bandage") or char:FindFirstChild("heal"))
            or (bp and (bp:FindFirstChild("bandage") or bp:FindFirstChild("heal")))
        if healTool then
            if healTool.Parent == bp then hum:EquipTool(healTool) end
            pcall(function() healTool:Activate() end)
        end
    end

    if Config.Misc.AutoReload then
        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            local ammo = tool:GetAttribute("Ammo") or tool:GetAttribute("ammo")
            if type(ammo) == "number" and ammo <= 0 then
                local remotes = BlasterFolder and BlasterFolder:FindFirstChild("Remotes")
                local reloadRemote = remotes and remotes:FindFirstChild("Reload")
                if reloadRemote then
                    pcall(function() reloadRemote:FireServer(tool) end)
                end
            end
        end
    end
end

--// Main Render Loop
RunService.RenderStepped:Connect(function(dt)
    Camera = Workspace.CurrentCamera
    if not Camera then return end

    refreshCaches()
    applyEnvironment()
    updateNoRecoil()
    updateAutoActions()
    if os.clock() - LastChamUpdate > 0.4 then
        LastChamUpdate = os.clock()
        if Config.Chams.Enemy or Config.Chams.Hands or Config.Chams.Weapon then
            updateChams()
        end
    end

    -- Freecam movement
    if Config.Misc.Freecam then
        local move = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += FreecamCF.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= FreecamCF.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= FreecamCF.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += FreecamCF.RightVector end
        FreecamCF = FreecamCF + move * Config.Misc.FreecamSpeed * dt
        Camera.CFrame = FreecamCF
    end

    -- FOV Circle
    if FOVCircle then
        FOVCircle.Visible = Config.Aim.ShowFOV and (Config.Aim.Aimbot or Config.Aim.SilentAim)
        FOVCircle.Radius = Config.Aim.FOV
        FOVCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    end

    -- Aimbot & Silent Aim
    local target = (Config.Aim.Aimbot or Config.Aim.SilentAim) and getClosestTarget() or nil
    if target then
        local tPos = target.Position
        if Config.Aim.Prediction and target.AssemblyLinearVelocity then
            tPos = tPos + target.AssemblyLinearVelocity * Config.Aim.PredictionFactor
        end
        SilentTargetPos = tPos
        if Config.Aim.Aimbot and not Config.Misc.Freecam then
            local desired = CFrame.lookAt(Camera.CFrame.Position, tPos)
            Camera.CFrame = Camera.CFrame:Lerp(desired, math.clamp(Config.Aim.Smoothness, 0.05, 1))
        end
    else
        SilentTargetPos = nil
    end

    -- Triggerbot
    if Config.Aim.Triggerbot then
        local ray = Camera:ViewportPointToRay(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { LocalPlayer.Character }
        local res = Workspace:Raycast(ray.Origin, ray.Direction * 500, params)
        if res and res.Instance then
            local model = res.Instance:FindFirstAncestorOfClass("Model")
            if model and model:FindFirstChildOfClass("Humanoid") then
                local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
                if tool then pcall(function() tool:Activate() end) end
            end
        end
    end

    -- ESP Render
    local myRoot = getRoot(LocalPlayer.Character)
    local function renderEntity(key, char, labelName, plr)
        if not PlayerESP[key] then PlayerESP[key] = createESPEntry() end
        local entry = PlayerESP[key]
        local icons = getIconPair(key)

        local alive, hum = isAlive(char)
        local root = getRoot(char)
        if not Config.ESP.Enabled or not alive or not root then
            hideESPEntry(entry)
            icons.Weapon.Visible = false
            icons.Armor.Visible = false
            return
        end

        local dist = myRoot and (myRoot.Position - root.Position).Magnitude or 0
        if dist > Config.ESP.MaxDistance then
            hideESPEntry(entry)
            icons.Weapon.Visible = false
            icons.Armor.Visible = false
            return
        end

        local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
        if not onScreen or pos.Z <= 0 then
            hideESPEntry(entry)
            icons.Weapon.Visible = false
            icons.Armor.Visible = false
            return
        end

        local h = math.clamp(2200 / pos.Z, 24, 320)
        local w = h * 0.58
        local x, y = pos.X - w / 2, pos.Y - h / 2

        if Config.ESP.Boxes and entry.Box then
            entry.BoxOutline.Size = Vector2.new(w, h)
            entry.BoxOutline.Position = Vector2.new(x, y)
            entry.BoxOutline.Visible = true
            entry.Box.Size = Vector2.new(w, h)
            entry.Box.Position = Vector2.new(x, y)
            entry.Box.Visible = true
        else
            if entry.Box then entry.Box.Visible = false end
            if entry.BoxOutline then entry.BoxOutline.Visible = false end
        end

        if Config.ESP.Names and entry.Name then
            entry.Name.Text = Config.ESP.Distance and string.format("%s [%.0fm]", labelName, dist) or labelName
            entry.Name.Position = Vector2.new(pos.X, y - 16)
            entry.Name.Visible = true
        elseif entry.Name then
            entry.Name.Visible = false
        end

        if Config.ESP.Health and entry.HealthBar then
            local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
            entry.HealthBg.From = Vector2.new(x - 5, y)
            entry.HealthBg.To = Vector2.new(x - 5, y + h)
            entry.HealthBg.Visible = true
            entry.HealthBar.From = Vector2.new(x - 5, y + h)
            entry.HealthBar.To = Vector2.new(x - 5, y + h - h * pct)
            entry.HealthBar.Visible = true
        else
            if entry.HealthBg then entry.HealthBg.Visible = false end
            if entry.HealthBar then entry.HealthBar.Visible = false end
        end

        local wName, wIcon = getWeaponInfo(char)
        local aName, aProt, aIcon = getArmorInfo(plr, char)
        local infoParts = {}
        if Config.ESP.Weapon then table.insert(infoParts, wName) end
        if Config.ESP.Armor then table.insert(infoParts, string.format("%s (%d%%)", aName, aProt)) end

        if #infoParts > 0 and entry.Info then
            entry.Info.Text = table.concat(infoParts, " | ")
            entry.Info.Position = Vector2.new(pos.X, y + h + 3)
            entry.Info.Visible = true
        elseif entry.Info then
            entry.Info.Visible = false
        end

        if Config.ESP.WeaponIcon and wIcon ~= "" then
            icons.Weapon.Image = wIcon
            icons.Weapon.Position = UDim2.fromOffset(pos.X - 20, y + h + 18)
            icons.Weapon.Visible = true
        else
            icons.Weapon.Visible = false
        end

        if Config.ESP.ArmorIcon and aIcon ~= "" then
            icons.Armor.Image = aIcon
            icons.Armor.Position = UDim2.fromOffset(pos.X + 2, y + h + 18)
            icons.Armor.Visible = true
        else
            icons.Armor.Visible = false
        end

        -- Skeleton
        if Config.ESP.Skeleton then
            local bones = char:FindFirstChild("UpperTorso") and R15_BONES or R6_BONES
            for i = 1, #entry.Bones do
                local line = entry.Bones[i]
                local pair = bones[i]
                if line and pair then
                    local p1, p2 = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
                    if p1 and p2 then
                        local v1 = Camera:WorldToViewportPoint(p1.Position)
                        local v2 = Camera:WorldToViewportPoint(p2.Position)
                        if v1.Z > 0 and v2.Z > 0 then
                            line.From = Vector2.new(v1.X, v1.Y)
                            line.To = Vector2.new(v2.X, v2.Y)
                            line.Visible = true
                        else
                            line.Visible = false
                        end
                    else
                        line.Visible = false
                    end
                elseif line then
                    line.Visible = false
                end
            end
        else
            for _, line in ipairs(entry.Bones) do
                if line then line.Visible = false end
            end
        end
    end

    local seenKeys = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local k = "P_" .. plr.UserId
            seenKeys[k] = true
            renderEntity(k, plr.Character, plr.Name, plr)
        end
    end
    if Config.ESP.Bots then
        for i, bot in ipairs(BotCache) do
            local k = "B_" .. i
            seenKeys[k] = true
            renderEntity(k, bot, bot.Name .. " [BOT]", nil)
        end
    end
    for k, entry in pairs(PlayerESP) do
        if not seenKeys[k] then
            hideESPEntry(entry)
            if IconPool[k] then
                IconPool[k].Weapon.Visible = false
                IconPool[k].Armor.Visible = false
            end
        end
    end

    -- Loot ESP
    for i = 1, math.max(#LootCache, #LootDrawings) do
        local item = LootCache[i]
        if item and Config.ESP.Enabled and Config.ESP.LootEnabled and myRoot then
            local dist = (myRoot.Position - item.Part.Position).Magnitude
            if dist <= Config.ESP.LootDistance then
                local pos, onScreen = Camera:WorldToViewportPoint(item.Part.Position)
                if onScreen and pos.Z > 0 then
                    if not LootDrawings[i] then
                        LootDrawings[i] = newDraw("Text", { Size = 12, Center = true, Outline = true, Color = Color3.new(1, 1, 1) })
                    end
                    if LootDrawings[i] then
                        LootDrawings[i].Text = string.format("[%s] %s (%.0fm)", item.Category, item.Name, dist)
                        LootDrawings[i].Position = Vector2.new(pos.X, pos.Y)
                        LootDrawings[i].Visible = true
                    end
                elseif LootDrawings[i] then
                    LootDrawings[i].Visible = false
                end
            elseif LootDrawings[i] then
                LootDrawings[i].Visible = false
            end
        elseif LootDrawings[i] then
            LootDrawings[i].Visible = false
        end
    end
end)

Players.PlayerRemoving:Connect(function(plr)
    local key = "P_" .. plr.UserId
    if PlayerESP[key] then
        destroyESPEntry(PlayerESP[key])
        PlayerESP[key] = nil
    end
end)

--// Minimalist Black & White Mobile UI (Ocel-hub)
local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.fromOffset(360, 420)
MainFrame.Position = UDim2.new(0.5, -180, 0.5, -210)
MainFrame.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
MainFrame.BorderColor3 = Color3.fromRGB(45, 45, 45)
MainFrame.BorderSizePixel = 1
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local UICorner = Instance.new("UICorner", MainFrame)
UICorner.CornerRadius = UDim.new(0, 8)

-- Top Bar
local TopBar = Instance.new("Frame", MainFrame)
TopBar.Size = UDim2.new(1, 0, 0, 36)
TopBar.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
TopBar.BorderSizePixel = 0
Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 8)

local Title = Instance.new("TextLabel", TopBar)
Title.Size = UDim2.new(1, -40, 1, 0)
Title.Position = UDim2.fromOffset(12, 0)
Title.BackgroundTransparency = 1
Title.Text = "OCEL-HUB"
Title.TextColor3 = Color3.new(1, 1, 1)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 14
Title.TextXAlignment = Enum.TextXAlignment.Left

local HideBtn = Instance.new("TextButton", TopBar)
HideBtn.Size = UDim2.fromOffset(28, 28)
HideBtn.Position = UDim2.new(1, -32, 0, 4)
HideBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
HideBtn.Text = "—"
HideBtn.TextColor3 = Color3.new(1, 1, 1)
HideBtn.Font = Enum.Font.GothamBold
HideBtn.TextSize = 14
Instance.new("UICorner", HideBtn).CornerRadius = UDim.new(0, 6)

-- Floating Open Pill
local OpenPill = Instance.new("TextButton", ScreenGui)
OpenPill.Size = UDim2.fromOffset(74, 30)
OpenPill.Position = UDim2.fromOffset(16, 120)
OpenPill.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
OpenPill.BorderColor3 = Color3.new(1, 1, 1)
OpenPill.Text = "OCEL"
OpenPill.TextColor3 = Color3.new(1, 1, 1)
OpenPill.Font = Enum.Font.GothamBold
OpenPill.TextSize = 12
OpenPill.Visible = false
OpenPill.Active = true
OpenPill.Draggable = true
Instance.new("UICorner", OpenPill).CornerRadius = UDim.new(0, 15)

HideBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = false
    OpenPill.Visible = true
end)
OpenPill.MouseButton1Click:Connect(function()
    MainFrame.Visible = true
    OpenPill.Visible = false
end)

-- Tabs
local TabBar = Instance.new("Frame", MainFrame)
TabBar.Size = UDim2.new(1, -16, 0, 28)
TabBar.Position = UDim2.fromOffset(8, 42)
TabBar.BackgroundTransparency = 1

local TabLayout = Instance.new("UIListLayout", TabBar)
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.Padding = UDim.new(0, 4)

local Pages = Instance.new("Frame", MainFrame)
Pages.Size = UDim2.new(1, -16, 1, -82)
Pages.Position = UDim2.fromOffset(8, 76)
Pages.BackgroundTransparency = 1

local TabPages = {}
local function createTab(name)
    local btn = Instance.new("TextButton", TabBar)
    btn.Size = UDim2.fromOffset(66, 26)
    btn.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(180, 180, 180)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 11
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

    local page = Instance.new("ScrollingFrame", Pages)
    page.Size = UDim2.fromScale(1, 1)
    page.BackgroundTransparency = 1
    page.ScrollBarThickness = 2
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.Visible = false

    local list = Instance.new("UIListLayout", page)
    list.Padding = UDim.new(0, 6)

    TabPages[name] = { Btn = btn, Page = page }
    btn.MouseButton1Click:Connect(function()
        for _, t in pairs(TabPages) do
            t.Page.Visible = false
            t.Btn.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
            t.Btn.TextColor3 = Color3.fromRGB(180, 180, 180)
        end
        page.Visible = true
        btn.BackgroundColor3 = Color3.new(1, 1, 1)
        btn.TextColor3 = Color3.new(0, 0, 0)
    end)
    return page
end

local function addToggle(page, text, initial, callback)
    local row = Instance.new("TextButton", page)
    row.Size = UDim2.new(1, -4, 0, 32)
    row.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    row.Text = ""
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel", row)
    lbl.Size = UDim2.new(1, -48, 1, 0)
    lbl.Position = UDim2.fromOffset(10, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.new(1, 1, 1)
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local ind = Instance.new("Frame", row)
    ind.Size = UDim2.fromOffset(16, 16)
    ind.Position = UDim2.new(1, -26, 0.5, -8)
    ind.BackgroundColor3 = initial and Color3.new(1, 1, 1) or Color3.fromRGB(45, 45, 45)
    Instance.new("UICorner", ind).CornerRadius = UDim.new(0, 4)

    local state = initial
    row.MouseButton1Click:Connect(function()
        state = not state
        ind.BackgroundColor3 = state and Color3.new(1, 1, 1) or Color3.fromRGB(45, 45, 45)
        callback(state)
    end)
end

local function addButton(page, text, callback)
    local btn = Instance.new("TextButton", page)
    btn.Size = UDim2.new(1, -4, 0, 32)
    btn.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    btn.Text = text
    btn.TextColor3 = Color3.new(1, 1, 1)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    btn.MouseButton1Click:Connect(callback)
end

--// Floating Interactive Quick Buttons
local QuickButtonsFolder = Instance.new("Folder", ScreenGui)
QuickButtonsFolder.Name = "QuickButtons"

local function createQuickButton(name, posOffset, getState, setState)
    local b = Instance.new("TextButton", QuickButtonsFolder)
    b.Size = UDim2.fromOffset(92, 32)
    b.Position = posOffset
    b.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
    b.BorderColor3 = Color3.new(1, 1, 1)
    b.Text = name .. ": OFF"
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.Visible = false
    b.Active = true
    b.Draggable = true
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 16)

    b.MouseButton1Click:Connect(function()
        local ns = not getState()
        setState(ns)
        b.Text = name .. (ns and ": ON" or ": OFF")
        b.BackgroundColor3 = ns and Color3.new(1, 1, 1) or Color3.fromRGB(15, 15, 15)
        b.TextColor3 = ns and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
    end)
    return b
end

local qbAim = createQuickButton("AIM", UDim2.fromOffset(16, 170), function() return Config.Aim.Aimbot end, function(v) Config.Aim.Aimbot = v end)
local qbSilent = createQuickButton("SILENT", UDim2.fromOffset(16, 210), function() return Config.Aim.SilentAim end, function(v) Config.Aim.SilentAim = v end)
local qbFreecam = createQuickButton("FREECAM", UDim2.fromOffset(16, 250), function() return Config.Misc.Freecam end, toggleFreecam)
local qbTrig = createQuickButton("TRIGGER", UDim2.fromOffset(16, 290), function() return Config.Aim.Triggerbot end, function(v) Config.Aim.Triggerbot = v end)

--// Populate Tabs
local pESP = createTab("ESP")
addToggle(pESP, "ESP Master", Config.ESP.Enabled, function(v) Config.ESP.Enabled = v end)
addToggle(pESP, "Boxes", Config.ESP.Boxes, function(v) Config.ESP.Boxes = v end)
addToggle(pESP, "Skeleton", Config.ESP.Skeleton, function(v) Config.ESP.Skeleton = v end)
addToggle(pESP, "Names + Distance", Config.ESP.Names, function(v) Config.ESP.Names = v end)
addToggle(pESP, "Health Bar", Config.ESP.Health, function(v) Config.ESP.Health = v end)
addToggle(pESP, "Weapon + Icon", Config.ESP.Weapon, function(v) Config.ESP.Weapon = v Config.ESP.WeaponIcon = v end)
addToggle(pESP, "Armor + Icon", Config.ESP.Armor, function(v) Config.ESP.Armor = v Config.ESP.ArmorIcon = v end)
addToggle(pESP, "Bots / NPCs", Config.ESP.Bots, function(v) Config.ESP.Bots = v end)
addToggle(pESP, "Loot & Airdrops", Config.ESP.LootEnabled, function(v) Config.ESP.LootEnabled = v end)

local pAIM = createTab("AIM")
addToggle(pAIM, "Aimbot", Config.Aim.Aimbot, function(v) Config.Aim.Aimbot = v end)
addToggle(pAIM, "Silent Aim", Config.Aim.SilentAim, function(v) Config.Aim.SilentAim = v end)
addToggle(pAIM, "Prediction", Config.Aim.Prediction, function(v) Config.Aim.Prediction = v end)
addToggle(pAIM, "Triggerbot", Config.Aim.Triggerbot, function(v) Config.Aim.Triggerbot = v end)
addToggle(pAIM, "Show FOV Circle", Config.Aim.ShowFOV, function(v) Config.Aim.ShowFOV = v end)

local pMISC = createTab("MISC")
addToggle(pMISC, "No Recoil", Config.Misc.NoRecoil, function(v) Config.Misc.NoRecoil = v end)
addToggle(pMISC, "No Spread", Config.Misc.NoSpread, function(v) Config.Misc.NoSpread = v end)
addToggle(pMISC, "Fullbright", Config.Misc.Fullbright, function(v) Config.Misc.Fullbright = v end)
addToggle(pMISC, "Custom Fog", Config.Misc.CustomFog, function(v) Config.Misc.CustomFog = v end)
addToggle(pMISC, "Custom FOV (90)", Config.Misc.CustomFOV, function(v) Config.Misc.CustomFOV = v end)
addToggle(pMISC, "Freecam", Config.Misc.Freecam, toggleFreecam)
addToggle(pMISC, "Auto Heal (Bandage/Heal)", Config.Misc.AutoHeal, function(v) Config.Misc.AutoHeal = v end)
addToggle(pMISC, "Auto Reload", Config.Misc.AutoReload, function(v) Config.Misc.AutoReload = v end)
addButton(pMISC, "Apply FPS Boost", applyFPSBoost)

local pCHAMS = createTab("CHAMS")
addToggle(pCHAMS, "Enemy Chams", Config.Chams.Enemy, function(v) Config.Chams.Enemy = v updateChams() end)
addToggle(pCHAMS, "My Hands Chams", Config.Chams.Hands, function(v) Config.Chams.Hands = v updateChams() end)
addToggle(pCHAMS, "My Weapon Chams", Config.Chams.Weapon, function(v) Config.Chams.Weapon = v updateChams() end)

local pBTNS = createTab("BUTTONS")
addToggle(pBTNS, "Quick Button: Aimbot", false, function(v) qbAim.Visible = v end)
addToggle(pBTNS, "Quick Button: Silent Aim", false, function(v) qbSilent.Visible = v end)
addToggle(pBTNS, "Quick Button: Freecam", false, function(v) qbFreecam.Visible = v end)
addToggle(pBTNS, "Quick Button: Triggerbot", false, function(v) qbTrig.Visible = v end)

-- Open first tab by default
TabPages["ESP"].Page.Visible = true
TabPages["ESP"].Btn.BackgroundColor3 = Color3.new(1, 1, 1)
TabPages["ESP"].Btn.TextColor3 = Color3.new(0, 0, 0)
