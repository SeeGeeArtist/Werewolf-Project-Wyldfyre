package wtagarou.visuals;

import me.zed_0xff.zombie_buddy.Patch;

/** Next update: see BallisticsGuard. Cuts the bone count handed to the native library for wolf-model characters. */
@Patch(className = "zombie.core.physics.BallisticsTarget", methodName = "updateSkeleton")
public final class BallisticsGuardPatch {
    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This Object target) {
        return BallisticsGuard.skip(target);
    }
}
