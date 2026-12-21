package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Human grunts, coughs, sneezes and yells become growls and barks in beast forms. */
@Patch(className="zombie.characters.IsoPlayer", methodName="playerVoiceSound", warmUp=true)
public final class BeastVoicePatch {
    @Patch.OnEnter(skipOn=true)
    public static boolean enter(@Patch.This Object character, @Patch.Argument(0) String name) {
        return BeastVoiceRuntime.voice(character, name);
    }
}
