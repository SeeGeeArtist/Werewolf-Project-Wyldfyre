package wtagarou.visuals;

/** Savage corpse registry: matching by spot, one claim per entry, forgetting, no Berserker. */
public final class SavageCorpsesTest {
    static int checks;
    static void check(boolean ok, String why) { checks++; if (!ok) throw new AssertionError(why); }
    public static void main(String[] args) {
        Object a = new Object(), b = new Object(), c = new Object(), d = new Object();
        SavageCorpses.add(10.4, 20.6, 0, "Hispo", "media/textures/Body/WTAGarou_Wolf_Timber.png", 1.55f);
        SavageCorpses.add(30.0, 30.0, 0, "Crinos", "", 1.65f);
        SavageCorpses.Entry e = SavageCorpses.forBody(a, 10.5, 20.5, 0);
        check(e != null && "Hispo".equals(e.variant) && e.scale == 1.55f, "a corpse at the death spot matches the Near-Wolf entry");
        check(SavageCorpses.forBody(a, 10.5, 20.5, 0) == e, "the same body keeps its entry even if it is moved");
        check(SavageCorpses.forBody(a, 50, 50, 0) == e, "a remembered body is matched by identity");
        check(SavageCorpses.forBody(b, 10.5, 20.5, 0) == null, "a second body on the same spot does not take a claimed entry");
        SavageCorpses.Entry crinos = SavageCorpses.forBody(c, 30.0, 30.0, 0);
        check(crinos != null && "Crinos".equals(crinos.variant), "a Berserker is registered for its Crinos fur corpse");
        check("WTAGarou_CrinosCorpse_Brown".equals(TrueFormCorpse.crinosBodyName("media/textures/Body/WTAGarou_Wolf_Brown.png")), "coat to Crinos corpse texture name");
        check(TrueFormCorpse.crinosBodyName("media/textures/Body/Other.png") == null, "unknown coat naming gives no Crinos texture");
        SavageCorpses.add(5, 5, 1, "Lupus", "", 1.15f);
        check(SavageCorpses.forBody(d, 5, 5, 0) == null, "a different floor does not match");
        check(SavageCorpses.forBody(d, 5.3, 5.3, 1) != null, "the right floor matches");
        SavageCorpses.add(70, 70, 0, "Lupus", "", 1.15f);
        SavageCorpses.forget(70.2, 70.2);
        check(SavageCorpses.forBody(new Object(), 70, 70, 0) == null, "a butchered corpse is forgotten");
        // Next update: a client-side entry and the server's CorpseLook for one death are one entry.
        long[] now = { 1000L };
        SavageCorpses.clock = () -> now[0];
        SavageCorpses.add(300, 300, 0, "Lupus", "", 1.15f);
        SavageCorpses.add(300.5, 300.3, 0, "Lupus", "", 1.15f);
        Object g1 = new Object(), g2 = new Object();
        check(SavageCorpses.forBody(g1, 300, 300, 0) != null, "the first entry matches the body");
        check(SavageCorpses.forBody(g2, 300, 300, 0) == null, "the duplicate was not stored, so it cannot claim a second body");
        now[0] += 31000L;
        SavageCorpses.add(300, 300, 0, "Lupus", "", 1.15f);
        check(SavageCorpses.forBody(g2, 300, 300, 0) != null, "a later death on the same spot is a new entry");
        SavageCorpses.clock = System::currentTimeMillis;
        for (int i = 0; i < 100; i++) SavageCorpses.add(200 + i * 5, 0, 0, "Lupus", "", 1.15f);
        check(SavageCorpses.status().equals("savage corpses=60"), "the list is capped at 60");
        // Next update: Lupus and Hispo corpses must not share an atlas cache key, and size follows the snapshot.
        check(TrueFormCorpse.variantKeyTime(1.15f) != TrueFormCorpse.variantKeyTime(1.55f)
                && TrueFormCorpse.variantKeyTime(1.55f) != TrueFormCorpse.variantKeyTime(1.65f), "each savage size has its own atlas key time");
        check((int) TrueFormCorpse.variantKeyTime(1.15f) != (int) TrueFormCorpse.variantKeyTime(1.55f), "the atlas key uses the whole number of the track time");
        // Next update: knockdown nodes of a savage wolf.
        check("Wolf_death".equals(WolfRuntime.savageKnockdownClip("Zombie_ShotLegFall")), "a shot leg fall plays the wolf fall");
        check("Wolf_dead".equals(WolfRuntime.savageKnockdownClip("Zombie_DeadToCrawl")), "lying plays the wolf lying pose");
        check("Wolf_dead".equals(WolfRuntime.savageKnockdownClip("Zombie_Idle_FloorOnBack")), "floor idle plays the lying pose");
        check(WolfRuntime.savageKnockdownClip("Zombie_GetUp_FromFloor") == null, "get-up is left to the normal mapping");
        check(WolfRuntime.savageKnockdownClip("Zombie_Walk1") == null, "walking is untouched");
        check(WolfRuntime.savageKnockdownClip("Wolf_dead") == null, "wolf clips pass through");
        System.out.println("SavageCorpsesTest passed " + checks + " checks");
    }
}
