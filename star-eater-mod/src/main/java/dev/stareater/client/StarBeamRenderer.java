package dev.stareater.client;

import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.blaze3d.vertex.VertexConsumer;
import com.mojang.math.Axis;
import dev.stareater.StarEaterMod;
import dev.stareater.entity.StarEaterEntity;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.util.Mth;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.phys.Vec3;
import net.minecraftforge.api.distmarker.Dist;
import net.minecraftforge.client.event.RenderLevelStageEvent;
import net.minecraftforge.eventbus.api.SubscribeEvent;
import net.minecraftforge.fml.common.Mod;
import org.joml.Matrix4f;

/**
 * Draws the star beam as nested glowing tubes from the maw to the point of impact.
 *
 * <p>The light is added to the finished picture, after water and particles. Drawn together with the boss, it would be
 * painted over by every block and mob that comes later in the frame, and nearly vanish in front of the sea.
 */
@Mod.EventBusSubscriber(modid = StarEaterMod.MOD_ID, bus = Mod.EventBusSubscriber.Bus.FORGE, value = Dist.CLIENT)
public final class StarBeamRenderer {

    private static final int SIDES = 10;

    @SubscribeEvent
    public static void onRenderLevel(RenderLevelStageEvent event) {
        Minecraft minecraft = Minecraft.getInstance();
        if (event.getStage() != RenderLevelStageEvent.Stage.AFTER_PARTICLES || minecraft.level == null) {
            return;
        }
        MultiBufferSource.BufferSource buffers = minecraft.renderBuffers().bufferSource();
        Vec3 camera = event.getCamera().getPosition();
        for (Entity entity : minecraft.level.entitiesForRendering()) {
            if (entity instanceof StarEaterEntity boss && boss.getBeamPhase() != StarEaterEntity.BEAM_OFF) {
                draw(boss, event.getPartialTick(), camera, event.getPoseStack(), buffers);
            }
        }
        buffers.endBatch(StarEaterRenderTypes.BEAM);
    }

    private static void draw(StarEaterEntity boss, float partialTick, Vec3 camera, PoseStack pose, MultiBufferSource buffers) {
        Vec3 start = boss.getMawPosition(partialTick);
        Vec3 beam = boss.getBeamEnd(partialTick).subtract(start);
        float length = (float) beam.length();
        if (length < 0.1F) {
            return;
        }

        float time = boss.tickCount + partialTick;
        boolean firing = boss.getBeamPhase() == StarEaterEntity.BEAM_FIRING;
        float flicker = 1.0F + Mth.sin(time * 1.7F) * 0.08F;

        pose.pushPose();
        Vec3 offset = start.subtract(camera);
        pose.translate(offset.x, offset.y, offset.z);
        // Turn the Y axis to point along the beam.
        pose.mulPose(Axis.YP.rotation((float) Mth.atan2(beam.x, beam.z)));
        pose.mulPose(Axis.XP.rotation((float) Math.acos(Mth.clamp(beam.y / length, -1.0D, 1.0D))));

        VertexConsumer consumer = buffers.getBuffer(StarEaterRenderTypes.BEAM);
        Matrix4f matrix = pose.last().pose();
        if (firing) {
            tube(consumer, matrix, length, 0.7F * flicker, 0.9F, 1.0F, 1.0F, 0.95F);
            tube(consumer, matrix, length, 1.3F * flicker, 0.35F, 0.85F, 1.0F, 0.45F);
            tube(consumer, matrix, length, 2.1F * flicker, 0.55F, 0.25F, 1.0F, 0.25F);
            tube(consumer, matrix, length, 3.0F * flicker, 0.45F, 0.10F, 0.9F, 0.12F);
        } else {
            // A thin line shows where the beam is about to land.
            tube(consumer, matrix, length, 0.12F * flicker, 0.55F, 0.95F, 1.0F, 0.6F);
        }
        pose.popPose();
    }

    private static void tube(VertexConsumer consumer, Matrix4f matrix, float length, float radius,
                             float red, float green, float blue, float alpha) {
        for (int i = 0; i < SIDES; i++) {
            float a = Mth.TWO_PI * i / SIDES;
            float b = Mth.TWO_PI * (i + 1) / SIDES;
            float ax = Mth.cos(a) * radius;
            float az = Mth.sin(a) * radius;
            float bx = Mth.cos(b) * radius;
            float bz = Mth.sin(b) * radius;
            consumer.vertex(matrix, ax, 0.0F, az).color(red, green, blue, alpha).endVertex();
            consumer.vertex(matrix, ax, length, az).color(red, green, blue, alpha).endVertex();
            consumer.vertex(matrix, bx, length, bz).color(red, green, blue, alpha).endVertex();
            consumer.vertex(matrix, bx, 0.0F, bz).color(red, green, blue, alpha).endVertex();
        }
    }

    private StarBeamRenderer() {
    }
}
