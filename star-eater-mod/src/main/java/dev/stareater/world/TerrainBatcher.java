package dev.stareater.world;

import dev.stareater.StarEaterConfig;
import dev.stareater.StarEaterMod;
import dev.stareater.entity.StarEaterEntity;
import it.unimi.dsi.fastutil.longs.LongList;
import it.unimi.dsi.fastutil.longs.LongOpenHashSet;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.IdentityHashMap;
import java.util.Map;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.Clearable;
import net.minecraft.world.level.ChunkPos;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.world.level.material.FluidState;
import net.minecraftforge.event.ForgeEventFactory;
import net.minecraftforge.event.TickEvent;
import net.minecraftforge.event.level.LevelEvent;
import net.minecraftforge.eventbus.api.SubscribeEvent;
import net.minecraftforge.fml.common.Mod;
import org.jetbrains.annotations.Nullable;

/**
 * Erases terrain without stalling the server. There is one per dimension, shared by every Star-Eater in it.
 *
 * <ul>
 *   <li>Blocks are written straight into the chunk. {@code Level#setBlock} would also run neighbour updates, shape
 *       updates and a path check on every mob for each block, which is most of its cost.</li>
 *   <li>Changes are marked with {@code blockChanged}, so all changes in a 16x16x16 section go out as one packet.</li>
 *   <li>Large jobs (beam craters, whole chunks) are queued and worked off under a block limit and a time limit per
 *       tick. The block limit drops when the server runs slow.</li>
 *   <li>Only chunks that are already loaded are touched. Nothing here can load or generate a chunk.</li>
 * </ul>
 */
@Mod.EventBusSubscriber(modid = StarEaterMod.MOD_ID, bus = Mod.EventBusSubscriber.Bus.FORGE)
public final class TerrainBatcher {

    @FunctionalInterface
    public interface RemovedBlock {
        void accept(BlockPos pos, BlockState state);
    }

    private static final Map<ServerLevel, TerrainBatcher> INSTANCES = new IdentityHashMap<>();
    private static final BlockState AIR = Blocks.AIR.defaultBlockState();
    private static final Direction[] FLUID_SOURCES = {
            Direction.UP, Direction.NORTH, Direction.SOUTH, Direction.EAST, Direction.WEST};
    private static final int MAX_QUEUED_JOBS = 128;
    private static final int SCANS_PER_REMOVAL = 16;
    private static final int MAX_FLUID_WAKE_UPS_PER_TICK = 64;

    private final ServerLevel level;
    private final Deque<Job> jobs = new ArrayDeque<>();
    private final LongOpenHashSet queuedChunks = new LongOpenHashSet();
    private final BlockPos.MutableBlockPos cursor = new BlockPos.MutableBlockPos();
    private final BlockPos.MutableBlockPos neighbor = new BlockPos.MutableBlockPos();
    private int fluidWakeUps;

    @Nullable
    private LevelChunk cachedChunk;
    private long cachedChunkPos = ChunkPos.INVALID_CHUNK_POS;

    private TerrainBatcher(ServerLevel level) {
        this.level = level;
    }

    public static TerrainBatcher get(ServerLevel level) {
        return INSTANCES.computeIfAbsent(level, TerrainBatcher::new);
    }

    @SubscribeEvent
    public static void onLevelTick(TickEvent.LevelTickEvent event) {
        if (event.phase == TickEvent.Phase.END && event.level instanceof ServerLevel serverLevel) {
            TerrainBatcher batcher = INSTANCES.get(serverLevel);
            if (batcher != null) {
                batcher.tick();
            }
        }
    }

    @SubscribeEvent
    public static void onLevelUnload(LevelEvent.Unload event) {
        if (event.getLevel() instanceof ServerLevel serverLevel) {
            INSTANCES.remove(serverLevel);
        }
    }

    // ------------------------------------------------------------------------------------------------ public API

