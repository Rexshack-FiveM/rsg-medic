# rsg-medic

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

A medic job with an AI medic as backup. When a player goes down, every medic on duty gets the call. When no player medic is on duty, an AI ambulance drives to the player and revives them.

## For the player who is down
Nothing to do: help is called automatically and a panel shows who is coming. The AI medic goes when
- no player medic is on duty (after 4 seconds),
- medics are on duty but nobody takes the call within 45 seconds, or
- the medic who took the call does not get there within 5 minutes.

The normal respawn at the hospital (rsg-core) stays available after its timer.

## For medics
1. Go to the **hospital** (Pillbox Hill) and sign up at the door. This makes EMS your working job; switch between jobs with `/jobs`.
2. Choose **Go on duty** at the door. An ambulance appears outside. Only medics on duty count as available.
3. A downed player shows on your map. Press **G** to take the call and follow the route.
4. Stand next to the patient and press **E** to revive them (8 seconds).
5. You are paid for every patient, more for a longer drive, and earn Citizen reputation. The same player pays once every 15 minutes.
6. Go off duty at the door, or anywhere with `/medduty`. `/medcancel` hands a call back. Lost your ambulance? Get another one at the door.

## Install
1. Requires rsg-core 2.12.0 or newer (it tells this resource when a player goes down). rsg-target, rsg-fuel, rsg-economy, rsg-reputation (1.2.5 adds the history text) and rsg-anticheat are used when they run. Add `ensure rsg-medic` to server.cfg after rsg-core.
2. No database tables and nothing to import. It uses the `ambulance` job rsg-core already has.

Settings: `shared/config.lua`. `Config.OpenHiring = false` stops players from signing up by themselves. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

See DOCS.md for details.

## Discord log
Uses the shared webhook system of rsg-core, channel `medic`. Set `set rsg_webhook_medic "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: new medics (`Config.LogHire`), going off duty with patients and earnings (`Config.LogDuty`), every revive by a medic (`Config.LogRevive`) and, off by default, by the AI medic (`Config.LogAi`).

## 1.1.0: job centre
With rsg-jobcentre running, signing up sends an application, and finished work counts for the weekly job report. Without it everything works as before. Requires rsg-core 2.16.0.

## Lights and siren
With rsg-sirens running: **Q** lights, **,** siren, **.** next tone, hold **E** for the air horn. Without it, the horn key switches lights and siren together.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
