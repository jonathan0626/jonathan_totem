Config = {
    ItemName = 'totem',
    TriggerHealth = 100,       -- Raw ped health. The default targets a downed player.
    InvincibleTime = 15000,    -- All durations are in milliseconds.
    CooldownTime = 180000,     -- Starts after protection expires.

    ParticleDict = 'scr_rcbarry2',
    ParticleName = 'scr_clown_appears',
    ParticleDuration = 5000,   -- Set to 0 to disable the visual effect.
    ZombieProtection = true,  -- Optional. Only used when hrs_zombies_V2 is running.

    TestCommand = false,      -- Set to 'sethp' on a development server only.
    TestGroup = 'admin',
}

local function bounded(value, min, max)
    return type(value) == 'number' and math.tointeger(value) and value >= min and value <= max
end

assert(type(Config.ItemName) == 'string' and Config.ItemName:match('%S'), 'Invalid ItemName')
assert(bounded(Config.TriggerHealth, 0, 199), 'TriggerHealth must be 0–199')
assert(bounded(Config.InvincibleTime, 1000, 3600000), 'Invalid InvincibleTime')
assert(bounded(Config.CooldownTime, 1000, 86400000), 'Invalid CooldownTime')
assert(bounded(Config.ParticleDuration, 0, 3600000), 'Invalid ParticleDuration')
if Config.ParticleDuration > 0 then
    assert(type(Config.ParticleDict) == 'string' and Config.ParticleDict:match('%S'), 'Invalid ParticleDict')
    assert(type(Config.ParticleName) == 'string' and Config.ParticleName:match('%S'), 'Invalid ParticleName')
end
assert(type(Config.ZombieProtection) == 'boolean', 'Invalid ZombieProtection')
assert(Config.TestCommand == false or
    (type(Config.TestCommand) == 'string' and Config.TestCommand:match('^[%w_-]+$')), 'Invalid TestCommand')
if Config.TestCommand then
    assert(type(Config.TestGroup) == 'string' and Config.TestGroup:match('%S'), 'Invalid TestGroup')
end
