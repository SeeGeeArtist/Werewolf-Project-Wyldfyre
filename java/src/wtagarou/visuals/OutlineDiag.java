package wtagarou.visuals;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.Predicate;
import java.util.function.ToIntFunction;

/** Next update: log-only diagnostic for the red enemy outline.
 *
 *  Report: the red "melee target outline" is drawn without the replacement
 *  wolf head on Crinos, savage Crinos and a Glabro with a wolf head. The
 *  engine draws that outline in its own pass (ModelSlotRenderData
 *  .performRenderCharacterOutline), and the mod's wolf head is a static
 *  sub-model mounted on the head bone while the human head is shrunk in the
 *  skinning palette. This class changes nothing. It records, for a few
 *  outline passes of characters that carry mod sub-models, which model
 *  instances reached Model.DrawChar during the pass, and says in one line
 *  whether the mod's own sub-models (head, legs, tail) were among them.
 *  At most MAX_PASSES lines are printed per session. */
public final class OutlineDiag {
    public static final int MAX_PASSES = 6;
    /** Written and read on the render thread only. */
    static boolean active;
    private static Object slotNow;
    private static final List<String> DRAWN = new ArrayList<>();
    private static int oursInPass;
    private static final AtomicInteger PASSES = new AtomicInteger();
    private static final AtomicInteger NORMAL_OURS = new AtomicInteger();
    private static boolean hookReported;
    /** Seams for the test; the real values ask CrinosCosmetics. */
    static Predicate<Object> oursTest = i -> CrinosCosmetics.subPart(i) != null;
    static ToIntFunction<Object> registeredCount = CrinosCosmetics::subPartCount;

    /** Slot of the outline pass in progress for a character that carries mod
     *  sub-models (any pass, not only the logged ones). Render thread only. */
    private static Object passSlot;
    private static boolean headSkipReported;
    private static final AtomicInteger HEADS_SKIPPED = new AtomicInteger();
    /** Dec 13 and Dec 15 playtests: in the outline pass the Crinos head was drawn about
     *  a crotch height below the real head, and publishing the finished matrix to the
     *  instanced shader (CrinosHeadwear.publishOwnHead) changed nothing.
     *  Next update, likely cause: the engine scales a form through the slot's finalScale,
     *  which the normal static shader applies to the head (FinalScale, after the
     *  transform) and the skinned outline shader applies to the body. The static outline
     *  shader (aim_outline_solid_static) has no FinalScale, so the head's outline is drawn
     *  unscaled, and a 1.65 times Berserker head ends up at 1/1.65 of its height.
     *  The fix (scaleHeadForOutline) bakes that scale into the head's matrix for the
     *  outline draw only and puts the old matrix back afterwards. Not verified in game.
     *  Fallback: start with -Dwtagarou.outlineHead=skip to leave the head out of the
     *  outline pass instead. */
    static boolean skipHead = "skip".equals(System.getProperty("wtagarou.outlineHead"));
    private static final AtomicInteger WOLF_PASS_LINES = new AtomicInteger();
    private static boolean headScaleReported;
    private static final AtomicInteger HEADS_SCALED = new AtomicInteger();

    /** Saved matrices of one scaled head draw. */
    public static final class HeadFix {
        final Object xfrm, original;
        HeadFix(Object xfrm, Object original) { this.xfrm = xfrm; this.original = original; }
    }

    /** Called in DrawCharPatch.enter after the engine scale has been set for this draw.
     *  Inside an outline pass only, for the mod's static head, multiplies the head's
     *  matrix by the slot's finalScale (the number the static outline shader ignores).
     *  Returns what restoreHead needs, or null when nothing was changed. */
    public static Object scaleHeadForOutline(Object slot, Object renderData) {
        try {
            if (skipHead || passSlot == null || slot != passSlot || renderData == null) return null;
            // Next update: a wolf-model body (Hispo, Lupus) has its head in the body mesh, never a static head.
            if (WolfRuntime.active(Reflect.get(slot, "character"))) return null;
            Object instance = Reflect.get(renderData, "modelInstance");
            if (instance == null || !oursTest.test(instance)) return null;
            if (!"Bip01_Head".equals(Reflect.get(instance, "parentBoneName"))) return null;
            Object factorValue = Reflect.get(slot, "finalScale");
            float factor = factorValue instanceof Number ? ((Number) factorValue).floatValue() : 1f;
            if (!(factor > 0f) || Math.abs(factor - 1f) < 0.0001f) return null;
            Object xfrm = Reflect.get(renderData, "xfrm");
            if (xfrm == null) return null;
            Class<?> type = xfrm.getClass();
            Class<?> iface = matrixInterface(type);
            Object copy = type.getConstructor().newInstance();
            Reflect.call(copy, "set", iface, xfrm);
            // The stored matrix is transposed: flip, scale the output side, flip back.
            Reflect.call(xfrm, "transpose");
            Reflect.call(xfrm, "scaleLocal", float.class, factor);
            Reflect.call(xfrm, "transpose");
            HEADS_SCALED.incrementAndGet();
            if (!headScaleReported) {
                headScaleReported = true;
                System.out.println("[WTAGarou Java][OutlineDiag] wolf head matrix (Crinos or Glabro) scaled by the form scale "
                        + factor + " for the outline draw (the static outline shader has no FinalScale)");
            }
            return new HeadFix(xfrm, copy);
        } catch (ReflectiveOperationException | RuntimeException e) { return null; }
    }

