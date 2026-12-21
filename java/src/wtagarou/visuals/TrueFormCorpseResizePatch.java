package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: the engine resets ModelInstance.scale after setModelData, so a corpse drawn
 *  by the atlas lost its Crinos / Hispo / Lupus size. Re-apply it right before drawing. */
@Patch(className="zombie.core.skinnedmodel.advancedanimation.AnimatedModel",methodName="renderMain",warmUp=true)
public final class TrueFormCorpseResizePatch {
    @Patch.OnEnter
    public static void enter(@Patch.This Object animated) { TrueFormCorpse.resize(animated); }
}
