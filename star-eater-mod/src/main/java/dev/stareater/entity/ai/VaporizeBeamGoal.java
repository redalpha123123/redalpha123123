package dev.stareater.entity.ai;

import dev.stareater.StarEaterConfig;
import dev.stareater.entity.GrowthStage;
import dev.stareater.entity.StarEaterEntity;
import dev.stareater.registry.ModDamage;
import dev.stareater.registry.ModSounds;
import dev.stareater.world.LoadedChunks;
import dev.stareater.world.TerrainBatcher;
import it.unimi.dsi.fastutil.longs.Long2IntOpenHashMap;
import java.util.EnumSet;
import net.minecraft.core.BlockPos;
import net.minecraft.core.particles.ParticleTypes;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.util.Mth;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.entity.ai.goal.Goal;
import net.minecraft.world.level.ChunkPos;
import net.minecraft.world.level.ClipContext;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.world.phys.AABB;
import net.minecraft.world.phys.BlockHitResult;
import net.minecraft.world.phys.HitResult;
import net.minecraft.world.phys.Vec3;

/**
 * Stage 3: two seconds of charging, then a five-second beam that sweeps after the target.
 *
 * <p>The beam burns a hole wherever it lands. Every tick it spends on a chunk also heats that chunk, and a chunk that
 * gets hot enough is erased down to bedrock. All removal goes through {@link TerrainBatcher}, which spreads it over as
 * many ticks as the server can afford.
 */
public class VaporizeBeamGoal extends Goal {

    private static final int CHARGE = 40;
    private static final int FIRE = 100;
    private static final int COOLDOWN = 240;
    private static final double RANGE = 112.0D;
    private static final double BEAM_RADIUS = 2.5D;
    private static final int CRATER_RADIUS = 5;
    private static final int CRATER_INTERVAL = 2;
    private static final int DAMAGE_INTERVAL = 10;
    private static final float DAMAGE = 14.0F;
    /** Ticks on one chunk before it is erased. */
    private static final int CHUNK_HEAT_LIMIT = 25;
    /** Blocks per tick that the aim can move. A sprinting player covers 0.28, so running sideways beats the beam. */
    private static final double SWEEP_WHILE_FIRING = 0.24D;
    private static final double SWEEP_WHILE_CHARGING = 1.5D;
    /** The beam melts everything breakable, including water, lava (both 100) and obsidian (50). */
    private static final float MAX_HARDNESS = 100.0F;

    private final StarEaterEntity boss;
    private final Long2IntOpenHashMap chunkHeat = new Long2IntOpenHashMap();
    private Vec3 aim = Vec3.ZERO;
    private int ticks;
    private int chunksErased;
    private int nextUse;

    public VaporizeBeamGoal(StarEaterEntity boss) {
        this.boss = boss;
        setFlags(EnumSet.of(Flag.JUMP)); // the shared attack slot, see StarEaterEntity#registerGoals
    }

    @Override
    public boolean canUse() {
        LivingEntity target = this.boss.getTarget();
        return this.boss.getStage() == GrowthStage.DEVOURER
                && this.boss.tickCount >= this.nextUse
                && this.boss.canAct()
                && target != null && target.isAlive()
                && target.distanceToSqr(this.boss) < RANGE * RANGE;
    }

    @Override
    public boolean canContinueToUse() {
        return this.ticks < CHARGE + FIRE && this.boss.canAct();
    }

    @Override
    public boolean isInterruptable() {
        return false;
    }

    @Override
    public boolean requiresUpdateEveryTick() {
        return true;
    }

    @Override
    public void start() {
        this.ticks = 0;
        this.chunksErased = 0;
        this.chunkHeat.clear();
        LivingEntity target = this.boss.getTarget();
        this.aim = target != null ? target.position() : this.boss.position();
        this.boss.setBeamEnd(this.aim);
        this.boss.setBeamPhase(StarEaterEntity.BEAM_CHARGING);
        this.boss.playSound(ModSounds.BEAM_CHARGE.get(), 8.0F, 1.0F);
    }

