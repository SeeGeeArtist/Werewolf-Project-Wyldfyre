package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: log-only. Voice lines (pain, effort, zombie moans, death). See SoundAudit. */
@Patch(className="zombie.characters.CharacterSoundEmitter", methodName="playVocals", warmUp=true)
public final class SoundAuditVocalsPatch {
    @Patch.OnExit
    public static void exit(@Patch.This Object emitter, @Patch.Argument(0) String file,
                            @Patch.Return long handle) {
        SoundAudit.record(emitter, "vocals", file, handle);
    }
}
