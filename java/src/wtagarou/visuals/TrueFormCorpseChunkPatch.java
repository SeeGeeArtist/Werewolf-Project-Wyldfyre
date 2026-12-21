package wtagarou.visuals;
import me.zed_0xff.zombie_buddy.Patch;
/** Next update: with "corpses in chunk texture" the corpse is drawn from FBORenderCorpses, not from
 *  IsoDeadBody.render. Stretch the picture for the whole call (all overloads), whichever way the engine reads its size. */
@Patch(className="zombie.iso.fboRenderChunk.FBORenderCorpses",methodName="render",warmUp=true)
public final class TrueFormCorpseChunkPatch {
    @Patch.OnEnter
    public static void enter(@Patch.Argument(1) Object body,@Patch.Local("garouChunkCorpse") Object saved) { saved=TrueFormCorpse.beginChunkDraw(body); }
    @Patch.OnExit(onThrowable=Throwable.class)
    public static void exit(@Patch.Local("garouChunkCorpse") Object saved) { TrueFormCorpse.endDraw(saved); }
}
