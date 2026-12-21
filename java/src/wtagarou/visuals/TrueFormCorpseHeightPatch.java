package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: a savage corpse picture reports its stretched size to callers that read it directly
 *  (the chunk-texture corpse path). Inside a stretched BodyTexture.render the entry is already stretched. */
@Patch(className="zombie.core.skinnedmodel.DeadBodyAtlas$BodyTexture",methodName="getRenderHeight",warmUp=true)
public final class TrueFormCorpseHeightPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object texture,@Patch.Return(readOnly=false) float result) { result=TrueFormCorpse.stretchSize(texture,result,"getRenderHeight"); }
}
