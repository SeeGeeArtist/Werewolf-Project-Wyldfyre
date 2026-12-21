package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;

/** Next update: lifts the name/halo anchor for the character renderlast is drawing. */
@Patch(className="zombie.characters.IsoGameCharacter", methodName="getNameCoords")
public final class HaloLiftCoordsPatch {
    @Patch.OnExit
    public static void exit(@Patch.Argument(5) float zoom, @Patch.Argument(6) Object coord) {
        HaloLiftRuntime.adjust(zoom, coord);
    }
}
