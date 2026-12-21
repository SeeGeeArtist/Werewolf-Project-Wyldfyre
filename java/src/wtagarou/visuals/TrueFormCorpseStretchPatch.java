package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: draw a savage corpse picture at its size (the atlas ignores the root model scale). */
@Patch(className="zombie.core.skinnedmodel.DeadBodyAtlas$BodyTexture",methodName="render",warmUp=true)
public final class TrueFormCorpseStretchPatch {
    @Patch.OnEnter
    public static void enter(@Patch.This Object texture,@Patch.Local("garouStretch") Object saved) { saved=TrueFormCorpse.beginDraw(texture); }
    @Patch.OnExit(onThrowable=Throwable.class)
    public static void exit(@Patch.Local("garouStretch") Object saved) { TrueFormCorpse.endDraw(saved); }
}
