package dev.stareater.entity.ai;

import dev.stareater.entity.GrowthStage;
import dev.stareater.entity.StarEaterEntity;
import dev.stareater.registry.ModDamage;
import dev.stareater.registry.ModSounds;
import java.util.EnumSet;
import net.minecraft.core.particles.ParticleTypes;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.entity.ai.attributes.Attributes;
import net.minecraft.world.entity.ai.goal.Goal;
import net.minecraft.world.entity.ai.targeting.TargetingConditions;
import net.minecraft.world.phys.AABB;
import net.minecraft.world.phys.Vec3;

/**
 * Stage 2 and up: a wind-up, then three seconds of tripled gravity, then a pulse that crushes whoever was dragged in
 * and throws them back out.
 */
public class GravitySurgeGoal extends Goal {

    private static final int WIND_UP = 20;
    private static final int SURGE = 60;
    private static final int LENGTH = WIND_UP + SURGE;
    private static final int COOLDOWN = 260;
    private static final float SURGE_MULTIPLIER = 3.0F;

    private final StarEaterEntity boss;
    private int ticks;
    private int nextUse;

    public GravitySurgeGoal(StarEaterEntity boss) {
        this.boss = boss;
        setFlags(EnumSet.of(Flag.JUMP)); // the shared attack slot, see StarEaterEntity#registerGoals
    }

    @Override
    public boolean canUse() {
        LivingEntity target = this.boss.getTarget();
        double radius = this.boss.getStage().gravityRadius();
        return this.boss.getStage().atLeast(GrowthStage.WELL)
                && this.boss.tickCount >= this.nextUse
                && this.boss.canAct()
                && target != null && target.isAlive()
                && target.position().distanceToSqr(this.boss.getCorePosition(1.0F)) < radius * radius;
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
        this.boss.triggerAnim(StarEaterEntity.ACTION_CONTROLLER, StarEaterEntity.ANIM_SURGE);
        this.boss.playSound(ModSounds.ROAR.get(), 5.0F, 1.3F);
    }

    @Override
    public void tick() {
        this.ticks++;
        if (this.ticks == WIND_UP) {
            this.boss.setGravityMultiplier(SURGE_MULTIPLIER);
        } else if (this.ticks == LENGTH && this.boss.level() instanceof ServerLevel level) {
            crush(level);
        }
    }

    private void crush(ServerLevel level) {
        Vec3 core = this.boss.getCorePosition(1.0F);
        double radius = this.boss.getCurrentHeight(1.0F) * 0.5D;
        float damage = (float) this.boss.getAttributeValue(Attributes.ATTACK_DAMAGE);

        TargetingConditions conditions = TargetingConditions.forCombat().ignoreLineOfSight().ignoreInvisibilityTesting();
        // A column and not a ball: the core is higher above the ground than the pulse is wide.
        double depth = this.boss.getStage().auraRadius();
        AABB area = new AABB(core.x - radius, this.boss.getY() - depth, core.z - radius, core.x + radius, core.y + radius, core.z + radius);
        for (LivingEntity victim : level.getNearbyEntities(LivingEntity.class, conditions, this.boss, area)) {
            Vec3 away = victim.position().subtract(core).multiply(1.0D, 0.0D, 1.0D);
            if (away.lengthSqr() > radius * radius) {
                continue;
            }
            victim.hurt(ModDamage.source(ModDamage.DEVOURED, this.boss), damage);
            Vec3 throwOut = away.normalize().scale(1.6D);
            victim.setDeltaMovement(throwOut.x, 0.5D, throwOut.z);
            victim.hurtMarked = true;
        }
        level.sendParticles(ParticleTypes.SONIC_BOOM, core.x, core.y, core.z, 1, 0.0D, 0.0D, 0.0D, 0.0D);
        this.boss.playSound(ModSounds.BEAM_FIRE.get(), 5.0F, 0.7F);
    }

    @Override
    public void stop() {
        this.boss.setGravityMultiplier(1.0F);
        this.nextUse = this.boss.tickCount + COOLDOWN;
    }
}
