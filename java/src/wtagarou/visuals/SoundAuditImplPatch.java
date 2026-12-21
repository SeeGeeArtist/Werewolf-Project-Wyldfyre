package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: log-only. The local half of a networked sound (what a remote
 *  copy of a character plays) and animation-event sounds. See SoundAudit. */
@Patch(className="zombie.characters.CharacterSoundEmitter", methodName="playSoundImpl", warmUp=true)
public final class SoundAuditImplPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object emitter, @Patch.Argument(0) String file,
                            @Patch.Return long handle) {
        SoundAudit.record(emitter, "soundImpl", file, handle);
    }
}
