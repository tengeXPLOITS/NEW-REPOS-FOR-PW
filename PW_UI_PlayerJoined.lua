local ServerJoin = {}

function ServerJoin.start(context)
    assert(type(context) == "table", "Server Join context is required")
    local Players = assert(context.Players, "Players is required")
    local LocalPlayer = assert(context.LocalPlayer, "LocalPlayer is required")
    local SETTINGS = assert(context.SETTINGS, "settings are required")
    local screen = assert(context.screen, "UI screen is required")
    local sessionId = assert(context.sessionId, "presence session is required")
    local trackerRequest = assert(context.trackerRequest, "tracker request is required")

    local connection = Players.PlayerAdded:Connect(function(player)
        if player == LocalPlayer or SETTINGS.serverJoinAlerts ~= true then return end
        local details = {
            sessionId = sessionId,
            placeId = tostring(game.PlaceId),
            jobId = tostring(game.JobId),
            username = tostring(player.Name),
            userId = tostring(player.UserId),
        }
        task.spawn(function()
            -- Ensure this client has a live session before reporting a new player.
            trackerRequest("/v1/heartbeat", "POST", {
                sessionId = sessionId,
                placeId = details.placeId,
                jobId = details.jobId,
            })
            for attempt = 1, 2 do
                if not screen.Parent or SETTINGS.serverJoinAlerts ~= true then return end
                local ok, result = pcall(trackerRequest, "/v1/server-join", "POST", details)
                if ok and type(result) == "table" and result.ok then return end
                if attempt == 1 then task.wait(1.5) end
            end
            warn("[PLS WAIT] Server Join alert could not be delivered.")
        end)
    end)
    screen.Destroying:Connect(function() connection:Disconnect() end)
    return connection
end

return ServerJoin
