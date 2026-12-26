package dev.stareater.entity;

import dev.stareater.StarEaterMod;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.Set;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.level.Explosion;
import net.minecraftforge.event.level.ExplosionEvent;
import net.minecraftforge.eventbus.api.SubscribeEvent;
import net.minecraftforge.fml.common.Mod;

/** Applies explosion damage to a Star-Eater once per explosion. See {@link StarEaterEntity#ignoreExplosion()}. */
@Mod.EventBusSubscriber(modid = StarEaterMod.MOD_ID, bus = Mod.EventBusSubscriber.Bus.FORGE)
public final class ExplosionDamage {

    @SubscribeEvent
    public static void onDetonate(ExplosionEvent.Detonate event) {
        Set<StarEaterEntity> hit = Collections.newSetFromMap(new IdentityHashMap<>());
        for (Entity entity : event.getAffectedEntities()) {
            if (entity instanceof StarEaterEntity boss) {
                hit.add(boss);
            } else if (entity instanceof StarEaterPart part) {
                hit.add(part.getParent());
            }
        }
        Explosion explosion = event.getExplosion();
        hit.forEach(boss -> boss.hurtByExplosion(explosion.getDamageSource(), explosion.getPosition(), explosion.radius));
    }

    private ExplosionDamage() {
    }
}
