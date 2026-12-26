package dev.stareater.entity;

import dev.stareater.StarEaterConfig;
import dev.stareater.StarEaterMod;
import dev.stareater.entity.ai.GravitySurgeGoal;
import dev.stareater.entity.ai.HuntTargetGoal;
import dev.stareater.entity.ai.SeekFreshTerrainGoal;
import dev.stareater.entity.ai.SenseMassGoal;
import dev.stareater.entity.ai.StarEaterMoveControl;
import dev.stareater.entity.ai.TentacleSlamGoal;
import dev.stareater.entity.ai.VaporizeBeamGoal;
import dev.stareater.registry.ModDamage;
import dev.stareater.registry.ModSounds;
import dev.stareater.world.StarEaterTracker;
import dev.stareater.world.WorldEatingAura;
import net.minecraft.ChatFormatting;
import net.minecraft.core.BlockPos;
import net.minecraft.core.particles.BlockParticleOption;
import net.minecraft.core.particles.ParticleTypes;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.network.chat.Component;
import net.minecraft.network.syncher.EntityDataAccessor;
import net.minecraft.network.syncher.EntityDataSerializers;
import net.minecraft.network.syncher.SynchedEntityData;
import net.minecraft.server.level.ServerBossEvent;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.sounds.SoundEvent;
import net.minecraft.tags.DamageTypeTags;
import net.minecraft.util.Mth;
import net.minecraft.world.BossEvent;
import net.minecraft.world.damagesource.DamageSource;
import net.minecraft.world.damagesource.DamageTypes;
import net.minecraft.world.effect.MobEffectInstance;
import net.minecraft.world.effect.MobEffects;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.entity.EntityDimensions;
import net.minecraft.world.entity.EntitySelector;
import net.minecraft.world.entity.EntityType;
import net.minecraft.world.entity.LivingEntity;
import net.minecraft.world.entity.MoverType;
import net.minecraft.world.entity.Pose;
import net.minecraft.world.entity.ai.attributes.AttributeInstance;
import net.minecraft.world.entity.ai.attributes.AttributeSupplier;
import net.minecraft.world.entity.ai.attributes.Attributes;
import net.minecraft.world.entity.ai.control.BodyRotationControl;
import net.minecraft.world.entity.ai.goal.target.HurtByTargetGoal;
import net.minecraft.world.entity.item.ItemEntity;
import net.minecraft.world.entity.monster.Monster;
import net.minecraft.world.entity.player.Player;
import net.minecraft.world.entity.projectile.Projectile;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.phys.AABB;
import net.minecraft.world.phys.Vec3;
import net.minecraftforge.entity.PartEntity;
import org.joml.Vector3f;
import software.bernie.geckolib.animatable.GeoEntity;
import software.bernie.geckolib.core.animatable.instance.AnimatableInstanceCache;
import software.bernie.geckolib.core.animation.AnimatableManager;
import software.bernie.geckolib.core.animation.AnimationController;
import software.bernie.geckolib.core.animation.AnimationState;
import software.bernie.geckolib.core.animation.RawAnimation;
import software.bernie.geckolib.core.object.PlayState;
import software.bernie.geckolib.util.GeckoLibUtil;

/**
 * The Star-Eater: a hovering eldritch alien that eats the terrain around it and grows from 10 to 50 blocks tall.
 *
 * <p>Work is split so that each class does one thing. This class holds state, growth, damage and the passive gravity
 * well. {@link WorldEatingAura} finds and pulls blocks, {@code TerrainBatcher} erases them, and the goals in
 * {@code entity.ai} decide where to go and which attack to use.
 *
 * <p>The boss flies with {@code noPhysics}. A 30x50x30 box would otherwise test about 45,000 blocks for collision on
 * every tick, and colliding with terrain that it is about to eat has no value.
 */
public class StarEaterEntity extends Monster implements GeoEntity {

    /** Body width as a share of height. */
    public static final float WIDTH_RATIO = 0.6F;
    /** Height of the core above the feet, as a share of height. Blocks are pulled to this point. */
    public static final float CORE_HEIGHT = 0.55F;
    /** Ticks it takes to swell from one stage to the next. */
    public static final int EVOLVE_TICKS = 100;

    public static final byte BEAM_OFF = 0;
    public static final byte BEAM_CHARGING = 1;
    public static final byte BEAM_FIRING = 2;

    /** Names used by the goals to start one-shot animations. */
    public static final String ACTION_CONTROLLER = "action";
    public static final String ANIM_SLAM = "slam";
    public static final String ANIM_SURGE = "surge";

