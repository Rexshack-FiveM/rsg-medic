-- The AI medic. The game of the patient makes and drives it; the server decides when it is sent and does the reviving.
local Ai = Config.Ai
local current -- the trip being run
local CPR = { dict = 'mini@cpr@char_a@cpr_str', clip = 'cpr_pumpchest' }

local function loadModel(name)
    local model = joaat(name)
    if not IsModelInCdimage(model) then print(('[rsg-medic] model "%s" does not exist in the game: check Config.Ai'):format(name)) return end
    RequestModel(model)
    local limit = GetGameTimer() + 8000
    while not HasModelLoaded(model) and GetGameTimer() < limit do Wait(0) end
    return HasModelLoaded(model) and model or nil
end

local function remove(ent)
    if ent and DoesEntityExist(ent) then
        SetEntityAsMissionEntity(ent, true, true)
        DeleteEntity(ent)
    end
end

local function flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end

-- The road nearest to the patient and how far away it is.
local function roadNear(pos)
    local found, node, heading = GetClosestVehicleNodeWithHeading(pos.x, pos.y, pos.z, 1, 3.0, 0)
    if found then return node, heading, flat(node, pos) end
end

local function findSpawn(pos)
    local range = Ai.SpawnDistance
    for _ = 1, 20 do
        local angle, dist = math.random() * 2 * math.pi, range.min + math.random() * (range.max - range.min)
        local found, node, heading = GetClosestVehicleNodeWithHeading(pos.x + math.cos(angle) * dist, pos.y + math.sin(angle) * dist, pos.z, 1, 3.0, 0)
        if found then
            local gap = flat(node, pos)
            if gap > range.min * 0.6 and gap < range.max * 1.5 then return node, heading end
        end
    end
end

local function prepare(ped)
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanBeDraggedOut(ped, false)
    SetPedKeepTask(ped, true)
    SetEntityInvincible(ped, true) -- nobody can stop the help from coming
    SetNetworkIdCanMigrate(NetworkGetNetworkIdFromEntity(ped), false)
end

local function patientPos() return GetEntityCoords(PlayerPedId()) end

-- Puts the medic on the ground next to the patient.
local function placeBeside(ped)
    local p = patientPos()
    local x, y = p.x + 0.9, p.y
    local found, z = GetGroundZFor_3dCoord(x, y, p.z + 1.0, false)
    if not found or math.abs(z - p.z) > 2.0 then z = p.z - 0.5 end
    ClearPedTasksImmediately(ped)
    SetEntityCoords(ped, x, y, z, false, false, false, false)
end

