fx_version 'cerulean'
game 'gta5'
name 'rsg-medic'
author 'RexShack'
version '1.1.0'
repository 'https://github.com/Rexshack-FiveM/rsg-medic'
description 'RSG medic job for FiveM for GTA V Enhanced: players revive the fallen, and an AI medic comes when no player medic is on duty'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua' }
client_scripts { 'client/main.lua', 'client/ai.lua' }
server_scripts { '@rsg-core/shared/economy.lua', '@rsg-core/shared/employment.lua', 'server/main.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core' }
