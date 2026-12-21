package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: a wolf trot track and a wolf gallop track never share the skeleton
 *  (see GaitIsolationRuntime). Same hook point as HowlMaskPatch. */
@Patch(className="zombie.core.skinnedmodel.animation.AnimationPlayer", methodName="play", warmUp=true)
public final class GaitIsolationPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object player, @Patch.Argument(0) Object params, @Patch.Return Object track) {
        GaitIsolationRuntime.afterPlay(player, params, track);
    }
}
