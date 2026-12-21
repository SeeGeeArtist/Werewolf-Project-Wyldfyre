package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: same re-apply, right after AnimatedModel.update rebuilds the model instance. */
@Patch(className="zombie.core.skinnedmodel.advancedanimation.AnimatedModel",methodName="update",warmUp=true)
public final class TrueFormCorpseUpdateResizePatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object animated) { TrueFormCorpse.resize(animated); }
}
