package zombie.core.textures;

import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/** TEST ONLY: async shared-texture lookup fixture. Never bundled. */
public class Texture {
    public static final Texture blonde=new Texture("media/textures/Body/WTAGarou_Wolf_Blonde.png");
    public static final Texture brown=new Texture("media/textures/Body/WTAGarou_Wolf_Brown.png");
    public static final Texture crinos=new Texture("media/textures/Body/WTAGarou_Crinos");
    public static final Texture mask=new Texture("media/textures/Body/Masks");
    public static final Map<String,Texture> shiftGore=new ConcurrentHashMap<>();
    public static boolean shiftGoreReady=true;

    public final String path;
    public boolean ready=true;

    public Texture() { this(""); }
    public Texture(String path) { this.path=path; }

    public boolean isReady() { return ready; }
    public static Texture getSharedTexture(String path,int flags) {
        if(flags!=4) throw new AssertionError("must retain native model texture flags");
        return getSharedTexture(path);
    }
    public static Texture getSharedTexture(String path) {
        if(path.startsWith("media/textures/Body/WTAGarou_ShiftGore")) {
            Texture t=shiftGore.computeIfAbsent(path,Texture::new);
            t.ready=shiftGoreReady;
            return t;
        }
        if(path.startsWith("media/textures/Body/WTAGarou_Crinos")) return crinos;
        if(path.startsWith("media/textures/Body/Masks/")) return mask;
        if (path.equals("media/textures/Body/WTAGarou_Wolf_Brown.png")) return brown;
        if (!path.equals("media/textures/Body/WTAGarou_Wolf_Blonde.png"))
            throw new AssertionError("unexpected texture path: "+path);
        return blonde;
    }
}
