package dev.stareater.world;

import dev.stareater.StarEaterConfig;
import dev.stareater.entity.DevouredBlockEntity;
import dev.stareater.entity.GrowthStage;
import dev.stareater.entity.StarEaterEntity;
import it.unimi.dsi.fastutil.longs.LongArrayList;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.level.block.RenderShape;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraftforge.event.ForgeEventFactory;

/**
 * The world-eating aura. Every pulse (10 ticks by default) it finds loose blocks in a sphere around the core, erases
 * them in one batch and launches each one as a falling block that flies into the core.
 *
 * <p>A block is loose when it is breakable, not too hard for the current stage, and has at least one open face.
 */
public final class WorldEatingAura {

    private static final int STARVING_AFTER_PULSES = 6;
    private static final Direction[] DIRECTIONS = Direction.values();

    private final StarEaterEntity boss;
    private final List<DevouredBlockEntity> inFlight = new ArrayList<>();
    private final LongArrayList picked = new LongArrayList();
    private final BlockPos.MutableBlockPos cursor = new BlockPos.MutableBlockPos();
    private final BlockPos.MutableBlockPos neighbor = new BlockPos.MutableBlockPos();

    /** Where the next pulse resumes. A big sphere takes several pulses to scan once. */
    private int scanIndex;
    private int hungryPulses;

    public WorldEatingAura(StarEaterEntity boss) {
        this.boss = boss;
    }

    public void tick(boolean canEat) {
        if (this.boss.tickCount % StarEaterConfig.AURA_INTERVAL.get() != 0) {
            return;
        }
        this.inFlight.removeIf(block -> block.isRemoved() || block.getEater() != this.boss);
        ServerLevel level = (ServerLevel) this.boss.level();
        if (canEat && ForgeEventFactory.getMobGriefingEvent(level, this.boss)) {
            pulse(level);
        }
    }

    /** True after several pulses in a row found almost nothing, which tells the boss to move on. */
    public boolean isStarving() {
        return this.hungryPulses >= STARVING_AFTER_PULSES;
    }

    /** Starts again from the core. Call after moving. */
    public void resetScan() {
        this.scanIndex = 0;
        this.hungryPulses = 0;
    }

    private void pulse(ServerLevel level) {
        GrowthStage stage = this.boss.getStage();
        TerrainBatcher batcher = TerrainBatcher.get(level);
        int quota = batcher.scaleToServerLoad(stage.blocksPerPulse());

        findLooseBlocks(level, batcher, stage, quota);
        this.hungryPulses = this.picked.size() * 3 < quota ? this.hungryPulses + 1 : 0;

        int flightLimit = StarEaterConfig.MAX_FLYING_BLOCKS.get();
        batcher.eraseNow(this.picked, (pos, state) -> {
            if (this.inFlight.size() < flightLimit && state.getRenderShape() == RenderShape.MODEL) {
                this.inFlight.add(DevouredBlockEntity.launch(level, pos, state, this.boss));
            } else {
                this.boss.consumeBlock(state); // over the entity limit, or nothing to draw: eaten without the flight
            }
        });
    }

    private void findLooseBlocks(ServerLevel level, TerrainBatcher batcher, GrowthStage stage, int quota) {
        this.picked.clear();
        int[] sphere = SphereOffsets.of(stage.auraRadius());
        BlockPos center = BlockPos.containing(this.boss.getCorePosition(1.0F));
        float maxHardness = stage.maxHardness();
        int scans = Math.min(sphere.length, StarEaterConfig.MAX_SCANS_PER_PULSE.get());

        for (int i = 0; i < scans && this.picked.size() < quota; i++) {
            if (this.scanIndex >= sphere.length) {
                this.scanIndex = 0;
            }
            int offset = sphere[this.scanIndex++];
            this.cursor.setWithOffset(center, SphereOffsets.x(offset), SphereOffsets.y(offset), SphereOffsets.z(offset));
            LevelChunk chunk = batcher.loadedChunk(this.cursor);
            if (chunk == null || level.isOutsideBuildHeight(this.cursor)) {
                continue;
            }
            BlockState state = chunk.getBlockState(this.cursor);
            if (DevourRules.canDevour(level, this.cursor, state, maxHardness) && hasOpenFace(batcher)) {
                this.picked.add(this.cursor.asLong());
            }
        }
    }

    private boolean hasOpenFace(TerrainBatcher batcher) {
        for (Direction direction : DIRECTIONS) {
            this.neighbor.setWithOffset(this.cursor, direction);
            LevelChunk chunk = batcher.loadedChunk(this.neighbor);
            if (chunk != null && !chunk.getBlockState(this.neighbor).canOcclude()) {
                return true;
            }
        }
        return false;
    }
}
