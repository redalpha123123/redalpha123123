package dev.stareater.world;

import java.util.HashSet;
import java.util.Set;
import java.util.UUID;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.ListTag;
import net.minecraft.nbt.NbtUtils;
import net.minecraft.nbt.Tag;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.level.saveddata.SavedData;

/**
 * Remembers every living Star-Eater, including those in unloaded chunks, so that a second one never falls while one is
 * alive. Stored with the Overworld.
 */
public final class StarEaterTracker extends SavedData {

    private static final String FILE = "stareater_tracker";
    private static final long NEVER = Long.MIN_VALUE;

    private final Set<UUID> alive = new HashSet<>();
    private long lastDeath = NEVER;

    public static StarEaterTracker get(ServerLevel anyLevel) {
        return anyLevel.getServer().overworld().getDataStorage()
                .computeIfAbsent(StarEaterTracker::load, StarEaterTracker::new, FILE);
    }

    public void add(UUID id) {
        if (this.alive.add(id)) {
            setDirty();
        }
    }

    public void remove(UUID id, long gameTime) {
        if (this.alive.remove(id)) {
            this.lastDeath = gameTime;
            setDirty();
        }
    }

    public boolean canSpawnAnother(long gameTime, long cooldownTicks) {
        return this.alive.isEmpty() && (this.lastDeath == NEVER || gameTime - this.lastDeath >= cooldownTicks);
    }

    private static StarEaterTracker load(CompoundTag tag) {
        StarEaterTracker tracker = new StarEaterTracker();
        for (Tag id : tag.getList("Alive", Tag.TAG_INT_ARRAY)) {
            tracker.alive.add(NbtUtils.loadUUID(id));
        }
        tracker.lastDeath = tag.contains("LastDeath") ? tag.getLong("LastDeath") : NEVER;
        return tracker;
    }

    @Override
    public CompoundTag save(CompoundTag tag) {
        ListTag ids = new ListTag();
        this.alive.forEach(id -> ids.add(NbtUtils.createUUID(id)));
        tag.put("Alive", ids);
        if (this.lastDeath != NEVER) {
            tag.putLong("LastDeath", this.lastDeath);
        }
        return tag;
    }
}
