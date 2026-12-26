package dev.stareater.entity.ai;

import dev.stareater.entity.StarEaterEntity;
import dev.stareater.world.LoadedChunks;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.util.Mth;
import net.minecraft.world.entity.ai.attributes.Attributes;
import net.minecraft.world.entity.ai.control.MoveControl;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.world.phys.Vec3;
import org.jetbrains.annotations.Nullable;

/**
 * Slow, heavy hovering. Goals only choose a spot on the map; this class keeps the height, the momentum and the turn
 * rate, so every goal moves the boss the same way.
 */
public class StarEaterMoveControl extends MoveControl {

    private static final int GROUND_CHECK_INTERVAL = 10;
    private static final int GROUND_SAMPLES = 8;
    private static final float MAX_TURN_PER_TICK = 3.0F;

    private final StarEaterEntity boss;
    @Nullable
    private Vec3 facing;
    private double hoverY = Double.NaN;

    public StarEaterMoveControl(StarEaterEntity boss) {
        super(boss);
        this.boss = boss;
    }

    /** Look at this point on the next tick. Without one the boss faces the way it moves. */
    public void face(Vec3 point) {
        this.facing = point;
    }

    @Override
    public void tick() {
        if (Double.isNaN(this.hoverY) || this.boss.tickCount % GROUND_CHECK_INTERVAL == 0) {
            this.hoverY = findHoverHeight();
        }

        boolean moving = this.operation == Operation.MOVE_TO && this.boss.canAct();
        this.operation = Operation.WAIT;

        double maxSpeed = this.speedModifier * this.boss.getAttributeValue(Attributes.MOVEMENT_SPEED);
        Vec3 wanted = Vec3.ZERO;
        if (moving) {
            Vec3 toSpot = new Vec3(this.wantedX - this.boss.getX(), 0.0D, this.wantedZ - this.boss.getZ());
            double distance = toSpot.length();
            if (distance > 0.5D) {
                wanted = toSpot.scale(Math.min(maxSpeed, distance * 0.05D) / distance);
            }
        }
        double climb = Mth.clamp((this.hoverY - this.boss.getY()) * 0.05D, -0.35D, 0.35D);
        wanted = new Vec3(wanted.x, climb, wanted.z);
        this.boss.setDeltaMovement(this.boss.getDeltaMovement().lerp(wanted, 0.12D));

        turn();
    }

    private void turn() {
        double dx;
        double dz;
        if (this.facing != null) {
            dx = this.facing.x - this.boss.getX();
            dz = this.facing.z - this.boss.getZ();
            this.facing = null;
        } else {
            dx = this.boss.getDeltaMovement().x;
            dz = this.boss.getDeltaMovement().z;
        }
        if (this.boss.canAct() && dx * dx + dz * dz > 1.0E-3D) {
            float yaw = (float) (Mth.atan2(dz, dx) * Mth.RAD_TO_DEG) - 90.0F;
            this.boss.setYRot(rotlerp(this.boss.getYRot(), yaw, MAX_TURN_PER_TICK));
        }
    }

    /**
     * Average ground height on a ring just outside the aura. Sampling under the boss would make it sink into the hole
     * that it has just eaten, all the way to bedrock.
     */
    private double findHoverHeight() {
        ServerLevel level = (ServerLevel) this.boss.level(); // move controls only tick on the server
        double radius = this.boss.getStage().auraRadius() * 1.3D;
        double sum = 0.0D;
        int count = 0;
        for (int i = 0; i < GROUND_SAMPLES; i++) {
            double angle = Math.PI * 2.0D * i / GROUND_SAMPLES;
            int x = Mth.floor(this.boss.getX() + Math.cos(angle) * radius);
            int z = Mth.floor(this.boss.getZ() + Math.sin(angle) * radius);
            if (LoadedChunks.isLoadedAt(level, x, z)) {
                sum += LoadedChunks.height(level, Heightmap.Types.MOTION_BLOCKING_NO_LEAVES, x, z);
                count++;
            }
        }
        double floor = level.getMinBuildHeight() + 8.0D;
        return count == 0 ? Math.max(floor, this.boss.getY()) : Math.max(floor, sum / count + 1.0D);
    }
}
