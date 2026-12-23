-- The medic job. The server owns the calls: it knows who is down, who is on duty, when the AI medic goes, and it does the reviving
-- and paying. The clients show it, play the animations and drive the AI medic.
local core = exports['rsg-core']
local duty = {}   -- [src] = the medic's shift
local calls = {}  -- [src of the patient] = the call
local busy, startedAt, vehicleAt = {}, {}, {} -- cleared on logout: Enhanced reuses server IDs
local paidFor = {} -- [medic citizenid .. patient citizenid] = os.time() of the last paid revive
local nextId = 0

local function fail(err) return { ok = false, err = err } end
local function notify(src, key, kind, icon, ...) core:Notify(src, { description = L(key, ...), type = kind, icon = icon or 'heart' }) end
local function log(on, event, data) if on then core:Log('medic', event, data) end end

local function posOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return GetEntityCoords(ped) end
end

local function atDoor(src)
    local pos = posOf(src)
    if not pos then return end
    for i, h in ipairs(Config.Hospitals) do
        if #(pos - h.door) <= Config.CounterDistance + 3.0 then return i end
    end
end

local function working(src)
    local job = core:GetJob(src)
    return type(job) == 'table' and job.name == Config.Job
end

-- A medic who can help somebody: on duty, still working the job and not down.
local function available(src) return duty[src] ~= nil and core:IsDead(src) == false and working(src) end

-- Is there a player medic for this patient?
local function medicFor(patient)
    for src in pairs(duty) do if src ~= patient and available(src) then return true end end
    return false
end

local function nameOf(src)
    local d = core:GetPlayerData(src)
    local ci = d and d.charinfo or {}
    local name = ('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')
    return name ~= '' and name or L('medic')
end

