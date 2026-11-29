package wtagarou.visuals;

import java.util.Collections;
import java.util.Map;
import java.util.WeakHashMap;

/**
 * Savage Werewolves are vanilla zombies wearing a wolf or Crinos body. This
 * registry (filled by shared/WTAGarouSavageBrain.lua through WTAGarouJava)
 * lets three engine funnels treat them differently:
 *  - setTurnAlertedValues: a savage never starts the zombie "turn alerted"
 *    state (a 2.7 s turn-in-place clip during which it cannot attack);
 *  - updateVocalProperties: no zombie moan loop;
 *  - getBiteSoundName / playHurtSound: the form's own bite and hurt sounds.
 * Nothing here touches players or ordinary zombies.
 */
public final class SavageRuntime {
    static final class Voice {
        final String growl, attack, hurt;
        long nextHurtNanos;
        Voice(String growl, String attack, String hurt) {
            this.growl = growl == null ? "" : growl;
            this.attack = attack == null ? "" : attack;
            this.hurt = hurt == null ? "" : hurt;
        }
    }

    private static final Map<Object, Voice> SAVAGES = Collections.synchronizedMap(new WeakHashMap<>());
    static java.util.function.LongSupplier clock = System::nanoTime;
    public static final long HURT_GAP_NANOS = 700_000_000L;
    public static volatile long turnsBlocked, vocalsSilenced, bitesReplaced, hurtsReplaced;

    public static boolean mark(Object zombie, String growl, String attack, String hurt) {
        if (zombie == null) return false;
        SAVAGES.put(zombie, new Voice(growl, attack, hurt));
        return true;
    }
    public static void clear(Object zombie) { if (zombie != null) SAVAGES.remove(zombie); }
    public static void clearAll() { SAVAGES.clear(); }
    public static boolean isSavage(Object zombie) { return zombie != null && SAVAGES.containsKey(zombie); }
    public static int count() { return SAVAGES.size(); }

    /** setTurnAlertedValues: true skips the engine method (no turn state). */
    public static boolean blockTurn(Object zombie) {
        if (!isSavage(zombie)) return false;
        turnsBlocked++;
        return true;
    }

    /** updateVocalProperties: true skips the zombie moan registration. Also
     * stops a moan that was already running. */
    public static boolean silenceVocals(Object zombie) {
        if (!isSavage(zombie)) return false;
        vocalsSilenced++;
        try {
            Object event = Reflect.get(zombie, "vocalEvent");
            if (event instanceof Number && ((Number) event).longValue() != 0L) {
                Object emitter = Reflect.call(zombie, "getEmitter");
                if (emitter != null) {
                    Reflect.call(emitter, "stopSoundLocal", long.class, ((Number) event).longValue());
                }
                Reflect.set(zombie, "vocalEvent", 0L);
            }
        } catch (Throwable t) { /* no emitter or no field: nothing was playing */ }
        return true;
    }

    /** getBiteSoundName: the form's attack sound for a savage, else unchanged. */
    public static String biteSound(Object zombie, String original) {
        Voice v = SAVAGES.get(zombie);
        if (v == null || v.attack.isEmpty()) return original;
        bitesReplaced++;
        return v.attack;
    }

    /** playHurtSound: true when a savage's hurt sound replaced the zombie groan. */
    public static boolean hurt(Object zombie) {
        Voice v = SAVAGES.get(zombie);
        if (v == null) return false;
        hurtsReplaced++;
        long now = clock.getAsLong();
        if (!v.hurt.isEmpty() && now - v.nextHurtNanos >= 0) {
            v.nextHurtNanos = now + HURT_GAP_NANOS;
            StealthRuntime.playSound(zombie, v.hurt);
        }
        return true;
    }

    public static String status() {
        return "savages=" + SAVAGES.size() + "; turns blocked=" + turnsBlocked + "; moans silenced=" + vocalsSilenced
                + "; bites=" + bitesReplaced + "; hurts=" + hurtsReplaced;
    }
}
