package wtagarou.visuals;

import java.util.ArrayList;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicLong;

/** Next update: the wolf trot (Wolf_run) and gallop (Wolf_run_fourx) are
 *  different gaits and must never be mixed. The engine plays the run node
 *  and the sprint node as separate tracks and blends them; two wolf gaits
 *  blended together are a garbled pose (Dec 1 playtest).
 *
 *  When a wolf gait track starts (AnimationPlayer.play exit), every OTHER
 *  live track of the opposite gait on that character gets the same
 *  "Bip01 0 (+descendants)" bone mask the howl uses, which zeroes the whole
 *  body for that track (AnimationTrack.initBoneWeights zeroes every bone,
 *  then applies the bindings). The newest gait track is the only one left
 *  driving the skeleton. Nothing but the two gait clips is ever touched, and
 *  only on a character that is currently a wolf (WolfRuntime.active).
 *  WTAGarou.WolfGait.ISOLATE_RUN_SPRINT = false turns it off. */
public final class GaitIsolationRuntime {
    public static volatile boolean enabled = true;
    public static final AtomicLong zeroed = new AtomicLong();
    private static final AtomicBoolean WARNED = new AtomicBoolean();
    private static final Set<Object> DONE = Collections.synchronizedSet(Collections.newSetFromMap(new java.util.WeakHashMap<>()));
    private static final long SIBLING_WINDOW_NANOS = 300_000_000L;
    private static long lastSprintStart = Long.MIN_VALUE / 2;
    /** Off by default since Dec 2 night (WTAGarou.Diagnostics.GAIT_WATCH): the [GaitWatch] track dumps. */
    public static volatile boolean watchLog = false;
    private static int logged = 0, startLogs = 0, watchLogs = 0;
    private static long lastGaitStart = Long.MIN_VALUE / 2, lastWatch = Long.MIN_VALUE / 2;
    private static volatile List<Object> zeroMask;
    /** Wolves that have had a gait track muted; only these are checked for the motion fix. */
    private static final Set<Object> MUTED_CHARS = Collections.synchronizedSet(Collections.newSetFromMap(new java.util.WeakHashMap<>()));
    private static int motionLogs = 0;

    private GaitIsolationRuntime() {}

    private static final String DERIVED = "WTAGarou_Player_";
    private static final Set<String> SEEN = Collections.synchronizedSet(new java.util.LinkedHashSet<>());

    /** "run" or "sprint" for a track name, else null. In game the track is named
     *  after the derived clip, "WTAGarou_Player_<human node>|<wolf clip>|<bone>|<flags>"
     *  (the Dec 2 playtest log showed isolation never fired because only the human
     *  node name was understood). Raw "Wolf_run" / "Wolf_run_fourx" and a bare human
     *  node name are understood too. Transitions (RunToStop, turns) are never gaits. */
    public static String gaitOf(String name) {
        if (name == null) return null;
        String human = name, wolf = null;
        if (name.startsWith(DERIVED)) {
            String[] part = name.substring(DERIVED.length()).split("\\|");
            human = part[0];
            if (part.length > 1) wolf = part[1];
        }
        if (WolfPlayerClips.isTransition(human)) return null;
        if (wolf == null) wolf = WolfRuntime.preferredClipFor(human);
        if ("Wolf_run".equals(wolf) || "Wolf_sneak_run".equals(wolf)) return "run";
        if ("Wolf_run_fourx".equals(wolf)) return "sprint";
        return null;
    }

    /** The movement marker every gait clip defers on. It is not a Bip01 descendant, so a mask that
     *  lists only Bip01 leaves its weight at 0 and the track drops out of the engine's root motion
     *  sum. Dec 2 night: the mute now keeps this bone at 1, so a muted track still carries its own
     *  share of the movement exactly as an unmuted one (vanilla blend), and only its pose is off. */
    public static final String MARKER = "Translation_Data";

    static List<Object> zeroMask() throws ReflectiveOperationException {
        List<Object> cached = zeroMask;
        if (cached != null) return cached;
        var ctor = Class.forName("zombie.core.skinnedmodel.advancedanimation.AnimBoneWeight").getConstructor(String.class, float.class);
        zeroMask = cached = List.of(ctor.newInstance(HowlMaskRuntime.ROOT, 0f), ctor.newInstance(MARKER, 1f));
        return cached;
    }

    private static String trackName(Object track) {
        try { Object n = Reflect.call(track, "getName"); if (n != null) return String.valueOf(n); }
        catch (ReflectiveOperationException | RuntimeException ignored) {}
        try {
            Object clip = Reflect.call(track, "getClip");
            if (clip != null) return String.valueOf(Reflect.get(clip, "name"));
        } catch (ReflectiveOperationException | RuntimeException ignored) {}
        return null;
    }

