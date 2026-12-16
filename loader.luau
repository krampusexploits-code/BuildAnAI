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
    "procurement.luau",
    "batch_feeds.luau",
    "dock_relief.luau",
    "early_game.luau",
    "watchdog.luau",
    "position_hold.luau",
}

task.spawn(function()
    local function log(...)
        print("[Kestrel]", ...)
    end

    while true do
        local ok = pcall(function()
            assert(game:IsLoaded())
            local LP = game:GetService("Players").LocalPlayer
            assert(LP)
            local sm = require(LP.PlayerScripts.Client.StateManager)
            assert(sm.LotController and sm.LotController.GetLot)
            assert(sm.DataController and sm.DataController.GetLocalData)
            local data = sm.DataController.GetLocalData()
            assert(data and data.Data and data.Data.Economy and data.Data.Premises)
            assert(game.ReplicatedStorage.Shared.Core)
            assert(game.ReplicatedStorage.Balancing.Core)
        end)

        if ok then
            log("Game ready")
            break
        end

        task.wait(1)
    end

    local function load(name)
        local src = game:HttpGet(base .. name)
        local fn, err = loadstring(src)
        if not fn then error("loadstring failed on " .. name .. ":\n" .. tostring(err)) end
        local ok, result = pcall(fn)
        if not ok then error("Runtime error in " .. name .. ":\n" .. tostring(result)) end
        log("Loaded:", name, "→", tostring(result or "ok"))
    end

    local success, err = pcall(function()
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
