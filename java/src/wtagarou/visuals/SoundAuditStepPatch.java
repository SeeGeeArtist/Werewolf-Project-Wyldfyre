package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: log-only. Footstep clips. See SoundAudit. */
@Patch(className="zombie.characters.CharacterSoundEmitter", methodName="playFootsteps", warmUp=true)
public final class SoundAuditStepPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object emitter, @Patch.Argument(0) String file) {
        SoundAudit.record(emitter, "footsteps", file, 1L);
    }
}
