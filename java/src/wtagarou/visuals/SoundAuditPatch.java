package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: log-only sound audit of every character sound. See SoundAudit.
 *  playSound(String), (String,boolean) and (String,IsoObject) all start the
 *  clip on the emitter's "extra" channel; the engine's own remote half is
 *  playSoundImpl. playSound does not call playSoundImpl, so nothing is
 *  counted twice. */
@Patch(className="zombie.characters.CharacterSoundEmitter", methodName="playSound", warmUp=true)
public final class SoundAuditPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object emitter, @Patch.Argument(0) String file,
                            @Patch.Return long handle) {
        SoundAudit.record(emitter, "sound", file, handle);
    }
}