---------------------------------------------------------------- telling the players
local function sendDuty(src)
    local s = duty[src]
    if not s then return end
    local list = {}
    for patient, c in pairs(calls) do
        if patient ~= src then
            local p = posOf(patient) or c.pos
            c.pos = p
            list[#list + 1] = { id = c.id, patient = patient, x = p.x, y = p.y, z = p.z, state = c.state, mine = c.medic == src, at = c.at }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    TriggerClientEvent('rsg-medic:client:duty', src, { calls = list, done = s.done, total = s.total })
end
local function sendMedics() for src in pairs(duty) do sendDuty(src) end end

local function sendPatient(src, c)
    TriggerClientEvent('rsg-medic:client:patient', src, { state = c.state, medic = c.medicName, dist = c.dist, treating = c.revive ~= nil })
end

---------------------------------------------------------------- calls
local function closeCall(src)
    if not calls[src] then return end
    calls[src] = nil
    TriggerClientEvent('rsg-medic:client:patient', src, nil)
    sendMedics()
end

local function openCall(src)
    if calls[src] or core:IsDead(src) ~= true then return end
    local pos = posOf(src)
    if not pos then return end
    nextId = nextId + 1
    calls[src] = { id = nextId, pos = pos, at = os.time(), state = 'open' }
    sendPatient(src, calls[src])
    sendMedics()
    for medic in pairs(duty) do
        if medic ~= src and available(medic) then notify(medic, 'new_call', 'warn') end
    end
end

local function sendAi(src, c)
    c.state, c.medic, c.medicName, c.dist, c.aiAt = 'ai', nil, nil, nil, os.time()
    c.trip = (c.trip or 0) + 1
    sendPatient(src, c)
    -- indoor: in a world of its own (a script's interior), where there are no roads.
    TriggerClientEvent('rsg-medic:client:ai', src, { id = c.id, trip = c.trip, indoor = GetPlayerRoutingBucket(src) ~= 0 })
    sendMedics()
end

-- The medic who took the call is no longer coming.
local function release(src, c)
    c.state, c.medic, c.medicName, c.dist, c.revive = 'open', nil, nil, nil, nil
    sendPatient(src, c)
    sendMedics()
end

local function releaseBy(medic)
    for src, c in pairs(calls) do
        if c.medic == medic then release(src, c) elseif c.revive and c.revive.medic == medic then c.revive = nil end
    end
end

local function tick(src, c, now)
    if core:IsDead(src) ~= true then return closeCall(src) end
    if c.revive and now - c.revive.at > Config.ReviveSeconds + 6 then
        c.revive = nil
        sendPatient(src, c)
    end
    if c.revive then return end -- somebody is working on them right now
    if c.state == 'taken' then
        if not available(c.medic) then return release(src, c) end
        if Config.Ai.Enabled and now - c.takenAt > Config.ArriveSeconds then
            notify(c.medic, 'call_late', 'warn')
            return sendAi(src, c)
        end
        local a, b = posOf(src), posOf(c.medic)
        local dist = a and b and math.floor(#(a - b) / 10 + 0.5) * 10
        if dist and dist ~= c.dist and now % 3 == 0 then
            c.dist = dist
            sendPatient(src, c)
        end
    elseif c.state == 'open' then
        if not Config.Ai.Enabled then return end
        local waited = now - c.at
        if waited >= Config.AnswerSeconds or (waited >= Config.Ai.Delay and not medicFor(src)) then sendAi(src, c) end
    elseif now - c.aiAt > Config.Ai.RetrySeconds then
        sendAi(src, c)
    end
end

CreateThread(function()
    while true do
        Wait(1000)
        local now, list = os.time(), {}
        for src in pairs(calls) do list[#list + 1] = src end -- a call can close inside tick
        for _, src in ipairs(list) do
            if calls[src] then
                local ok, err = pcall(tick, src, calls[src], now)
                if not ok then print(('^1[rsg-medic] %s^0'):format(err)) end
            end
        end
    end
end)

---------------------------------------------------------------- the ambulance
local function remove(ent) if ent and DoesEntityExist(ent) then DeleteEntity(ent) end end

local function setFuel(veh)
    if GetResourceState('rsg-fuel') == 'started' then exports['rsg-fuel']:SetFuel(veh, Config.Vehicle.fuel)
    else Entity(veh).state:set('fuel', Config.Vehicle.fuel, true) end
end

local function freeBay(hospital)
    local vehicles = GetAllVehicles()
    for _, bay in ipairs(Config.Hospitals[hospital].bays) do
        local clear = true
        for _, v in ipairs(vehicles) do
            if #(GetEntityCoords(v) - vector3(bay.x, bay.y, bay.z)) < 4.0 then clear = false break end
        end
        if clear then return bay end
    end
end

-- Gives a medic on duty an ambulance; the one they had before goes. Returns an error key when that fails.
local function giveVehicle(src, s, hospital)
    if vehicleAt[src] and os.time() - vehicleAt[src] < Config.VehicleCooldown then return 'err_vehicle_cooldown' end
    if s.veh and DoesEntityExist(s.veh) then
        for seat = -1, 2 do if GetPedInVehicleSeat(s.veh, seat) ~= 0 then return 'err_vehicle_used' end end
        remove(s.veh)
        s.veh = nil
        Wait(500)
    end
    local bay = freeBay(hospital)
    if not bay then return 'err_bays' end
    local veh = CreateVehicleServerSetter(joaat(Config.Vehicle.model), 'automobile', bay.x, bay.y, bay.z + 0.5, bay.w)
    local tries = 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return 'err_generic' end
    if duty[src] ~= s then remove(veh) return 'err_generic' end -- went off duty meanwhile
    SetVehicleNumberPlateText(veh, ('%s%04d'):format(Config.Vehicle.plate:sub(1, 4), math.random(0, 9999)))
    SetVehicleDoorsLocked(veh, 1)
    setFuel(veh)
    s.veh, vehicleAt[src] = veh, os.time()
    TriggerClientEvent('rsg-medic:client:vehicle', src, NetworkGetNetworkIdFromEntity(veh))
end

---------------------------------------------------------------- duty
-- One request at a time per player: the ones below wait for a vehicle or an animation.
local function guarded(name, fn)
    Callback.register(name, function(src, ...)
        if busy[src] then return fail('err_generic') end
        busy[src] = true
        local ok, res = pcall(fn, src, ...)
        busy[src] = nil
        if not ok then print(('^1[rsg-medic] %s failed: %s^0'):format(name, res)) return fail('err_generic') end
        return res
    end)
end

-- now: the player is gone, so nobody has to get out of the ambulance first.
local function endDuty(src, reason, now)
    local s = duty[src]
    if not s then return false end
    duty[src] = nil
    releaseBy(src)
    TriggerClientEvent('rsg-medic:client:duty', src, nil) -- also at the character screen, where the player stays connected
    if now then
        remove(s.veh)
    else
        notify(src, reason, reason == 'duty_ended' and 'success' or 'warn')
        if s.done > 0 then notify(src, 'duty_summary', 'info', 'money', s.done, s.total) end
        SetTimeout(6000, function() remove(s.veh) end)
    end
    log(Config.LogDuty, 'duty', { src = src, title = 'Medic went off duty', level = 'info', fields = {
        { name = 'Patients', value = tostring(s.done) }, { name = 'Earned', value = '$' .. s.total },
        { name = 'Minutes', value = tostring((os.time() - s.started) // 60) }, { name = 'End', value = reason } } })
    return true
end

guarded('hire', function(src)
    if not core:GetPlayerData(src) then return fail('err_generic') end
    if not Config.OpenHiring then return fail('err_closed') end
    if core:IsDead(src) or not atDoor(src) then return fail('err_counter') end
    if core:HasJob(src, Config.Job) then return fail('err_switch') end
    if Employment.Apply(src, Config.Job) then return { ok = true } end -- rsg-jobcentre decides who gets the job
    if core:JobLimitReached(src, Config.Job) then return fail('err_limit') end
    if not core:SetJob(src, Config.Job, Config.Grade) then return fail('err_generic') end
    log(Config.LogHire, 'hire', { src = src, title = 'Hired as a medic', level = 'info' })
    notify(src, 'hired', 'success', 'briefcase')
    return { ok = true }
end)

guarded('start', function(src)
    if duty[src] then return fail('err_on_duty') end
    if core:IsDead(src) ~= false then return fail('err_generic') end
    if not working(src) then return fail(core:HasJob(src, Config.Job) and 'err_switch' or 'err_job') end
    local hospital = atDoor(src)
    if not hospital then return fail('err_counter') end
    local now = os.time()
    if startedAt[src] and now - startedAt[src] < Config.StartCooldown then return fail('err_duty_cooldown') end
    startedAt[src] = now
    local s = { started = now, done = 0, total = 0 }
    duty[src] = s
    sendDuty(src)
    notify(src, 'duty_started', 'success')
    local err = giveVehicle(src, s, hospital) -- on duty with or without one
    if err and duty[src] == s then notify(src, err, 'warn', 'car') end
    return { ok = true }
end)

guarded('stop', function(src)
    if not endDuty(src, 'duty_ended') then return fail('err_not_on_duty') end
    return { ok = true }
end)

guarded('vehicle', function(src)
    if not available(src) then return fail('err_not_on_duty') end
    local hospital = atDoor(src)
    if not hospital then return fail('err_counter') end
    local err = giveVehicle(src, duty[src], hospital)
    if err then return fail(err) end
    notify(src, 'vehicle_ready', 'success', 'car')
    return { ok = true }
end)

guarded('accept', function(src, id)
    if not available(src) then return fail('err_not_on_duty') end
    for _, c in pairs(calls) do if c.medic == src then return fail('err_has_call') end end
    for patient, c in pairs(calls) do
        if c.id == id and patient ~= src then
            if c.state ~= 'open' then return fail('err_call_taken') end
            c.state, c.medic, c.medicName, c.takenAt, c.from, c.dist = 'taken', src, nameOf(src), os.time(), posOf(src), nil
            sendPatient(patient, c)
            notify(patient, 'medic_coming', 'success', nil, c.medicName)
            sendMedics()
            return { ok = true }
        end
    end
    return fail('err_no_call')
end)

guarded('drop', function(src)
    for patient, c in pairs(calls) do
        if c.medic == src then release(patient, c) return { ok = true } end
    end
    return fail('err_no_call')
end)

---------------------------------------------------------------- reviving
-- The call of a downed player the medic really stands next to.
local function patientOf(src, patient)
    local c = math.type(patient) == 'integer' and patient ~= src and calls[patient]
    if not c or not available(src) or core:IsDead(patient) ~= true then return end
    if GetPlayerRoutingBucket(src) ~= GetPlayerRoutingBucket(patient) then return end
    local a, b = posOf(src), posOf(patient)
    if a and b and #(a - b) <= Config.ReviveDistance + 2.0 then return c end
end

-- Honest work: reputation through rsg-reputation when it runs. In its own thread, so the job never waits for it.
local function addReputation(src)
    local rep = Config.Reputation
    Employment.Work(src, Config.Job, 1) -- counts for the weekly job report of rsg-jobcentre
    if not rep or (rep.revive or 0) <= 0 or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function()
        local ok, err = pcall(function() exports['rsg-reputation']:Add(src, rep.track, rep.revive, 'job_medic') end)
        if not ok then print(('^1[rsg-medic] reputation failed: %s^0'):format(err)) end
    end)
end

-- The same two players cannot earn money by dying and reviving over and over.
local function mayPay(src, patient)
    local now, keep = os.time(), Config.Pay.samePatientMinutes * 60
    for k, at in pairs(paidFor) do if now - at >= keep then paidFor[k] = nil end end
    local key = ('%s|%s'):format(core:GetCitizenId(src), core:GetCitizenId(patient))
    if paidFor[key] then return false end
    paidFor[key] = now
    return true
end

guarded('reviveStart', function(src, patient)
    local c = patientOf(src, patient)
    if not c then return fail('err_no_patient') end
    if c.revive and c.revive.medic ~= src then return fail('err_being_helped') end
    c.revive = { medic = src, at = os.time(), ms = GetGameTimer() }
    sendPatient(patient, c)
    return { ok = true }
end)

guarded('reviveStop', function(src, patient)
    local c = calls[patient]
    if c and c.revive and c.revive.medic == src then
        c.revive = nil
        sendPatient(patient, c)
    end
    return { ok = true }
end)

guarded('reviveFinish', function(src, patient)
    local c = patientOf(src, patient)
    if not c or not c.revive or c.revive.medic ~= src then return fail('err_no_patient') end
    if GetGameTimer() - c.revive.ms < Config.ReviveSeconds * 1000 - 500 then return fail('err_generic') end
    local s, P = duty[src], Config.Pay
    local km = c.medic == src and c.from and #(c.from - (posOf(patient) or c.pos)) / 1000 or 0
    if not core:Revive(patient) then return fail('err_generic') end
    closeCall(patient) -- before paying, so one patient can never be paid twice
    notify(patient, 'revived_by', 'success', nil, nameOf(src))

    local sum = 0
    if mayPay(src, patient) then
        sum = math.floor(Economy.Price('fare', math.floor(P.base + P.perKm * km)))
        if sum > 0 and not core:AddMoney(src, Config.PayTo, sum, 'job:medic') then
            sum = 0
            notify(src, 'err_generic', 'error')
        else
            notify(src, 'paid', 'success', 'money', sum)
            addReputation(src)
        end
    else
        notify(src, 'paid_none', 'info')
    end
    s.done, s.total = s.done + 1, s.total + sum
    sendDuty(src)
    log(Config.LogRevive, 'revive', { src = src, target = patient, title = 'Player revived by a medic', level = 'success', fields = {
        { name = 'Distance', value = ('%.1f km'):format(km) }, { name = 'Paid', value = '$' .. sum } } })
    return { ok = true }
end)

-- The patient's game says that the AI medic has finished. The server believes it when it was sent long enough ago and its ped is
-- really there, next to the patient.
Callback.register('aiRevive', function(src, id, net)
    local c = calls[src]
    if not c or c.id ~= id or c.state ~= 'ai' or c.revive or core:IsDead(src) ~= true then return fail('err_generic') end
    if os.time() - c.aiAt < Config.Ai.MinSeconds or math.type(net) ~= 'integer' then return fail('err_generic') end
    local ped, pos = NetworkGetEntityFromNetworkId(net), posOf(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) or GetEntityType(ped) ~= 1 or IsPedAPlayer(ped)
        or GetEntityModel(ped) ~= joaat(Config.Ai.Ped) or not pos or #(GetEntityCoords(ped) - pos) > 8.0 then return fail('err_generic') end
    if not core:Revive(src) then return fail('err_generic') end
    closeCall(src)
    notify(src, 'revived_ai', 'success')
    log(Config.LogAi, 'ai', { src = src, title = 'Player revived by the AI medic', level = 'info' })
    return { ok = true }
end)

---------------------------------------------------------------- events
AddEventHandler('rsg-core:server:playerDied', openCall)
AddEventHandler('rsg-core:server:respawned', closeCall)
AddEventHandler('rsg-core:server:jobChanged', function(src, job)
    if duty[src] and (not job or job.name ~= Config.Job) then endDuty(src, 'end_job') end
end)

local function gone(src)
    endDuty(src, 'logout', true)
    closeCall(src)
    busy[src], startedAt[src], vehicleAt[src] = nil, nil, nil
end
AddEventHandler('rsg-core:server:playerUnloaded', gone)
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, s in pairs(duty) do remove(s.veh) end
end)

-- After a restart of this resource: players who are down already. Clients need a moment to load their half.
CreateThread(function()
    Wait(3000)
    for _, id in ipairs(GetPlayers()) do openCall(tonumber(id)) end
end)

exports('IsOnDuty', function(src) return duty[tonumber(src)] ~= nil end)
exports('GetMedics', function()
    local out = {}
    for src in pairs(duty) do if available(src) then out[#out + 1] = src end end
    return out
end)
