package dev.stareater.entity;

import dev.stareater.StarEaterConfig;

/** The three growth stages and the numbers that change between them. */
public enum GrowthStage {

    //   height  health  damage  speed  aura x  per pulse  hardness  pull radius  pull
    SEED(10.0F, 300.0D, 8.0D, 0.22D, 1.0F, 6, 5.0F, 0.0D, 0.0F),
    WELL(25.0F, 600.0D, 14.0D, 0.28D, 1.6F, 12, 25.0F, 32.0D, 0.09F),
    DEVOURER(50.0F, 1000.0D, 20.0D, 0.34D, 2.4F, 20, 60.0F, 52.0D, 0.12F);

    private final float height;
    private final double maxHealth;
    private final double attackDamage;
    private final double speed;
    private final float auraScale;
    private final int blocksPerPulse;
    private final float maxHardness;
    private final double gravityRadius;
    private final float gravityStrength;

    GrowthStage(float height, double maxHealth, double attackDamage, double speed, float auraScale, int blocksPerPulse,
                float maxHardness, double gravityRadius, float gravityStrength) {
        this.height = height;
        this.maxHealth = maxHealth;
        this.attackDamage = attackDamage;
        this.speed = speed;
        this.auraScale = auraScale;
        this.blocksPerPulse = blocksPerPulse;
        this.maxHardness = maxHardness;
        this.gravityRadius = gravityRadius;
        this.gravityStrength = gravityStrength;
    }

    public static GrowthStage byIndex(int index) {
        GrowthStage[] all = values();
        return all[Math.max(0, Math.min(index, all.length - 1))];
    }

    /** The stage that this many eaten blocks earns. */
    public static GrowthStage forBlocksEaten(int blocks) {
        int second = StarEaterConfig.STAGE_2_BLOCKS.get();
        // A stage 3 threshold set below stage 2 in the config would skip a stage, so never let it.
        int third = Math.max(second + 1, StarEaterConfig.STAGE_3_BLOCKS.get());
        if (blocks >= third) {
            return DEVOURER;
        }
        return blocks >= second ? WELL : SEED;
    }

    public int blocksRequired() {
        return switch (this) {
            case SEED -> 0;
            case WELL -> StarEaterConfig.STAGE_2_BLOCKS.get();
            case DEVOURER -> Math.max(StarEaterConfig.STAGE_2_BLOCKS.get() + 1, StarEaterConfig.STAGE_3_BLOCKS.get());
        };
    }

    public int number() {
        return ordinal() + 1;
    }

    public boolean atLeast(GrowthStage other) {
        return ordinal() >= other.ordinal();
    }

    public float height() {
        return height;
    }

    public double maxHealth() {
        return maxHealth;
    }

    public double attackDamage() {
        return attackDamage;
    }

    public double speed() {
        return speed;
    }

    public int auraRadius() {
        return Math.round(StarEaterConfig.AURA_RADIUS.get() * auraScale);
    }

    public int blocksPerPulse() {
        return blocksPerPulse;
    }

    /** Blocks harder than this resist the aura. Stone is 1.5, deepslate 3, obsidian 50. */
    public float maxHardness() {
        return maxHardness;
    }

    public double gravityRadius() {
        return gravityRadius;
    }

    public float gravityStrength() {
        return gravityStrength;
    }
}
