package dev.stareater.world;

import java.util.HashMap;
import java.util.Map;
import net.minecraft.util.RandomSource;

/**
 * Every block offset inside a sphere, nearest first, packed into ints and built once per radius.
 *
 * <p>The order is roughened by a few blocks so that the crater gets a ragged edge and not a perfect ball.
 */
final class SphereOffsets {

    private static final int BIAS = 128;
    private static final Map<Integer, int[]> CACHE = new HashMap<>();

    /** Server thread only. */
    static int[] of(int radius) {
        return CACHE.computeIfAbsent(radius, SphereOffsets::build);
    }

    static int x(int packed) {
        return (packed >> 16 & 0xFF) - BIAS;
    }

    static int y(int packed) {
        return (packed >> 8 & 0xFF) - BIAS;
    }

    static int z(int packed) {
        return (packed & 0xFF) - BIAS;
    }

    private static int[] build(int radius) {
        if (radius < 0 || radius >= BIAS) {
            throw new IllegalArgumentException("Radius must be 0 to " + (BIAS - 1) + ", was " + radius);
        }
        int radiusSqr = radius * radius;
        int side = radius * 2 + 1;
        // Sort key in the high half and offset in the low half, so that one primitive sort does everything.
        long[] keyed = new long[side * side * side];
        int count = 0;
        RandomSource random = RandomSource.create(radius);
        for (int x = -radius; x <= radius; x++) {
            for (int y = -radius; y <= radius; y++) {
                for (int z = -radius; z <= radius; z++) {
                    int distanceSqr = x * x + y * y + z * z;
                    if (distanceSqr <= radiusSqr) {
                        long key = (long) ((Math.sqrt(distanceSqr) + random.nextDouble() * 2.5D) * 1024.0D);
                        int packed = (x + BIAS) << 16 | (y + BIAS) << 8 | (z + BIAS);
                        keyed[count++] = key << 32 | packed;
                    }
                }
            }
        }
        java.util.Arrays.sort(keyed, 0, count);
        int[] offsets = new int[count];
        for (int i = 0; i < count; i++) {
            offsets[i] = (int) keyed[i];
        }
        return offsets;
    }

    private SphereOffsets() {
    }
}
