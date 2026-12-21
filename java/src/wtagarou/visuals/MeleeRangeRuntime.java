package wtagarou.visuals;

import java.util.Collections;
import java.util.Map;
import java.util.WeakHashMap;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicLong;

/** Per-character melee range multiplier, set from Lua per form (0.4.42:
 * "Hispo and lupus should have more melee attack range. 30% increased"). */
public final class MeleeRangeRuntime {
    private static final Map<Object, Float> MULT = Collections.synchronizedMap(new WeakHashMap<>());
    private static final AtomicBoolean LOGGED = new AtomicBoolean(), WARNED = new AtomicBoolean();
    public static final AtomicLong scaled = new AtomicLong();
    /** Next update (log only): every character Lua has pushed a range for, even x1.0 (Crinos, Glabro). */
    private static final Map<Object, Boolean> WATCH = Collections.synchronizedMap(new WeakHashMap<>());

    public static boolean set(Object character, double multiplier) {
        if (character == null || !Double.isFinite(multiplier)) return false;
        float m = (float) Math.max(0.5d, Math.min(3d, multiplier));
        WATCH.put(character, Boolean.TRUE);
        if (Math.abs(m - 1f) < 1e-4f) MULT.remove(character); else MULT.put(character, m);
        return true;
    }
    public static float multiplier(Object character) {
        Float m = character == null ? null : MULT.get(character);
        return m == null ? 1f : m;
    }
    public static void clear(Object character) { if (character != null) MULT.remove(character); }

    /** Log only: does a ground stomp ask getRangeMod, and for what value? (Dec 1: big forms
     *  lose the highlighted downed zombie when the stomp starts and miss.) The Dec 2 log
     *  showed ~40 queries inside one stomp, which used up the old 40-line cap on a single
     *  Lupus stomp, so now one line per burst of queries (a burst ends after 0.6 s of
     *  silence), stomp or ordinary swing, with how many queries the previous burst made. */
    private static long lastQueryNanos = 0L;
    private static int burstCount = 0, burstLogs = 0;
    static final int MAX_BURST_LOGS = 60;

    private static synchronized void logQuery(Object weapon, Object character, float result, float m) {
        try {
            long now = System.nanoTime();
            boolean fresh = now - lastQueryNanos > 600_000_000L;
            lastQueryNanos = now;
            if (!fresh) { burstCount++; return; }
            int previous = burstCount;
            burstCount = 1;
            if (burstLogs >= MAX_BURST_LOGS) return;
            burstLogs++;
            boolean stomp = Boolean.TRUE.equals(Reflect.call(character, "isAimAtFloor"));
            String w;
            try { w = String.valueOf(Reflect.call(weapon, "getType")); } catch (Throwable t) { w = "?"; }
            System.out.println("[WTAGarou Java][Melee] " + (stomp ? "STOMP" : "swing") + " range query burst #" + burstLogs
                    + ": weapon=" + w + " vanilla rangeMod=" + result + " form multiplier=" + m + " -> "
                    + (Float.isFinite(result) ? result * m : result)
                    + (m == 1f ? " (no multiplier for this form)" : "") + " | previous burst made " + previous + " queries");
        } catch (Throwable ignored) { }
    }

    public static float scale(Object weapon, Object character, float result) {
        float m = multiplier(character);
        if (character != null && WATCH.containsKey(character)) logQuery(weapon, character, result, m);
        if (m == 1f || !Float.isFinite(result)) return result;
        try {
            if (Boolean.TRUE.equals(Reflect.call(weapon, "isRanged"))) return result;
        } catch (Throwable t) {
            if (WARNED.compareAndSet(false, true))
                System.out.println("[WTAGarou Java] melee range adapter unavailable: " + t);
            return result;
        }
        scaled.incrementAndGet();
        if (LOGGED.compareAndSet(false, true))
            System.out.println("[WTAGarou Java][Melee] range mod " + result + " x " + m + " for wolf-form melee");
        return result * m;
    }
    public static String status() { return "melee range scaled=" + scaled.get() + "; flagged=" + MULT.size(); }
}
