package dev.stareater;

import dev.stareater.entity.StarEaterEntity;
import dev.stareater.registry.ModEntities;
import dev.stareater.registry.ModItems;
import dev.stareater.registry.ModSounds;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.world.item.CreativeModeTabs;
import net.minecraftforge.event.BuildCreativeModeTabContentsEvent;
import net.minecraftforge.event.entity.EntityAttributeCreationEvent;
import net.minecraftforge.eventbus.api.IEventBus;
import net.minecraftforge.fml.ModLoadingContext;
import net.minecraftforge.fml.common.Mod;
import net.minecraftforge.fml.config.ModConfig;
import net.minecraftforge.fml.javafmlmod.FMLJavaModLoadingContext;
import software.bernie.geckolib.GeckoLib;

@Mod(StarEaterMod.MOD_ID)
public final class StarEaterMod {

    public static final String MOD_ID = "stareater";

    public StarEaterMod() {
        IEventBus modBus = FMLJavaModLoadingContext.get().getModEventBus();

        ModEntities.ENTITY_TYPES.register(modBus);
        ModItems.ITEMS.register(modBus);
        ModSounds.SOUND_EVENTS.register(modBus);

        modBus.addListener(StarEaterMod::registerAttributes);
        modBus.addListener(StarEaterMod::fillCreativeTabs);

        ModLoadingContext.get().registerConfig(ModConfig.Type.COMMON, StarEaterConfig.SPEC);
        GeckoLib.initialize();
    }

    public static ResourceLocation id(String path) {
        return new ResourceLocation(MOD_ID, path);
    }

    private static void registerAttributes(EntityAttributeCreationEvent event) {
        event.put(ModEntities.STAR_EATER.get(), StarEaterEntity.createAttributes().build());
    }

    private static void fillCreativeTabs(BuildCreativeModeTabContentsEvent event) {
        if (event.getTabKey() == CreativeModeTabs.SPAWN_EGGS) {
            event.accept(ModItems.STAR_EATER_SPAWN_EGG);
        }
    }
}
