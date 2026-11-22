package zombie.core.textures;

import java.util.ArrayList;
import java.util.List;
import zombie.core.opengl.SmartShader;

/** TEST ONLY: records SmartTexture commands for ShiftGoreTest. Never bundled. */
public class SmartTexture extends Texture {
    private static SmartShader blit;
    public record Layer(Texture tex, SmartShader shader, int srcRGB, int dstRGB, int srcA, int dstA) {}
    public final List<Layer> layers = new ArrayList<>();

    public void add(Texture tex) {
        if (blit == null) blit = new SmartShader();
        layers.add(new Layer(tex, blit, 1, 0, 1, 0));
    }

    public void addSeparate(Texture tex, SmartShader shader, int srcRGB, int dstRGB, int srcA, int dstA) {
        layers.add(new Layer(tex, shader, srcRGB, dstRGB, srcA, dstA));
    }
}