    /** org.joml.Matrix4fc when the matrix has it (the game does), else the class itself. */
    private static Class<?> matrixInterface(Class<?> type) {
        for (Class<?> c = type; c != null; c = c.getSuperclass())
            for (Class<?> i : c.getInterfaces()) if ("Matrix4fc".equals(i.getSimpleName())) return i;
        return type;
    }

    /** Puts the head's matrix back after the outline draw (also on exceptions). */
    public static void restoreHead(Object state) {
        if (!(state instanceof HeadFix)) return;
        HeadFix fix = (HeadFix) state;
        try { Reflect.call(fix.xfrm, "set", matrixInterface(fix.xfrm.getClass()), fix.original); }
        catch (ReflectiveOperationException | RuntimeException ignored) {}
    }
    static int headsScaled() { return HEADS_SCALED.get(); }

    public static void begin(Object slot) {
        try {
            if (!hookReported) {
                hookReported = true;
                System.out.println("[WTAGarou Java][OutlineDiag] outline pass hook is live");
            }
            passSlot = null;
            if (slot == null) return;
            Object chr = Reflect.get(slot, "character");
            // Next update (crash hunt, Dec 15: the game closed when a rifle was aimed at a Hispo):
            // the first few outline passes on a wolf-model body are written and flushed at once, so
            // a hard exit leaves a last line in the console file naming where it stopped.
            if (WolfRuntime.active(chr) && WOLF_PASS_LINES.getAndIncrement() < 6) {
                System.out.println("[WTAGarou Java][OutlineDiag] outline pass starts on a wolf-model body (" + chr.getClass().getSimpleName() + ")");
                System.out.flush();
            }
            if (registeredCount.applyAsInt(chr) == 0) return;
            passSlot = slot;
            if (PASSES.get() >= MAX_PASSES) return;
            slotNow = slot;
            DRAWN.clear();
            oursInPass = 0;
            active = true;
        } catch (ReflectiveOperationException | RuntimeException ignored) { active = false; passSlot = null; }
    }

    /** True when this draw is the mod's static head inside an outline pass and must be skipped. */
    public static boolean skipHeadDraw(Object slot, Object renderData) {
        try {
            if (!skipHead || passSlot == null || slot != passSlot || renderData == null) return false;
            Object instance = Reflect.get(renderData, "modelInstance");
            if (instance == null || !oursTest.test(instance)) return false;
            if (!"Bip01_Head".equals(Reflect.get(instance, "parentBoneName"))) return false;
            HEADS_SKIPPED.incrementAndGet();
            if (!headSkipReported) {
                headSkipReported = true;
                System.out.println("[WTAGarou Java][OutlineDiag] the Crinos head is left out of the outline pass "
                        + "(-Dwtagarou.outlineHead=skip is set)");
            }
            return true;
        } catch (ReflectiveOperationException | RuntimeException e) { return false; }
    }

    /** Called first thing in DrawCharPatch.enter. Cheap when no pass is being recorded. */
    public static void onDraw(Object slot, Object renderData) {
        try {
            if (renderData == null) return;
            if (!active) {
                if (NORMAL_OURS.get() < 1000000 && isOurs(renderData)) {
                    NORMAL_OURS.incrementAndGet();
                    if (NORMAL_HEAD_LINES.get() < 3 && passSlot == null) normalHead(slot, renderData);
                }
                return;
            }
            if (slot != slotNow) return;
            Object instance = Reflect.get(renderData, "modelInstance");
            boolean ours = instance != null && oursTest.test(instance);
            if (ours) oursInPass++;
            if (DRAWN.size() < 24) DRAWN.add(describe(instance, ours, renderData, slot));
        } catch (ReflectiveOperationException | RuntimeException ignored) {}
    }