    private static final int STAGGER_TICKS = 100;
    private static final int STAGGER_COOLDOWN_TICKS = 160;
    private static final float STAGGER_DAMAGE_SHARE = 0.08F;
    private static final float STAGGER_DAMAGE_BONUS = 1.5F;
    /** The death clip runs for 120 ticks and blends in over 10. */
    private static final int DEATH_TICKS = 130;
    private static final int MAX_PULLED_ENTITIES = 128;
    /** Mobs and items are pulled harder than players, hard enough to leave the ground and fly into the core. */
    private static final float LOOSE_ENTITY_PULL = 2.5F;
    /** Upward pull on a player per tick. Vanilla gravity is 0.08. */
    private static final double MAX_PLAYER_LIFT = 0.065D;
    private static final int MAX_PLAYER_LIFT_TICKS = 15;

    private static final EntityDataAccessor<Integer> DATA_STAGE =
            SynchedEntityData.defineId(StarEaterEntity.class, EntityDataSerializers.INT);
    private static final EntityDataAccessor<Boolean> DATA_STAGGERED =
            SynchedEntityData.defineId(StarEaterEntity.class, EntityDataSerializers.BOOLEAN);
    private static final EntityDataAccessor<Float> DATA_GRAVITY =
            SynchedEntityData.defineId(StarEaterEntity.class, EntityDataSerializers.FLOAT);
    private static final EntityDataAccessor<Byte> DATA_BEAM_PHASE =
            SynchedEntityData.defineId(StarEaterEntity.class, EntityDataSerializers.BYTE);
    private static final EntityDataAccessor<Vector3f> DATA_BEAM_END =
            SynchedEntityData.defineId(StarEaterEntity.class, EntityDataSerializers.VECTOR3);

    private static final RawAnimation IDLE = RawAnimation.begin().thenLoop("animation.star_eater.idle");
    private static final RawAnimation DRIFT = RawAnimation.begin().thenLoop("animation.star_eater.drift");
    private static final RawAnimation EVOLVE = RawAnimation.begin().thenPlayAndHold("animation.star_eater.evolve");
    private static final RawAnimation STAGGER = RawAnimation.begin().thenLoop("animation.star_eater.stagger");
    private static final RawAnimation BEAM_CHARGE = RawAnimation.begin().thenPlayAndHold("animation.star_eater.beam_charge");
    private static final RawAnimation BEAM_FIRE = RawAnimation.begin().thenLoop("animation.star_eater.beam_fire");
    private static final RawAnimation DEATH = RawAnimation.begin().thenPlayAndHold("animation.star_eater.death");
    private static final RawAnimation DISK = RawAnimation.begin().thenLoop("animation.star_eater.disk");
    private static final RawAnimation SLAM = RawAnimation.begin().thenPlay("animation.star_eater.slam");
    private static final RawAnimation SURGE = RawAnimation.begin().thenPlay("animation.star_eater.surge");

    private final AnimatableInstanceCache geckoCache = GeckoLibUtil.createInstanceCache(this);
    private final ServerBossEvent bossEvent = new ServerBossEvent(getDisplayName(),
            BossEvent.BossBarColor.PURPLE, BossEvent.BossBarOverlay.NOTCHED_10);
    private final StarEaterPart[] parts;
    private final WorldEatingAura aura = new WorldEatingAura(this);

    private int blocksEaten;
    private int lastConsumeEffect;

    // Growth animation. Height runs from fromHeight to toHeight while growTicks counts down.
    private float fromHeight = GrowthStage.SEED.height();
    private float toHeight = GrowthStage.SEED.height();
    private int growTicks;

    private float staggerDamage;
    private int staggerTicks;
    private int staggerCooldown;
    /** Set above 1 by {@link GravitySurgeGoal} for as long as it runs. */
    private float gravityMultiplier = 1.0F;

    /** Client-side: how long the local player has been off the ground inside the gravity well. */
    private int playerAirTicks;
    // Client-side: the beam end last tick, so that the renderer can smooth it.
    private Vec3 beamEndOld = Vec3.ZERO;
    private Vec3 beamEndNow = Vec3.ZERO;

