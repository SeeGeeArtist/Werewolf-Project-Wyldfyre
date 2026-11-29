package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: records whose text stack is being placed (see HaloLiftRuntime). */
@Patch(className="zombie.characters.IsoGameCharacter", methodName="renderlast")
public final class HaloLiftRenderPatch {
    @Patch.OnEnter
    public static void enter(@Patch.This Object character) { HaloLiftRuntime.enter(character); }
    @Patch.OnExit
    public static void exit() { HaloLiftRuntime.exit(); }
}
