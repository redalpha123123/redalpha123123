package dev.stareater.world;

import dev.stareater.StarEaterConfig;
import dev.stareater.StarEaterMod;
import dev.stareater.entity.StarEaterEntity;
import dev.stareater.registry.ModEntities;
import dev.stareater.registry.ModSounds;
import java.util.List;
import net.minecraft.ChatFormatting;
import net.minecraft.core.BlockPos;
import net.minecraft.network.chat.Component;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.sounds.SoundSource;
import net.minecraft.util.Mth;
import net.minecraft.util.RandomSource;
import net.minecraft.world.Difficulty;
import net.minecraft.world.entity.EntitySelector;
import net.minecraft.world.entity.EntityType;
import net.minecraft.world.entity.LightningBolt;
import net.minecraft.world.entity.MobSpawnType;
import net.minecraft.world.level.GameRules;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraftforge.event.TickEvent;
import net.minecraftforge.eventbus.api.SubscribeEvent;
import net.minecraftforge.fml.common.Mod;

/**
 * Drops a Star-Eater near a player on a rare night in the Overworld.
 *
 * <p>This is not a biome spawn entry, because the vanilla spawner has no idea of "only one in the world" and would sooner
 * or later place several bosses that each eat the map.
 */
@Mod.EventBusSubscriber(modid = StarEaterMod.MOD_ID, bus = Mod.EventBusSubscriber.Bus.FORGE)
public final class StarEaterSpawner {

    private static final int ROLL_INTERVAL = 600;
    private static final int MIN_DISTANCE = 48;
    private static final int MAX_DISTANCE = 80;
    private static final int ATTEMPTS = 8;
    private static final long TICKS_PER_DAY = 24_000L;

    @SubscribeEvent
    public static void onLevelTick(TickEvent.LevelTickEvent event) {
        if (event.phase != TickEvent.Phase.END
                || event.level.dimension() != Level.OVERWORLD
                || !(event.level instanceof ServerLevel level)
                || level.getGameTime() % ROLL_INTERVAL != 0
                || !StarEaterConfig.NATURAL_SPAWNING.get()
                || level.getDifficulty() == Difficulty.PEACEFUL
                || !level.isNight()
                || !level.getGameRules().getBoolean(GameRules.RULE_DOMOBSPAWNING)
                || level.getDayTime() / TICKS_PER_DAY < StarEaterConfig.FIRST_SPAWN_DAY.get()
                || level.random.nextDouble() >= StarEaterConfig.SPAWN_CHANCE.get()) {
            return;
        }
        long cooldown = StarEaterConfig.RESPAWN_COOLDOWN_DAYS.get() * TICKS_PER_DAY;
        if (StarEaterTracker.get(level).canSpawnAnother(level.getServer(), cooldown)) {
            trySpawn(level);
        }
    }

    private static void trySpawn(ServerLevel level) {
        List<ServerPlayer> players = level.getPlayers(EntitySelector.NO_CREATIVE_OR_SPECTATOR.and(EntitySelector.ENTITY_STILL_ALIVE)::test);
        if (players.isEmpty()) {
            return;
        }
        RandomSource random = level.random;
        ServerPlayer player = players.get(random.nextInt(players.size()));
        for (int i = 0; i < ATTEMPTS; i++) {
            double angle = random.nextDouble() * Math.PI * 2.0D;
            double distance = Mth.lerp(random.nextDouble(), MIN_DISTANCE, MAX_DISTANCE);
            int x = Mth.floor(player.getX() + Math.cos(angle) * distance);
            int z = Mth.floor(player.getZ() + Math.sin(angle) * distance);
            if (!LoadedChunks.isLoadedAt(level, x, z) || !level.isPositionEntityTicking(new BlockPos(x, 0, z))) {
                continue;
            }
            BlockPos ground = new BlockPos(x, LoadedChunks.height(level, Heightmap.Types.MOTION_BLOCKING_NO_LEAVES, x, z), z);
            StarEaterEntity boss = ModEntities.STAR_EATER.get().spawn(level, ground, MobSpawnType.EVENT);
            if (boss != null) {
                announce(level, ground);
                return;
            }
        }
    }

    private static void announce(ServerLevel level, BlockPos ground) {
        for (int i = 0; i < 5; i++) {
            LightningBolt bolt = EntityType.LIGHTNING_BOLT.create(level);
            if (bolt != null) {
                bolt.moveTo(ground.getX() + level.random.nextInt(9) - 4, ground.getY(), ground.getZ() + level.random.nextInt(9) - 4);
                bolt.setVisualOnly(true);
                level.addFreshEntity(bolt);
            }
        }
        level.playSound(null, ground, ModSounds.ROAR.get(), SoundSource.HOSTILE, 10.0F, 0.8F);
        Component message = Component.translatable("message.stareater.arrival").withStyle(ChatFormatting.LIGHT_PURPLE);
        level.players().forEach(player -> player.sendSystemMessage(message));
    }

    private StarEaterSpawner() {
    }
}
