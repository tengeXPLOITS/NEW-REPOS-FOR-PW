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
    local tabFrames = context.tabFrames
    local trackerRequest = context.trackerRequest
    local trackerSessionId = context.trackerSessionId
    local updateBoothText = context.updateBoothText

            -- Server-Hop tab
            do
                local frame = tabFrames.ServerHop
                local page = assert(context.createSettingsPage, "Settings page helper is required")(frame, "Server Hop")
                local timeRow = page.row(40, "Server Stay Time", "Minutes to wait before an automatic hop.", 104)
                local timeBox = Instance.new("TextBox")
                timeBox.Text = tostring(state.serverStayTime)
                timeBox.ClearTextOnFocus = false
                page.place(timeBox, timeRow, 104)
                timeBox.FocusLost:Connect(function(enter)
                    local n = tonumber(timeBox.Text)
                    if n and n >= 1 and n <= 180 then state.serverStayTime = math.floor(n) end
                    timeBox.Text = tostring(state.serverStayTime)
                    context.syncState(state)
                    if SETTINGS.persistToggles then pcall(SaveSettings) end
                end)

                local rangeRow = page.row(20, "Preferred Players", "Enter a range like 19-22, a minimum, or any.", 120)
                local rangeBox = Instance.new("TextBox")
                rangeBox.Text = state.hopRangeText or "1-23"
                rangeBox.PlaceholderText = "19-22"
                rangeBox.ClearTextOnFocus = false
                page.place(rangeBox, rangeRow, 120)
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

                local showVoice = context.supportsVoiceHop
                local searchRow, _, searchHint = page.row(10, "Find a Server",
                    showVoice and "VC search requires Voice Chat access." or "Choose a source to start a search.", nil, 92)
                searchHint.Size = UDim2.new(1, -24, 0, 18)
                local searchCount = showVoice and 3 or 2
                local function addSearchButton(index, name, source)
                    local button = Instance.new("TextButton")
                    button.Text = name
                    button.TextSize = 16
                    button.TextWrapped = true
                    button.Size = UDim2.new(1 / searchCount, -14, 0, 32)
                    button.Position = UDim2.new((index - 1) / searchCount, 8, 0, 50)
                    button.Parent = searchRow
                    styleButton(button)
                    button.Activated:Connect(function()
                        searchHint.Text = performSelectedSearch(source, button)
                            or (showVoice and "VC search requires Voice Chat access." or "Choose a source to start a search.")
                    end)
                end
                addSearchButton(1, "Roblox", "roblox")
                addSearchButton(2, "In-Game", "ingame")
                if showVoice then
                    addSearchButton(3, "VC Servers", "voice")
                end

                if showVoice and context.normalizeVoiceHopChance then
                    local voiceRow = page.row(60, "VC Hop", "Try a voice server on some automatic hops.", 74)
                    local voiceToggle = Instance.new("TextButton")
                    voiceToggle.Name = "VoiceHopToggle"
                    voiceToggle.Text = SETTINGS.voiceHopEnabled and "ON" or "OFF"
                    page.switch(voiceToggle, voiceRow)
                    voiceToggle.Activated:Connect(function()
                        SETTINGS.voiceHopEnabled = SETTINGS.voiceHopEnabled ~= true
                        voiceToggle.Text = SETTINGS.voiceHopEnabled and "ON" or "OFF"
                        pcall(SaveSettings)
                    end)

                    local chanceRow = page.row(70, "VC Hop Chance", "Chance per automatic hop, from 25% to 50%.", 150)
                    page.slider(chanceRow, "VoiceHopChance", 25, 50,
                        context.normalizeVoiceHopChance(SETTINGS.voiceHopChance), function(value)
                            SETTINGS.voiceHopChance = value
                        end, function()
                            pcall(SaveSettings)
                        end)
                end

                local popRow = page.row(80, "Population Hopper", "Hop when this server gets too quiet.", 74)
                local popToggle = Instance.new("TextButton")
                popToggle.Text = SETTINGS.populationHopper and "ON" or "OFF"
                page.switch(popToggle, popRow)

                local thresholdRow = page.row(90, "Hop When Below", "Minimum players before hopping.", 104)
                local thresholdBox = Instance.new("TextBox")
                thresholdBox.Text = tostring(SETTINGS.populationThreshold or 17)
                thresholdBox.ClearTextOnFocus = false
                page.place(thresholdBox, thresholdRow, 104)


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

                local autoRow = page.row(30, "Auto Server Hop", "Hop after the selected stay time.", 74)
                local autoToggle = Instance.new("TextButton")
                autoToggle.Text = state.autoServerHopEnabled and "ON" or "OFF"
                page.switch(autoToggle, autoRow)

                local sourceRow = page.row(50, "Automatic Search Source", "Used for regular automatic searches.", 122)
                local autoSourceButton = Instance.new("TextButton")
                autoSourceButton.Name = "AutoHopSearchSource"
                autoSourceButton.TextSize = 16
                page.place(autoSourceButton, sourceRow, 122)
                local function updateAutoSourceButton()
                    if SETTINGS.autoHopSearchSource == "ingame" then
                        autoSourceButton.Text = "In-Game  ↔"
                    else
                        autoSourceButton.Text = "Roblox  ↔"
                    end
                end
                updateAutoSourceButton()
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

                local staffRow = page.row(100, "Staff Hop", "Hop if game staff join this server.", 74)
                local staffToggle = Instance.new("TextButton")
                staffToggle.Text = SETTINGS.staffHop and "ON" or "OFF"
                page.switch(staffToggle, staffRow)
                staffToggle.MouseButton1Click:Connect(function()
                    SETTINGS.staffHop = not SETTINGS.staffHop
                    staffToggle.Text = SETTINGS.staffHop and "ON" or "OFF"
                    pcall(SaveSettings)
                end)

                local friendRow = page.row(110, "Friend Hop", "Hop if a Roblox friend is in this server.", 74)
                local friendHopToggle = Instance.new("TextButton")
                friendHopToggle.Text = SETTINGS.friendHop and "ON" or "OFF"
                page.switch(friendHopToggle, friendRow)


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

                local userRow = page.row(120, "User Hop", "Look for another server when a PW session is detected here.", 74)
                local userHopToggle = Instance.new("TextButton")
                userHopToggle.Name = "UserHopToggle"
                userHopToggle.Text = SETTINGS.userHop and "ON" or "OFF"
                page.switch(userHopToggle, userRow)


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
                    userHopToggle.Text = SETTINGS.userHop and "ON" or "OFF"

                    pcall(SaveSettings)
                end)
            end
end

return Module
