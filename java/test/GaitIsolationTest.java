import java.util.ArrayList;
import java.util.List;
import wtagarou.visuals.*;

/** Next update: a wolf trot track and a wolf gallop track are never blended. */
@SuppressWarnings("unchecked")
public class GaitIsolationTest {
    static int checks;
    static String wname(Object w) throws Exception { return (String) w.getClass().getField("boneName").get(w); }
    static float wweight(Object w) throws Exception { return w.getClass().getField("weight").getFloat(w); }
    static void check(boolean ok, String why) { checks++; if (!ok) throw new AssertionError("FAIL: " + why); }

    public static class Skin extends zombie.core.skinnedmodel.model.SkinningData { }
    public static class Track {
        public float w; public float getBlendWeight() { return w; }
        public final String name; public List<?> bindings; public int inits; public Object initSkin;
        Track(String name) { this.name = name; }
        public String getName() { return name; }
        public void setBoneWeights(List<?> w) { bindings = w; }
        public void initBoneWeights(zombie.core.skinnedmodel.model.SkinningData skin) { initSkin = skin; inits++; }
    }
    public static class Node { public List<Track> animationTracks = new ArrayList<>(); }
    public static class State { public String name; State(String n) { name = n; } }
    public static class Layer {
        public State state; public Skin skin; public List<Node> nodes = new ArrayList<>();
        public Skin getSkinningData() { return skin; }
        public List<Node> getLiveAnimNodes() { return nodes; }
    }
    public static class Animator {
        public Layer root = new Layer(); public List<Layer> subs = new ArrayList<>();
        public Layer getRootLayer() { return root; } public void OnAnimDataChanged(boolean b) {}
        public int getSubLayerCount() { return subs.size(); }
        public Layer getSubLayerAt(int i) { return subs.get(i); }
    }
    public static class PlayerMovementState { }
    public static class Vec { public float x, y; Vec(float x, float y) { this.x = x; this.y = y; } }
    public static class Character { public Object currentState = new PlayerMovementState(); public Object getCurrentState() { return currentState; } public Animator animator = new Animator(); public void resetModelNextFrame() {} public boolean getVariableBoolean(String k) { return false; } public Animator getAdvancedAnimator() { return animator; } }
    public static class Player { public Character chr = new Character(); public Character getIsoGameCharacter() { return chr; } }
    public static class Params { public String animName; }

    static Track live(Player p, String name) {
        Track t = new Track(name); Node n = new Node(); n.animationTracks.add(t); p.chr.animator.root.nodes.add(n); return t;
    }

