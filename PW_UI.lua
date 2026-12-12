local UI = {}

function UI.create(dependencies)
    assert(type(dependencies) == "table", "UI dependencies are required")
    local LocalPlayer = assert(dependencies.LocalPlayer, "LocalPlayer is required")
    local Players = assert(dependencies.Players, "Players is required")
    local ReplicatedStorage = assert(dependencies.ReplicatedStorage, "ReplicatedStorage is required")
    local HttpService = assert(dependencies.HttpService, "HttpService is required")
    local httpRequest = dependencies.httpRequest
    local UserInputService = assert(dependencies.UserInputService, "UserInputService is required")
    local SETTINGS = assert(dependencies.settings, "settings table is required")
    local GOAL_BAR_COLOR_ORDER = {"green", "pink", "yellow", "blue", "red"}
    local GOAL_BAR_COLORS = {
        green = {label = "Green", rgb = "rgb(104,210,142)", swatch = Color3.fromRGB(104, 210, 142)},
        pink = {label = "Pink", rgb = "rgb(243,147,200)", swatch = Color3.fromRGB(243, 147, 200)},
        yellow = {label = "Yellow", rgb = "rgb(255,217,96)", swatch = Color3.fromRGB(255, 217, 96)},
        blue = {label = "Blue", rgb = "rgb(112,182,246)", swatch = Color3.fromRGB(112, 182, 246)},
        red = {label = "Red", rgb = "rgb(242,125,130)", swatch = Color3.fromRGB(242, 125, 130)},
    }
    local ConfigModule = assert(dependencies.ConfigModule, "config module is required")
    local SpinFeature = assert(dependencies.SpinFeature, "spin feature is required")
    local DEFAULT_BOOTH_TEXT = assert(dependencies.defaultBoothText, "default booth text is required")
    local notify = assert(dependencies.notify, "notification function is required")
    local parseAmount = assert(dependencies.parseAmount, "amount parser is required")
    local parseRangeGlobal = assert(dependencies.parseRangeGlobal, "range parser is required")
    local claimBooth = assert(dependencies.claimBooth, "booth claim function is required")
    local getCurrentDonationStat = assert(dependencies.getCurrentDonationStat, "donation stat getter is required")
    local disableAntiAfk = assert(dependencies.disableAntiAfk, "anti-AFK disable function is required")
    local enableAntiAfk = assert(dependencies.enableAntiAfk, "anti-AFK enable function is required")
    local ensureQueuedScript = assert(dependencies.ensureQueuedScript, "teleport queue function is required")
    local postWebhookEvent = assert(dependencies.postWebhookEvent, "webhook function is required")
    local resolveDonationDonor = assert(dependencies.resolveDonationDonor, "donor resolver is required")
    local sendPlainWebhook = assert(dependencies.sendPlainWebhook, "plain webhook function is required")
    local serverHopNow = assert(dependencies.serverHopNow, "server-hop function is required")
    local serverSearchAttempt = assert(dependencies.serverSearchAttempt, "server-search function is required")
    local resetServerHopAttemptCount = dependencies.resetServerHopAttemptCount
    local simulateTouchTapPulse = assert(dependencies.simulateTouchTapPulse, "touch pulse function is required")
    local startDonationMonitor = assert(dependencies.startDonationMonitor, "donation monitor starter is required")
    local stopDonationMonitor = assert(dependencies.stopDonationMonitor, "donation monitor stop function is required")
    local clearDonationJumps = assert(dependencies.clearDonationJumps, "donation jump queue clearer is required")
    local ServerHopUIModule = assert(dependencies.ServerHopUIModule, "Server Hop UI module is required")
    local WebhookUIModule = assert(dependencies.WebhookUIModule, "Webhook UI module is required")

    do
        local playerGui = assert(dependencies.playerGui or LocalPlayer:FindFirstChildOfClass("PlayerGui")
            or LocalPlayer:WaitForChild("PlayerGui", 6), "PlayerGui is not available")
        do
            local Http = HttpService
            local CONFIG_PATH = "pls_wait_config.json"

            local serverStayTime = SETTINGS.serverStayTime or 30
            local hopRangeText = SETTINGS.hopRange or "19-22"
            local autoUpdateBoothText = SETTINGS.autoUpdateBoothText == true
            local function parseRange(str)
                if not str or type(str) ~= "string" then return nil end
                local normalized = str:lower():gsub("%s+", "")
                if normalized == "any" or normalized == "" then return 1, 24 end
                local a,b = str:match("%s*(%d+)%s*%-%s*(%d+)%s*")
                if a and b then
                    local mn, mx = tonumber(a), tonumber(b)
                    if not mn or not mx or mn < 1 or mx > 24 or mx < mn then return nil end
                    return mn, mx
                end
                local single = str:match("%s*(%d+)%s*")
                if single then
                    local minimum = tonumber(single)
                    if not minimum or minimum < 1 or minimum > 24 then return nil end
                    return minimum, 24
                end
                return nil
            end
            local autoServerHopEnabled = false
            local autoServerHopTask = nil
            local manualHopRunning = false
            local manualHopTask = nil
            local ConfigStore = ConfigModule.create({
                HttpService = Http,
                settings = SETTINGS,
                path = CONFIG_PATH,
                readFile = readfile or (syn and syn.read_file),
                writeFile = writefile or (syn and syn.write_file),
                isFile = isfile,
                getRuntimeState = function()
                    return {
                        hopRange = hopRangeText,
                        serverStayTime = serverStayTime,
                        autoUpdateBoothText = autoUpdateBoothText,
                        autoServerHop = autoServerHopEnabled,
                        goalBarEnabled = SETTINGS.goalBarEnabled,
                        goalBarTarget = SETTINGS.goalBarTarget,
                        goalBarColor = SETTINGS.goalBarColor,
                    }
                end,
                applyRuntimeState = function(decoded)
                    hopRangeText = decoded.hopRange or hopRangeText
                    SETTINGS.hopRange = hopRangeText
                    serverStayTime = tonumber(decoded.serverStayTime) or serverStayTime
                    if decoded.autoUpdateBoothText ~= nil then
                        autoUpdateBoothText = decoded.autoUpdateBoothText == true
                        SETTINGS.autoUpdateBoothText = autoUpdateBoothText
                    else
                        autoUpdateBoothText = false
                        SETTINGS.autoUpdateBoothText = false
                    end
                    if decoded.autoServerHop ~= nil then
                        autoServerHopEnabled = decoded.autoServerHop
                    end
                    if decoded.goalBarEnabled ~= nil then SETTINGS.goalBarEnabled = decoded.goalBarEnabled end
                    SETTINGS.goalBarTarget = tonumber(decoded.goalBarTarget) or SETTINGS.goalBarTarget
                    local goalBarColor = tostring(decoded.goalBarColor or ""):lower()
                    if GOAL_BAR_COLORS[goalBarColor] then SETTINGS.goalBarColor = goalBarColor end
                end,
            })

            local function SaveSettings()
                SETTINGS.hopRange = hopRangeText
                local saved, saveError = ConfigStore.save()
                if not saved then
                    warn("[PLS WAIT] Could not save settings:", saveError)
                end
            end

            local function LoadSettings()
                local loaded, loadError = ConfigStore.load()
                if loaded then
                    print("[PLS WAIT] Settings loaded successfully from " .. CONFIG_PATH .. ".")
                elseif loadError == "not-found" then
                    print("[PLS WAIT] No saved settings found; using defaults.")
                    -- Persist first-run defaults so subsequent launches count as existing users.
                    SaveSettings()
                else
                    warn("[PLS WAIT] Could not load saved settings:", loadError)
                end
            end

            local function setAnonymousModeEnabled(enabled)
                -- Keep the requested path as a game-version check; the LocalScript itself is not callable.
                local pathOk, notificationScript = pcall(function()
                    return game:GetService("Players").LocalPlayer.PlayerGui.Notifications.NotifHolder.LocalScript
                end)
                if not pathOk or not notificationScript or not notificationScript:IsA("LocalScript") then
                    warn("[PLS WAIT] Notifications.NotifHolder.LocalScript was not found; continuing through ChangeSettings.")
                end

                local event = ReplicatedStorage:FindFirstChild("ChangeSettings")
                if typeof(event) ~= "Instance" or not event:IsA("RemoteEvent") then
                    return false, "The game's ChangeSettings remote is unavailable."
                end
                local fired, fireError = pcall(function()
                    event:FireServer("anonymous", enabled == true)
                end)
                if not fired then return false, tostring(fireError) end
                return true
            end


            pcall(function()
                if type(_G) == "table" and type(_G.__PLS_WAIT_CONFIG) == "table" then
                    local cfg = _G.__PLS_WAIT_CONFIG
                    if cfg.webhookToggle ~= nil then SETTINGS.webhookToggle = cfg.webhookToggle end
                    if cfg.serverJoinAlerts ~= nil then SETTINGS.serverJoinAlerts = cfg.serverJoinAlerts == true end
                    SETTINGS.webhookUrl = cfg.webhookUrl or SETTINGS.webhookUrl
                    if cfg.fpsLimit ~= nil then SETTINGS.fpsLimit = cfg.fpsLimit end
                    if cfg.boothPositionPreference ~= nil then SETTINGS.boothPositionPreference = cfg.boothPositionPreference end
                    if cfg.gamepassId ~= nil then SETTINGS.gamepassId = tostring(cfg.gamepassId) end
                    if cfg.claimPrice ~= nil then SETTINGS.claimPrice = tostring(cfg.claimPrice) end
                    if cfg.autoClaimPendingRobux ~= nil then SETTINGS.autoClaimPendingRobux = cfg.autoClaimPendingRobux end
                    if cfg.autoClaimDailyRewards ~= nil then SETTINGS.autoClaimDailyRewards = cfg.autoClaimDailyRewards == true end
                    SETTINGS.autoClaimThreshold = tonumber(cfg.autoClaimThreshold) or SETTINGS.autoClaimThreshold
                    if cfg.autoUpdateBoothText ~= nil then
                        autoUpdateBoothText = cfg.autoUpdateBoothText == true
                        SETTINGS.autoUpdateBoothText = autoUpdateBoothText
                    end
                    if cfg.antiAfk ~= nil then SETTINGS.antiAfk = cfg.antiAfk end
                    if cfg.anonymousMode ~= nil then SETTINGS.anonymousMode = cfg.anonymousMode == true end
                    if cfg.disableDonoEffects ~= nil then SETTINGS.disableDonoEffects = cfg.disableDonoEffects == true end
                    if cfg.donationEmoteEnabled ~= nil then SETTINGS.donationEmoteEnabled = cfg.donationEmoteEnabled == true end
                    if cfg.touchPreventAFK ~= nil then SETTINGS.touchPreventAFK = cfg.touchPreventAFK end
                    serverStayTime = tonumber(cfg.serverStayTime) or serverStayTime
                    if cfg.persistToggles ~= nil then SETTINGS.persistToggles = cfg.persistToggles end
                    if cfg.spinSet ~= nil then SETTINGS.spinSet = cfg.spinSet end
                    if cfg.spinOnDonation ~= nil then SETTINGS.spinSet = cfg.spinOnDonation end
                    if cfg.spinSpeedMultiplier ~= nil then SETTINGS.spinSpeedMultiplier = cfg.spinSpeedMultiplier end
                    if cfg.helicopterEnabled ~= nil then SETTINGS.helicopterEnabled = cfg.helicopterEnabled end
                    if cfg.robuxLap ~= nil then SETTINGS.robuxLap = cfg.robuxLap end
                    if cfg.jumpOnDonation ~= nil then SETTINGS.jumpOnDonation = cfg.jumpOnDonation == true end
                    if cfg.populationHopper ~= nil then SETTINGS.populationHopper = cfg.populationHopper end
                    if cfg.populationThreshold ~= nil then SETTINGS.populationThreshold = cfg.populationThreshold end
                    if cfg.goalBarEnabled ~= nil then SETTINGS.goalBarEnabled = cfg.goalBarEnabled end
                    if cfg.goalBarTarget ~= nil then SETTINGS.goalBarTarget = tonumber(cfg.goalBarTarget) end
                    local goalBarColor = tostring(cfg.goalBarColor or ""):lower()
                    if GOAL_BAR_COLORS[goalBarColor] then SETTINGS.goalBarColor = goalBarColor end
                    -- follow-on-donation setting removed from queued config
                    hopRangeText = cfg.hopRange or hopRangeText
                    SETTINGS.hopRange = hopRangeText
                    SETTINGS.emoteId = cfg.emoteId or SETTINGS.emoteId
                    SETTINGS.boothText = cfg.boothText or SETTINGS.boothText
                    if cfg.staffHop ~= nil then SETTINGS.staffHop = cfg.staffHop end
                    if cfg.friendHop ~= nil then SETTINGS.friendHop = cfg.friendHop end
                    if cfg.userHop ~= nil then SETTINGS.userHop = cfg.userHop == true end
                    if cfg.autoHopSearchSource ~= nil then
                        SETTINGS.autoHopSearchSource = cfg.autoHopSearchSource == "ingame" and "ingame" or "roblox"
                    end
                    if cfg.voiceHopEnabled ~= nil then SETTINGS.voiceHopEnabled = cfg.voiceHopEnabled == true end
                    if cfg.voiceHopChance ~= nil and ConfigModule.normalizeVoiceHopChance then
                        SETTINGS.voiceHopChance = ConfigModule.normalizeVoiceHopChance(cfg.voiceHopChance)
                    end
                    if cfg.chatAutoThankYou ~= nil then SETTINGS.chatAutoThankYou = cfg.chatAutoThankYou end
                    if cfg.thankYouMessages ~= nil and type(cfg.thankYouMessages) == "table" then SETTINGS.thankYouMessages = cfg.thankYouMessages end
                    if cfg.autoServerHop ~= nil then autoServerHopEnabled = cfg.autoServerHop end
                    if type(cfg.pendingServerHopWebhook) == "table" then
                        SETTINGS.pendingServerHopWebhook = cfg.pendingServerHopWebhook
                    end
                    -- legacy spin settings ignored from queued config
                    _G.__PLS_WAIT_CONFIG = nil
                end
            end)

            local function setDonationEventsEnabled(enabled)
                local event = ReplicatedStorage:FindFirstChild("ChangeSettings") or ReplicatedStorage:WaitForChild("ChangeSettings", 5)
                if not event or not event:IsA("RemoteEvent") then
                    return false, "The game's ChangeSettings remote is unavailable."
                end
                local sent, sendError = pcall(function()
                    event:FireServer("donationEvents", enabled == true)
                end)
                if not sent then return false, tostring(sendError) end
                return true
            end
            LoadSettings()
            if SETTINGS.disableDonoEffects then
                task.defer(function()
                    local applied, applyError = setDonationEventsEnabled(false)
                    if not applied then warn("[PLS WAIT] Could not restore Disable Dono Effects:", applyError) end
                end)
            end
            if SETTINGS.anonymousMode then
                task.defer(function()
                    local applied, applyError = setAnonymousModeEnabled(true)
                    if not applied then
                        warn("[PLS WAIT] Could not restore Anonymous Mode:", applyError)
                    end
                end)
            end
            -- FPS caps are provided by some executors, not by the standard Roblox client API.
            local function normalizeFpsLimit(value)
                local fps = tonumber(value)
                if not fps or fps ~= math.floor(fps) or fps < 5 or fps > 1000 then return nil end
                return fps
            end
            local function applyFpsLimit(value)
                local setter
                pcall(function() setter = setfpscap end)
                if type(setter) ~= "function" then
                    local env
                    pcall(function() if type(getgenv) == "function" then env = getgenv() end end)
                    if type(env) == "table" then setter = env.setfpscap end
                end
                if type(setter) ~= "function" then
                    return false, "This executor does not expose setfpscap."
                end
                return pcall(setter, value)
            end
            if SETTINGS.fpsLimit then
                local savedFpsLimit = normalizeFpsLimit(SETTINGS.fpsLimit)
                if savedFpsLimit then
                    SETTINGS.fpsLimit = savedFpsLimit
                    local applied, applyError = applyFpsLimit(savedFpsLimit)
                    if not applied then warn("[PLS WAIT] Could not apply saved FPS limit:", applyError) end
                end
            end
            -- (initialization guard will be checked after SharedEnv is defined)
            local TweenService = game:GetService("TweenService")
            -- Provide a small UI helper used by buttons
            local UI_FONT = Enum.Font.BuilderSansBold
            local UI_COLORS = {
                background = Color3.fromRGB(29, 29, 29),
                panel = Color3.fromRGB(39, 39, 39),
                surface = Color3.fromRGB(56, 56, 56),
                input = Color3.fromRGB(45, 45, 45),
                active = Color3.fromRGB(82, 82, 82),
                edge = Color3.fromRGB(89, 89, 89),
                text = Color3.fromRGB(244, 244, 244),
                muted = Color3.fromRGB(181, 181, 181),
                highlight = Color3.fromRGB(221, 221, 221),
                badge = Color3.fromRGB(48, 48, 48),
                badgeText = Color3.fromRGB(227, 227, 227),
                badgeEdge = Color3.fromRGB(107, 107, 107),
                titleTop = Color3.fromRGB(71, 71, 71),
                titleBottom = Color3.fromRGB(52, 52, 52),
            }
            local function readToggleState(button)
                local text = button.Text:upper()
                if text == "ON" or text:match(": ON$") then return true end
                if text == "OFF" or text:match(": OFF$") then return false end
                return nil
            end
            local function buttonUsesActiveColor(button)
                return button:GetAttribute("WinterSelected") == true or readToggleState(button) == true
            end
            local function addButtonSounds(screen)
                local clickId = "rbxassetid://139719503904449"
                local toggleId = "rbxassetid://100772509583336"
                local function makeSound(name, assetId, volume, speed)
                    local sound = Instance.new("Sound")
                    sound.Name = name
                    sound.SoundId = assetId
                    sound.Volume = volume
                    sound.PlaybackSpeed = speed or 1
                    sound.Parent = screen
                    return sound
                end

                local hoverSound = makeSound("ButtonHover", clickId, 1.25)
                local actionSound = makeSound("ButtonTap", clickId, 2.10)
                local toggleSound = makeSound("SettingToggle", toggleId, 2.50)
                local fallback = makeSound("ButtonSoundFallback", "rbxasset://sounds/volume_slider.ogg", 0.35, 1.5)
                local sounds = {hoverSound, actionSound, toggleSound, fallback}
                task.defer(function()
                    if not screen.Parent then return end
                    pcall(function() game:GetService("ContentProvider"):PreloadAsync(sounds) end)
                end)

                local playingSound
                local currentEffect
                local function play(sound)
                    if playingSound then playingSound:Stop() end
                    playingSound = sound.IsLoaded and sound or fallback
                    currentEffect = sound
                    if playingSound == fallback then fallback.Volume = sound.Volume end
                    playingSound:Play()
                end
                local lastHoverAt = -math.huge
                local lastActionAt = -math.huge
                local connected = setmetatable({}, {__mode = "k"})
                local function connectButton(button)
                    if not button:IsA("GuiButton") or connected[button] then return end
                    connected[button] = true
                    button.MouseEnter:Connect(function()
                        if not screen.Enabled or not button.Visible or not button.Interactable then return end
                        if currentEffect ~= hoverSound and playingSound and playingSound.IsPlaying then return end
                        local now = os.clock()
                        if now - lastHoverAt < 0.12 or now - lastActionAt < 0.18 then return end
                        lastHoverAt = now
                        play(hoverSound)
                    end)
                    local enabled
                    if button:IsA("TextButton") then enabled = readToggleState(button) end
                    if enabled == nil then
                        button.Activated:Connect(function()
                            if screen.Enabled and button:IsDescendantOf(screen) then
                                local now = os.clock()
                                if currentEffect == toggleSound and playingSound.IsPlaying and now - lastActionAt < 0.06 then return end
                                lastActionAt = now
                                play(actionSound)
                            end
                        end)
                        return
                    end
                    button:GetPropertyChangedSignal("Text"):Connect(function()
                        local nextEnabled = readToggleState(button)
                        if nextEnabled == nil or nextEnabled == enabled then return end
                        enabled = nextEnabled
                        if not screen.Enabled or not button:IsDescendantOf(screen) then return end
                        lastActionAt = os.clock()
                        play(toggleSound)
                    end)
                end
                for _, object in ipairs(screen:GetDescendants()) do
                    connectButton(object)
                end
                screen.DescendantAdded:Connect(connectButton)
            end
            local function applyThemeStyle(object)
                pcall(function()
                    if object:IsA("TextLabel") then
                        object.Font = UI_FONT
                        if object.Name == "LiveUsersTracker" then
                            object.TextColor3 = UI_COLORS.badgeText
                            object.BackgroundColor3 = UI_COLORS.badge
                        else
                            object.TextColor3 = (object.Name == "FeatureHint" or object.Name == "SidebarTitle") and UI_COLORS.muted or UI_COLORS.text
                            if object.BackgroundTransparency < 1 then object.BackgroundColor3 = UI_COLORS.surface end
                        end
                    elseif object:IsA("TextButton") then
                        object.Font = UI_FONT
                        if object.Name == "GoalColorOption" then
                            local color = GOAL_BAR_COLORS[object:GetAttribute("GoalBarColor")]
                            object.TextColor3 = UI_COLORS.background
                            object.BackgroundColor3 = color and color.swatch or UI_COLORS.surface
                        else
                            object.TextColor3 = UI_COLORS.text
                            object.BackgroundColor3 = buttonUsesActiveColor(object) and UI_COLORS.active or UI_COLORS.surface
                        end
                    elseif object:IsA("TextBox") then
                        object.Font = UI_FONT
                        object.TextColor3 = UI_COLORS.text
                        object.BackgroundColor3 = UI_COLORS.input
                        object.PlaceholderColor3 = UI_COLORS.muted
                    elseif object:IsA("ImageButton") then
                        object.BackgroundColor3 = UI_COLORS.background
                    elseif object:IsA("Frame") and object.BackgroundTransparency < 1 then
                        if object:GetAttribute("SettingsControlVisual") or object.Name == "TitleBar" then return end
                        object.BackgroundColor3 = object.Name == "TapRipple" and UI_COLORS.highlight
                            or object.Name == "MainFrame" and UI_COLORS.background
                            or object.Name == "TabAccent" and UI_COLORS.highlight or UI_COLORS.panel
                    elseif object:IsA("UIStroke") then
                        if object.Parent and object.Parent.Name == "GoalColorOption" then
                            local selected = object.Parent:GetAttribute("GoalColorSelected") == true
                            object.Color = selected and UI_COLORS.text or UI_COLORS.edge
                            object.Thickness = selected and 2 or 1
                        else
                            object.Color = object.Parent and object.Parent.Name == "LiveUsersTracker" and UI_COLORS.badgeEdge
                                or object.Parent and object.Parent.Name == "TabButton" and object.Parent:GetAttribute("WinterSelected") and UI_COLORS.highlight
                                or UI_COLORS.edge
                        end
                    elseif object:IsA("UIGradient") then
                        if object.Parent and object.Parent.Name == "TitleBar" then
                            object.Color = ColorSequence.new(UI_COLORS.titleTop, UI_COLORS.titleBottom)
                        else
                            object.Color = ColorSequence.new(UI_COLORS.panel, UI_COLORS.background)
                        end
                    end
                end)
            end
            local function applyTheme(root)
                for _, object in ipairs(root:GetDescendants()) do
                    applyThemeStyle(object)
                end
                root.DescendantAdded:Connect(applyThemeStyle)
            end
            local function styleButton(btn, accentColor)
                if not btn then return end
                pcall(function()
                    btn.AutoButtonColor = false
                    btn.Font = UI_FONT
                    btn.TextSize = math.clamp(btn.TextSize, 15, 17)
                    local function baseColor()
                        if btn.Name == "GoalColorOption" then
                            local color = GOAL_BAR_COLORS[btn:GetAttribute("GoalBarColor")]
                            if color then return color.swatch end
                        end
                        return buttonUsesActiveColor(btn) and UI_COLORS.active or UI_COLORS.surface
                    end
                    local base = baseColor()
                    local colorTween
                    btn.BackgroundColor3 = base
                    local function refreshBase()
                        base = baseColor()
                        if colorTween then colorTween:Cancel() end
                        btn.BackgroundColor3 = base
                    end
                    btn:GetAttributeChangedSignal("WinterSelected"):Connect(refreshBase)
                    btn:GetPropertyChangedSignal("Text"):Connect(function()
                        task.defer(function()
                            if btn.Parent then refreshBase() end
                        end)
                    end)
                    local corner = btn:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
                    corner.CornerRadius = UDim.new(0, (btn.Text == "ON" or btn.Text == "OFF") and 12 or 6)
                    corner.Parent = btn
                    local stroke = btn:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
                    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                    stroke.Thickness = 1
                    stroke.Transparency = 0.18
                    stroke.Color = UI_COLORS.edge
                    stroke.Parent = btn
                    if not btn:IsA("TextButton") then return end
                    local function tint(color, duration)
                        if colorTween then colorTween:Cancel() end
                        colorTween = TweenService:Create(btn, TweenInfo.new(duration, Enum.EasingStyle.Quad), {BackgroundColor3 = color})
                        colorTween:Play()
                    end
                    btn.InputBegan:Connect(function(input)
                        if input.UserInputType ~= Enum.UserInputType.MouseButton1
                            and input.UserInputType ~= Enum.UserInputType.Touch then return end
                        tint(base:Lerp(UI_COLORS.highlight, 0.18), 0.08)
                        local point = Vector2.new(input.Position.X, input.Position.Y) - btn.AbsolutePosition
                        local diameter = math.max(btn.AbsoluteSize.X, btn.AbsoluteSize.Y) * 2
                        if diameter <= 0 then return end
                        local ripple = Instance.new("Frame")
                        ripple.Name = "TapRipple"
                        ripple.Size = UDim2.fromOffset(0, 0)
                        ripple.Position = UDim2.fromOffset(math.clamp(point.X, 0, btn.AbsoluteSize.X), math.clamp(point.Y, 0, btn.AbsoluteSize.Y))
                        ripple.AnchorPoint = Vector2.new(0.5, 0.5)
                        ripple.BackgroundColor3 = UI_COLORS.highlight
                        ripple.BackgroundTransparency = 0.7
                        ripple.BorderSizePixel = 0
                        ripple.ZIndex = btn.ZIndex + 1
                        ripple.Parent = btn
                        local round = Instance.new("UICorner")
                        round.CornerRadius = UDim.new(1, 0)
                        round.Parent = ripple
                        btn.ClipsDescendants = true
                        local wave = TweenService:Create(ripple, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                            Size = UDim2.fromOffset(diameter, diameter), BackgroundTransparency = 1,
                        })
                        wave.Completed:Connect(function() ripple:Destroy() end)
                        wave:Play()
                    end)
                    btn.InputEnded:Connect(function(input)
                        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                            tint(base, 0.16)
                        end
                    end)
                    btn.MouseEnter:Connect(function() tint(base:Lerp(UI_COLORS.highlight, 0.07), 0.16) end)
                    btn.MouseLeave:Connect(function() tint(base, 0.16) end)
                end)
            end

            local function createSettingsPage(panel, title)
                local function rounded(object, radius)
                    local corner = Instance.new("UICorner")
                    corner.CornerRadius = UDim.new(0, radius)
                    corner.Parent = object
                end
                local function label(parent, value, size)
                    local text = Instance.new("TextLabel")
                    text.BackgroundTransparency = 1
                    text.Font = UI_FONT
                    text.Text = value
                    text.TextSize = size
                    text.TextXAlignment = Enum.TextXAlignment.Left
                    text.Parent = parent
                    return text
                end

                local heading = label(panel, title, 21)
                heading.Position = UDim2.fromOffset(14, 6)
                heading.Size = UDim2.new(1, -28, 0, 34)

                local scroll = Instance.new("ScrollingFrame")
                scroll.Name = "SettingsScroll"
                scroll.Position = UDim2.fromOffset(0, 44)
                scroll.Size = UDim2.new(1, 0, 1, -44)
                scroll.BackgroundTransparency = 1
                scroll.BorderSizePixel = 0
                scroll.CanvasSize = UDim2.fromOffset(0, 0)
                scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
                scroll.ScrollingDirection = Enum.ScrollingDirection.Y
                scroll.ScrollBarThickness = 4
                scroll.ScrollBarImageColor3 = UI_COLORS.edge
                scroll.Parent = panel

                local padding = Instance.new("UIPadding")
                padding.PaddingLeft = UDim.new(0, 12)
                padding.PaddingRight = UDim.new(0, 14)
                padding.PaddingBottom = UDim.new(0, 12)
                padding.Parent = scroll
                local list = Instance.new("UIListLayout")
                list.SortOrder = Enum.SortOrder.LayoutOrder
                list.Padding = UDim.new(0, 8)
                list.Parent = scroll

                local function row(order, titleText, description, controlWidth, height)
                    local card = Instance.new("Frame")
                    card.Name = "SettingsRow"
                    card:SetAttribute("SettingsControlVisual", true)
                    card.LayoutOrder = order
                    card.Size = UDim2.new(1, 0, 0, height or 66)
                    card.BackgroundColor3 = UI_COLORS.background
                    card.BorderSizePixel = 0
                    rounded(card, 9)
                    card.Parent = scroll

                    local nameLabel = label(card, titleText, 16)
                    nameLabel.Position = UDim2.fromOffset(12, 7)
                    nameLabel.Size = UDim2.new(1, -(controlWidth or 0) - 32, 0, 22)
                    local hint
                    if description then
                        hint = label(card, description, 12)
                        hint.Font = Enum.Font.BuilderSansMedium
                        hint.Name = "FeatureHint"
                        hint.Position = UDim2.fromOffset(12, 30)
                        hint.Size = UDim2.new(1, -(controlWidth or 0) - 32, 0, 29)
                        hint.TextWrapped = true
                        hint.TextYAlignment = Enum.TextYAlignment.Top
                    end
                    return card, nameLabel, hint
                end

                local function place(control, card, width, height)
                    control.AnchorPoint = Vector2.new(1, 0.5)
                    control.Position = UDim2.new(1, -12, 0.5, 0)
                    control.Size = UDim2.fromOffset(width, height or 34)
                    control.Parent = card
                    if control:IsA("TextBox") then
                        control.TextSize = 16
                        control.TextXAlignment = Enum.TextXAlignment.Center
                        rounded(control, 7)
                    end
                end

                local function switch(button, card)
                    place(button, card, 74, 34)
                    button.TextTransparency = 1
                    button.BackgroundTransparency = 1
                    button.BorderSizePixel = 0
                    button.AutoButtonColor = false

                    local track = Instance.new("Frame")
                    track.Name = "SwitchTrack"
                    track:SetAttribute("SettingsControlVisual", true)
                    track.Size = UDim2.fromScale(1, 1)
                    track.BorderSizePixel = 0
                    track.ZIndex = button.ZIndex + 1
                    rounded(track, 12)
                    track.Parent = button

                    local knob = Instance.new("Frame")
                    knob:SetAttribute("SettingsControlVisual", true)
                    knob.AnchorPoint = Vector2.new(0.5, 0.5)
                    knob.Size = UDim2.fromOffset(20, 20)
                    knob.BorderSizePixel = 0
                    knob.ZIndex = track.ZIndex + 1
                    rounded(knob, 10)
                    knob.Parent = track
                    local badge = label(track, "", 11)
                    badge.AnchorPoint = Vector2.new(0.5, 0.5)
                    badge.TextXAlignment = Enum.TextXAlignment.Center
                    badge.Size = UDim2.fromOffset(32, 24)
                    badge.ZIndex = track.ZIndex + 1
                    local motion, previousState
                    local function update(animate)
                        local enabled = readToggleState(button) == true
                        if previousState == enabled then return end
                        previousState = enabled
                        badge.Text = enabled and "ON" or "OFF"
                        badge.Position = UDim2.new(0, enabled and 21 or 53, 0.5, 0)
                        track.BackgroundColor3 = enabled and UI_COLORS.active or UI_COLORS.input
                        knob.BackgroundColor3 = enabled and UI_COLORS.highlight or UI_COLORS.muted
                        local position = UDim2.new(0, enabled and 57 or 17, 0.5, 0)
                        if motion then motion:Cancel() end
                        if animate then
                            motion = TweenService:Create(knob, TweenInfo.new(0.17, Enum.EasingStyle.Quad), {Position = position})
                            motion:Play()
                        else
                            knob.Position = position
                        end
                    end
                    update(false)
                    button:GetPropertyChangedSignal("Text"):Connect(function() update(true) end)
                end

                local function slider(card, name, low, high, initial, change, commit)
                    local hit = Instance.new("TextButton")
                    hit.Name = name
                    hit.Text = ""
                    hit.BackgroundTransparency = 1
                    hit.AutoButtonColor = false
                    hit.Selectable = false
                    place(hit, card, 150, 36)
                    local valueLabel = label(hit, "", 15)
                    valueLabel.Position = UDim2.fromOffset(106, 0)
                    valueLabel.Size = UDim2.fromOffset(44, 36)
                    valueLabel.TextXAlignment = Enum.TextXAlignment.Right

                    local track = Instance.new("Frame")
                    track:SetAttribute("SettingsControlVisual", true)
                    track.Position = UDim2.fromOffset(8, 15)
                    track.Size = UDim2.fromOffset(90, 6)
                    track.BackgroundColor3 = UI_COLORS.surface
                    rounded(track, 3)
                    track.Parent = hit
                    local fill = Instance.new("Frame")
                    fill:SetAttribute("SettingsControlVisual", true)
                    fill.BackgroundColor3 = UI_COLORS.highlight
                    fill.BorderSizePixel = 0
                    rounded(fill, 3)
                    fill.Parent = track
                    local thumb = Instance.new("Frame")
                    thumb:SetAttribute("SettingsControlVisual", true)
                    thumb.AnchorPoint = Vector2.new(0.5, 0.5)
                    thumb.Size = UDim2.fromOffset(14, 14)
                    thumb.BackgroundColor3 = UI_COLORS.text
                    rounded(thumb, 7)
                    thumb.Parent = track

                    local value = math.clamp(math.round(initial), low, high)
                    local function render()
                        local fraction = (value - low) / (high - low)
                        fill.Size = UDim2.fromScale(fraction, 1)
                        thumb.Position = UDim2.fromScale(fraction, 0.5)
                        valueLabel.Text = ("%d%%"):format(value)
                    end
                    render()
                    local pointer, previousValue
                    local function setFromX(x)
                        local width = track.AbsoluteSize.X
                        if width <= 0 then return end
                        local fraction = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
                        local nextValue = math.round(low + (high - low) * fraction)
                        if value == nextValue then return end
                        value = nextValue
                        change(value)
                        render()
                    end
                    local function finishDrag()
                        if not pointer then return end
                        pointer = nil
                        scroll.ScrollingEnabled = true
                        if value ~= previousValue then commit() end
                    end
                    hit.InputBegan:Connect(function(input)
                        if pointer or (input.UserInputType ~= Enum.UserInputType.MouseButton1
                            and input.UserInputType ~= Enum.UserInputType.Touch) then return end
                        pointer, previousValue = input, value
                        scroll.ScrollingEnabled = false
                        setFromX(input.Position.X)
                    end)
                    local moveConnection = UserInputService.InputChanged:Connect(function(input)
                        if not pointer then return end
                        if (pointer.UserInputType == Enum.UserInputType.Touch and input == pointer)
                            or (pointer.UserInputType == Enum.UserInputType.MouseButton1
                            and input.UserInputType == Enum.UserInputType.MouseMovement) then
                            setFromX(input.Position.X)
                        end
                    end)
                    local endConnection = UserInputService.InputEnded:Connect(function(input)
                        if pointer and (input == pointer or (pointer.UserInputType == Enum.UserInputType.MouseButton1
                            and input.UserInputType == Enum.UserInputType.MouseButton1)) then finishDrag() end
                    end)
                    local focusConnection = UserInputService.WindowFocusReleased:Connect(finishDrag)
                    hit.Destroying:Connect(function()
                        moveConnection:Disconnect()
                        endConnection:Disconnect()
                        focusConnection:Disconnect()
                        finishDrag()
                    end)
                    return hit
                end

                return {row = row, place = place, switch = switch, slider = slider}
            end

            local ensureSpinPart = SpinFeature.ensureSpinPart

            local existing = playerGui:FindFirstChild("PlsWaitUI")
            if existing then return existing end
            local screen = Instance.new("ScreenGui")
            screen.Name = "PlsWaitUI"
            screen.ResetOnSpawn = false
            screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            screen.Enabled = false
            screen.Parent = playerGui

            local hopStatusBox = Instance.new("Frame")
            hopStatusBox.Name = "ServerHopStatusBox"
            hopStatusBox.Size = UDim2.new(0, 360, 0, 78)
            hopStatusBox.Position = UDim2.new(1, -14, 1, -14)
            hopStatusBox.AnchorPoint = Vector2.new(1, 1)
            hopStatusBox.BackgroundColor3 = UI_COLORS.panel
            hopStatusBox.BackgroundTransparency = 1
            hopStatusBox.BorderSizePixel = 0
            hopStatusBox.Visible = false
            hopStatusBox.ZIndex = 20
            hopStatusBox.Parent = screen
            local hopStatusGradient = Instance.new("UIGradient")
            hopStatusGradient.Color = ColorSequence.new(UI_COLORS.panel, UI_COLORS.background)
            hopStatusGradient.Rotation = 0
            hopStatusGradient.Parent = hopStatusBox
            local hopStatusCorner = Instance.new("UICorner")
            hopStatusCorner.CornerRadius = UDim.new(0, 10)
            hopStatusCorner.Parent = hopStatusBox
            local hopStatusStroke = Instance.new("UIStroke")
            hopStatusStroke.Color = UI_COLORS.highlight
            hopStatusStroke.Transparency = 1
            hopStatusStroke.Thickness = 1
            hopStatusStroke.Parent = hopStatusBox
            local hopStatusAccent = Instance.new("Frame")
            hopStatusAccent.Size = UDim2.new(0, 4, 1, -20)
            hopStatusAccent.Position = UDim2.new(0, 7, 0, 10)
            hopStatusAccent.BackgroundColor3 = UI_COLORS.highlight
            hopStatusAccent.BackgroundTransparency = 1
            hopStatusAccent.BorderSizePixel = 0
            hopStatusAccent.ZIndex = 21
            hopStatusAccent.Parent = hopStatusBox
            local hopStatusAccentCorner = Instance.new("UICorner")
            hopStatusAccentCorner.CornerRadius = UDim.new(1, 0)
            hopStatusAccentCorner.Parent = hopStatusAccent
            local hopStatusTitle = Instance.new("TextLabel")
            hopStatusTitle.Size = UDim2.new(1, -26, 0, 20)
            hopStatusTitle.Position = UDim2.new(0, 16, 0, 7)
            hopStatusTitle.BackgroundTransparency = 1
            hopStatusTitle.Font = Enum.Font.BuilderSansBold
            hopStatusTitle.Text = "SERVER HOP RETRIER"
            hopStatusTitle.TextColor3 = UI_COLORS.text
            hopStatusTitle.TextTransparency = 1
            hopStatusTitle.TextSize = 13
            hopStatusTitle.TextXAlignment = Enum.TextXAlignment.Left
            hopStatusTitle.ZIndex = 21
            hopStatusTitle.Parent = hopStatusBox
            local hopStatusText = Instance.new("TextLabel")
            hopStatusText.Size = UDim2.new(1, -26, 0, 42)
            hopStatusText.Position = UDim2.new(0, 16, 0, 29)
            hopStatusText.BackgroundTransparency = 1
            hopStatusText.Font = Enum.Font.GothamMedium
            hopStatusText.Text = "Searching for servers..."
            hopStatusText.TextColor3 = UI_COLORS.text
            hopStatusText.TextTransparency = 1
            hopStatusText.TextSize = 11
            hopStatusText.TextWrapped = true
            hopStatusText.TextXAlignment = Enum.TextXAlignment.Left
            hopStatusText.TextYAlignment = Enum.TextYAlignment.Top
            hopStatusText.ZIndex = 21
            hopStatusText.Parent = hopStatusBox
            local hopStatusShown = false
            local hopStatusTransitionId = 0
            local hopStatusTweens = {}
            local hopStatusTargetPosition = UDim2.new(1, -14, 1, -14)
            local hopStatusHiddenPosition = UDim2.new(1, 16, 1, -14)
            local function setHopStatusShown(shouldShow)
                if shouldShow == hopStatusShown then return end
                hopStatusShown = shouldShow
                hopStatusTransitionId += 1
                local transitionId = hopStatusTransitionId
                for _, tween in ipairs(hopStatusTweens) do pcall(function() tween:Cancel() end) end
                hopStatusTweens = {}
                local wasVisible = hopStatusBox.Visible
                if shouldShow then
                    hopStatusBox.Visible = true
                    if not wasVisible then
                        hopStatusBox.Position = hopStatusHiddenPosition
                        hopStatusBox.BackgroundTransparency = 1
                        hopStatusStroke.Transparency = 1
                        hopStatusAccent.BackgroundTransparency = 1
                        hopStatusTitle.TextTransparency = 1
                        hopStatusText.TextTransparency = 1
                    end
                end
                local direction = shouldShow and Enum.EasingDirection.Out or Enum.EasingDirection.In
                local info = TweenInfo.new(0.28, Enum.EasingStyle.Quad, direction)
                local function animate(instance, properties)
                    local tween = TweenService:Create(instance, info, properties)
                    table.insert(hopStatusTweens, tween)
                    tween:Play()
                    return tween
                end
                local panelTween = animate(hopStatusBox, {
                    Position = shouldShow and hopStatusTargetPosition or hopStatusHiddenPosition,
                    BackgroundTransparency = shouldShow and 0.04 or 1,
                })
                animate(hopStatusStroke, { Transparency = shouldShow and 0.12 or 1 })
                animate(hopStatusAccent, { BackgroundTransparency = shouldShow and 0 or 1 })
                animate(hopStatusTitle, { TextTransparency = shouldShow and 0 or 1 })
                animate(hopStatusText, { TextTransparency = shouldShow and 0 or 1 })
                if not shouldShow then
                    panelTween.Completed:Connect(function()
                        if transitionId == hopStatusTransitionId and not hopStatusShown then
                            hopStatusBox.Visible = false
                        end
                    end)
                end
            end
            task.spawn(function()
                while screen.Parent do
                    setHopStatusShown(SETTINGS.serverHopActive == true)
                    local status = tostring(SETTINGS.serverHopStatus or "")
                    if status ~= "" then hopStatusText.Text = status end
                    task.wait(0.15)
                end
            end)
            local activityFrame = Instance.new("Frame")
            activityFrame.Name = "DonationActivityTimer"
            activityFrame.Size = UDim2.new(0, 286, 0, 58)
            activityFrame.Position = UDim2.new(1, -14, 1, -100)
            activityFrame.AnchorPoint = Vector2.new(1, 1)
            activityFrame.BackgroundColor3 = UI_COLORS.panel
            activityFrame.BackgroundTransparency = 1
            activityFrame.BorderSizePixel = 0
            activityFrame.Visible = false
            activityFrame.ZIndex = 18
            activityFrame.Parent = screen
            local activityCorner = Instance.new("UICorner")
            activityCorner.CornerRadius = UDim.new(0, 9)
            activityCorner.Parent = activityFrame
            local activityStroke = Instance.new("UIStroke")
            activityStroke.Color = UI_COLORS.highlight
            activityStroke.Transparency = 1
            activityStroke.Thickness = 1
            activityStroke.Parent = activityFrame
            local activityText = Instance.new("TextLabel")
            activityText.Size = UDim2.new(1, -18, 1, -10)
            activityText.Position = UDim2.new(0, 9, 0, 5)
            activityText.BackgroundTransparency = 1
            activityText.Font = Enum.Font.GothamSemibold
            activityText.Text = ""
            activityText.TextColor3 = UI_COLORS.text
            activityText.TextTransparency = 1
            activityText.TextSize = 12
            activityText.TextWrapped = true
            activityText.TextXAlignment = Enum.TextXAlignment.Left
            activityText.TextYAlignment = Enum.TextYAlignment.Center
            activityText.ZIndex = 19
            activityText.Parent = activityFrame
            local activityVisible = false
            local activityTransitionId = 0
            local activityTween
            task.spawn(function()
                while screen.Parent do
                    local ok, activity = pcall(SpinFeature.getActivityStatus)
                    local lines = {}
                    local active = ok and type(activity) == "table" and activity.active == true
                    if active and activity.showLaps then
                        table.insert(lines, ("Laps left: %d"):format(tonumber(activity.lapsLeft) or 0))
                    end
                    if active and activity.showHelicopter then
                        local seconds = tonumber(activity.helicopterSeconds)
                        table.insert(lines, seconds
                            and ("Time until helicopter stops: %d seconds"):format(seconds)
                            or "Time until helicopter stops: starting...")
                    end
                    if #lines > 0 then activityText.Text = table.concat(lines, "\n") end
                    local shouldShow = active and #lines > 0
                    if shouldShow ~= activityVisible then
                        activityVisible = shouldShow
                        activityTransitionId += 1
                        local transitionId = activityTransitionId
                        if activityTween then pcall(function() activityTween:Cancel() end) end
                        if shouldShow then
                            activityFrame.Visible = true
                            activityTween = TweenService:Create(activityFrame, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.12 })
                            TweenService:Create(activityStroke, TweenInfo.new(0.25), { Transparency = 0.12 }):Play()
                            TweenService:Create(activityText, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
                        else
                            activityTween = TweenService:Create(activityFrame, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 })
                            TweenService:Create(activityStroke, TweenInfo.new(0.25), { Transparency = 1 }):Play()
                            TweenService:Create(activityText, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
                            activityTween.Completed:Connect(function()
                                if transitionId == activityTransitionId and not activityVisible then
                                    activityFrame.Visible = false
                                end
                            end)
                        end
                        activityTween:Play()
                    end
                    task.wait(0.2)
                end
            end)

            -- Compact window with a tab rail and a separate control panel.
            local MAIN_W, MAIN_H = 620, 500
            local LEFT_W = 150
            local GAP = 12
            local HEADER_HEIGHT = 50
            local PANEL_TOP = HEADER_HEIGHT + 8
            local mainFrame = Instance.new("Frame")
            mainFrame.Name = "MainFrame"
            mainFrame.Size = UDim2.new(0, MAIN_W, 0, MAIN_H)
            -- position bottom-left, keep margin and ensure it's visible on mobile
            mainFrame.AnchorPoint = Vector2.new(0, 1)
            mainFrame.Position = UDim2.new(0, 12, 1, -12)
            mainFrame.BackgroundColor3 = UI_COLORS.background
            mainFrame.BackgroundTransparency = 0
            mainFrame.ClipsDescendants = true
            mainFrame.Parent = screen
            mainFrame.Active = true
            -- adaptive scale for mobile/PC
            local uiScale = Instance.new("UIScale")
            uiScale.Parent = mainFrame
            pcall(function()
                local cam = workspace and workspace.CurrentCamera
                local vs = (cam and cam.ViewportSize) or Vector2.new(1280,720)
                local scale = math.min((vs.X - 24) / MAIN_W, (vs.Y - 24) / MAIN_H, 1)
                scale = math.clamp(scale, 0.45, 1)
                uiScale.Scale = scale
            end)
            -- Title bar (draggable on PC and mobile)
            local titleBar = Instance.new("Frame")
            titleBar.Name = "TitleBar"
            titleBar.Size = UDim2.new(1, -16, 0, 40)
            titleBar.Position = UDim2.fromOffset(8, 6)
            titleBar.BackgroundColor3 = Color3.new(1, 1, 1)
            titleBar.BackgroundTransparency = 0
            titleBar.Parent = mainFrame
            titleBar.Active = true
            titleBar.ZIndex = 50
            local titleCorner = Instance.new("UICorner")
            titleCorner.CornerRadius = UDim.new(0, 17)
            titleCorner.Parent = titleBar
            local titleGradient = Instance.new("UIGradient")
            titleGradient.Color = ColorSequence.new{
                ColorSequenceKeypoint.new(0, UI_COLORS.titleTop),
                ColorSequenceKeypoint.new(1, UI_COLORS.titleBottom),
            }
            titleGradient.Rotation = 90
            titleGradient.Parent = titleBar
            local titleLblTop = Instance.new("TextLabel")
            titleLblTop.Size = UDim2.new(1, -240, 0, 34)
            titleLblTop.Position = UDim2.fromOffset(46, 0)
            titleLblTop.BackgroundTransparency = 1
            titleLblTop.Text = "@happilymisread on tiktok"
            titleLblTop.Font = Enum.Font.GothamBlack
            titleLblTop.TextSize = 18
            titleLblTop.TextColor3 = Color3.fromRGB(240,240,240)
            titleLblTop.TextXAlignment = Enum.TextXAlignment.Left
            titleLblTop.Parent = titleBar

            local liveUsersLabel = Instance.new("TextLabel")
            liveUsersLabel.Name = "LiveUsersTracker"
            liveUsersLabel.Size = UDim2.new(0, 180, 0, 22)
            liveUsersLabel.Position = UDim2.new(1, -194, 0, 6)
            liveUsersLabel.BackgroundColor3 = UI_COLORS.badge
            liveUsersLabel.BorderSizePixel = 0
            liveUsersLabel.Font = Enum.Font.GothamSemibold
            liveUsersLabel.Text = "LIVE UI SESSIONS: …"
            liveUsersLabel.TextColor3 = UI_COLORS.badgeText
            liveUsersLabel.TextSize = 9
            liveUsersLabel.ZIndex = 51
            liveUsersLabel.Parent = titleBar
            local liveUsersCorner = Instance.new("UICorner")
            liveUsersCorner.CornerRadius = UDim.new(0, 6)
            liveUsersCorner.Parent = liveUsersLabel
            local liveUsersStroke = Instance.new("UIStroke")
            liveUsersStroke.Color = UI_COLORS.badgeEdge
            liveUsersStroke.Thickness = 1
            liveUsersStroke.Parent = liveUsersLabel

            local trackerSessionId = HttpService:GenerateGUID(false)
            local trackerEndpoint = "https://pw-presence-tracker.pw-presence-tracker.workers.dev"
            local function trackerRequest(path, method, payload)
                if type(httpRequest) ~= "function" then return nil end
                local request = {
                    Url = trackerEndpoint .. path,
                    Method = method,
                    Headers = { ["Content-Type"] = "application/json" },
                }
                if payload then request.Body = HttpService:JSONEncode(payload) end
                local ok, response = pcall(httpRequest, request)
                if not ok or type(response) ~= "table" then return nil end
                if response.Success == false or response.success == false then return nil end
                local statusValue = response.StatusCode or response.statusCode or response.Status or response.status
                local statusCode = tonumber(statusValue)
                if not statusCode and type(statusValue) == "string" then
                    statusCode = tonumber(statusValue:match("(%d%d%d)"))
                end
                if statusCode and (statusCode < 200 or statusCode >= 300) then return nil end
                local body = response.Body or response.body or response.ResponseBody or response.responseBody
                if type(body) ~= "string" then return nil end
                local decodedOk, decoded = pcall(function() return HttpService:JSONDecode(body) end)
                return decodedOk and decoded or nil
            end
            local launchUsername = LocalPlayer.Name
            local function sendPresenceHeartbeat()
                local stats = trackerRequest("/v1/heartbeat", "POST", {
                    sessionId = trackerSessionId,
                    placeId = tostring(game.PlaceId),
                    jobId = tostring(game.JobId),
                    username = launchUsername,
                })
                if type(stats) == "table" and stats.ok == true then
                    launchUsername = nil
                end
                return stats
            end
            local function trackPresence()
                if not screen.Parent then return end
                while screen.Parent do
                    local stats = sendPresenceHeartbeat()
                    if not screen.Parent then break end
                    if type(stats) == "table" and tonumber(stats.activeUiUsers) then
                        liveUsersLabel.Text = "LIVE UI SESSIONS: " .. tostring(stats.activeUiUsers)
                    else
                        liveUsersLabel.Text = "LIVE UI SESSIONS: —"
                    end
                    liveUsersLabel.TextColor3 = UI_COLORS.badgeText
                    liveUsersLabel.BackgroundColor3 = UI_COLORS.badge
                    task.wait(30)
                end
                trackerRequest("/v1/leave", "POST", {
                    sessionId = trackerSessionId,
                    placeId = tostring(game.PlaceId),
                })
            end

            local tabHoverReset
            local foldButton = Instance.new("TextButton")
            foldButton.Name = "TitleFoldButton"
            foldButton.Size = UDim2.fromOffset(32, 28)
            foldButton.Position = UDim2.fromOffset(9, 3)
            foldButton.Text = ""
            foldButton.AutoButtonColor = false
            foldButton.BackgroundTransparency = 1
            foldButton.ZIndex = 52
            foldButton.Parent = titleBar

            local triangle = Instance.new("Frame")
            triangle.Name = "DownTriangle"
            triangle.AnchorPoint = Vector2.new(0.5, 0.5)
            triangle.Position = UDim2.fromScale(0.5, 0.5)
            triangle.Size = UDim2.fromOffset(16, 8)
            triangle.BackgroundTransparency = 1
            triangle.ZIndex = 54
            triangle.Parent = foldButton
            for i = 0, 7 do
                local stripe = Instance.new("Frame")
                stripe:SetAttribute("SettingsControlVisual", true)
                stripe.AnchorPoint = Vector2.new(0.5, 0)
                stripe.Position = UDim2.new(0.5, 0, 0, i)
                stripe.Size = UDim2.fromOffset(16 - i * 2, 1)
                stripe.BackgroundColor3 = UI_COLORS.text
                stripe.BorderSizePixel = 0
                stripe.ZIndex = 55
                stripe.Parent = triangle
            end

            -- Dragging logic (mouse + touch)
            do
                local dragging = false
                local dragInput = nil
                local dragStart = nil
                local startPos = nil
                local collapsed = false
                local collapsing = false
                local foldedContents = {}
                local function update(input)
                    local delta = input.Position - dragStart
                    local newX = startPos.X.Offset + delta.X
                    local newY = startPos.Y.Offset + delta.Y
                    mainFrame.Position = UDim2.new(startPos.X.Scale, newX, startPos.Y.Scale, newY)
                end
                titleBar.InputBegan:Connect(function(input)
                    if collapsing then return end
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        dragging = true
                        dragStart = input.Position
                        startPos = mainFrame.Position
                        dragInput = input
                        input.Changed:Connect(function()
                            if input.UserInputState == Enum.UserInputState.End then
                                dragging = false
                            end
                        end)
                    end
                end)
                local dragConnection = UserInputService.InputChanged:Connect(function(input)
                    if not dragging then return end
                    if input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1
                        and input.UserInputType == Enum.UserInputType.MouseMovement) then
                        pcall(update, input)
                    end
                end)
                screen.Destroying:Connect(function() dragConnection:Disconnect() end)
                foldButton.Activated:Connect(function()
                    if collapsing then return end
                    collapsing = true
                    dragging = false
                    collapsed = not collapsed
                    if tabHoverReset then tabHoverReset() end
                    if not collapsed then
                        for child, wasVisible in pairs(foldedContents) do
                            if child.Parent then child.Visible = wasVisible end
                        end
                        table.clear(foldedContents)
                    end
                    local height = collapsed and HEADER_HEIGHT or MAIN_H
                    local position = mainFrame.Position
                    local targetPosition = UDim2.new(position.X.Scale, position.X.Offset,
                        position.Y.Scale, position.Y.Offset + (height - mainFrame.Size.Y.Offset) * uiScale.Scale)
                    local fold = TweenService:Create(mainFrame,
                        TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut),
                        {Size = UDim2.fromOffset(MAIN_W, height), Position = targetPosition})
                    TweenService:Create(triangle, TweenInfo.new(0.26),
                        {Rotation = collapsed and 180 or 0}):Play()
                    fold.Completed:Connect(function(playbackState)
                        if playbackState == Enum.PlaybackState.Completed and collapsed then
                            for _, child in ipairs(mainFrame:GetChildren()) do
                                if child:IsA("GuiObject") and child ~= titleBar then
                                    foldedContents[child] = child.Visible
                                    child.Visible = false
                                end
                            end
                        end
                        collapsing = false
                    end)
                    fold:Play()
                end)
            end
            local mainCorner = Instance.new("UICorner")
            mainCorner.CornerRadius = UDim.new(0,17)
            mainCorner.Parent = mainFrame
            local mainStroke = Instance.new("UIStroke")
            mainStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            mainStroke.Color = UI_COLORS.edge
            mainStroke.Thickness = 1
            mainStroke.Parent = mainFrame

            -- Left menu column
            local leftCol = Instance.new("Frame")
            leftCol.Name = "LeftCol"
            leftCol.Size = UDim2.new(0, LEFT_W, 1, -PANEL_TOP - 12)
            -- lower left column so the titlebar doesn't overlap the first button
            leftCol.Position = UDim2.fromOffset(GAP, PANEL_TOP)
            leftCol.BackgroundColor3 = UI_COLORS.panel
            leftCol.BackgroundTransparency = 0
            leftCol.Parent = mainFrame
            local leftCorner = Instance.new("UICorner")
            leftCorner.CornerRadius = UDim.new(0, 7)
            leftCorner.Parent = leftCol
            local leftStroke = Instance.new("UIStroke")
            leftStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            leftStroke.Color = UI_COLORS.edge
            leftStroke.Thickness = 1
            leftStroke.Parent = leftCol

            -- left menu buttons (use UIListLayout for stable layout)
            local leftList = Instance.new("UIListLayout")
            leftList.SortOrder = Enum.SortOrder.LayoutOrder
            leftList.Padding = UDim.new(0, 7)
            leftList.HorizontalAlignment = Enum.HorizontalAlignment.Center
            leftList.VerticalAlignment = Enum.VerticalAlignment.Top
            leftList.Parent = leftCol
            local sidebarTitle = Instance.new("TextLabel")
            sidebarTitle.Name = "SidebarTitle"
            sidebarTitle.Size = UDim2.new(1, -16, 0, 23)
            sidebarTitle.LayoutOrder = 0
            sidebarTitle.BackgroundTransparency = 1
            sidebarTitle.Text = "MENU"
            sidebarTitle.Font = UI_FONT
            sidebarTitle.TextSize = 11
            sidebarTitle.TextXAlignment = Enum.TextXAlignment.Left
            sidebarTitle.TextColor3 = UI_COLORS.muted
            sidebarTitle.Parent = leftCol
            local sidebarPadding = Instance.new("UIPadding")
            sidebarPadding.PaddingLeft = UDim.new(0, 12)
            sidebarPadding.Parent = sidebarTitle

            local menu = { {key="Booth", text="Booth"}, {key="Main", text="Main"}, {key="Extra", text="Extra"}, {key="ServerHop", text="Server Hop"}, {key="Webhook", text="Webhook"}, {key="Chat", text="Chat"} }
            local tabButtons = {}
            local tabFrames = {}
            local clearTabZoom = {}
            tabHoverReset = function()
                for _, reset in ipairs(clearTabZoom) do reset() end
            end
            for i, item in ipairs(menu) do
                local slot = Instance.new("Frame")
                slot.BackgroundTransparency = 1
                slot.Size = UDim2.new(1, -16, 0, 36)
                slot.LayoutOrder = i
                slot.Parent = leftCol
                local btn = Instance.new("TextButton")
                btn.Name = "TabButton"
                btn.Size = UDim2.fromScale(1, 1)
                btn.AnchorPoint = Vector2.new(0.5, 0.5)
                btn.Position = UDim2.fromScale(0.5, 0.5)
                btn.Text = ""
                btn.Font = UI_FONT
                btn.TextSize = 15
                btn.TextColor3 = Color3.fromRGB(220,220,220)
                btn.TextXAlignment = Enum.TextXAlignment.Left
                btn.BackgroundColor3 = Color3.fromRGB(28,28,28)
                btn.AutoButtonColor = false
                local tabText = Instance.new("TextLabel")
                tabText.Name = "TabText"
                tabText.Size = UDim2.new(1, -22, 1, 0)
                tabText.Position = UDim2.new(0, 17, 0, 0)
                tabText.BackgroundTransparency = 1
                tabText.Text = item.text
                tabText.Font = UI_FONT
                tabText.TextSize = 15
                tabText.TextXAlignment = Enum.TextXAlignment.Left
                tabText.TextColor3 = UI_COLORS.text
                tabText.Parent = btn
                local tabAccent = Instance.new("Frame")
                tabAccent.Name = "TabAccent"
                tabAccent.Size = UDim2.new(0, 3, 1, -12)
                tabAccent.Position = UDim2.new(0, 5, 0, 6)
                tabAccent.BackgroundColor3 = UI_COLORS.highlight
                tabAccent.BorderSizePixel = 0
                tabAccent.Visible = false
                tabAccent.Parent = btn
                btn.Parent = slot
                styleButton(btn)
                local hoverScale = Instance.new("UIScale")
                hoverScale.Parent = btn
                local hoverTween
                local function zoom(target)
                    if hoverTween then hoverTween:Cancel() end
                    hoverTween = TweenService:Create(hoverScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad), {Scale = target})
                    hoverTween:Play()
                end
                btn.MouseEnter:Connect(function() zoom(1.055) end)
                btn.MouseLeave:Connect(function() zoom(1) end)
                table.insert(clearTabZoom, function()
                    if hoverTween then hoverTween:Cancel() end
                    hoverScale.Scale = 1
                end)
                tabButtons[item.key] = btn

                local frame = Instance.new("Frame")
                frame.Name = item.key .. "TabPanel"
                local rightX = LEFT_W + (GAP * 2)
                local rightW = MAIN_W - rightX - GAP
                frame.Size = UDim2.new(0, rightW, 1, -PANEL_TOP - 12)
                -- right-side frames aligned below titlebar
                frame.Position = UDim2.fromOffset(rightX, PANEL_TOP)
                frame.BackgroundColor3 = UI_COLORS.panel
                frame.BackgroundTransparency = 0
                frame.Visible = (item.key == "Main")
                frame.Parent = mainFrame
                local panelCorner = Instance.new("UICorner")
                panelCorner.CornerRadius = UDim.new(0, 7)
                panelCorner.Parent = frame
                local panelStroke = Instance.new("UIStroke")
                panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                panelStroke.Color = UI_COLORS.edge
                panelStroke.Thickness = 1
                panelStroke.Parent = frame
                tabFrames[item.key] = frame
            end

            -- close button removed (dropdown provides collapse/close behavior)

            -- (fade-in will be prepared after the UI is fully constructed)
            -- invisible overlay used to capture taps when UI is dimmed (mobile reliable wake)
            local wakeOverlay = Instance.new("TextButton")
            wakeOverlay.Size = UDim2.new(1, 0, 1, 0)
            wakeOverlay.Position = UDim2.new(0, 0, 0, 0)
            wakeOverlay.BackgroundTransparency = 1
            wakeOverlay.AutoButtonColor = false
            wakeOverlay.Visible = false
            wakeOverlay.ZIndex = 1000
            wakeOverlay.Parent = mainFrame

            -- Interaction listener: dimming/inactivity feature removed per user request
            do
                local UIS = game:GetService("UserInputService")
                -- Keep a minimal listener to capture UI interactions if needed later
                UIS.InputBegan:Connect(function(input, processed)
                    -- intentionally left blank: inactivity dimming disabled
                end)
            end

            local function selectTab(name)
                for k,v in pairs(tabFrames) do v.Visible = false end
                for k, btn in pairs(tabButtons) do
                    local isActive = (k == name)
                    btn:SetAttribute("WinterSelected", isActive)
                    btn.BackgroundColor3 = isActive and UI_COLORS.active or UI_COLORS.surface
                    btn.TextColor3 = UI_COLORS.text
                    btn.Font = UI_FONT
                    btn.TextSize = 15
                    local accent = btn:FindFirstChild("TabAccent")
                    if accent then accent.Visible = isActive end
                    local stroke = btn:FindFirstChildOfClass("UIStroke")
                    if stroke then stroke.Color = isActive and UI_COLORS.highlight or UI_COLORS.edge end
                end
                tabFrames[name].Visible = true
            end
            for name, btn in pairs(tabButtons) do
                btn.MouseButton1Click:Connect(function() selectTab(name) end)
            end
            pcall(function() selectTab("Main") end)

            local function updateBoothText(text, quiet)
                local newText = tostring(text or "")
                if newText == "" then
                    notify("Booth Text", "Enter booth text before saving.", 4)
                    return false
                end
                local remote = ReplicatedStorage:FindFirstChild("UpdateStandText") or ReplicatedStorage:WaitForChild("UpdateStandText", 5)
                if not remote then
                    notify("Booth Text", "UpdateStandText remote not found.", 4)
                    return false
                end
                local ok, res = pcall(function()
                    return remote:InvokeServer(newText)
                end)
                if not ok then
                    notify("Booth Text", "Save failed: " .. tostring(res), 5)
                    return false
                end
                if not quiet then
                    notify("Booth Text", "Booth text saved.", 4)
                end
                return true
            end

            local function getLocalRaisedValue()
                local leaderstats = LocalPlayer:FindFirstChild("leaderstats")
                local raised = leaderstats and (leaderstats:FindFirstChild("Raised") or leaderstats:FindFirstChild("raised"))
                local donationStat = getCurrentDonationStat()
                if not raised and donationStat and donationStat.Parent then
                    raised = donationStat
                end
                if not raised or raised.Value == nil then
                    return nil
                end
                return parseAmount(raised.Value)
            end

            local function formatCompactGoal(target)
                local divisor, suffix
                if target >= 1000000 then
                    divisor, suffix = 1000000, "M"
                elseif target >= 1000 then
                    divisor, suffix = 1000, "K"
                else
                    return tostring(target)
                end
                local scaled = target / divisor
                if scaled % 1 == 0 then
                    return ("%d%s"):format(scaled, suffix)
                end
                return ("%.1f%s"):format(scaled, suffix)
            end

            local function formatGoalBar(raisedValue, target)
                local barCount = 27
                local progress = math.clamp(raisedValue / target, 0, 1)
                local filledCount = math.floor(progress * barCount)
                local color = GOAL_BAR_COLORS[SETTINGS.goalBarColor] or GOAL_BAR_COLORS.green
                return ("GOAL %s<br /><stroke thickness='6' color='rgb(0,0,0)'><font size='17' face='GothamBlack'><font color='%s'>%s</font><font color='rgb(0,0,0)'>%s</font></font></stroke>"):format(
                    formatCompactGoal(target),
                    color.rgb,
                    string.rep("|", filledCount),
                    string.rep("|", barCount - filledCount)
                )
            end

            local function hasGoalBarTarget()
                local target = tonumber(SETTINGS.goalBarTarget)
                return SETTINGS.goalBarEnabled and target ~= nil and target > 0
            end

            local function formatBoothText(baseText, raisedValue)
                local sections = {}
                local text = tostring(baseText or "")
                local barTarget = hasGoalBarTarget() and tonumber(SETTINGS.goalBarTarget) or nil
                if text ~= "" then table.insert(sections, text) end
                if barTarget and barTarget > 0 then
                    table.insert(sections, formatGoalBar(raisedValue, barTarget))
                end
                return table.concat(sections, "<br />")
            end
            local publishBoothProgress

            -- Booth tab
            do
                local page = createSettingsPage(tabFrames.Booth, "Booth")
                local textRow = page.row(10, "Booth Text", nil, nil, 166)

                local boothTextBox = Instance.new("TextBox")
                boothTextBox.Size = UDim2.new(1, -20, 0, 90)
                boothTextBox.Position = UDim2.fromOffset(10, 33)
                boothTextBox.Text = tostring(SETTINGS.boothText or DEFAULT_BOOTH_TEXT)
                boothTextBox.PlaceholderText = "Enter booth text here..."
                boothTextBox.TextWrapped = true
                boothTextBox.MultiLine = true
                boothTextBox.ClearTextOnFocus = false
                boothTextBox.Font = Enum.Font.GothamMedium
                boothTextBox.TextSize = 18
                boothTextBox.TextXAlignment = Enum.TextXAlignment.Left
                boothTextBox.TextYAlignment = Enum.TextYAlignment.Top
                boothTextBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
                boothTextBox.TextColor3 = Color3.fromRGB(255,255,255)
                local btbCorner = Instance.new("UICorner") btbCorner.Parent = boothTextBox
                boothTextBox.Parent = textRow
                boothTextBox.Focused:Connect(function()
                    boothTextBox.TextSize = 20
                end)
                boothTextBox.FocusLost:Connect(function()
                    boothTextBox.TextSize = 18
                end)

                local updatesRow = page.row(20, "Text Update", "Refresh booth text when your raised total changes.", 74)
                local textUpdateButton = Instance.new("TextButton")
                textUpdateButton.Text = autoUpdateBoothText and "ON" or "OFF"
                page.switch(textUpdateButton, updatesRow)
                textUpdateButton.MouseButton1Click:Connect(function()
                    autoUpdateBoothText = not autoUpdateBoothText
                    SETTINGS.autoUpdateBoothText = autoUpdateBoothText
                    textUpdateButton.Text = autoUpdateBoothText and "ON" or "OFF"
                    pcall(SaveSettings)
                end)

                local saveBtn = Instance.new("TextButton")
                saveBtn.Size = UDim2.new(0, 120, 0, 28)
                saveBtn.Position = UDim2.fromOffset(10, 128)
                saveBtn.Text = "Save Text"
                saveBtn.BackgroundColor3 = Color3.fromRGB(80,80,80)
                saveBtn.TextColor3 = Color3.new(1,1,1)
                saveBtn.Font = Enum.Font.Gotham
                saveBtn.TextSize = 14
                saveBtn.Parent = textRow
                styleButton(saveBtn)
                saveBtn.MouseButton1Click:Connect(function()
                    local text = tostring(boothTextBox.Text or "")
                    SETTINGS.boothText = text
                    pcall(SaveSettings)
                    local raisedValue = getLocalRaisedValue()
                    if raisedValue ~= nil and publishBoothProgress then
                        publishBoothProgress(raisedValue)
                    else
                        pcall(updateBoothText, text)
                    end
                end)

                local positionRow = page.row(30, "Booth Position", "Choose where the character stands.", 158)
                local boothPositionNames = {
                    front = "Front and Forward",
                    left = "Left",
                    right = "Right",
                }
                local boothPositionValue = tostring(SETTINGS.boothPositionPreference or "front"):lower()
                if not boothPositionNames[boothPositionValue] then boothPositionValue = "front" end
                SETTINGS.boothPositionPreference = boothPositionValue

                local boothPositionButton = Instance.new("TextButton")
                boothPositionButton.Text = boothPositionNames[boothPositionValue] .. "  ▼"
                boothPositionButton.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
                boothPositionButton.TextColor3 = Color3.new(1, 1, 1)
                boothPositionButton.Font = Enum.Font.GothamMedium
                boothPositionButton.TextSize = 14
                boothPositionButton.ZIndex = 30
                page.place(boothPositionButton, positionRow, 158)
                boothPositionButton.Position = UDim2.new(1, -12, 0, 33)
                local boothPositionCorner = Instance.new("UICorner")
                boothPositionCorner.Parent = boothPositionButton
                styleButton(boothPositionButton)

                local boothPositionMenu = Instance.new("Frame")
                boothPositionMenu.Size = UDim2.fromOffset(158, 90)
                boothPositionMenu.AnchorPoint = Vector2.new(1, 0)
                boothPositionMenu.Position = UDim2.new(1, -12, 0, 60)
                boothPositionMenu.BackgroundColor3 = Color3.fromRGB(38, 38, 38)
                boothPositionMenu.BorderSizePixel = 0
                boothPositionMenu.Visible = false
                boothPositionMenu.ZIndex = 31
                boothPositionMenu.Parent = positionRow
                local boothMenuCorner = Instance.new("UICorner")
                boothMenuCorner.Parent = boothPositionMenu

                for index, value in ipairs({ "front", "left", "right" }) do
                    local optionValue = value
                    local optionButton = Instance.new("TextButton")
                    optionButton.Size = UDim2.new(1, -8, 0, 26)
                    optionButton.Position = UDim2.new(0, 4, 0, 4 + ((index - 1) * 28))
                    optionButton.Text = boothPositionNames[optionValue]
                    optionButton.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
                    optionButton.TextColor3 = Color3.new(1, 1, 1)
                    optionButton.Font = Enum.Font.GothamMedium
                    optionButton.TextSize = 13
                    optionButton.ZIndex = 32
                    optionButton.Parent = boothPositionMenu
                    local optionCorner = Instance.new("UICorner")
                    optionCorner.Parent = optionButton
                    optionButton.MouseButton1Click:Connect(function()
                        boothPositionValue = optionValue
                        SETTINGS.boothPositionPreference = optionValue
                        boothPositionButton.Text = boothPositionNames[optionValue] .. "  ▼"
                        boothPositionMenu.Visible = false
                        positionRow.Size = UDim2.new(1, 0, 0, 66)
                        pcall(SaveSettings)
                        notify("Booth Position", "Preference set to " .. boothPositionNames[optionValue] .. ".", 3)
                    end)
                end

                boothPositionButton.MouseButton1Click:Connect(function()
                    boothPositionMenu.Visible = not boothPositionMenu.Visible
                    positionRow.Size = UDim2.new(1, 0, 0, boothPositionMenu.Visible and 160 or 66)
                    boothPositionButton.Text = boothPositionNames[boothPositionValue] .. (boothPositionMenu.Visible and "  ▲" or "  ▼")
                end)
                local goalRow, _, goalBarLabel = page.row(40, "Raised Goal Bar", "Set a target for the progress bar.", 74, 110)

                local goalBarTargetBox = Instance.new("TextBox")
                goalBarTargetBox.Size = UDim2.new(0, 120, 0, 26)
                goalBarTargetBox.Position = UDim2.fromOffset(12, 67)
                goalBarTargetBox.Text = tostring(SETTINGS.goalBarTarget or 40000)
                goalBarTargetBox.PlaceholderText = "e.g. 40000"
                goalBarTargetBox.ClearTextOnFocus = false
                goalBarTargetBox.Font = Enum.Font.GothamMedium
                goalBarTargetBox.TextSize = 16
                goalBarTargetBox.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
                goalBarTargetBox.TextColor3 = Color3.fromRGB(255, 255, 255)
                goalBarTargetBox.Parent = goalRow
                local goalBarBoxCorner = Instance.new("UICorner")
                goalBarBoxCorner.Parent = goalBarTargetBox

                local setGoalBarButton = Instance.new("TextButton")
                setGoalBarButton.Size = UDim2.new(0, 130, 0, 26)
                setGoalBarButton.Position = UDim2.fromOffset(140, 67)
                setGoalBarButton.Text = "Set Bar Goal"
                setGoalBarButton.BackgroundColor3 = UI_COLORS.surface
                setGoalBarButton.TextColor3 = Color3.new(1, 1, 1)
                setGoalBarButton.Parent = goalRow
                styleButton(setGoalBarButton)

                local goalBarToggle = Instance.new("TextButton")
                goalBarToggle.Text = SETTINGS.goalBarEnabled and "ON" or "OFF"
                page.switch(goalBarToggle, goalRow)
                goalBarToggle.Position = UDim2.new(1, -12, 0, 33)

                local colorRow = page.row(50, "Goal Bar Colors", nil, nil, 80)

                local goalColorButtons = {}
                local function refreshGoalColorSelection()
                    for colorName, button in pairs(goalColorButtons) do
                        local selected = SETTINGS.goalBarColor == colorName
                        button:SetAttribute("GoalColorSelected", selected)
                        local stroke = button:FindFirstChildOfClass("UIStroke")
                        if stroke then
                            stroke.Color = selected and UI_COLORS.text or UI_COLORS.edge
                            stroke.Thickness = selected and 2 or 1
                        end
                    end
                end
                for index, colorName in ipairs(GOAL_BAR_COLOR_ORDER) do
                    local color = GOAL_BAR_COLORS[colorName]
                    local button = Instance.new("TextButton")
                    button.Name = "GoalColorOption"
                    button.Size = UDim2.new(0, 64, 0, 30)
                    button.Position = UDim2.new(0, 12 + (index - 1) * 71, 0, 35)
                    button.Text = color.label
                    button.Font = UI_FONT
                    button.TextSize = 15
                    button.TextColor3 = UI_COLORS.background
                    button.BackgroundColor3 = color.swatch
                    button.AutoButtonColor = false
                    button:SetAttribute("GoalBarColor", colorName)
                    button:SetAttribute("GoalColorSelected", SETTINGS.goalBarColor == colorName)
                    button.Parent = colorRow
                    local corner = Instance.new("UICorner")
                    corner.CornerRadius = UDim.new(0, 7)
                    corner.Parent = button
                    local stroke = Instance.new("UIStroke")
                    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                    stroke.Parent = button
                    goalColorButtons[colorName] = button
                    button.MouseButton1Click:Connect(function()
                        SETTINGS.goalBarColor = colorName
                        refreshGoalColorSelection()
                        pcall(SaveSettings)
                        local raisedValue = getLocalRaisedValue()
                        if hasGoalBarTarget() and raisedValue ~= nil then
                            publishBoothProgress(raisedValue)
                        end
                    end)
                end
                refreshGoalColorSelection()

                local goalMonitorRunning = false
                local lastGoalRaised = nil

                publishBoothProgress = function(raisedValue)
                    local barTarget = tonumber(SETTINGS.goalBarTarget)
                    local finalText = formatBoothText(SETTINGS.boothText, raisedValue)
                    local updated = updateBoothText(finalText, true)
                    if updated then
                        if hasGoalBarTarget() and barTarget and barTarget > 0 then
                            goalBarLabel.Text = ("Raised Goal Bar — %s / %s"):format(tostring(raisedValue), tostring(barTarget))
                        else
                            goalBarLabel.Text = "Raised Goal Bar (independent)"
                        end
                        lastGoalRaised = raisedValue
                    end
                    return updated
                end

                local function startGoalMonitor()
                    if goalMonitorRunning or not hasGoalBarTarget() then
                        return
                    end
                    goalMonitorRunning = true
                    task.spawn(function()
                        while hasGoalBarTarget() do
                            task.wait(1)
                            local raisedValue = getLocalRaisedValue()
                            if raisedValue ~= nil and raisedValue ~= lastGoalRaised then
                                publishBoothProgress(raisedValue)
                            end
                        end
                        goalMonitorRunning = false
                    end)
                end

                setGoalBarButton.MouseButton1Click:Connect(function()
                    local amount = tonumber(goalBarTargetBox.Text)
                    if not amount or amount <= 0 or amount % 1 ~= 0 then
                        notify("Raised Goal Bar", "Enter a positive whole-number Robux goal.", 5)
                        return
                    end

                    SETTINGS.goalBarTarget = amount
                    goalBarTargetBox.Text = tostring(amount)
                    lastGoalRaised = nil
                    pcall(SaveSettings)
                    local raisedValue = getLocalRaisedValue()
                    if raisedValue ~= nil then
                        publishBoothProgress(raisedValue)
                    end
                    startGoalMonitor()
                end)

                goalBarToggle.MouseButton1Click:Connect(function()
                    SETTINGS.goalBarEnabled = not SETTINGS.goalBarEnabled
                    goalBarToggle.Text = SETTINGS.goalBarEnabled and "ON" or "OFF"
                    lastGoalRaised = nil
                    pcall(SaveSettings)
                    local raisedValue = getLocalRaisedValue()
                    if raisedValue ~= nil then
                        publishBoothProgress(raisedValue)
                    end
                    startGoalMonitor()
                end)

                if hasGoalBarTarget() then
                    local raisedValue = getLocalRaisedValue()
                    if raisedValue ~= nil then
                        publishBoothProgress(raisedValue)
                    else
                        goalBarLabel.Text = "Raised Goal Bar — waiting for Raised value..."
                    end
                    startGoalMonitor()
                end
            end

            -- Main tab
            do
                local mainPage = createSettingsPage(tabFrames.Main, "Main")
                local extraPage = createSettingsPage(tabFrames.Extra, "Extra")

                local afkToggleRow = mainPage.row(10, "Anti-AFK", "Keeps PW active while you are idle.", 74)
                local afkToggle = Instance.new("TextButton")
                afkToggle.Text = SETTINGS.antiAfk and "ON" or "OFF"
                mainPage.switch(afkToggle, afkToggleRow)
                afkToggle.MouseButton1Click:Connect(function()
                    SETTINGS.antiAfk = not SETTINGS.antiAfk
                    afkToggle.Text = SETTINGS.antiAfk and "ON" or "OFF"
                    pcall(SaveSettings)
                    if SETTINGS.antiAfk then pcall(enableAntiAfk) else pcall(disableAntiAfk) end
                end)

                local touchToggleRow = mainPage.row(20, "Touch Prevent AFK", "Uses periodic touch activity.", 74)
                local touchToggle = Instance.new("TextButton")
                touchToggle.Text = SETTINGS.touchPreventAFK and "ON" or "OFF"
                mainPage.switch(touchToggle, touchToggleRow)
                touchToggle.MouseButton1Click:Connect(function()
                    SETTINGS.touchPreventAFK = not SETTINGS.touchPreventAFK
                    touchToggle.Text = SETTINGS.touchPreventAFK and "ON" or "OFF"
                    pcall(SaveSettings)
                    if SETTINGS.touchPreventAFK then
                        pcall(function()
                            local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
                            if ok and vu then
                                pcall(function() vu:CaptureController(); if vu.ClickButton2 then vu:ClickButton2(Vector2.new(0,0)) end end)
                            else
                                local char = LocalPlayer.Character
                                if char then
                                    local hum = char:FindFirstChildOfClass("Humanoid")
                                    if hum then hum.Jump = true end
                                end
                            end
                        end)
                    end
                end)

                local helicopterToggleRow = mainPage.row(50, "Helicopter", "Fly around the plaza after a donation.", 74)
                local helicopterToggle = Instance.new("TextButton")
                helicopterToggle.Text = SETTINGS.helicopterEnabled and "ON" or "OFF"
                mainPage.switch(helicopterToggle, helicopterToggleRow)
                helicopterToggle.MouseButton1Click:Connect(function()
                    SETTINGS.helicopterEnabled = not SETTINGS.helicopterEnabled
                    helicopterToggle.Text = SETTINGS.helicopterEnabled and "ON" or "OFF"
                    SpinFeature.setHelicopterEnabled(SETTINGS.helicopterEnabled)
                    pcall(SaveSettings)
                    if SETTINGS.helicopterEnabled then
                        startDonationMonitor()
                    elseif not SETTINGS.webhookToggle and not SETTINGS.spinSet and not SETTINGS.robuxLap and not SETTINGS.jumpOnDonation then
                        stopDonationMonitor()
                    end
                end)

                local lapToggleRow = mainPage.row(60, "1R$ = +1 Lap", "Run one lap for each Robux donated.", 74)
                local lapToggle = Instance.new("TextButton")
                lapToggle.Text = SETTINGS.robuxLap and "ON" or "OFF"
                mainPage.switch(lapToggle, lapToggleRow)
                lapToggle.MouseButton1Click:Connect(function()
                    SETTINGS.robuxLap = not SETTINGS.robuxLap
                    lapToggle.Text = SETTINGS.robuxLap and "ON" or "OFF"
                    if SETTINGS.robuxLap or SETTINGS.webhookToggle or SETTINGS.spinSet or SETTINGS.helicopterEnabled or SETTINGS.jumpOnDonation then
                        startDonationMonitor()
                    else
                        stopDonationMonitor()
                    end
                    pcall(SaveSettings)
                end)

                local presetEmotes = {
                    { name = "Annyeong", id = "9527883498" },
                    { name = "Side To Side", id = "10714366910" },
                    { name = "Twirl", id = "10714293450" },
                    { name = "Uprise", id = "10275008655" },
                    { name = "Victory", id = "10714171628" },
                    { name = "Block Partier", id = "10713988674" },
                    { name = "Shy", id = "10714369325" },
                    { name = "Helicopter", id = "76510079095692" },
                }
                local emoteRow, _, emoteStatus = mainPage.row(80, "Emote", "", nil, 110)
                emoteStatus.Position = UDim2.fromOffset(12, 77)
                emoteStatus.Size = UDim2.new(1, -24, 0, 25)

                local presetButton = Instance.new("TextButton")
                presetButton.Name = "EmotePresetPicker"
                presetButton.AnchorPoint = Vector2.new(1, 0)
                presetButton.Position = UDim2.new(1, -12, 0, 7)
                presetButton.Size = UDim2.fromOffset(156, 29)
                presetButton.TextSize = 15
                presetButton.Parent = emoteRow
                styleButton(presetButton)

                local emoteBox = Instance.new("TextBox")
                emoteBox.Name = "EmoteAssetId"
                emoteBox.Size = UDim2.new(1, -168, 0, 32)
                emoteBox.Position = UDim2.fromOffset(12, 41)
                emoteBox.Text = tostring(SETTINGS.emoteId or "")
                emoteBox.PlaceholderText = "Emote asset ID"
                emoteBox.TextSize = 16
                emoteBox.ClearTextOnFocus = false
                emoteBox.Parent = emoteRow
                styleButton(emoteBox)

                local function addEmoteButton(text, right)
                    local button = Instance.new("TextButton")
                    button.Text = text
                    button.Size = UDim2.fromOffset(64, 32)
                    button.AnchorPoint = Vector2.new(1, 0)
                    button.Position = UDim2.new(1, -right, 0, 41)
                    button.Parent = emoteRow
                    styleButton(button)
                    return button
                end
                local emotePlayBtn = addEmoteButton("Play", 84)
                local emoteStopBtn = addEmoteButton("Stop", 12)

                local presetPanel = Instance.new("Frame")
                presetPanel.Name = "EmotePresets"
                presetPanel:SetAttribute("SettingsControlVisual", true)
                presetPanel.Size = UDim2.new(1, -24, 0, 160)
                presetPanel.Position = UDim2.fromOffset(12, 104)
                presetPanel.BackgroundColor3 = UI_COLORS.input
                presetPanel.BorderSizePixel = 0
                presetPanel.Visible = false
                presetPanel.Parent = emoteRow
                local panelCorner = Instance.new("UICorner")
                panelCorner.CornerRadius = UDim.new(0, 9)
                panelCorner.Parent = presetPanel
                local padding = Instance.new("UIPadding")
                padding.PaddingTop = UDim.new(0, 8)
                padding.PaddingLeft = UDim.new(0, 8)
                padding.PaddingRight = UDim.new(0, 8)
                padding.Parent = presetPanel
                local grid = Instance.new("UIGridLayout")
                grid.FillDirectionMaxCells = 2
                grid.CellSize = UDim2.new(0.5, -4, 0, 30)
                grid.CellPadding = UDim2.fromOffset(8, 8)
                grid.SortOrder = Enum.SortOrder.LayoutOrder
                grid.Parent = presetPanel

                local autoEmoteToggleRow = mainPage.row(90, "Auto-Play Emote", "Replay the emote you selected.", 74)
                local autoEmoteToggle = Instance.new("TextButton")
                autoEmoteToggle.Text = SETTINGS.emotePlaying and "ON" or "OFF"
                mainPage.switch(autoEmoteToggle, autoEmoteToggleRow)

                local function normalizeEmoteId(value)
                    local text = tostring(value or ""):match("^%s*(.-)%s*$")
                    if text == "" then return "" end
                    return text:match("^(%d+)$") or text:match("^rbxassetid://(%d+)$")
                end
                SETTINGS.emoteId = normalizeEmoteId(SETTINGS.emoteId) or ""
                emoteBox.Text = SETTINGS.emoteId

                local presetButtons = {}
                local function refreshPresetSelection()
                    local selectedName
                    for _, preset in ipairs(presetEmotes) do
                        local selected = SETTINGS.emoteId == preset.id
                        local button = presetButtons[preset.id]
                        button.Text = (selected and "✓  " or "") .. preset.name
                        button:SetAttribute("WinterSelected", selected)
                        if selected then selectedName = preset.name end
                    end
                    presetButton.Text = (selectedName or "Presets") .. (presetPanel.Visible and "  ▲" or "  ▼")
                end
                local function showPresets(open)
                    presetPanel.Visible = open
                    emoteRow.Size = UDim2.new(1, 0, 0, open and 274 or 110)
                    refreshPresetSelection()
                end

                local currentEmoteTrack
                local function clearEmoteTrack()
                    local track = currentEmoteTrack
                    currentEmoteTrack = nil
                    if track then
                        pcall(function()
                            track:Stop(0.1)
                            track:Destroy()
                        end)
                    end
                end
                local function stopEmote()
                    clearEmoteTrack()
                    SETTINGS.emotePlaying = false
                    autoEmoteToggle.Text = "OFF"
                    pcall(SaveSettings)
                end
                local function playEmote(id)
                    if not id or id == "" then return false, "Choose a preset or enter an emote ID first." end
                    local char = LocalPlayer.Character
                    local hum = char and char:FindFirstChildOfClass("Humanoid")
                    if not hum then return false, "Wait for your character to spawn." end

                    local anim = Instance.new("Animation")
                    anim.AnimationId = "rbxassetid://" .. id
                    local loaded, track = pcall(function()
                        local animator = hum:FindFirstChildOfClass("Animator")
                        return animator and animator:LoadAnimation(anim) or hum:LoadAnimation(anim)
                    end)
                    if not loaded or not track then
                        anim:Destroy()
                        return false, "Couldn't load this emote. Try another ID."
                    end
                    local played = pcall(function()
                        track.Priority = Enum.AnimationPriority.Action
                        track.Looped = true
                        track:Play(0.12)
                    end)
                    anim:Destroy()
                    if not played then
                        track:Destroy()
                        return false, "Couldn't play this emote on your character."
                    end
                    clearEmoteTrack()
                    currentEmoteTrack = track
                    SETTINGS.emotePlaying = true
                    autoEmoteToggle.Text = "ON"
                    pcall(SaveSettings)
                    return true
                end
                local function playSelectedEmote()
                    local played, reason = playEmote(SETTINGS.emoteId)
                    emoteStatus.Text = played and "Playing selected emote." or reason
                end
                local function selectEmote(id, playNow)
                    SETTINGS.emoteId = id
                    emoteBox.Text = id
                    refreshPresetSelection()
                    pcall(SaveSettings)
                    if playNow or (SETTINGS.emotePlaying and id ~= "") then
                        playSelectedEmote()
                    else
                        if id == "" and SETTINGS.emotePlaying then stopEmote() end
                        emoteStatus.Text = id == "" and "Choose a preset or enter an emote ID." or "Emote selected. Press Play to preview."
                    end
                end
                for index, preset in ipairs(presetEmotes) do
                    local button = Instance.new("TextButton")
                    button.LayoutOrder = index
                    button.TextSize = 15
                    button.Text = preset.name
                    button.Parent = presetPanel
                    styleButton(button)
                    presetButtons[preset.id] = button
                    button.Activated:Connect(function()
                        selectEmote(preset.id)
                        showPresets(false)
                    end)
                end
                refreshPresetSelection()
                emoteStatus.Text = SETTINGS.emoteId and SETTINGS.emoteId ~= ""
                    and "Choose a preset or press Play." or "Choose a preset or enter an emote ID."

                presetButton.Activated:Connect(function() showPresets(not presetPanel.Visible) end)
                emoteBox.FocusLost:Connect(function(enterPressed)
                    local id = normalizeEmoteId(emoteBox.Text)
                    if not id then
                        emoteBox.Text = tostring(SETTINGS.emoteId or "")
                        emoteStatus.Text = "Enter a numeric Roblox emote ID."
                    elseif id ~= tostring(SETTINGS.emoteId or "") or enterPressed then
                        selectEmote(id, enterPressed)
                    else
                        emoteBox.Text = id
                    end
                end)
                emotePlayBtn.Activated:Connect(function()
                    local id = normalizeEmoteId(emoteBox.Text)
                    if not id or id == "" then
                        emoteStatus.Text = "Choose a preset or enter a numeric emote ID."
                        return
                    end
                    selectEmote(id, true)
                    showPresets(false)
                end)
                emoteStopBtn.Activated:Connect(function()
                    stopEmote()
                    emoteStatus.Text = "Emote stopped."
                end)
                autoEmoteToggle.Activated:Connect(function()
                    if SETTINGS.emotePlaying then
                        stopEmote()
                        emoteStatus.Text = "Emote stopped."
                    else
                        playSelectedEmote()
                    end
                end)
                screen.Destroying:Connect(clearEmoteTrack)

                local spinToggleRow = mainPage.row(30, "Spin On Donation", "Spin the character when a donation arrives.", 74)
                local spinToggle = Instance.new("TextButton")
                spinToggle.Text = SETTINGS.spinSet and "ON" or "OFF"
                mainPage.switch(spinToggle, spinToggleRow)
                local speedRow = mainPage.row(40, "Spin Speed Mult.", "Adjust how much donations increase spin speed.", 104)
                local speedBox = Instance.new("TextBox")
                speedBox.Text = tostring(SETTINGS.spinSpeedMultiplier or 1)
                speedBox.ClearTextOnFocus = false
                mainPage.place(speedBox, speedRow, 104)

                spinToggle.MouseButton1Click:Connect(function()
                    SETTINGS.spinSet = not SETTINGS.spinSet
                    spinToggle.Text = SETTINGS.spinSet and "ON" or "OFF"
                    pcall(SaveSettings)
                    if not SETTINGS.spinSet then
                        local char = LocalPlayer.Character
                        if char then
                            local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
                            if root then
                                if root:FindFirstChild("Spin") then
                                    root:FindFirstChild("Spin"):Destroy()
                                end
                            end
                        end
                        if not SETTINGS.webhookToggle and not SETTINGS.helicopterEnabled and not SETTINGS.robuxLap and not SETTINGS.jumpOnDonation then
                            stopDonationMonitor()
                        end
                    else
                        pcall(function()
                            local char = LocalPlayer.Character
                            if char then
                                local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
                                if root and not root:FindFirstChild("Spin") then
                                    local spinPart = Instance.new("BodyAngularVelocity")
                                    spinPart.Name = "Spin"
                                    spinPart.MaxTorque = Vector3.new(0, math.huge, 0)
                                    spinPart.Parent = root
                                    spinPart.AngularVelocity = Vector3.new(0, 0.25 * (SETTINGS.spinSpeedMultiplier or 1), 0)
                                end
                            end
                        end)
                        startDonationMonitor()
                    end
                end)

                speedBox.FocusLost:Connect(function(enter)
                    local value = tonumber(speedBox.Text)
                    if value and value > 0 then
                        SETTINGS.spinSpeedMultiplier = value
                        speedBox.Text = tostring(value)
                        pcall(SaveSettings)
                        if SETTINGS.spinSet then
                            local char = LocalPlayer.Character
                            if char then
                                local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
                                if root then
                                    local spinPart = root:FindFirstChild("Spin")
                                    if spinPart and spinPart:IsA("BodyAngularVelocity") then
                                        spinPart.AngularVelocity = Vector3.new(0, 0.25 * value, 0)
                                    end
                                end
                            end
                        end
                    else
                        speedBox.Text = tostring(SETTINGS.spinSpeedMultiplier or 1)
                    end
                end)

                local jumpToggleRow = mainPage.row(70, "Jump On Donation", "1R$ = 1 jump. Each jump adds +1 Jump Power.", 74)
                local jumpToggle = Instance.new("TextButton")
                jumpToggle.Text = SETTINGS.jumpOnDonation and "ON" or "OFF"
                mainPage.switch(jumpToggle, jumpToggleRow)
                jumpToggle.MouseButton1Click:Connect(function()
                    SETTINGS.jumpOnDonation = not SETTINGS.jumpOnDonation
                    jumpToggle.Text = SETTINGS.jumpOnDonation and "ON" or "OFF"
                    if SETTINGS.jumpOnDonation then
                        startDonationMonitor()
                    else
                        clearDonationJumps()
                        if not SETTINGS.webhookToggle and not SETTINGS.spinSet
                            and not SETTINGS.helicopterEnabled and not SETTINGS.robuxLap then
                            stopDonationMonitor()
                        end
                    end
                    pcall(SaveSettings)
                end)

                local fpsRow = extraPage.row(10, "FPS Limit", "Set a frame cap if your client supports it.", 104)
                local fpsLimitBox = Instance.new("TextBox")
                fpsLimitBox.Text = SETTINGS.fpsLimit and tostring(SETTINGS.fpsLimit) or ""
                fpsLimitBox.PlaceholderText = "5–1000"
                fpsLimitBox.ClearTextOnFocus = false
                extraPage.place(fpsLimitBox, fpsRow, 104)
                fpsLimitBox.FocusLost:Connect(function()
                    local value = normalizeFpsLimit(fpsLimitBox.Text)
                    if not value then
                        fpsLimitBox.Text = SETTINGS.fpsLimit and tostring(SETTINGS.fpsLimit) or ""
                        notify("FPS Limit", "Enter a whole number from 5 to 1000.", 4)
                        return
                    end
                    SETTINGS.fpsLimit = value
                    fpsLimitBox.Text = tostring(value)
                    pcall(SaveSettings)
                    local applied, applyError = applyFpsLimit(value)
                    if applied then
                        notify("FPS Limit", ("FPS cap set to %d."):format(value), 3)
                    elseif tostring(applyError):find("does not expose setfpscap", 1, true) then
                        notify("FPS Limit", "Saved, but this executor does not support FPS capping.", 5)
                    else
                        notify("FPS Limit", "Could not apply the FPS cap: " .. tostring(applyError), 5)
                    end
                end)

                local anonymousToggleRow = extraPage.row(20, "Anonymous Mode", "Use the game’s setting to hide your identity.", 74)
                local anonymousToggle = Instance.new("TextButton")
                anonymousToggle.Text = SETTINGS.anonymousMode and "ON" or "OFF"
                extraPage.switch(anonymousToggle, anonymousToggleRow)
                anonymousToggle.MouseButton1Click:Connect(function()
                    local requested = not SETTINGS.anonymousMode
                    local applied, applyError = setAnonymousModeEnabled(requested)
                    if not applied then
                        notify("Anonymous Mode", applyError, 5)
                        return
                    end
                    SETTINGS.anonymousMode = requested
                    anonymousToggle.Text = requested and "ON" or "OFF"
                    pcall(SaveSettings)
                    notify("Anonymous Mode", requested and "Enable request sent." or "Disable request sent.", 4)
                end)

                local donationEmoteToggleRow = extraPage.row(30, "Donation Chat Emote", "Send a random wave, cheer, or laugh on donation.", 74)
                local donationEmoteToggle = Instance.new("TextButton")
                donationEmoteToggle.Text = SETTINGS.donationEmoteEnabled and "ON" or "OFF"
                extraPage.switch(donationEmoteToggle, donationEmoteToggleRow)
                donationEmoteToggle.MouseButton1Click:Connect(function()
                    SETTINGS.donationEmoteEnabled = not SETTINGS.donationEmoteEnabled
                    donationEmoteToggle.Text = SETTINGS.donationEmoteEnabled and "ON" or "OFF"
                    pcall(SaveSettings)
                    notify("Donation Chat Emote", SETTINGS.donationEmoteEnabled and "Enabled." or "Disabled.", 4)
                end)

                -- The Advent calendar temporarily takes this toggle's daily claim slot.
                local ADVENT_OPENS_AT = 1796083200
                local ADVENT_DOOR_COUNT = 25
                local function getAdventClaimTarget()
                    local door = math.floor((os.time() - ADVENT_OPENS_AT) / 86400) + 1
                    if door < 1 or door > ADVENT_DOOR_COUNT then return nil, nil end
                    local seasonRuntime = ReplicatedStorage:FindFirstChild("SeasonRuntime")
                    local advent = seasonRuntime and seasonRuntime:FindFirstChild("Advent")
                    local replicated = advent and advent:FindFirstChild("Replicated")
                    local remote = replicated and replicated:FindFirstChild("Remote")
                    if remote and remote:IsA("RemoteFunction") then return remote, door end
                    return nil, nil
                end

                local rewardRow, rewardTitle, rewardHint = extraPage.row(40, "Auto Claim Daily Rewards",
                    "Claim when available, then wait for the daily reset.", 74)
                local autoClaimDailyRewardsButton = Instance.new("TextButton")
                autoClaimDailyRewardsButton.Text = SETTINGS.autoClaimDailyRewards and "ON" or "OFF"
                extraPage.switch(autoClaimDailyRewardsButton, rewardRow)
                local function refreshAutoClaimDailyRewardsButton()
                    local enabled = SETTINGS.autoClaimDailyRewards == true
                    local adventRemote = getAdventClaimTarget()
                    local featureName = adventRemote and "Auto Claim Advent Rewards" or "Auto Claim Daily Rewards"
                    rewardTitle.Text = featureName
                    autoClaimDailyRewardsButton.Text = enabled and "ON" or "OFF"
                    rewardHint.Text = adventRemote
                        and "Claims today's Advent door when available."
                        or "Claims when available and waits for the next daily reset."
                end
                refreshAutoClaimDailyRewardsButton()
                autoClaimDailyRewardsButton.MouseButton1Click:Connect(function()
                    SETTINGS.autoClaimDailyRewards = not (SETTINGS.autoClaimDailyRewards == true)
                    refreshAutoClaimDailyRewardsButton()
                    pcall(SaveSettings)
                end)

                task.spawn(function()
                    local nextRewardClaimAt = 0
                    local lastRewardMode = nil
                    while rewardRow:IsDescendantOf(screen) do
                        local adventRemote, adventDoor = getAdventClaimTarget()
                        local rewardMode = adventRemote and "advent" or "daily"
                        if rewardMode ~= lastRewardMode then
                            lastRewardMode = rewardMode
                            nextRewardClaimAt = 0
                            refreshAutoClaimDailyRewardsButton()
                        end
                        if SETTINGS.autoClaimDailyRewards == true and os.time() >= nextRewardClaimAt then
                            if adventRemote then
                                nextRewardClaimAt = os.time() + 60
                                local callOk, claimed, rewardData, adventStatus = pcall(function()
                                    return adventRemote:InvokeServer("Claim", adventDoor)
                                end)
                                local status = type(adventStatus) == "table" and adventStatus
                                    or (type(rewardData) == "table" and rewardData or nil)
                                if callOk and (claimed == true or (status and status.claimed == true)) then
                                    local resetsAt = status and tonumber(status.resetsAt) or nil
                                    nextRewardClaimAt = resetsAt and resetsAt > os.time() and resetsAt or (os.time() + 86400)
                                    if claimed == true then
                                        notify("Advent Rewards", ("Door %d claimed."):format(adventDoor), 5)
                                    end
                                end
                            else
                                local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
                                local mainGui = playerGui and playerGui:FindFirstChild("Main")
                                local folder = mainGui and mainGui:FindFirstChild("Folder")
                                local dailyLogins = folder and folder:FindFirstChild("DailyLogins")
                                local dailyRewardsScript = dailyLogins and dailyLogins:FindFirstChild("DailyRewardsScript")
                                local dailyRewardsRemote = ReplicatedStorage:FindFirstChild("DailyRewards")
                                if dailyRewardsScript and dailyRewardsScript:IsA("LocalScript")
                                    and dailyRewardsRemote and dailyRewardsRemote:IsA("RemoteFunction") then
                                    local callOk, claimed, rewardData, dailyStatus = pcall(function()
                                        return dailyRewardsRemote:InvokeServer("Claim")
                                    end)
                                    if callOk and claimed == true then
                                        local resetsAt = type(dailyStatus) == "table" and tonumber(dailyStatus.resetsAt) or nil
                                        nextRewardClaimAt = resetsAt and resetsAt > os.time() and resetsAt or (os.time() + 86400)
                                        notify("Daily Rewards", "Daily reward claimed.", 5)
                                    else
                                        nextRewardClaimAt = os.time() + 60
                                    end
                                else
                                    nextRewardClaimAt = os.time() + 60
                                end
                            end
                        end
                        task.wait(5)
                    end
                end)
                local donoEffectsToggleRow = extraPage.row(50, "Disable Dono Effects", "Hide global donation effects.", 74)
                local donoEffectsToggle = Instance.new("TextButton")
                donoEffectsToggle.Text = SETTINGS.disableDonoEffects and "ON" or "OFF"
                extraPage.switch(donoEffectsToggle, donoEffectsToggleRow)
                donoEffectsToggle.MouseButton1Click:Connect(function()
                    local requested = not (SETTINGS.disableDonoEffects == true)
                    local applied, applyError = setDonationEventsEnabled(not requested)
                    if not applied then
                        notify("Disable Dono Effects", tostring(applyError), 5)
                        return
                    end
                    SETTINGS.disableDonoEffects = requested
                    donoEffectsToggle.Text = requested and "ON" or "OFF"
                    pcall(SaveSettings)
                    notify("Disable Dono Effects", requested and "Donation effects disabled." or "Donation effects enabled.", 4)
                end)

                SpinFeature.setHelicopterEnabled(SETTINGS.helicopterEnabled)

                -- Auto-play emote on UI/script execution if an emote is selected
                pcall(function()
                    if SETTINGS.emoteId and tostring(SETTINGS.emoteId) ~= "" and SETTINGS.emotePlaying then
                        local function attemptPlay()
                            local char = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
                            local hum = char:FindFirstChildOfClass("Humanoid")
                            if not hum then
                                for i=1,20 do
                                    hum = char:FindFirstChildOfClass("Humanoid")
                                    if hum then break end
                                    task.wait(0.05)
                                end
                            end
                            pcall(function() playEmote(SETTINGS.emoteId) end)
                        end

                        -- (Periodic Jump and Spin controls moved below emote block for consistent layout)
                        if SETTINGS.emotePlaying then
                            if LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid") then
                                pcall(attemptPlay)
                            else
                                LocalPlayer.CharacterAdded:Connect(function()
                                    task.wait(0.5)
                                    pcall(attemptPlay)
                                end)
                            end
                        end
                    end
                end)
            end

            local uiState = { serverStayTime = serverStayTime, hopRangeText = hopRangeText, autoServerHopEnabled = autoServerHopEnabled, autoServerHopTask = autoServerHopTask, manualHopTask = manualHopTask }
            local function syncServerHopState(state)
                serverStayTime = state.serverStayTime
                hopRangeText = state.hopRangeText
                autoServerHopEnabled = state.autoServerHopEnabled
                autoServerHopTask = state.autoServerHopTask
                manualHopTask = state.manualHopTask
            end
            -- Server-Hop tab moved to its own module.
            ServerHopUIModule.create({
                autoUpdateBoothText = autoUpdateBoothText,
                claimBooth = claimBooth,
                enableAntiAfk = enableAntiAfk,
                ensureSpinPart = ensureSpinPart,
                getLocalRaisedValue = getLocalRaisedValue,
                HttpService = HttpService,
                LocalPlayer = LocalPlayer,
                notify = notify,
                parseAmount = parseAmount,
                parseRange = parseRange,
                parseRangeGlobal = parseRangeGlobal,
                Players = Players,
                postWebhookEvent = postWebhookEvent,
                publishBoothProgress = publishBoothProgress,
                ReplicatedStorage = ReplicatedStorage,
                resetServerHopAttemptCount = resetServerHopAttemptCount,
                resolveDonationDonor = resolveDonationDonor,
                sendPlainWebhook = sendPlainWebhook,
                serverHopNow = serverHopNow,
                serverSearchAttempt = serverSearchAttempt,
                supportsVoiceHop = dependencies.supportsVoiceHop == true,
                normalizeVoiceHopChance = ConfigModule.normalizeVoiceHopChance,
                createSettingsPage = createSettingsPage,
                SETTINGS = SETTINGS,
                simulateTouchTapPulse = simulateTouchTapPulse,
                SpinFeature = SpinFeature,
                startDonationMonitor = startDonationMonitor,
                stopDonationMonitor = stopDonationMonitor,
                styleButton = styleButton,
                tabFrames = tabFrames,
                trackerRequest = trackerRequest,
                trackerSessionId = trackerSessionId,
                updateBoothText = updateBoothText,
                state = uiState,
                SaveSettings = SaveSettings,
                syncState = syncServerHopState,
            })

            -- Settings tab removed per user request

            -- Webhook tab moved to its own module.
            WebhookUIModule.create({
                autoServerHopEnabled = autoServerHopEnabled,
                autoServerHopTask = autoServerHopTask,
                autoUpdateBoothText = autoUpdateBoothText,
                claimBooth = claimBooth,
                enableAntiAfk = enableAntiAfk,
                ensureSpinPart = ensureSpinPart,
                getLocalRaisedValue = getLocalRaisedValue,
                hopRangeText = hopRangeText,
                LocalPlayer = LocalPlayer,
                notify = notify,
                parseAmount = parseAmount,
                parseRange = parseRange,
                postWebhookEvent = postWebhookEvent,
                publishBoothProgress = publishBoothProgress,
                ReplicatedStorage = ReplicatedStorage,
                resolveDonationDonor = resolveDonationDonor,
                SaveSettings = SaveSettings,
                sendPlainWebhook = sendPlainWebhook,
                serverHopNow = serverHopNow,
                serverStayTime = serverStayTime,
                SETTINGS = SETTINGS,
                simulateTouchTapPulse = simulateTouchTapPulse,
                SpinFeature = SpinFeature,
                startDonationMonitor = startDonationMonitor,
                stopDonationMonitor = stopDonationMonitor,
                styleButton = styleButton,
                tabFrames = tabFrames,
                createSettingsPage = createSettingsPage,
                updateBoothText = updateBoothText,
            })

            -- Chat tab
            do
                local page = createSettingsPage(tabFrames.Chat, "Chat")
                local thankRow = page.row(10, "Auto Thank You", "Send a chat message when someone donates.", 74)
                local autoToggle = Instance.new("TextButton")
                autoToggle.Text = SETTINGS.chatAutoThankYou and "ON" or "OFF"
                page.switch(autoToggle, thankRow)
                autoToggle.MouseButton1Click:Connect(function()
                    SETTINGS.chatAutoThankYou = not SETTINGS.chatAutoThankYou
                    autoToggle.Text = SETTINGS.chatAutoThankYou and "ON" or "OFF"
                    pcall(SaveSettings)
                end)

                page.row(20, "Spin Messages", "With Spin On Donation on, PW reports the actual speed increase, including the multiplier.")
                for i = 1, 3 do
                    local messageRow = page.row(20 + i * 10, ("Thank You Message %d"):format(i), nil, nil, 78)
                    local msgBox = Instance.new("TextBox")
                    msgBox.Size = UDim2.new(1, -24, 0, 32)
                    msgBox.Position = UDim2.fromOffset(12, 34)
                    msgBox.Text = tostring(SETTINGS.thankYouMessages[i] or "")
                    msgBox.TextXAlignment = Enum.TextXAlignment.Left
                    msgBox.TextSize = 16
                    msgBox.ClearTextOnFocus = false
                    msgBox.Parent = messageRow
                    styleButton(msgBox)
                    msgBox.FocusLost:Connect(function()
                        SETTINGS.thankYouMessages[i] = tostring(msgBox.Text or "")
                        pcall(SaveSettings)
                    end)
                end
            end

            -- Fade-in removed: UI elements appear immediately (user requested no fade)

            if SETTINGS.webhookToggle or SETTINGS.spinSet or SETTINGS.helicopterEnabled or SETTINGS.robuxLap or SETTINGS.jumpOnDonation then
                startDonationMonitor()
            end
            local pendingServerHopWebhook = SETTINGS.pendingServerHopWebhook
            SETTINGS.pendingServerHopWebhook = nil
            if type(pendingServerHopWebhook) == "table"
                and pendingServerHopWebhook.serverId ~= nil
                and tostring(pendingServerHopWebhook.serverId) == tostring(game.JobId) then
                local landedPlayers = tonumber(pendingServerHopWebhook.players) or 0
                SETTINGS.serverHopStatus = ("Success — joined a %d-player server"):format(landedPlayers)
                SETTINGS.serverHopActive = true
                task.defer(function()
                    pcall(sendPlainWebhook, ("@%s serverhopped"):format(tostring(LocalPlayer.Name)))
                end)
                task.delay(8, function()
                    SETTINGS.serverHopActive = false
                end)
            end
            local function claimBoothAndRefreshText()
                pcall(function() claimBooth() end)
                if autoUpdateBoothText then
                    task.delay(1.5, function()
                        if not autoUpdateBoothText or not SETTINGS.boothText then return end
                        local raisedValue = getLocalRaisedValue()
                        if raisedValue ~= nil and publishBoothProgress then
                            pcall(publishBoothProgress, raisedValue)
                        else
                            pcall(updateBoothText, SETTINGS.boothText, true)
                        end
                    end)
                end
            end

            -- Claim on startup and refresh saved booth text after each hop/respawn when enabled.
            pcall(function()
                task.spawn(function()
                    for attempt = 1, 15 do
                        if LocalPlayer and LocalPlayer.Character then
                            notify("Booth Claim", "Preparing to claim the next available booth...", 3)
                            claimBoothAndRefreshText()
                            break
                        end
                        task.wait(0.5)
                    end
                end)

                LocalPlayer.CharacterAdded:Connect(function(character)
                    task.spawn(function()
                        pcall(function() ensureSpinPart(character) end)
                        pcall(function() SpinFeature.ensureHelicopter() end)
                    end)
                    task.wait(1)
                    notify("Booth Claim", "Character respawned; attempting booth claim...", 3)
                    claimBoothAndRefreshText()
                end)
            end)
            if SETTINGS.spinSet then pcall(ensureSpinPart) end
            if SETTINGS.antiAfk then pcall(enableAntiAfk) end
            -- spin feature removed
            -- Touch-prevent AFK: send a small simulated tap pulse every 2 minutes
            task.spawn(function()
                local interval = 120
                while true do
                    if SETTINGS.touchPreventAFK then
                        simulateTouchTapPulse()
                    end
                    task.wait(interval)
                end
            end)
            -- Periodic jump feature removed
            if autoServerHopEnabled and not autoServerHopTask then
                autoServerHopTask = task.spawn(function()
                    while autoServerHopEnabled do
                        local waitTime = math.clamp(math.floor(tonumber(serverStayTime) or 30), 1, 180) * 60
                        notify("Auto Server Hop", ("Next hop in %d minutes"):format(math.floor(waitTime/60)), 5)
                        for _ = 1, waitTime do
                            if not autoServerHopEnabled then break end
                            task.wait(1)
                        end
                        if not autoServerHopEnabled then break end
                        local txt = hopRangeText or "19-22"
                        local mn, mx = parseRange(txt)
                        if mn then serverHopNow(mn, mx, true, SETTINGS.autoHopSearchSource, true) end
                    end
                    autoServerHopTask = nil
                end)
            end
            applyTheme(screen)
            addButtonSounds(screen)
            SpinFeature.startBoothReturnMonitor()
            screen.Enabled = true
            task.defer(trackPresence)
            return screen
        end
    end
end

return UI
