package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.core.skinnedmodel.advancedanimation.AnimatedModel",methodName="setModelData",warmUp=true)
public final class TrueFormCorpseSizePatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object animated,@Patch.Argument(0) Object visual) { TrueFormCorpse.size(animated,visual); }
}
