package dev.stareater.registry;

import dev.stareater.StarEaterMod;
import net.minecraft.sounds.SoundEvent;
import net.minecraftforge.registries.DeferredRegister;
import net.minecraftforge.registries.ForgeRegistries;
import net.minecraftforge.registries.RegistryObject;

/** Each event is a slowed-down vanilla sound, mapped in assets/stareater/sounds.json. */
public final class ModSounds {

    public static final DeferredRegister<SoundEvent> SOUND_EVENTS =
            DeferredRegister.create(ForgeRegistries.SOUND_EVENTS, StarEaterMod.MOD_ID);

    public static final RegistryObject<SoundEvent> AMBIENT = register("entity.star_eater.ambient");
    public static final RegistryObject<SoundEvent> HURT = register("entity.star_eater.hurt");
    public static final RegistryObject<SoundEvent> DEATH = register("entity.star_eater.death");
    public static final RegistryObject<SoundEvent> ROAR = register("entity.star_eater.roar");
    public static final RegistryObject<SoundEvent> CONSUME = register("entity.star_eater.consume");
    public static final RegistryObject<SoundEvent> BEAM_CHARGE = register("entity.star_eater.beam_charge");
    public static final RegistryObject<SoundEvent> BEAM_FIRE = register("entity.star_eater.beam_fire");
    public static final RegistryObject<SoundEvent> STAGGER = register("entity.star_eater.stagger");

    private static RegistryObject<SoundEvent> register(String name) {
        return SOUND_EVENTS.register(name, () -> SoundEvent.createVariableRangeEvent(StarEaterMod.id(name)));
    }

    private ModSounds() {
    }
}
