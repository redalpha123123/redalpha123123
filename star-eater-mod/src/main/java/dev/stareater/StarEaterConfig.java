package dev.stareater;

import net.minecraftforge.common.ForgeConfigSpec;

/** Everything a server owner may want to tune. Written to config/stareater-common.toml. */
public final class StarEaterConfig {

    public static final ForgeConfigSpec SPEC;

    // Spawning
    public static final ForgeConfigSpec.BooleanValue NATURAL_SPAWNING;
    public static final ForgeConfigSpec.IntValue FIRST_SPAWN_DAY;
    public static final ForgeConfigSpec.DoubleValue SPAWN_CHANCE;
    public static final ForgeConfigSpec.IntValue RESPAWN_COOLDOWN_DAYS;

    // World-eating aura
    public static final ForgeConfigSpec.IntValue AURA_INTERVAL;
    public static final ForgeConfigSpec.IntValue AURA_RADIUS;
    public static final ForgeConfigSpec.DoubleValue HEAL_PER_BLOCK;
    public static final ForgeConfigSpec.BooleanValue DEVOUR_BLOCK_ENTITIES;

    // Growth
    public static final ForgeConfigSpec.IntValue STAGE_2_BLOCKS;
    public static final ForgeConfigSpec.IntValue STAGE_3_BLOCKS;

    // Star beam
    public static final ForgeConfigSpec.BooleanValue BEAM_VAPORIZES_CHUNKS;
    public static final ForgeConfigSpec.IntValue BEAM_CHUNKS_PER_SHOT;

    // Performance
    public static final ForgeConfigSpec.IntValue MAX_FLYING_BLOCKS;
    public static final ForgeConfigSpec.IntValue MAX_SCANS_PER_PULSE;
    public static final ForgeConfigSpec.IntValue MAX_REMOVALS_PER_TICK;
    public static final ForgeConfigSpec.IntValue MAX_MILLIS_PER_TICK;

    static {
        ForgeConfigSpec.Builder b = new ForgeConfigSpec.Builder();

        b.push("spawning");
        NATURAL_SPAWNING = b.comment("Let a Star-Eater fall into the Overworld on its own at night.")
                .define("naturalSpawning", true);
        FIRST_SPAWN_DAY = b.comment("The first in-game day on which one can appear.")
                .defineInRange("firstSpawnDay", 5, 0, 100_000);
        SPAWN_CHANCE = b.comment("Chance per roll. There is one roll every 30 seconds at night, about 17 per night.")
                .defineInRange("spawnChance", 0.02D, 0.0D, 1.0D);
        RESPAWN_COOLDOWN_DAYS = b.comment("In-game days after a Star-Eater dies before the next can appear.")
                .defineInRange("respawnCooldownDays", 5, 0, 100_000);
        b.pop();

        b.push("aura");
        AURA_INTERVAL = b.comment("Ticks between pulses of the world-eating aura.")
                .defineInRange("interval", 10, 1, 200);
        AURA_RADIUS = b.comment("Aura radius in blocks at stage 1. Stage 2 uses 1.6x and stage 3 uses 2.4x, so the",
                        "aura still reaches the ground as the core rises.")
                .defineInRange("radius", 15, 4, 24);
        HEAL_PER_BLOCK = b.comment("Health restored for each block that reaches the core.")
                .defineInRange("healPerBlock", 1.0D, 0.0D, 100.0D);
        DEVOUR_BLOCK_ENTITIES = b.comment("Also eat chests, furnaces and other blocks that hold data. Their contents are destroyed.")
                .define("devourBlockEntities", false);
        b.pop();

        b.push("growth");
        STAGE_2_BLOCKS = b.comment("Blocks eaten to reach stage 2 (25 blocks tall).")
                .defineInRange("stage2Blocks", 1_000, 1, 10_000_000);
        STAGE_3_BLOCKS = b.comment("Blocks eaten to reach stage 3 (50 blocks tall).")
                .defineInRange("stage3Blocks", 8_000, 1, 10_000_000);
        b.pop();

        b.push("beam");
        BEAM_VAPORIZES_CHUNKS = b.comment("Whole chunks the beam lingers on are erased down to bedrock.",
                        "When false the beam only carves a trench.")
                .define("vaporizeChunks", true);
        BEAM_CHUNKS_PER_SHOT = b.comment("The most chunks one shot can erase.")
                .defineInRange("chunksPerShot", 3, 1, 16);
        b.pop();

        b.push("performance");
        MAX_FLYING_BLOCKS = b.comment("Falling-block entities one Star-Eater may have in the air. Blocks over the limit are",
                        "eaten straight away without an entity.")
                .defineInRange("maxFlyingBlocks", 100, 0, 1_000);
        MAX_SCANS_PER_PULSE = b.comment("Positions one aura pulse may look at. A larger sphere is scanned over several pulses.")
                .defineInRange("maxScansPerPulse", 6_000, 256, 200_000);
        MAX_REMOVALS_PER_TICK = b.comment("Queued blocks the beam and slam may erase per tick, per dimension.",
                        "Drops to a half or a quarter by itself when the server is slow.")
                .defineInRange("maxRemovalsPerTick", 1_024, 16, 65_536);
        MAX_MILLIS_PER_TICK = b.comment("Hard time limit in milliseconds for queued removals each tick.")
                .defineInRange("maxMillisPerTick", 5, 1, 45);
        b.pop();

        SPEC = b.build();
    }

    private StarEaterConfig() {
    }
}
