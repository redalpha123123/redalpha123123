package dev.stareater.client;

import com.mojang.blaze3d.vertex.PoseStack;
import dev.stareater.StarEaterMod;
import dev.stareater.entity.StarEaterEntity;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.culling.Frustum;
import net.minecraft.client.renderer.entity.EntityRendererProvider;
import software.bernie.geckolib.cache.object.BakedGeoModel;
import software.bernie.geckolib.model.DefaultedEntityGeoModel;
import software.bernie.geckolib.renderer.GeoEntityRenderer;
import software.bernie.geckolib.renderer.layer.AutoGlowingGeoLayer;

/**
 * Draws the GeckoLib model, scaled to the boss's current height. The files are found by name:
 * geo/entity/star_eater.geo.json, animations/entity/star_eater.animation.json and textures/entity/star_eater.png, with
 * star_eater_glowmask.png for the parts that glow in the dark.
 */
public class StarEaterRenderer extends GeoEntityRenderer<StarEaterEntity> {

    /** The model is built 160 pixels tall, which is 10 blocks. */
    private static final float MODEL_HEIGHT = 10.0F;

    public StarEaterRenderer(EntityRendererProvider.Context context) {
        super(context, new DefaultedEntityGeoModel<>(StarEaterMod.id("star_eater")));
        addRenderLayer(new AutoGlowingGeoLayer<>(this));
        this.shadowRadius = 0.0F; // a 30-block shadow costs more than the model does
    }

    @Override
    public void render(StarEaterEntity boss, float yaw, float partialTick, PoseStack pose, MultiBufferSource buffers, int light) {
        super.render(boss, yaw, partialTick, pose, buffers, light);
        if (boss.getBeamPhase() != StarEaterEntity.BEAM_OFF) {
            StarBeamRenderer.render(boss, partialTick, pose, buffers);
        }
    }

    @Override
    public void scaleModelForRender(float widthScale, float heightScale, PoseStack pose, StarEaterEntity boss,
                                    BakedGeoModel model, boolean isReRender, float partialTick, int light, int overlay) {
        float scale = boss.getCurrentHeight(partialTick) / MODEL_HEIGHT;
        super.scaleModelForRender(widthScale * scale, heightScale * scale, pose, boss, model, isReRender, partialTick, light, overlay);
    }

    /** The death animation folds the body up, so it must not also tip over like a cow. */
    @Override
    protected float getDeathMaxRotation(StarEaterEntity boss) {
        return 0.0F;
    }

    /** The beam reaches far outside the hit box, and must stay visible when the body is off screen. */
    @Override
    public boolean shouldRender(StarEaterEntity boss, Frustum frustum, double x, double y, double z) {
        return boss.getBeamPhase() != StarEaterEntity.BEAM_OFF || super.shouldRender(boss, frustum, x, y, z);
    }
}
