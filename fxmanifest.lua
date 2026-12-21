fx_version 'cerulean'
game 'gta5'

author 'jonathan0626'
description 'Automatic ESX revival with timed protection and a character cooldown'

dependencies {
    '/onesync',
    'es_extended',
    'esx_ambulancejob',
}

shared_scripts {
    '@es_extended/imports.lua',
    'config.lua',
}
server_script 'server/main.lua'
client_script 'client/main.lua'

ui_page 'html/index.html'
nui_callback_strict_mode 'true'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/totem.png',
}