    @Override
    public void tick() {
        if (!(this.boss.level() instanceof ServerLevel level)) {
            return;
        }
        this.ticks++;
        boolean firing = this.ticks > CHARGE;
        sweep(firing ? SWEEP_WHILE_FIRING : SWEEP_WHILE_CHARGING);
        ((StarEaterMoveControl) this.boss.getMoveControl()).face(this.aim);

        Vec3 origin = this.boss.getMawPosition(1.0F);
        Vec3 end = trace(level, origin);
        this.boss.setBeamEnd(end);
        if (!firing) {
            return;
        }

        if (this.ticks == CHARGE + 1) {
            this.boss.setBeamPhase(StarEaterEntity.BEAM_FIRING);
        }
        if ((this.ticks - CHARGE) % 20 == 1) {
            this.boss.playSound(ModSounds.BEAM_FIRE.get(), 8.0F, 1.0F);
        }
        if (this.ticks % CRATER_INTERVAL == 0) {
            TerrainBatcher.get(level).queueSphere(this.boss, BlockPos.containing(end), CRATER_RADIUS, MAX_HARDNESS);
            level.sendParticles(ParticleTypes.EXPLOSION, end.x, end.y, end.z, 2, 2.0D, 1.0D, 2.0D, 0.0D);
        }
        if (this.ticks % DAMAGE_INTERVAL == 0) {
            burnEntities(level, origin, end);
        }
        heatChunk(level, end);
    }

    /** Moves the aim towards the target at a limited speed, so that the beam lags behind anyone who keeps running. */
    private void sweep(double maxStep) {
        LivingEntity target = this.boss.getTarget();
        if (target == null) {
            return;
        }
        Vec3 delta = target.position().subtract(this.aim);
        double distance = delta.length();
        this.aim = distance <= maxStep ? target.position() : this.aim.add(delta.scale(maxStep / distance));
    }

    private Vec3 trace(ServerLevel level, Vec3 origin) {
        Vec3 direction = this.aim.subtract(origin);
        if (direction.lengthSqr() < 1.0E-4D) {
            return this.aim;
        }
        Vec3 farEnd = clampToLoadedChunks(level, origin, direction.normalize());
        BlockHitResult hit = level.clip(new ClipContext(origin, farEnd, ClipContext.Block.COLLIDER, ClipContext.Fluid.NONE, this.boss));
        return hit.getType() == HitResult.Type.MISS ? farEnd : hit.getLocation();
    }

    /** A ray cast into an unloaded chunk would load it on the main thread and freeze the server. */
    private static Vec3 clampToLoadedChunks(ServerLevel level, Vec3 origin, Vec3 direction) {
        Vec3 last = origin;
        for (double d = 1.0D; d <= RANGE; d++) {
            Vec3 next = origin.add(direction.scale(d));
            if (!LoadedChunks.isLoadedAt(level, Mth.floor(next.x), Mth.floor(next.z))) {
                break;
            }
            last = next;
        }
        return last;
    }

    private void burnEntities(ServerLevel level, Vec3 origin, Vec3 end) {
        AABB box = new AABB(origin, end).inflate(BEAM_RADIUS + 1.0D);
        for (LivingEntity victim : level.getEntitiesOfClass(LivingEntity.class, box, e -> e != this.boss && e.isAlive())) {
            AABB hitBox = victim.getBoundingBox().inflate(BEAM_RADIUS);
            if (hitBox.contains(origin) || hitBox.clip(origin, end).isPresent()) {
                victim.hurt(ModDamage.source(ModDamage.STAR_BEAM, this.boss), DAMAGE);
                victim.setSecondsOnFire(4);
            }
        }
    }

    private void heatChunk(ServerLevel level, Vec3 end) {
        if (!StarEaterConfig.BEAM_VAPORIZES_CHUNKS.get() || this.chunksErased >= StarEaterConfig.BEAM_CHUNKS_PER_SHOT.get()) {
            return;
        }
        ChunkPos chunk = new ChunkPos(BlockPos.containing(end));
        // Only ground can be heated. A beam that ends in mid-air has not touched the chunk below it.
        if (end.y > LoadedChunks.height(level, Heightmap.Types.WORLD_SURFACE, Mth.floor(end.x), Mth.floor(end.z)) + CRATER_RADIUS) {
            return;
        }
        if (this.chunkHeat.addTo(chunk.toLong(), 1) + 1 == CHUNK_HEAT_LIMIT
                && TerrainBatcher.get(level).queueChunk(this.boss, chunk, MAX_HARDNESS)) {
            this.chunksErased++;
        }
    }

    @Override
    public void stop() {
        this.boss.setBeamPhase(StarEaterEntity.BEAM_OFF);
        this.nextUse = this.boss.tickCount + COOLDOWN;
    }
}
