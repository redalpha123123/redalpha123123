package dev.stareater.entity.ai;

import dev.stareater.entity.StarEaterEntity;
import dev.stareater.world.LoadedChunks;
import java.util.EnumSet;
import net.minecraft.core.BlockPos;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.util.Mth;
import net.minecraft.world.entity.ai.goal.Goal;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.world.phys.Vec3;
import org.jetbrains.annotations.Nullable;

/** With nobody to hunt, moves to uneaten ground whenever the aura runs out of food. */
public class SeekFreshTerrainGoal extends Goal {

    private static final int CANDIDATES = 10;
    private static final int GIVE_UP_TICKS = 600;

    private final StarEaterEntity boss;
    @Nullable
    private Vec3 destination;
    private int ticksLeft;

    public SeekFreshTerrainGoal(StarEaterEntity boss) {
        this.boss = boss;
        setFlags(EnumSet.of(Flag.MOVE, Flag.LOOK));
    }

    @Override
    public boolean canUse() {
        if (this.boss.getTarget() != null || !this.boss.canAct() || !this.boss.getAura().isStarving()) {
            return false;
        }
        this.destination = pickRichestSpot();
        return this.destination != null;
    }

    @Override
    public boolean canContinueToUse() {
        return this.destination != null
                && this.ticksLeft > 0
                && this.boss.getTarget() == null
                && this.boss.canAct()
                && this.boss.position().multiply(1.0D, 0.0D, 1.0D).distanceToSqr(this.destination) > 9.0D;
    }

    /** The move control forgets its destination after each tick, so a goal that runs every other tick halves the speed. */
    @Override
    public boolean requiresUpdateEveryTick() {
        return true;
    }

    @Override
    public void start() {
        this.ticksLeft = GIVE_UP_TICKS;
    }

    @Override
    public void tick() {
        this.ticksLeft--;
        if (this.destination != null) {
            this.boss.getMoveControl().setWantedPosition(this.destination.x, this.boss.getY(), this.destination.z, 0.8D);
        }
    }

    @Override
    public void stop() {
        this.destination = null;
        this.boss.getAura().forgetHunger();
    }

    /** The highest ground nearby holds the most food. Eaten ground scores low, so the boss does not go back to it. */
    @Nullable
    private Vec3 pickRichestSpot() {
        ServerLevel level = (ServerLevel) this.boss.level();
        double aura = this.boss.getStage().auraRadius();
        Vec3 best = null;
        double bestHeight = level.getMinBuildHeight() + 4.0D; // bare bedrock is not worth a visit
        for (int i = 0; i < CANDIDATES; i++) {
            double angle = this.boss.getRandom().nextDouble() * Math.PI * 2.0D;
            double distance = aura * (1.2D + this.boss.getRandom().nextDouble());
            int x = Mth.floor(this.boss.getX() + Math.cos(angle) * distance);
            int z = Mth.floor(this.boss.getZ() + Math.sin(angle) * distance);
            // Stay where entities tick. Past that border the boss would freeze in place.
            if (!LoadedChunks.isLoadedAt(level, x, z) || !level.isPositionEntityTicking(new BlockPos(x, 0, z))) {
                continue;
            }
            double height = LoadedChunks.height(level, Heightmap.Types.OCEAN_FLOOR, x, z);
            if (height > bestHeight) {
                bestHeight = height;
                best = new Vec3(x + 0.5D, 0.0D, z + 0.5D);
            }
        }
        return best;
    }
}
