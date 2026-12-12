-- PLS WAIT - Custom script scaffold for place 14212732626
-- Created: scaffold for user's booth claiming code integration

local RuntimeEnv = (type(getgenv) == "function" and getgenv()) or _G
local Players = game:GetService("Players")

local function createLoadingScreen(playerGui)
    local previous = playerGui:FindFirstChild("PlsWaitLoading")
    if previous then previous:Destroy() end

    local screen = Instance.new("ScreenGui")
    screen.Name = "PlsWaitLoading"
    screen.IgnoreGuiInset = true
    screen.ResetOnSpawn = false
    screen.DisplayOrder = 200
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local card = Instance.new("CanvasGroup")
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.Size = UDim2.fromOffset(290, 156)
    card.BackgroundTransparency = 1
    card.Parent = screen

    local tileSize = 88
    local tile = Instance.new("TextLabel")
    tile.Name = "Logo"
    tile.AnchorPoint = Vector2.new(0.5, 0.5)
    tile.Position = UDim2.fromScale(0.5, 0.5)
    tile.Size = UDim2.fromOffset(tileSize, tileSize)
    tile.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
    tile.BorderSizePixel = 0
    tile.Text = "PW"
    tile.Font = Enum.Font.BuilderSansBold
    tile.TextColor3 = Color3.new(1, 1, 1)
    tile.TextSize = 30
    tile.Parent = card

    local outline = Instance.new("UIStroke")
    outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    outline.Color = Color3.new(1, 1, 1)
    outline.Thickness = 1
    outline.Transparency = 0.48
    outline.Parent = tile

    local status = Instance.new("TextLabel")
    status.Name = "Status"
    status.Position = UDim2.new(0, 0, 0.5, 48)
    status.Size = UDim2.new(1, 0, 0, 24)
    status.BackgroundTransparency = 1
    status.Text = ""
    status.TextColor3 = Color3.fromRGB(235, 235, 240)
    status.Font = Enum.Font.BuilderSansBold
    status.TextSize = 14
    status.Parent = card

    local trail = {}
    for index = 1, 14 do
        local dot = Instance.new("Frame")
        local size = 5 - index * 0.14
        dot.AnchorPoint = Vector2.new(0.5, 0.5)
        dot.Size = UDim2.fromOffset(size, size)
        dot.BackgroundColor3 = Color3.new(1, 1, 1)
        dot.BackgroundTransparency = (index - 1) / 16
        dot.BorderSizePixel = 0
        dot.Parent = tile

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0.5, 0)
        corner.Parent = dot

        local glow = Instance.new("UIStroke")
        glow.Color = outline.Color
        glow.Thickness = 2
        glow.Transparency = math.min(0.95, 0.7 + index * 0.02)
        glow.Parent = dot
        trail[index] = dot
    end

    local elapsed = 0
    local startedAt = os.clock()
    local half = tileSize / 2
    local function draw(dt)
        elapsed += dt
        for index, dot in ipairs(trail) do
            local distance = (elapsed * tileSize * 2.2 - (index - 1) * 2.3) % (4 * tileSize)
            local side = math.floor(distance / tileSize)
            local along = distance % tileSize
            local x, y
            if side == 0 then
                x, y = along, 0
            elseif side == 1 then
                x, y = tileSize, along
            elseif side == 2 then
                x, y = tileSize - along, tileSize
            else
                x, y = 0, tileSize - along
            end
            local wave = math.sin(distance / 7 - elapsed * 4) * 1.6 / half
            dot.Position = UDim2.fromOffset(x + (x - half) * wave, y + (y - half) * wave)
        end
    end

    draw(0)
    screen.Parent = playerGui
    local motion = game:GetService("RunService").RenderStepped:Connect(draw)
    screen.Destroying:Connect(function() motion:Disconnect() end)
    local loading = true
    task.delay(6, function()
        if loading and screen.Parent and status.Text == "" then
            status.Text = "Still loading PW…"
        end
    end)

    local function setStatus(message)
        status.Text = message or (os.clock() - startedAt >= 6 and "Still loading PW…" or "")
    end

    local function finish(errorMessage)
        loading = false
        if not screen.Parent then return end
        if errorMessage then
            motion:Disconnect()
            setStatus(errorMessage)
            task.delay(5, function() screen:Destroy() end)
        else
            local fade = game:GetService("TweenService"):Create(card, TweenInfo.new(0.18), {GroupTransparency = 1})
            fade.Completed:Once(function() screen:Destroy() end)
            fade:Play()
        end
    end

    return setStatus, finish
end

local function fetchWithTimeout(fetch)
    local complete, ok, result
    local requestThread = task.spawn(function()
        ok, result = pcall(fetch)
        complete = true
    end)
    local deadline = os.clock() + 30
    while not complete and os.clock() < deadline do task.wait(0.1) end
    if not complete then
        pcall(task.cancel, requestThread)
        error("request timed out", 0)
    end
    if not ok then error(result, 0) end
    return result
end

local function startPW(LocalPlayer, playerGui, setLoadingStatus)
-- Wait for the game while the loader is already visible.
local readyDeadline = os.clock() + 60
while not game:IsLoaded() and os.clock() < readyDeadline do task.wait(0.1) end
assert(game:IsLoaded(), "Roblox did not finish loading")

if RuntimeEnv.PLS_WAIT_PLAYER_JOIN_CONNECTION then
    pcall(function() RuntimeEnv.PLS_WAIT_PLAYER_JOIN_CONNECTION:Disconnect() end)
    RuntimeEnv.PLS_WAIT_PLAYER_JOIN_CONNECTION = nil
end

-- Core services (ensure HttpService and httprequest available for community checks)
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local GroupService = game:GetService("GroupService")
local httprequest = (syn and syn.request) or (http and http.request) or http_request or (fluxus and fluxus.request) or request

-- Run only for games associated with this community (X-Stud-os)
local COMMUNITY_ID = 16290792
local PLACE_ID = tonumber(game.PlaceId) or 0
local VOICE_UNIVERSE_ID = 4261077741
local REGULAR_PLACE_ID = 12069083555
local VOICE_PLACE_ID = 86632879952423

local function IsInCommunity()
    if game.CreatorId == COMMUNITY_ID and game.CreatorType == Enum.CreatorType.Group then
        return true
    end
    local ok, res = pcall(function()
        local url = "https://games.roblox.com/v1/games/multiget-place-details?placeIds=" .. tostring(game.PlaceId)
        local body = fetchWithTimeout(function()
            if httprequest then
                local r = httprequest({Url = url, Method = "GET", Headers = { ["User-Agent"] = "Roblox" }})
                return r and (r.Body or r.body or r.responseBody or r.text)
            end
            return HttpService:GetAsync(url)
        end)
        if body then
            local decoded = HttpService:JSONDecode(body)
            if decoded and decoded[1] and decoded[1].universeId then
                return game.CreatorId == COMMUNITY_ID
            end
        end
        return false
    end)
    return ok and res
end

if not IsInCommunity() then
    warn("❌ This script is restricted to the specified community games only. Aborting.")
    return "PW is unavailable in this game."
end

local MODULE_BASE_URL = "https://raw.githubusercontent.com/tengeXPLOITS/NEW-REPOS-FOR-PW/main/"

local function loadRemoteModule(fileName, ...)
    local moduleUrl = MODULE_BASE_URL .. fileName .. "?cache=" .. tostring(os.time())
    local chunk, loadError
    for attempt = 1, 2 do
        local ok, result = pcall(function()
            local source = fetchWithTimeout(function() return game:HttpGet(moduleUrl .. "_" .. attempt) end)
            assert(type(source) == "string" and source ~= "", "module source was empty")
            local compiled, compileError = loadstring(source)
            return assert(compiled, compileError)
        end)
        if ok then
            chunk = result
            if attempt == 2 then setLoadingStatus() end
            break
        end
        loadError = result
        if attempt == 1 then
            setLoadingStatus("Retrying PW download…")
        end
    end
    assert(chunk, ("Could not load %s: %s"):format(fileName, tostring(loadError)))
    local module = chunk()
    assert(type(module) == "table", fileName .. " must return a table")
    for _, method in ipairs({...}) do
        assert(type(module[method]) == "function", fileName .. " is missing " .. method)
    end
    return module
end

local ConfigModule = loadRemoteModule("PW_config.lua", "initializeSettings", "create")
local SpinModule = loadRemoteModule("PW_spin.lua", "create")
local UIModule = loadRemoteModule("PW_UI.lua", "create")
local ServerHopUIModule = loadRemoteModule("PW_UI_ServerHop.lua", "create")
local WebhookUIModule = loadRemoteModule("PW_UI_Webhook.lua", "create")

SETTINGS = SETTINGS or {}
-- Webhook / donation helpers
local DEFAULT_BOOTH_TEXT = '<font color="#16A34A" face="PermanentMarker">✅ ROBUX DONATED: FASTER SPINNING ✅</font>'
local touchEnabled = UserInputService and UserInputService.TouchEnabled
ConfigModule.initializeSettings(SETTINGS, touchEnabled, DEFAULT_BOOTH_TEXT)
local currentDonationStat = nil
local currentDonationUid = nil
local applyDonationSpin
local applyDonationHelicopter
local applyDonationLap
local SpinFeature
local function parseAmount(v)
    if type(v) == "number" then return math.floor(v) end
    local s = tostring(v or "")
    local cleaned = s:gsub("[^%d%-]", "")
    if cleaned == "" then return 0 end
    local ok, num = pcall(function() return tonumber(cleaned) end)
    if ok and type(num) == "number" then return math.floor(num) end
    local m = s:match("%-?%d+")
    if m then return tonumber(m) or 0 end
    return 0
end
-- claimEnforceMode option removed; enforcement defaults to teleport
SETTINGS.boothText = SETTINGS.boothText or DEFAULT_BOOTH_TEXT

donationConns = donationConns or {}
donationEnabled = donationEnabled or false
donationTotals = donationTotals or {}
donationStatName = donationStatName or "Raised"

-- Replace any monitor left running by a previous execution of this script.
for key, conn in pairs(donationConns) do
    pcall(function() conn:Disconnect() end)
    donationConns[key] = nil
end
donationEnabled = false
donationTotals = {}

local STAFF_ROLES = { Developer = true, Moderator = true }

local function getPlayerRole(player)
    if not player or not player:IsA("Player") then return nil end
    local ok, role = pcall(function()
        return player:GetRoleInGroup(COMMUNITY_ID)
    end)
    if ok and type(role) == "string" and role ~= "" then
        return role
    end
    return nil
end

local function isStaffRole(role)
    return type(role) == "string" and STAFF_ROLES[role]
end

local serverHopNow
local notify
local function checkServerForStaff()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local role = getPlayerRole(player)
            if isStaffRole(role) then
                return player, role
            end
        end
    end
    return nil, nil
end

