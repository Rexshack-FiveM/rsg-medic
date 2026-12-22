-- The medic job: the hospital, the calls on the map, reviving, and the panel for medics and patients.
local player = GetResourceState('rsg-core') == 'started' and exports['rsg-core']:GetPlayerData() or nil
local state        -- the medic's shift as the server sees it, or nil
local patient      -- what the server says about this player's own call while they are down, or nil
local reviving = false
local ambulance    -- network id of the medic's own ambulance
local blips, routed = {}, nil
local zones = {}
local panelOn = false
local CPR = { dict = 'mini@cpr@char_a@cpr_str', clip = 'cpr_pumpchest' }

AddEventHandler('rsg-core:client:dataChanged', function(data) player = data end)

local function notify(key, kind) exports['rsg-core']:Notify({ description = L(key), type = kind, icon = 'heart' }) end

local function help(key)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandDisplayHelp(0, false, true, -1)
end

local function hired() return player ~= nil and type(player.jobs) == 'table' and player.jobs[Config.Job] ~= nil end
local function working() return player ~= nil and player.job ~= nil and player.job.name == Config.Job end

local function call(name, ...)
    local res = Callback.await(name, ...)
    if not res or not res.ok then notify(res and res.err or 'err_generic', 'error') return false end
    return true
end

function RsgMedicLoadAnim(dict)
    RequestAnimDict(dict)
    local limit = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < limit do Wait(0) end
    return HasAnimDictLoaded(dict)
end

---------------------------------------------------------------- calls
-- The call this medic has taken, and the oldest one nobody has taken yet.
local function myCall()
    for _, c in ipairs(state and state.calls or {}) do if c.mine then return c end end
end
local function openCall()
    for _, c in ipairs(state and state.calls or {}) do if c.state == 'open' then return c end end
end

local function distance(c) return #(GetEntityCoords(PlayerPedId()) - vector3(c.x, c.y, c.z)) end

local function far(m) return m >= 1000 and ('%.1f km'):format(m / 1000) or ('%d m'):format(math.floor(m / 10 + 0.5) * 10) end

local function street(c)
    local name = GetStreetNameFromHashKey((GetStreetNameAtCoord(c.x, c.y, c.z)))
    return name ~= '' and name ~= 'NULL' and name or '-'
end

local function drawBlips()
    local keep, mine = {}, myCall()
    for _, c in ipairs(state and state.calls or {}) do
        keep[c.id] = true
        local b = blips[c.id]
        if not b or not DoesBlipExist(b) then
            b = AddBlipForCoord(c.x, c.y, c.z)
            blips[c.id] = b
            SetBlipSprite(b, 153)
            SetBlipScale(b, 1.0)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(L('blip_patient'))
            EndTextCommandSetBlipName(b)
        end
        SetBlipCoords(b, c.x, c.y, c.z)
        SetBlipColour(b, c.mine and 5 or c.state == 'open' and 17 or 4) -- yellow: mine, orange: waiting, grey: help is on the way
    end
    for id, b in pairs(blips) do
        if not keep[id] then
            if DoesBlipExist(b) then RemoveBlip(b) end
            blips[id] = nil
        end
    end
    local goal = mine and mine.id
    if goal ~= routed then
        if routed and blips[routed] then SetBlipRoute(blips[routed], false) end
        routed = goal
        if goal then
            SetBlipRoute(blips[goal], true)
            SetBlipRouteColour(blips[goal], 5)
        end
    end
end

---------------------------------------------------------------- panel
local function panel()
    local d
    if IsPauseMenuActive() then d = nil
    elseif patient then
        d = { title = L('panel_patient'), rows = {} }
        if patient.treating then d.status = L('stage_treating')
        elseif patient.state == 'taken' then
            d.status = L('stage_taken')
            d.rows[1] = { L('panel_medic'), patient.medic or L('medic') }
            if patient.dist then d.rows[2] = { L('panel_distance'), far(patient.dist) } end
        else d.status = L(patient.state == 'ai' and 'stage_ai' or 'stage_open') end
    elseif state then
        local mine, open = myCall(), openCall()
        local c = mine or open
        d = { title = L('panel_title'), rows = {}, status = L(mine and 'duty_mine' or open and 'duty_open' or 'duty_wait') }
        if c then
            d.rows = { { L('panel_place'), street(c) }, { L('panel_distance'), far(distance(c)) } }
            if not mine then d.hint = L('hint_accept', Config.AcceptKey) end
        end
        d.foot = { { L('panel_done'), tostring(state.done) }, { L('panel_total'), '$' .. state.total } }
    end
    if d then
        d.action, d.position = 'panel', Config.PanelPosition
        SendNUIMessage(d)
    elseif panelOn then
        SendNUIMessage({ action = 'hide' })
    end
    panelOn = d ~= nil
