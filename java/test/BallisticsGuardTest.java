import java.lang.reflect.Field;
import wtagarou.visuals.BallisticsGuard;

/** Next update: the bone count of a wolf-model ballistics target is cut to the native table; others are not. */
public final class BallisticsGuardTest {
    public static class IsoGameCharacter {}
    public static class IsoPlayer extends IsoGameCharacter {}
    public static class Target {
        public int id = 7;
        public IsoGameCharacter chr;
        public int numberOfBones = 47;
        Target(IsoGameCharacter c) { chr = c; }
    }
    public static class NoCharacter { public int x; }
    static int checks;
    static void check(boolean ok, String why) { checks++; if (!ok) throw new AssertionError("FAIL: " + why); }

    public static void main(String[] args) throws Exception {
        Field f = BallisticsGuard.class.getDeclaredField("wolf");
        f.setAccessible(true);
        IsoPlayer wolf = new IsoPlayer(), human = new IsoPlayer();
        f.set(null, (java.util.function.Predicate<Object>) o -> o == wolf);
        Target w = new Target(wolf), h = new Target(human);
        check(!BallisticsGuard.skip(w), "default mode does not skip the update");
        check(w.numberOfBones == 35, "default mode cuts a 47 bone wolf target to the 35 bone native table");
        check(!BallisticsGuard.skip(h) && h.numberOfBones == 47, "a human target is left alone");
        w.numberOfBones = 30; BallisticsGuard.skip(w);
        check(w.numberOfBones == 30, "a count already inside the table is never raised");
        check(!BallisticsGuard.skip(new Target(null)), "a target with no character is left alone");
        check(!BallisticsGuard.skip(new NoCharacter()), "a class with no character field is left alone");
        check(!BallisticsGuard.skip(null), "null is left alone");
        System.setProperty("wtagarou.ballistics", "skip");
        Target s2 = new Target(wolf);
        check(BallisticsGuard.skip(s2) && s2.numberOfBones == 47, "skip mode skips and does not touch the count");
        check(!BallisticsGuard.skip(new Target(human)), "skip mode leaves a human target alone");
        System.setProperty("wtagarou.ballistics", "update");
        Target u = new Target(wolf);
        check(!BallisticsGuard.skip(u) && u.numberOfBones == 47, "-Dwtagarou.ballistics=update turns the guard off");
        System.clearProperty("wtagarou.ballistics");
        Target b = new Target(wolf);
        check(!BallisticsGuard.skip(b) && b.numberOfBones == 35, "back on once the property is gone");
        check(BallisticsGuard.limitFor(35, 37) == 35, "an enum of 37 constants does not raise the 35 bone limit (Dec 17 crash at 37)");
        check(BallisticsGuard.limitFor(35, 45) == 35 && BallisticsGuard.limitFor(35, 0) == 35, "bigger or unknown enum keeps 35");
        check(BallisticsGuard.limitFor(35, 30) == 30, "a smaller enum lowers the limit");
        System.out.println("BallisticsGuardTest: " + checks + " checks OK");
    }
}
