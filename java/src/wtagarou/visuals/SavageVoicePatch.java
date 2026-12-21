package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

@Patch(className="zombie.characters.IsoZombie", methodName="updateVocalProperties", warmUp=true)
public final class SavageVoicePatch {
    @Patch.OnEnter(skipOn=true)
    public static boolean enter(@Patch.This Object zombie) {
        return SavageRuntime.silenceVocals(zombie);
    }
}