end

CreateThread(function()
    while true do
        Wait(500)
        if state or patient or panelOn then panel() end
    end
end)

---------------------------------------------------------------- server messages
RegisterNetEvent('rsg-medic:client:duty', function(new)
    state = new
    if not new then
        local veh = ambulance and NetworkDoesNetworkIdExist(ambulance) and NetworkGetEntityFromNetworkId(ambulance) or 0
        ambulance = nil
        if veh ~= 0 and IsPedInVehicle(PlayerPedId(), veh, false) then TaskLeaveVehicle(PlayerPedId(), veh, 0) end
    end
    drawBlips()
    panel()
end)

RegisterNetEvent('rsg-medic:client:vehicle', function(net) ambulance = net end)

RegisterNetEvent('rsg-medic:client:patient', function(new)
    patient = new
    if not new or new.state ~= 'ai' then RsgMedicStopAi() end
    panel()
end)

---------------------------------------------------------------- reviving
local function revive(id, target)
    reviving = true
    if call('reviveStart', id) then
        local ped, done = PlayerPedId(), false
        local pos = GetEntityCoords(target)
        TaskTurnPedToFaceCoord(ped, pos.x, pos.y, pos.z, 600)
        Wait(600)
        if RsgMedicLoadAnim(CPR.dict) then TaskPlayAnim(ped, CPR.dict, CPR.clip, 4.0, -4.0, -1, 1, 0.0, false, false, false) end
        local limit = GetGameTimer() + Config.ReviveSeconds * 1000
        while true do
            Wait(0)
            help('help_reviving')
            DisableControlAction(0, 73, true)
            if IsEntityDead(ped) or IsPedRagdoll(ped) or IsDisabledControlJustPressed(0, 73) or not DoesEntityExist(target)
                or #(GetEntityCoords(ped) - GetEntityCoords(target)) > Config.ReviveDistance + 1.0 then break end
            if GetGameTimer() >= limit then done = true break end
        end
        if not IsEntityDead(ped) then StopAnimTask(ped, CPR.dict, CPR.clip, 2.0) end
        if done then
            call('reviveFinish', id)
        else
            Callback.await('reviveStop', id)
            notify('revive_stopped', 'warn')
        end
    end
    reviving = false
end

-- The nearest patient within reach. Only players with a call can be revived, and the server sends those.
local function nearPatient(ped)
    local pos, best, gap = GetEntityCoords(ped), nil, Config.ReviveDistance
    for _, c in ipairs(state.calls) do
        local p = GetPlayerFromServerId(c.patient)
        local target = p ~= -1 and GetPlayerPed(p) or 0
        if target ~= 0 and DoesEntityExist(target) then
            local d = #(pos - GetEntityCoords(target))
            if d <= gap then best, gap = { id = c.patient, ped = target }, d end
        end
    end
    return best
end

CreateThread(function()
    while true do
        local wait = 1000
        if state and #state.calls > 0 and not reviving then
            local ped = PlayerPedId()
            wait = 300
            if not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) then
                local near = nearPatient(ped)
                if near then
                    wait = 0
                    help('help_revive')
                    if IsControlJustPressed(0, 38) then CreateThread(function() revive(near.id, near.ped) end) Wait(200) end
                end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- engine
