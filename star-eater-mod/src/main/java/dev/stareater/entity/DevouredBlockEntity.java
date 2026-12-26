package dev.stareater.entity;

import dev.stareater.registry.ModEntities;
import net.minecraft.core.BlockPos;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.NbtUtils;
import net.minecraft.network.syncher.EntityDataAccessor;
import net.minecraft.network.syncher.EntityDataSerializers;
import net.minecraft.network.syncher.SynchedEntityData;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.util.RandomSource;
import net.minecraft.world.entity.EntityType;
import net.minecraft.world.entity.item.FallingBlockEntity;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.phys.Vec3;
import org.jetbrains.annotations.Nullable;

/**
 * A falling block that falls towards the Star-Eater's core and not towards the ground.
 *
 * <p>It is a real {@link FallingBlockEntity}, so when the boss dies or chokes it goes back to vanilla behaviour and
 * lands as a block. Client and server run the same homing maths from the boss's position, so a block in flight costs
 * almost no network traffic.
 */
public class DevouredBlockEntity extends FallingBlockEntity {

    private static final int MAX_FLIGHT_TICKS = 160;
    private static final EntityDataAccessor<Integer> DATA_EATER =
            SynchedEntityData.defineId(DevouredBlockEntity.class, EntityDataSerializers.INT);

    private int flightTicks;

    public DevouredBlockEntity(EntityType<? extends DevouredBlockEntity> type, Level level) {
        super(type, level);
    }

    /** Spawns a block in flight. The caller has already erased the block from the world. */
    public static DevouredBlockEntity launch(ServerLevel level, BlockPos origin, BlockState state, StarEaterEntity eater) {
        DevouredBlockEntity block = new DevouredBlockEntity(ModEntities.DEVOURED_BLOCK.get(), level);
        // FallingBlockEntity keeps its block state private, and its own save format is the supported way to set it.
        CompoundTag tag = new CompoundTag();
        tag.put("BlockState", NbtUtils.writeBlockState(state));
        tag.putBoolean("DropItem", false);
        block.readAdditionalSaveData(tag);

        block.setPos(origin.getX() + 0.5D, origin.getY(), origin.getZ() + 0.5D);
        block.setOldPosAndRot();
        block.setStartPos(origin);
        block.entityData.set(DATA_EATER, eater.getId());
        RandomSource random = level.getRandom();
        block.setDeltaMovement(random.nextGaussian() * 0.04D, 0.08D + random.nextDouble() * 0.08D, random.nextGaussian() * 0.04D);
        level.addFreshEntity(block);
        return block;
    }

    @Override
    protected void defineSynchedData() {
        super.defineSynchedData();
        this.entityData.define(DATA_EATER, -1);
    }

    @Override
    public void tick() {
        StarEaterEntity eater = getEater();
        if (eater == null) {
            this.noPhysics = false;
            super.tick(); // plain vanilla falling block
            return;
        }

        this.noPhysics = true;
        this.flightTicks++;
        Vec3 toCore = eater.getCorePosition(1.0F).subtract(position());
        double distance = toCore.length();
        double topSpeed = 0.9D + eater.getStage().ordinal() * 0.4D;
        double speed = Math.min(topSpeed, 0.1D + this.flightTicks * 0.035D);

        // On contact: delete the block and feed the boss.
        if (distance <= eater.getConsumeRadius() + speed || this.flightTicks > MAX_FLIGHT_TICKS) {
            if (!level().isClientSide) {
                eater.consumeBlock(getBlockState());
                discard();
            }
            return;
        }

        Vec3 inward = toCore.scale(1.0D / distance);
        Vec3 swirl = new Vec3(-inward.z, 0.0D, inward.x).scale(0.35D);
        Vec3 wanted = inward.add(swirl).normalize().scale(speed);
        setDeltaMovement(getDeltaMovement().lerp(wanted, 0.25D));
        setPos(position().add(getDeltaMovement()));
    }

    /** The boss this block is flying to, or null once it is dead, choking or gone. */
    @Nullable
    public StarEaterEntity getEater() {
        return level().getEntity(this.entityData.get(DATA_EATER)) instanceof StarEaterEntity eater
                && eater.isAlive() && !eater.isStaggered() ? eater : null;
    }

    /** A block in flight must not soak up arrows and sword swings that are meant for the boss. */
    @Override
    public boolean isPickable() {
        return getEater() == null && super.isPickable();
    }

    public int getFlightTicks() {
        return this.flightTicks;
    }

    /** While homing, the client's own maths is smoother than the occasional position packet. */
    @Override
    public void lerpTo(double x, double y, double z, float yRot, float xRot, int steps, boolean teleport) {
        if (getEater() == null) {
            super.lerpTo(x, y, z, yRot, xRot, steps, teleport);
        }
    }
}
