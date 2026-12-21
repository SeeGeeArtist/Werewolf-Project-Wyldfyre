package wtagarou.visuals;

import java.lang.reflect.Field;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.Predicate;

/**
 * Next update: the Dec 15 hs_err logs show the game ending inside PZBullet64.dll
 * while the aim reticle updated a ballistics target
 * (BallisticsTarget.updateSkeleton -> Bullet.updateBallisticsTargetSkeleton).
 * The native library keeps a table of 35 bones (SkeletonBone) and walks as many
 * bones as the target says it has. A wolf rig has 47, so the walk runs past the
 * table. Round 1 skipped the whole update for wolf targets; that stopped the
 * crash but left the hit shape of a wolf stale, and the Dec 15 playtest could not
 * shoot one Hispo at all. Now the bone count the native call receives is cut to
 * the native table size (35, fixed) and the update still runs, so the first 35 bones of the
 * wolf rig drive the hit shape. Not verified in game; the bone order of the wolf
 * may differ from the human one, so the shape can be approximate.
 * -Dwtagarou.ballistics=skip restores the round 1 skip, =update turns the guard off.
 */
public final class BallisticsGuard {
    private BallisticsGuard() {}

    /** Replaced in tests. */
    static Predicate<Object> wolf = WolfRuntime::active;

    private static final ConcurrentHashMap<Class<?>, Object> FIELDS = new ConcurrentHashMap<>();
    private static final Object NONE = new Object();
    private static volatile int logged;

    static String mode() {
        String m = System.getProperty("wtagarou.ballistics");
        return "update".equals(m) ? "update" : "skip".equals(m) ? "skip" : "clamp";
    }
    static boolean enabled() { return !"update".equals(mode()); }

    /** Bones in the native skeleton table. Replaced in tests. */
    static volatile int nativeBones = 35;
    private static volatile int resolvedBones;
    /** Dec 17: the table is 35 records whatever SkeletonBone.values().length says (the
     *  live enum has 37 constants, and a cut to 37 still ended in PZBullet64.dll at loop
     *  index 36). The enum length can only lower the limit, never raise it. */
    public static int limitFor(int tableBones, int enumLength) {
        return enumLength > 0 && enumLength < tableBones ? enumLength : tableBones;
    }
    private static int nativeBoneCount() {
        int n = resolvedBones;
        if (n > 0) return n;
        int len = 0;
        try {
            Class<?> c = Class.forName("zombie.core.skinnedmodel.model.SkeletonBone");
            Object[] all = c.getEnumConstants();
            if (all != null) len = all.length;
        } catch (Throwable ignored) {}
        n = limitFor(nativeBones, len);
        resolvedBones = n;
        return n;
    }
    private static final ConcurrentHashMap<Class<?>, Object> COUNTS = new ConcurrentHashMap<>();
    private static Field countField(Class<?> type) {
        Object cached = COUNTS.get(type);
        if (cached == null) {
            Object found = NONE;
            for (Class<?> c = type; c != null && found == NONE; c = c.getSuperclass()) {
                try {
                    Field f = c.getDeclaredField("numberOfBones");
                    if (f.getType() == int.class && !java.lang.reflect.Modifier.isStatic(f.getModifiers())) { f.setAccessible(true); found = f; }
                } catch (NoSuchFieldException | RuntimeException ignored) {}
            }
            cached = found;
            COUNTS.put(type, cached);
        }
        return cached == NONE ? null : (Field) cached;
    }
    private static volatile int clampLogged;
    /** Cuts the bone count of a wolf-model target to the native table size. Never throws. */
    private static void clamp(Object target) {
        try {
            Field f = countField(target.getClass());
            if (f == null) {
                if (clampLogged < 3) { clampLogged++; System.out.println("[WTAGarou Java][Ballistics] no numberOfBones field on the target; nothing to clamp"); System.out.flush(); }
                return;
            }
            int have = f.getInt(target), limit = nativeBoneCount();
            if (have <= limit) return;
            f.setInt(target, limit);
            if (clampLogged < 3) {
                clampLogged++;
                System.out.println("[WTAGarou Java][Ballistics] wolf-model target: bone count " + have + " cut to " + limit + " ("
                        + clampLogged + "/3 logged); -Dwtagarou.ballistics=skip or =update changes this");
                System.out.flush();
            }
        } catch (Throwable ignored) {}
    }


    private static boolean isCharacterType(Class<?> type) {
        for (Class<?> c = type; c != null; c = c.getSuperclass())
            if (c.getSimpleName().equals("IsoGameCharacter")) return true;
        return false;
    }

    private static Field characterField(Class<?> type) {
        Object cached = FIELDS.get(type);
        if (cached == null) {
            Object found = NONE;
            for (Class<?> c = type; c != null && found == NONE; c = c.getSuperclass()) {
                for (Field f : c.getDeclaredFields()) {
                    if (java.lang.reflect.Modifier.isStatic(f.getModifiers())) continue;
                    if (!isCharacterType(f.getType())) continue;
                    try { f.setAccessible(true); found = f; break; } catch (RuntimeException ignored) {}
                }
            }
            cached = found;
            FIELDS.put(type, cached);
        }
        return cached == NONE ? null : (Field) cached;
    }

    /** True when the skeleton update of this ballistics target must be skipped (skip mode only);
     *  in the default mode it cuts the bone count and returns false. Never throws. */
    public static boolean skip(Object target) {
        try {
            if (target == null || !enabled()) return false;
            Field f = characterField(target.getClass());
            if (f == null) return false;
            Object character = f.get(target);
            if (character == null || !wolf.test(character)) return false;
            if (!"skip".equals(mode())) { clamp(target); return false; }
            if (logged < 3) {
                logged++;
                System.out.println("[WTAGarou Java][Ballistics] skipped the native skeleton update of a wolf-model target ("
                        + logged + "/3 logged); -Dwtagarou.ballistics=update turns this off");
                System.out.flush();
            }
            return true;
        } catch (Throwable t) {
            return false;
        }
    }
}
