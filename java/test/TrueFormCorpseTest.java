import java.util.*;
import zombie.iso.objects.IsoDeadBody;
import zombie.core.skinnedmodel.visual.*;
import zombie.core.skinnedmodel.ModelManager;
import wtagarou.visuals.*;
import net.bytebuddy.agent.ByteBuddyAgent;

public class TrueFormCorpseTest {
    static int checks;
    static void check(boolean b,String s) { checks++; if(!b) throw new AssertionError(s); }
    public static class Params {
        public Object baseVisual,diedBoneTransforms,grappleable;
        public String animSetName="player",stateName="deadbody",primaryHandItem="Rifle",secondaryHandItem="Bag";
        public float trackTime=1;
        public boolean ragdollFall=true;
        public ArrayList<Object> itemVisuals=new ArrayList<>(List.of("Shirt"));
        public ArrayList<Object> attachedModelNames=new ArrayList<>(List.of("LootModel"));
        public void init(IsoDeadBody body) { baseVisual=body.visual; diedBoneTransforms=new Object(); grappleable=body; }
        public void init(String unrelated) { animSetName=unrelated; }
    }
    public static class Instance { public float scale=1; }
    public static class Animated {
        public String set="player";
        public Instance modelInstance=new Instance();
        public WolfCombatTest.Player player=new WolfCombatTest.Player();
        public String GetAnimSetName() { return set; }
        public Object getAnimationPlayer() { return player; }
        public void setModelData(Object visual,Object items) {}
        public void update() { modelInstance.scale=1; } // the engine resets scale from the script
        public void renderMain() {}
    }
    public static class Atlas { public Params bodyParams; }
    public static class Entry { public boolean ready=true; public int w=128,h=64; public float offsetX=10f,offsetY=-6f; }
    public static class Picture { public Entry entry; }
    /** Picture whose size getters read the entry (like the engine's), and one whose getters do not. */
    public static class ReadingPicture extends Picture {
        public float getRenderWidth() { return entry.w; }
        public float getRenderHeight() { return entry.h; }
        public float getRenderX(float sx) { return sx-entry.w/2f-entry.offsetX; }
        public float getRenderY(float sy) { return sy-entry.h/2f-entry.offsetY; }
    }
    public static class FixedPicture extends Picture {
        public float getRenderWidth() { return 100f; }
        public float getRenderHeight() { return 50f; }
        public float getRenderX(float sx) { return sx-50f; }
        public float getRenderY(float sy) { return sy-25f; }
    }
    public static class Body { final Picture p; Body(Picture p) { this.p=p; } public Picture getAtlasTexture() { return p; } }
    static float[] x0(Picture p) {
        return p instanceof ReadingPicture ? new float[]{128f,64f,300f-64f-10f,200f-32f+6f} : new float[]{100f,50f,250f,175f};
    }
    public static void main(String[] args) throws Exception {
        var agent=ByteBuddyAgent.install();
        WolfCombatTest.install(agent,Params.class,TrueFormCorpsePatch.class,"init");
        WolfCombatTest.installAll(agent,Animated.class,new Class<?>[]{TrueFormCorpseSizePatch.class,TrueFormCorpseResizePatch.class,TrueFormCorpseUpdateResizePatch.class},
            new String[]{"setModelData","renderMain","update"});
        ModelManager.instance.wolf.tag.animationClips.put("Wolf_Sit_idle",new Object());
        ModelManager.instance.wolf.tag.animationClips.put("Wolf_getup",new Object());
        IsoDeadBody body=new IsoDeadBody();
        body.data.put("isGarou",true); body.data.put("trueForm","Lupus");
        body.data.put("wolfCoatTexture","media/textures/Body/WTAGarou_Wolf_Blonde.png");
        body.visual.bodyVisuals.add("Underwear");
        Params p=new Params(); p.init(body);
        check(p.baseVisual!=body.visual && p.baseVisual instanceof HumanVisual,"render snapshot, not saved human visual");
        HumanVisual snap=(HumanVisual)p.baseVisual;
        check(snap.model==ModelManager.instance.wolf && snap.script.equals("WTAGarou_Lupus"),"wolf model and script");
        check(snap.skin.equals("WTAGarou_Wolf_Blonde"),"saved selected coat used");
        check(snap.hair.equals("") && snap.beard.equals("") && snap.bodyVisuals.isEmpty(),"native bald/no-beard, no random hair or overlays");
        check(snap.color==zombie.core.ImmutableColor.white && body.visual.color==null,"fur uses neutral tint without changing saved human tone");
        check(body.visual.skin.equals("HumanSkin") && body.visual.hair.equals("HumanHair")
            && body.visual.bodyVisuals.size()==1,"saved human appearance untouched");
        check(p.itemVisuals.isEmpty() && p.attachedModelNames.isEmpty(),"render-only gear hidden");
        check(p.animSetName.equals(TrueFormCorpse.ANIM_SET) && p.trackTime==0
            && p.diedBoneTransforms==null && !p.ragdollFall && p.grappleable==null,"wolf dead pose ignores human ragdoll");
        check(p.primaryHandItem==null && p.secondaryHandItem==null,"no skewed held models on corpse");
        body.data.put("trueForm","Homid"); p=new Params(); p.init(body);
        check(p.baseVisual==body.visual && p.itemVisuals.size()==1,"Human-born corpse unchanged");
        body.data.put("trueForm","Lupus"); body.skeleton=true; p=new Params(); p.init(body);
        check(p.baseVisual==body.visual,"decomposed skeleton uses native fallback");
        body.skeleton=false; body.data.put("isGarou",false); p=new Params(); p.init(body);
        check(p.baseVisual==body.visual,"non-Garou corpse unchanged");
        body.data.put("isGarou",true);
        ModelManager.instance.wolf.ready=false; p=new Params(); p.init(body);
        check(p.baseVisual==body.visual && p.itemVisuals.size()==1,"pending wolf model leaves original corpse intact");
        ModelManager.instance.wolf.ready=true;
        zombie.core.textures.Texture.blonde.ready=false; p=new Params(); p.init(body);
        check(p.baseVisual==body.visual,"pending coat leaves original corpse intact");
        zombie.core.textures.Texture.blonde.ready=true;
        body.data.put("wolfCoatTexture","../../bad");
        check(TrueFormCorpse.coatPath(body).equals("media/textures/Body/WTAGarou_Wolf_Timber.png"),"reject arbitrary saved texture path");
        p.init("mannequin"); check(p.animSetName.equals("mannequin"),"other overload unchanged");
        Animated a=new Animated(); a.setModelData(null,null);
        check(a.modelInstance.scale==1,"ordinary atlas scale untouched");
        a.set=TrueFormCorpse.ANIM_SET; a.player.twistBones.add("human twist");
        a.setModelData(null,null);
        check(a.modelInstance.scale==WolfRuntime.BODY_SCALE && a.player.twistBones.isEmpty(),"corpse normalized to Lupus, rig clean");
        a.setModelData(null,null);
        check(a.modelInstance.scale==WolfRuntime.BODY_SCALE,"normalization never compounds");
        // Next update: size follows the prepared snapshot, not whichever corpse was prepared last.
        wtagarou.visuals.SavageCorpses.add(1,1,0,"Hispo","media/textures/Body/WTAGarou_Wolf_Blonde.png",1.55f);
        wtagarou.visuals.SavageCorpses.add(9,9,0,"Lupus","media/textures/Body/WTAGarou_Wolf_Blonde.png",1.15f);
        IsoDeadBody hb=new IsoDeadBody(), lb=new IsoDeadBody(); hb.x=1; hb.y=1; lb.x=9; lb.y=9;
        Params hp=new Params(), lp=new Params(); hp.init(hb); lp.init(lb);
        check(hp.trackTime!=lp.trackTime,"Lupus and Hispo corpses get different atlas key times");
        Animated ha=new Animated(), la=new Animated(); ha.set=TrueFormCorpse.ANIM_SET; la.set=TrueFormCorpse.ANIM_SET;
        ha.setModelData(hp.baseVisual,null); la.setModelData(lp.baseVisual,null);
        check(Math.abs(ha.modelInstance.scale-WolfRuntime.BODY_SCALE*1.55f)<1e-4,"Hispo corpse keeps the Hispo size");
        check(Math.abs(la.modelInstance.scale-WolfRuntime.BODY_SCALE*1.15f)<1e-4,"Lupus corpse keeps the Lupus size after a Hispo was prepared");
        // Next update: the engine resets the instance scale after setModelData; it is put back before drawing.
        ha.update(); check(ha.modelInstance.scale==WolfRuntime.BODY_SCALE*1.55f,"Hispo size restored right after the engine reset");
        la.modelInstance.scale=1; la.renderMain();
        check(Math.abs(la.modelInstance.scale-WolfRuntime.BODY_SCALE*1.15f)<1e-4,"Lupus size restored before drawing");
        Animated plain=new Animated(); plain.setModelData(new Object(),null); plain.modelInstance.scale=1f; plain.renderMain(); plain.update();
        check(plain.modelInstance.scale==1f,"ordinary model scale untouched by the resize hooks");
        // Next update: the finished picture is stretched, because the atlas ignores the root model scale.
        check(Math.abs(TrueFormCorpse.displayFactor(false,1.55f)-1f)<1e-5f,"a savage Hispo keeps the size that looked right");
        check(Math.abs(TrueFormCorpse.displayFactor(false,1.15f)-1.15f/1.55f)<1e-5f,"a savage Lupus is drawn smaller than a Hispo");
        check(Math.abs(TrueFormCorpse.displayFactor(true,1.65f)-1.65f)<1e-5f,"a Berserker is stretched by its full scale");
        check(TrueFormCorpse.displayFactor(true,50f)==3f && TrueFormCorpse.displayFactor(false,0.01f)==0.25f,"stretch is clamped");
        check(TrueFormCorpse.factorOfSnapshot(hp.baseVisual)==1f && Math.abs(TrueFormCorpse.factorOfSnapshot(lp.baseVisual)-1.15f/1.55f)<1e-5f,
            "factors follow the prepared snapshot");
        check(TrueFormCorpse.factorOfSnapshot(null)==1f && TrueFormCorpse.factorOfSnapshot(new Object())==1f,"other snapshots are not stretched");
        // The atlas hands the picture back with its params still set to the corpse it looked up.
        Atlas atlas=new Atlas(); atlas.bodyParams=lp;
        Picture pic=new Picture(); pic.entry=new Entry();
        TrueFormCorpse.tagTexture(atlas,pic);
        check(Math.abs(TrueFormCorpse.factorOfTexture(pic)-1.15f/1.55f)<1e-5f,"Lupus picture tagged");
        Picture other=new Picture(); other.entry=new Entry(); atlas.bodyParams=new Params(); atlas.bodyParams.baseVisual=new Object();
        TrueFormCorpse.tagTexture(atlas,other);
        check(TrueFormCorpse.factorOfTexture(other)==1f,"ordinary picture not tagged");
        Object[] saved=TrueFormCorpse.beginDraw(pic);
        check(saved!=null && pic.entry.w==Math.round(128*1.15f/1.55f) && pic.entry.h==Math.round(64*1.15f/1.55f)
            && Math.abs(pic.entry.offsetX-10f*1.15f/1.55f)<1e-4f,"entry size and offsets stretched while drawing");
        TrueFormCorpse.endDraw(saved);
        check(pic.entry.w==128 && pic.entry.h==64 && pic.entry.offsetX==10f && pic.entry.offsetY==-6f,"entry restored exactly after drawing");
        pic.entry.ready=false; check(TrueFormCorpse.beginDraw(pic)==null,"a picture that is not ready is left alone");
        check(TrueFormCorpse.beginDraw(other)==null,"an unstretched picture is left alone");
        TrueFormCorpse.endDraw(null);
        // Next update: callers that read the size through the getters (the chunk-texture corpse path).
        for(Class<? extends Picture> kind:java.util.List.of(ReadingPicture.class,FixedPicture.class)) {
            WolfCombatTest.installAll(agent,kind,new Class<?>[]{TrueFormCorpseWidthPatch.class,TrueFormCorpseHeightPatch.class,TrueFormCorpseOriginXPatch.class,TrueFormCorpseOriginYPatch.class},
                new String[]{"getRenderWidth","getRenderHeight","getRenderX","getRenderY"});
        }
        float g=1.15f/1.55f;
        for(Picture pc:new Picture[]{new ReadingPicture(),new FixedPicture()}) {
            String name=pc.getClass().getSimpleName();
            pc.entry=new Entry(); Atlas a2=new Atlas(); a2.bodyParams=lp; TrueFormCorpse.tagTexture(a2,pc);
            java.util.function.Function<Picture,float[]> read=x->x instanceof ReadingPicture r ? new float[]{r.getRenderWidth(),r.getRenderHeight(),r.getRenderX(300f),r.getRenderY(200f)}
                : new float[]{((FixedPicture)x).getRenderWidth(),((FixedPicture)x).getRenderHeight(),((FixedPicture)x).getRenderX(300f),((FixedPicture)x).getRenderY(200f)};
            float[] raw=x0(pc);
            float[] out=read.apply(pc);
            check(Math.abs(out[0]-raw[0]*g)<0.5f && Math.abs(out[1]-raw[1]*g)<0.5f,name+": width and height read directly are stretched");
            check(Math.abs(out[2]-(300f-g*(300f-raw[2])))<0.5f && Math.abs(out[3]-(200f-g*(200f-raw[3])))<0.5f,name+": corner grows about the anchor");
            // Same answers whether the draw call stretched the entry first or the getters do it: never twice.
            Object[] s2=TrueFormCorpse.beginDraw(pc);
            float[] during=read.apply(pc);
            check(Math.abs(during[0]-out[0])<1.5f && Math.abs(during[1]-out[1])<1.5f && Math.abs(during[2]-out[2])<1.5f && Math.abs(during[3]-out[3])<1.5f,
                name+": a stretched draw call is not stretched twice (got "+java.util.Arrays.toString(during)+" want "+java.util.Arrays.toString(out)+")");
            TrueFormCorpse.endDraw(s2);
            float[] after=read.apply(pc);
            check(Math.abs(after[0]-out[0])<0.01f && Math.abs(after[2]-out[2])<0.01f,name+": answers return to normal after the call");
            Body b=new Body(pc);
            Object[] chunk=TrueFormCorpse.beginChunkDraw(b);
            check(pc instanceof ReadingPicture ? chunk!=null : true,name+": chunk draw handled");
            Object[] nested=TrueFormCorpse.beginDraw(pc);
            check(pc instanceof ReadingPicture ? nested==null : nested!=null,name+": a picture already stretched by the chunk draw is not stretched again by render");
            TrueFormCorpse.endDraw(nested); TrueFormCorpse.endDraw(chunk);
            check(pc.entry.w==128 && pc.entry.h==64 && pc.entry.offsetX==10f,name+": entry restored after chunk draw");
        }
        check(TrueFormCorpse.beginChunkDraw(null)==null && TrueFormCorpse.beginChunkDraw(new Body(other))==null,"chunk draw leaves other corpses alone");
        System.out.println("PASS: "+checks+" true-form corpse snapshot/ownership assertions; not an in-game render.");
    }
}