local function run(me)
    local pedModel = loadModel(Ai.Ped)
    if not pedModel then return end
    local start = patientPos()
    local road, roadHeading, roadGap = roadNear(start)
    local spawn, heading
    if not me.indoor and road then spawn, heading = findSpawn(start) end
    local vehModel = spawn and loadModel(Ai.Vehicle)
    if current ~= me then return end

    if vehModel then
        me.veh = CreateVehicle(vehModel, spawn.x, spawn.y, spawn.z, heading, true, true)
        SetModelAsNoLongerNeeded(vehModel)
    end
    if me.veh and me.veh ~= 0 and DoesEntityExist(me.veh) then
        local veh = me.veh
        SetEntityAsMissionEntity(veh, true, true)
        SetNetworkIdCanMigrate(NetworkGetNetworkIdFromEntity(veh), false)
        SetVehicleOnGroundProperly(veh)
        SetVehicleEngineOn(veh, true, true, false)
        SetVehicleSiren(veh, true)
        SetVehicleDoorsLockedForAllPlayers(veh, true) -- the medic still gets in and out
        me.ped = CreatePedInsideVehicle(veh, 26, pedModel, -1, true, true)
        prepare(me.ped)
        SetDriverAbility(me.ped, 1.0)
        SetDriverAggressiveness(me.ped, 0.5)
        me.blip = AddBlipForEntity(veh)
        SetBlipSprite(me.blip, 61)
        SetBlipColour(me.blip, 3)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(L('blip_ambulance'))
        EndTextCommandSetBlipName(me.blip)

        -- Drive to the road next to the patient.
        local function go() TaskVehicleDriveToCoordLongrange(me.ped, veh, road.x, road.y, road.z, Ai.Speed, Ai.DrivingStyle, 6.0) end
        go()
        local deadline, stuck, arrived = GetGameTimer() + Ai.DriveSeconds * 1000, 0, false
        while current == me and not arrived and GetGameTimer() < deadline and stuck < Ai.StuckSeconds do
            Wait(500)
            if not DoesEntityExist(veh) or not DoesEntityExist(me.ped) or not IsVehicleDriveable(veh, false) then break end
            local at = GetEntityCoords(veh)
            local p = patientPos()
            if flat(p, start) > 25.0 then -- the patient rolled or drifted away
                start = p
                local r, h, g = roadNear(p)
                if r then road, roadHeading, roadGap = r, h, g go() end
            end
            arrived = #(at - road) < 12.0 or #(at - p) < 12.0
            stuck = GetEntitySpeed(veh) < 0.6 and stuck + 0.5 or 0
        end
        if current ~= me then return end
        if DoesEntityExist(veh) and not arrived then
            SetEntityCoords(veh, road.x, road.y, road.z, false, false, false, false)
            SetEntityHeading(veh, roadHeading)
            SetVehicleOnGroundProperly(veh)
        end
        if DoesEntityExist(veh) and DoesEntityExist(me.ped) then
            TaskVehicleTempAction(me.ped, veh, 27, 4000) -- brake
            local limit = GetGameTimer() + 3000
            while GetEntitySpeed(veh) > 0.5 and GetGameTimer() < limit do Wait(100) end
            SetVehicleHasMutedSirens(veh, true) -- the lights stay on
            TaskLeaveVehicle(me.ped, veh, 0)
            limit = GetGameTimer() + 5000
            while DoesEntityExist(me.ped) and IsPedInAnyVehicle(me.ped, false) and GetGameTimer() < limit do Wait(100) end
        end
    else
        me.veh = nil
        local limit = GetGameTimer() + Ai.IndoorSeconds * 1000
        while current == me and GetGameTimer() < limit do Wait(250) end
    end
    if current ~= me then return end

    if not me.ped or not DoesEntityExist(me.ped) then
        local p = patientPos()
        me.ped = CreatePed(26, pedModel, p.x + 0.9, p.y, p.z, 90.0, true, true)
        local limit = GetGameTimer() + 2000
        while not DoesEntityExist(me.ped) and GetGameTimer() < limit do Wait(0) end
        if not DoesEntityExist(me.ped) then return end
        prepare(me.ped)
    end
    SetModelAsNoLongerNeeded(pedModel)

    -- Walk to the patient.
    local reach = IsPedInAnyVehicle(PlayerPedId(), false) and 4.0 or 2.0
    local limit, nextTask = GetGameTimer() + Ai.WalkSeconds * 1000, 0
    if roadGap and roadGap > Ai.MaxWalk then limit = 0 end
    while current == me and DoesEntityExist(me.ped) do
        local p = patientPos()
        if #(GetEntityCoords(me.ped) - p) < reach then break end
        if GetGameTimer() > limit then placeBeside(me.ped) break end
        if GetGameTimer() > nextTask then
            nextTask = GetGameTimer() + 4000
            TaskFollowNavMeshToCoord(me.ped, p.x, p.y, p.z, 2.0, -1, 1.0, 0, 0.0)
        end
        Wait(200)
    end
    if current ~= me or not DoesEntityExist(me.ped) then return end

    -- Treat them.
    local p = patientPos()
    ClearPedTasks(me.ped)
    TaskTurnPedToFaceCoord(me.ped, p.x, p.y, p.z, 800)
    Wait(800)
    if RsgMedicLoadAnim(CPR.dict) then TaskPlayAnim(me.ped, CPR.dict, CPR.clip, 4.0, -4.0, -1, 1, 0.0, false, false, false) end
    limit = GetGameTimer() + Ai.TreatSeconds * 1000
    while current == me and GetGameTimer() < limit do Wait(200) end
    for _ = 1, 15 do -- the server has to see the medic there, and may want more time
        if current ~= me or not DoesEntityExist(me.ped) then return end
        local res = Callback.await('aiRevive', me.id, NetworkGetNetworkIdFromEntity(me.ped))
        if res and res.ok then return end
        if #(GetEntityCoords(me.ped) - patientPos()) > 5.0 then placeBeside(me.ped) end
        Wait(1000)
    end
end

-- The medic goes back to the ambulance and drives off; both are removed out of sight.
local function leave(me)
    if me.blip and DoesBlipExist(me.blip) then RemoveBlip(me.blip) end
    local ped, veh = me.ped, me.veh
    if not ped or not DoesEntityExist(ped) then return remove(veh) end
    ClearPedTasks(ped)
    local hasVeh = veh and DoesEntityExist(veh) and IsVehicleDriveable(veh, false) and #(GetEntityCoords(veh) - GetEntityCoords(ped)) < 100.0
    if hasVeh then
        if not IsPedInVehicle(ped, veh, false) then TaskEnterVehicle(ped, veh, 20000, -1, 1.5, 1, 0) end
        local limit = GetGameTimer() + 20000
        while DoesEntityExist(ped) and DoesEntityExist(veh) and not IsPedInVehicle(ped, veh, false) and GetGameTimer() < limit do Wait(500) end
        if DoesEntityExist(ped) and DoesEntityExist(veh) and IsPedInVehicle(ped, veh, false) then
            SetVehicleSiren(veh, false)
            TaskVehicleDriveWander(ped, veh, 15.0, 786603)
        end
    else
        TaskWanderStandard(ped, 10.0, 10)
    end
    local limit = GetGameTimer() + (hasVeh and 40000 or 6000)
    while DoesEntityExist(ped) and GetGameTimer() < limit and #(GetEntityCoords(ped) - patientPos()) < 120.0 do Wait(1000) end
    remove(ped)
    remove(veh)
end

local trips = {} -- everything that still has to be removed when the resource stops

RegisterNetEvent('rsg-medic:client:ai', function(info)
    local me = { id = info.id, indoor = info.indoor }
    current = me
    trips[me] = true
    CreateThread(function()
        local ok, err = pcall(run, me)
        if not ok then print(('^1[rsg-medic] AI medic: %s^0'):format(err)) end
        if current == me then current = nil end
        pcall(leave, me)
        trips[me] = nil
    end)
end)

-- Called by client/main.lua when the call is closed or a player medic takes over.
function RsgMedicStopAi() current = nil end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for me in pairs(trips) do
        if me.blip and DoesBlipExist(me.blip) then RemoveBlip(me.blip) end
        remove(me.ped)
        remove(me.veh)
    end
end)