    private static final AtomicInteger NORMAL_HEAD_LINES = new AtomicInteger();
    /** The same numbers as the outline line, taken in a normal pass, to compare. */
    private static void normalHead(Object slot, Object renderData) {
        try {
            Object instance = Reflect.get(renderData, "modelInstance");
            if (!"Bip01_Head".equals(Reflect.get(instance, "parentBoneName"))) return;
            if (NORMAL_HEAD_LINES.incrementAndGet() > 3) return;
            System.out.println("[WTAGarou Java][OutlineDiag] normal pass head "
                    + describe(instance, true, renderData, slot));
        } catch (ReflectiveOperationException | RuntimeException ignored) {}
    }

    private static boolean isOurs(Object renderData) throws ReflectiveOperationException {
        Object instance = Reflect.get(renderData, "modelInstance");
        return instance != null && oursTest.test(instance);
    }

    /** Test hook: lines printed so far in this JVM. */
    static int passes() { return PASSES.get(); }
    static void resetForTest() { PASSES.set(0); NORMAL_OURS.set(0); active = false; hookReported = false; passSlot = null; headSkipReported = false; HEADS_SKIPPED.set(0); headScaleReported = false; HEADS_SCALED.set(0); NORMAL_HEAD_LINES.set(0); }
    static int headsSkipped() { return HEADS_SKIPPED.get(); }

    public static void end() {
        passSlot = null;
        if (!active) return;
        active = false;
        try {
            int pass = PASSES.incrementAndGet();
            Object chr = slotNow == null ? null : Reflect.get(slotNow, "character");
            int registered = registeredCount.applyAsInt(chr);
            String verdict = oursInPass == 0 ? "mod sub-models were NOT drawn in the outline pass"
                    : oursInPass >= registered ? "all mod sub-models were drawn in the outline pass"
                    : "only some mod sub-models were drawn in the outline pass";
            System.out.println("[WTAGarou Java][OutlineDiag] pass " + pass + " character="
                    + (chr == null ? "null" : chr.getClass().getSimpleName())
                    + "; registered mod sub-models=" + registered + "; drawn in this pass=" + oursInPass
                    + "; mod sub-model draws seen in normal passes so far=" + NORMAL_OURS.get()
                    + "; " + verdict + "; instances in pass=" + DRAWN);
        } catch (ReflectiveOperationException | RuntimeException ignored) {
        } finally { slotNow = null; DRAWN.clear(); }
    }

    private static String describe(Object instance, boolean ours, Object renderData, Object slot) {
        if (instance == null) return "null";
        StringBuilder sb = new StringBuilder("{");
        try {
            Object model = Reflect.get(instance, "model");
            sb.append("name=").append(modelName(model));
            sb.append(" static=").append(model == null ? "?" : String.valueOf(Reflect.get(model, "isStatic")));
            sb.append(" effect=").append(model == null ? "?" : effect(model));
            sb.append(" tex=").append(Reflect.get(instance, "tex") != null);
            if (ours) try {
                // Numbers for the hip-height head: where the matrix puts it, and at what scale.
                sb.append(" parentBone=").append(Reflect.get(instance, "parentBoneName"));
                sb.append(" scale=").append(Reflect.get(instance, "scale"));
                if (renderData != null) {
                    Object x = Reflect.get(renderData, "xfrm");
                    if (x != null) sb.append(" xfrm.m00=").append(Reflect.get(x, "m00"))
                            .append(" t=(").append(Reflect.get(x, "m30")).append(',')
                            .append(Reflect.get(x, "m31")).append(',').append(Reflect.get(x, "m32")).append(')');
                }
                if (slot != null) sb.append(" slot.finalScale=").append(Reflect.get(slot, "finalScale"));
            } catch (ReflectiveOperationException | RuntimeException e) { sb.append(" extra=unreadable"); }
        } catch (ReflectiveOperationException | RuntimeException e) { sb.append("unreadable"); }
        return sb.append(" mod=").append(ours).append('}').toString();
    }

    private static String modelName(Object model) {
        if (model == null) return "null";
        for (String f : new String[]{"Name", "name"}) {
            try { Object v = Reflect.get(model, f); if (v != null) return String.valueOf(v); }
            catch (ReflectiveOperationException | RuntimeException ignored) {}
        }
        return model.getClass().getSimpleName();
    }

    private static String effect(Object model) {
        for (String f : new String[]{"Effect", "effect"}) {
            try {
                Object v = Reflect.get(model, f);
                return v == null ? "null" : v.getClass().getSimpleName() + "@" + Integer.toHexString(System.identityHashCode(v));
            } catch (ReflectiveOperationException | RuntimeException ignored) {}
        }
        return "n/a";
    }
}
