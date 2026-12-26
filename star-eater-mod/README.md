# Star-Eater

A boss mod for Minecraft Java 1.20.1 on Forge, animated with GeckoLib. An eldritch alien falls into the Overworld, eats the
terrain and grows from 10 to 50 blocks tall.

**It destroys the map for good. Try it in a test world or make a backup first.**

## Install

Put these in the `mods` folder, on the client and on the server:

- `star-eater-forge-1.20.1-1.0.0.jar`
- GeckoLib for Forge 1.20.1 (tested with 4.8.6)

Forge 47.4 or newer is required (tested with 47.4.32).

## Try it

```
/summon stareater:star_eater ~ ~ ~ {Stage:1}
/summon stareater:star_eater ~ ~ ~ {Stage:3}
/data merge entity @e[type=stareater:star_eater,limit=1] {Stage:2}
/kill @e[type=stareater:star_eater]
```

There is also a spawn egg. On its own, one falls near a player at night from day 5 on (2% chance every 30 seconds), and never
while another one is alive.

## The fight

| Stage | Height | Health | Blocks eaten | What is new |
| --- | --- | --- | --- | --- |
| 1 | 10 blocks | 300 | 0 | Eating aura, tentacle slam |
| 2 | 25 blocks | 600 | 1,000 | Gravity well, gravity surge |
| 3 | 50 blocks | 1,000 | 8,000 | Laser that erases whole chunks down to bedrock |

- It heals 1 health for every block that reaches the core.
- Deal 8% of its maximum health quickly and it is stunned for 5 seconds: it stops eating, drops the blocks in the air and
  takes 1.5 times the damage. The open maw and the core take the most damage.
- Sneaking on the ground weakens the pull.
- Chests and other blocks that hold items are not eaten by the aura unless you turn that on. The slam and the laser follow
  the same rule.
- The `mobGriefing` game rule turns off all block damage.

## Settings

`config/stareater-common.toml`: natural spawning, aura radius and speed, healing, growth thresholds, the laser and all
performance limits.

## Performance

- Blocks are erased in batches, straight in the chunk data, with a limit per tick on both the count and the time.
- The limits shrink by themselves when the server is slow.
- At most 100 flying block entities per boss. Blocks over the limit are eaten without the flight.
- Bedrock, barriers and other unbreakable blocks are skipped. Add more to the block tag `stareater:devour_immune`.
- It never loads or generates chunks.

## Build

```
./gradlew build
```

Needs Java 17. The jar ends up in `build/libs`. `tools/generate_assets.py` rebuilds the model, animations and textures, and
needs Python with Pillow and NumPy.
