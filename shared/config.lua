Config = {}

Config.Job = 'ambulance'   -- job name in rsg-core Config.Jobs
Config.Grade = 0           -- grade a new medic gets
Config.OpenHiring = true   -- anyone may sign up at a hospital; false: only staff or a boss can give the job

-- door: where medics sign up and go on and off duty. bays: where the ambulance appears (x, y, z, heading). Check both in game.
Config.Hospitals = {
    { door = vector3(298.5, -584.5, 43.26), bays = { -- Pillbox Hill
        vector4(294.58, -574.76, 43.18, 35.8), vector4(289.32, -567.46, 43.18, 35.8),
    } },
}
Config.CounterDistance = 3.0  -- metres from the door
Config.UseTarget = true       -- rsg-target at the door; without it a marker and the E key are used
Config.Command = 'medduty'    -- goes on duty at a hospital, off duty anywhere (false for none)
Config.Blip = { sprite = 61, colour = 2, scale = 0.8 } -- hospital blips (false for none)

Config.Vehicle = { model = 'ambulance', plate = 'EMS', fuel = 100 } -- plate: up to 4 letters, a number is added
Config.VehicleCooldown = 60   -- seconds between two ambulances for the same medic
Config.StartCooldown = 30     -- seconds between going on duty twice

-- Calls. Every downed player becomes a call for the medics on duty.
Config.AcceptCommand = 'medaccept'
Config.AcceptKey = 'G'        -- default key, players can rebind it
Config.DropCommand = 'medcancel' -- hands an accepted call back (false for none)
Config.AnswerSeconds = 45     -- no medic took the call in this time: the AI medic goes
Config.ArriveSeconds = 300    -- the medic who took the call did not get there in this time: the AI medic goes

-- Reviving by a player medic.
Config.ReviveDistance = 2.5   -- metres
Config.ReviveSeconds = 8

-- Pay in dollars for every revived player. rsg-economy's fare multiplier is applied on top.
Config.Pay = {
    base = 60,
    perKm = 12,               -- straight line from where the medic took the call to the patient
    samePatientMinutes = 15,  -- reviving the same player again within this time gives no pay and no reputation
}
Config.PayTo = 'cash'         -- 'cash' or 'bank'

-- Reputation for honest work (needs rsg-reputation; its daily limits apply). false for none.
Config.Reputation = { track = 'citizen', revive = 3 }

-- The AI medic. It comes when no player medic is on duty, or when they do not answer or arrive in time.
Config.Ai = {
    Enabled = true,
    Delay = 4,                -- seconds after the death before it is sent
    Vehicle = 'ambulance',
    Ped = 's_m_m_paramedic_01',
    SpawnDistance = { min = 110.0, max = 180.0 }, -- the ambulance appears on a road this far away
    Speed = 24.0,             -- m/s the driver aims for
    DrivingStyle = 787006,    -- emergency driving: goes around traffic and through red lights
    DriveSeconds = 60,        -- not there by then: the ambulance is put on the road nearest to the patient
    StuckSeconds = 12,        -- the same when it stands still this long
    MaxWalk = 70.0,           -- metres between that road and the patient that the medic will walk
    WalkSeconds = 25,         -- not there by then (roof, fence, building): the medic is put next to the patient
    IndoorSeconds = 12,       -- wait when no ambulance can come at all (inside a script's interior, out at sea)
    TreatSeconds = 8,
    MinSeconds = 12,          -- the server refuses a revive sooner than this after the medic was sent
    RetrySeconds = 200,       -- not revived by then: another one is sent
}

Config.PanelPosition = 'right' -- the on-screen panel: 'right', 'left', 'top-left' or 'top'

-- Discord log (rsg-core webhook channel "medic").
Config.LogHire = true
Config.LogDuty = true    -- one entry when a medic goes off duty: patients and earnings
Config.LogRevive = true  -- one entry for every player revived by a medic
Config.LogAi = false     -- one entry for every player revived by the AI medic