    /** Erases a small batch at once. The aura uses this for its pulse. */
    public void eraseNow(LongList positions, RemovedBlock onRemoved) {
        BlockPos.MutableBlockPos pos = new BlockPos.MutableBlockPos();
        for (int i = 0; i < positions.size(); i++) {
            pos.set(positions.getLong(i));
            LevelChunk chunk = loadedChunk(pos);
            if (chunk == null) {
                continue;
            }
            BlockState state = chunk.getBlockState(pos);
            // An earlier removal in this batch may already have taken this one, such as the plant on a dirt block.
            if (!state.isAir() && erase(chunk, pos, state)) {
                BlockPos removed = pos.immutable();
                onRemoved.accept(removed, state);
                eraseUnsupportedAbove(removed, onRemoved);
            }
        }
    }

    /** Queues a ball of terrain. */
    public void queueSphere(StarEaterEntity source, BlockPos center, int radius, float maxHardness) {
        if (mayGrief(source) && this.jobs.size() < MAX_QUEUED_JOBS) {
            this.jobs.addLast(new SphereJob(center.immutable(), radius, maxHardness));
        }
    }

    /** Queues a whole chunk, from its highest block down to bedrock. Returns false if it was not queued. */
    public boolean queueChunk(StarEaterEntity source, ChunkPos chunk, float maxHardness) {
        if (!mayGrief(source) || this.jobs.size() >= MAX_QUEUED_JOBS || !this.queuedChunks.add(chunk.toLong())) {
            return false;
        }
        this.jobs.addLast(new ChunkJob(chunk, maxHardness));
        return true;
    }

    /** Cuts work to a half above 40 ms per tick and to a quarter above 50 ms, which is where TPS starts to drop. */
    public int scaleToServerLoad(int amount) {
        float millis = this.level.getServer().getAverageTickTime();
        if (millis > 50.0F) {
            return Math.max(1, amount / 4);
        }
        return millis > 40.0F ? Math.max(1, amount / 2) : amount;
    }

    /** The chunk that holds this position, or null when it is not loaded. Never loads a chunk. */
    @Nullable
    public LevelChunk loadedChunk(BlockPos pos) {
        int x = pos.getX() >> 4;
        int z = pos.getZ() >> 4;
        long key = ChunkPos.asLong(x, z);
        if (key != this.cachedChunkPos) {
            this.cachedChunk = this.level.getChunkSource().getChunkNow(x, z);
            this.cachedChunkPos = key;
        }
        return this.cachedChunk;
    }

    // ------------------------------------------------------------------------------------------------ queue

    private void tick() {
        forgetCachedChunk();
        this.fluidWakeUps = 0;
        if (this.jobs.isEmpty()) {
            return;
        }
        int removals = scaleToServerLoad(StarEaterConfig.MAX_REMOVALS_PER_TICK.get());
        int scans = removals * SCANS_PER_REMOVAL;
        long deadline = System.nanoTime() + StarEaterConfig.MAX_MILLIS_PER_TICK.get() * 1_000_000L;

        while (removals > 0 && scans-- > 0 && !this.jobs.isEmpty()) {
            if ((scans & 63) == 0 && System.nanoTime() > deadline) {
                break;
            }
            Job job = this.jobs.peekFirst();
            if (!job.next(this.cursor)) {
                this.jobs.pollFirst();
                job.finished();
                continue;
            }
            LevelChunk chunk = this.level.isOutsideBuildHeight(this.cursor) ? null : loadedChunk(this.cursor);
            if (chunk == null) {
                continue;
            }
            BlockState state = chunk.getBlockState(this.cursor);
            if (DevourRules.canDevour(this.level, this.cursor, state, job.maxHardness()) && erase(chunk, this.cursor, state)) {
                removals--;
            }
        }
        forgetCachedChunk();
    }

    /** Chunks can unload between ticks, so a cached one must not outlive the tick. */
    private void forgetCachedChunk() {
        this.cachedChunk = null;
        this.cachedChunkPos = ChunkPos.INVALID_CHUNK_POS;
    }

    private boolean mayGrief(StarEaterEntity source) {
        return ForgeEventFactory.getMobGriefingEvent(this.level, source);
    }

    // ------------------------------------------------------------------------------------------------ erasing one block

    private boolean erase(LevelChunk chunk, BlockPos pos, BlockState state) {
        if (state.hasBlockEntity()) {
            Clearable.tryClear(chunk.getBlockEntity(pos)); // or a full chest would burst into hundreds of item entities
        }
        // Updates heightmaps, light and block entities, and nothing else.
        if (chunk.setBlockState(pos, AIR, false) == null) {
            return false;
        }
        this.level.getChunkSource().blockChanged(pos);
        this.level.onBlockStateChange(pos, state, AIR); // keeps villager beds and job sites correct
        wakeFluids(pos);
        return true;
    }

