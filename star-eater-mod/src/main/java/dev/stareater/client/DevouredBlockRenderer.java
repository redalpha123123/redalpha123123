package dev.stareater.client;

import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.math.Axis;
import dev.stareater.entity.DevouredBlockEntity;
import dev.stareater.entity.StarEaterEntity;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.MultiBufferSource;
import net.minecraft.client.renderer.RenderType;
import net.minecraft.client.renderer.block.BlockRenderDispatcher;
import net.minecraft.client.renderer.entity.EntityRenderer;
import net.minecraft.client.renderer.entity.EntityRendererProvider;
import net.minecraft.client.renderer.texture.OverlayTexture;
import net.minecraft.client.resources.model.BakedModel;
import net.minecraft.core.BlockPos;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.util.Mth;
import net.minecraft.util.RandomSource;
import net.minecraft.world.inventory.InventoryMenu;
import net.minecraft.world.level.block.RenderShape;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraftforge.client.RenderTypeHelper;
import net.minecraftforge.client.model.data.ModelData;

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
        drawBlock(entity, state, pose, buffers, light);
        pose.popPose();
        super.render(entity, yaw, partialTick, pose, buffers, light);
    }

    /** Like renderSingleBlock, but with the biome's colour. That method paints every grass block in the default teal. */
    private void drawBlock(DevouredBlockEntity entity, BlockState state, PoseStack pose, MultiBufferSource buffers, int light) {
        int tint = Minecraft.getInstance().getBlockColors().getColor(state, entity.level(), entity.blockPosition(), 0);
        float red = (tint >> 16 & 255) / 255.0F;
        float green = (tint >> 8 & 255) / 255.0F;
        float blue = (tint & 255) / 255.0F;
        BakedModel model = this.blocks.getBlockModel(state);
        for (RenderType type : model.getRenderTypes(state, RandomSource.create(42L), ModelData.EMPTY)) {
            this.blocks.getModelRenderer().renderModel(pose.last(), buffers.getBuffer(RenderTypeHelper.getEntityRenderType(type, false)),
                    state, model, red, green, blue, light, OverlayTexture.NO_OVERLAY, ModelData.EMPTY, type);
        }
    }

    // A block that has just been torn out sits in a spot that still counts as dark, so also look one block up.

    @Override
    protected int getSkyLightLevel(DevouredBlockEntity entity, BlockPos pos) {
        return Math.max(super.getSkyLightLevel(entity, pos), super.getSkyLightLevel(entity, pos.above()));
    }

    @Override
    protected int getBlockLightLevel(DevouredBlockEntity entity, BlockPos pos) {
        return Math.max(super.getBlockLightLevel(entity, pos), super.getBlockLightLevel(entity, pos.above()));
    }

    @Override
    public ResourceLocation getTextureLocation(DevouredBlockEntity entity) {
        return InventoryMenu.BLOCK_ATLAS;
    }
}