    public static void main(String[] args) throws Exception {
        check("run".equals(GaitIsolationRuntime.gaitOf("Bob_Run")) && "sprint".equals(GaitIsolationRuntime.gaitOf("Bob_Sprint"))
                && GaitIsolationRuntime.gaitOf("Bob_Walk") == null && GaitIsolationRuntime.gaitOf("Bob_Idle") == null
                && GaitIsolationRuntime.gaitOf(null) == null && GaitIsolationRuntime.gaitOf("Bob_RunToStop") == null,
                "only run and sprint nodes are gaits; walk, idle and the run-to-stop transition are not");

        String dRun = "WTAGarou_Player_Bob_Run|Wolf_run|Bip01_Translation|0.69x1.15a1.0s1.0", dSpr = "WTAGarou_Player_Bob_Sprint|Wolf_run_fourx|Bip01_Translation|0.69x1.15a1.0s1.0",
                dStop = "WTAGarou_Player_Bob_RunSneakToStop|Wolf_run|Bip01_Translation|0.69x1.15a1.0s1.0t", dWalk = "WTAGarou_Player_Bob_Walk|Wolf_walk|Bip01_Translation|0.69x1.15a1.0s1.0";
        check("run".equals(GaitIsolationRuntime.gaitOf(dRun)) && "sprint".equals(GaitIsolationRuntime.gaitOf(dSpr))
                && GaitIsolationRuntime.gaitOf(dStop) == null && GaitIsolationRuntime.gaitOf(dWalk) == null
                && "run".equals(GaitIsolationRuntime.gaitOf("Bob_RunSneak")) && "run".equals(GaitIsolationRuntime.gaitOf("Wolf_sneak_run")) && GaitIsolationRuntime.gaitOf("Bob_WalkSneak") == null
                && "run".equals(GaitIsolationRuntime.gaitOf("Wolf_run")) && "sprint".equals(GaitIsolationRuntime.gaitOf("Wolf_run_fourx")),
                "the in-game derived track names (as in the Dec 2 console log) are understood");

        Player p = new Player(); p.chr.animator.root.skin = new Skin();
        Track run = live(p, "Bob_Run"), sprint = live(p, "Bob_Sprint"), walk = live(p, "Bob_Walk");
        Params params = new Params(); params.animName = "Bob_Sprint";

        check(!GaitIsolationRuntime.afterPlay(p, params, sprint) && run.bindings == null,
                "not a wolf: the human run and sprint blend as vanilla");

        java.lang.reflect.Field wf = WolfRuntime.class.getDeclaredField("WOLVES"); wf.setAccessible(true);
        ((java.util.Map<Object, Object>) wf.get(null)).put(p.chr, new Object());   // the character is a wolf now
        check(GaitIsolationRuntime.afterPlay(p, params, sprint), "wolf sprint starts: the run track is muted");
        check(run.bindings != null && run.bindings.size() == 2 && run.inits == 1 && run.initSkin == p.chr.animator.root.skin,
                "the muted run track got the mute mask, initialised against the layer's skeleton");
        check("Bip01".equals(wname(run.bindings.get(0))) && wweight(run.bindings.get(0)) == 0f
                && "Translation_Data".equals(wname(run.bindings.get(1))) && wweight(run.bindings.get(1)) == 1f,
                "mute mask = pose off (Bip01 0), movement marker kept (Translation_Data 1): a muted track still carries its share of the root motion");
        check(sprint.bindings == null && sprint.inits == 0, "the new sprint track is untouched");
        check(walk.bindings == null, "walk is never touched");
        check(!GaitIsolationRuntime.afterPlay(p, params, sprint) && run.inits == 1, "a track is muted once");

        Track run2 = live(p, "Bob_Run");
        Params pr = new Params(); pr.animName = "Bob_Run";
        check(GaitIsolationRuntime.afterPlay(p, pr, run2) && sprint.bindings != null && run2.bindings == null,
                "back to a run: the sprint track is muted, the new run track is not");
        Track sprint2 = live(p, "Bob_Sprint");
        check(!GaitIsolationRuntime.afterPlay(p, params, sprint) || true, "no exception on repeat");
        Track sameGait = live(p, "Bob_Sprint");
        long before = GaitIsolationRuntime.zeroed.get();
        GaitIsolationRuntime.afterPlay(p, params, sprint2);
        check(sameGait.bindings == null, "a second track of the same gait is not muted");

        GaitIsolationRuntime.enabled = false;
        Track r3 = live(p, "Bob_Run"), s3 = live(p, "Bob_Sprint");
        check(!GaitIsolationRuntime.afterPlay(p, params, s3) && r3.bindings == null, "setting off: vanilla blending");
        GaitIsolationRuntime.enabled = true;
        GaitIsolationRuntime.compensate = true;

        Track idle = live(p, "Bob_Idle");
        check(!GaitIsolationRuntime.afterPlay(p, params, idle) , "a non-gait track never triggers a mute");
        check(!GaitIsolationRuntime.afterPlay(null, params, sprint) && !GaitIsolationRuntime.afterPlay(p, null, sprint)
                && !GaitIsolationRuntime.afterPlay(p, "Bob_Run", sprint) && !GaitIsolationRuntime.afterPlay(p, params, null),
                "null and String-overload guards");

        // Dec 2 log: the sprint node starts Bob_Run tracks right after Bob_Sprint.
        p.chr.animator.root.state = new State("sprint");
        Track sp = live(p, "Bob_Sprint");
        Params psp = new Params(); psp.animName = "Bob_Sprint";
        GaitIsolationRuntime.afterPlay(p, psp, sp);
        Track sib = live(p, "Bob_Run"), sibLimp = live(p, "Bob_RunLightLimpR");
        GaitIsolationRuntime.afterPlay(p, pr, sib);
        GaitIsolationRuntime.afterPlay(p, pr, sibLimp);
        check(sib.bindings != null && sibLimp.bindings != null && sp.bindings == null,
                "run tracks the sprint node starts beside Bob_Sprint are muted; the sprint track is not");

        // Dec 2 sprint speed: the muted run tracks no longer carry their share of the movement,
        // so the sprint's own share is scaled back up to the whole.
        sp.w = 0.5f; sib.w = 0.3f; sibLimp.w = 0.2f;
        check(Math.abs(GaitIsolationRuntime.motionFactor(List.of(sp, sib, sibLimp)) - 2.0f) < 1e-4f,
                "sprint at half weight beside muted run tracks at the other half: movement x2");
        check(GaitIsolationRuntime.motionFactor(List.of(sp)) == 1f, "nothing muted: no change");
        sp.w = 0.02f;
        check(GaitIsolationRuntime.motionFactor(List.of(sp, sib, sibLimp)) == 1f, "almost no live weight: no change (no blow-up)");
        sp.w = 0.1f;
        check(GaitIsolationRuntime.motionFactor(List.of(sp, sib, sibLimp)) == 3f, "capped at x3");
        sp.w = 0.5f;
        Vec move = new Vec(0.1f, -0.2f);
        GaitIsolationRuntime.compensateMotion(p.chr, move);
        check(Math.abs(move.x - 0.1f * 2f) < 1e-4f && Math.abs(move.y + 0.2f * 2f) < 1e-3f,
                "the deferred movement of a wolf with muted gait tracks is scaled by the factor");
        Vec still = new Vec(0f, 0f);
        GaitIsolationRuntime.compensateMotion(p.chr, still);
        check(still.x == 0f && still.y == 0f, "no movement stays no movement");
        Object keep = p.chr.currentState; p.chr.currentState = new Object();
        Vec attack = new Vec(0.1f, 0.1f);
        GaitIsolationRuntime.compensateMotion(p.chr, attack);
        check(attack.x == 0.1f, "not a locomotion state: left alone");
        p.chr.currentState = keep;
        GaitIsolationRuntime.enabled = false;
        Vec off = new Vec(0.1f, 0.1f);
        GaitIsolationRuntime.compensateMotion(p.chr, off);
        GaitIsolationRuntime.enabled = true;
        check(off.x == 0.1f, "setting off: movement untouched");
        sp.w = sib.w = sibLimp.w = 0f;
        Thread.sleep(400);
        p.chr.animator.root.state = new State("run");
        Track later = live(p, "Bob_Run");
        GaitIsolationRuntime.afterPlay(p, pr, later);
        check(later.bindings == null, "a run track started later, in the run state, is not muted");
        p.chr.animator.root.state = new State("sprint");
        GaitIsolationRuntime.afterPlay(p, pr, later);
        check(later.bindings == null, "sprint state but no sprint started in the last 0.3 s: not muted");
        System.out.println("GaitIsolationTest passed " + checks + " checks");
    }
}
