fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Azure'
description 'Az-Framework QBCore compatibility bridge'
version '1.0.0'

dependency 'Az-Framework'

shared_scripts {
  'shared/locale.lua',
}

server_scripts {
  'server.lua',
}

client_scripts {
  'client.lua',
}
