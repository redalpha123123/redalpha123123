package dev.stareater.world;

import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;
import net.minecraft.util.RandomSource;

/** Every block offset inside a sphere in random order, packed into ints and built once per radius. */
final class SphereOffsets {

    private static final int BIAS = 128;
    private static final Map<Integer, int[]> CACHE = new HashMap<>();

    /** Server thread only. */
    static int[] of(int radius) {
        return CACHE.computeIfAbsent(radius, SphereOffsets::build);
    }

    static int distanceSqr(int packed) {
        int x = x(packed);
        int y = y(packed);
        int z = z(packed);
        return x * x + y * y + z * z;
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
        int[] all = new int[side * side * side];
        int count = 0;
        for (int x = -radius; x <= radius; x++) {
            for (int y = -radius; y <= radius; y++) {
                for (int z = -radius; z <= radius; z++) {
                    if (x * x + y * y + z * z <= radiusSqr) {
                        all[count++] = (x + BIAS) << 16 | (y + BIAS) << 8 | (z + BIAS);
                    }
                }
            }
        }
        int[] offsets = Arrays.copyOf(all, count);
        RandomSource random = RandomSource.create(radius);
        for (int i = count - 1; i > 0; i--) {
            int j = random.nextInt(i + 1);
            int swap = offsets[i];
            offsets[i] = offsets[j];
            offsets[j] = swap;
        }
        return offsets;
    }

    private SphereOffsets() {
    }
}
