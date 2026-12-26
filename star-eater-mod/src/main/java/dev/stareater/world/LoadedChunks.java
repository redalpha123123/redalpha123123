package dev.stareater.world;

import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.levelgen.Heightmap;
import org.jetbrains.annotations.Nullable;

/**
 * Reads terrain without ever waiting for it. {@code Level#hasChunk} is already true while a chunk is still being loaded
 * or generated, and reading such a chunk blocks the server until it is ready.
 */
public final class LoadedChunks {

    /** The chunk at these chunk coordinates, or null when it is not fully loaded. */
    @Nullable
    public static LevelChunk get(ServerLevel level, int chunkX, int chunkZ) {
        return level.getChunkSource().getChunkNow(chunkX, chunkZ);
    }

    public static boolean isLoadedAt(ServerLevel level, int blockX, int blockZ) {
        return get(level, blockX >> 4, blockZ >> 4) != null;
    }

    /** Y of the first free block above the ground, or the bottom of the world when the chunk is not loaded. */
    public static int height(ServerLevel level, Heightmap.Types type, int blockX, int blockZ) {
        LevelChunk chunk = get(level, blockX >> 4, blockZ >> 4);
        return chunk == null ? level.getMinBuildHeight() : chunk.getHeight(type, blockX & 15, blockZ & 15) + 1;
    }

    private LoadedChunks() {
    }
}
