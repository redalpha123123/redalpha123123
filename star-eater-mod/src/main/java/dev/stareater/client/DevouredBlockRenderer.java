package dev.stareater.client;

import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.math.Axis;
import dev.stareater.entity.DevouredBlockEntity;
import dev.stareater.entity.StarEaterEntity;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.block.BlockRenderDispatcher;
import net.minecraft.client.renderer.entity.EntityRenderer;
import net.minecraft.client.renderer.entity.EntityRendererProvider;
import net.minecraft.client.renderer.texture.OverlayTexture;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.util.Mth;
import net.minecraft.world.inventory.InventoryMenu;
import net.minecraft.world.level.block.RenderShape;
import net.minecraft.world.level.block.state.BlockState;

/** A tumbling block that shrinks as it reaches the core. */
public class DevouredBlockRenderer extends EntityRenderer<DevouredBlockEntity> {

    private final BlockRenderDispatcher blocks;

    public DevouredBlockRenderer(EntityRendererProvider.Context context) {
        super(context);
        this.blocks = context.getBlockRenderDispatcher();
        this.shadowRadius = 0.0F;
    }

    @Override
    public void render(DevouredBlockEntity entity, float yaw, float partialTick, PoseStack pose, MultiBufferSource buffers, int light) {
        BlockState state = entity.getBlockState();
        if (state.getRenderShape() != RenderShape.MODEL) {
            return;
        }
        float scale = 1.0F;
        float spin = 0.0F;
        StarEaterEntity eater = entity.getEater();
        if (eater != null) {
            double distance = entity.getPosition(partialTick).distanceTo(eater.getCorePosition(partialTick));
            double edge = eater.getConsumeRadius();
            scale = (float) Mth.clamp((distance - edge * 0.5D) / (edge * 1.5D + 1.0D), 0.15D, 1.0D);
            spin = (entity.getFlightTicks() + partialTick) * (6.0F + entity.getId() % 7);
        }

        pose.pushPose();
        pose.translate(0.0D, 0.5D, 0.0D);
        pose.mulPose(Axis.YP.rotationDegrees(spin));
        pose.mulPose(Axis.XP.rotationDegrees(spin * 0.7F));
        pose.scale(scale, scale, scale);
        pose.translate(-0.5D, -0.5D, -0.5D);
        this.blocks.renderSingleBlock(state, pose, buffers, light, OverlayTexture.NO_OVERLAY);
        pose.popPose();
        super.render(entity, yaw, partialTick, pose, buffers, light);
    }

    @Override
    public ResourceLocation getTextureLocation(DevouredBlockEntity entity) {
        return InventoryMenu.BLOCK_ATLAS;
    }
}
