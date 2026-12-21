package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: remember which corpse pictures are stretched (all getBodyTexture overloads). */
@Patch(className="zombie.core.skinnedmodel.DeadBodyAtlas",methodName="getBodyTexture",warmUp=true)
public final class TrueFormCorpseTagPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object atlas,@Patch.Return Object texture) { TrueFormCorpse.tagTexture(atlas,texture); }
}
