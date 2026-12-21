local active, guard, loaded, stopped, awaitingRecovery
local attempts, lastTry = 0, nil

local function elapsed(start)
    return (GetGameTimer() - start) & 0xffffffff
end

local function remaining()
    return math.max(0, active.initial - elapsed(active.start))
end

local function render()
    if not active then return SendNUIMessage({ action = 'hide' }) end
    SendNUIMessage({ action = active.action, duration = active.duration, remaining = remaining() })
end

RegisterNUICallback('ready', function(_, cb)
    render()
    cb({ ok = true })
end)

local function clearParticle()
    if guard.particle then StopParticleFxLooped(guard.particle, false) end
    if guard.requested then RemoveNamedPtfxAsset(Config.ParticleDict) end
    guard.particle, guard.requested = nil, nil
end

local function release()
    if not guard then return end
    clearParticle()
    if guard.owns and DoesEntityExist(guard.ped) then
        SetEntityInvincible(guard.ped, false)
    end
    guard = nil
end

local function reset(leaving)
    release()
    if leaving then awaitingRecovery = false end
    active, attempts, lastTry = nil, 0, nil
    render()
end

-- Poll only during protection. Slow or missing particle assets never extend it.
local function particles()
    local age = elapsed(guard.start)
    if age >= Config.ParticleDuration then
        if guard.requested then clearParticle() end
        return
    end
    if guard.started then return end
    if not guard.requested then
        RequestNamedPtfxAsset(Config.ParticleDict)
        guard.requested = true
    end
    if HasNamedPtfxAssetLoaded(Config.ParticleDict) then
        UseParticleFxAssetNextCall(Config.ParticleDict)
        local pos = GetEntityCoords(guard.ped)
        guard.particle = StartParticleFxLoopedAtCoord(Config.ParticleName, pos.x, pos.y,
            pos.z + 1.0, 0.0, 0.0, 0.0, 1.5, false, false, false, false)
        guard.started = true
    elseif age >= 2000 then
        guard.started = true
        clearParticle()
    end
end

local function protect()
    local ped = PlayerPedId()
    if guard and guard.ped ~= ped then release() end
    -- ESX may fade the screen and resurrect the player on a new ped.
    if not DoesEntityExist(ped) or IsEntityDead(ped) then return end
    awaitingRecovery = false
    if not guard then
        guard = { ped = ped, start = GetGameTimer() }
        if not active.healed then
            active.healed = true
            StopEntityFire(ped)
            SetEntityHealth(ped, GetEntityMaxHealth(ped))
            ClearPedBloodDamage(ped)
        end
    end
    -- Leave existing immunity alone. Take over only if spawn protection wears off.
    if not guard.owns and not GetPlayerInvincible(PlayerId()) and GetEntityCanBeDamaged(ped) then
        guard.owns = true
        SetEntityInvincible(ped, true)
    end
    particles()
    if not active.zombies and Config.ZombieProtection then
        active.zombies = true
        if GetResourceState('hrs_zombies_V2') == 'started' then
            pcall(function()
                exports['hrs_zombies_V2']:setProtectionTime(math.ceil(remaining() / 1000))
            end)
        end
    end
end

local function start(action, left)
    release()
    local duration = action == 'protect' and Config.InvincibleTime or Config.CooldownTime
    active = { action = action, start = GetGameTimer(), initial = left, duration = math.max(left, duration) }
    render()
    if action == 'protect' then protect() end
end

RegisterNetEvent('jonathan_totem:state', function(action, left)
    if source ~= 65535 or stopped or not loaded or not ESX.IsPlayerLoaded() then return end
    if action == 'empty' then
        attempts = 3
    elseif type(left) == 'number' and left > 0 then
        if action == 'protect' and not active then
            -- A custom ambulance resource can fail to respawn the player.
            -- Do not spend another item on the same uninterrupted death.
            awaitingRecovery = true
            start(action, left)
        elseif action == 'cooldown' and (not active or active.action == action) then
            start(action, left)
        end
    end
end)

local function check()
    local ped = PlayerPedId()
    if not DoesEntityExist(ped) then return end
    if GetEntityHealth(ped) > Config.TriggerHealth then
        attempts, lastTry, awaitingRecovery = 0, nil, false
    elseif not awaitingRecovery and attempts < 3 and (not lastTry or elapsed(lastTry) >= 1500) then
        -- Allow for OneSync replication lag, then wait for a fresh health drop.
        attempts, lastTry = attempts + 1, GetGameTimer()
        TriggerServerEvent('jonathan_totem:check')
    end
end

local function tick()
    if not ESX.IsPlayerLoaded() then
        if loaded then
            loaded = false
            reset(true)
        end
        return 1000
    end
    if not loaded then
        loaded = true
        TriggerServerEvent('jonathan_totem:sync')
    end
    if not active then
        check()
        return 200
    end
    local left = active.initial - elapsed(active.start)
    if left <= 0 then
        if active.action == 'protect' and left + Config.CooldownTime > 0 then
            start('cooldown', left + Config.CooldownTime)
        else
            reset()
        end
        return 100
    end
    if active.action == 'protect' then
        protect()
        return math.min(100, left)
    end
    return math.min(1000, left)
end

CreateThread(function()
    while not stopped do Wait(tick()) end
end)

AddEventHandler('esx:onPlayerLogout', function()
    loaded = false
    reset(true)
end)

local function cleanup(name)
    if stopped or name ~= GetCurrentResourceName() then return end
    stopped = true
    reset(true)
end
AddEventHandler('onResourceStop', cleanup)
AddEventHandler('onClientResourceStop', cleanup)

if Config.TestCommand then
    RegisterNetEvent('jonathan_totem:testHealth', function(hp)
        if source == 65535 then SetEntityHealth(PlayerPedId(), hp) end
    end)
end