-- The ambulance is made by the server and the game does not always start its engine by itself.
CreateThread(function()
    local tries = 0
    while true do
        local wait = 500
        local veh = ambulance and NetworkDoesNetworkIdExist(ambulance) and NetworkGetEntityFromNetworkId(ambulance) or 0
        if veh ~= 0 and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == PlayerPedId() then
            wait = 200
            if GetIsVehicleEngineRunning(veh) then
                tries = 15 -- started; from now on the driver may switch it off
            elseif tries < 15 or IsControlPressed(0, 71) then -- 71: accelerate
                tries = tries + 1
                local fuel = tonumber(Entity(veh).state.fuel)
                if not (fuel and fuel <= 0) and GetVehicleEngineHealth(veh) > 0 then
                    SetVehicleNeedsToBeHotwired(veh, false)
                    SetVehicleUndriveable(veh, false)
                    SetVehicleEngineOn(veh, true, false, false)
                end
            end
        else
            tries = 0
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- hospital
local function hire() call('hire') end
local function startDuty() call('start') end
local function endDuty() call('stop') end
local function newVehicle() call('vehicle') end

local function action() -- what the E key does at the door
    if state then endDuty() elseif hired() then startDuty() else hire() end
end

local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function removeZones()
    if GetResourceState('rsg-target') == 'started' then
        for _, z in ipairs(zones) do exports['rsg-target']:removeZone(z) end
    end
    zones = {}
end

local function registerTarget()
    if not useTarget() then return end
    removeZones()
    local dist = Config.CounterDistance
    for i, h in ipairs(Config.Hospitals) do
        zones[#zones + 1] = exports['rsg-target']:addSphereZone({ coords = h.door, radius = 1.5, name = 'rsg-medic:door' .. i, options = {
            { name = 'medic_hire', label = L('target_hire'), icon = 'fa-solid fa-briefcase', distance = dist, canInteract = function() return Config.OpenHiring and not hired() end, onSelect = hire },
            { name = 'medic_start', label = L('target_start'), icon = 'fa-solid fa-kit-medical', distance = dist, canInteract = function() return hired() and not state end, onSelect = startDuty },
            { name = 'medic_vehicle', label = L('target_vehicle'), icon = 'fa-solid fa-car', distance = dist, canInteract = function() return state ~= nil end, onSelect = newVehicle },
            { name = 'medic_stop', label = L('target_stop'), icon = 'fa-solid fa-flag-checkered', distance = dist, canInteract = function() return state ~= nil end, onSelect = endDuty },
        } })
    end
end
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then zones = {} registerTarget() end end)

CreateThread(function()
    if Config.Blip then
        for _, h in ipairs(Config.Hospitals) do
            local b = AddBlipForCoord(h.door.x, h.door.y, h.door.z)
            SetBlipSprite(b, Config.Blip.sprite)
            SetBlipColour(b, Config.Blip.colour)
            SetBlipScale(b, Config.Blip.scale)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(L('blip_hospital'))
            EndTextCommandSetBlipName(b)
        end
    end
    local tries = 0
    while Config.UseTarget and GetResourceState('rsg-target') ~= 'started' and tries < 100 do Wait(100) tries = tries + 1 end
    if #zones == 0 then registerTarget() end
    while true do
        local wait, ped = 1000, PlayerPedId()
        if not useTarget() and not IsEntityDead(ped) then
            local pos, d, gap = GetEntityCoords(ped), nil, nil
            for _, h in ipairs(Config.Hospitals) do
                local away = #(pos - h.door)
                if not gap or away < gap then d, gap = h.door, away end
            end
            if gap and gap < 20.0 then
                wait = 0
                DrawMarker(1, d.x, d.y, d.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 0.6, 56, 189, 248, 140, false, false, 2, false, nil, nil, false)
                if gap < Config.CounterDistance and not IsPedInAnyVehicle(ped, false) and not reviving then
                    help(state and 'prompt_stop' or working() and 'prompt_start' or hired() and 'err_switch' or 'prompt_hire')
                    if IsControlJustPressed(0, 38) then action() end
                end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- commands
if Config.Command then
    RegisterCommand(Config.Command, function() if state then endDuty() else startDuty() end end, false)
end
RegisterCommand(Config.AcceptCommand, function()
    if not state or myCall() or IsNuiFocused() or IsEntityDead(PlayerPedId()) then return end
    local c = openCall()
    if c then call('accept', c.id) end
end, false)
RegisterKeyMapping(Config.AcceptCommand, L('key_accept'), 'keyboard', Config.AcceptKey)
if Config.DropCommand then
    RegisterCommand(Config.DropCommand, function() call('drop') end, false)
end

exports('IsOnDuty', function() return state ~= nil end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, b in pairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    removeZones()
end)