    /** Core rule, public for tests: zero every track in `all` that is not
     *  `fresh` and plays the opposite gait. Returns how many were zeroed. */
    public static int isolate(List<?> all, Object fresh, Object skin) throws ReflectiveOperationException {
        String freshGait = gaitOf(trackName(fresh));
        if (freshGait == null) return 0;
        int n = 0;
        for (Object other : all) {
            if (other == null || other == fresh) continue;
            String name = trackName(other);
            String gait = gaitOf(name);
            if (gait == null || gait.equals(freshGait)) continue;
            if (DONE.contains(other)) continue;
            Reflect.call(other, "setBoneWeights", List.class, zeroMask());
            if (skin != null) Reflect.call(other, "initBoneWeights", Class.forName("zombie.core.skinnedmodel.model.SkinningData"), skin);
            DONE.add(other);
            n++;
            zeroed.incrementAndGet();
            if (logged < 24) {
                logged++;
                System.out.println("[WTAGarou Java][GaitIsolation] " + name + " (" + gait + ") muted because " + trackName(fresh) + " (" + freshGait + ") started");
            }
        }
        return n;
    }

    /** Live tracks of the character on the root layer and every sub-layer. */
    static List<Object> liveTracks(Object character, Object[] skinOut) throws ReflectiveOperationException {
        List<Object> out = new ArrayList<>();
        Object animator = Reflect.call(character, "getAdvancedAnimator");
        if (animator == null) return out;
        Object root = Reflect.call(animator, "getRootLayer");
        if (root != null) skinOut[0] = Reflect.call(root, "getSkinningData");
        List<Object> layers = new ArrayList<>();
        if (root != null) layers.add(root);
        int subs = (Integer) Reflect.call(animator, "getSubLayerCount");
        for (int i = 0; i < subs; i++) layers.add(Reflect.call(animator, "getSubLayerAt", int.class, i));
        for (Object layer : layers) {
            Object nodes = Reflect.call(layer, "getLiveAnimNodes");
            if (!(nodes instanceof List<?> list)) continue;
            for (Object node : list) {
                Object tracks = Reflect.get(node, "animationTracks");
                if (tracks instanceof List<?> ts) out.addAll(ts);
            }
        }
        return out;
    }

    /** Name of the root layer's current animation state ("sprint", "run", "movement", ...), or null. */
    static String rootStateName(Object character) {
        try {
            Object animator = Reflect.call(character, "getAdvancedAnimator");
            Object root = animator == null ? null : Reflect.call(animator, "getRootLayer");
            Object state = root == null ? null : Reflect.get(root, "state");
            Object name = state == null ? null : Reflect.get(state, "name");
            return name == null ? null : String.valueOf(name);
        } catch (ReflectiveOperationException | RuntimeException e) { return null; }
    }

    /** Zero one track's bones (same mask as the howl). */
    static void muteTrack(Object track, Object skin) throws ReflectiveOperationException {
        Reflect.call(track, "setBoneWeights", List.class, zeroMask());
        if (skin != null) Reflect.call(track, "initBoneWeights", Class.forName("zombie.core.skinnedmodel.model.SkinningData"), skin);
        DONE.add(track);
        zeroed.incrementAndGet();
    }