    public StarEaterEntity(EntityType<? extends StarEaterEntity> type, Level level) {
        super(type, level);
        this.noPhysics = true;
        this.setNoGravity(true);
        this.blocksBuilding = false; // or nobody could place a block inside the mostly empty outer box
        this.xpReward = 500;
        this.moveControl = new StarEaterMoveControl(this);
        this.parts = new StarEaterPart[] {
                //                        name       width  height  up     forward  damage taken
                new StarEaterPart(this, "crown",     0.34F, 0.22F, 0.78F, 0.00F, 1.0F),
                new StarEaterPart(this, "core",      0.46F, 0.34F, 0.44F, 0.00F, 1.25F),
                new StarEaterPart(this, "maw",       0.24F, 0.20F, 0.50F, 0.20F, 1.5F),
                new StarEaterPart(this, "tentacles", 0.40F, 0.44F, 0.00F, 0.00F, 0.75F)
        };
        // Part ids must directly follow the parent id on both sides, or hits on a part reach the wrong entity.
        this.setId(ENTITY_COUNTER.getAndAdd(this.parts.length + 1) + 1);
    }

    public static AttributeSupplier.Builder createAttributes() {
        return Monster.createMonsterAttributes()
                .add(Attributes.MAX_HEALTH, GrowthStage.SEED.maxHealth())
                .add(Attributes.ATTACK_DAMAGE, GrowthStage.SEED.attackDamage())
                .add(Attributes.MOVEMENT_SPEED, GrowthStage.SEED.speed())
                .add(Attributes.ARMOR, 8.0D)
                .add(Attributes.KNOCKBACK_RESISTANCE, 1.0D)
                .add(Attributes.FOLLOW_RANGE, 96.0D);
    }

    @Override
    protected void registerGoals() {
        // Attacks share the JUMP flag, which a flyer never uses, so only one attack can run at a time while the
        // movement goals (MOVE) keep going underneath it.
        this.goalSelector.addGoal(1, new VaporizeBeamGoal(this));
        this.goalSelector.addGoal(2, new GravitySurgeGoal(this));
        this.goalSelector.addGoal(3, new TentacleSlamGoal(this));
        this.goalSelector.addGoal(4, new HuntTargetGoal(this));
        this.goalSelector.addGoal(5, new SeekFreshTerrainGoal(this));

        this.targetSelector.addGoal(1, new HurtByTargetGoal(this));
        this.targetSelector.addGoal(2, new SenseMassGoal(this));
    }

    @Override
    protected void defineSynchedData() {
        super.defineSynchedData();
        this.entityData.define(DATA_STAGE, 0);
        this.entityData.define(DATA_STAGGERED, false);
        this.entityData.define(DATA_GRAVITY, 0.0F);
        this.entityData.define(DATA_BEAM_PHASE, BEAM_OFF);
        this.entityData.define(DATA_BEAM_END, new Vector3f());
    }

    // ------------------------------------------------------------------------------------------------ ticking

    @Override
    public void aiStep() {
        super.aiStep();
        tickGrowth();
        positionParts();
        applyGravityWell();
        if (level().isClientSide) {
            tickClient();
        }
    }

    @Override
    protected void customServerAiStep() {
        super.customServerAiStep();
        this.bossEvent.setProgress(getHealth() / getMaxHealth());
        tickStagger();

        boolean canAct = canAct();
        float gravity = canAct ? getStage().gravityStrength() * this.gravityMultiplier : 0.0F;
        this.entityData.set(DATA_GRAVITY, gravity);

        this.aura.tick(canAct);
        // Every tick, because nothing calls remove() when a chunk unloads. The stored place must match the saved entity.
        StarEaterTracker.get((ServerLevel) level()).track(this);
        // Growth waits for a stagger to end, so breaking its feeding always buys the full window.
        if (canAct) {
            GrowthStage earned = GrowthStage.forBlocksEaten(this.blocksEaten);
            if (earned.ordinal() > getStage().ordinal()) {
                evolveTo(GrowthStage.byIndex(getStage().ordinal() + 1));
            }
        }
    }

    private void tickStagger() {
        if (this.staggerCooldown > 0) {
            this.staggerCooldown--;
        }
        if (this.staggerTicks > 0) {
            if (--this.staggerTicks == 0) {
                this.entityData.set(DATA_STAGGERED, false);
                this.staggerCooldown = STAGGER_COOLDOWN_TICKS;
            }
        } else if (this.staggerDamage > 0.0F) {
            // Built-up damage fades over about ten seconds, so it takes real pressure and not a slow drip.
            this.staggerDamage = Math.max(0.0F, this.staggerDamage - getMaxHealth() * STAGGER_DAMAGE_SHARE / 200.0F);
        }
    }

