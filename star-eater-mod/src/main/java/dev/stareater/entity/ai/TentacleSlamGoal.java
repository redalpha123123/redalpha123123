package dev.stareater.entity.ai;

import dev.stareater.entity.StarEaterEntity;
import dev.stareater.registry.ModSounds;
import dev.stareater.world.TerrainBatcher;
import java.util.EnumSet;
import net.minecraft.core.BlockPos;
import net.minecraft.core.particles.ParticleTypes;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.entity.ai.attributes.Attributes;
import net.minecraft.world.entity.ai.goal.Goal;
import net.minecraft.world.entity.ai.targeting.TargetingConditions;
import net.minecraft.world.phys.AABB;
import net.minecraft.world.phys.Vec3;

/** All stages: raises the tentacles, then smashes the spot where the target stood when the swing began. */
public class TentacleSlamGoal extends Goal {

    /** The arms land 0.8 seconds into the clip, and GeckoLib starts a triggered clip about 5 ticks late. */
    private static final int IMPACT_TICK = 21;
    private static final int LENGTH = 35;
    private static final int COOLDOWN = 50;

    private final StarEaterEntity boss;
    private Vec3 impact = Vec3.ZERO;
    private int ticks;
    private int nextUse;

    public TentacleSlamGoal(StarEaterEntity boss) {
        this.boss = boss;
        setFlags(EnumSet.of(Flag.JUMP)); // the shared attack slot, see StarEaterEntity#registerGoals
    }

    @Override
    public boolean canUse() {
        LivingEntity target = this.boss.getTarget();
        if (target == null || !target.isAlive() || !this.boss.canAct() || this.boss.tickCount < this.nextUse) {
            return false;
        }
        double reach = reach();
        double dx = target.getX() - this.boss.getX();
        double dz = target.getZ() - this.boss.getZ();
        return dx * dx + dz * dz < reach * reach
                && target.getY() > this.boss.getY() - this.boss.getStage().auraRadius() // out of reach deep underground
                && target.getY() < this.boss.getY() + this.boss.getBbHeight() * 0.6D;
    }

    @Override
    public boolean canContinueToUse() {
        return this.ticks < LENGTH && this.boss.canAct();
    }

    @Override
    public boolean requiresUpdateEveryTick() {
        return true;
    }

    @Override
    public void start() {
        this.ticks = 0;
        LivingEntity target = this.boss.getTarget();
        this.impact = target != null ? target.position() : this.boss.position();
        this.boss.triggerAnim(StarEaterEntity.ACTION_CONTROLLER, StarEaterEntity.ANIM_SLAM);
    }

    @Override
    public void tick() {
        if (++this.ticks != IMPACT_TICK || !(this.boss.level() instanceof ServerLevel level)) {
            return;
        }
        int stage = this.boss.getStage().number();
        double radius = 2.0D + stage * 1.5D;

        float damage = (float) this.boss.getAttributeValue(Attributes.ATTACK_DAMAGE);
        AABB area = AABB.ofSize(this.impact, radius * 2.0D, radius * 2.0D, radius * 2.0D);
        TargetingConditions conditions = TargetingConditions.forCombat().ignoreLineOfSight().ignoreInvisibilityTesting();
        for (LivingEntity victim : level.getNearbyEntities(LivingEntity.class, conditions, this.boss, area)) {
            if (victim.hurt(level.damageSources().mobAttack(this.boss), damage)) {
                victim.push(0.0D, 0.3D + stage * 0.08D, 0.0D);
                victim.hurtMarked = true;
            }
        }

        level.sendParticles(ParticleTypes.EXPLOSION, this.impact.x, this.impact.y + 0.5D, this.impact.z,
                2 + stage * 2, radius * 0.4D, 0.2D, radius * 0.4D, 0.0D);
        level.playSound(null, BlockPos.containing(this.impact), ModSounds.CONSUME.get(), this.boss.getSoundSource(),
                2.0F + stage, 0.7F);
        TerrainBatcher.get(level).queueSphere(this.boss, BlockPos.containing(this.impact), 1 + stage,
                this.boss.getStage().maxHardness());
    }

    @Override
    public void stop() {
        this.nextUse = this.boss.tickCount + COOLDOWN;
    }

    private double reach() {
        return 4.0D + this.boss.getBbWidth() * 0.9D;
    }
}
