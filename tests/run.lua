-- Run with Lua 5.4 from the resource root. No live server or inventory required.
local count = 0
local function eq(actual, expected, context)
    count = count + 1
    assert(actual == expected, ('%s: expected %s, got %s'):format(context, tostring(expected), tostring(actual)))
end

local function runtime(mode, setup)
    local events, commands, tasks, calls = {}, {}, {}, {}
    local env = setmetatable({
        calls = calls, commands = commands, events = events, tasks = tasks,
        now = 0, hp = 0, ped = 17, loaded = true, available = true,
        ESX = {}, source = 11,
    }, { __index = _G })
    env.RegisterNetEvent = function(key, fn) events[key] = fn end
    env.AddEventHandler = env.RegisterNetEvent
    env.RegisterNUICallback = env.RegisterNetEvent
    env.RegisterCommand = function(key, fn) commands[key] = fn end
    env.GetGameTimer = function() return env.now end
    env.DoesEntityExist = function(ped) return ped ~= 0 end
    env.GetEntityHealth = function() return env.hp end
    env.GetResourceState = function() return env.available and 'started' or 'missing' end
    env.GetCurrentResourceName = function() return 'jonathan_totem' end
    env.TriggerClientEvent = function(...) calls[#calls+1] = {...} end
    env.TriggerServerEvent = env.TriggerClientEvent
    env.SetTimeout = function(ms, fn) tasks[#tasks+1] = { ms, fn } end
    env.CreateThread = function(fn) env.loop = coroutine.wrap(fn) end
    env.Wait = coroutine.yield
    assert(loadfile('config.lua', 't', env))()
    if setup then setup(env) end
    assert(loadfile(mode .. '/main.lua', 't', env))()
    return env
end

local function character(identifier, stock)
    local item = { count = stock }
    local p = { identifier = identifier, item = item, group = 'user' }
    p.getInventoryItem = function(name)
        assert(name == 'totem')
        return item
    end
    p.removeInventoryItem = function(name, qty)
        assert(name == 'totem' and qty == 1)
        item.count = item.count - 1
    end
    p.getGroup = function() return p.group end
    return p
end

local function server(admin)
    local s = runtime('server', function(e)
        if admin then e.Config.TestCommand = 'sethp' end
    end)
    s.player = character('one', 3)
    s.ESX.GetPlayerFromId = function() return s.player end
    s.GetPlayerPed = function() return s.ped end
    s.check = s.events['jonathan_totem:check']
    s.sync = s.events['jonathan_totem:sync']
    return s
end

do
    local s = server()
    eq(s.commands.sethp, nil, 'test command disabled')
    s.hp = 101
    s.check(0, 'totem', 99)
    eq(s.player.item.count, 3, 'server health wins')
    s.hp, s.now = 100, 100
    s.check()
    eq(#s.calls, 0, 'throttle')
    s.now = 1000
    s.check()
    eq(s.player.item.count, 2, 'one item consumed')
    eq(s.calls[1][1], 'esx_ambulancejob:revive', 'ambulance integration')
    eq(s.calls[1][2], 11, 'event recipient')
    eq(s.calls[2][3], 'protect', 'protection')
    eq(s.calls[2][4], 15000, 'duration')
    eq(s.tasks[1][1], 195000, 'lease duration')
    s.now = 2000
    s.check()
    s.sync()
    eq(#s.calls, 2, 'no replay while protected')
    s.now = 16000
    s.check()
    eq(s.calls[3][3], 'cooldown', 'cooldown')
    eq(s.calls[3][4], 180000, 'cooldown length')
    s.events.playerDropped()
    s.player = character('one', 2)
    s.now = 195999
    s.sync()
    s.check()
    eq(s.calls[#s.calls][4], 1, 'reconnect honors cooldown')
    eq(s.player.item.count, 2, 'cooldown blocks debit')
    s.now = 196999
    s.check()
    eq(s.player.item.count, 1, 'expired lease permits use')
    s.tasks[1][2]()
    s.now = 198000
    s.check()
    eq(s.player.item.count, 1, 'stale timeout cannot release new lease')
end

do
    local s = server()
    s.ped = 0
    s.check()
    eq(#s.calls, 0, 'missing ped')
    s.now, s.ped, s.available = 1000, 17, false
    s.check()
    eq(s.player.item.count, 3, 'missing revival dependency')
    s.now, s.available, s.player.item.count = 2000, true, 0
    s.check()
    eq(s.calls[1][3], 'empty', 'empty inventory')
    s.now, s.player.item.count = 3000, 1
    s.player.removeInventoryItem = function() end
    s.check()
    eq(s.calls[2][3], 'empty', 'unchanged count')
    s.now, s.player = 4000, nil
    s.check()
    eq(#s.calls, 2, 'missing ESX player')
    s.now, s.player = 5000, character('one', 1)
    local remove = s.player.removeInventoryItem
    s.player.removeInventoryItem = function(...)
        s.now = 7500
        s.check()
        remove(...)
    end
    s.check()
    eq(s.player.item.count, 0, 'reentrant inventory callback')
    eq(#s.calls, 4, 'one activation only')
    s.events.playerDropped()
    s.player = character('two', 2)
    s.check()
    eq(s.player.item.count, 1, 'source reuse does not transfer cooldown')
end

do
    local s = server(true)
    s.commands.sethp(11, {'0'})
    eq(#s.calls, 0, 'admin only')
    s.player.group = 'admin'
    for _, hp in ipairs({'-1', '0.5', '201', 'bad'}) do s.commands.sethp(11, {hp}) end
    eq(#s.calls, 0, 'valid integer required')
    s.commands.sethp(11, {'100'})
    eq(s.calls[1][3], 100, 'test health')
end

do
    local s = server()
    s.Config.TriggerHealth, s.hp = 130, 125
    s.check()
    eq(#s.calls, 1, 'living player bypasses revive')
    eq(s.calls[1][3], 'protect', 'early protection')
    s.events.playerDropped()
    s.player = character('one', 2)
    s.now = 3000
    s.sync()
    eq(s.calls[2][3], 'cooldown', 'reconnect never grants a second heal')
    eq(s.calls[2][4], 192000, 'full lockout includes unspent protection')
end

local function client()
    local c = runtime('client')
    c.messages, c.invincible = {}, {}
    c.heals, c.released, c.stops, c.loads = 0, 0, 0, 0
    c.source = 65535
    c.ESX.IsPlayerLoaded = function() return c.loaded end
    c.PlayerPedId = function() return c.ped end
    c.PlayerId = function() return 1 end
    c.GetPlayerInvincible = function() return c.privileged end
    c.GetEntityCanBeDamaged = function() return true end
    c.IsEntityDead = function() return c.hp == 0 end
    c.GetEntityMaxHealth = function() return 200 end
    c.SetEntityHealth = function(_, hp) c.hp, c.heals = hp, c.heals+1 end
    c.SetEntityInvincible = function(ped, on) c.invincible[ped] = on end
    c.GetEntityCoords = function() return {x = 0, y = 0, z = 0} end
    c.StopEntityFire = function() end
    c.ClearPedBloodDamage = function() end
    c.RequestNamedPtfxAsset = function() c.loads = c.loads+1 end
    c.HasNamedPtfxAssetLoaded = function() return c.asset end
    c.UseParticleFxAssetNextCall = function() end
    c.StartParticleFxLoopedAtCoord = function() return 123 end
    c.StopParticleFxLooped = function(handle) assert(handle == 123) c.stops = c.stops+1 end
    c.RemoveNamedPtfxAsset = function() c.released = c.released+1 end
    c.exports = { hrs_zombies_V2 = { setProtectionTime = function(_, seconds) c.zombie = seconds end } }
    c.SendNUIMessage = function(msg) c.messages[#c.messages+1] = msg end
    c.state = c.events['jonathan_totem:state']
    c.advance = function(ms) c.now = (c.now + ms) & 0xffffffff return c.loop() end
    c.last = function() return c.messages[#c.messages] end
    return c
end

do
    local c = client()
    c.now = 0xffffff00
    c.loop()
    eq(c.calls[1][1], 'jonathan_totem:sync', 'sync at login')
    eq(c.calls[2][1], 'jonathan_totem:check', 'health check')
    c.advance(200)
    eq(#c.calls, 2, 'quiet while pending')
    c.advance(1300)
    eq(#c.calls, 3, 'bounded retry after timer wrap')
    c.state('empty')
    c.advance(3000)
    eq(#c.calls, 3, 'no repeated requests while down')
    c.hp = 200
    c.advance(200)
    c.hp = 0
    c.advance(200)
    eq(#c.calls, 4, 'request after new health drop')
    c.source = 0
    c.state('protect', 15000)
    eq(c.last(), nil, 'ignore locally forged event')
    c.source = 65535
    c.state('protect', 15000)
    eq(c.last().action, 'protect', 'protection HUD')
    eq(c.heals, 0, 'let ambulance finish reviving first')
    c.hp, c.asset = 150, true
    c.advance(1000)
    eq(c.invincible[17], true, 'revived ped protected')
    eq(c.heals, 1, 'full health once')
    eq(c.zombie, 14, 'optional integration uses remaining time')
    c.advance(5000)
    eq(c.stops, 1, 'particle stopped independently')
    c.events.ready({}, function(reply) eq(reply.ok, true, 'ready acknowledged') end)
    eq(c.last().remaining, 9000, 'HUD resync uses remaining time')
    c.advance(9000)
    eq(c.invincible[17], false, 'protection released')
    eq(c.last().action, 'cooldown', 'cooldown HUD')
    eq(c.last().duration, 180000, 'full cooldown')
    c.advance(180000)
    eq(c.last().action, 'hide', 'HUD hidden')
    eq(c.heals, 1, 'no heal on expiry')
end

do
    local c = client()
    c.hp, c.available = 150, false
    c.loop()
    c.state('protect', 15000)
    c.advance(2100)
    eq(c.released, 1, 'asset load deadline')
    eq(c.zombie, nil, 'optional dependency absent')
    c.ped = 18
    c.advance(100)
    eq(c.invincible[17], false, 'old ped released')
    eq(c.invincible[18], true, 'new ped protected')
    eq(c.heals, 1, 'no second heal after ped change')
    c.events.onResourceStop('other')
    eq(c.invincible[18], true, 'unrelated stop')
    c.events.onClientResourceStop('jonathan_totem')
    c.events.onResourceStop('jonathan_totem')
    eq(c.invincible[18], false, 'stop releases protection')
    eq(c.last().action, 'hide', 'stop hides UI')
    eq(c.released, 2, 'asset release idempotent')
end

do
    local c = client()
    c.hp, c.privileged = 180, true
    c.Config.ParticleDuration = 0
    c.loop()
    c.state('protect', 15000)
    c.events['esx:onPlayerLogout']()
    eq(c.invincible[17], nil, 'preexisting invincibility left alone')
    eq(c.loads, 0, 'particles disabled')
    eq(c.last().action, 'hide', 'logout clears UI')
    c.state('protect', 15000)
    eq(c.last().action, 'hide', 'stale activation after logout')
    c.advance(1000)
    c.state('cooldown', 92000)
    eq(c.last().remaining, 92000, 'remaining cooldown restored')
    c.advance(92000)
    eq(c.last().action, 'hide', 'restored cooldown expired')
end

do
    local c = client()
    c.hp, c.privileged = 180, true
    c.loop()
    c.state('protect', 15000)
    c.privileged = false
    c.advance(500)
    eq(c.invincible[17], true, 'protection continues after spawn immunity')
    c.advance(15500)
    eq(c.invincible[17], false, 'timer releases totem immunity')
    eq(c.last().remaining, 179000, 'late tick does not lengthen cooldown')
end

do
    local c = client()
    c.loop()
    c.state('protect', 15000)
    local requests = #c.calls
    c.advance(15000)
    c.advance(180000)
    c.advance(2000)
    eq(#c.calls, requests, 'failed respawn never spends another item on the same death')
    eq(c.heals, 0, 'no health writes to dead ped')
    c.hp = 200
    c.advance(200)
    c.hp = 0
    c.advance(200)
    eq(#c.calls, requests + 1, 'new down after recovery can trigger again')
end

print(('%d totem checks passed'):format(count))
