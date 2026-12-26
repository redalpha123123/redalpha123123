package dev.stareater.world;

import com.mojang.logging.LogUtils;
import dev.stareater.entity.StarEaterEntity;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import net.minecraft.core.GlobalPos;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.ListTag;
import net.minecraft.nbt.NbtOps;
import net.minecraft.nbt.Tag;
import net.minecraft.server.MinecraftServer;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.level.ChunkPos;
import net.minecraft.world.level.saveddata.SavedData;
import org.slf4j.Logger;

/**
 * Remembers every living Star-Eater and where it was last, including those in unloaded chunks, so that a second one never
 * falls while one is alive. Stored with the Overworld.
 */
public final class StarEaterTracker extends SavedData {

    private static final Logger LOGGER = LogUtils.getLogger();
    private static final String FILE = "stareater_tracker";
    private static final long NEVER = Long.MIN_VALUE;

    private final Map<UUID, GlobalPos> alive = new HashMap<>();
    private long lastDeath = NEVER;

    public static StarEaterTracker get(ServerLevel anyLevel) {
        return anyLevel.getServer().overworld().getDataStorage()
                .computeIfAbsent(StarEaterTracker::load, StarEaterTracker::new, FILE);
    }

    public void track(StarEaterEntity boss) {
        GlobalPos place = GlobalPos.of(boss.level().dimension(), boss.blockPosition());
        if (!place.equals(this.alive.put(boss.getUUID(), place))) {
            setDirty();
        }
    }

    public void remove(UUID id, long gameTime) {
        if (this.alive.remove(id) != null) {
            this.lastDeath = gameTime;
            setDirty();
        }
    }

    public boolean canSpawnAnother(MinecraftServer server, long cooldownTicks) {
        if (this.alive.entrySet().removeIf(entry -> isGone(server, entry.getKey(), entry.getValue()))) {
            setDirty();
        }
        long gameTime = server.overworld().getGameTime();
        return this.alive.isEmpty() && (this.lastDeath == NEVER || gameTime - this.lastDeath >= cooldownTicks);
    }

    /** True when its chunk is loaded and it is not there, for example because someone deleted the region file. */
    private static boolean isGone(MinecraftServer server, UUID id, GlobalPos place) {
        ServerLevel level = server.getLevel(place.dimension());
        boolean gone = level == null
                || level.areEntitiesLoaded(ChunkPos.asLong(place.pos())) && level.getEntity(id) == null;
        if (gone) {
            LOGGER.info("The Star-Eater last seen at {} no longer exists, so a new one may arrive", place);
        }
        return gone;
    }

    private static StarEaterTracker load(CompoundTag tag) {
        StarEaterTracker tracker = new StarEaterTracker();
        for (Tag element : tag.getList("Alive", Tag.TAG_COMPOUND)) {
            CompoundTag entry = (CompoundTag) element;
            GlobalPos.CODEC.parse(NbtOps.INSTANCE, entry.get("Place"))
                    .resultOrPartial(LOGGER::warn)
                    .ifPresent(place -> tracker.alive.put(entry.getUUID("Id"), place));
        }
        tracker.lastDeath = tag.contains("LastDeath") ? tag.getLong("LastDeath") : NEVER;
        return tracker;
    }

    @Override
    public CompoundTag save(CompoundTag tag) {
        ListTag list = new ListTag();
        this.alive.forEach((id, place) -> GlobalPos.CODEC.encodeStart(NbtOps.INSTANCE, place)
                .resultOrPartial(LOGGER::warn)
                .ifPresent(encoded -> {
                    CompoundTag entry = new CompoundTag();
                    entry.putUUID("Id", id);
                    entry.put("Place", encoded);
                    list.add(entry);
                }));
        tag.put("Alive", list);
        if (this.lastDeath != NEVER) {
            tag.putLong("LastDeath", this.lastDeath);
        }
        return tag;
    }
}
