-- Kestrel Autopilot Loader
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/krampusexploits-code/BuildAnAI/main/loader.luau"))()

local base = "https://raw.githubusercontent.com/krampusexploits-code/BuildAnAI/main/"

local files = {
    "bootstrap.luau",
    "placement.luau",
    "reach.luau",
    "repair.luau",
    "upgrade.luau",
    "progress.luau",
    "adaptive.luau",
    "power.luau",
    "graph.luau",
    "controller.luau",
    "sites.luau",
    "network.luau",
    "retirement.luau",
    "maintenance.luau",
    "antiafk.luau",
    "resilience.luau",
    "telemetry.luau",
    "responsiveness.luau",
}

task.spawn(function()
    local function log(...)
        print("[Kestrel]", ...)
    end

    local function waitForGame()
        local Players = game:GetService("Players")
        local LP = Players.LocalPlayer
        while not LP do
            task.wait(0.1)
            LP = Players.LocalPlayer
        end

        local playerScripts = LP:WaitForChild("PlayerScripts", 60)
        local client = playerScripts:WaitForChild("Client", 30)
        local stateManager = client:WaitForChild("StateManager", 30)

        local RS = game:GetService("ReplicatedStorage")
        RS:WaitForChild("Shared", 30)
        RS:WaitForChild("Balancing", 30)

        for i = 1, 80 do
            local ok = pcall(function()
                local sm = require(stateManager)
                assert(sm.LotController and sm.LotController.GetLot)
                assert(sm.DataController and sm.DataController.GetLocalData)

                local data = sm.DataController.GetLocalData()
                assert(data and data.Data and data.Data.Economy and data.Data.Premises)
            end)

            if ok then
                log("Game + player data ready")
                return
            end
            task.wait(0.25)
        end

        error("Player data never became ready")
    end

    local function load(name)
        local url = base .. name
        local src = game:HttpGet(url)
        if not src or src == "" then
            error("HttpGet failed: " .. url)
        end

        local fn, err = loadstring(src)
        if not fn then
            error("loadstring failed on " .. name .. ":\n" .. tostring(err))
        end

        local ok, result = pcall(fn)
        if not ok then
            error("Runtime error in " .. name .. ":\n" .. tostring(result))
        end

        log("Loaded:", name, "→", tostring(result or "ok"))
    end

    local success, err = pcall(function()
        log("Waiting for game + data...")
        waitForGame()

        log("Starting load sequence...")
        for _, file in ipairs(files) do
            load(file)
        end

        log("All modules loaded. Starting autopilot...")
        local ok, msg = Kestrel.start()
        log(ok and "Started successfully" or ("Start failed: " .. tostring(msg)))
    end)

    if not success then
        warn("[Kestrel] LOADER FAILED:\n" .. tostring(err))
    end
end)

print("[Kestrel] Loader spawned")