    /** Neighbour updates are off, so water and lava beside a new hole need one nudge to start flowing. */
    private void wakeFluids(BlockPos pos) {
        for (Direction direction : FLUID_SOURCES) {
            if (this.fluidWakeUps >= MAX_FLUID_WAKE_UPS_PER_TICK) {
                return;
            }
            this.neighbor.setWithOffset(pos, direction);
            LevelChunk chunk = this.level.isOutsideBuildHeight(this.neighbor) ? null : loadedChunk(this.neighbor);
            if (chunk == null) {
                continue;
            }
            FluidState fluid = chunk.getFluidState(this.neighbor);
            if (!fluid.isEmpty()) {
                this.level.scheduleTick(this.neighbor.immutable(), fluid.getType(), fluid.getType().getTickDelay(this.level));
                this.fluidWakeUps++;
            }
        }
    }

    /** Takes flowers, torches, snow layers and door tops along with the block that held them up. */
    private void eraseUnsupportedAbove(BlockPos removed, RemovedBlock onRemoved) {
        BlockPos above = removed.above();
        LevelChunk chunk = this.level.isOutsideBuildHeight(above) ? null : loadedChunk(above);
        if (chunk == null) {
            return;
        }
        BlockState state = chunk.getBlockState(above);
        if (!state.isAir() && state.getFluidState().isEmpty()
                && DevourRules.canDevour(this.level, above, state, 5.0F)
                && !state.canSurvive(this.level, above)
                && erase(chunk, above, state)) {
            onRemoved.accept(above, state);
        }
    }

    // ------------------------------------------------------------------------------------------------ jobs

    private abstract static class Job {
        private final float maxHardness;

        Job(float maxHardness) {
            this.maxHardness = maxHardness;
        }

        /** Writes the next position to look at, or returns false when there are none left. */
        abstract boolean next(BlockPos.MutableBlockPos out);

        void finished() {
        }

        float maxHardness() {
            return this.maxHardness;
        }
    }

    private static final class SphereJob extends Job {
        private final BlockPos center;
        private final int[] offsets;
        private int index;

        SphereJob(BlockPos center, int radius, float maxHardness) {
            super(maxHardness);
            this.center = center;
            this.offsets = SphereOffsets.of(radius);
        }

        @Override
        boolean next(BlockPos.MutableBlockPos out) {
            if (this.index >= this.offsets.length) {
                return false;
            }
            int offset = this.offsets[this.index++];
            out.setWithOffset(this.center, SphereOffsets.x(offset), SphereOffsets.y(offset), SphereOffsets.z(offset));
            return true;
        }
    }

    /** Layer by layer from the top, which keeps heightmap updates cheap and looks like the chunk is burning away. */
    private final class ChunkJob extends Job {
        private final ChunkPos chunk;
        private int y;
        private int column;

        ChunkJob(ChunkPos chunk, float maxHardness) {
            super(maxHardness);
            this.chunk = chunk;
            LevelChunk loaded = TerrainBatcher.this.level.getChunkSource().getChunkNow(chunk.x, chunk.z);
            int top = TerrainBatcher.this.level.getMinBuildHeight() - 1;
            if (loaded != null) {
                for (int x = 0; x < 16; x++) {
                    for (int z = 0; z < 16; z++) {
                        top = Math.max(top, loaded.getHeight(Heightmap.Types.WORLD_SURFACE, x, z));
                    }
                }
            }
            this.y = top;
        }

        @Override
        boolean next(BlockPos.MutableBlockPos out) {
            if (this.y < TerrainBatcher.this.level.getMinBuildHeight()) {
                return false;
            }
            out.set(this.chunk.getMinBlockX() + (this.column & 15), this.y, this.chunk.getMinBlockZ() + (this.column >> 4));
            if (++this.column == 256) {
                this.column = 0;
                this.y--;
            }
            return true;
        }

        @Override
        void finished() {
            TerrainBatcher.this.queuedChunks.remove(this.chunk.toLong());
        }
    }
}
