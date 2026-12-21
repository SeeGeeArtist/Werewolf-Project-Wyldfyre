import wtagarou.visuals.*;

/** Real ZombieBuddy advice on a fixture with the engine setter signatures. */
public class StabilityTest {
    static int checks;
    static void check(boolean value,String why) { checks++; if(!value) throw new AssertionError(why); }
    public static class Character {
        public boolean knockedDown, bumpFall, bumpDone, bumpStaggered;
        public String bumpType="";
        public String getBumpType() { return bumpType; }
        public void setBumpType(String v) { bumpType=v; }
        public void setBumpDone(boolean v) { bumpDone=v; }
        public void setBumpStaggered(boolean v) { bumpStaggered=v; }
        public void setKnockedDown(boolean value) { knockedDown=value; }
        public void setBumpFall(boolean value) { bumpFall=value; }
    }
    public static void main(String[] args) throws Exception {
        var inst=net.bytebuddy.agent.ByteBuddyAgent.install();
        WolfCombatTest.installAll(inst,Character.class,new Class<?>[]{StabilityKnockdownPatch.class,StabilityBumpFallPatch.class},
                new String[]{"setKnockedDown","setBumpFall"});
        Character human=new Character(), crinos=new Character(), hispo=new Character();
        check(WTAGarouJava.setStability(crinos,1.0),"register full stability");
        check(WTAGarouJava.setStability(hispo,0.0),"zero clears");
        check(!WTAGarouJava.setStability(crinos,Double.NaN),"reject NaN");
        human.setKnockedDown(true); check(human.knockedDown,"unregistered character still falls");
        human.setBumpFall(true); check(human.bumpFall,"unregistered character still trips");
        crinos.setKnockedDown(true); check(!crinos.knockedDown,"Crinos knockdown refused by advice");
        crinos.setBumpFall(true); check(!crinos.bumpFall,"Crinos bump fall refused by advice");
        crinos.knockedDown=true; crinos.setKnockedDown(false); check(!crinos.knockedDown,"false is always stored (getting up works)");
        hispo.setKnockedDown(true); check(hispo.knockedDown,"cleared stability behaves like human");
        WTAGarouJava.setStability(hispo,0.95);
        int falls=0; for(int i=0;i<2000;i++){ hispo.knockedDown=false; hispo.setKnockedDown(true); if(hispo.knockedDown) falls++; }
        check(falls>20 && falls<250,"0.95 stability refuses roughly 95% of falls, not all: falls="+falls);
        // The player AnimSets have no no-fall node for a sprint trip: a refused fall must not leave the bump set.
        Character trip=new Character(); WTAGarouJava.setStability(trip,1.0);
        trip.bumpType="trippingFromSprint"; trip.bumpStaggered=true; trip.setBumpFall(true);
        check(!trip.bumpFall,"sprint-trip fall refused");
        check(trip.bumpType.isEmpty() && trip.bumpDone && !trip.bumpStaggered,"refused sprint trip releases the bump (character can move again)");
        Character push=new Character(); WTAGarouJava.setStability(push,1.0);
        push.bumpType="stagger"; push.setBumpFall(true);
        check(!push.bumpFall && "stagger".equals(push.bumpType),"a refused push keeps its stagger (the stagger clip exists without a fall)");
        Character free=new Character(); free.bumpType="trippingFromSprint"; free.setBumpFall(true);
        check(free.bumpFall && "trippingFromSprint".equals(free.bumpType),"an allowed fall keeps its bump type");
        WTAGarouJava.clear(crinos);
        crinos.setKnockedDown(true); check(crinos.knockedDown,"clear() removes stability with the rest of the state");
        check(StabilityRuntime.status().contains("falls refused="),"status reports counters");
        System.out.println("PASS: "+checks+" stability assertions with real ZombieBuddy advice.");
    }
}
