<picture>
  <source media="(max-width: 640px)" srcset="./docs/images/cover-mobile.webp">
  <img src="./docs/images/cover.webp" width="100%" alt="Revival Totem for FiveM">
</picture>

<p align="center">
  <a href="#install">Install</a> &nbsp; · &nbsp;
  <a href="#configure">Configure</a> &nbsp; · &nbsp;
  <a href="#verify">Verify</a> &nbsp; · &nbsp;
  <a href="./html/totem.png">Inventory icon</a>
</p>

Carry a totem in your ESX inventory. When you go down, the server checks your health and consumes one totem to trigger a revive. You get a **15-second protection window** followed by a **3-minute cooldown**.

<picture>
  <source media="(max-width: 640px)" srcset="./docs/images/hud-mobile.webp">
  <img src="./docs/images/hud.webp" width="100%" alt="The jade protection timer switches to an amber cooldown timer.">
</picture>

The Traditional Chinese HUD stays out of the way while you play. It takes no keyboard or mouse focus and disappears when the cooldown ends. Nearby NPCs stay in place.

## Install

Requires FiveM with OneSync, ESX Legacy, an ESX-compatible inventory and [esx_ambulancejob](https://github.com/esx-framework/ESX-Legacy-Addons/tree/main/%5Besx_addons%5D/esx_ambulancejob).

1. [Download the resource](https://github.com/jonathan0626/jonathan_totem/archive/refs/heads/main.zip) and extract it as `resources/[local]/jonathan_totem`. Keep `fxmanifest.lua` at the root of that folder.
2. Register a passive item named `totem` in your inventory, or point `Config.ItemName` at an existing one. Use [totem.png](./html/totem.png) for the item artwork. No manual use action is needed.
3. Start the resource after your inventory and ambulance service in `server.cfg`.

```cfg
ensure es_extended
ensure esx_ambulancejob
ensure jonathan_totem
```

The inventory must expose `getInventoryItem` and `removeInventoryItem` on the ESX player. The server checks the count before and after removal. If you use a custom death system, verify its revive event in [server/main.lua](./server/main.lua) before granting items to players.

## Configure

Edit [config.lua](./config.lua). Times are in milliseconds.

| Setting | Default | Behavior |
| --- | --- | --- |
| `ItemName` | `totem` | Inventory key consumed on activation |
| `TriggerHealth` | `100` | Raw ped health threshold. Values above 100 allow an early heal while still alive. |
| `InvincibleTime` | `15000` | Protection window beginning at activation, including respawn time |
| `CooldownTime` | `180000` | Additional time before the same character can use another totem |
| `ParticleDuration` | `5000` | Set to `0` to disable particles |
| `ZombieProtection` | `true` | Sync the remaining protection time if `hrs_zombies_V2` is running |
| `TestCommand` | `false` | Optional admin health command for development servers |

**Reconnects.** The server keeps the remaining lockout for each character in memory. Rejoining during protection does not grant another revive. Restarting the resource or server clears these timers.

**Upgrading.** Replace the previous scripts together. OneSync is required for server-side health checks. The old `/sethp` command is disabled by default. The optional zombie integration can be left uninstalled.

## Verify

Run the automated checks with the default configuration, Lua 5.4 and Node.js 20 or later.

```sh
lua5.4 tests/run.lua
node --test tests/nui.test.cjs
```

The tests simulate FiveM, ESX and HUD callbacks. On a development server, give a character two totems and trigger a down. Check that one item remains, the HUD changes from protection to cooldown, and a reconnect preserves the remaining lockout. Repeat with an empty inventory to confirm normal ambulance behavior.

<p align="center">
  <a href="https://github.com/jonathan0626#fivem-scripts"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/all-mobile.svg"><img width="100%" src="./docs/images/j-tech/all.svg" alt="J-Tech Scripts — All 12 FiveM scripts"></picture></a><br>
  <a href="https://github.com/jonathan0626/jonathan_items"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/items-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/items.svg" alt="Item Packs — Preview and redeem"></picture></a><a href="https://github.com/jonathan0626/jonathan_squad"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/squad-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/squad.svg" alt="Squad HQ — Teams and rankings"></picture></a><a href="https://github.com/jonathan0626/jonathan_afk"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/afk-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/afk.svg" alt="AFK Rewards — Timed payouts"></picture></a>
</p>
