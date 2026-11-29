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

    public static void begin(Object slot) {
        try {
            if (!hookReported) {
                hookReported = true;
                System.out.println("[WTAGarou Java][OutlineDiag] outline pass hook is live");
            }
            if (PASSES.get() >= MAX_PASSES || slot == null) return;
            Object chr = Reflect.get(slot, "character");
            if (registeredCount.applyAsInt(chr) == 0) return;
            slotNow = slot;
            DRAWN.clear();
            oursInPass = 0;
            active = true;
        } catch (ReflectiveOperationException | RuntimeException ignored) { active = false; }
    }

    /** Called first thing in DrawCharPatch.enter. Cheap when no pass is being recorded. */
    public static void onDraw(Object slot, Object renderData) {
        try {
            if (renderData == null) return;
            if (!active) {
                if (NORMAL_OURS.get() < 1000000 && isOurs(renderData)) NORMAL_OURS.incrementAndGet();
                return;
            }
            if (slot != slotNow) return;
            Object instance = Reflect.get(renderData, "modelInstance");
            boolean ours = instance != null && oursTest.test(instance);
            if (ours) oursInPass++;
            if (DRAWN.size() < 24) DRAWN.add(describe(instance, ours));
        } catch (ReflectiveOperationException | RuntimeException ignored) {}
    }

    private static boolean isOurs(Object renderData) throws ReflectiveOperationException {
        Object instance = Reflect.get(renderData, "modelInstance");
        return instance != null && oursTest.test(instance);
    }

    /** Test hook: lines printed so far in this JVM. */
    static int passes() { return PASSES.get(); }
    static void resetForTest() { PASSES.set(0); NORMAL_OURS.set(0); active = false; hookReported = false; }

    public static void end() {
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

    private static String describe(Object instance, boolean ours) {
        if (instance == null) return "null";
        StringBuilder sb = new StringBuilder("{");
        try {
            Object model = Reflect.get(instance, "model");
            sb.append("name=").append(modelName(model));
            sb.append(" static=").append(model == null ? "?" : String.valueOf(Reflect.get(model, "isStatic")));
            sb.append(" effect=").append(model == null ? "?" : effect(model));
            sb.append(" tex=").append(Reflect.get(instance, "tex") != null);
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
