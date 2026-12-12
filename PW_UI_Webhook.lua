local Module = {}

function Module.create(context)
    assert(type(context) == "table", "Webhook UI context is required")
    local autoServerHopEnabled = context.autoServerHopEnabled
    local autoServerHopTask = context.autoServerHopTask
    local autoUpdateBoothText = context.autoUpdateBoothText
    local claimBooth = context.claimBooth
    local enableAntiAfk = context.enableAntiAfk
    local ensureSpinPart = context.ensureSpinPart
    local getLocalRaisedValue = context.getLocalRaisedValue
    local hopRangeText = context.hopRangeText
    local LocalPlayer = context.LocalPlayer
    local notify = context.notify
    local parseAmount = context.parseAmount
    local parseRange = context.parseRange
    local postWebhookEvent = context.postWebhookEvent
    local publishBoothProgress = context.publishBoothProgress
    local ReplicatedStorage = context.ReplicatedStorage
    local resolveDonationDonor = context.resolveDonationDonor
    local SaveSettings = context.SaveSettings
    local sendPlainWebhook = context.sendPlainWebhook
    local serverHopNow = context.serverHopNow
    local serverStayTime = context.serverStayTime
    local SETTINGS = context.SETTINGS
    local simulateTouchTapPulse = context.simulateTouchTapPulse
    local SpinFeature = context.SpinFeature
    local startDonationMonitor = context.startDonationMonitor
    local stopDonationMonitor = context.stopDonationMonitor
    local styleButton = context.styleButton
    local tabFrames = context.tabFrames
    local updateBoothText = context.updateBoothText

            -- Webhook tab
            do
                local frame = tabFrames.Webhook
                local page = assert(context.createSettingsPage, "Settings page helper is required")(frame, "Webhook")
                local webhookRow = page.row(10, "Webhook Enabled", "Send donation alerts to your Discord webhook.", 74)
                local whToggle = Instance.new("TextButton")
                whToggle.Text = SETTINGS.webhookToggle and "ON" or "OFF"
                page.switch(whToggle, webhookRow)
                whToggle.MouseButton1Click:Connect(function()
                    SETTINGS.webhookToggle = not SETTINGS.webhookToggle
                    whToggle.Text = SETTINGS.webhookToggle and "ON" or "OFF"
                    if SETTINGS.webhookToggle then
                        startDonationMonitor()
                    elseif not SETTINGS.spinSet and not SETTINGS.helicopterEnabled and not SETTINGS.robuxLap and not SETTINGS.jumpOnDonation then
                        stopDonationMonitor()
                    end
                    pcall(SaveSettings)
                end)

                local urlRow = page.row(20, "Webhook URL", nil, nil, 78)
                local urlBox = Instance.new("TextBox")
                urlBox.Size = UDim2.new(1, -24, 0, 33)
                urlBox.Position = UDim2.fromOffset(12, 33)
                urlBox.Text = tostring(SETTINGS.webhookUrl or "")
                urlBox.TextSize = 16
                urlBox.PlaceholderText = "Paste a Discord webhook URL"
                urlBox.TextXAlignment = Enum.TextXAlignment.Left
                urlBox.ClearTextOnFocus = false
                urlBox.Parent = urlRow
                styleButton(urlBox)
                local urlPadding = Instance.new("UIPadding")
                urlPadding.PaddingLeft = UDim.new(0, 8)
                urlPadding.PaddingRight = UDim.new(0, 8)
                urlPadding.Parent = urlBox
                urlBox.FocusLost:Connect(function()
                    SETTINGS.webhookUrl = tostring(urlBox.Text or "")
                    pcall(SaveSettings)
                end)

                local passRow = page.row(50, "Gamepass ID", "Gamepass used for pending Robux claims.", 144)
                local gamepassIdBox = Instance.new("TextBox")
                gamepassIdBox.Text = tostring(SETTINGS.gamepassId or "")
                gamepassIdBox.PlaceholderText = "Gamepass ID"
                gamepassIdBox.ClearTextOnFocus = false
                page.place(gamepassIdBox, passRow, 144)
                gamepassIdBox.FocusLost:Connect(function()
                    SETTINGS.gamepassId = tostring(gamepassIdBox.Text or "")
                    pcall(SaveSettings)
                end)

                local priceRow = page.row(60, "Claim Price", "Price of the claim gamepass.", 104)
                local claimPriceBox = Instance.new("TextBox")
                claimPriceBox.Text = tostring(SETTINGS.claimPrice or "50")
                claimPriceBox.PlaceholderText = "Price"
                claimPriceBox.ClearTextOnFocus = false
                page.place(claimPriceBox, priceRow, 104)
                claimPriceBox.FocusLost:Connect(function()
                    SETTINGS.claimPrice = tostring(claimPriceBox.Text or "")
                    pcall(SaveSettings)
                end)

                local claimRow = page.row(70, "Claim Pending", "Start a manual claim for pending Robux.", 126)
                local claimPendingButton = Instance.new("TextButton")
                claimPendingButton.Text = "Claim Pending"
                claimPendingButton.TextSize = 16
                page.place(claimPendingButton, claimRow, 126)
                styleButton(claimPendingButton)


                local claimPendingBusy = false
                local lastAutoClaimAttemptAt = 0
                local autoClaimThreshold = math.max(1, math.floor(tonumber(SETTINGS.autoClaimThreshold) or 50))
                local function readUnclaimedRobux()
                    local stats = LocalPlayer:FindFirstChild("Stats") or LocalPlayer:FindFirstChild("stats")
                    local numbers = stats and stats:FindFirstChild("Numbers")
                    local value = numbers and numbers:FindFirstChild("UnclaimedRobux")
                    if not value then
                        numbers = LocalPlayer:FindFirstChild("Numbers")
                        value = numbers and numbers:FindFirstChild("UnclaimedRobux")
                    end
                    if not value then return nil end
                    return parseAmount(value.Value)
                end

                local function startClaimRequest(source, onComplete)
                    if claimPendingBusy then return false end
                    claimPendingBusy = true
                    task.spawn(function()
                        local remoteWasInvoked = false
                        local requestGamepassId
                        local requestClaimPrice
                        local donatedTo = "Unavailable (Game Pass creator lookup failed)"
                        local unclaimedBefore = readUnclaimedRobux()
                        local ok, result = pcall(function()
                            requestGamepassId = tonumber(SETTINGS.gamepassId)
                            requestClaimPrice = tonumber(SETTINGS.claimPrice)
                            if not requestGamepassId or requestGamepassId <= 0 or requestGamepassId % 1 ~= 0 then
                                error("Enter a valid numeric Gamepass ID first.")
                            end
                            if not requestClaimPrice or requestClaimPrice <= 0 or requestClaimPrice % 1 ~= 0 then
                                error("Enter a valid positive whole-number claim price.")
                            end

                            pcall(function()
                                local info = game:GetService("MarketplaceService"):GetProductInfo(requestGamepassId, Enum.InfoType.GamePass)
                                local creator = info and info.Creator
                                if type(creator) == "table" and creator.Name then
                                    local creatorType = tostring(creator.CreatorType or "User")
                                    local creatorName = tostring(creator.Name)
                                    local creatorId = tonumber(creator.CreatorTargetId or creator.Id)
                                    donatedTo = creatorType .. ": " .. creatorName .. (creatorId and (" (ID " .. tostring(creatorId) .. ")") or "")
                                end
                            end)

                            local claimRemote = ReplicatedStorage:FindFirstChild("ClaimRobux")
                                or ReplicatedStorage:WaitForChild("ClaimRobux", 5)
                            if not claimRemote then error("ReplicatedStorage.ClaimRobux was not found.") end
                            if not claimRemote:IsA("RemoteFunction") then
                                error("ReplicatedStorage.ClaimRobux is not a RemoteFunction.")
                            end

                            -- API arguments are supplied in the requested order: gamepass ID, then claim price.
                            remoteWasInvoked = true
                            local returned = table.pack(claimRemote:InvokeServer(requestGamepassId, requestClaimPrice))
                            if returned[1] == false then
                                error(tostring(returned[2] or "The server rejected the claim request."))
                            end
                            if returned.n == 0 then
                                return "Claim request completed."
                            end
                            local resultParts = {}
                            for index = 1, returned.n do
                                if returned[index] ~= nil then
                                    resultParts[#resultParts + 1] = tostring(returned[index])
                                end
                            end
                            return #resultParts > 0 and table.concat(resultParts, " | ") or "Claim request completed."
                        end)
                        if remoteWasInvoked then
                            local unclaimedAfter = readUnclaimedRobux()
                            if ok and unclaimedBefore and unclaimedAfter and unclaimedAfter >= unclaimedBefore then
                                local deadline = os.clock() + 2
                                repeat
                                    task.wait(0.1)
                                    unclaimedAfter = readUnclaimedRobux()
                                    if unclaimedAfter and unclaimedAfter < unclaimedBefore then break end
                                until os.clock() >= deadline
                            end
                            local claimedAmount = nil
                            if unclaimedBefore and unclaimedAfter and unclaimedAfter < unclaimedBefore then
                                claimedAmount = unclaimedBefore - unclaimedAfter
                            elseif ok then
                                claimedAmount = unclaimedBefore
                            end
                            pcall(function()
                                postWebhookEvent("claim", {
                                    action = "ClaimRobux request",
                                    source = source or "unknown",
                                    success = ok,
                                    gamepassId = requestGamepassId,
                                    claimPrice = requestClaimPrice,
                                    userId = LocalPlayer.UserId,
                                    userName = LocalPlayer.Name,
                                    unclaimedBefore = unclaimedBefore,
                                    unclaimedAfter = unclaimedAfter,
                                    claimedAmount = claimedAmount,
                                    recipient = donatedTo,
                                    result = tostring(result),
                                })
                            end)
                        end
                        claimPendingBusy = false
                        if onComplete then
                            pcall(onComplete, ok, result)
                        end
                    end)
                    return true
                end

                claimPendingButton.MouseButton1Click:Connect(function()
                    if SETTINGS.autoClaimPendingRobux then
                        local currentBalance = readUnclaimedRobux()
                        if currentBalance and currentBalance >= autoClaimThreshold then
                            lastAutoClaimAttemptAt = os.clock()
                        end
                    end
                    claimPendingButton.Text = "Claiming..."
                    local started = startClaimRequest("manual", function(ok, err)
                        claimPendingButton.Text = "Claim Pending"
                        if ok then
                            notify("Claim Pending", tostring(err), 5)
                        else
                            warn("[PLS WAIT] Claim Pending UI action failed:", err)
                            notify("Claim Pending", tostring(err), 5)
                        end
                    end)
                    if not started then claimPendingButton.Text = "Claim Pending" end
                end)

                local autoClaimRow = page.row(30, "Auto Claim Pending", "Repeat every 15 seconds while the balance meets the threshold.", 74)
                local autoClaimToggle = Instance.new("TextButton")
                local function refreshAutoClaimToggle()
                    autoClaimToggle.Text = SETTINGS.autoClaimPendingRobux and "ON" or "OFF"
                end
                refreshAutoClaimToggle()
                page.switch(autoClaimToggle, autoClaimRow)
                autoClaimToggle.MouseButton1Click:Connect(function()
                    SETTINGS.autoClaimPendingRobux = not SETTINGS.autoClaimPendingRobux
                    refreshAutoClaimToggle()
                    pcall(SaveSettings)
                end)

                local thresholdRow = page.row(40, "Auto Claim At or Above", "Minimum unclaimed Robux for an automatic claim.", 104)
                local thresholdBox = Instance.new("TextBox")
                thresholdBox.Text = tostring(autoClaimThreshold)
                thresholdBox.PlaceholderText = "50"
                thresholdBox.ClearTextOnFocus = false
                page.place(thresholdBox, thresholdRow, 104)
                thresholdBox.FocusLost:Connect(function()
                    local value = tonumber(thresholdBox.Text)
                    if value and value >= 1 then
                        autoClaimThreshold = math.floor(value)
                        SETTINGS.autoClaimThreshold = autoClaimThreshold
                    end
                    thresholdBox.Text = tostring(autoClaimThreshold)
                    refreshAutoClaimToggle()
                    pcall(SaveSettings)
                end)

                task.spawn(function()
                    while frame.Parent do
                        if SETTINGS.autoClaimPendingRobux and not claimPendingBusy then
                            local currentBalance = readUnclaimedRobux()
                            if currentBalance and currentBalance >= autoClaimThreshold
                                and os.clock() - lastAutoClaimAttemptAt >= 15 then
                                lastAutoClaimAttemptAt = os.clock()
                                local started = startClaimRequest("automatic", function(ok, err)
                                    if ok then
                                        notify("Auto Claim", tostring(err), 5)
                                    else
                                        warn("[PLS WAIT] Automatic ClaimRobux request failed:", err)
                                    end
                                end)
                            end
                        end
                        task.wait(5)
                    end
                end)

                local testRow = page.row(80, "Test Donation", "Send a sample donation alert.", 126)
                local donationTestBtn = Instance.new("TextButton")
                donationTestBtn.Text = "Run Test"
                donationTestBtn.TextSize = 16
                page.place(donationTestBtn, testRow, 126)
                styleButton(donationTestBtn)
                donationTestBtn.MouseButton1Click:Connect(function()
                    local donor, donorName, donorId = nil, nil, nil
                    if type(resolveDonationDonor) == "function" then
                        donor, donorName, donorId = resolveDonationDonor(nil, nil)
                    end
                    if not donor then donor = LocalPlayer; donorName = LocalPlayer and LocalPlayer.Name or "TestDonor"; donorId = LocalPlayer and LocalPlayer.UserId or 0 end
                    local function parseDonationValue(v)
                        if type(v) == "number" then return math.floor(v) end
                        local s = tostring(v or "")
                        local cleaned = s:gsub("[^%d%-]", "")
                        local num = tonumber(cleaned)
                        if num then return math.floor(num) end
                        local m = s:match("%-?%d+")
                        return tonumber(m) or 0
                    end
                    local function formatDonationValue(n)
                        local isNegative = n < 0
                        local absVal = tostring(math.abs(n))
                        local formatted = absVal:reverse():gsub("(%d%d%d)", "%1,"):reverse()
                        if formatted:sub(1,1) == "," then
                            formatted = formatted:sub(2)
                        end
                        if isNegative then formatted = "-" .. formatted end
                        return formatted
                    end
                    local leaderstats = LocalPlayer:FindFirstChild("leaderstats") or LocalPlayer:WaitForChild("leaderstats", 3)
                    local totalValue = 1
                    if leaderstats then
                        local raised = leaderstats:FindFirstChild("Raised") or leaderstats:FindFirstChild("raised")
                        if raised then
                            local current = parseDonationValue(raised.Value)
                            local nextValue = current + 6
                            totalValue = nextValue
                            if raised:IsA("StringValue") then
                                local raw = tostring(raised.Value or "")
                                local prefix = raw:match("^(%D*)") or ""
                                local suffix = raw:match("(%D*)$") or ""
                                raised.Value = prefix .. formatDonationValue(nextValue) .. suffix
                            elseif raised:IsA("IntValue") or raised:IsA("NumberValue") then
                                pcall(function()
                                    raised.Value = nextValue
                                end)
                            else
                                pcall(function()
                                    raised.Value = tostring(nextValue)
                                end)
                            end
                        end
                    end
                    pcall(function()
                        postWebhookEvent("donation", {
                            donorName = donorName,
                            from = donorName,
                            userId = donorId,
                            amount = 6,
                            total = totalValue,
                            test = true,
                        })
                    end)
                    notify("Donation Test", "Test donation event sent.", 4)
                end)



            end
end

return Module
