package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: the click area of a stretched corpse picture is stretched with it. */
@Patch(className="zombie.core.skinnedmodel.DeadBodyAtlas$BodyTexture",methodName="renderObjectPicker",warmUp=true)
public final class TrueFormCorpsePickerPatch {
    @Patch.OnEnter
    public static void enter(@Patch.This Object texture,@Patch.Local("garouStretch") Object saved) { saved=TrueFormCorpse.beginDraw(texture); }
    @Patch.OnExit(onThrowable=Throwable.class)
    public static void exit(@Patch.Local("garouStretch") Object saved) { TrueFormCorpse.endDraw(saved); }
}
