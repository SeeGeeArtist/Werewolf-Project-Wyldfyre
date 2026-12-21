package wtagarou.visuals;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className = "zombie.core.skinnedmodel.model.Model",
        methodName = "DrawChar", warmUp = true)
public final class DrawCharPatch {
    @Patch.OnEnter(skipOn=true)
    public static boolean enter(@Patch.Argument(0) Object slot,
                             @Patch.Argument(1) Object renderData,
                             @Patch.Local("garouSavedScale") Object saved,
                             @Patch.Local("garouHeadFix") Object headFix) {
        OutlineDiag.onDraw(slot,renderData);   // log-only, see OutlineDiag
        if (OutlineDiag.skipHeadDraw(slot,renderData)) return true;   // only with -Dwtagarou.outlineHead=skip
        if (WolfRuntime.hideSubmodel(slot,renderData)) return true;
        saved = ScaleRuntime.begin(slot, renderData);
        WolfRuntime.applyTexture(renderData);
        ShiftGoreRuntime.applyMeshTexture(renderData);
        headFix = OutlineDiag.scaleHeadForOutline(slot, renderData);   // outline pass only
        return false;
    }

    @Patch.OnExit(onThrowable = Throwable.class)
    public static void exit(@Patch.Local("garouSavedScale") Object saved,
                            @Patch.Local("garouHeadFix") Object headFix) {
        ScaleRuntime.end(saved);
        OutlineDiag.restoreHead(headFix);
    }
}