    private void tickClient() {
        this.beamEndOld = this.beamEndNow;
        this.beamEndNow = new Vec3(this.entityData.get(DATA_BEAM_END));
        if (getBeamPhase() == BEAM_OFF || this.beamEndOld.equals(Vec3.ZERO)) {
            this.beamEndOld = this.beamEndNow;
        }

        // Motes of light falling into the core.
        if (isAlive() && !isStaggered()) {
            float h = getCurrentHeight(1.0F);
            Vec3 core = getCorePosition(1.0F);
            for (int i = 0; i < 2 + getStage().ordinal() * 2; i++) {
                Vec3 from = new Vec3(this.random.nextGaussian(), this.random.nextGaussian(), this.random.nextGaussian())
                        .normalize().scale(h * 0.5D);
                level().addAlwaysVisibleParticle(ParticleTypes.REVERSE_PORTAL, true,
                        core.x + from.x, core.y + from.y, core.z + from.z,
                        -from.x * 0.06D, -from.y * 0.06D, -from.z * 0.06D);
            }
        }
    }

    // ------------------------------------------------------------------------------------------------ feeding and growth

    /** Called when one block reaches the core. */
    public void consumeBlock(BlockState state) {
        if (!isAlive()) {
            return;
        }
        this.blocksEaten++;
        heal(StarEaterConfig.HEAL_PER_BLOCK.get().floatValue());

        if (this.tickCount - this.lastConsumeEffect >= 6 && level() instanceof ServerLevel serverLevel) {
            this.lastConsumeEffect = this.tickCount;
            Vec3 core = getCorePosition(1.0F);
            double spread = getCurrentHeight(1.0F) * 0.08D;
            serverLevel.sendParticles(new BlockParticleOption(ParticleTypes.BLOCK, state),
                    core.x, core.y, core.z, 12, spread, spread, spread, 0.1D);
            playSound(ModSounds.CONSUME.get(), 1.0F + getStage().ordinal(), 0.9F + this.random.nextFloat() * 0.2F);
        }
    }

    private void evolveTo(GrowthStage next) {
        double oldMax = getMaxHealth();
        this.entityData.set(DATA_STAGE, next.ordinal()); // starts the growth on both sides, see onSyncedDataUpdated
        applyStageAttributes(next);
        setHealth((float) (getHealth() + next.maxHealth() - oldMax));
        setBeamPhase(BEAM_OFF);
        playSound(ModSounds.ROAR.get(), 8.0F, 1.0F);

        Component message = Component.translatable("message.stareater.evolve_" + next.number())
                .withStyle(ChatFormatting.LIGHT_PURPLE);
        this.bossEvent.getPlayers().forEach(player -> player.displayClientMessage(message, true));
    }

    private void applyStageAttributes(GrowthStage stage) {
        setBase(Attributes.MAX_HEALTH, stage.maxHealth());
        setBase(Attributes.ATTACK_DAMAGE, stage.attackDamage());
        setBase(Attributes.MOVEMENT_SPEED, stage.speed());
        this.bossEvent.setName(getDisplayName());
    }

    private void setBase(net.minecraft.world.entity.ai.attributes.Attribute attribute, double value) {
        AttributeInstance instance = getAttribute(attribute);
        if (instance != null) {
            instance.setBaseValue(value);
        }
    }

    @Override
    public void onSyncedDataUpdated(EntityDataAccessor<?> key) {
        super.onSyncedDataUpdated(key);
        if (DATA_STAGE.equals(key)) {
            this.fromHeight = getCurrentHeight(1.0F);
            this.toHeight = getStage().height();
            // An entity that has just loaded or come into view is already this big, so it does not replay the growth.
            this.growTicks = this.tickCount > 0 && this.fromHeight != this.toHeight ? EVOLVE_TICKS : 0;
            refreshDimensions();
        }
    }

    private void tickGrowth() {
        if (this.growTicks > 0) {
            this.growTicks--;
            if (this.growTicks % 4 == 0) {
                refreshDimensions();
            }
        }
    }

    /** Height in blocks right now, including the swelling between two stages. */
    public float getCurrentHeight(float partialTick) {
        if (this.growTicks <= 0) {
            return this.toHeight;
        }
        float t = Mth.clamp((EVOLVE_TICKS - this.growTicks + partialTick) / EVOLVE_TICKS, 0.0F, 1.0F);
        return Mth.lerp(t * t * (3.0F - 2.0F * t), this.fromHeight, this.toHeight);
    }

    @Override
    public EntityDimensions getDimensions(Pose pose) {
        float h = getCurrentHeight(1.0F);
        return EntityDimensions.scalable(h * WIDTH_RATIO, h);
    }

