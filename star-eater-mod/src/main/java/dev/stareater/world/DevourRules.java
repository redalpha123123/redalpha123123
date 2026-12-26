package dev.stareater.world;

import dev.stareater.StarEaterConfig;
import dev.stareater.StarEaterMod;
import net.minecraft.core.BlockPos;
import net.minecraft.core.registries.Registries;
import net.minecraft.tags.TagKey;
import net.minecraft.world.level.BlockGetter;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.state.BlockState;

/** The one place that decides whether a block may be destroyed. */
public final class DevourRules {

    /** Add blocks to data/stareater/tags/blocks/devour_immune.json in a data pack to protect them. */
    public static final TagKey<Block> DEVOUR_IMMUNE = TagKey.create(Registries.BLOCK, StarEaterMod.id("devour_immune"));

    /** Bedrock, barriers and every other unbreakable block report a negative hardness, so they are always skipped. */
    public static boolean canDevour(BlockGetter level, BlockPos pos, BlockState state, float maxHardness) {
        if (state.isAir()) {
            return false;
        }
        float hardness = state.getDestroySpeed(level, pos);
        if (hardness < 0.0F || hardness > maxHardness) {
            return false;
        }
        if (state.hasBlockEntity() && !StarEaterConfig.DEVOUR_BLOCK_ENTITIES.get()) {
            return false;
        }
        return !state.is(DEVOUR_IMMUNE);
    }

    private DevourRules() {
    }
}
