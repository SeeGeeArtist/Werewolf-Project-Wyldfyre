package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: lifts the channel / action progress bar by the same per-form lift as the halo text. */
@Patch(className="zombie.ui.ActionProgressBar", methodName="updateScreenPos")
public final class HaloLiftBarPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object bar, @Patch.Argument(0) int playerIndex) {
        HaloLiftRuntime.adjustBar(bar, playerIndex);
    }
}
