package dev.stareater.entity.ai;

import dev.stareater.entity.StarEaterEntity;
import java.util.EnumSet;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.entity.ai.goal.Goal;
import net.minecraft.world.phys.Vec3;

/** Drifts after the target, then circles it at a distance that keeps the target inside the aura. */
public class HuntTargetGoal extends Goal {

    private final StarEaterEntity boss;
    private int circleDirection = 1;

    public HuntTargetGoal(StarEaterEntity boss) {
        this.boss = boss;
        setFlags(EnumSet.of(Flag.MOVE, Flag.LOOK));
    }

    @Override
    public boolean canUse() {
        LivingEntity target = this.boss.getTarget();
        return target != null && target.isAlive() && this.boss.canAct();
    }

    @Override
    public boolean requiresUpdateEveryTick() {
        return true;
    }

    @Override
    public void start() {
        this.circleDirection = this.boss.getRandom().nextBoolean() ? 1 : -1;
    }

    @Override
    public void tick() {
        LivingEntity target = this.boss.getTarget();
        if (target == null) {
            return;
        }
        Vec3 fromTarget = this.boss.position().subtract(target.position()).multiply(1.0D, 0.0D, 1.0D);
        double distance = Math.max(0.01D, fromTarget.length());
        double wanted = 3.0D + this.boss.getBbWidth() * 0.6D;

        if (this.boss.getRandom().nextInt(200) == 0) {
            this.circleDirection = -this.circleDirection;
        }

        Vec3 outward = fromTarget.scale(1.0D / distance);
        Vec3 sideways = new Vec3(-outward.z, 0.0D, outward.x).scale(this.circleDirection * wanted * 0.6D);
        Vec3 spot = target.position().add(outward.scale(wanted));
        if (distance < wanted * 1.5D) {
            spot = spot.add(sideways);
        }

        // It is slow and steady close up, and speeds up when the target runs.
        double speed = distance > wanted * 3.0D ? 1.4D : 1.0D;
        this.boss.getMoveControl().setWantedPosition(spot.x, this.boss.getY(), spot.z, speed);
        // The beam aims for itself, and must not be pulled off its slow sweep.
        if (this.boss.getBeamPhase() == StarEaterEntity.BEAM_OFF) {
            ((StarEaterMoveControl) this.boss.getMoveControl()).face(target.position());
        }
    }
}
