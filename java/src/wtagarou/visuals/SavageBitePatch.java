package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** A savage's bite sound is its form's attack sound, not the zombie bite. */
@Patch(className="zombie.characters.IsoZombie", methodName="getBiteSoundName", warmUp=true)
public final class SavageBitePatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object zombie,
                            @Patch.Return(readOnly=false) String name) {
        name = SavageRuntime.biteSound(zombie, name);
    }
}
