package wtagarou.visuals;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.WeakHashMap;

/** Where savage werewolves (Wolf and Near-Wolf) died, so their corpses can be
 *  drawn as wolves. A co-op client cannot read a corpse's mod data, so Lua
 *  sends the death spot, variant, coat and scale; the corpse atlas matches the
 *  body to the nearest spot. Drawing only: no corpse, loot or save data is
 *  touched, and the list is empty unless a savage has died this session. */
public final class SavageCorpses {
    static final class Entry {
        final double x, y; final int z; final String variant, coat; final float scale;
        boolean claimed; long at;
        Entry(double x, double y, int z, String variant, String coat, float scale) {
            this.x = x; this.y = y; this.z = z; this.variant = variant; this.coat = coat; this.scale = scale;
        }
    }
    private static final int MAX = 60;
    private static final double RADIUS = 1.0;
    private static final List<Entry> LIST = new ArrayList<>();
    private static final Map<Object, Entry> BY_BODY = new WeakHashMap<>();

    /** Test seam for the clock. */
    static java.util.function.LongSupplier clock = System::currentTimeMillis;
    private static final long DUPLICATE_MS = 30000L;

    private SavageCorpses() {}

    public static synchronized void add(double x, double y, int z, String variant, String coat, float scale) {
        // Wolf and Near-Wolf corpses are drawn as wolves; a Berserker corpse keeps
        // the human body but is dressed in its Crinos fur (see TrueFormCorpse).
        if (!"Lupus".equals(variant) && !"Hispo".equals(variant) && !"Crinos".equals(variant)) return;
        // Next update: the client now registers a dying savage itself, and the
        // server sends the same spot a moment later. One death, one entry.
        long now = clock.getAsLong();
        for (Entry e : LIST) {
            if (e.z == z && e.variant.equals(variant) && now - e.at < DUPLICATE_MS
                    && Math.abs(e.x - x) <= 1.6 && Math.abs(e.y - y) <= 1.6) return;
        }
        if ("Crinos".equals(variant)) TrueFormCorpse.preloadCrinos(coat);
        Entry fresh = new Entry(x, y, z, variant, coat, scale);
        fresh.at = now;
        LIST.add(fresh);
        while (LIST.size() > MAX) LIST.remove(0);
    }

    /** The body was butchered or removed. */
    public static synchronized void forget(double x, double y) {
        for (int i = LIST.size() - 1; i >= 0; i--) {
            Entry e = LIST.get(i);
            if (Math.abs(e.x - x) <= 1.6 && Math.abs(e.y - y) <= 1.6) {
                LIST.remove(i);
                BY_BODY.values().remove(e);
            }
        }
    }

    /** The savage entry for this corpse, or null. Remembers the match per body. */
    static synchronized Entry forBody(Object body, double x, double y, int z) {
        Entry known = BY_BODY.get(body);
        if (known != null) return known;
        Entry best = null; double bestD = RADIUS * RADIUS;
        for (Entry e : LIST) {
            if (e.claimed || e.z != z) continue;
            double d = (e.x - x) * (e.x - x) + (e.y - y) * (e.y - y);
            if (d <= bestD) { best = e; bestD = d; }
        }
        if (best != null) { best.claimed = true; BY_BODY.put(body, best); }
        return best;
    }

    /** True while a corpse spot of this variant is registered (used to keep a log line quiet otherwise). */
    static synchronized boolean hasVariant(String variant) {
        for (Entry e : LIST) if (e.variant.equals(variant)) return true;
        return false;
    }

    public static synchronized String status() { return "savage corpses=" + LIST.size(); }
}