local function hopIfStaffPresent()
    if not SETTINGS.staffHop then
        return
    end
    local staffPlayer, staffRole = checkServerForStaff()
    if staffPlayer and staffRole then
        notify("Staff Detected", ("Detected %s (%s) in server; hopping immediately."):format(staffPlayer.Name, staffRole), 5)
        task.spawn(function()
            for _ = 1, 40 do
                if type(serverHopNow) == "function" then
                    serverHopNow(nil, nil, true)
                    return
                end
                task.wait(0.25)
            end
        end)
    end
end

local function onPlayerAdded(player)
    task.wait(1)
    if not SETTINGS.staffHop then
        return
    end
    local role = getPlayerRole(player)
    if isStaffRole(role) then
        hopIfStaffPresent()
    end
end

notify = function(title, text, duration)
    -- Notifications suppressed per user request
    return
end

local antiAfkConn = nil
local function enableAntiAfk()
    if antiAfkConn then return end
    local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
    if not ok or not vu then return end
    antiAfkConn = LocalPlayer.Idled:Connect(function()
        pcall(function()
            vu:CaptureController()
            if type(vu.ClickButton2) == "function" then
                vu:ClickButton2(Vector2.new(0,0))
            end
        end)
    end)
    notify("Anti-AFK", "Enabled", 2)
end
local function disableAntiAfk()
    if antiAfkConn then
        pcall(function() antiAfkConn:Disconnect() end)
        antiAfkConn = nil
    end
    notify("Anti-AFK", "Disabled", 2)
end

local function simulateTouchTapPulse()
    pcall(function()
        local vu = game:GetService("VirtualUser")
        if vu then
            vu:CaptureController()
            if type(vu.ClickButton1) == "function" then
                vu:ClickButton1(Vector2.new(0.5, 0.5))
            elseif type(vu.ClickButton2) == "function" then
                vu:ClickButton2(Vector2.new(0.5, 0.5))
            end
        end
    end)
    pcall(function()
        local camera = workspace.CurrentCamera
        if camera then
            local cframe = camera.CFrame
            camera.CFrame = cframe * CFrame.new(0, 0, 0.0001)
            task.wait(0.05)
            camera.CFrame = cframe
        end
    end)
end

-- Webhook / donation helpers
local SharedEnv = (type(getgenv) == "function" and getgenv()) or _G
SharedEnv.PLS_WAIT_WEBHOOK_DEDUPE = SharedEnv.PLS_WAIT_WEBHOOK_DEDUPE or {}

local function webhookDuplicate(key, windowSeconds)
    local now = os.clock()
    local cache = SharedEnv.PLS_WAIT_WEBHOOK_DEDUPE
    for cachedKey, timestamp in pairs(cache) do
        if now - timestamp > 30 then cache[cachedKey] = nil end
    end
    local previous = cache[key]
    if previous and now - previous < (windowSeconds or 8) then
        return true
    end
    cache[key] = now
    return false
end

local function getLocalUnclaimedRobux()
    if not LocalPlayer then return nil end

    local deadline = os.clock() + 3
    local unclaimedValue
    local unclaimedPath
    repeat
        local stats = LocalPlayer:FindFirstChild("Stats") or LocalPlayer:FindFirstChild("stats")
        local numbers = stats and stats:FindFirstChild("Numbers")
        local candidate = numbers and numbers:FindFirstChild("UnclaimedRobux")
        if candidate and (candidate:IsA("IntValue") or candidate:IsA("NumberValue") or candidate:IsA("StringValue")) then
            unclaimedValue = candidate
            unclaimedPath = "LocalPlayer.Stats.Numbers.UnclaimedRobux"
        else
            local directNumbers = LocalPlayer:FindFirstChild("Numbers")
            candidate = directNumbers and directNumbers:FindFirstChild("UnclaimedRobux")
            if candidate and (candidate:IsA("IntValue") or candidate:IsA("NumberValue") or candidate:IsA("StringValue")) then
                unclaimedValue = candidate
                unclaimedPath = "LocalPlayer.Numbers.UnclaimedRobux"
            end
        end

        if unclaimedValue or os.clock() >= deadline then break end
        task.wait(0.1)
    until false

    if not unclaimedValue then
        warn("[PLS WAIT] Could not find LocalPlayer.Stats.Numbers.UnclaimedRobux for the donation webhook.")
        return nil
    end

    -- Let the donation's replicated stat update land before reading its current balance.
    task.wait(0.5)
    if not unclaimedValue:IsDescendantOf(LocalPlayer) then
        warn("[PLS WAIT] UnclaimedRobux value was removed before webhook submission.")
        return nil
    end
    local value = tonumber(unclaimedValue.Value)
    if value == nil then
        warn("[PLS WAIT] UnclaimedRobux exists at " .. tostring(unclaimedPath) .. " but its value is not numeric.")
        return nil
    end
    print(("[PLS WAIT] Donation webhook read UnclaimedRobux=%s from %s."):format(tostring(value), tostring(unclaimedPath)))
    return value
end

local function getRobloxAvatarImageUrl(userId)
    userId = tonumber(userId)
    if not userId or userId <= 0 then return nil end

    local endpoint = ("https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=%d&size=420x420&format=Png&isCircular=false"):format(userId)
    local ok, response = pcall(function()
        if syn and syn.request then
            return syn.request({ Url = endpoint, Method = "GET" })
        elseif request then
            return request({ Url = endpoint, Method = "GET" })
        elseif http_request then
            return http_request({ Url = endpoint, Method = "GET" })
        elseif http and http.request then
            return http.request({ Url = endpoint, Method = "GET" })
        end
        return HttpService:GetAsync(endpoint)
    end)
    if ok then
        local body = type(response) == "table" and (response.Body or response.body or response.responseBody) or response
        if type(body) == "string" then
            local decodeOk, decoded = pcall(function() return HttpService:JSONDecode(body) end)
            local imageUrl = decodeOk and decoded and decoded.data and decoded.data[1] and decoded.data[1].imageUrl
            if type(imageUrl) == "string" and imageUrl ~= "" then return imageUrl end
        end
    end

    return ("https://www.roblox.com/headshot-thumbnail/image?userId=%d&width=420&height=420&format=png"):format(userId)
end

