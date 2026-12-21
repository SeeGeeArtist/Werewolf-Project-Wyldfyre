package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

@Patch(className="zombie.characters.IsoZombie", methodName="setTurnAlertedValues", warmUp=true)
public final class SavageTurnPatch {
    @Patch.OnEnter(skipOn=true)
    public static boolean enter(@Patch.This Object zombie) {
        return SavageRuntime.blockTurn(zombie);
    }
}
