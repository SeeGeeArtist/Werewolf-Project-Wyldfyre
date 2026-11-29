package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** A savage with a step sound (Crinos layer or wolf step) plays it instead of the
 *  zombie shoe step. Every other zombie keeps its own step. */
@Patch(className="zombie.characters.IsoZombie", methodName="DoFootstepSound", warmUp=true)
public final class SavageStepPatch {
    @Patch.OnEnter(skipOn=true)
    public static boolean enter(@Patch.This Object zombie, @Patch.Argument(0) float volume) {
        return StealthRuntime.zombieStep(zombie, volume);
    }
}