    @Override
    protected float getStandingEyeHeight(Pose pose, EntityDimensions size) {
        return size.height * CORE_HEIGHT;
    }

    // ------------------------------------------------------------------------------------------------ gravity well

    /**
     * Stage 2 and up drags everything nearby towards the core. A client owns its own player's movement, so each client
     * pulls its own player and the server pulls everything else. Pushing players from the server would stutter and send
     * a packet per player per tick.
     */
    private void applyGravityWell() {
        float strength = this.entityData.get(DATA_GRAVITY);
        if (strength <= 0.0F || !isAlive()) {
            return;
        }
        if (level().isClientSide) {
            for (Player player : level().players()) {
                if (player.isLocalPlayer()) {
                    pullLocalPlayer(player, strength);
                }
            }
        } else if (this.tickCount % 2 == 0) {
            // Every second tick at double strength halves the entity lookups with no visible difference.
            pullEntities(strength * 2.0F);
        }
    }

    private void pullLocalPlayer(Player player, float strength) {
        Entity body = player.getRootVehicle(); // a boat or a horse is no anchor
        if (!isPullable(player) || !body.isControlledByLocalInstance()) {
            return;
        }
        this.playerAirTicks = body.onGround() || body.isInWater() ? 0 : this.playerAirTicks + 1;
        // Players get low gravity for a moment and never weightlessness, or they would hang in the air for the whole fight.
        boolean lift = this.playerAirTicks < MAX_PLAYER_LIFT_TICKS && !player.hasEffect(MobEffects.SLOW_FALLING);
        pull(body, strength, lift ? MAX_PLAYER_LIFT : 0.0D);
    }

    private void pullEntities(float strength) {
        double radius = getStage().gravityRadius();
        Vec3 core = getCorePosition(1.0F);
        double contact = getConsumeRadius();
        int pulled = 0;
        for (Entity entity : level().getEntities(this, AABB.ofSize(core, radius * 2, radius * 2, radius * 2), this::isPullable)) {
            boolean touching = entity.getBoundingBox().distanceToSqr(core) < contact * contact;
            if (touching && entity instanceof ItemEntity) {
                entity.discard();
                continue;
            }
            if (touching && entity instanceof LivingEntity living) {
                living.hurt(ModDamage.source(ModDamage.DEVOURED, this), (float) getStage().attackDamage() * 0.5F);
            }
            if (entity instanceof ServerPlayer player && player.distanceToSqr(core) < radius * radius) {
                // Falling slowly near the boss looks like a fly hack to a dedicated server, which kicks after 80 ticks.
                player.connection.aboveGroundTickCount = 0;
                player.connection.aboveGroundVehicleTickCount = 0;
            }
            if (!(entity instanceof Player) && !entity.isPassenger() && !entity.isVehicle() && pulled++ < MAX_PULLED_ENTITIES) {
                pull(entity, strength * LOOSE_ENTITY_PULL, Double.MAX_VALUE);
            }
        }
    }

    private boolean isPullable(Entity entity) {
        return entity.isAlive()
                && EntitySelector.NO_CREATIVE_OR_SPECTATOR.test(entity)
                && !entity.noPhysics
                && !entity.isNoGravity()
                && !(entity instanceof PartEntity<?>)
                && !(entity instanceof StarEaterEntity)
                && !(entity instanceof DevouredBlockEntity)
                && !(entity instanceof Projectile);
    }

    private void pull(Entity entity, float strength, double maxLift) {
        double radius = getStage().gravityRadius();
        Vec3 toCore = getCorePosition(1.0F).subtract(entity.getBoundingBox().getCenter());
        double distance = toCore.length();
        if (distance > radius || distance < 0.5D) {
            return;
        }
        double acceleration = strength * (1.0D - distance / radius);
        if (entity.isShiftKeyDown() && entity.onGround()) {
            acceleration *= 0.4D; // sneaking digs your heels in
        }
        Vec3 push = toCore.scale(acceleration / distance);
        entity.setDeltaMovement(entity.getDeltaMovement().add(push.x, Math.min(push.y, maxLift), push.z));
    }

    // ------------------------------------------------------------------------------------------------ damage, stagger, death

    /** Damage that landed on one of the hit boxes. */
    boolean hurtPart(StarEaterPart part, DamageSource source, float amount) {
        return hurt(source, amount * part.damageMultiplier());
    }

