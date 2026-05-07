-- [[ CONFIGURATION ]] --
local TargetPlaceID = "129954712878723"
local DefaultInterval = 10
local MinFillRatio = 0.5
local SaveFile = "serverhop_timer.txt" -- saved in your executor's workspace folder

-- [[ LOAD SAVED TIMER ]] --
local function loadTimer()
    local ok, result = pcall(readfile, SaveFile)
    if ok and result and tonumber(result) then
        return tonumber(result)
    end
    return DefaultInterval
end

local function saveTimer(value)
    pcall(writefile, SaveFile, tostring(value))
end

-- [[ UI SETUP ]] --
local player = game:GetService("Players").LocalPlayer
local pgui = player:WaitForChild("PlayerGui")

if pgui:FindFirstChild("FixHopUI") then pgui.FixHopUI:Destroy() end

local sg = Instance.new("ScreenGui", pgui)
sg.Name = "FixHopUI"
sg.ResetOnSpawn = false

local frame = Instance.new("Frame", sg)
frame.Size = UDim2.new(0, 220, 0, 170)
frame.Position = UDim2.new(0.5, -110, 0.3, 0)
frame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true

local title = Instance.new("TextLabel", frame)
title.Size = UDim2.new(1, 0, 0, 30)
title.Text = "Server Hopper (Fixed)"
title.TextColor3 = Color3.new(1, 1, 1)
title.BackgroundColor3 = Color3.fromRGB(50, 50, 50)

local statusLabel = Instance.new("TextLabel", frame)
statusLabel.Size = UDim2.new(1, 0, 0, 50)
statusLabel.Position = UDim2.new(0, 0, 0, 35)
statusLabel.Text = "Ready"
statusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
statusLabel.TextWrapped = true
statusLabel.BackgroundTransparency = 1

local savedTimer = loadTimer()

local box = Instance.new("TextBox", frame)
box.Size = UDim2.new(0.8, 0, 0, 30)
box.Position = UDim2.new(0.1, 0, 0, 90)
box.Text = tostring(savedTimer) -- loads last used value
box.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
box.TextColor3 = Color3.new(1, 1, 1)

-- save whenever user changes the value
box.FocusLost:Connect(function()
    local val = tonumber(box.Text)
    if val and val > 0 then
        saveTimer(val)
    end
end)

local btn = Instance.new("TextButton", frame)
btn.Size = UDim2.new(0.8, 0, 0, 35)
btn.Position = UDim2.new(0.1, 0, 0, 125)
btn.Text = "STOP" -- starts as STOP since we auto-start
btn.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
btn.TextColor3 = Color3.new(1, 1, 1)

-- [[ TELEPORT LOGIC ]] --
local isHopping = true -- auto-start on execute
local timer = savedTimer
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local PROXIES = {
    "https://games.roblox.com/v1/games/PLACEID/servers/Public?sortOrder=Desc&limit=100",
    "https://games.roproxy.com/v1/games/PLACEID/servers/Public?sortOrder=Desc&limit=100",
    "https://roblox.com/games/PLACEID/servers/Public?sortOrder=Desc&limit=100",
}

local function httpGet(url)
    if syn and syn.request then
        return syn.request({ Url = url, Method = "GET" }).Body
    elseif request then
        return request({ Url = url, Method = "GET" }).Body
    elseif http and http.request then
        return http.request({ Url = url, Method = "GET" }).Body
    elseif http_request then
        return http_request({ Url = url, Method = "GET" }).Body
    else
        return game:HttpGet(url)
    end
end

local function fetchRandomServer()
    local lastErr = "No proxies worked"

    for _, proxyTemplate in ipairs(PROXIES) do
        local url = proxyTemplate:gsub("PLACEID", TargetPlaceID)
        statusLabel.Text = "Trying proxy..."

        local success, response = pcall(httpGet, url)

        if not success or not response or response:sub(1, 1) == "<" then
            lastErr = "Proxy down or blocked"
            continue
        end

        local decodeSuccess, data = pcall(function()
            return HttpService:JSONDecode(response)
        end)

        if not decodeSuccess or not data or not data.data or #data.data == 0 then
            lastErr = "No server data"
            continue
        end

        local possibleServers = {}
        local fallbackServers = {}

        for _, server in pairs(data.data) do
            if server.playing < server.maxPlayers and server.id ~= game.JobId then
                local fillRatio = server.playing / server.maxPlayers
                if fillRatio >= MinFillRatio then
                    table.insert(possibleServers, server.id)
                elseif server.playing >= 1 then
                    table.insert(fallbackServers, server.id)
                end
            end
        end

        local pool = #possibleServers > 0 and possibleServers or fallbackServers

        if #pool > 0 then
            return pool[math.random(1, #pool)], nil
        else
            lastErr = "All servers full or empty"
        end
    end

    return nil, lastErr
end

local function doTeleport()
    statusLabel.Text = "Searching for server..."
    local jobId, err = fetchRandomServer()

    if jobId then
        statusLabel.Text = "Joining: " .. jobId:sub(1, 8) .. "..."
        task.wait(0.5)
        local tpSuccess = pcall(function()
            TeleportService:TeleportToPlaceInstance(tonumber(TargetPlaceID), jobId, player)
        end)
        if not tpSuccess then
            statusLabel.Text = "Trying TeleportAsync..."
            task.wait(1)
            pcall(function()
                TeleportService:TeleportAsync(tonumber(TargetPlaceID), {player})
            end)
        end
    else
        statusLabel.Text = "Failed: " .. (err or "Unknown") .. " | Retrying..."
    end
end

btn.MouseButton1Click:Connect(function()
    isHopping = not isHopping
    if isHopping then
        btn.Text = "STOP"
        btn.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
        timer = tonumber(box.Text) or savedTimer
    else
        btn.Text = "START HOPPING"
        btn.BackgroundColor3 = Color3.fromRGB(0, 150, 80)
        statusLabel.Text = "Stopped"
    end
end)

task.spawn(function()
    while true do
        if isHopping then
            if timer <= 0 then
                doTeleport()
                timer = tonumber(box.Text) or savedTimer
            else
                statusLabel.Text = "Next hop in: " .. timer .. "s"
                timer = timer - 1
            end
        end
        task.wait(1)
    end
end)