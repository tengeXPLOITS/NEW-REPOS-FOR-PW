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
            local WINTER_COLORS = {
                background = Color3.fromRGB(20, 26, 35),
                panel = Color3.fromRGB(30, 38, 50),
                surface = Color3.fromRGB(42, 54, 69),
                input = Color3.fromRGB(25, 33, 44),
                active = Color3.fromRGB(56, 105, 137),
                edge = Color3.fromRGB(76, 96, 114),
                text = Color3.fromRGB(238, 244, 248),
                muted = Color3.fromRGB(167, 186, 200),
                ice = Color3.fromRGB(143, 211, 241),
                badge = Color3.fromRGB(55, 62, 72),
                badgeText = Color3.fromRGB(220, 227, 232),
                badgeEdge = Color3.fromRGB(95, 108, 120),
                titleTop = Color3.fromRGB(49, 84, 107),
                titleBottom = Color3.fromRGB(31, 56, 76),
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
                local function makeSound(name, volume, speed, duration)
                    local sound = Instance.new("Sound")
                    sound.Name = name
                    sound.SoundId = "rbxasset://sounds/volume_slider.ogg"
                    sound.PlaybackSpeed = speed
                    sound.PlaybackRegionsEnabled = true
                    sound.PlaybackRegion = NumberRange.new(0, duration * speed)
                    sound.Parent = screen
                    local fade = TweenService:Create(sound, TweenInfo.new(duration, Enum.EasingStyle.Quad), {Volume = 0})
                    local function play()
                        fade:Cancel()
                        sound:Stop()
                        sound.Volume = volume
                        sound:Play()
                        fade:Play()
                    end
                    return sound, play
                end

                local hoverSound, playHover = makeSound("ButtonHover", 0.055, 1.6, 0.11)
                local actionSound, playAction = makeSound("ButtonTap", 0.12, 1.18, 0.16)
                local enableSound, playEnable = makeSound("SettingEnabled", 0.16, 1.03, 0.24)
                local lastHoverAt = -math.huge
                local connected = setmetatable({}, {__mode = "k"})
                local function connectButton(button)
                    if not button:IsA("GuiButton") or connected[button] then return end
                    connected[button] = true
                    button.MouseEnter:Connect(function()
                        if not screen.Enabled or not button.Visible or not button.Interactable
                            or enableSound.IsPlaying or actionSound.IsPlaying then return end
                        local now = os.clock()
                        if now - lastHoverAt < 0.09 then return end
                        lastHoverAt = now
                        playHover()
                    end)
                    local enabled
                    if button:IsA("TextButton") then enabled = readToggleState(button) end
                    if enabled == nil then
                        button.Activated:Connect(function()
                            if screen.Enabled and button:IsDescendantOf(screen) then
                                hoverSound:Stop()
                                enableSound:Stop()
                                playAction()
                            end
                        end)
                        return
                    end
                    button:GetPropertyChangedSignal("Text"):Connect(function()
                        local nextEnabled = readToggleState(button)
                        if nextEnabled == nil or nextEnabled == enabled then return end
                        enabled = nextEnabled
                        if not screen.Enabled or not button:IsDescendantOf(screen) then return end
                        hoverSound:Stop()
                        if enabled then
                            actionSound:Stop()
                            playEnable()
                        else
                            enableSound:Stop()
                            playAction()
                        end
                    end)
                end
                for _, object in ipairs(screen:GetDescendants()) do
                    connectButton(object)
                end
                screen.DescendantAdded:Connect(connectButton)
            end
            local function applyWinterStyle(object)
                pcall(function()
                    if object:IsA("TextLabel") then
                        object.Font = UI_FONT
                        if object.Name == "LiveUsersTracker" then
                            object.TextColor3 = WINTER_COLORS.badgeText
                            object.BackgroundColor3 = WINTER_COLORS.badge
                        else
                            object.TextColor3 = (object.Name == "FeatureHint" or object.Name == "SidebarTitle") and WINTER_COLORS.muted or WINTER_COLORS.text
                            if object.BackgroundTransparency < 1 then object.BackgroundColor3 = WINTER_COLORS.surface end
                        end
                    elseif object:IsA("TextButton") then
                        object.Font = UI_FONT
                        if object.Name == "GoalColorOption" then
                            local color = GOAL_BAR_COLORS[object:GetAttribute("GoalBarColor")]
                            object.TextColor3 = Color3.fromRGB(27, 34, 44)
                            object.BackgroundColor3 = color and color.swatch or WINTER_COLORS.surface
                        else
                            object.TextColor3 = WINTER_COLORS.text
                            object.BackgroundColor3 = buttonUsesActiveColor(object) and WINTER_COLORS.active or WINTER_COLORS.surface
                        end
                    elseif object:IsA("TextBox") then
                        object.Font = UI_FONT
                        object.TextColor3 = WINTER_COLORS.text
                        object.BackgroundColor3 = WINTER_COLORS.input
                        object.PlaceholderColor3 = WINTER_COLORS.muted
                    elseif object:IsA("ImageButton") then
                        object.BackgroundColor3 = WINTER_COLORS.background
                    elseif object:IsA("Frame") and object.BackgroundTransparency < 1 then
                        if object:GetAttribute("SettingsControlVisual") then return end
                        object.BackgroundColor3 = object.Name == "TapRipple" and WINTER_COLORS.ice
                            or object.Name == "MainFrame" and WINTER_COLORS.background
                            or object.Name == "TabAccent" and WINTER_COLORS.ice or WINTER_COLORS.panel
                    elseif object:IsA("UIStroke") then
                        if object.Parent and object.Parent.Name == "GoalColorOption" then
                            local selected = object.Parent:GetAttribute("GoalColorSelected") == true
                            object.Color = selected and WINTER_COLORS.text or WINTER_COLORS.edge
                            object.Thickness = selected and 2 or 1
                        else
                            object.Color = object.Parent and object.Parent.Name == "LiveUsersTracker" and WINTER_COLORS.badgeEdge
                                or object.Parent and object.Parent.Name == "TabButton" and object.Parent:GetAttribute("WinterSelected") and WINTER_COLORS.ice
                                or WINTER_COLORS.edge
                        end
                    elseif object:IsA("UIGradient") then
                        if object.Parent and object.Parent.Name == "TitleBar" then
                            object.Color = ColorSequence.new(WINTER_COLORS.titleTop, WINTER_COLORS.titleBottom)
                        else
                            object.Color = ColorSequence.new(WINTER_COLORS.panel, WINTER_COLORS.background)
                        end
                    end
                end)
            end
            local function applyWinterTheme(root)
                for _, object in ipairs(root:GetDescendants()) do
                    applyWinterStyle(object)
                end
                root.DescendantAdded:Connect(applyWinterStyle)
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
                        return buttonUsesActiveColor(btn) and WINTER_COLORS.active or WINTER_COLORS.surface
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
                    stroke.Color = WINTER_COLORS.edge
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
                        tint(base:Lerp(WINTER_COLORS.ice, 0.18), 0.08)
                        local point = Vector2.new(input.Position.X, input.Position.Y) - btn.AbsolutePosition
                        local diameter = math.max(btn.AbsoluteSize.X, btn.AbsoluteSize.Y) * 2
                        if diameter <= 0 then return end
                        local ripple = Instance.new("Frame")
                        ripple.Name = "TapRipple"
                        ripple.Size = UDim2.fromOffset(0, 0)
                        ripple.Position = UDim2.fromOffset(math.clamp(point.X, 0, btn.AbsoluteSize.X), math.clamp(point.Y, 0, btn.AbsoluteSize.Y))
                        ripple.AnchorPoint = Vector2.new(0.5, 0.5)
                        ripple.BackgroundColor3 = WINTER_COLORS.ice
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
                    btn.MouseEnter:Connect(function() tint(base:Lerp(WINTER_COLORS.ice, 0.07), 0.16) end)
                    btn.MouseLeave:Connect(function() tint(base, 0.16) end)
                end)
            end

            local function styleFeatureLabel(label)
                label.Font = UI_FONT
                label.TextSize = 14
                label.TextWrapped = true
                label.TextColor3 = Color3.fromRGB(235, 240, 245)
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
                scroll.ScrollBarImageColor3 = WINTER_COLORS.edge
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
                    card.BackgroundColor3 = WINTER_COLORS.background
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
                    place(button, card, 74, 32)
                    button.TextTransparency = 1
                    button.AutoButtonColor = false

                    local track = Instance.new("Frame")
                    track:SetAttribute("SettingsControlVisual", true)
                    track.Size = UDim2.fromScale(1, 1)
                    track.ZIndex = button.ZIndex + 1
                    rounded(track, 16)
                    track.Parent = button
                    local knob = Instance.new("Frame")
                    knob:SetAttribute("SettingsControlVisual", true)
                    knob.AnchorPoint = Vector2.new(0, 0.5)
                    knob.Size = UDim2.fromOffset(20, 20)
                    knob.ZIndex = track.ZIndex + 1
                    rounded(knob, 10)
                    knob.Parent = track
                    local badge = label(track, "", 11)
                    badge.TextXAlignment = Enum.TextXAlignment.Center
                    badge.Size = UDim2.fromOffset(33, 32)
                    badge.ZIndex = track.ZIndex + 1
                    local motion, previousState
                    local function update(animate)
                        local enabled = readToggleState(button) == true
                        if previousState == enabled then return end
                        previousState = enabled
                        badge.Text = enabled and "ON" or "OFF"
                        badge.Position = UDim2.fromOffset(enabled and 5 or 34, 0)
                        track.BackgroundColor3 = enabled and WINTER_COLORS.active or WINTER_COLORS.input
                        knob.BackgroundColor3 = enabled and WINTER_COLORS.ice or WINTER_COLORS.muted
                        local position = UDim2.new(0, enabled and 48 or 6, 0.5, 0)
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
                    track.BackgroundColor3 = WINTER_COLORS.surface
                    rounded(track, 3)
                    track.Parent = hit
                    local fill = Instance.new("Frame")
                    fill:SetAttribute("SettingsControlVisual", true)
                    fill.BackgroundColor3 = WINTER_COLORS.ice
                    fill.BorderSizePixel = 0
                    rounded(fill, 3)
                    fill.Parent = track
                    local thumb = Instance.new("Frame")
                    thumb:SetAttribute("SettingsControlVisual", true)
                    thumb.AnchorPoint = Vector2.new(0.5, 0.5)
                    thumb.Size = UDim2.fromOffset(14, 14)
                    thumb.BackgroundColor3 = WINTER_COLORS.text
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

            local function addFeatureHint(parent, text, x, y, width)
                local hint = Instance.new("TextLabel")
                hint.Name = "FeatureHint"
                hint.Size = UDim2.new(0, width or 190, 0, 18)
                hint.Position = UDim2.new(0, x, 0, y)
                hint.BackgroundTransparency = 1
                hint.Font = UI_FONT
                hint.TextSize = 10
                hint.TextColor3 = Color3.fromRGB(164, 172, 184)
                hint.TextXAlignment = Enum.TextXAlignment.Left
                hint.TextYAlignment = Enum.TextYAlignment.Center
                hint.TextWrapped = true
                hint.Text = text
                hint.Parent = parent
                return hint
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
            hopStatusBox.BackgroundColor3 = WINTER_COLORS.panel
            hopStatusBox.BackgroundTransparency = 1
            hopStatusBox.BorderSizePixel = 0
            hopStatusBox.Visible = false
            hopStatusBox.ZIndex = 20
            hopStatusBox.Parent = screen
            local hopStatusGradient = Instance.new("UIGradient")
            hopStatusGradient.Color = ColorSequence.new(WINTER_COLORS.panel, WINTER_COLORS.background)
            hopStatusGradient.Rotation = 0
            hopStatusGradient.Parent = hopStatusBox
            local hopStatusCorner = Instance.new("UICorner")
            hopStatusCorner.CornerRadius = UDim.new(0, 10)
            hopStatusCorner.Parent = hopStatusBox
            local hopStatusStroke = Instance.new("UIStroke")
            hopStatusStroke.Color = WINTER_COLORS.ice
            hopStatusStroke.Transparency = 1
            hopStatusStroke.Thickness = 1
            hopStatusStroke.Parent = hopStatusBox
            local hopStatusAccent = Instance.new("Frame")
            hopStatusAccent.Size = UDim2.new(0, 4, 1, -20)
            hopStatusAccent.Position = UDim2.new(0, 7, 0, 10)
            hopStatusAccent.BackgroundColor3 = WINTER_COLORS.ice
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
            hopStatusTitle.TextColor3 = Color3.fromRGB(155, 245, 207)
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
            hopStatusText.TextColor3 = Color3.fromRGB(226, 235, 242)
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
            activityFrame.BackgroundColor3 = WINTER_COLORS.panel
            activityFrame.BackgroundTransparency = 1
            activityFrame.BorderSizePixel = 0
            activityFrame.Visible = false
            activityFrame.ZIndex = 18
            activityFrame.Parent = screen
            local activityCorner = Instance.new("UICorner")
            activityCorner.CornerRadius = UDim.new(0, 9)
            activityCorner.Parent = activityFrame
            local activityStroke = Instance.new("UIStroke")
            activityStroke.Color = WINTER_COLORS.ice
            activityStroke.Transparency = 1
            activityStroke.Thickness = 1
            activityStroke.Parent = activityFrame
            local activityText = Instance.new("TextLabel")
            activityText.Size = UDim2.new(1, -18, 1, -10)
            activityText.Position = UDim2.new(0, 9, 0, 5)
            activityText.BackgroundTransparency = 1
            activityText.Font = Enum.Font.GothamSemibold
            activityText.Text = ""
            activityText.TextColor3 = Color3.fromRGB(245, 255, 247)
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
            local mainFrame = Instance.new("Frame")
            mainFrame.Name = "MainFrame"
            mainFrame.Size = UDim2.new(0, MAIN_W, 0, MAIN_H)
            -- position bottom-left, keep margin and ensure it's visible on mobile
            mainFrame.AnchorPoint = Vector2.new(0, 1)
            mainFrame.Position = UDim2.new(0, 12, 1, -12)
            mainFrame.BackgroundColor3 = WINTER_COLORS.background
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
            titleBar.Size = UDim2.new(1, 0, 0, 36)
            titleBar.Position = UDim2.new(0, 0, 0, 0)
            titleBar.BackgroundColor3 = WINTER_COLORS.titleTop
            titleBar.BackgroundTransparency = 0
            titleBar.Parent = mainFrame
            titleBar.Active = true
            titleBar.ZIndex = 50
            local titleGradient = Instance.new("UIGradient")
            titleGradient.Color = ColorSequence.new{
                ColorSequenceKeypoint.new(0, WINTER_COLORS.titleTop),
                ColorSequenceKeypoint.new(1, WINTER_COLORS.titleBottom),
            }
            titleGradient.Rotation = 90
            titleGradient.Parent = titleBar
            local titleStroke = Instance.new("UIStroke")
            titleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            titleStroke.Color = WINTER_COLORS.edge
            titleStroke.Thickness = 1
            titleStroke.Parent = titleBar
            local titleLblTop = Instance.new("TextLabel")
            titleLblTop.Size = UDim2.new(1, -56, 0, 36)
            titleLblTop.Position = UDim2.new(0, 42, 0, 0)
            titleLblTop.BackgroundTransparency = 1
            titleLblTop.Text = "❄ PLS WAIT ❄ / 📧 p9sn"
            titleLblTop.Font = Enum.Font.GothamBlack
            titleLblTop.TextSize = 18
            titleLblTop.TextColor3 = Color3.fromRGB(240,240,240)
            titleLblTop.TextXAlignment = Enum.TextXAlignment.Left
            titleLblTop.Parent = titleBar

            local liveUsersLabel = Instance.new("TextLabel")
            liveUsersLabel.Name = "LiveUsersTracker"
            liveUsersLabel.Size = UDim2.new(0, 180, 0, 22)
            liveUsersLabel.Position = UDim2.new(1, -226, 0, 7)
            liveUsersLabel.BackgroundColor3 = WINTER_COLORS.badge
            liveUsersLabel.BorderSizePixel = 0
            liveUsersLabel.Font = Enum.Font.GothamSemibold
            liveUsersLabel.Text = "LIVE UI SESSIONS: …"
            liveUsersLabel.TextColor3 = WINTER_COLORS.badgeText
            liveUsersLabel.TextSize = 9
            liveUsersLabel.ZIndex = 51
            liveUsersLabel.Parent = titleBar
            local liveUsersCorner = Instance.new("UICorner")
            liveUsersCorner.CornerRadius = UDim.new(0, 6)
            liveUsersCorner.Parent = liveUsersLabel
            local liveUsersStroke = Instance.new("UIStroke")
            liveUsersStroke.Color = WINTER_COLORS.badgeEdge
            liveUsersStroke.Thickness = 1
            liveUsersStroke.Parent = liveUsersLabel
            titleLblTop.Size = UDim2.new(1, -278, 0, 36)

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
                    liveUsersLabel.TextColor3 = WINTER_COLORS.badgeText
                    liveUsersLabel.BackgroundColor3 = WINTER_COLORS.badge
                    task.wait(30)
                end
                trackerRequest("/v1/leave", "POST", {
                    sessionId = trackerSessionId,
                    placeId = tostring(game.PlaceId),
                })
            end

            -- Chevron folds the window down to its title bar, like the older UI.
            local titleChevron = Instance.new("TextButton")
            titleChevron.Name = "TitleChevron"
            titleChevron.Size = UDim2.fromOffset(26, 26)
            titleChevron.Position = UDim2.fromOffset(8, 5)
            titleChevron.Text = "▾"
            titleChevron.Rotation = 180
            titleChevron.TextColor3 = WINTER_COLORS.text
            titleChevron.TextSize = 21
            titleChevron.ZIndex = 52
            titleChevron.Parent = titleBar
            styleButton(titleChevron)
            titleChevron.TextSize = 21
            titleChevron.BackgroundTransparency = 1
            local chevronStroke = titleChevron:FindFirstChildOfClass("UIStroke")
            if chevronStroke then chevronStroke.Transparency = 1 end

            -- Dragging logic (mouse + touch)
            do
                local dragging = false
                local dragInput = nil
                local dragStart = nil
                local startPos = nil
                local function update(input)
                    local delta = input.Position - dragStart
                    local newX = startPos.X.Offset + delta.X
                    local newY = startPos.Y.Offset + delta.Y
                    mainFrame.Position = UDim2.new(startPos.X.Scale, newX, startPos.Y.Scale, newY)
                end
                titleBar.InputBegan:Connect(function(input)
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
                local collapsed = false
                local collapsing = false
                local foldedContents = {}
                titleChevron.MouseButton1Click:Connect(function()
                    if collapsing then return end
                    collapsing = true
                    collapsed = not collapsed
                    if not collapsed then
                        for child, wasVisible in pairs(foldedContents) do
                            if child.Parent then child.Visible = wasVisible end
                        end
                        table.clear(foldedContents)
                    end
                    local height = collapsed and 36 or MAIN_H
                    local position = mainFrame.Position
                    local targetPosition = UDim2.new(position.X.Scale, position.X.Offset,
                        position.Y.Scale, position.Y.Offset + (height - mainFrame.Size.Y.Offset) * uiScale.Scale)
                    local fold = TweenService:Create(mainFrame,
                        TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut),
                        {Size = UDim2.fromOffset(MAIN_W, height), Position = targetPosition})
                    TweenService:Create(titleChevron, TweenInfo.new(0.26),
                        {Rotation = collapsed and 0 or 180}):Play()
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
            mainCorner.CornerRadius = UDim.new(0,9)
            mainCorner.Parent = mainFrame
            local mainStroke = Instance.new("UIStroke")
            mainStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            mainStroke.Color = WINTER_COLORS.edge
            mainStroke.Thickness = 1
            mainStroke.Parent = mainFrame

            -- Decorative squiggle layers removed per user request

            -- Left menu column
            local leftCol = Instance.new("Frame")
            leftCol.Name = "LeftCol"
            leftCol.Size = UDim2.new(0, LEFT_W, 1, -60)
            -- lower left column so the titlebar doesn't overlap the first button
            leftCol.Position = UDim2.new(0, GAP, 0, 48)
            leftCol.BackgroundColor3 = WINTER_COLORS.panel
            leftCol.BackgroundTransparency = 0
            leftCol.Parent = mainFrame
            local leftCorner = Instance.new("UICorner")
            leftCorner.CornerRadius = UDim.new(0, 7)
            leftCorner.Parent = leftCol
            local leftStroke = Instance.new("UIStroke")
            leftStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            leftStroke.Color = WINTER_COLORS.edge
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
            sidebarTitle.TextColor3 = WINTER_COLORS.muted
            sidebarTitle.Parent = leftCol
            local sidebarPadding = Instance.new("UIPadding")
            sidebarPadding.PaddingLeft = UDim.new(0, 12)
            sidebarPadding.Parent = sidebarTitle

            local menu = { {key="Booth", text="Booth"}, {key="Main", text="Main"}, {key="Extra", text="Extra"}, {key="ServerHop", text="Server Hop"}, {key="Webhook", text="Webhook"}, {key="Chat", text="Chat"} }
            local tabButtons = {}
            local tabFrames = {}
            for i, item in ipairs(menu) do
                local btn = Instance.new("TextButton")
                btn.Name = "TabButton"
                btn.Size = UDim2.new(1, -16, 0, 36)
                btn.LayoutOrder = i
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
                tabText.TextColor3 = WINTER_COLORS.text
                tabText.Parent = btn
                local tabAccent = Instance.new("Frame")
                tabAccent.Name = "TabAccent"
                tabAccent.Size = UDim2.new(0, 3, 1, -12)
                tabAccent.Position = UDim2.new(0, 5, 0, 6)
                tabAccent.BackgroundColor3 = WINTER_COLORS.ice
                tabAccent.BorderSizePixel = 0
                tabAccent.Visible = false
                tabAccent.Parent = btn
                btn.Parent = leftCol
                styleButton(btn)
                tabButtons[item.key] = btn

                local frame = Instance.new("Frame")
                frame.Name = item.key .. "TabPanel"
                local rightX = LEFT_W + (GAP * 2)
                local rightW = MAIN_W - rightX - GAP
                frame.Size = UDim2.new(0, rightW, 1, -60)
                -- right-side frames aligned below titlebar
                frame.Position = UDim2.new(0, rightX, 0, 48)
                frame.BackgroundColor3 = WINTER_COLORS.panel
                frame.BackgroundTransparency = 0
                frame.Visible = (item.key == "Main")
                frame.Parent = mainFrame
                local panelCorner = Instance.new("UICorner")
                panelCorner.CornerRadius = UDim.new(0, 7)
                panelCorner.Parent = frame
                local panelStroke = Instance.new("UIStroke")
                panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                panelStroke.Color = WINTER_COLORS.edge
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
                    btn.BackgroundColor3 = isActive and WINTER_COLORS.active or WINTER_COLORS.surface
                    btn.TextColor3 = WINTER_COLORS.text
                    btn.Font = UI_FONT
                    btn.TextSize = 15
                    local accent = btn:FindFirstChild("TabAccent")
                    if accent then accent.Visible = isActive end
                    local stroke = btn:FindFirstChildOfClass("UIStroke")
                    if stroke then stroke.Color = isActive and WINTER_COLORS.ice or WINTER_COLORS.edge end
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
                local boothFrame = Instance.new("ScrollingFrame")
                boothFrame.Name = "BoothScroll"
                boothFrame.Size = UDim2.new(1, 0, 1, -12)
                boothFrame.Position = UDim2.new(0, 0, 0, 6)
                boothFrame.BackgroundTransparency = 1
                boothFrame.ScrollBarThickness = 7
                boothFrame.CanvasSize = UDim2.new(0, 0, 0, 530)
                boothFrame.Parent = tabFrames.Booth
                local title = Instance.new("TextLabel")
                title.Size = UDim2.new(1, -20, 0, 28)
                title.Position = UDim2.new(0, 10, 0, 10)
                title.BackgroundTransparency = 1
                title.Text = "Booth"
                title.TextColor3 = Color3.new(1,1,1)
                title.Font = Enum.Font.GothamBold
                title.TextSize = 18
                title.TextXAlignment = Enum.TextXAlignment.Left
                title.Parent = boothFrame

                local textLabel = Instance.new("TextLabel")
                textLabel.Size = UDim2.new(0, 120, 0, 20)
                textLabel.Position = UDim2.new(0, 10, 0, 50)
                textLabel.Text = "Booth Text"
                textLabel.BackgroundTransparency = 1
                textLabel.TextColor3 = Color3.new(1,1,1)
                textLabel.Font = Enum.Font.GothamMedium
                textLabel.TextSize = 15
                textLabel.TextXAlignment = Enum.TextXAlignment.Left
                textLabel.Parent = boothFrame

                local boothTextBox = Instance.new("TextBox")
                boothTextBox.Size = UDim2.new(1, -20, 0, 90)
                boothTextBox.Position = UDim2.new(0, 10, 0, 74)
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
                boothTextBox.Parent = boothFrame
                boothTextBox.Focused:Connect(function()
                    boothTextBox.TextSize = 20
                end)
                boothTextBox.FocusLost:Connect(function()
                    boothTextBox.TextSize = 18
                end)

                local textUpdateButton = Instance.new("TextButton")
                textUpdateButton.Size = UDim2.new(0, 140, 0, 28)
                textUpdateButton.Position = UDim2.new(0, 140, 0, 176)
                textUpdateButton.Text = autoUpdateBoothText and "Text Update: ON" or "Text Update: OFF"
                textUpdateButton.BackgroundColor3 = autoUpdateBoothText and Color3.fromRGB(44, 170, 88) or Color3.fromRGB(80, 80, 80)
                textUpdateButton.TextColor3 = Color3.new(1, 1, 1)
                textUpdateButton.Parent = boothFrame
                styleButton(textUpdateButton)
                textUpdateButton.MouseButton1Click:Connect(function()
                    autoUpdateBoothText = not autoUpdateBoothText
                    SETTINGS.autoUpdateBoothText = autoUpdateBoothText
                    textUpdateButton.Text = autoUpdateBoothText and "Text Update: ON" or "Text Update: OFF"
                    textUpdateButton.BackgroundColor3 = autoUpdateBoothText and Color3.fromRGB(44, 170, 88) or Color3.fromRGB(80, 80, 80)
                    pcall(SaveSettings)
                end)

                local saveBtn = Instance.new("TextButton")
                saveBtn.Size = UDim2.new(0, 120, 0, 28)
                saveBtn.Position = UDim2.new(0, 10, 0, 176)
                saveBtn.Text = "Save Text"
                saveBtn.BackgroundColor3 = Color3.fromRGB(80,80,80)
                saveBtn.TextColor3 = Color3.new(1,1,1)
                saveBtn.Font = Enum.Font.Gotham
                saveBtn.TextSize = 14
                saveBtn.Parent = boothFrame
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

                local boothPositionLabel = Instance.new("TextLabel")
                boothPositionLabel.Size = UDim2.new(0, 260, 0, 20)
                boothPositionLabel.Position = UDim2.new(0, 10, 0, 286)
                boothPositionLabel.BackgroundTransparency = 1
                boothPositionLabel.Text = "Booth Position Preference"
                boothPositionLabel.TextColor3 = Color3.new(1, 1, 1)
                boothPositionLabel.Font = Enum.Font.GothamMedium
                boothPositionLabel.TextSize = 15
                boothPositionLabel.TextXAlignment = Enum.TextXAlignment.Left
                boothPositionLabel.Parent = boothFrame

                local boothPositionNames = {
                    front = "Front and Forward",
                    left = "Left",
                    right = "Right",
                }
                local boothPositionValue = tostring(SETTINGS.boothPositionPreference or "front"):lower()
                if not boothPositionNames[boothPositionValue] then boothPositionValue = "front" end
                SETTINGS.boothPositionPreference = boothPositionValue

                local boothPositionButton = Instance.new("TextButton")
                boothPositionButton.Size = UDim2.new(0, 220, 0, 28)
                boothPositionButton.Position = UDim2.new(0, 10, 0, 310)
                boothPositionButton.Text = boothPositionNames[boothPositionValue] .. "  ▼"
                boothPositionButton.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
                boothPositionButton.TextColor3 = Color3.new(1, 1, 1)
                boothPositionButton.Font = Enum.Font.GothamMedium
                boothPositionButton.TextSize = 14
                boothPositionButton.ZIndex = 30
                boothPositionButton.Parent = boothFrame
                local boothPositionCorner = Instance.new("UICorner")
                boothPositionCorner.Parent = boothPositionButton
                styleButton(boothPositionButton)

                local boothPositionMenu = Instance.new("Frame")
                boothPositionMenu.Size = UDim2.new(0, 220, 0, 90)
                boothPositionMenu.Position = UDim2.new(0, 10, 0, 340)
                boothPositionMenu.BackgroundColor3 = Color3.fromRGB(38, 38, 38)
                boothPositionMenu.BorderSizePixel = 0
                boothPositionMenu.Visible = false
                boothPositionMenu.ZIndex = 31
                boothPositionMenu.Parent = boothFrame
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
                        pcall(SaveSettings)
                        notify("Booth Position", "Preference set to " .. boothPositionNames[optionValue] .. ".", 3)
                    end)
                end

                boothPositionButton.MouseButton1Click:Connect(function()
                    boothPositionMenu.Visible = not boothPositionMenu.Visible
                    boothPositionButton.Text = boothPositionNames[boothPositionValue] .. (boothPositionMenu.Visible and "  ▲" or "  ▼")
                end)
                local goalBarLabel = Instance.new("TextLabel")
                goalBarLabel.Size = UDim2.new(1, -20, 0, 20)
                goalBarLabel.Position = UDim2.new(0, 10, 0, 218)
                goalBarLabel.BackgroundTransparency = 1
                goalBarLabel.TextColor3 = Color3.new(1, 1, 1)
                goalBarLabel.Font = Enum.Font.GothamBold
                goalBarLabel.TextSize = 15
                goalBarLabel.TextXAlignment = Enum.TextXAlignment.Left
                goalBarLabel.Text = SETTINGS.goalBarEnabled and "Raised Goal Bar" or "Raised Goal Bar (independent)"
                goalBarLabel.Parent = boothFrame

                local goalBarTargetBox = Instance.new("TextBox")
                goalBarTargetBox.Size = UDim2.new(0, 120, 0, 26)
                goalBarTargetBox.Position = UDim2.new(0, 10, 0, 244)
                goalBarTargetBox.Text = tostring(SETTINGS.goalBarTarget or 40000)
                goalBarTargetBox.PlaceholderText = "e.g. 40000"
                goalBarTargetBox.ClearTextOnFocus = false
                goalBarTargetBox.Font = Enum.Font.GothamMedium
                goalBarTargetBox.TextSize = 16
                goalBarTargetBox.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
                goalBarTargetBox.TextColor3 = Color3.fromRGB(255, 255, 255)
                goalBarTargetBox.Parent = boothFrame
                local goalBarBoxCorner = Instance.new("UICorner")
                goalBarBoxCorner.Parent = goalBarTargetBox

                local setGoalBarButton = Instance.new("TextButton")
                setGoalBarButton.Size = UDim2.new(0, 130, 0, 26)
                setGoalBarButton.Position = UDim2.new(0, 140, 0, 244)
                setGoalBarButton.Text = "Set Bar Goal"
                setGoalBarButton.BackgroundColor3 = Color3.fromRGB(50, 95, 145)
                setGoalBarButton.TextColor3 = Color3.new(1, 1, 1)
                setGoalBarButton.Parent = boothFrame
                styleButton(setGoalBarButton)

                local goalBarToggle = Instance.new("TextButton")
                goalBarToggle.Size = UDim2.new(0, 90, 0, 26)
                goalBarToggle.Position = UDim2.new(0, 280, 0, 244)
                goalBarToggle.Text = SETTINGS.goalBarEnabled and "ON" or "OFF"
                goalBarToggle.BackgroundColor3 = SETTINGS.goalBarEnabled and Color3.fromRGB(46, 128, 76) or Color3.fromRGB(70, 70, 70)
                goalBarToggle.TextColor3 = Color3.new(1, 1, 1)
                goalBarToggle.Parent = boothFrame
                styleButton(goalBarToggle)

                local goalColorLabel = Instance.new("TextLabel")
                goalColorLabel.Size = UDim2.new(0, 180, 0, 22)
                goalColorLabel.Position = UDim2.new(0, 10, 0, 446)
                goalColorLabel.BackgroundTransparency = 1
                goalColorLabel.Text = "Goal Bar Colors"
                goalColorLabel.TextXAlignment = Enum.TextXAlignment.Left
                goalColorLabel.Font = UI_FONT
                goalColorLabel.TextSize = 18
                goalColorLabel.Parent = boothFrame

                local goalColorButtons = {}
                local function refreshGoalColorSelection()
                    for colorName, button in pairs(goalColorButtons) do
                        local selected = SETTINGS.goalBarColor == colorName
                        button:SetAttribute("GoalColorSelected", selected)
                        local stroke = button:FindFirstChildOfClass("UIStroke")
                        if stroke then
                            stroke.Color = selected and WINTER_COLORS.text or WINTER_COLORS.edge
                            stroke.Thickness = selected and 2 or 1
                        end
                    end
                end
                for index, colorName in ipairs(GOAL_BAR_COLOR_ORDER) do
                    local color = GOAL_BAR_COLORS[colorName]
                    local button = Instance.new("TextButton")
                    button.Name = "GoalColorOption"
                    button.Size = UDim2.new(0, 64, 0, 30)
                    button.Position = UDim2.new(0, 10 + (index - 1) * 72, 0, 475)
                    button.Text = color.label
                    button.Font = UI_FONT
                    button.TextSize = 15
                    button.TextColor3 = Color3.fromRGB(27, 34, 44)
                    button.BackgroundColor3 = color.swatch
                    button.AutoButtonColor = false
                    button:SetAttribute("GoalBarColor", colorName)
                    button:SetAttribute("GoalColorSelected", SETTINGS.goalBarColor == colorName)
                    button.Parent = boothFrame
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
                    goalBarToggle.BackgroundColor3 = SETTINGS.goalBarEnabled and Color3.fromRGB(46, 128, 76) or Color3.fromRGB(70, 70, 70)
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
                local rootFrame = tabFrames.Main
                -- Add a scrollable content area so Overview can fit many controls
                local content = Instance.new("ScrollingFrame")
                content.Name = "OverviewScroll"
                content.Size = UDim2.new(1, -12, 1, -12)
                content.Position = UDim2.new(0, 6, 0, 6)
                content.BackgroundTransparency = 1
                content.ScrollBarThickness = 8
                content.CanvasSize = UDim2.new(0,0,0,390)
                content.Parent = rootFrame
                local frame = content
                local extraContent = Instance.new("ScrollingFrame")
                extraContent.Name = "ExtraScroll"
                extraContent.Size = UDim2.new(1, -12, 1, -12)
                extraContent.Position = UDim2.new(0, 6, 0, 6)
                extraContent.BackgroundTransparency = 1
                extraContent.ScrollBarThickness = 8
                extraContent.CanvasSize = UDim2.new(0, 0, 0, 380)
                extraContent.Parent = tabFrames.Extra

                local extraTitle = Instance.new("TextLabel")
                extraTitle.Size = UDim2.new(0, 220, 0, 28)
                extraTitle.Position = UDim2.new(0, 10, 0, 8)
                extraTitle.BackgroundTransparency = 1
                extraTitle.Text = "Extra Features"
                extraTitle.Font = Enum.Font.BuilderSansBold
                extraTitle.TextSize = 18
                extraTitle.TextColor3 = Color3.fromRGB(240, 240, 240)
                extraTitle.TextXAlignment = Enum.TextXAlignment.Left
                extraTitle.Parent = extraContent
                -- Claim button removed (auto-claim runs on load/teleport)

                local afkLabel = Instance.new("TextLabel")
                afkLabel.Size = UDim2.new(0,120,0,20)
                afkLabel.Position = UDim2.new(0,10,0,10)
                afkLabel.Text = "Anti-AFK"
                afkLabel.TextColor3 = Color3.new(1,1,1)
                afkLabel.BackgroundTransparency = 1
                afkLabel.Parent = frame
                styleFeatureLabel(afkLabel)

                local afkToggle = Instance.new("TextButton")
                afkToggle.Size = UDim2.new(0,60,0,24)
                afkToggle.Position = UDim2.new(0,140,0,10)
                afkToggle.Text = SETTINGS.antiAfk and "ON" or "OFF"
                afkToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                afkToggle.TextColor3 = Color3.fromRGB(255,255,255)
                local afkCorner = Instance.new("UICorner") afkCorner.Parent = afkToggle
                afkToggle.Parent = frame
                afkToggle.MouseButton1Click:Connect(function()
                    SETTINGS.antiAfk = not SETTINGS.antiAfk
                    afkToggle.Text = SETTINGS.antiAfk and "ON" or "OFF"
                    pcall(SaveSettings)
                    if SETTINGS.antiAfk then pcall(enableAntiAfk) else pcall(disableAntiAfk) end
                end)
                styleButton(afkToggle)

                local touchLabel = Instance.new("TextLabel")
                touchLabel.Size = UDim2.new(0,120,0,20)
                touchLabel.Position = UDim2.new(0,10,0,42)
                touchLabel.Text = "Touch Prevent AFK"
                touchLabel.BackgroundTransparency = 1
                touchLabel.TextColor3 = Color3.new(1,1,1)
                touchLabel.Parent = frame
                styleFeatureLabel(touchLabel)

                local touchToggle = Instance.new("TextButton")
                touchToggle.Size = UDim2.new(0,60,0,24)
                touchToggle.Position = UDim2.new(0,140,0,42)
                touchToggle.Text = SETTINGS.touchPreventAFK and "ON" or "OFF"
                touchToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                touchToggle.TextColor3 = Color3.fromRGB(255,255,255)
                local ttCorner = Instance.new("UICorner") ttCorner.Parent = touchToggle
                touchToggle.Parent = frame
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
                styleButton(touchToggle)

                local helicopterLabel = Instance.new("TextLabel")
                helicopterLabel.Size = UDim2.new(0, 120, 0, 20)
                helicopterLabel.Position = UDim2.new(0, 10, 0, 78)
                helicopterLabel.Text = "Helicopter"
                helicopterLabel.BackgroundTransparency = 1
                helicopterLabel.TextColor3 = Color3.new(1, 1, 1)
                helicopterLabel.Parent = frame
                styleFeatureLabel(helicopterLabel)

                local helicopterToggle = Instance.new("TextButton")
                helicopterToggle.Size = UDim2.new(0, 60, 0, 24)
                helicopterToggle.Position = UDim2.new(0, 140, 0, 78)
                helicopterToggle.Text = SETTINGS.helicopterEnabled and "ON" or "OFF"
                helicopterToggle.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
                helicopterToggle.TextColor3 = Color3.fromRGB(255, 255, 255)
                helicopterToggle.Parent = frame
                local helicopterCorner = Instance.new("UICorner")
                helicopterCorner.Parent = helicopterToggle
                styleButton(helicopterToggle)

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

                local lapLabel = Instance.new("TextLabel")
                lapLabel.Size = UDim2.new(0, 110, 0, 20)
                lapLabel.Position = UDim2.new(0, 205, 0, 78)
                lapLabel.Text = "1R$ = +1 lap"
                lapLabel.BackgroundTransparency = 1
                lapLabel.TextColor3 = Color3.new(1, 1, 1)
                lapLabel.Parent = frame
                styleFeatureLabel(lapLabel)

                local lapToggle = Instance.new("TextButton")
                lapToggle.Size = UDim2.new(0, 60, 0, 24)
                lapToggle.Position = UDim2.new(0, 315, 0, 78)
                lapToggle.Text = SETTINGS.robuxLap and "ON" or "OFF"
                lapToggle.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
                lapToggle.TextColor3 = Color3.fromRGB(255, 255, 255)
                lapToggle.Parent = frame
                lapToggle.MouseButton1Click:Connect(function()
                    SETTINGS.robuxLap = not SETTINGS.robuxLap
                    lapToggle.Text = SETTINGS.robuxLap and "ON" or "OFF"
                    lapToggle.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
                    if SETTINGS.robuxLap or SETTINGS.webhookToggle or SETTINGS.spinSet or SETTINGS.helicopterEnabled or SETTINGS.jumpOnDonation then
                        startDonationMonitor()
                    else
                        stopDonationMonitor()
                    end
                    pcall(SaveSettings)
                end)
                styleButton(lapToggle)

                -- Emote selector / play (Main)
                local emoteLabel = Instance.new("TextLabel")
                emoteLabel.Size = UDim2.new(0,120,0,20)
                emoteLabel.Position = UDim2.new(0,10,0,112)
                emoteLabel.Text = "Emote (asset id)"
                emoteLabel.TextColor3 = Color3.new(1,1,1)
                emoteLabel.BackgroundTransparency = 1
                emoteLabel.Parent = frame
                styleFeatureLabel(emoteLabel)

                local emoteBox = Instance.new("TextBox")
                emoteBox.Size = UDim2.new(0,160,0,24)
                emoteBox.Position = UDim2.new(0,140,0,112)
                emoteBox.Text = tostring(SETTINGS.emoteId or "")
                emoteBox.PlaceholderText = "9527883498"
                emoteBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
                emoteBox.TextColor3 = Color3.fromRGB(255,255,255)
                emoteBox.Font = Enum.Font.GothamMedium
                emoteBox.TextSize = 16
                local ebCorner = Instance.new("UICorner") ebCorner.Parent = emoteBox
                emoteBox.Parent = frame
                emoteBox.FocusLost:Connect(function()
                    SETTINGS.emoteId = tostring(emoteBox.Text or "")
                    pcall(SaveSettings)
                    if SETTINGS.emoteId and tostring(SETTINGS.emoteId) ~= "" then
                        pcall(function() playEmote(SETTINGS.emoteId) end)
                    end
                end)

                local emotePresetBtn = Instance.new("TextButton")
                emotePresetBtn.Size = UDim2.new(0,70,0,24)
                emotePresetBtn.Position = UDim2.new(0,306,0,112)
                emotePresetBtn.Text = "Presets"
                emotePresetBtn.BackgroundColor3 = Color3.fromRGB(40,40,40)
                emotePresetBtn.TextColor3 = Color3.fromRGB(255,255,255)
                emotePresetBtn.Parent = frame
                styleButton(emotePresetBtn)

                local emotePlayBtn = Instance.new("TextButton")
                emotePlayBtn.Size = UDim2.new(0,80,0,24)
                emotePlayBtn.Position = UDim2.new(0,140,0,150)
                emotePlayBtn.Text = "Play"
                emotePlayBtn.BackgroundColor3 = Color3.fromRGB(80,80,80)
                emotePlayBtn.TextColor3 = Color3.fromRGB(255,255,255)
                emotePlayBtn.Parent = frame
                styleButton(emotePlayBtn)

                local emoteStopBtn = Instance.new("TextButton")
                emoteStopBtn.Size = UDim2.new(0,80,0,24)
                emoteStopBtn.Position = UDim2.new(0,228,0,150)
                emoteStopBtn.Text = "Stop"
                emoteStopBtn.BackgroundColor3 = Color3.fromRGB(100,40,40)
                emoteStopBtn.TextColor3 = Color3.fromRGB(255,255,255)
                emoteStopBtn.Parent = frame
                styleButton(emoteStopBtn)

                local presetFrame = Instance.new("ScrollingFrame")
                presetFrame.Position = UDim2.new(0,140,0,180)
                presetFrame.Size = UDim2.new(0,160,0,110)
                presetFrame.BackgroundTransparency = 0.15
                presetFrame.Visible = false
                presetFrame.ZIndex = 3
                presetFrame.CanvasSize = UDim2.new(0,0,0,0)
                presetFrame.ScrollBarThickness = 6
                presetFrame.ClipsDescendants = true
                presetFrame.Parent = frame
                local pfCorner = Instance.new("UICorner") pfCorner.Parent = presetFrame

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
                presetFrame.CanvasSize = UDim2.new(0,0,0,28 * #presetEmotes)
                local function closePreset()
                    presetFrame.Visible = false
                end
                emotePresetBtn.MouseButton1Click:Connect(function()
                    presetFrame.Visible = not presetFrame.Visible
                end)

                for i, p in ipairs(presetEmotes) do
                    local b = Instance.new("TextButton")
                    b.Size = UDim2.new(1, -8, 0, 24)
                    b.Position = UDim2.new(0, 4, 0, (i-1)*28)
                    b.Text = (p.name .. " — " .. tostring(p.id))
                    b.BackgroundColor3 = Color3.fromRGB(36,36,36)
                    b.TextColor3 = Color3.fromRGB(230,230,230)
                    b.Parent = presetFrame
                    styleButton(b)
                    b.MouseButton1Click:Connect(function()
                        emoteBox.Text = tostring(p.id)
                        SETTINGS.emoteId = tostring(p.id)
                        pcall(SaveSettings)
                        closePreset()
                    end)
                end

                -- emote playback helper
                local currentEmoteTrack = nil
                local function stopEmote()
                    if currentEmoteTrack then
                        pcall(function() currentEmoteTrack:Stop() end)
                        pcall(function() currentEmoteTrack:Destroy() end)
                        currentEmoteTrack = nil
                    end
                    SETTINGS.emotePlaying = false
                    pcall(SaveSettings)
                end

                local function playEmote(id)
                    if not id or tostring(id) == "" then return false end
                    local ok, char = pcall(function() return LocalPlayer.Character end)
                    if not ok or not char then
                        return false
                    end
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    if not hum then return false end
                    -- ensure Animator exists (some rigs may be missing one initially)
                    local animator = hum:FindFirstChildOfClass("Animator")
                    if not animator then
                        pcall(function()
                            animator = Instance.new("Animator")
                            animator.Parent = hum
                        end)
                    end
                    pcall(function()
                        if currentEmoteTrack then
                            pcall(function() currentEmoteTrack:Stop() end)
                            pcall(function() currentEmoteTrack:Destroy() end)
                            currentEmoteTrack = nil
                        end
                        local anim = Instance.new("Animation")
                        anim.AnimationId = ("rbxassetid://%s"):format(tostring(id))
                        local track = nil
                        if animator and animator.LoadAnimation then
                            track = animator:LoadAnimation(anim)
                        else
                            track = hum:LoadAnimation(anim)
                        end
                        if track then
                            pcall(function()
                                track.Priority = Enum.AnimationPriority.Action
                                track.Looped = true
                                currentEmoteTrack = track
                                task.wait(0.05)
                                track:Play()
                            end)
                            SETTINGS.emotePlaying = true
                            pcall(SaveSettings)
                        end
                    end)
                end
                emotePlayBtn.MouseButton1Click:Connect(function()
                    local id = tostring(emoteBox.Text or "")
                    if id and id ~= "" then pcall(function() playEmote(id) end) end
                end)
                emoteStopBtn.MouseButton1Click:Connect(function()
                    pcall(function() stopEmote() end)
                end)

                -- Auto-play emote toggle
                local autoEmoteLabel = Instance.new("TextLabel")
                autoEmoteLabel.Size = UDim2.new(0,120,0,20)
                autoEmoteLabel.Position = UDim2.new(0,10,0,220)
                autoEmoteLabel.Text = "Auto-Play Emote"
                autoEmoteLabel.BackgroundTransparency = 1
                autoEmoteLabel.TextColor3 = Color3.new(1,1,1)
                autoEmoteLabel.Parent = frame
                styleFeatureLabel(autoEmoteLabel)

                local autoEmoteToggle = Instance.new("TextButton")
                autoEmoteToggle.Size = UDim2.new(0,60,0,24)
                autoEmoteToggle.Position = UDim2.new(0,140,0,220)
                autoEmoteToggle.Text = SETTINGS.emotePlaying and "ON" or "OFF"
                autoEmoteToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                autoEmoteToggle.TextColor3 = Color3.fromRGB(255,255,255)
                autoEmoteToggle.Parent = frame
                local aec = Instance.new("UICorner") aec.Parent = autoEmoteToggle
                styleButton(autoEmoteToggle)

                local spinLabel = Instance.new("TextLabel")
                spinLabel.Size = UDim2.new(0,120,0,20)
                spinLabel.Position = UDim2.new(0,10,0,252)
                spinLabel.Text = "Spin On Donation"
                spinLabel.BackgroundTransparency = 1
                spinLabel.TextColor3 = Color3.new(1,1,1)
                spinLabel.Parent = frame
                styleFeatureLabel(spinLabel)

                local spinToggle = Instance.new("TextButton")
                spinToggle.Size = UDim2.new(0,60,0,24)
                spinToggle.Position = UDim2.new(0,140,0,252)
                spinToggle.Text = SETTINGS.spinSet and "ON" or "OFF"
                spinToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                spinToggle.TextColor3 = Color3.fromRGB(255,255,255)
                spinToggle.Parent = frame
                local stCorner = Instance.new("UICorner") stCorner.Parent = spinToggle
                styleButton(spinToggle)

                local speedLabel = Instance.new("TextLabel")
                speedLabel.Size = UDim2.new(0,160,0,20)
                speedLabel.Position = UDim2.new(0,10,0,282)
                speedLabel.Text = "Spin Speed Mult."
                speedLabel.BackgroundTransparency = 1
                speedLabel.TextColor3 = Color3.new(1,1,1)
                speedLabel.Parent = frame
                styleFeatureLabel(speedLabel)

                local speedBox = Instance.new("TextBox")
                speedBox.Size = UDim2.new(0,80,0,20)
                speedBox.Position = UDim2.new(0,140,0,282)
                speedBox.Text = tostring(SETTINGS.spinSpeedMultiplier or 1)
                speedBox.ClearTextOnFocus = false
                speedBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
                speedBox.TextColor3 = Color3.fromRGB(255,255,255)
                speedBox.Font = Enum.Font.GothamMedium
                speedBox.TextSize = 16
                speedBox.TextXAlignment = Enum.TextXAlignment.Left
                speedBox.Parent = frame

                local sCorner = Instance.new("UICorner") sCorner.Parent = speedBox
                styleButton(speedBox)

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

                local jumpLabel = Instance.new("TextLabel")
                jumpLabel.Size = UDim2.new(0, 125, 0, 30)
                jumpLabel.Position = UDim2.new(0, 10, 0, 314)
                jumpLabel.Text = "Jump On Donation"
                jumpLabel.BackgroundTransparency = 1
                jumpLabel.Parent = frame
                styleFeatureLabel(jumpLabel)
                jumpLabel.TextSize = 15
                jumpLabel.TextXAlignment = Enum.TextXAlignment.Left

                local jumpToggle = Instance.new("TextButton")
                jumpToggle.Size = UDim2.new(0, 60, 0, 24)
                jumpToggle.Position = UDim2.new(0, 140, 0, 317)
                jumpToggle.Text = SETTINGS.jumpOnDonation and "ON" or "OFF"
                jumpToggle.Parent = frame
                local jumpCorner = Instance.new("UICorner")
                jumpCorner.Parent = jumpToggle
                styleButton(jumpToggle)
                local jumpHint = addFeatureHint(frame, "1R$ = 1 jump; each jump adds +1 Jump Power.", 10, 351, 355)
                jumpHint.TextSize = 12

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

                local fpsLimitLabel = Instance.new("TextLabel")
                fpsLimitLabel.Size = UDim2.new(0, 120, 0, 20)
                fpsLimitLabel.Position = UDim2.new(0, 10, 0, 48)
                fpsLimitLabel.Text = "FPS Limit"
                fpsLimitLabel.BackgroundTransparency = 1
                fpsLimitLabel.TextColor3 = Color3.new(1, 1, 1)
                fpsLimitLabel.Parent = extraContent
                styleFeatureLabel(fpsLimitLabel)

                local fpsLimitBox = Instance.new("TextBox")
                fpsLimitBox.Size = UDim2.new(0, 100, 0, 24)
                fpsLimitBox.Position = UDim2.new(0, 140, 0, 48)
                fpsLimitBox.Text = SETTINGS.fpsLimit and tostring(SETTINGS.fpsLimit) or ""
                fpsLimitBox.PlaceholderText = "5–1000"
                fpsLimitBox.ClearTextOnFocus = false
                fpsLimitBox.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
                fpsLimitBox.TextColor3 = Color3.fromRGB(255, 255, 255)
                fpsLimitBox.Font = Enum.Font.GothamMedium
                fpsLimitBox.TextSize = 16
                fpsLimitBox.TextXAlignment = Enum.TextXAlignment.Left
                fpsLimitBox.Parent = extraContent
                local fpsCorner = Instance.new("UICorner")
                fpsCorner.Parent = fpsLimitBox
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

                local anonymousLabel = Instance.new("TextLabel")
                anonymousLabel.Size = UDim2.new(0, 120, 0, 24)
                anonymousLabel.Position = UDim2.new(0, 10, 0, 107)
                anonymousLabel.Text = "Anonymous Mode"
                anonymousLabel.BackgroundTransparency = 1
                anonymousLabel.TextColor3 = Color3.new(1, 1, 1)
                anonymousLabel.Parent = extraContent
                styleFeatureLabel(anonymousLabel)

                local anonymousToggle = Instance.new("TextButton")
                anonymousToggle.Size = UDim2.new(0, 60, 0, 24)
                anonymousToggle.Position = UDim2.new(0, 140, 0, 105)
                anonymousToggle.Text = SETTINGS.anonymousMode and "ON" or "OFF"
                anonymousToggle.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
                anonymousToggle.TextColor3 = Color3.new(1, 1, 1)
                anonymousToggle.Parent = extraContent
                styleButton(anonymousToggle)
                addFeatureHint(extraContent, "Hides your live identity using the game's supported toggle.", 10, 132, 330)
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

                local donationEmoteLabel = Instance.new("TextLabel")
                donationEmoteLabel.Size = UDim2.new(0, 125, 0, 24)
                donationEmoteLabel.Position = UDim2.new(0, 10, 0, 164)
                donationEmoteLabel.Text = "Donation Chat Emote"
                donationEmoteLabel.BackgroundTransparency = 1
                donationEmoteLabel.TextColor3 = Color3.new(1, 1, 1)
                donationEmoteLabel.Parent = extraContent
                styleFeatureLabel(donationEmoteLabel)

                local donationEmoteToggle = Instance.new("TextButton")
                donationEmoteToggle.Size = UDim2.new(0, 60, 0, 24)
                donationEmoteToggle.Position = UDim2.new(0, 140, 0, 162)
                donationEmoteToggle.Text = SETTINGS.donationEmoteEnabled and "ON" or "OFF"
                donationEmoteToggle.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
                donationEmoteToggle.TextColor3 = Color3.new(1, 1, 1)
                donationEmoteToggle.Parent = extraContent
                styleButton(donationEmoteToggle)
                addFeatureHint(extraContent, "Randomly sends /e wave, /e cheer, or /e laugh.", 10, 189, 330)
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

                local autoClaimDailyRewardsButton = Instance.new("TextButton")
                autoClaimDailyRewardsButton.Size = UDim2.new(0, 330, 0, 30)
                autoClaimDailyRewardsButton.Position = UDim2.new(0, 10, 0, 230)
                autoClaimDailyRewardsButton.TextColor3 = Color3.fromRGB(255, 255, 255)
                autoClaimDailyRewardsButton.Parent = extraContent
                local rewardHint = addFeatureHint(extraContent, "Claims when available and waits for the next daily reset.", 10, 264, 330)
                local function refreshAutoClaimDailyRewardsButton()
                    local enabled = SETTINGS.autoClaimDailyRewards == true
                    local adventRemote = getAdventClaimTarget()
                    local featureName = adventRemote and "Auto Claim Advent Rewards" or "Auto Claim Daily Rewards"
                    autoClaimDailyRewardsButton.Text = featureName .. (enabled and ": ON" or ": OFF")
                    rewardHint.Text = adventRemote
                        and "Claims today's Advent door when available."
                        or "Claims when available and waits for the next daily reset."
                end
                refreshAutoClaimDailyRewardsButton()
                styleButton(autoClaimDailyRewardsButton)
                autoClaimDailyRewardsButton.MouseButton1Click:Connect(function()
                    SETTINGS.autoClaimDailyRewards = not (SETTINGS.autoClaimDailyRewards == true)
                    refreshAutoClaimDailyRewardsButton()
                    pcall(SaveSettings)
                end)

                task.spawn(function()
                    local nextRewardClaimAt = 0
                    local lastRewardMode = nil
                    while extraContent.Parent do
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
                local donoEffectsLabel = Instance.new("TextLabel")
                donoEffectsLabel.Size = UDim2.new(0, 200, 0, 24)
                donoEffectsLabel.Position = UDim2.new(0, 10, 0, 296)
                donoEffectsLabel.Text = "Disable Dono Effects"
                donoEffectsLabel.BackgroundTransparency = 1
                donoEffectsLabel.Parent = extraContent
                styleFeatureLabel(donoEffectsLabel)

                local donoEffectsToggle = Instance.new("TextButton")
                donoEffectsToggle.Size = UDim2.new(0, 100, 0, 24)
                donoEffectsToggle.Position = UDim2.new(0, 220, 0, 296)
                donoEffectsToggle.Text = SETTINGS.disableDonoEffects and "ON" or "OFF"
                donoEffectsToggle.Parent = extraContent
                styleButton(donoEffectsToggle)
                addFeatureHint(extraContent, "Turns off global donation effects through the game's setting.", 10, 326, 330)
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
                addFeatureHint(frame, "Prevents idle disconnection.", 210, 13, 190)
                addFeatureHint(frame, "Keeps activity input running.", 210, 45, 190)
                addFeatureHint(frame, "Replays the selected emote automatically.", 210, 223, 190)
                addFeatureHint(frame, "Adds a spin response when a donation is detected.", 210, 255, 210)
                addFeatureHint(frame, "Adjusts spin strength; larger values spin faster.", 270, 284, 175)
                addFeatureHint(extraContent, "Applies an executor-supported frame cap.", 10, 75, 330)

                autoEmoteToggle.MouseButton1Click:Connect(function()
                    SETTINGS.emotePlaying = not SETTINGS.emotePlaying
                    autoEmoteToggle.Text = SETTINGS.emotePlaying and "ON" or "OFF"
                    pcall(SaveSettings)
                    if SETTINGS.emotePlaying and SETTINGS.emoteId and tostring(SETTINGS.emoteId) ~= "" then
                        pcall(function() playEmote(SETTINGS.emoteId) end)
                    else
                        pcall(function() stopEmote() end)
                    end
                end)
                -- Spin and periodic jump features removed from Overview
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
                styleFeatureLabel = styleFeatureLabel,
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
                local frame = tabFrames.Chat
                local label = Instance.new("TextLabel")
                label.Size = UDim2.new(0,160,0,20)
                label.Position = UDim2.new(0,10,0,10)
                label.Text = "Auto Thank You"
                label.BackgroundTransparency = 1
                label.TextColor3 = Color3.new(1,1,1)
                label.Font = Enum.Font.GothamBold
                label.TextSize = 16
                label.TextXAlignment = Enum.TextXAlignment.Left
                label.Parent = frame

                local autoLabel = Instance.new("TextLabel")
                autoLabel.Size = UDim2.new(0,120,0,20)
                autoLabel.Position = UDim2.new(0,10,0,44)
                autoLabel.Text = "Enabled"
                autoLabel.BackgroundTransparency = 1
                autoLabel.TextColor3 = Color3.new(1,1,1)
                autoLabel.Parent = frame

                local autoToggle = Instance.new("TextButton")
                autoToggle.Size = UDim2.new(0,60,0,20)
                autoToggle.Position = UDim2.new(0,140,0,44)
                autoToggle.Text = SETTINGS.chatAutoThankYou and "ON" or "OFF"
                autoToggle.BackgroundColor3 = Color3.fromRGB(90,90,90)
                autoToggle.TextColor3 = Color3.fromRGB(255,255,255)
                autoToggle.Parent = frame
                local autoCorner = Instance.new("UICorner") autoCorner.Parent = autoToggle
                styleButton(autoToggle)
                autoToggle.MouseButton1Click:Connect(function()
                    SETTINGS.chatAutoThankYou = not SETTINGS.chatAutoThankYou
                    autoToggle.Text = SETTINGS.chatAutoThankYou and "ON" or "OFF"
                    pcall(SaveSettings)
                end)

                local spinThankYouInfo = Instance.new("TextLabel")
                spinThankYouInfo.Size = UDim2.new(1, -20, 0, 44)
                spinThankYouInfo.Position = UDim2.new(0, 10, 0, 78)
                spinThankYouInfo.Text = "With Spin On Donation enabled, Auto Thank You replaces these messages with: “Spin speed increased by [actual increase].” The amount includes your Spin Speed Multiplier."
                spinThankYouInfo.BackgroundTransparency = 1
                spinThankYouInfo.TextColor3 = Color3.fromRGB(155, 215, 255)
                spinThankYouInfo.Font = Enum.Font.GothamMedium
                spinThankYouInfo.TextSize = 14
                spinThankYouInfo.TextWrapped = true
                spinThankYouInfo.TextXAlignment = Enum.TextXAlignment.Left
                spinThankYouInfo.Parent = frame

                local messageLabel = Instance.new("TextLabel")
                messageLabel.Size = UDim2.new(0,160,0,20)
                messageLabel.Position = UDim2.new(0,10,0,128)
                messageLabel.Text = "Thank You Messages"
                messageLabel.BackgroundTransparency = 1
                messageLabel.TextColor3 = Color3.new(1,1,1)
                messageLabel.Font = Enum.Font.GothamBold
                messageLabel.TextSize = 16
                messageLabel.Parent = frame

                for i = 1, 3 do
                    local msgBox = Instance.new("TextBox")
                    msgBox.Size = UDim2.new(1, -20, 0, 28)
                    msgBox.Position = UDim2.new(0,10,0, 154 + i * 36)
                    msgBox.Text = tostring(SETTINGS.thankYouMessages[i] or "")
                    msgBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
                    msgBox.TextColor3 = Color3.fromRGB(255,255,255)
                    msgBox.ClearTextOnFocus = false
                    msgBox.TextXAlignment = Enum.TextXAlignment.Left
                    msgBox.Font = Enum.Font.GothamMedium
                    msgBox.TextSize = 16
                    msgBox.Parent = frame
                    local msgCorner = Instance.new("UICorner") msgCorner.Parent = msgBox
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
            applyWinterTheme(screen)
            addButtonSounds(screen)
            SpinFeature.startBoothReturnMonitor()
            screen.Enabled = true
            task.defer(trackPresence)
            return screen
        end
    end
end

return UI
