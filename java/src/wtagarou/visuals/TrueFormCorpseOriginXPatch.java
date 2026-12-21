package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: the top-left corner of a stretched savage corpse picture, grown about the tile anchor. */
@Patch(className="zombie.core.skinnedmodel.DeadBodyAtlas$BodyTexture",methodName="getRenderX",warmUp=true)
public final class TrueFormCorpseOriginXPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object texture,@Patch.Argument(0) float anchor,@Patch.Return(readOnly=false) float result) { result=TrueFormCorpse.stretchOrigin(texture,anchor,result,"getRenderX"); }
}
