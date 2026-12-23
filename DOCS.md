# rsg-medic documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
Every downed player becomes a call. Player medics on duty answer it; otherwise an AI medic does. The server owns the calls, picks who goes, revives and pays. The clients show the panels, play the animations and drive the AI medic.

## Requirements
rsg-core 2.12.0 or newer (server event `rsg-core:server:playerDied`, Discord channel `medic`, job `ambulance`). Optional: rsg-target (without it a marker and the E key are used at the hospital), rsg-fuel, rsg-economy, rsg-reputation.

## A call
| State | What happens |
|---|---|
| `open` | Medics on duty see it on the map. The first to press the accept key takes it |
| `taken` | The patient sees who is coming and how far away they are |
| `ai` | The AI medic is on its way. A player medic who gets there first can still revive |

- A medic is available when on duty, working the job (`player.job`) and not down. A medic who is online but off duty does not count.
- `open` becomes `ai` after `Ai.Delay` seconds when no medic is available, or after `AnswerSeconds` when nobody takes the call.
- A medic who drops the call, dies, goes off duty or leaves puts it back to `open`. The waiting time keeps counting.
- `taken` becomes `ai` after `ArriveSeconds`.
- A call closes when the player is up again for any reason (medic, AI, `/revive`, hospital respawn) or leaves.

## The AI medic
The ambulance appears on a road `SpawnDistance` metres away and drives to the road nearest to the patient with its siren on. The medic gets out, walks over, gives CPR for `TreatSeconds` and drives off. The help always arrives:
- Not there after `DriveSeconds`, or stuck for `StuckSeconds`: the ambulance is put on the road nearest to the patient.
- Cannot walk there within `WalkSeconds`, or the road is more than `MaxWalk` metres away: the medic is put next to the patient.
- No road at all, or the patient is in a script's own interior (routing bucket): no ambulance; the medic appears after `IndoorSeconds`.
- Not revived after `RetrySeconds`: another one is sent.

The help is free. The patient gets up with rsg-core's `ReviveHealth`, as with a player medic.

## Reviving and pay
- Press E within `ReviveDistance` of a downed player and stay there for `ReviveSeconds`; X stops it. Taking the call first is not needed, but only a taken call pays for the distance.
- `Pay.base` + `Pay.perKm` per kilometre in a straight line from where the call was taken, times rsg-economy's fare multiplier. Ledger reason: `job:medic`. The wage per payday is in rsg-economy `Config.Payroll.Wages.ambulance`.
- The same medic and patient pay once per `Pay.samePatientMinutes`; the same goes for reputation.
- The older rsg-core commands `/medrevive` and `/medheal` still work for the job. `/medrevive` closes the call without pay.

## Reputation
Needs rsg-reputation. Every paid revive gives `Config.Reputation.revive` (3) points in the Citizen track, reason `job_medic`. Set `Config.Reputation` to `false` for none.

## Configuration
`shared/config.lua`:
| Option | Purpose |
|---|---|
| `Job`, `Grade`, `OpenHiring` | Job name in rsg-core, grade for new medics, and whether anyone may sign up |
| `Hospitals` | Door and ambulance bays of each hospital. A bay with a vehicle within 4 m is skipped |
| `CounterDistance`, `UseTarget`, `Command`, `Blip` | The door, rsg-target, the duty command and the map icon |
| `Vehicle`, `VehicleCooldown`, `StartCooldown` | The ambulance, and seconds between two of them or between going on duty twice |
| `AcceptCommand`, `AcceptKey`, `DropCommand` | Taking and handing back a call. Players can rebind the key |
| `AnswerSeconds`, `ArriveSeconds` | When the AI medic takes over from player medics |
| `ReviveDistance`, `ReviveSeconds` | Reviving by a player medic |
| `Pay`, `PayTo`, `Reputation` | See above |
| `Ai` | The AI medic (see above). `Enabled = false` leaves only player medics and the respawn |
| `PanelPosition` | `right`, `left`, `top-left` or `top` |
| `LogHire`, `LogDuty`, `LogRevive`, `LogAi` | Discord log switches |

## Commands
`/medduty` goes on duty at a hospital and off duty anywhere. `/medaccept` (key G) takes the oldest open call; it does nothing while a page such as the phone is open. `/medcancel` hands it back.

## Exports
Client: `IsOnDuty()`. Server: `IsOnDuty(src)`, and `GetMedics()` with the server ids of the medics who are available.

## Database
None. Nothing to import. Duty is not kept after a logout or restart.

## Security
Job, duty, position, routing bucket, the patient's state and the time spent are checked on the server for every step. A call is closed before it is paid, so it cannot be paid twice.
The AI medic is run by the patient's own game, so the server only accepts its revive when the call was given to the AI at least `Ai.MinSeconds` ago and a ped with the right model, which is not a player, stands within 8 metres of the patient. A cheating client could still shorten the drive to that minimum.

## Notes
- Check in game: the hospital door, the two ambulance bays, and the AI medic's drive and walk.
- Languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

## Discord log
Uses the shared webhook system of rsg-core, channel `medic`. Set `set rsg_webhook_medic "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Events: `hire`, `duty`, `revive`, `ai` (`Config.LogHire`, `LogDuty`, `LogRevive`, `LogAi`). Use `/webhooktest medic` to check it.

## 1.1.0: job centre
With rsg-jobcentre running, signing up sends an application, and finished work counts for the weekly job report. Without it everything works as before. Requires rsg-core 2.16.0.

## Support
https://buymeacoffee.com/rexshack · https://rexshack.tebex.store
