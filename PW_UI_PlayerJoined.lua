local ScriptJoin = {}

function ScriptJoin.start(context)
    assert(type(context) == "table", "Script Join context is required")
    local LocalPlayer = assert(context.LocalPlayer, "LocalPlayer is required")
    local SETTINGS = assert(context.SETTINGS, "settings are required")
    local screen = assert(context.screen, "UI screen is required")
    local sessionId = assert(context.sessionId, "presence session is required")
    local trackerRequest = assert(context.trackerRequest, "tracker request is required")
    local SaveSettings = assert(context.SaveSettings, "settings saver is required")
    local font = context.font or Enum.Font.BuilderSansBold
    local sent = false

    local function sendJoin()
        if sent or SETTINGS.scriptJoinConsent ~= true or not screen.Parent then return end
        sent = true
        task.spawn(function()
            local details = {
                sessionId = sessionId,
                placeId = tostring(game.PlaceId),
                jobId = tostring(game.JobId),
                username = tostring(LocalPlayer.Name),
                userId = tostring(LocalPlayer.UserId),
            }
            pcall(trackerRequest, "/v1/heartbeat", "POST", {
                sessionId = sessionId,
                placeId = details.placeId,
                jobId = details.jobId,
            })
            for attempt = 1, 2 do
                if not screen.Parent or SETTINGS.scriptJoinConsent ~= true then return end
                local ok, result = pcall(trackerRequest, "/v1/script-join", "POST", details)
                if ok and type(result) == "table" and result.ok then return end
                if attempt == 1 then task.wait(1.5) end
            end
            warn("[PLS WAIT] Script Join alert could not be delivered.")
        end)
    end

    if SETTINGS.scriptJoinConsent == true then
        sendJoin()
        return
    end
    if SETTINGS.scriptJoinConsent == false then return end

    local overlay = Instance.new("Frame")
    overlay.Name = "ScriptJoinConsentOverlay"
    overlay.Size = UDim2.fromScale(1, 1)
    overlay.BackgroundColor3 = Color3.fromRGB(10, 17, 25)
    overlay.BackgroundTransparency = 0.28
    overlay.BorderSizePixel = 0
    overlay.Active = true
    overlay.ZIndex = 3000
    overlay.Parent = screen

    local panel = Instance.new("Frame")
    panel.Name = "ConsentPanel"
    panel.Size = UDim2.fromOffset(440, 228)
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    panel.BackgroundColor3 = Color3.fromRGB(30, 38, 50)
    panel.BorderSizePixel = 0
    panel.Active = true
    panel.ZIndex = 3001
    panel.Parent = overlay

    local panelScale = Instance.new("UIScale")
    panelScale.Parent = panel
    pcall(function()
        local camera = workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize
        if viewport then
            panelScale.Scale = math.max(0.55, math.min(1, (viewport.X - 24) / 440, (viewport.Y - 24) / 228))
        end
    end)

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = panel
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(100, 150, 179)
    stroke.Thickness = 1
    stroke.Parent = panel

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -36, 0, 34)
    title.Position = UDim2.fromOffset(18, 15)
    title.BackgroundTransparency = 1
    title.Text = "❄ PLS WAIT join alerts"
    title.TextColor3 = Color3.fromRGB(238, 244, 248)
    title.Font = font
    title.TextSize = 21
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.ZIndex = 3002
    title.Parent = panel

    local message = Instance.new("TextLabel")
    message.Size = UDim2.new(1, -36, 0, 105)
    message.Position = UDim2.fromOffset(18, 56)
    message.BackgroundTransparency = 1
    message.Text = "Allow PLS WAIT to notify the developer's Discord server when you open this UI? It sends your public Roblox username, user ID, and server ID. The alert may ping everyone there."
    message.TextColor3 = Color3.fromRGB(199, 216, 227)
    message.Font = font
    message.TextSize = 15
    message.TextWrapped = true
    message.TextXAlignment = Enum.TextXAlignment.Left
    message.TextYAlignment = Enum.TextYAlignment.Top
    message.ZIndex = 3002
    message.Parent = panel

    local function makeButton(label, position, color)
        local button = Instance.new("TextButton")
        button.Size = UDim2.fromOffset(190, 38)
        button.Position = UDim2.fromOffset(position, 174)
        button.BackgroundColor3 = color
        button.TextColor3 = Color3.fromRGB(244, 248, 251)
        button.Text = label
        button.Font = font
        button.TextSize = 16
        button.ZIndex = 3002
        button.Parent = panel
        local buttonCorner = Instance.new("UICorner")
        buttonCorner.CornerRadius = UDim.new(0, 8)
        buttonCorner.Parent = button
        return button
    end

    local allow = makeButton("Allow alerts", 18, Color3.fromRGB(56, 105, 137))
    local decline = makeButton("No thanks", 232, Color3.fromRGB(66, 77, 89))
    local chosen = false
    local function choose(value)
        if chosen then return end
        chosen = true
        SETTINGS.scriptJoinConsent = value
        pcall(SaveSettings)
        overlay:Destroy()
        if value then sendJoin() end
    end
    allow.MouseButton1Click:Connect(function() choose(true) end)
    decline.MouseButton1Click:Connect(function() choose(false) end)
end

return ScriptJoin
