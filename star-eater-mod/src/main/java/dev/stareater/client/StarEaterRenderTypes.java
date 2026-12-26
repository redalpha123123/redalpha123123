package dev.stareater.client;

import com.mojang.blaze3d.vertex.DefaultVertexFormat;
import com.mojang.blaze3d.vertex.VertexFormat;
import net.minecraft.client.renderer.RenderType;
import net.minecraft.resources.ResourceLocation;

/** Only a subclass of RenderType can reach the vanilla render states. This one is never instantiated. */
abstract class StarEaterRenderTypes extends RenderType {

    /**
     * Light that adds to whatever is behind it. Vanilla's lightning type also writes depth, which the beam has no use for.
     */
    static final RenderType BEAM = RenderType.create("stareater_beam", DefaultVertexFormat.POSITION_COLOR,
            VertexFormat.Mode.QUADS, 4_096, false, false, CompositeState.builder()
                    .setShaderState(RENDERTYPE_LIGHTNING_SHADER)
                    .setTransparencyState(LIGHTNING_TRANSPARENCY)
                    .setWriteMaskState(COLOR_WRITE)
                    .createCompositeState(false));

    /** Full brightness that ignores light level. Blending is on so that fog fades it like the rest of the body. */
    static RenderType glow(ResourceLocation texture) {
        return RenderType.create("stareater_glow", DefaultVertexFormat.NEW_ENTITY, VertexFormat.Mode.QUADS, 65_536,
                true, false, CompositeState.builder()
                        .setShaderState(RENDERTYPE_ENTITY_TRANSLUCENT_EMISSIVE_SHADER)
                        .setTextureState(new TextureStateShard(texture, false, false))
                        .setTransparencyState(TRANSLUCENT_TRANSPARENCY)
                        .setCullState(NO_CULL)
                        .setOverlayState(OVERLAY)
                        .createCompositeState(true));
    }

    private StarEaterRenderTypes() {
        super("", DefaultVertexFormat.NEW_ENTITY, VertexFormat.Mode.QUADS, 0, false, false, () -> { }, () -> { });
    }
}
