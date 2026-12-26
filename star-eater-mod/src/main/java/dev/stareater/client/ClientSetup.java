package dev.stareater.client;

import dev.stareater.StarEaterMod;
import dev.stareater.registry.ModEntities;
import net.minecraftforge.api.distmarker.Dist;
import net.minecraftforge.client.event.EntityRenderersEvent;
import net.minecraftforge.eventbus.api.SubscribeEvent;
import net.minecraftforge.fml.common.Mod;

/** Only loaded on a client, so a dedicated server never touches rendering classes. */
@Mod.EventBusSubscriber(modid = StarEaterMod.MOD_ID, bus = Mod.EventBusSubscriber.Bus.MOD, value = Dist.CLIENT)
public final class ClientSetup {

    @SubscribeEvent
    public static void registerRenderers(EntityRenderersEvent.RegisterRenderers event) {
        event.registerEntityRenderer(ModEntities.STAR_EATER.get(), StarEaterRenderer::new);
        event.registerEntityRenderer(ModEntities.DEVOURED_BLOCK.get(), DevouredBlockRenderer::new);
    }

    private ClientSetup() {
    }
}
