local locks, lastCheck, lastSync = {}, {}, {}
local window = Config.InvincibleTime + Config.CooldownTime

local function throttled(clock, id)
    local now = GetGameTimer()
    if clock[id] and ((now - clock[id]) & 0xffffffff) < 1000 then return true end
    clock[id] = now
    return false
end

local function report(id, state, remaining)
    TriggerClientEvent('jonathan_totem:state', id, state, remaining)
end

-- One lease per ESX character. Reconnecting cannot replay a revive or a heal.
local function locked(player, id)
    local key = player.identifier
    local lock = locks[key]
    if not lock then return false end
    if not lock.start then return true end -- An inventory adapter may yield.
    local remaining = window - ((GetGameTimer() - lock.start) & 0xffffffff)
    if remaining <= 0 then
        locks[key] = nil
        return false
    end
    if remaining <= Config.CooldownTime or lock.owner ~= player then
        report(id, 'cooldown', remaining)
    end
    return true
end

local function downed(id)
    local ped = GetPlayerPed(id)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    local hp = GetEntityHealth(ped)
    return hp >= 0 and hp <= Config.TriggerHealth
end

local function consume(player, id)
    local before = player.getInventoryItem(Config.ItemName)
    local count = before and before.count
    if type(count) ~= 'number' or count < 1 then return 'empty' end
    if ESX.GetPlayerFromId(id) ~= player or not downed(id) then return end

    -- ESX can mutate the returned item in place and may return nil on success.
    local removed = player.removeInventoryItem(Config.ItemName, 1)
    local after = player.getInventoryItem(Config.ItemName)
    if removed ~= false and (after and after.count or 0) == count - 1 then return 'used' end
end

RegisterNetEvent('jonathan_totem:sync', function()
    local id = source
    if throttled(lastSync, id) then return end
    local player = ESX.GetPlayerFromId(id)
    if player and player.identifier then locked(player, id) end
end)

RegisterNetEvent('jonathan_totem:check', function()
    local id = source
    if throttled(lastCheck, id) then return end
    local player = ESX.GetPlayerFromId(id)
    if not player or not player.identifier or locked(player, id) or not downed(id) then return end
    if GetResourceState('esx_ambulancejob') ~= 'started' then return end

    local key, lock = player.identifier, {}
    locks[key] = lock
    local ok, result = pcall(consume, player, id)
    if not ok or result ~= 'used' then
        locks[key] = nil
        if not ok then print('[jonathan_totem] Inventory adapter failed. Check the item configuration.') end
        if ESX.GetPlayerFromId(id) == player then report(id, 'empty') end
        return
    end

    lock.start, lock.owner = GetGameTimer(), player
    SetTimeout(window, function()
        if locks[key] == lock then locks[key] = nil end
    end)
    if ESX.GetPlayerFromId(id) ~= player then return end
    -- A custom threshold above 100 can activate while a player is still alive.
    local ped = GetPlayerPed(id)
    if ped and ped ~= 0 and DoesEntityExist(ped) and GetEntityHealth(ped) <= 100 then
        TriggerClientEvent('esx_ambulancejob:revive', id)
    end
    report(id, 'protect', Config.InvincibleTime)
end)

AddEventHandler('playerDropped', function()
    local id = source
    lastCheck[id], lastSync[id] = nil, nil
end)

if Config.TestCommand then
    RegisterCommand(Config.TestCommand, function(id, args)
        local player = ESX.GetPlayerFromId(id)
        if not player or player.getGroup() ~= Config.TestGroup then return end
        local hp = tonumber(args[1])
        if hp and math.tointeger(hp) and hp >= 0 and hp <= 200 then
            TriggerClientEvent('jonathan_totem:testHealth', id, hp)
        end
    end, false)
end
