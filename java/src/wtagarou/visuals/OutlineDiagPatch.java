package wtagarou.visuals;

import me.zed_0xff.zombie_buddy.Patch;

/** Next update: log-only. See OutlineDiag. Wraps the engine's red-outline pass. */
@Patch(className = "zombie.core.skinnedmodel.model.ModelSlotRenderData",
        methodName = "performRenderCharacterOutline", warmUp = true)
public final class OutlineDiagPatch {
    @Patch.OnEnter
    public static void enter(@Patch.This Object slot) { OutlineDiag.begin(slot); }

    @Patch.OnExit(onThrowable = Throwable.class)
    public static void exit() { OutlineDiag.end(); }
}