    /** AnimationPlayer.play(StartAnimTrackParameters, AnimLayer) exit. */
    public static boolean afterPlay(Object player, Object params, Object track) {
        if (!enabled || params == null || params instanceof String || track == null || player == null) return false;
        try {
            Object character = Reflect.call(player, "getIsoGameCharacter");
            if (!WolfRuntime.active(character)) return false;
            String started = trackName(track);
            if (SEEN.size() < 20 && SEEN.add(String.valueOf(started)))
                System.out.println("[WTAGarou Java][GaitIsolation] wolf track seen: " + started + " -> " + gaitOf(started));
            String gait = gaitOf(started);
            long now = System.nanoTime();
            if (gait == null) {
                // Dec 2 diagnostic: while a gait started recently, dump the live tracks again
                // (once per 0.8 s) to show whether the muted track is still masked and how
                // the weights move. Read only.
                if (watchLog && watchLogs < 40 && now - lastGaitStart < 4_000_000_000L && now - lastWatch > 800_000_000L) {
                    lastWatch = now; watchLogs++;
                    System.out.println("[WTAGarou Java][GaitWatch] after " + started + ": " + HowlDiagnostics.describe(character));
                }
                return false;
            }
            lastGaitStart = now;
            Object[] skin = new Object[1];
            List<Object> all = liveTracks(character, skin);
            int muted = 0;
            boolean sibling = false;
            if ("sprint".equals(gait)) lastSprintStart = now;
            else if (now - lastSprintStart < SIBLING_WINDOW_NANOS && "sprint".equals(rootStateName(character))) {
                // Dec 2 log: the vanilla sprint node starts its own Bob_Run tracks (and the
                // injured-run variants) a moment after Bob_Sprint, in the same frame, and the
                // engine blends them with the sprint by speed. That is the "gallop always mixed
                // with the trot". Mute the fresh run track itself.
                muteTrack(track, skin[0]);
                muted++;
                sibling = true;
                if (logged < 24) {
                    logged++;
                    System.out.println("[WTAGarou Java][GaitIsolation] " + started + " (run) muted: it belongs to the sprint node");
                }
            }
            // A sibling run track must never mute the sprint track it belongs with.
            if (!sibling) muted += isolate(all, track, skin[0]);
            if (watchLog && startLogs < 24 && (muted > 0 || startLogs < 4)) {
                startLogs++;
                System.out.println("[WTAGarou Java][GaitWatch] " + started + " (" + gait + ") started, muted " + muted + ": " + HowlDiagnostics.describe(character));
            }
            if (muted > 0) MUTED_CHARS.add(character);
            return muted > 0;
        } catch (ReflectiveOperationException | RuntimeException e) {
            if (WARNED.compareAndSet(false, true)) System.out.println("[WTAGarou Java][GaitIsolation] unavailable: " + e);
            return false;
        }
    }
    private static double blendWeight(Object track) {
        try { Object w = Reflect.call(track, "getBlendWeight"); return w instanceof Number n ? n.doubleValue() : 0d; }
        catch (ReflectiveOperationException | RuntimeException e) { return 0d; }
    }

    /** Dec 2 sprint speed fix. Player ground speed is animation root motion: the engine adds each
     *  live track's movement times its blend weight and skips a track whose deferred bone weight is
     *  zero (AnimationPlayer.calculateDeferredMovementAccumInternal), without scaling the rest back
     *  up. A muted gait track carries a zero mask, so its share of the movement is lost. In the
     *  Dec 2 log the sprint track was at about half weight beside muted run tracks, and sprint ran
     *  at about 3 tiles/s against 4.4 for the run.
     *  Returns (weight of all gait tracks) / (weight of the gait tracks that are not muted), or 1
     *  when nothing is muted. Public for tests. */
    public static float motionFactor(List<?> tracks) {
        double live = 0d, all = 0d;
        for (Object t : tracks) {
            if (t == null) continue;
            if (gaitOf(trackName(t)) == null) continue;
            double w = blendWeight(t);
            all += w;
            if (!DONE.contains(t)) live += w;
        }
        if (live < 0.05d || all <= live + 1e-4d) return 1f;
        return (float) Math.min(3d, all / live);
    }

    /** Off since Dec 2 night: the muted tracks keep the marker bone (zeroMask), so no movement is lost
     *  and there is nothing to give back. The Dec 2 factor was weight arithmetic that did not match
     *  the engine's order-dependent sum and could spike (bursts of speed after a sprint). Kept only
     *  for tests; do not turn on in play. */
    public static volatile boolean compensate = false;
    /** IsoPlayer.getDeferredMovement exit: give back the movement the muted tracks took away. */
    public static void compensateMotion(Object character, Object result) {
        if (!compensate || !enabled || character == null || result == null || MUTED_CHARS.isEmpty() || !MUTED_CHARS.contains(character)) return;
        try {
            if (!WolfRuntime.active(character)) return;
            Object state = Reflect.call(character, "getCurrentState");
            if (state == null || !StrideRuntime.locomotion(state.getClass().getSimpleName())) return;
            float x = ((Number) Reflect.get(result, "x")).floatValue();
            float y = ((Number) Reflect.get(result, "y")).floatValue();
            if (x == 0f && y == 0f) return;
            float f = motionFactor(liveTracks(character, new Object[1]));
            if (f <= 1f) return;
            Reflect.set(result, "x", x * f);
            Reflect.set(result, "y", y * f);
            if (motionLogs < 12) {
                motionLogs++;
                System.out.println("[WTAGarou Java][GaitMotion] root motion x" + f + " (muted gait tracks no longer carry their share of the movement)");
            }
        } catch (Throwable t) {
            if (WARNED.compareAndSet(false, true)) System.out.println("[WTAGarou Java][GaitMotion] unavailable: " + t);
        }
    }

    public static String status() { return "gait isolation " + (enabled ? "on" : "off") + "; tracks muted=" + zeroed.get(); }
}
