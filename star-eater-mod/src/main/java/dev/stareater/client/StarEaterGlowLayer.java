package dev.stareater.client;

import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.blaze3d.vertex.VertexConsumer;
import dev.stareater.StarEaterMod;
import dev.stareater.entity.StarEaterEntity;
import net.minecraft.client.renderer.LightTexture;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.RenderType;
import net.minecraft.client.renderer.texture.OverlayTexture;
import software.bernie.geckolib.cache.object.BakedGeoModel;
import software.bernie.geckolib.cache.texture.AutoGlowingTexture;
import software.bernie.geckolib.renderer.GeoRenderer;
import software.bernie.geckolib.renderer.layer.GeoRenderLayer;

/**
 * Draws the eyes, cracks and accretion disk at full brightness.
 *
 * <p>GeckoLib builds the glow texture from star_eater_glowmask.png. Its own glow layer leaves the overlay texture
 * unbound, which turns every glowing pixel black on some graphics drivers, and it sorts all faces each frame. This
 * layer binds the overlay, and needs no sorting because the mask is fully opaque.
 */
final class StarEaterGlowLayer extends GeoRenderLayer<StarEaterEntity> {

    private static final RenderType GLOW = StarEaterRenderTypes.glow(StarEaterMod.id("textures/entity/star_eater_glowmask.png"));

    StarEaterGlowLayer(GeoRenderer<StarEaterEntity> renderer) {
        super(renderer);
    }

    @Override
    public void render(PoseStack pose, StarEaterEntity boss, BakedGeoModel model, RenderType renderType,
                       MultiBufferSource buffers, VertexConsumer buffer, float partialTick, int light, int overlay) {
        AutoGlowingTexture.getRenderType(getTextureResource(boss)); // creates the glow texture on first use
        getRenderer().reRender(model, pose, buffers, boss, GLOW, buffers.getBuffer(GLOW), partialTick,
                LightTexture.FULL_BRIGHT, OverlayTexture.NO_OVERLAY, 1.0F, 1.0F, 1.0F, 1.0F);
    }
}
