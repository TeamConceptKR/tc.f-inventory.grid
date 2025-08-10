fx_version 'cerulean'
game 'gta5'
name 'tc.f-inventory.grid'
description 'Grid-based inventory system foundation.'
author 'TeamConceptKR'
version '0.1.0'

lua54 'yes'

dependency 'tc.d-core.developmentkits'
dependency 'tc.d-core.systemframework'
dependency 'tc.d-core.interfacebuilder'

dependencies { 'tc.d-database.ext-oxmysql' }

server_script "@tc.d-database.ext-oxmysql/lib/MySQL.lua"

shared_scripts { 'shared/items.lua', 'shared/config.lua' }
server_scripts { 'server/**.lua' }
client_scripts { 'client/**.lua' }

-- Serve embedded UI assets (icons) for use inside BDUK NUI via nui:// or cfx-nui
files { 'ui/**/*' }