    @Override
    public boolean hurt(DamageSource source, float amount) {
        if (isEvolving() && !source.is(DamageTypeTags.BYPASSES_INVULNERABILITY)) {
            return false;
        }
        float before = getHealth();
        boolean hurt = super.hurt(source, isStaggered() ? amount * STAGGER_DAMAGE_BONUS : amount);
        if (hurt && !level().isClientSide && isAlive() && !isStaggered() && this.staggerCooldown <= 0) {
            this.staggerDamage += Math.max(0.0F, before - getHealth());
            if (this.staggerDamage >= getMaxHealth() * STAGGER_DAMAGE_SHARE) {
                stagger();
            }
        }
        return hurt;
    }

    /**
     * Vanilla casts one ray per half block of the hit box for every explosion, which is about 460,000 rays at stage 3 and
     * would freeze the server for each TNT. {@link ExplosionDamage} hurts the boss once, with a distance check instead.
     */
    @Override
    public boolean ignoreExplosion() {
        return true;
    }

    void hurtByExplosion(DamageSource source, Vec3 center, float radius) {
        double distance = Double.MAX_VALUE;
        for (StarEaterPart part : this.parts) {
            distance = Math.min(distance, Math.sqrt(part.getBoundingBox().distanceToSqr(center)));
        }
        double impact = 1.0D - distance / (radius * 2.0D);
        if (impact > 0.0D) {
            // The vanilla formula, for a target with nothing in the way.
            hurt(source, (float) (int) ((impact * impact + impact) / 2.0D * 7.0D * radius * 2.0D + 1.0D));
        }
    }

    /**
     * Enough damage in a short time makes the Star-Eater choke for five seconds: the aura, gravity and beam stop,
     * blocks in flight fall, and it takes more damage. Without this window its healing outruns most players.
     */
    private void stagger() {
        this.staggerDamage = 0.0F;
        this.staggerTicks = STAGGER_TICKS;
        this.entityData.set(DATA_STAGGERED, true);
        setBeamPhase(BEAM_OFF);
        playSound(ModSounds.STAGGER.get(), 6.0F, 1.0F);
    }

    @Override
    public boolean isInvulnerableTo(DamageSource source) {
        return source.getEntity() == this
                || source.is(DamageTypeTags.IS_FALL)
                || source.is(DamageTypeTags.IS_DROWNING)
                || source.is(DamageTypes.IN_WALL)
                || source.is(DamageTypes.CRAMMING)
                || super.isInvulnerableTo(source);
    }

    @Override
    public void die(DamageSource source) {
        super.die(source);
        if (isDeadOrDying() && !level().isClientSide) {
            setBeamPhase(BEAM_OFF);
            this.entityData.set(DATA_GRAVITY, 0.0F);
            this.bossEvent.setProgress(0.0F);
            Component message = Component.translatable("message.stareater.death").withStyle(ChatFormatting.LIGHT_PURPLE);
            this.bossEvent.getPlayers().forEach(player -> player.sendSystemMessage(message));
        }
    }

    @Override
    protected void tickDeath() {
        this.deathTime++;
        if (level() instanceof ServerLevel serverLevel) {
            float h = getCurrentHeight(1.0F);
            if (this.deathTime % 5 == 0) {
                serverLevel.sendParticles(ParticleTypes.EXPLOSION, getX(), getY() + h * 0.5D, getZ(),
                        6, h * 0.2D, h * 0.25D, h * 0.2D, 0.0D);
            }
            if (this.deathTime >= DEATH_TICKS && !isRemoved()) {
                serverLevel.sendParticles(ParticleTypes.SONIC_BOOM, getX(), getY() + h * CORE_HEIGHT, getZ(),
                        1, 0.0D, 0.0D, 0.0D, 0.0D);
                serverLevel.broadcastEntityEvent(this, (byte) 60);
                remove(RemovalReason.KILLED);
            }
        }
    }

    // ------------------------------------------------------------------------------------------------ state for goals and rendering

    public GrowthStage getStage() {
        return GrowthStage.byIndex(this.entityData.get(DATA_STAGE));
    }

    public int getBlocksEaten() {
        return this.blocksEaten;
    }

    public WorldEatingAura getAura() {
        return this.aura;
    }

    public boolean isEvolving() {
        return this.growTicks > 0;
    }

    public boolean isStaggered() {
        return this.entityData.get(DATA_STAGGERED);
    }

    /** False while it is growing, choking or dying. No goal may start or continue then. */
    public boolean canAct() {
        return isAlive() && !isEvolving() && !isStaggered();
    }

