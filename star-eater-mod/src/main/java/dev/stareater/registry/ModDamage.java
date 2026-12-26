package dev.stareater.registry;

import dev.stareater.StarEaterMod;
import net.minecraft.core.registries.Registries;
import net.minecraft.resources.ResourceKey;
import net.minecraft.world.damagesource.DamageSource;
import net.minecraft.world.damagesource.DamageType;
import net.minecraft.world.entity.Entity;

/** Damage types are data-driven in 1.20; the JSON lives in data/stareater/damage_type. */
public final class ModDamage {

    public static final ResourceKey<DamageType> STAR_BEAM = key("star_beam");
    public static final ResourceKey<DamageType> DEVOURED = key("devoured");

    public static DamageSource source(ResourceKey<DamageType> key, Entity attacker) {
        return new DamageSource(attacker.level().registryAccess()
                .registryOrThrow(Registries.DAMAGE_TYPE).getHolderOrThrow(key), attacker);
    }

    private static ResourceKey<DamageType> key(String name) {
        return ResourceKey.create(Registries.DAMAGE_TYPE, StarEaterMod.id(name));
    }

    private ModDamage() {
    }
}