local function postWebhookEvent(kind, data)
    if kind == "donation" and parseAmount(data and data.amount) == 1 then return end
    if not SETTINGS.webhookToggle or not SETTINGS.webhookUrl or SETTINGS.webhookUrl == "" then return end
    if kind == "claim" or kind == "serverhop" then
        local signatureOk, signature = pcall(function()
            return tostring(kind) .. ":" .. HttpService:JSONEncode(data or {})
        end)
        if signatureOk and webhookDuplicate(signature, 10) then return end
    end
    local url = tostring(SETTINGS.webhookUrl or "")
    local embeds = {}
    if kind == "donation" then
        local amount = tonumber(data and data.amount) or tonumber(tostring(data and data.amount or ""):gsub("[^%d]","")) or 0
        local pending = math.floor(amount * 0.6)
        local unclaimedRobux = "Unavailable"
        local unclaimedValue = getLocalUnclaimedRobux()
        if unclaimedValue ~= nil then
            unclaimedRobux = tostring(unclaimedValue)
        end
        -- Determine donor by nearest player to the local player (best-effort)
        local donorName = "Unknown"
        local donorId = nil
        pcall(function()
            local ok, lchar = pcall(function() return LocalPlayer and LocalPlayer.Character end)
            if ok and lchar then
                local lroot = lchar:FindFirstChild("HumanoidRootPart") or lchar:FindFirstChild("Torso")
                if lroot then
                    local best, bestDist = nil, math.huge
                    for _, pl in ipairs(Players:GetPlayers()) do
                        if pl and pl ~= LocalPlayer and pl.Character then
                            local pr = pl.Character:FindFirstChild("HumanoidRootPart") or pl.Character:FindFirstChild("Torso")
                            if pr then
                                local d = (pr.Position - lroot.Position).Magnitude
                                if d < bestDist then bestDist = d; best = pl end
                            end
                        end
                    end
                    if best then donorName = tostring(best.Name or "Unknown"); donorId = best.UserId end
                end
            end
        end)
        -- fallback to provided data if nearest not found
        if (not donorName or donorName == "Unknown") and data and (data.donorName or data.from) then
            donorName = tostring(data.donorName or data.from)
        end
        local donationTimestamp = tonumber(data and data.timestamp) or os.time()
        local utcTimestamp = os.date("!%Y-%m-%dT%H:%M:%SZ", donationTimestamp)
        local recipientName = tostring(LocalPlayer and LocalPlayer.Name or "Unknown")
        local mainText = ("**@%s just got donated %dR$ by %s 💵**"):format(recipientName, amount, donorName)
        local description = ("%s\n\n• Pending Robux (60%%): +%d\n• Unclaimed Robux: %s"):format(mainText, pending, unclaimedRobux)
        table.insert(embeds, {
            description = description,
            color = 0x00FF00,
            timestamp = utcTimestamp,
        })
    else
        if kind == "claim" and data and data.action == "ClaimRobux request" then
            local recipientUserId = tonumber(data.userId) or (LocalPlayer and LocalPlayer.UserId)
            local profileUserId = 1457406330
            local requester = tostring(data.userName or (LocalPlayer and LocalPlayer.Name) or "Unknown")
            local recipientAvatarUrl = getRobloxAvatarImageUrl(recipientUserId)
            local profileAvatarUrl = getRobloxAvatarImageUrl(profileUserId)
            local recipient = tostring(data.recipient or "the Game Pass creator (unavailable)")
            local resultText = data.success
                and ("Robux claim completed; Game Pass proceeds go to " .. recipient .. ".")
                or "The claim may have failed because of insufficient unclaimed Robux or a cooldown."
            local claimFields = {
                { name = "Claimed Robux", value = tostring(data.claimedAmount or data.unclaimedBefore or "Unavailable"), inline = true },
                { name = "Donated To", value = recipient, inline = true },
                { name = "Gamepass Used", value = tostring(data.gamepassId or "Unavailable"), inline = true },
                { name = "Gamepass Price", value = tostring(data.claimPrice or "Unavailable"), inline = true },
                { name = "Requested By", value = recipientUserId and ("[%s](https://www.roblox.com/users/%d/profile)"):format(requester, recipientUserId) or requester, inline = true },
                { name = "Source", value = tostring(data.source or "unknown"), inline = true },
                { name = "Result", value = resultText, inline = false },
            }
            local claimEmbed = {
                title = data.success and "PENDING ROBUX CLAIMED" or "PENDING ROBUX CLAIM FAILED",
                color = data.success and 0x00FF00 or 0xE74C3C,
                url = "https://www.roblox.com/users/1457406330/profile",
                fields = claimFields,
            }
            if recipientAvatarUrl then claimEmbed.thumbnail = { url = recipientAvatarUrl } end
            if profileAvatarUrl then claimEmbed.image = { url = profileAvatarUrl } end
            table.insert(embeds, claimEmbed)
        elseif kind == "serverhop" then
            local initiator = tostring(data and data.user or "Unknown")
            local serverId = tostring(data and data.serverId or "Unavailable")
            local players = tonumber(data and data.players) or 0
            local maxPlayers = tonumber(data and data.maxPlayers) or 24
            local range = tostring(data and data.range or "any")
            local region = tostring(data and data.region or "Unknown")
            local source = tostring(data and data.source or "Unknown")
            local attempts = math.max(1, tonumber(data and data.attempts) or 1)
            local retries = math.max(0, tonumber(data and data.retries) or (attempts - 1))
            local auto = tostring((data and data.auto) and "Yes" or "No")
            local hopTimestamp = tonumber(data and data.timestamp) or os.time()
            table.insert(embeds, {
                title = "SERVER HOP SUCCESS 🔀",
                color = 0x3498DB,
                timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ", hopTimestamp),
                fields = {
                    { name = "Initiator 👤", value = initiator, inline = false },
                    { name = "Selected Server ID", value = serverId, inline = false },
                    { name = "Players Online 👥", value = ("%d / %d"):format(players, maxPlayers), inline = true },
                    { name = "Region", value = region, inline = true },
                    { name = "Selected From", value = source, inline = true },
                    { name = "Target Range", value = range, inline = true },
                    { name = "Retries", value = tostring(retries), inline = true },
                    { name = "Search Attempts", value = tostring(attempts), inline = true },
                    { name = "Auto Hop", value = auto, inline = true },
                },
            })
        else
            table.insert(embeds, { title = (kind and tostring(kind) or "event"):upper(), description = HttpService:JSONEncode(data or {}), color = 16753920 })
        end
    end

    local payload
    payload = { username = "PlsWait", embeds = embeds }
    local body = HttpService:JSONEncode(payload)
    pcall(function()
        if performHttpRequest then
            performHttpRequest({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
        elseif syn and syn.request then
            syn.request({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
        elseif request then
            request({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
        elseif http_request then
            http_request({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
        else
            HttpService:PostAsync(url, body, Enum.HttpContentType.ApplicationJson)
        end
    end)
end

local function getRandomThankYouMessage()
    local msgs = SETTINGS.thankYouMessages
    if type(msgs) ~= "table" or #msgs == 0 then
        return "thanks!"
    end
    local valid = {}
    for _, item in ipairs(msgs) do
        local text = tostring(item or "")
        if text ~= "" then
            table.insert(valid, text)
        end
    end
    if #valid == 0 then return "thanks!" end
    local choice = valid[math.random(1, #valid)]
    return tostring(choice or "thanks!")
end

local function sendChatMessage(msg)
    local text = tostring(msg or "")
    if text == "" then return false, "The thank-you message is empty." end

    local chatService = game:GetService("TextChatService")
    if chatService.ChatVersion == Enum.ChatVersion.TextChatService then
        local textChannels = chatService:FindFirstChild("TextChannels")
        local channel = textChannels and textChannels:FindFirstChild("RBXGeneral")
        if not (channel and channel:IsA("TextChannel")) and textChannels then
            channel = textChannels:FindFirstChildWhichIsA("TextChannel")
        end
        if not channel then
            return false, "No sendable TextChatService channel was found."
        end

        local ok, err = pcall(function()
            channel:SendAsync(text)
        end)
        if ok then return true end
        return false, tostring(err)
    end

    local events = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
    local sayMessage = events and events:FindFirstChild("SayMessageRequest")
    if sayMessage and sayMessage:IsA("RemoteEvent") then
        local ok, err = pcall(function()
            sayMessage:FireServer(text, "All")
        end)
        if ok then return true end
        return false, tostring(err)
    end

    if LocalPlayer then
        local ok, err = pcall(function()
            LocalPlayer:Chat(text)
        end)
        if ok then return true end
        return false, tostring(err)
    end
    return false, "The local player is unavailable."
end

local DONATION_EMOTE_COMMANDS = { "/e wave", "/e cheer", "/e laugh" }

local function sendDonationEmote()
    if not SETTINGS.donationEmoteEnabled then return end
    local command = DONATION_EMOTE_COMMANDS[math.random(1, #DONATION_EMOTE_COMMANDS)]
    task.spawn(function()
        local sent, sendError = sendChatMessage(command)
        if not sent then
            warn("[PLS WAIT] Could not send donation emote command:", sendError)
        end
    end)
end

local function sendThankYouMessage(delta, immediate)
    if not SETTINGS.chatAutoThankYou then return end
    if type(delta) ~= "number" then delta = 0 end
    if delta <= 0 then return end
    local msg
    if SETTINGS.spinSet then
        local multiplier = tonumber(SETTINGS.spinSpeedMultiplier) or 1
        local spinIncrease = (delta / 3) * multiplier
        local increaseText = ("%.6f"):format(spinIncrease):gsub("0+$", ""):gsub("%.$", "")
        msg = ("Spin speed increased by %s."):format(increaseText)
    else
        msg = getRandomThankYouMessage()
    end
    if msg == "" then return end
    local function send()
        local sent, err = sendChatMessage(msg)
        if not sent then
            notify("Auto Thank You", "Could not send chat message: " .. tostring(err), 5)
        end
    end
    if immediate then
        send()
    else
        task.delay(0.8, send)
    end
end

local function sendPlainWebhook(msg)
    if not SETTINGS.webhookToggle or not SETTINGS.webhookUrl or SETTINGS.webhookUrl == "" then return end
    local message = tostring(msg or "")
    if message:find("serverhopped", 1, true)
        and webhookDuplicate("plain-serverhop:" .. tostring(game.PlaceId) .. ":" .. tostring(game.JobId) .. ":" .. message, 20) then
        return
    end
    local url = tostring(SETTINGS.webhookUrl or "")
    local payload = HttpService:JSONEncode({ content = message })
    pcall(function()
        if performHttpRequest then
            performHttpRequest({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = payload })
        elseif syn and syn.request then
            syn.request({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = payload })
        elseif request then
            request({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = payload })
        elseif http_request then
            http_request({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = payload })
        else
            HttpService:PostAsync(url, payload, Enum.HttpContentType.ApplicationJson)
        end
    end)
end

local function tryHookPlayerStat(player)
    if not player then return false end
    local uid = tostring(player.UserId)
    -- Ensure we don't keep a stale connection: disconnect and clear any existing entry first
    if donationConns["stat_"..uid] then
        pcall(function() donationConns["stat_"..uid]:Disconnect() end)
        donationConns["stat_"..uid] = nil
    end
    if donationConns["ls_child_"..uid] then
        pcall(function() donationConns["ls_child_"..uid]:Disconnect() end)
        donationConns["ls_child_"..uid] = nil
    end
    if donationConns["ls_remove_"..uid] then
        pcall(function() donationConns["ls_remove_"..uid]:Disconnect() end)
        donationConns["ls_remove_"..uid] = nil
    end
    -- helper to parse numeric amount from various formats
    local ls = player:FindFirstChild("leaderstats") or player:WaitForChild("leaderstats", 1)
    if not ls then
        if player == LocalPlayer then pcall(function() notify("Donation Debug", "leaderstats not found for local player", 5) end) end
        return false
    end
    local stat = ls:FindFirstChild(donationStatName) or nil
    if not stat then
        for _, c in ipairs(ls:GetChildren()) do
            if c:IsA("IntValue") or c:IsA("NumberValue") or c:IsA("StringValue") then
                local n = parseAmount(c.Value)
                if n and n >= 0 then
                    stat = c
                    break
                end
            end
        end
    end
    if not stat then
        if player == LocalPlayer then pcall(function() notify("Donation Debug", "no valid donation stat found", 5) end) end
        return false
    end
    if player == LocalPlayer then
        pcall(function()
            notify("Donation Debug", ("hooked %s (%s) = %d"):format(tostring(stat.Name), tostring(stat.ClassName), parseAmount(stat.Value)), 5)
        end)
    end
    currentDonationStat = stat
    currentDonationUid = uid
    donationTotals[uid] = parseAmount(stat.Value)
    -- Donation side effects are handled only by the monitor's Heartbeat poll below.
    -- Keeping a Changed handler here as well can send duplicate webhooks/chats and spin twice.
    -- Listen for leaderstats children changes so we can re-hook if the stat object is replaced
    donationConns["ls_child_"..uid] = ls.ChildAdded:Connect(function(child)
        task.wait(0.05)
        tryHookPlayerStat(player)
    end)
    donationConns["ls_remove_"..uid] = ls.ChildRemoved:Connect(function(child)
        task.wait(0.05)
        tryHookPlayerStat(player)
    end)
    return true
end

local function getUserIdFromUsername(username)
    local name = tostring(username or "")
    if name == "" then return nil end
    local ok, response = pcall(function()
        return HttpService:RequestAsync({
            Url = "https://users.roblox.com/v1/usernames/users",
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = HttpService:JSONEncode({ usernames = { name }, excludeBannedUsers = true }),
        })
    end)
    if not ok or not response or not response.Success or not response.Body then return nil end
    local okBody, data = pcall(function() return HttpService:JSONDecode(response.Body) end)
    if not okBody or type(data) ~= "table" or type(data.data) ~= "table" then return nil end
    if data.data[1] and data.data[1].id then return tonumber(data.data[1].id) end
    return nil
end

local function resolveDonationDonor(donorOverrideId, donorOverrideName)
    -- Prefer explicit overrides passed to the function; otherwise return nearest player to local player
    local overrideId = tonumber(donorOverrideId)
    if overrideId and overrideId > 0 then
        local player = Players:GetPlayerByUserId(overrideId)
        if player then
            return player, player.Name, player.UserId
        end
        return nil, nil, overrideId
    end
    local overrideName = tostring(donorOverrideName or "")
    if overrideName ~= "" then
        for _, pl in ipairs(Players:GetPlayers()) do
            if pl and pl.Name == overrideName then
                return pl, pl.Name, pl.UserId
            end
        end
        local resolvedId = getUserIdFromUsername(overrideName)
        if resolvedId and resolvedId > 0 then
            return nil, overrideName, resolvedId
        end
    end

    local ok, lchar = pcall(function() return LocalPlayer.Character end)
    if not ok or not lchar then return nil, nil, nil end
    local lroot = lchar:FindFirstChild("HumanoidRootPart") or lchar:FindFirstChild("Torso")
    if not lroot then return nil, nil, nil end

    local best, bestDist = nil, math.huge
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl and pl ~= LocalPlayer and pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") then
            local pr = pl.Character:FindFirstChild("HumanoidRootPart")
            local d = (pr.Position - lroot.Position).Magnitude
            if d < bestDist then
                bestDist = d
                best = pl
            end
        end
    end

    if best then
        return best, best.Name, best.UserId
    end
    return nil, nil, nil
end

-- Follow-on-donation feature removed per user request

-- performHttpRequest helper (syn/request or common aliases)
local function performHttpRequest(options)
    if syn and syn.request then return syn.request(options) end
    if request then return request(options) end
    if http_request then return http_request(options) end
    return nil
end

-- queueOnTeleport helper (supports executors)
local function queueOnTeleport(codeString)
    if not codeString or codeString == "" then return false end
    -- try common globals/providers
    local ok
    if queue_on_teleport then ok = pcall(function() queue_on_teleport(codeString) end); if ok then return true end end
    if syn and syn.queue_on_teleport then ok = pcall(function() syn.queue_on_teleport(codeString) end); if ok then return true end end
    if fluxus and fluxus.queue_on_teleport then ok = pcall(function() fluxus.queue_on_teleport(codeString) end); if ok then return true end end
    -- some executors expose a different name; attempt invoke via pcall on global
    if _G and _G.queue_on_teleport then ok = pcall(function() _G.queue_on_teleport(codeString) end); if ok then return true end end
    return false
end

-- ensureQueuedScript: try to queue the provided code string; if unsupported, attempt a writefile-based fallback
local function ensureQueuedScript(codeString)
    if not codeString or codeString == "" then return false end
    local queued = false
    pcall(function() queued = queueOnTeleport(codeString) end)
    if queued then return true end

    -- Fallback: if writefile available, write a small bootstrap that will load the remote core on next launch
    local okWrite = false
    pcall(function()
        if writefile then
            writefile("PW_queued.lua", codeString)
            okWrite = true
        elseif syn and syn.write_file then
            syn.write_file("PW_queued.lua", codeString)
            okWrite = true
        end
    end)
    if okWrite then
        -- Try to queue execution using syn.queue_on_teleport pointing to dofile if available
        local okQueueFile = false
        pcall(function()
            if syn and syn.queue_on_teleport then
                syn.queue_on_teleport("dofile('PW_queued.lua')")
                okQueueFile = true
            end
        end)
        if okQueueFile then return true end
        -- notify the user that a fallback file was written but automatic queuing wasn't available
        pcall(function() notify("Persistence", "Wrote PW_queued.lua locally; your executor may not support queue_on_teleport. If teleporting, re-run this file after join.", 8) end)
        return true
    end

    -- final fallback: inform user that automatic persistence isn't available
    pcall(function() notify("Persistence", "queue_on_teleport not supported by your executor; enable persistToggles manually.", 8) end)
    return false
end

-- Single search attempt: returns true if teleport was initiated
local serverPageCursors = {}
local gameServerCache = {}
local gameServerVersion = 0
local serverHopAttemptCount = 0

local function countCachedGameServers()
    local count = 0
    for _ in pairs(gameServerCache) do count += 1 end
    return count
end

local function getGameServerCandidates(destinationPlaceId)
    local eventOk, event = pcall(function()
        return game:GetService("ReplicatedStorage").ServerList.Get
    end)
    if not eventOk or typeof(event) ~= "Instance" or not event:IsA("RemoteFunction") then return nil end

    local invokeOk, payload = pcall(function()
        local request = {
            servers = gameServerVersion,
            active = countCachedGameServers(),
        }
        if destinationPlaceId == VOICE_PLACE_ID then
            return fetchWithTimeout(function() return event:InvokeServer(request) end)
        end
        return event:InvokeServer(request)
    end)
    if not invokeOk or type(payload) ~= "table" or type(payload.servers) ~= "table" then return nil end

    local delta = payload.servers
    for _, removedId in ipairs(type(delta.removed) == "table" and delta.removed or {}) do
        gameServerCache[tostring(removedId)] = nil
    end
    for _, record in ipairs(type(delta.added) == "table" and delta.added or {}) do
        if type(record) == "table" and record[1] ~= nil then
            gameServerCache[tostring(record[1])] = record
        end
    end
    gameServerVersion = tonumber(delta.version) or gameServerVersion

    local candidates = {}
    for id, record in pairs(gameServerCache) do
        local placeId = tonumber(record[2])
        local access = tostring(record[3] or (destinationPlaceId ~= VOICE_PLACE_ID and "public") or ""):lower()
        local capacity = math.min(24, tonumber(record[5]) or 24)
        local playerIds = type(record[7]) == "table" and record[7] or nil
        local playing = tonumber(record[8]) or (playerIds and #playerIds) or 0
        if id ~= "" and access == "public"
            and (placeId == destinationPlaceId or (not placeId and destinationPlaceId ~= VOICE_PLACE_ID)) then
            table.insert(candidates, {
                id = id,
                playing = playing,
                maxPlayers = capacity,
                region = tostring(record[4] or ""),
                source = "In-game server list",
            })
        end
    end
    if #candidates == 0 then return nil end
    return candidates
end

local function canHopToVoiceServers()
    if game.GameId ~= VOICE_UNIVERSE_ID then return false, "VC search is available in PLS WAIT." end
    local remote = ReplicatedStorage:FindFirstChild("VoiceServers")
    if not remote or not remote:IsA("RemoteFunction") then return false, "Voice server status is unavailable." end
    local ok, status = pcall(fetchWithTimeout, function() return remote:InvokeServer("Status") end)
    if not ok or type(status) ~= "table" then return false, "Could not check voice server access." end
    if status.voice ~= true then return false, "Voice Chat access is required for VC servers." end
    local checkOk, enabled = pcall(fetchWithTimeout, function()
        return game:GetService("VoiceChatService"):IsVoiceEnabledForUserIdAsync(LocalPlayer.UserId)
    end)
    if not checkOk then return false, "Roblox could not verify Voice Chat access." end
    if enabled ~= true then return false, "Enable Voice Chat in Roblox to join VC servers." end
    return true
end

local function getPublicServerCandidates(destinationPlaceId)
    local url = ("https://games.roblox.com/v1/games/%s/servers/Public?sortOrder=Desc&limit=100&excludeFullGames=true"):format(tostring(destinationPlaceId))
    local serverPageCursor = serverPageCursors[destinationPlaceId]
    if serverPageCursor then
        url ..= "&cursor=" .. HttpService:UrlEncode(serverPageCursor)
    end
    local requestOk, response = pcall(function()
        if httprequest then
            return httprequest({ Url = url, Method = "GET", Headers = { ["User-Agent"] = "Roblox" } })
        end
        return { Body = HttpService:GetAsync(url) }
    end)
    if not requestOk or not response then return nil end
    local body = response.Body or response.body or response.responseBody or response.text
    if type(body) ~= "string" or body == "" then return nil end
    local decodeOk, decoded = pcall(function() return HttpService:JSONDecode(body) end)
    if not decodeOk or type(decoded) ~= "table" or type(decoded.data) ~= "table" then return nil end
    local nextCursor = decoded.nextPageCursor
    serverPageCursors[destinationPlaceId] = type(nextCursor) == "string" and nextCursor ~= "" and nextCursor or nil

    local candidates = {}
    for _, server in ipairs(decoded.data) do
        table.insert(candidates, {
            id = server.id,
            playing = tonumber(server.playing) or 0,
            maxPlayers = math.min(24, tonumber(server.maxPlayers) or 24),
            region = tostring(server.region or "Unknown"),
            source = "Roblox public server list",
        })
    end
    return candidates
end

local trackedPresenceCache = {}
local presenceEndpoint = "https://pw-presence-tracker.pw-presence-tracker.workers.dev"
local function getTrackedUiPresence(jobId, placeId)
    local serverId = tostring(jobId or "")
    if serverId == "" then return nil end
    local now = os.clock()
    local key = tostring(placeId) .. ":" .. serverId
    local cached = trackedPresenceCache[key]
    if cached then
        local ttl = cached.available and 15 or 5
        if now - cached.checkedAt < ttl then
            if not cached.available then return nil end
            return cached.hasUsers
        end
    end

    local url = presenceEndpoint .. "/v1/stats?placeId="
        .. HttpService:UrlEncode(tostring(placeId))
        .. "&jobId=" .. HttpService:UrlEncode(serverId)
    local requestOk, response = pcall(function()
        if httprequest then
            return httprequest({ Url = url, Method = "GET", Headers = { ["User-Agent"] = "Roblox" } })
        end
        return { Body = HttpService:GetAsync(url) }
    end)
    if not requestOk or type(response) ~= "table" then
        trackedPresenceCache[key] = { available = false, checkedAt = now }
        return nil
    end
    if response.Success == false or response.success == false then
        trackedPresenceCache[key] = { available = false, checkedAt = now }
        return nil
    end
    local statusValue = response.StatusCode or response.statusCode or response.Status or response.status
    local statusCode = tonumber(statusValue)
    if not statusCode and type(statusValue) == "string" then
        statusCode = tonumber(statusValue:match("(%d%d%d)"))
    end
    if statusCode and (statusCode < 200 or statusCode >= 300) then
        trackedPresenceCache[key] = { available = false, checkedAt = now }
        return nil
    end
    local body = response.Body or response.body or response.ResponseBody or response.responseBody or response.text
    if type(body) ~= "string" or body == "" then
        trackedPresenceCache[key] = { available = false, checkedAt = now }
        return nil
    end
    local decodeOk, decoded = pcall(function() return HttpService:JSONDecode(body) end)
    local activeInServer = decodeOk and type(decoded) == "table" and tonumber(decoded.activeInServer)
    if not activeInServer then
        trackedPresenceCache[key] = { available = false, checkedAt = now }
        return nil
    end
    local hasUsers = activeInServer > 0
    trackedPresenceCache[key] = {
        available = true,
        hasUsers = hasUsers,
        checkedAt = now,
    }
    return hasUsers
end

local function userHopAllowsCandidate(serverId, placeId)
    local hasUsers = getTrackedUiPresence(serverId, placeId)
    if hasUsers == nil then
        SETTINGS.serverHopStatus = "User Hop could not verify this server; retrying..."
        return false
    end
    if hasUsers then
        SETTINGS.serverHopStatus = "Skipping a server with another UI user..."
        return false
    end
    return true
end

local function getHopDestination(searchSource)
    if searchSource == "voice" then return VOICE_PLACE_ID end
    if PLACE_ID == VOICE_PLACE_ID and (searchSource == "roblox" or searchSource == "ingame") then
        return REGULAR_PLACE_ID
    end
    return PLACE_ID
end

-- Search a selected source, or keep the legacy in-game-first fallback for automated hops.
local function serverSearchAttempt(minPlayers, maxPlayers, searchSource, attemptedVoiceServers)
    serverHopAttemptCount += 1
    minPlayers = math.clamp(math.floor(tonumber(minPlayers) or 19), 1, 24)
    maxPlayers = math.clamp(math.floor(tonumber(maxPlayers) or 22), minPlayers, 24)

    local candidates
    local destinationPlaceId = getHopDestination(searchSource)
    local actualSearchSource = searchSource
    if searchSource == "voice" then
        SETTINGS.serverHopStatus = "Fetching VC servers…"
        candidates = getGameServerCandidates(destinationPlaceId)
    elseif searchSource == "roblox" then
        actualSearchSource = "roblox"
        SETTINGS.serverHopStatus = "Fetching servers through Roblox..."
        candidates = getPublicServerCandidates(destinationPlaceId)
    elseif searchSource == "ingame" then
        actualSearchSource = "ingame"
        SETTINGS.serverHopStatus = "Fetching servers through in-game list..."
        candidates = getGameServerCandidates(destinationPlaceId)
    else
        SETTINGS.serverHopStatus = "Fetching servers through server list..."
        candidates = getGameServerCandidates(destinationPlaceId)
        if candidates then
            actualSearchSource = "ingame"
        else
            actualSearchSource = "roblox"
            candidates = getPublicServerCandidates(destinationPlaceId)
        end
    end
    SETTINGS.serverHopCandidatePreview = ""
    if type(candidates) ~= "table" or #candidates == 0 then return false end
    table.sort(candidates, function(a, b)
        if a.playing == b.playing then return tostring(a.id) < tostring(b.id) end
        return a.playing > b.playing
    end)

    if actualSearchSource == "ingame" or actualSearchSource == "voice" then
        local preview = {}
        for i = 1, math.min(2, #candidates) do
            local server = candidates[i]
            local playing = tonumber(server.playing) or 0
            local capacity = math.min(24, tonumber(server.maxPlayers) or 24)
            table.insert(preview, ("%s %d/%d"):format(tostring(server.id):sub(1, 8), playing, capacity))
        end
        SETTINGS.serverHopCandidatePreview = table.concat(preview, "   •   ")
        local listName = actualSearchSource == "voice" and "VC LIST" or "IN-GAME LIST"
        SETTINGS.serverHopStatus = ("%s · %d servers\n%s"):format(listName, #candidates, SETTINGS.serverHopCandidatePreview)
    end
    for _, server in ipairs(candidates) do
        local playing = tonumber(server.playing) or 0
        local capacity = math.min(24, tonumber(server.maxPlayers) or 24)
        local populationAfterJoin = playing + 1
        if server.id and tostring(server.id) ~= tostring(game.JobId)
            and playing < capacity and populationAfterJoin <= capacity
            and playing >= minPlayers and playing <= maxPlayers
            and (not attemptedVoiceServers or not attemptedVoiceServers[server.id])
            and (SETTINGS.userHop ~= true or userHopAllowsCandidate(server.id, destinationPlaceId)) then
            if attemptedVoiceServers then attemptedVoiceServers[server.id] = true end
            -- Queue this script to re-run on the destination and pass current settings via _G.
            local ok2, cfgJson = pcall(function()
                return HttpService:JSONEncode({
                    webhookToggle = SETTINGS.webhookToggle,
                    serverJoinAlerts = SETTINGS.serverJoinAlerts == true,
                    webhookUrl = SETTINGS.webhookUrl,
                    gamepassId = SETTINGS.gamepassId,
                    donationEmoteEnabled = SETTINGS.donationEmoteEnabled == true,
                    claimPrice = SETTINGS.claimPrice,
                    autoClaimPendingRobux = SETTINGS.autoClaimPendingRobux,
                    autoClaimDailyRewards = SETTINGS.autoClaimDailyRewards == true,
                    autoClaimThreshold = SETTINGS.autoClaimThreshold,
                    autoUpdateBoothText = SETTINGS.autoUpdateBoothText,
                    boothText = SETTINGS.boothText,
                    antiAfk = SETTINGS.antiAfk,
                    touchPreventAFK = SETTINGS.touchPreventAFK,
                    anonymousMode = SETTINGS.anonymousMode == true,
                    disableDonoEffects = SETTINGS.disableDonoEffects == true,
                    staffHop = SETTINGS.staffHop,
                    friendHop = SETTINGS.friendHop,
                    userHop = SETTINGS.userHop == true,
                    chatAutoThankYou = SETTINGS.chatAutoThankYou,
                    thankYouMessages = SETTINGS.thankYouMessages,
                    serverStayTime = SETTINGS.serverStayTime,
                    boothPositionPreference = SETTINGS.boothPositionPreference,
                    fpsLimit = SETTINGS.fpsLimit,
                    persistToggles = SETTINGS.persistToggles,
                    hopRange = SETTINGS.hopRange,
                    spinSet = SETTINGS.spinSet,
                    spinSpeedMultiplier = SETTINGS.spinSpeedMultiplier,
                    helicopterEnabled = SETTINGS.helicopterEnabled,
                    robuxLap = SETTINGS.robuxLap,
                    jumpOnDonation = SETTINGS.jumpOnDonation == true,
                    populationHopper = SETTINGS.populationHopper,
                    populationThreshold = SETTINGS.populationThreshold,
                    goalBarEnabled = SETTINGS.goalBarEnabled,
                    goalBarTarget = SETTINGS.goalBarTarget,
                    goalBarColor = SETTINGS.goalBarColor,
                    emoteId = SETTINGS.emoteId,
                    emotePlaying = SETTINGS.emotePlaying and true or false,
                    autoServerHop = SETTINGS.autoServerHop,
                    autoHopSearchSource = SETTINGS.autoHopSearchSource,
                    voiceHopEnabled = SETTINGS.voiceHopEnabled == true,
                    voiceHopChance = SETTINGS.voiceHopChance,
                    pendingServerHopWebhook = {
                        serverId = tostring(server.id),
                        players = playing,
                        maxPlayers = capacity,
                        region = tostring(server.region or "Unknown"),
                        source = tostring(server.source or "Unknown"),
                        range = ("%d-%d"):format(minPlayers, maxPlayers),
                        attempts = math.max(1, serverHopAttemptCount),
                        retries = math.max(0, serverHopAttemptCount - 1),
                        auto = SETTINGS.autoServerHop == true,
                        user = tostring(LocalPlayer and LocalPlayer.Name or "Unknown"),
                        timestamp = os.time(),
                    },
                })
            end)
            local qcore = 'loadstring(game:HttpGet("https://raw.githubusercontent.com/tengeXPLOITS/NEW-REPOS-FOR-PW/main/PW.lua"))()'
            local qcode = qcore
            if ok2 and cfgJson then
                qcode = ("(function() local _json = %q; local ok,cfg = pcall(function() return game:GetService('HttpService'):JSONDecode(_json) end); if ok and type(cfg)=='table' then _G.__PLS_WAIT_CONFIG = cfg end; local f,err = loadstring(game:HttpGet('https://raw.githubusercontent.com/tengeXPLOITS/NEW-REPOS-FOR-PW/main/PW.lua')); if f then pcall(f) else warn(err) end end)()"):format(cfgJson)
            end
            pcall(function() ensureQueuedScript(qcode) end)
            local teleportService = game:GetService("TeleportService")
            local teleportOk, teleportError = pcall(function()
                teleportService:TeleportToPlaceInstance(destinationPlaceId, server.id, LocalPlayer)
            end)
            if teleportOk then
                local kind = searchSource == "voice" and "VC server" or "server"
                SETTINGS.serverHopStatus = ("Found a %d-player %s; joining…"):format(playing, kind)
                return true
            else
                local errorText = tostring(teleportError or "")
                pcall(function() notify("Server Hop", ("Teleport failed; retrying: %s"):format(errorText), 4) end)
                if attemptedVoiceServers then return false end
            end
        end
    end
    return false
end
local activeHopTask = nil
local activeHopStartedAt = nil
local activeHopTimedOut = false
local activeHopTimeoutStatus = nil
local lastTeleportFailureAt = 0
local activeHopMinPlayers, activeHopMaxPlayers = 19, 22
local activeHopSearchSource = nil
local function resolveHopRange(minPlayers, maxPlayers)
    if minPlayers == nil or maxPlayers == nil then
        local savedRange = tostring(SETTINGS.hopRange or "19-22"):lower():gsub("%s+", "")
        if savedRange == "any" or savedRange == "" then
            minPlayers, maxPlayers = 1, 24
        else
            local minText, maxText = savedRange:match("^(%d+)%-(%d+)$")
            if minText and maxText then
                minPlayers, maxPlayers = tonumber(minText), tonumber(maxText)
            else
                local minimum = tonumber(savedRange)
                minPlayers, maxPlayers = minimum, 24
            end
        end
    end
    minPlayers = tonumber(minPlayers)
    maxPlayers = tonumber(maxPlayers)
    if not minPlayers or not maxPlayers then minPlayers, maxPlayers = 19, 22 end
    minPlayers = math.clamp(math.floor(minPlayers), 1, 24)
    maxPlayers = math.clamp(math.floor(maxPlayers), minPlayers, 24)
    return minPlayers, maxPlayers
end

serverHopNow = function(minPlayers, maxPlayers, persistent, searchSource, allowVoiceChance)
    minPlayers, maxPlayers = resolveHopRange(minPlayers, maxPlayers)
    if activeHopTask then
        if searchSource == "voice" and activeHopSearchSource ~= "voice" then
            return nil, "Another server hop is already in progress."
        end
        if activeHopSearchSource == "voice" then
            if not allowVoiceChance and searchSource and searchSource ~= "voice" then
                return nil, "A VC server hop is already in progress."
            end
            return activeHopTask
        end
        activeHopMinPlayers, activeHopMaxPlayers = minPlayers, maxPlayers
        if searchSource == "roblox" or searchSource == "ingame" then
            activeHopSearchSource = searchSource
        end
        return activeHopTask
    end
    activeHopMinPlayers, activeHopMaxPlayers = minPlayers, maxPlayers
    local regularSource
    if searchSource == "roblox" or searchSource == "ingame" then regularSource = searchSource end
    local tryVoiceFirst = allowVoiceChance and regularSource and game.GameId == VOICE_UNIVERSE_ID
        and SETTINGS.voiceHopEnabled == true and ConfigModule.normalizeVoiceHopChance
        and math.random(1, 100) <= ConfigModule.normalizeVoiceHopChance(SETTINGS.voiceHopChance)
    local isVoiceHop = searchSource == "voice" or tryVoiceFirst == true
    activeHopSearchSource = isVoiceHop and "voice" or regularSource
    serverHopAttemptCount = 0
    activeHopStartedAt = activeHopStartedAt or os.clock()
    SETTINGS.serverHopActive = true
    activeHopTask = task.defer(function()
        local attemptedVoiceServers
        local stopMessage
        if isVoiceHop then
            SETTINGS.serverHopCandidatePreview = ""
            SETTINGS.serverHopStatus = "Checking Voice Chat access…"
            local allowed, reason = canHopToVoiceServers()
            if allowed then
                attemptedVoiceServers = {}
            elseif tryVoiceFirst then
                isVoiceHop = false
                activeHopSearchSource = regularSource
            else
                stopMessage = reason
            end
        end
        local cycleAttempt = 0
        while not stopMessage and LocalPlayer and LocalPlayer.Parent do
            if not activeHopTimedOut and os.clock() - activeHopStartedAt >= 120 then
                activeHopTimedOut = true
                activeHopTimeoutStatus = ("Still searching preferred %d–%d player servers"):format(
                    activeHopMinPlayers,
                    activeHopMaxPlayers
                )
                SETTINGS.serverHopStatus = activeHopTimeoutStatus
            end
            cycleAttempt = (cycleAttempt % 5) + 1
            local targetMin, targetMax = activeHopMinPlayers, activeHopMaxPlayers
            if not activeHopTimedOut then
                if isVoiceHop then
                    SETTINGS.serverHopStatus = ("Searching VC servers %d/3 · target %d–%d players"):format(cycleAttempt, targetMin, targetMax)
                else
                    SETTINGS.serverHopStatus = ("Searching for servers %d/5 · target %d–%d players"):format(cycleAttempt, targetMin, targetMax)
                end
            end
            local failureMarker = lastTeleportFailureAt
            local searchJobId = tostring(game.JobId)
            local searchCallOk, found = pcall(serverSearchAttempt, targetMin, targetMax, activeHopSearchSource, attemptedVoiceServers)
            if searchCallOk and found then
                local waitStarted = os.clock()
                while LocalPlayer and LocalPlayer.Parent
                    and tostring(game.JobId) == searchJobId
                    and os.clock() - waitStarted < 20
                    and lastTeleportFailureAt <= failureMarker do
                    task.wait(0.2)
                end
                if not LocalPlayer or not LocalPlayer.Parent then break end
                if tostring(game.JobId) ~= searchJobId then
                    activeHopTask = nil
                    activeHopStartedAt = nil
                    activeHopTimedOut = false
                    activeHopTimeoutStatus = nil
                    activeHopSearchSource = nil
                    SETTINGS.serverHopActive = false
                    return
                end
                if lastTeleportFailureAt > failureMarker then
                    SETTINGS.serverHopStatus = "Teleport failed; retrying..."
                else
                    SETTINGS.serverHopStatus = "Teleport did not complete; retrying..."
                end
                task.wait(0.2)
            end
            if not searchCallOk then
                warn("[PLS WAIT] Server search failed:", found)
            end
            if isVoiceHop then
                if cycleAttempt >= 3 then
                    if tryVoiceFirst then
                        isVoiceHop = false
                        activeHopSearchSource = regularSource
                        attemptedVoiceServers = nil
                        cycleAttempt = 0
                        SETTINGS.serverHopStatus = "Couldn't join a VC server. Trying your regular search…"
                        task.wait(1)
                    else
                        stopMessage = ("Couldn't join a VC server with %d–%d players."):format(targetMin, targetMax)
                    end
                else
                    task.wait(1)
                end
            elseif cycleAttempt == 5 then
                if not activeHopTimedOut then
                    SETTINGS.serverHopStatus = "Retrying..."
                end
                task.wait(0.6)
            else
                task.wait(0.2)
            end
        end
        if stopMessage then
            SETTINGS.serverHopStatus = stopMessage
            task.wait(3)
        end
        activeHopTask = nil
        activeHopStartedAt = nil
        activeHopTimedOut = false
        activeHopTimeoutStatus = nil
        activeHopSearchSource = nil
        SETTINGS.serverHopActive = false
    end)
    return activeHopTask
end

local function onTeleportInitFailed(player, result, message, placeId)
    local targetPlace = getHopDestination(activeHopSearchSource)
    if (player and player ~= LocalPlayer) or (placeId and tonumber(placeId) ~= targetPlace) then return end
    lastTeleportFailureAt = os.clock()
    SETTINGS.serverHopStatus = "Teleport failed; retrying..."
    warn("[PLS WAIT] Teleport failed; the active hop loop will retry:", result, message)
end

local function hookPlayer(player)
    if tryHookPlayerStat(player) then return end
    -- listen for leaderstats being added to this player
    donationConns["child_"..tostring(player.UserId)] = player.ChildAdded:Connect(function(child)
        if donationEnabled and child.Name == "leaderstats" then
            task.wait(0.05)
            tryHookPlayerStat(player)
        end
    end)
end

local donationJumpJobs = {}
local donationJumpWorkerRunning = false
local jumpPowerHumanoid = nil
local jumpPowerBase = 0
local jumpPowerBonus = 0
SETTINGS.donationJumpActive = false

local function clearDonationJumps()
    table.clear(donationJumpJobs)
    SETTINGS.donationJumpActive = false
end

local function announceDonationJumps(message)
    task.spawn(function()
        local sent, sendError = sendChatMessage(message)
        if not sent then
            warn("[PLS WAIT] Could not send donation jump update:", sendError)
        end
    end)
end

local function queueDonationJumps(amount)
    local jumps = math.floor(tonumber(amount) or 0)
    if not SETTINGS.jumpOnDonation or jumps <= 0 then return end
    table.insert(donationJumpJobs, {total = jumps, completed = 0})
    SETTINGS.donationJumpActive = true
    if donationJumpWorkerRunning then return end
    donationJumpWorkerRunning = true
    task.spawn(function()
        while SETTINGS.jumpOnDonation and donationEnabled and #donationJumpJobs > 0 do
            local job = donationJumpJobs[1]
            local character = LocalPlayer.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            if humanoid and humanoid.Health > 0 and not humanoid.Sit
                and humanoid.FloorMaterial ~= Enum.Material.Air then
                if jumpPowerHumanoid ~= humanoid then
                    jumpPowerHumanoid = humanoid
                    local gravity = math.max(Workspace.Gravity, 1)
                    jumpPowerBase = humanoid.UseJumpPower and humanoid.JumpPower
                        or math.sqrt(2 * gravity * math.max(humanoid.JumpHeight, 0))
                    jumpPowerBase = math.max(jumpPowerBase, 1)
                    jumpPowerBonus = 0
                end
                local nextBonus = jumpPowerBonus + 1
                local targetPower = math.min(jumpPowerBase + nextBonus, 1000)
                local previousPower = humanoid.JumpPower
                local previousHeight = humanoid.JumpHeight
                local jumped, jumpError = pcall(function()
                    humanoid.JumpPower = targetPower
                    humanoid.JumpHeight = (targetPower * targetPower) / (2 * math.max(Workspace.Gravity, 1))
                    humanoid.Jump = true
                    humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
                end)
                if jumped then
                    jumpPowerBonus = nextBonus
                    task.wait()
                    local root = humanoid.RootPart or character:FindFirstChild("HumanoidRootPart")
                    if root and root:IsA("BasePart") then
                        pcall(function()
                            local velocity = root.AssemblyLinearVelocity
                            local extraVelocity = math.max(0, targetPower - jumpPowerBase)
                            root.AssemblyLinearVelocity = Vector3.new(
                                velocity.X, math.max(velocity.Y + extraVelocity, targetPower), velocity.Z
                            )
                            humanoid.JumpPower = targetPower
                            humanoid.JumpHeight = (targetPower * targetPower) / (2 * math.max(Workspace.Gravity, 1))
                        end)
                    end
                    if SETTINGS.jumpOnDonation and donationJumpJobs[1] == job then
                        job.completed = job.completed + 1
                        if job.total >= 10 and job.completed == math.floor(job.total / 2) then
                            announceDonationJumps(("That's %d jumps, continuing.."):format(job.completed))
                        end
                        if job.completed >= job.total then
                            table.remove(donationJumpJobs, 1)
                            announceDonationJumps(("There, I jumped %d %s."):format(
                                job.total, job.total == 1 and "time" or "times"
                            ))
                        end
                    end
                    task.wait(0.2)
                    local waitStarted = os.clock()
                    while SETTINGS.jumpOnDonation and humanoid.Parent and humanoid.Health > 0
                        and humanoid.FloorMaterial == Enum.Material.Air
                        and os.clock() - waitStarted < 30 do
                        task.wait(0.1)
                    end
                    task.wait(0.15)
                else
                    pcall(function()
                        humanoid.JumpPower = previousPower
                        humanoid.JumpHeight = previousHeight
                    end)
                    warn("[PLS WAIT] Donation jump failed:", jumpError)
                    task.wait(0.5)
                end
            else
                task.wait(0.2)
            end
        end
        donationJumpWorkerRunning = false
        SETTINGS.donationJumpActive = false
    end)
end

local function startDonationMonitor()
    if donationEnabled then return end
    donationEnabled = true
    -- Only monitor the local player for donations (Raised changes affecting the script user)
    pcall(function() hookPlayer(LocalPlayer) end)
    -- If leaderstats are added later to the local player, try to hook them
    donationConns["local_child"] = LocalPlayer.ChildAdded:Connect(function(child)
        if donationEnabled and child.Name == "leaderstats" then
            task.wait(0.05)
            tryHookPlayerStat(LocalPlayer)
        end
    end)
    donationConns["poll"] = game:GetService("RunService").Heartbeat:Connect(function()
        if not donationEnabled or not currentDonationStat or not currentDonationUid then return end
        local uid = currentDonationUid
        local newv = parseAmount(currentDonationStat.Value)
        local prev = donationTotals[uid] or 0
        if newv ~= prev then
            local delta = newv - prev
            donationTotals[uid] = newv
            if delta > 0 then
                local helicopterSequenceStarted = false
                if applyDonationHelicopter then
                    helicopterSequenceStarted = applyDonationHelicopter(delta) == true
                end
                if applyDonationLap then
                    applyDonationLap(delta)
                end
                queueDonationJumps(delta)
                pcall(function()
                    notify("Donation Debug", ("poll detected stat changed %d -> %d (delta %d)"):format(prev, newv, delta), 4)
                end)
                local donor, donorName, donorId = nil, nil, nil
                if type(resolveDonationDonor) == "function" then
                    donor, donorName, donorId = resolveDonationDonor(nil, nil)
                end
                if not donor then
                    donor = LocalPlayer
                    donorName = (LocalPlayer and LocalPlayer.Name) or "Unknown"
                    donorId = (LocalPlayer and LocalPlayer.UserId) or nil
                end
                local pending = math.floor(delta * 0.6)
                postWebhookEvent("donation", {
                    donorName = donorName,
                    from = donorName,
                    userId = donorId,
                    amount = delta,
                    total = newv,
                    pending = pending,
                    timestamp = os.time(),
                })
                notify("Donation", ("%d received from %s. Pending: %d"):format(delta, donorName, pending), 5)
                sendDonationEmote()
                if not helicopterSequenceStarted then
                    sendThankYouMessage(delta)
                    applyDonationSpin(delta)
                end
            end
        end
    end)
    pcall(function() notify("Donation Debug", "donation monitor started", 4) end)
end

local function stopDonationMonitor()
    donationEnabled = false
    clearDonationJumps()
    for k, conn in pairs(donationConns) do
        pcall(function() conn:Disconnect() end)
        donationConns[k] = nil
    end
    donationTotals = {}
    currentDonationStat = nil
    currentDonationUid = nil
end

-- (previously had a helper to show kick modal on teleport failure; removed as unused)

local function getStandsFolder()
    return Workspace:FindFirstChild("Stands") or Workspace:FindFirstChild("stands")
end

local function isStand(stand)
    if typeof(stand) ~= "Instance" then return false end
    local parent = stand.Parent
    return parent ~= nil and parent.Parent == Workspace and parent.Name:lower() == "stands"
        and (stand:IsA("Model") or stand:IsA("BasePart"))
end

local function getStandPivot(stand)
    if not isStand(stand) then return nil end
    if stand:IsA("Model") and not stand:FindFirstChildWhichIsA("BasePart", true) then return nil end
    local ok, pivot = pcall(stand.GetPivot, stand)
    if ok then return pivot end
    return nil
end

local function tryGetPivotPosition(stand)
    local pivot = getStandPivot(stand)
    return pivot and pivot.Position
end

local function getAttributeValue(obj, names)
    if not obj or not obj.GetAttribute then return nil end
    for _, name in ipairs(names or {}) do
        local val = obj:GetAttribute(name)
        if val ~= nil then
            return val
        end
    end
    if obj.GetAttributes then
        local attrs = obj:GetAttributes()
        local lowered = {}
        for _, name in ipairs(names or {}) do
            lowered[string.lower(name)] = true
        end
        for attrName, attrVal in pairs(attrs) do
            if lowered[string.lower(tostring(attrName))] then
                return attrVal
            end
        end
    end
    return nil
end

local function getStandId(stand)
    if not isStand(stand) then return nil end
    local id = tonumber(getAttributeValue(stand, {"StandId", "Slot"}))
    if id then return id end
    for _, name in ipairs({"StandId", "Slot"}) do
        local value = stand:FindFirstChild(name)
        if value and (value:IsA("IntValue") or value:IsA("NumberValue") or value:IsA("StringValue")) then
            id = tonumber(value.Value)
            if id then return id end
        end
    end
    local name = stand.Name:lower()
    -- Digits in a custom skin name may be unrelated to the server's slot number.
    return tonumber(name:match("^(%d+)$") or name:match("^stand[%s_#%-]*(%d+)$")
        or name:match("^booth[%s_#%-]*(%d+)$"))
end

local function isStandClaimed(stand)
    if not isStand(stand) then return true end
    local ownerObj = stand:FindFirstChild("Wner") or stand:FindFirstChild("Owner")
    if not ownerObj then return false end
    if ownerObj:IsA("ObjectValue") then
        return ownerObj.Value ~= nil
    end
    if ownerObj:IsA("StringValue") then
        return tostring(ownerObj.Value or "") ~= ""
    end
    if ownerObj:IsA("IntValue") or ownerObj:IsA("NumberValue") then
        local ownerId = tonumber(ownerObj.Value)
        return ownerId ~= nil and ownerId ~= 0
    end
    return true
end

local function findStandById(standId)
    local standsFolder = getStandsFolder()
    if not standsFolder then return nil end
    for _, stand in ipairs(standsFolder:GetChildren()) do
        if getStandId(stand) == standId then
            return stand
        end
    end
    return nil
end

local function findClaimPromptForStand(stand)
    if not stand then return nil end
    local standButtons = Workspace:FindFirstChild("StandButtons") or Workspace:FindFirstChild("standbuttons")
    if not standButtons then return nil end

    local targetId = getStandId(stand)
    if not targetId then return nil end

    for _, child in ipairs(standButtons:GetChildren()) do
        if child and tostring(child.Name or ""):lower() == "buttonprompt" then
            local childId = getAttributeValue(child, {"StandId", "standId", "standid"})
            if childId and tonumber(childId) and tonumber(childId) == targetId then
                local prompt = child:FindFirstChild("Claim") or child:FindFirstChildWhichIsA("ProximityPrompt") or child:FindFirstChildOfClass("ProximityPrompt")
                if prompt and prompt:IsA("ProximityPrompt") then
                    return prompt
                end
            end
        end
    end

    for _, child in ipairs(standButtons:GetDescendants()) do
        if child and child:IsA("ProximityPrompt") then
            local parent = child.Parent
            if parent and tostring(parent.Name or ""):lower() == "buttonprompt" then
                local parentId = getAttributeValue(parent, {"StandId", "standId", "standid"})
                if parentId and tonumber(parentId) and tonumber(parentId) == targetId then
                    return child
                end
            end
        end
    end

    return nil
end

local function tryFireClaimPrompt(stand)
    local prompt = findClaimPromptForStand(stand)
    if not prompt then return false end
    local ok = pcall(function()
        if prompt.Enabled ~= nil then
            prompt.Enabled = true
        end
        if prompt.InputHoldBegin then
            prompt:InputHoldBegin()
            task.wait(0.08)
            prompt:InputHoldEnd()
            return true
        end
        if prompt.Trigger then
            prompt:Trigger(LocalPlayer)
            return true
        end
        return false
    end)
    return ok and true or false
end

local function moveCharacterToPosition(pos, mode, lookDir)
    if not pos then return false end
    local targetVec = nil
    if typeof(pos) == "CFrame" then
        targetVec = pos.Position
    elseif typeof(pos) == "Vector3" then
        targetVec = pos
    elseif type(pos) == "table" and pos.Position then
        targetVec = pos.Position
    else
        return false
    end
    local char = LocalPlayer.Character or (LocalPlayer.CharacterAdded and LocalPlayer.CharacterAdded:Wait())
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    mode = mode or "teleport"
    if mode == "teleport" then
        pcall(function()
            local hrp = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
            if hrp then
                local dir = (lookDir and (lookDir.Magnitude > 0 and lookDir.Unit) or nil) or Vector3.new(0,0,1)
                hrp.CFrame = CFrame.new(targetVec + Vector3.new(0,2,0), targetVec + Vector3.new(0,2,0) + dir)
                pcall(function() hrp.AssemblyLinearVelocity = Vector3.new(0,0,0) end)
            end
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
        end)
        return true
    else
        -- Use MoveTo only (walk enforcement)
        local ok, started = pcall(function() return hum:MoveTo(targetVec) end)
        if not ok then return false end
        for i=1,12 do
            task.wait(0.08)
            local curHrp = (LocalPlayer.Character and (LocalPlayer.Character:FindFirstChild("HumanoidRootPart") or LocalPlayer.Character:FindFirstChild("Torso")))
            if curHrp and (curHrp.Position - targetVec).Magnitude <= 3 then
                -- ensure facing direction after walking
                if lookDir and lookDir.Magnitude > 0 then
                    pcall(function()
                        curHrp.CFrame = CFrame.new(curHrp.Position, curHrp.Position + lookDir.Unit)
                    end)
                end
                return true
            end
        end
        return false
    end
end

-- Compute a reliable center and principal axis for a stand using its BasePart children
local function getStandCenterAndPrincipalAxis(stand)
    if not stand then return nil, nil end
    local pts = {}
    for _, v in ipairs(stand:GetDescendants()) do
        if v:IsA("BasePart") then
            pts[#pts+1] = v.Position
        end
    end
    if #pts == 0 then return nil, nil end
    local n = #pts
    local mean = Vector3.new(0,0,0)
    for _, p in ipairs(pts) do mean = mean + p end
    mean = mean / n
    -- covariance matrix (3x3)
    local c11,c12,c13,c21,c22,c23,c31,c32,c33 = 0,0,0,0,0,0,0,0,0
    for _, p in ipairs(pts) do
        local d = p - mean
        c11 = c11 + d.X * d.X
        c12 = c12 + d.X * d.Y
        c13 = c13 + d.X * d.Z
        c21 = c21 + d.Y * d.X
        c22 = c22 + d.Y * d.Y
        c23 = c23 + d.Y * d.Z
        c31 = c31 + d.Z * d.X
        c32 = c32 + d.Z * d.Y
        c33 = c33 + d.Z * d.Z
    end
    -- power iteration to approximate principal eigenvector
    local v = Vector3.new(1,0,0)
    for i=1,10 do
        local x = c11 * v.X + c12 * v.Y + c13 * v.Z
        local y = c21 * v.X + c22 * v.Y + c23 * v.Z
        local z = c31 * v.X + c32 * v.Y + c33 * v.Z
        local nv = Vector3.new(x,y,z)
        if nv.Magnitude <= 1e-6 then break end
        v = nv.Unit
    end
    return mean, v
end

-- Compute a placement position in front of a stand and an away direction to face
local function computeStandPlacement(stand, playerPos, distanceAway)
    if not isStand(stand) then return nil, nil end
    distanceAway = tonumber(distanceAway) or 4.5
    local standCFrame = getStandPivot(stand)
    local pivot, frontDir
    if standCFrame then
        pivot, frontDir = standCFrame.Position, standCFrame.LookVector
    else
        pivot, frontDir = getStandCenterAndPrincipalAxis(stand)
    end
    if not pivot then return nil, nil end
    if not frontDir then
        if playerPos then
            frontDir = Vector3.new(playerPos.X - pivot.X, 0, playerPos.Z - pivot.Z)
        end
        if not frontDir or frontDir.Magnitude <= 1e-6 then
            frontDir = Vector3.new(0,0,-1)
        end
    end
    frontDir = Vector3.new(frontDir.X, 0, frontDir.Z)
    if frontDir.Magnitude <= 1e-6 then frontDir = Vector3.new(0,0,-1) end
    frontDir = frontDir.Unit
    local basePos = pivot - frontDir * (distanceAway + 1.0) + Vector3.new(0,2,0)
    local awayDir = (basePos - pivot)
    if awayDir.Magnitude <= 1e-6 then awayDir = frontDir end

    local positionPreference = tostring(SETTINGS.boothPositionPreference or "front"):lower()
    if positionPreference == "left" or positionPreference == "right" then
        local rightDir = standCFrame and Vector3.new(standCFrame.RightVector.X, 0, standCFrame.RightVector.Z)
            or Vector3.new(-frontDir.Z, 0, frontDir.X)
        if rightDir.Magnitude <= 1e-6 then rightDir = Vector3.new(-frontDir.Z, 0, frontDir.X) end
        rightDir = rightDir.Unit
        local sideSign = positionPreference == "left" and -1 or 1
        basePos = pivot + rightDir * sideSign * 6 + Vector3.new(0, 2, 0)

        local forwardDir = Vector3.new(awayDir.X, 0, awayDir.Z)
        if forwardDir.Magnitude <= 1e-6 then forwardDir = -frontDir end
        forwardDir = forwardDir.Unit
        local towardBooth = Vector3.new(pivot.X - basePos.X, 0, pivot.Z - basePos.Z)
        local towardBoothSide = towardBooth - forwardDir * towardBooth:Dot(forwardDir)
        if towardBoothSide.Magnitude > 1e-6 then
            awayDir = (forwardDir + towardBoothSide.Unit * 0.22).Unit
        else
            awayDir = forwardDir
        end
    end
    return basePos, awayDir.Unit
end

local function standOwnedByLocalPlayer(stand)
    if not isStand(stand) then return false end
    local ownerObj = stand:FindFirstChild("Wner") or stand:FindFirstChild("Owner")
    if not ownerObj then return false end
    if ownerObj:IsA("ObjectValue") then
        local ownerValue = ownerObj.Value
        if ownerValue == LocalPlayer then return true end
        if ownerValue and typeof(ownerValue) == "Instance" then
            return tostring(ownerValue.Name) == tostring(LocalPlayer.Name)
        end
        return false
    end
    if ownerObj:IsA("StringValue") then
        local ownerName = tostring(ownerObj.Value or "")
        return ownerName ~= "" and string.lower(ownerName) == string.lower(tostring(LocalPlayer.Name or ""))
    end
    if ownerObj:IsA("IntValue") or ownerObj:IsA("NumberValue") then
        return tonumber(ownerObj.Value) == tonumber(LocalPlayer.UserId)
    end
    return false
end

local function findOwnedStand(standsFolder)
    for _, stand in ipairs(standsFolder:GetChildren()) do
        if standOwnedByLocalPlayer(stand) then
            return stand
        end
    end
    return nil
end

local function performDonationSpin()
    local char = LocalPlayer.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
    if not hrp then return false end
    task.spawn(function()
        local steps = 14
        local origin = hrp.Position
        for i = 1, steps do
            local angle = (i / steps) * math.pi * 2
            pcall(function()
                local look = Vector3.new(math.cos(angle), 0, math.sin(angle))
                hrp.CFrame = CFrame.new(origin, origin + look)
                if hrp.AssemblyLinearVelocity then
                    hrp.AssemblyLinearVelocity = Vector3.new(0,0,0)
                end
            end)
            task.wait(0.06)
        end
    end)
    return true
end

-- Global simple range parser used outside UI
local function parseRangeGlobal(str)
    if not str or type(str) ~= "string" then return nil end
    local normalized = str:lower():gsub("%s+", "")
    if normalized == "any" or normalized == "" then return 1, 24 end
    -- A single value is the minimum preferred population; ranges set both bounds.
    local a,b = str:match("%s*(%d+)%s*%-%s*(%d+)%s*")
    if a and b then
        local mn = tonumber(a)
        local mx = tonumber(b)
        if not mn or not mx then return nil end
        if mn < 1 or mx > 24 then return nil end
        if mx < mn then return nil end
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

local claimLock = false
local function claimEmptyStands()
    if claimLock then return false end
    claimLock = true
    local function _run()
    local standsFolder = getStandsFolder() or Workspace:WaitForChild("Stands", 5) or getStandsFolder()
    if not standsFolder then
        notify("Booth Claim", "No Stands folder found.", 4)
        return false
    end
    if findOwnedStand(standsFolder) then return true end

    local remote = ReplicatedStorage:FindFirstChild("ClaimStand") or ReplicatedStorage:WaitForChild("ClaimStand", 5)
    if not remote then
        notify("Booth Claim", "ClaimStand remote not found.", 4)
        return false
    end

    local standsList = standsFolder:GetChildren()

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local playerPos = hrp and hrp.Position

    local candidates = {}
    for _, stand in ipairs(standsList) do
        if stand.Parent == standsFolder and isStand(stand) then
            local slot = getStandId(stand)
            local ownerEmpty = not isStandClaimed(stand)
            if slot and ownerEmpty then
                local pivot = tryGetPivotPosition(stand)
                if pivot then
                    candidates[#candidates+1] = { stand = stand, pivot = pivot, slot = slot }
                end
            end
        end
    end

    if #candidates == 0 then
        notify("Booth Claim", "No empty stands available.", 4)
        return false
    end

    if playerPos then
        table.sort(candidates, function(a, b)
            return (a.pivot - playerPos).Magnitude < (b.pivot - playerPos).Magnitude
        end)
    end

    local function isAvailable(target)
        return target.stand.Parent == standsFolder
            and getStandId(target.stand) == target.slot
            and not isStandClaimed(target.stand)
    end

    local function isOwnedByLocalPlayer(target)
        local deadline = os.clock() + 2
        repeat
            if not isStand(target.stand) then
                -- Claiming can replace the default model with the player's booth skin.
                local currentFolder = getStandsFolder()
                local replacement = currentFolder and findOwnedStand(currentFolder)
                if replacement then
                    target.stand = replacement
                    return true
                end
                target.stand = findStandById(target.slot) or target.stand
            end
            if standOwnedByLocalPlayer(target.stand) then
                return true
            end
            if isStand(target.stand) and isStandClaimed(target.stand) then
                return false
            end
            task.wait(0.1)
        until os.clock() >= deadline
        return standOwnedByLocalPlayer(target.stand)
    end

    local initialCFrame = hrp and hrp.CFrame
    for _, target in ipairs(candidates) do
        local slot = target.slot
        if isAvailable(target) then
            local distanceAway = 4.5
            local basePos, awayDir = computeStandPlacement(target.stand, playerPos, distanceAway)
            local safePos = basePos or (target.pivot + Vector3.new(0, 2, 0))
            local dir = awayDir or Vector3.new(0, 0, -1)
            notify("Booth Claim", ("Claiming booth %d now"):format(slot), 3)
            moveCharacterToPosition(safePos, "teleport", dir)
            task.wait(0.25)

            -- The replicated owner can change after candidate selection or while moving.
            if isAvailable(target) then
                local promptOk, promptError = pcall(tryFireClaimPrompt, target.stand)
                if not promptOk then
                    warn("[PLS WAIT] Could not trigger stand claim prompt:", promptError)
                end

                local claimOk, claimResult = true, true
                if not standOwnedByLocalPlayer(target.stand) and isAvailable(target) then
                    claimOk, claimResult = pcall(function()
                        return remote:InvokeServer(slot)
                    end)
                end

                if claimOk and isOwnedByLocalPlayer(target) then

                    local finalPos, finalDir = computeStandPlacement(target.stand, playerPos, distanceAway)
                    if finalPos and finalDir then
                        moveCharacterToPosition(finalPos, "teleport", finalDir)
                    end
                    notify("Booth Claim", "Stand ownership verified.", 3)
                    return true
                end

                if not claimOk then
                    warn(("[PLS WAIT] ClaimStand failed for slot %d: %s"):format(slot, tostring(claimResult)))
                end
            end
        end
    end

    if initialCFrame and LocalPlayer.Character then
        local currentRoot = LocalPlayer.Character:FindFirstChild("HumanoidRootPart") or LocalPlayer.Character:FindFirstChild("Torso")
        if currentRoot then
            currentRoot.CFrame = initialCFrame
        end
    end
    notify("Booth Claim", "Could not confirm an available stand; no booth was claimed.", 4)
    return false
    end
    local ok, res = pcall(_run)
    claimLock = false
    if ok then return res end
    warn("[PLS WAIT] Booth claim flow failed:", res)
    return false
end

local function claimBooth()
    local ok, res = pcall(claimEmptyStands)
    return ok, res
end

SpinFeature = SpinModule.create({
        LocalPlayer = LocalPlayer,
        Workspace = Workspace,
        settings = SETTINGS,
        sendChatMessage = sendChatMessage,
        sendDonationThankYou = function(amount)
            sendThankYouMessage(amount, true)
        end,
        isStandOwned = standOwnedByLocalPlayer,
        getStandPosition = tryGetPivotPosition,
        computeStandPlacement = computeStandPlacement,
        moveCharacterToPosition = moveCharacterToPosition,
        notify = notify,
})
applyDonationSpin = SpinFeature.applyDonationSpin
if type(applyDonationSpin) ~= "function" or type(SpinFeature.ensureSpinPart) ~= "function"
    or type(SpinFeature.startBoothReturnMonitor) ~= "function"
    or type(SpinFeature.applyDonationHelicopter) ~= "function"
    or type(SpinFeature.applyDonationLap) ~= "function"
    or type(SpinFeature.getActivityStatus) ~= "function"
    or type(SpinFeature.setHelicopterEnabled) ~= "function"
    or type(SpinFeature.ensureHelicopter) ~= "function" then
    error("Spin module is missing required feature methods.")
end
applyDonationHelicopter = SpinFeature.applyDonationHelicopter
applyDonationLap = SpinFeature.applyDonationLap

local ui = UIModule.create({
        LocalPlayer = LocalPlayer,
        playerGui = playerGui,
        Players = Players,
        ReplicatedStorage = ReplicatedStorage,
        HttpService = HttpService,
        httpRequest = httprequest,
        UserInputService = UserInputService,
        settings = SETTINGS,
        ConfigModule = ConfigModule,
        SpinFeature = SpinFeature,
        defaultBoothText = DEFAULT_BOOTH_TEXT,
        notify = notify,
        parseAmount = parseAmount,
        parseRangeGlobal = parseRangeGlobal,
        claimBooth = claimBooth,
        getCurrentDonationStat = function() return currentDonationStat end,
        disableAntiAfk = disableAntiAfk,
        enableAntiAfk = enableAntiAfk,
        ensureQueuedScript = ensureQueuedScript,
        postWebhookEvent = postWebhookEvent,
        resolveDonationDonor = resolveDonationDonor,
        sendPlainWebhook = sendPlainWebhook,
        serverHopNow = serverHopNow,
        supportsVoiceHop = game.GameId == VOICE_UNIVERSE_ID,
        serverSearchAttempt = serverSearchAttempt,
        resetServerHopAttemptCount = function() serverHopAttemptCount = 0 end,
        simulateTouchTapPulse = simulateTouchTapPulse,
        startDonationMonitor = startDonationMonitor,
        stopDonationMonitor = stopDonationMonitor,
        clearDonationJumps = clearDonationJumps,
        ServerHopUIModule = ServerHopUIModule,
        WebhookUIModule = WebhookUIModule,
})
assert(ui and ui.Parent == playerGui and ui.Enabled, "PW UI did not open")
local playerAddedConnection = Players.PlayerAdded:Connect(onPlayerAdded)
local teleportFailedConnection = TeleportService.TeleportInitFailed:Connect(onTeleportInitFailed)
ui.Destroying:Connect(function()
    playerAddedConnection:Disconnect()
    teleportFailedConnection:Disconnect()
end)
task.delay(2, function()
    if ui.Parent then hopIfStaffPresent() end
end)
end

local function launchPW()
    if RuntimeEnv.PLS_WAIT_BOOT_LOCK and RuntimeEnv.PLS_WAIT_BOOT_LOCK.loading then
        warn("[PLS WAIT] Startup is already in progress.")
        return
    end

    RuntimeEnv.PLS_WAIT_BOOT_LOCK = {loading = true}
    local playerGui, finishLoading
    local ok, startupMessage = pcall(function()
        local deadline = os.clock() + 30
        while not Players.LocalPlayer and os.clock() < deadline do task.wait(0.1) end
        local player = assert(Players.LocalPlayer, "LocalPlayer is not available")
        playerGui = assert(player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 15),
            "PlayerGui is not available")
        local existing = playerGui:FindFirstChild("PlsWaitUI")
        if existing then
            -- An older module could leave its window open after startup failed.
            if existing.Enabled and not existing:FindFirstChild("PlsWaitToggle") then return end
            existing:Destroy()
        end
        local setLoadingStatus
        setLoadingStatus, finishLoading = createLoadingScreen(playerGui)
        return startPW(player, playerGui, setLoadingStatus)
    end)

    if not ok then
        warn("[PLS WAIT] Could not start:", startupMessage)
        local partialUI = finishLoading and playerGui:FindFirstChild("PlsWaitUI")
        if partialUI then partialUI:Destroy() end
        startupMessage = "PW couldn't load. Run it again."
    end
    RuntimeEnv.PLS_WAIT_BOOT_LOCK = nil
    if finishLoading then finishLoading(startupMessage) end
end

launchPW()
