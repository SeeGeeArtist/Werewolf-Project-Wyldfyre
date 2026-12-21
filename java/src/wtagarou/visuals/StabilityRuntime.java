package wtagarou.visuals;

import java.util.Collections;
import java.util.Map;
import java.util.WeakHashMap;
import java.util.concurrent.ThreadLocalRandom;

/**
 * Mass-based knockdown resistance. Lua registers a per-character chance
 * (0..1) that a knockdown or bump-fall is shrugged off; the two engine
 * setters below are the single funnel for zombie hits, crawler lunges,
 * sprint trips and drunk stumbles (IsoGameCharacter.setKnockedDown /
 * setBumpFall). Staggers and hit reactions are untouched: only the FALL is
 * refused, so a Crinos still flinches but stays on its feet.
 */
public final class StabilityRuntime {
    private static final Map<Object, Float> STABILITY =
            Collections.synchronizedMap(new WeakHashMap<>());
    public static volatile long refused, allowed, released;
    private static boolean logged;
    private static int releaseLogs;

    public static boolean set(Object character, double chance) {
        if (character == null || !Double.isFinite(chance)) return false;
        if (chance <= 0) { STABILITY.remove(character); return true; }
        STABILITY.put(character, (float) Math.min(1.0, chance));
        return true;
    }
    public static void clear(Object character) { if (character != null) STABILITY.remove(character); }
    public static void clearAll() { STABILITY.clear(); }
    public static float chanceFor(Object character) {
        Float value = character == null ? null : STABILITY.get(character);
        return value == null ? 0f : value;
    }

    /** Returns the value the engine should actually store. */
    public static boolean filter(Object character, boolean falling, String kind) {
        if (!falling) return false;
        float chance = chanceFor(character);
        if (chance <= 0f) { StealthRuntime.onFall(character); return true; }
        boolean refuse = chance >= 1f || ThreadLocalRandom.current().nextFloat() < chance;
        if (refuse) {
            refused++;
            if (!logged) {
                logged = true;
                System.out.println("[WTAGarou Java] stability refused a " + kind + " (chance=" + chance + ")");
            }
            if ("bump fall".equals(kind)) releaseSprintTrip(character);
            return false;
        }
        allowed++;
        StealthRuntime.onFall(character);
        return true;
    }

    /**
     * Next update: a refused bump fall must not leave the character
     * in the "bumped" action state. The sprint trip (bump type
     * "trippingFromSprint", set by the engine's drunk stumble and by Bandits'
     * leg-shot hit) is stored as: BumpDone=false, bumpType, then
     * setBumpFall(true). The player AnimSets only have a node for that type
     * when BumpFall is true (the stumble-and-fall clip); with the fall refused
     * no node matches, no clip ever raises BumpDone or ActiveAnimFinishing,
     * and the character stands in the bumped state forever: not frozen, but
     * unable to move. Staggers ("stagger", "left", "right") keep their own
     * no-fall nodes and are left alone. The bump type is already set when the
     * fall arrives, so it is released here.
     */
    private static void releaseSprintTrip(Object character) {
        if (character == null) return;
        try {
            Class<?> type = character.getClass();
            Object bump = type.getMethod("getBumpType").invoke(character);
            if (!(bump instanceof String) || !"trippingFromSprint".equalsIgnoreCase((String) bump)) return;
            type.getMethod("setBumpType", String.class).invoke(character, "");
            type.getMethod("setBumpDone", boolean.class).invoke(character, true);
            type.getMethod("setBumpStaggered", boolean.class).invoke(character, false);
            released++;
            if (releaseLogs < 5) {
                releaseLogs++;
                System.out.println("[WTAGarou Java] stability refused a sprint-trip fall: released the 'trippingFromSprint' bump so the character is not left in the bumped state (#" + released + ")");
            }
        } catch (Throwable t) {
            if (releaseLogs < 5) {
                releaseLogs++;
                System.out.println("[WTAGarou Java] could not release the sprint-trip bump: " + t);
            }
        }
    }
    public static String status() {
        return "stability registered=" + STABILITY.size() + "; falls refused=" + refused + "; allowed=" + allowed
                + "; sprint trips released=" + released;
    }
}
