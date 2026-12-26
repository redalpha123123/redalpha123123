package dev.stareater.registry;

import dev.stareater.StarEaterMod;
import net.minecraft.world.item.Item;
import net.minecraftforge.common.ForgeSpawnEggItem;
import net.minecraftforge.registries.DeferredRegister;
import net.minecraftforge.registries.ForgeRegistries;
import net.minecraftforge.registries.RegistryObject;

public final class ModItems {

    public static final DeferredRegister<Item> ITEMS =
            DeferredRegister.create(ForgeRegistries.ITEMS, StarEaterMod.MOD_ID);

    public static final RegistryObject<ForgeSpawnEggItem> STAR_EATER_SPAWN_EGG = ITEMS.register("star_eater_spawn_egg",
            () -> new ForgeSpawnEggItem(ModEntities.STAR_EATER, 0x150A24, 0x6FF2FF, new Item.Properties()));

    private ModItems() {
    }
}