    public void setGravityMultiplier(float multiplier) {
        this.gravityMultiplier = multiplier;
    }

    public byte getBeamPhase() {
        return this.entityData.get(DATA_BEAM_PHASE);
    }

    public void setBeamPhase(byte phase) {
        this.entityData.set(DATA_BEAM_PHASE, phase);
    }

    public void setBeamEnd(Vec3 end) {
        this.entityData.set(DATA_BEAM_END, end.toVector3f());
    }

    /** Client only: where the beam ends, smoothed between ticks. */
    public Vec3 getBeamEnd(float partialTick) {
        return this.beamEndOld.lerp(this.beamEndNow, partialTick);
    }

    /** The point that blocks and players are pulled towards. */
    public Vec3 getCorePosition(float partialTick) {
        return getPosition(partialTick).add(0.0D, getCurrentHeight(partialTick) * CORE_HEIGHT, 0.0D);
    }

    /** The open maw at the front of the core, where the beam starts. */
    public Vec3 getMawPosition(float partialTick) {
        float yaw = Mth.rotLerp(partialTick, this.yRotO, getYRot()) * Mth.DEG_TO_RAD;
        double forward = getCurrentHeight(partialTick) * 0.2D;
        return getCorePosition(partialTick).add(-Mth.sin(yaw) * forward, 0.0D, Mth.cos(yaw) * forward);
    }

    /** How close to the core a block has to get before it counts as eaten. */
    public double getConsumeRadius() {
        return getCurrentHeight(1.0F) * 0.18D;
    }

    // ------------------------------------------------------------------------------------------------ hit boxes

    private void positionParts() {
        float yaw = getYRot() * Mth.DEG_TO_RAD;
        float h = getCurrentHeight(1.0F);
        for (StarEaterPart part : this.parts) {
            part.follow(h, -Mth.sin(yaw), Mth.cos(yaw));
        }
    }

    @Override
    public void setId(int id) {
        super.setId(id);
        for (int i = 0; i < this.parts.length; i++) {
            this.parts[i].setId(id + i + 1);
        }
    }

    @Override
    public boolean isMultipartEntity() {
        return true;
    }

    @Override
    public PartEntity<?>[] getParts() {
        return this.parts;
    }

    /** Only the parts can be hit. The outer box is mostly air between the tentacles. */
    @Override
    public boolean isPickable() {
        return false;
    }

    // ------------------------------------------------------------------------------------------------ movement and per-tick cost

    @Override
    public void travel(Vec3 input) {
        if (isControlledByLocalInstance()) {
            move(MoverType.SELF, getDeltaMovement());
            setDeltaMovement(getDeltaMovement().scale(0.91D));
        }
        calculateEntityAnimation(false);
    }

    @Override
    protected BodyRotationControl createBodyControl() {
        return new BodyRotationControl(this) {
            @Override
            public void clientTick() {
                StarEaterEntity.this.yBodyRot = StarEaterEntity.this.getYRot();
                StarEaterEntity.this.yHeadRot = StarEaterEntity.this.getYRot();
            }
        };
    }

    /** Vanilla walks every block in the hit box here on every tick, which is about 45,000 blocks at stage 3. */
    @Override
    protected boolean updateInWaterStateAndDoFluidPushing() {
        return false;
    }

    /** Skips an entity search over the whole hit box every tick. */
    @Override
    protected void pushEntities() {
    }

    @Override
    public boolean isPushable() {
        return false;
    }

    @Override
    public void push(double x, double y, double z) {
    }

    @Override
    protected void checkFallDamage(double y, boolean onGround, BlockState state, BlockPos pos) {
    }

    @Override
    public boolean canBeAffected(MobEffectInstance effect) {
        return false;
    }

    @Override
    public boolean canChangeDimensions() {
        return false;
    }

    // ------------------------------------------------------------------------------------------------ persistence and boss bar

    @Override
    public void addAdditionalSaveData(CompoundTag tag) {
        super.addAdditionalSaveData(tag);
        tag.putInt("Stage", getStage().number());
        tag.putInt("BlocksEaten", this.blocksEaten);
    }

