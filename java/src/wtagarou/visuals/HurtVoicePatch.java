package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Hurt sound: a savage or a beast-form player growls or barks instead. */
@Patch(className="zombie.characters.IsoGameCharacter", methodName="playHurtSound", warmUp=true)
public final class HurtVoicePatch {
    @Patch.OnEnter(skipOn=true)
    public static boolean enter(@Patch.This Object character) {
        return BeastVoiceRuntime.hurt(character);
    }
}
