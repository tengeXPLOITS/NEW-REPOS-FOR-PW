local Module = {}

function Module.create(context)
    assert(type(context) == "table", "Server Hop UI context is required")
    local state = context.state
    local function SaveSettings()
        context.syncState(state)
        return context.SaveSettings()
    end
    local autoUpdateBoothText = context.autoUpdateBoothText
    local claimBooth = context.claimBooth
    local enableAntiAfk = context.enableAntiAfk
    local ensureSpinPart = context.ensureSpinPart
    local getLocalRaisedValue = context.getLocalRaisedValue
    local HttpService = context.HttpService
    local LocalPlayer = context.LocalPlayer
    local notify = context.notify
    local parseAmount = context.parseAmount
    local parseRange = context.parseRange
    local parseRangeGlobal = context.parseRangeGlobal
    local Players = context.Players
    local postWebhookEvent = context.postWebhookEvent
    local publishBoothProgress = context.publishBoothProgress
    local ReplicatedStorage = context.ReplicatedStorage
    local resetServerHopAttemptCount = context.resetServerHopAttemptCount
    local resolveDonationDonor = context.resolveDonationDonor
    local sendPlainWebhook = context.sendPlainWebhook
    local serverHopNow = context.serverHopNow
    local serverSearchAttempt = context.serverSearchAttempt
    local SETTINGS = context.SETTINGS
    local simulateTouchTapPulse = context.simulateTouchTapPulse
    local SpinFeature = context.SpinFeature
    local startDonationMonitor = context.startDonationMonitor
    local stopDonationMonitor = context.stopDonationMonitor
    local styleButton = context.styleButton
    local styleFeatureLabel = context.styleFeatureLabel
    local tabFrames = context.tabFrames
    local trackerRequest = context.trackerRequest
    local trackerSessionId = context.trackerSessionId
    local updateBoothText = context.updateBoothText

            -- Server-Hop tab
            do
                local frame = tabFrames.ServerHop
                local label = Instance.new("TextLabel")
                label.Size = UDim2.new(0,200,0,24)
                label.Position = UDim2.new(0,10,0,8)
                label.Text = "Server Stay Time (minutes)"
                label.TextSize = 15
                label.TextXAlignment = Enum.TextXAlignment.Left
                label.BackgroundTransparency = 1
                label.TextColor3 = Color3.new(1,1,1)
                label.Parent = frame

                local timeBox = Instance.new("TextBox")
                timeBox.Size = UDim2.new(0,150,0,24)
                timeBox.Position = UDim2.new(0,220,0,8)
                timeBox.Text = tostring(state.serverStayTime)
                timeBox.TextSize = 16
                timeBox.Parent = frame
                timeBox.FocusLost:Connect(function(enter)
                    local n = tonumber(timeBox.Text)
                    if n and n >= 1 and n <= 180 then state.serverStayTime = math.floor(n) end
                    timeBox.Text = tostring(state.serverStayTime)
                    context.syncState(state)
                    if SETTINGS.persistToggles then pcall(SaveSettings) end
                end)

                local rangeLabel = Instance.new("TextLabel")
                rangeLabel.Size = UDim2.new(0,200,0,24)
                rangeLabel.Position = UDim2.new(0,10,0,46)
                rangeLabel.Text = "Preferred Players"
                rangeLabel.TextSize = 15
                rangeLabel.TextXAlignment = Enum.TextXAlignment.Left
                rangeLabel.BackgroundTransparency = 1
                rangeLabel.TextColor3 = Color3.new(1,1,1)
                rangeLabel.Parent = frame

                local rangeBox = Instance.new("TextBox")
                rangeBox.Size = UDim2.new(0,150,0,28)
                rangeBox.Position = UDim2.new(0,220,0,44)
                rangeBox.Text = state.hopRangeText or "1-23"
                rangeBox.TextSize = 16
                rangeBox.PlaceholderText = "N minimum or MIN-MAX"
                rangeBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
                rangeBox.TextColor3 = Color3.fromRGB(255,255,255)
                local rbCorner = Instance.new("UICorner")
                rbCorner.Parent = rangeBox
                rangeBox.Parent = frame
                rangeBox.FocusLost:Connect(function()
                    local txt = tostring(rangeBox.Text or "")
                    local lowered = txt:lower():gsub("%s+", "")
                    if lowered == "any" or lowered == "" then
                        state.hopRangeText = txt
                        SETTINGS.hopRange = txt
                        pcall(SaveSettings)
                        return
                    end
                    local mn,mx = parseRange(txt)
                    if not mn then
                        notify("Server Hop", "Invalid range format. Use N or MIN-MAX or 'any' e.g. 23 or 11-22", 4)
                        rangeBox.Text = state.hopRangeText or "19-22"
                        return
                    end
                    state.hopRangeText = txt
                    SETTINGS.hopRange = txt
                    pcall(SaveSettings)
                end)

                local function performSelectedSearch(searchSource, button)
                    local txt = (rangeBox and tostring(rangeBox.Text) or state.hopRangeText) or ""
                    local mn, mx = nil, nil
                    local lowered = (txt or ""):lower():gsub("%s+", "")
                    if lowered == "any" or lowered == "" then
                        mn, mx = 1, 24
                    else
                        mn, mx = parseRange(txt)
                        if not mn then
                            local reason = "Enter a player range like 19–22, or type any."
                            notify("Server Hop", reason, 4)
                            return reason
                        end
                    end
                    state.hopRangeText = txt
                    SETTINGS.hopRange = txt
                    pcall(SaveSettings)
                    -- Use the shared retry controller so the live status and timeout fallback apply.
                    local hopTask, reason = serverHopNow(mn, mx, true, searchSource)
                    if not hopTask then return reason end
                    state.manualHopTask = hopTask
                    local caption = button.Text
                    button.Interactable = false
                    button.Text = "Searching…"
                    task.spawn(function()
                        while button.Parent and coroutine.status(hopTask) ~= "dead" do task.wait(0.25) end
                        if button.Parent then
                            button.Text = caption
                            button.Interactable = true
                        end
                    end)
                end

                local robloxSearchButton = Instance.new("TextButton")
                robloxSearchButton.Size = UDim2.new(0,180,0,48)
                robloxSearchButton.Position = UDim2.new(0,10,0,108)
                robloxSearchButton.Text = "Search Roblox (Fast)"
                robloxSearchButton.TextWrapped = true
                robloxSearchButton.TextSize = 16
                robloxSearchButton.BackgroundColor3 = Color3.fromRGB(90,90,90)
                robloxSearchButton.TextColor3 = Color3.fromRGB(255,255,255)
                local robloxSearchCorner = Instance.new("UICorner")
                robloxSearchCorner.Parent = robloxSearchButton
                robloxSearchButton.Parent = frame
                styleButton(robloxSearchButton)
                robloxSearchButton.MouseButton1Click:Connect(function()
                    performSelectedSearch("roblox", robloxSearchButton)
                end)

                local gameListSearchButton = Instance.new("TextButton")
                gameListSearchButton.Size = UDim2.new(0,180,0,48)
                gameListSearchButton.Position = UDim2.new(0,198,0,108)
                gameListSearchButton.Text = "Search In-Game (Slow)"
                gameListSearchButton.TextWrapped = true
                gameListSearchButton.TextSize = 16
                gameListSearchButton.BackgroundColor3 = Color3.fromRGB(90,90,90)
                gameListSearchButton.TextColor3 = Color3.fromRGB(255,255,255)
                local gameListSearchCorner = Instance.new("UICorner")
                gameListSearchCorner.Parent = gameListSearchButton
                gameListSearchButton.Parent = frame
                styleButton(gameListSearchButton)
                gameListSearchButton.MouseButton1Click:Connect(function()
                    performSelectedSearch("ingame", gameListSearchButton)
                end)

                if context.supportsVoiceHop then
                    local width = UDim2.new(1/3, -12, 0, 48)
                    robloxSearchButton.Size = width
                    gameListSearchButton.Size = width
                    gameListSearchButton.Position = UDim2.new(1/3, 2, 0, 108)

                    local voiceSearchButton = Instance.new("TextButton")
                    voiceSearchButton.Name = "VoiceServerSearch"
                    voiceSearchButton.Size = width
                    voiceSearchButton.Position = UDim2.new(2/3, -2, 0, 108)
                    voiceSearchButton.Text = "Search VC Servers"
                    voiceSearchButton.TextSize = 16
                    voiceSearchButton.TextWrapped = true
                    voiceSearchButton.Parent = frame
                    styleButton(voiceSearchButton)

                    local voiceHint = Instance.new("TextLabel")
                    voiceHint.Size = UDim2.new(1, -20, 0, 24)
                    voiceHint.Position = UDim2.fromOffset(10, 78)
                    voiceHint.BackgroundTransparency = 1
                    voiceHint.TextSize = 14
                    voiceHint.TextWrapped = true
                    voiceHint.Text = "VC servers require Roblox Voice Chat access."
                    voiceHint.Parent = frame
                    voiceSearchButton.Activated:Connect(function()
                        voiceHint.Text = performSelectedSearch("voice", voiceSearchButton)
                            or "VC servers require Roblox Voice Chat access."
                    end)

                    if context.normalizeVoiceHopChance then
                        local voiceToggle = Instance.new("TextButton")
                        voiceToggle.Name = "VoiceHopToggle"
                        voiceToggle.Size = UDim2.fromOffset(132, 26)
                        voiceToggle.Position = UDim2.fromOffset(10, 368)
                        voiceToggle.TextSize = 16
                        voiceToggle.Text = SETTINGS.voiceHopEnabled and "VC HOP: ON" or "VC HOP: OFF"
                        voiceToggle.Parent = frame
                        styleButton(voiceToggle)
                        voiceToggle.Activated:Connect(function()
                            SETTINGS.voiceHopEnabled = SETTINGS.voiceHopEnabled ~= true
                            voiceToggle.Text = SETTINGS.voiceHopEnabled and "VC HOP: ON" or "VC HOP: OFF"
                            pcall(SaveSettings)
                        end)

                        local chanceLabel = Instance.new("TextLabel")
                        chanceLabel.Size = UDim2.fromOffset(190, 26)
                        chanceLabel.Position = UDim2.fromOffset(154, 368)
                        chanceLabel.BackgroundTransparency = 1
                        chanceLabel.TextXAlignment = Enum.TextXAlignment.Left
                        chanceLabel.TextSize = 15
                        chanceLabel.Text = "Auto VC chance (25–50%)"
                        chanceLabel.Parent = frame

                        local chanceBox = Instance.new("TextBox")
                        chanceBox.Name = "VoiceHopChance"
                        chanceBox.Size = UDim2.fromOffset(54, 26)
                        chanceBox.Position = UDim2.fromOffset(348, 368)
                        chanceBox.TextSize = 16
                        chanceBox.ClearTextOnFocus = false
                        local function showChance()
                            chanceBox.Text = ("%d%%"):format(context.normalizeVoiceHopChance(SETTINGS.voiceHopChance))
                        end
                        showChance()
                        chanceBox.Parent = frame
                        chanceBox.FocusLost:Connect(function()
                            local entered = tonumber((chanceBox.Text:gsub("%%$", "")))
                            if entered then SETTINGS.voiceHopChance = context.normalizeVoiceHopChance(entered) end
                            showChance()
                            pcall(SaveSettings)
                        end)
                    end
                end

                -- Population Hopper (background monitor)
                local popLabel = Instance.new("TextLabel")
                popLabel.Size = UDim2.new(0,200,0,24)
                popLabel.Position = UDim2.new(0,10,0,226)
                popLabel.Text = "Population Hopper"
                popLabel.TextSize = 15
                popLabel.TextXAlignment = Enum.TextXAlignment.Left
                popLabel.BackgroundTransparency = 1
                popLabel.TextColor3 = Color3.new(1,1,1)
                popLabel.Parent = frame

                local popToggle = Instance.new("TextButton")
                popToggle.Size = UDim2.new(0,150,0,24)
                popToggle.Position = UDim2.new(0,220,0,226)
                popToggle.Text = SETTINGS.populationHopper and "ON" or "OFF"
                popToggle.TextSize = 16
                popToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                popToggle.TextColor3 = Color3.fromRGB(255,255,255)
                popToggle.Parent = frame
                local popCorner = Instance.new("UICorner") popCorner.Parent = popToggle
                styleButton(popToggle)

                local thresholdLabel = Instance.new("TextLabel")
                thresholdLabel.Size = UDim2.new(0,200,0,24)
                thresholdLabel.Position = UDim2.new(0,10,0,256)
                thresholdLabel.Text = "Hop When Below (players)"
                thresholdLabel.TextSize = 15
                thresholdLabel.TextXAlignment = Enum.TextXAlignment.Left
                thresholdLabel.BackgroundTransparency = 1
                thresholdLabel.TextColor3 = Color3.new(1,1,1)
                thresholdLabel.Parent = frame

                local thresholdBox = Instance.new("TextBox")
                thresholdBox.Size = UDim2.new(0,150,0,24)
                thresholdBox.Position = UDim2.new(0,220,0,256)
                thresholdBox.Text = tostring(SETTINGS.populationThreshold or 17)
                thresholdBox.TextSize = 16
                thresholdBox.ClearTextOnFocus = false
                thresholdBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
                thresholdBox.TextColor3 = Color3.fromRGB(255,255,255)
                thresholdBox.Parent = frame
                local thrCorner = Instance.new("UICorner") thrCorner.Parent = thresholdBox

                local populationHopperEnabled = SETTINGS.populationHopper or false
                local populationMonitorTask = nil
                local function quietServerPromptActive()
                    local ok, prompt = pcall(function()
                        return game:FindFirstChild("QuietServerPrompt", true)
                    end)
                    return ok and prompt ~= nil and prompt:IsA("BoolValue") and prompt.Value == true
                end

                local quietPromptHopStarted = false
                task.spawn(function()
                    while frame.Parent do
                        local promptActive = quietServerPromptActive()
                        if populationHopperEnabled and promptActive and not quietPromptHopStarted then
                            quietPromptHopStarted = true
                            SETTINGS.serverHopStatus = "Quiet server prompt detected; hopping to your preferred range..."
                            local txt = (rangeBox and tostring(rangeBox.Text) or state.hopRangeText) or ""
                            local minPlayers, maxPlayers = parseRange(txt)
                            serverHopNow(minPlayers, maxPlayers, true, SETTINGS.autoHopSearchSource, true)
                        elseif not promptActive or not populationHopperEnabled then
                            quietPromptHopStarted = false
                        end
                        task.wait(1)
                    end
                end)
                local function startPopulationMonitor()
                    if populationMonitorTask then return end
                    populationMonitorTask = task.spawn(function()
                        local lastHop = 0
                        while populationHopperEnabled do
                            local cnt = #Players:GetPlayers()
                            local thr = tonumber(SETTINGS.populationThreshold) or tonumber(thresholdBox.Text) or 17
                            if cnt < thr then
                                local now = os.time()
                                if now - lastHop > 60 then
                                    lastHop = now
                                    -- Use user's hop range preference when searching
                                    local txt = (rangeBox and tostring(rangeBox.Text) or state.hopRangeText) or ""
                                    local mn, mx = parseRangeGlobal(txt)
                                    pcall(function()
                                        if SETTINGS.voiceHopEnabled then
                                            serverHopNow(mn, mx, true, SETTINGS.autoHopSearchSource, true)
                                        else
                                            serverHopNow(mn, mx, true)
                                        end
                                    end)
                                end
                            end
                            task.wait(15)
                        end
                        populationMonitorTask = nil
                    end)
                end

                local function stopPopulationMonitor()
                    populationHopperEnabled = false
                end

                popToggle.MouseButton1Click:Connect(function()
                    populationHopperEnabled = not populationHopperEnabled
                    SETTINGS.populationHopper = populationHopperEnabled
                    popToggle.Text = populationHopperEnabled and "ON" or "OFF"
                    pcall(SaveSettings)
                    if populationHopperEnabled then
                        if not SETTINGS.populationThreshold then SETTINGS.populationThreshold = tonumber(thresholdBox.Text) or 17 end
                        startPopulationMonitor()
                    else
                        stopPopulationMonitor()
                    end
                end)

                thresholdBox.FocusLost:Connect(function(enter)
                    local v = tonumber(thresholdBox.Text)
                    if v and v >= 2 then
                        SETTINGS.populationThreshold = math.floor(v)
                    else
                        thresholdBox.Text = tostring(SETTINGS.populationThreshold or 17)
                    end
                    pcall(SaveSettings)
                end)

                -- Initialize monitor if setting persisted
                if SETTINGS.populationHopper then
                    populationHopperEnabled = true
                    popToggle.Text = "ON"
                    if not SETTINGS.populationThreshold then SETTINGS.populationThreshold = tonumber(thresholdBox.Text) or 17 end
                    startPopulationMonitor()
                end

                local autoLabel = Instance.new("TextLabel")
                autoLabel.Size = UDim2.new(0,124,0,24)
                autoLabel.Position = UDim2.new(0,10,0,160)
                autoLabel.Text = "Auto Server Hop"
                autoLabel.BackgroundTransparency = 1
                autoLabel.TextColor3 = Color3.new(1,1,1)
                autoLabel.Parent = frame
                styleFeatureLabel(autoLabel)
                autoLabel.TextSize = 15
                autoLabel.TextXAlignment = Enum.TextXAlignment.Left

                local autoToggle = Instance.new("TextButton")
                autoToggle.Size = UDim2.new(0,60,0,24)
                autoToggle.Position = UDim2.new(0,140,0,160)
                autoToggle.Text = state.autoServerHopEnabled and "ON" or "OFF"
                autoToggle.TextSize = 16
                autoToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                autoToggle.TextColor3 = Color3.fromRGB(255,255,255)
                local atCorner = Instance.new("UICorner")
                atCorner.Parent = autoToggle
                autoToggle.Parent = frame
                styleButton(autoToggle)

                local autoSourceButton = Instance.new("TextButton")
                autoSourceButton.Name = "AutoHopSearchSource"
                autoSourceButton.Size = UDim2.new(0,170,0,24)
                autoSourceButton.Position = UDim2.new(0,210,0,160)
                autoSourceButton.Font = Enum.Font.GothamSemibold
                autoSourceButton.TextSize = 16
                autoSourceButton.TextColor3 = Color3.fromRGB(255,255,255)
                autoSourceButton.BackgroundColor3 = Color3.fromRGB(70,70,70)
                autoSourceButton.Parent = frame
                local function updateAutoSourceButton()
                    if SETTINGS.autoHopSearchSource == "ingame" then
                        autoSourceButton.Text = "Auto: In-Game (Slow)"
                    else
                        autoSourceButton.Text = "Auto: Roblox (Fast)"
                    end
                end
                updateAutoSourceButton()
                local autoSourceCorner = Instance.new("UICorner")
                autoSourceCorner.Parent = autoSourceButton
                styleButton(autoSourceButton)
                autoSourceButton.MouseButton1Click:Connect(function()
                    SETTINGS.autoHopSearchSource = SETTINGS.autoHopSearchSource == "ingame" and "roblox" or "ingame"
                    updateAutoSourceButton()
                    pcall(SaveSettings)
                end)

                autoToggle.MouseButton1Click:Connect(function()
                    state.autoServerHopEnabled = not state.autoServerHopEnabled
                    autoToggle.Text = state.autoServerHopEnabled and "ON" or "OFF"
                    pcall(SaveSettings)
                    if state.autoServerHopEnabled and not state.autoServerHopTask then
                        state.autoServerHopTask = task.spawn(function()
                            while state.autoServerHopEnabled do
                                local waitTime = math.clamp(math.floor(tonumber(state.serverStayTime) or 30), 1, 180) * 60
                                notify("Auto Server Hop", ("Next hop in %d minutes"):format(math.floor(waitTime/60)), 5)
                                for _ = 1, waitTime do
                                    if not state.autoServerHopEnabled then break end
                                    task.wait(1)
                                end
                                if not state.autoServerHopEnabled then break end
                                local txt = state.hopRangeText or "19-22"
                                local mn, mx = parseRange(txt)
                                if mn then serverHopNow(mn, mx, true, SETTINGS.autoHopSearchSource, true) end
                            end
                            state.autoServerHopTask = nil
                        end)
                    end
                end)

                local staffLabel = Instance.new("TextLabel")
                staffLabel.Size = UDim2.new(0,200,0,24)
                staffLabel.Position = UDim2.new(0,10,0,192)
                staffLabel.Text = "Staff Hop"
                staffLabel.TextSize = 15
                staffLabel.TextXAlignment = Enum.TextXAlignment.Left
                staffLabel.BackgroundTransparency = 1
                staffLabel.TextColor3 = Color3.new(1,1,1)
                staffLabel.Parent = frame

                local staffToggle = Instance.new("TextButton")
                staffToggle.Size = UDim2.new(0,150,0,24)
                staffToggle.Position = UDim2.new(0,220,0,192)
                staffToggle.Text = SETTINGS.staffHop and "ON" or "OFF"
                staffToggle.TextSize = 16
                staffToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                staffToggle.TextColor3 = Color3.fromRGB(255,255,255)
                local shCorner = Instance.new("UICorner")
                shCorner.Parent = staffToggle
                staffToggle.Parent = frame
                styleButton(staffToggle)
                staffToggle.MouseButton1Click:Connect(function()
                    SETTINGS.staffHop = not SETTINGS.staffHop
                    staffToggle.Text = SETTINGS.staffHop and "ON" or "OFF"
                    pcall(SaveSettings)
                end)

                local friendHopLabel = Instance.new("TextLabel")
                friendHopLabel.Size = UDim2.new(0,200,0,24)
                friendHopLabel.Position = UDim2.new(0,10,0,290)
                friendHopLabel.Text = "Friend Hop"
                friendHopLabel.TextSize = 15
                friendHopLabel.TextXAlignment = Enum.TextXAlignment.Left
                friendHopLabel.BackgroundTransparency = 1
                friendHopLabel.TextColor3 = Color3.new(1,1,1)
                friendHopLabel.Parent = frame

                local friendHopToggle = Instance.new("TextButton")
                friendHopToggle.Size = UDim2.new(0,150,0,24)
                friendHopToggle.Position = UDim2.new(0,220,0,290)
                friendHopToggle.Text = SETTINGS.friendHop and "ON" or "OFF"
                friendHopToggle.TextSize = 16
                friendHopToggle.BackgroundColor3 = Color3.fromRGB(70,70,70)
                friendHopToggle.TextColor3 = Color3.fromRGB(255,255,255)
                friendHopToggle.Parent = frame
                local friendHopCorner = Instance.new("UICorner")
                friendHopCorner.Parent = friendHopToggle
                styleButton(friendHopToggle)

                local friendHopBusy = false
                local friendChecks = {}
                local function checkFriendAndHop(player)
                    if not SETTINGS.friendHop or not player or player == LocalPlayer then return end
                    local userId = player.UserId
                    if friendChecks[userId] or friendHopBusy then return end
                    friendChecks[userId] = true

                    task.spawn(function()
                        local ok, isFriend = pcall(function()
                            return LocalPlayer:IsFriendsWith(userId)
                        end)
                        friendChecks[userId] = nil

                        if not ok then
                            warn("[PLS WAIT] Could not check friend status for " .. tostring(player.Name) .. ": " .. tostring(isFriend))
                            return
                        end
                        if not isFriend or not SETTINGS.friendHop or friendHopBusy then return end

                        friendHopBusy = true
                        if type(resetServerHopAttemptCount) == "function" then
                            pcall(resetServerHopAttemptCount)
                        end
                        task.spawn(function()
                            local minPlayers, maxPlayers = parseRange(state.hopRangeText)
                            while SETTINGS.friendHop do
                                local searchOk, hopped = pcall(serverSearchAttempt, minPlayers, maxPlayers, false)
                                if not searchOk then
                                    warn("[PLS WAIT] Friend hop search failed:", hopped)
                                elseif hopped then
                                    break
                                end
                                task.wait(1)
                            end
                            friendHopBusy = false
                        end)
                    end)
                end

                Players.PlayerAdded:Connect(checkFriendAndHop)
                friendHopToggle.MouseButton1Click:Connect(function()
                    SETTINGS.friendHop = not SETTINGS.friendHop
                    friendHopToggle.Text = SETTINGS.friendHop and "ON" or "OFF"
                    pcall(SaveSettings)
                    if SETTINGS.friendHop then
                        for _, player in ipairs(Players:GetPlayers()) do
                            checkFriendAndHop(player)
                        end
                    end
                end)
                if SETTINGS.friendHop then
                    for _, player in ipairs(Players:GetPlayers()) do
                        checkFriendAndHop(player)
                    end
                end

                local userHopToggle = Instance.new("TextButton")
                userHopToggle.Name = "UserHopToggle"
                userHopToggle.Size = UDim2.new(0,132,0,26)
                userHopToggle.Position = UDim2.new(0,10,0,326)
                userHopToggle.Text = SETTINGS.userHop and "USER HOP: ON" or "USER HOP: OFF"
                userHopToggle.BackgroundColor3 = SETTINGS.userHop and Color3.fromRGB(38,102,70) or Color3.fromRGB(70,70,70)
                userHopToggle.TextColor3 = Color3.fromRGB(255,255,255)
                userHopToggle.TextSize = 16
                userHopToggle.Parent = frame
                local userHopCorner = Instance.new("UICorner")
                userHopCorner.Parent = userHopToggle
                styleButton(userHopToggle)

                local userHopDescription = Instance.new("TextLabel")
                userHopDescription.Size = UDim2.new(1,-162,0,36)
                userHopDescription.Position = UDim2.new(0,152,0,321)
                userHopDescription.BackgroundTransparency = 1
                userHopDescription.Text = "When enabled, you will avoid other people using this UI."
                userHopDescription.TextColor3 = Color3.fromRGB(220,220,220)
                userHopDescription.Font = Enum.Font.Gotham
                userHopDescription.TextSize = 13
                userHopDescription.TextWrapped = true
                userHopDescription.TextXAlignment = Enum.TextXAlignment.Left
                userHopDescription.Parent = frame

                local userHopTriggeredForServer = false
                task.spawn(function()
                    while frame.Parent do
                        if SETTINGS.userHop == true and not userHopTriggeredForServer then
                            local statsPath = "/v1/stats?placeId=" .. HttpService:UrlEncode(tostring(game.PlaceId))
                                .. "&jobId=" .. HttpService:UrlEncode(tostring(game.JobId))
                                .. "&sessionId=" .. HttpService:UrlEncode(trackerSessionId)
                            local stats = trackerRequest(statsPath, "GET")
                            local otherSessions = type(stats) == "table" and tonumber(stats.otherUiUsersInServer)
                            if otherSessions and otherSessions > 0 then
                                userHopTriggeredForServer = true
                                SETTINGS.serverHopStatus = "Another UI session found; searching for a different server..."
                                pcall(function()
                                    sendPlainWebhook(("@%s evasion from another farming session"):format(tostring(LocalPlayer.Name)))
                                end)
                                local txt = (rangeBox and tostring(rangeBox.Text) or state.hopRangeText) or ""
                                local minPlayers, maxPlayers = parseRange(txt)
                                serverHopNow(minPlayers, maxPlayers, true, SETTINGS.autoHopSearchSource, true)
                            end
                        elseif SETTINGS.userHop ~= true then
                            userHopTriggeredForServer = false
                        end
                        task.wait(15)
                    end
                end)
                userHopToggle.MouseButton1Click:Connect(function()
                    SETTINGS.userHop = SETTINGS.userHop ~= true
                    userHopToggle.Text = SETTINGS.userHop and "USER HOP: ON" or "USER HOP: OFF"
                    userHopToggle.BackgroundColor3 = SETTINGS.userHop and Color3.fromRGB(38,102,70) or Color3.fromRGB(70,70,70)
                    pcall(SaveSettings)
                end)
            end
end

return Module
