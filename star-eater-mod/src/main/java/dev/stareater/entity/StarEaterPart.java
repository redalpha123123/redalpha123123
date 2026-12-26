package dev.stareater.entity;

import net.minecraft.nbt.CompoundTag;
import net.minecraft.world.damagesource.DamageSource;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.entity.EntityDimensions;
import net.minecraft.world.entity.Pose;
import net.minecraft.world.item.ItemStack;
import net.minecraftforge.entity.PartEntity;

/**
 * One hit box of the Star-Eater. Minecraft looks entities up by the 16-block section that holds their feet, so attacks
 * on the upper body of a 50-block entity would miss without parts.
 */
public class StarEaterPart extends PartEntity<StarEaterEntity> {

    private final String name;
    private final float relativeWidth;
    private final float relativeHeight;
    private final float relativeUp;
    private final float relativeForward;
    private final float damageMultiplier;
    private float bossHeight = GrowthStage.SEED.height();

    /** All sizes and offsets are shares of the boss's height, so the parts grow with it. */
    StarEaterPart(StarEaterEntity parent, String name, float relativeWidth, float relativeHeight,
                  float relativeUp, float relativeForward, float damageMultiplier) {
        super(parent);
        this.name = name;
        this.relativeWidth = relativeWidth;
        this.relativeHeight = relativeHeight;
        this.relativeUp = relativeUp;
        this.relativeForward = relativeForward;
        this.damageMultiplier = damageMultiplier;
        this.noPhysics = true;
        this.refreshDimensions();
    }

    void follow(float bossHeight, float forwardX, float forwardZ) {
        if (this.bossHeight != bossHeight) {
            this.bossHeight = bossHeight;
            refreshDimensions();
        }
        this.xo = this.xOld = getX();
        this.yo = this.yOld = getY();
        this.zo = this.zOld = getZ();
        StarEaterEntity boss = getParent();
        double forward = this.relativeForward * bossHeight;
        setPos(boss.getX() + forwardX * forward, boss.getY() + this.relativeUp * bossHeight, boss.getZ() + forwardZ * forward);
    }

    float damageMultiplier() {
        return this.damageMultiplier;
    }

    public String partName() {
        return this.name;
    }

    @Override
    public EntityDimensions getDimensions(Pose pose) {
        return EntityDimensions.scalable(this.relativeWidth * this.bossHeight, this.relativeHeight * this.bossHeight);
    }

    @Override
    public boolean hurt(DamageSource source, float amount) {
        return !isInvulnerableTo(source) && getParent().hurtPart(this, source, amount);
    }

    @Override
    public boolean is(Entity entity) {
        return this == entity || getParent() == entity;
    }

    /** See {@link StarEaterEntity#ignoreExplosion()}. */
    @Override
    public boolean ignoreExplosion() {
        return true;
    }

    @Override
    public boolean isPickable() {
        return true;
    }

    @Override
    public ItemStack getPickResult() {
        return getParent().getPickResult();
    }

    @Override
    public boolean shouldBeSaved() {
        return false;
    }

    @Override
    protected void defineSynchedData() {
    }

    @Override
    protected void readAdditionalSaveData(CompoundTag tag) {
    }

    @Override
    protected void addAdditionalSaveData(CompoundTag tag) {
    }
}
