package dev.stareater.registry;

import dev.stareater.StarEaterMod;
import dev.stareater.entity.DevouredBlockEntity;
import dev.stareater.entity.GrowthStage;
import dev.stareater.entity.StarEaterEntity;
import net.minecraft.world.entity.EntityType;
import net.minecraft.world.entity.MobCategory;
import net.minecraftforge.registries.DeferredRegister;
import net.minecraftforge.registries.ForgeRegistries;
import net.minecraftforge.registries.RegistryObject;

public final class ModEntities {

    public static final DeferredRegister<EntityType<?>> ENTITY_TYPES =
            DeferredRegister.create(ForgeRegistries.ENTITY_TYPES, StarEaterMod.MOD_ID);

    public static final RegistryObject<EntityType<StarEaterEntity>> STAR_EATER = ENTITY_TYPES.register("star_eater",
            () -> EntityType.Builder.of(StarEaterEntity::new, MobCategory.MONSTER)
                    .sized(GrowthStage.SEED.height() * StarEaterEntity.WIDTH_RATIO, GrowthStage.SEED.height())
                    .fireImmune()
                    .clientTrackingRange(16)
                    .updateInterval(2)
                    .build("star_eater"));

    /** Both sides run the same homing maths, so this type almost never needs a position packet. */
    public static final RegistryObject<EntityType<DevouredBlockEntity>> DEVOURED_BLOCK = ENTITY_TYPES.register("devoured_block",
            () -> EntityType.Builder.<DevouredBlockEntity>of(DevouredBlockEntity::new, MobCategory.MISC)
                    .sized(0.98F, 0.98F)
                    .fireImmune()
                    .clientTrackingRange(8)
                    .updateInterval(20)
                    .setShouldReceiveVelocityUpdates(false)
                    .build("devoured_block"));

    private ModEntities() {
    }
}
