package wtagarou.visuals;

import java.lang.reflect.Field;
import java.util.Collections;
import java.util.Map;
import java.util.WeakHashMap;

/**
 * Next update: raise the text stack over a big form's head (halo text,
 * username, action bar) so it clears the taller Glabro and Crinos models.
 *
 * IsoGameCharacter.renderlast() places that stack with the static
 * getNameCoords(x, y, z, offX, offY, zoom, Vector2 coord). The static call does
 * not know whose name it is, so renderlast's enter/exit records the character
 * and getNameCoords' exit moves coord.y up by that character's lift (screen
 * pixels at zoom 1), divided by the zoom the method was given.
 * The channel / action progress bar is placed by its own method
 * (ActionProgressBar.updateScreenPos), so a second patch (adjustBar) lifts it by
 * the same amount.
 * Lua sets the lift per form (WTAGarouJava.setHaloLift). Reflection only;
 * a missing field leaves the vanilla position.
 */
public final class HaloLiftRuntime {
    private static final Map<Object, Float> LIFT =
            Collections.synchronizedMap(new WeakHashMap<>());
    private static final ThreadLocal<Object> CURRENT = new ThreadLocal<>();
    private static volatile Field yField;
    private static volatile boolean failed, logged;

    public static boolean set(Object character, double pixels) {
        if (character == null || !Double.isFinite(pixels) || pixels < 0 || pixels > 400) return false;
        if (pixels == 0) LIFT.remove(character); else LIFT.put(character, (float) pixels);
        return true;
    }
    public static float liftOf(Object character) {
        if (character == null) return 0f;
        Float f = LIFT.get(character);
        return f == null ? 0f : f;
    }
    public static void clear(Object character) { if (character != null) LIFT.remove(character); }

    public static void enter(Object character) { CURRENT.set(character); }
    public static void exit() { CURRENT.remove(); }

    /** Pure: the adjusted screen y. */
    static float lifted(float y, float lift, float zoom) {
        if (lift <= 0f) return y;
        float z = (Float.isFinite(zoom) && zoom > 0.01f) ? zoom : 1f;
        return y - lift / z;
    }

    private static volatile boolean barFailed, barLogged;

    /** The action progress bar: raise it by the player's lift after the vanilla placement. */
    public static void adjustBar(Object bar, int playerIndex) {
        if (bar == null || barFailed) return;
        try {
            Object player = null;
            Object[] all = (Object[]) Class.forName("zombie.characters.IsoPlayer").getField("players").get(null);
            if (playerIndex >= 0 && playerIndex < all.length) player = all[playerIndex];
            if (liftOf(player) <= 0f) return;
            Object core = Class.forName("zombie.core.Core").getMethod("getInstance").invoke(null);
            Object zoom = core.getClass().getMethod("getZoom", int.class).invoke(core, playerIndex);
            adjustBar(bar, player, zoom instanceof Number ? ((Number) zoom).floatValue() : 1f);
        } catch (Throwable t) {
            barFailed = true;
            System.out.println("[WTAGarou][HaloLift] cannot move the action bar: " + t);
        }
    }

    /** Testable core: bar needs getY() and setY(double) (UIElement). */
    static void adjustBar(Object bar, Object player, float zoom) throws ReflectiveOperationException {
        float lift = liftOf(player);
        if (lift <= 0f) return;
        Object y = bar.getClass().getMethod("getY").invoke(bar);
        if (!(y instanceof Number)) return;
        float newY = lifted(((Number) y).floatValue(), lift, zoom);
        bar.getClass().getMethod("setY", double.class).invoke(bar, (double) newY);
        if (!barLogged) {
            barLogged = true;
            System.out.println("[WTAGarou][HaloLift] raising the action bar over a big form by " + lift + " px");
        }
    }

    public static void adjust(float zoom, Object coord) {
        if (coord == null || failed) return;
        float lift = liftOf(CURRENT.get());
        if (lift <= 0f) return;
        try {
            Field f = yField;
            if (f == null) {
                f = coord.getClass().getField("y");
                yField = f;
            }
            f.setFloat(coord, lifted(f.getFloat(coord), lift, zoom));
            if (!logged) {
                logged = true;
                System.out.println("[WTAGarou][HaloLift] raising the text over a big form by " + lift + " px");
            }
        } catch (Throwable t) {
            failed = true;
            System.out.println("[WTAGarou][HaloLift] cannot move the name/halo position: " + t);
        }
    }
}