    /** {@code /summon stareater:star_eater ~ ~ ~ {Stage:3}} works, and starts at full health for that stage. */
    @Override
    public void readAdditionalSaveData(CompoundTag tag) {
        super.readAdditionalSaveData(tag);
        this.blocksEaten = tag.getInt("BlocksEaten");
        if (tag.contains("Stage")) {
            GrowthStage stage = GrowthStage.byIndex(tag.getInt("Stage") - 1);
            boolean changedByCommand = this.tickCount > 0 && stage != getStage();
            // Resetting the meal count lets "/data merge ... {Stage:1}" really shrink a living boss.
            if (changedByCommand || this.blocksEaten < stage.blocksRequired()) {
                this.blocksEaten = stage.blocksRequired();
            }
            this.entityData.set(DATA_STAGE, stage.ordinal());
            applyStageAttributes(stage);
            setHealth(tag.contains("Health") && !changedByCommand ? tag.getFloat("Health") : getMaxHealth());
        }
    }

    @Override
    public void onAddedToWorld() {
        super.onAddedToWorld();
        if (level() instanceof ServerLevel serverLevel) {
            StarEaterTracker.get(serverLevel).track(this);
        }
    }

    @Override
    public void remove(RemovalReason reason) {
        if (reason.shouldDestroy() && level() instanceof ServerLevel serverLevel) {
            StarEaterTracker.get(serverLevel).remove(getUUID(), serverLevel.getServer().overworld().getGameTime());
        }
        super.remove(reason);
    }

    @Override
    public boolean requiresCustomPersistence() {
        return true;
    }

    @Override
    public void startSeenByPlayer(ServerPlayer player) {
        super.startSeenByPlayer(player);
        this.bossEvent.addPlayer(player);
    }

    @Override
    public void stopSeenByPlayer(ServerPlayer player) {
        super.stopSeenByPlayer(player);
        this.bossEvent.removePlayer(player);
    }

    @Override
    protected Component getTypeName() {
        return Component.translatable("entity.stareater.star_eater.stage_" + getStage().number());
    }

    // ------------------------------------------------------------------------------------------------ sound and rendering

    @Override
    protected SoundEvent getAmbientSound() {
        return ModSounds.AMBIENT.get();
    }

    @Override
    protected SoundEvent getHurtSound(DamageSource source) {
        return ModSounds.HURT.get();
    }

    @Override
    protected SoundEvent getDeathSound() {
        return ModSounds.DEATH.get();
    }

    @Override
    protected float getSoundVolume() {
        return 3.0F + getStage().ordinal() * 2.0F;
    }

    @Override
    public boolean shouldRenderAtSqrDistance(double distance) {
        return distance < 512.0D * 512.0D;
    }

    @Override
    public AABB getBoundingBoxForCulling() {
        return getBoundingBox().inflate(getCurrentHeight(1.0F) * 0.3D);
    }

    @Override
    public void registerControllers(AnimatableManager.ControllerRegistrar controllers) {
        controllers.add(new AnimationController<>(this, "body", 10, StarEaterEntity::chooseBodyAnimation));
        // An attack that is cut short must also stop on screen, or it hides the stagger that players are waiting for.
        controllers.add(new AnimationController<>(this, ACTION_CONTROLLER, 4, state ->
                !state.getAnimatable().isAttackCutShort() && state.getController().isPlayingTriggeredAnimation()
                        ? PlayState.CONTINUE : PlayState.STOP)
                .receiveTriggeredAnimations()
                .triggerableAnim(ANIM_SLAM, SLAM)
                .triggerableAnim(ANIM_SURGE, SURGE));
        // The disk has its own controller, so it never rewinds when the body changes clips.
        controllers.add(new AnimationController<>(this, "disk", 0, state -> state.setAndContinue(DISK)));
    }

    /**
     * Client side. Not simply !canAct(): the client's growth timer ends up to a tick after the server's, and the first
     * attack after growing would lose its animation.
     */
    private boolean isAttackCutShort() {
        return !isAlive() || isStaggered() || this.growTicks > EVOLVE_TICKS / 2;
    }

    private static PlayState chooseBodyAnimation(AnimationState<StarEaterEntity> state) {
        StarEaterEntity boss = state.getAnimatable();
        RawAnimation next;
        if (boss.isDeadOrDying()) {
            next = DEATH;
        } else if (boss.isEvolving()) {
            next = EVOLVE;
        } else if (boss.isStaggered()) {
            next = STAGGER;
        } else if (boss.getBeamPhase() == BEAM_FIRING) {
            next = BEAM_FIRE;
        } else if (boss.getBeamPhase() == BEAM_CHARGING) {
            next = BEAM_CHARGE;
        } else {
            next = state.isMoving() ? DRIFT : IDLE;
        }
        return state.setAndContinue(next);
    }

    @Override
    public AnimatableInstanceCache getAnimatableInstanceCache() {
        return this.geckoCache;
    }
}
