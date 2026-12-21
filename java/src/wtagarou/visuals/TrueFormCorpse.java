package wtagarou.visuals;

import java.util.Map;

/** Corpse atlas snapshots only. Never modifies saved HumanVisual, corpse loot,
 * player death timing, reanimation, or the living animation graph. */
public final class TrueFormCorpse {
    public static final String ANIM_SET="WTAGarouCorpse";
    private static Object value(Object table,String key) throws ReflectiveOperationException {
        return table==null ? null : Reflect.call(table,"rawget",Object.class,key);
    }
    public static boolean wolfBorn(Object body) throws ReflectiveOperationException {
        Object data=value(Reflect.call(body,"getModData"),"WTAGarou");
        return Boolean.TRUE.equals(value(data,"isGarou")) && "Lupus".equals(value(data,"trueForm"));
    }
    /** Next update: texture scale per prepared render snapshot. This used to be one static
     *  "most recent" value, so a Lupus corpse drawn after a Hispo corpse took the Hispo size.
     *  The atlas hands the same snapshot object to AnimatedModel.setModelData, so the size
     *  is looked up by it. */
    private static final Map<Object,Float> SNAPSHOT_SCALE=java.util.Collections.synchronizedMap(new java.util.WeakHashMap<>());
    /** Atlas cache key part: the atlas key ignores model and size, so two variants with the
     *  same coat, direction and light shared one cached image (a Lupus drawn as a Hispo).
     *  The key includes (int)trackTime; the wolf lying pose is the same at any of these.
     *  Next update: a savage Lupus uses 3 so it never shares an entry with a player-born wolf corpse (0),
     *  because the drawn size is kept per entry (see DISPLAY_FACTOR). */
    static float variantKeyTime(float scale) { return scale<1.3f ? 3f : scale<1.6f ? 1f : 2f; }
    /** Next update: the corpse atlas ignores ModelInstance.scale on the root model (the engine only
     *  applies it to attached sub-models), so setting it never changed the body. The picture the atlas
     *  makes is the raw mesh. The savage corpse is instead drawn at its size by stretching the finished
     *  picture. The Hispo mesh at 1.0 was confirmed to look right for a savage Hispo, so wolf corpses
     *  are measured against that scale; the Berserker's human rig is stretched by its full scale. */
    static final float HISPO_REFERENCE_SCALE=1.55f;
    public static float displayFactor(boolean crinos,float scale) {
        float f=crinos ? scale : scale/HISPO_REFERENCE_SCALE;
        return f<0.25f ? 0.25f : f>3f ? 3f : f;
    }
    /** Snapshot -> factor the finished corpse picture is stretched by. */
    private static final Map<Object,Float> DISPLAY_FACTOR=java.util.Collections.synchronizedMap(new java.util.WeakHashMap<>());
    /** Atlas picture (DeadBodyAtlas.BodyTexture) -> that factor. */
    private static final Map<Object,Float> TEXTURE_FACTOR=java.util.Collections.synchronizedMap(new java.util.WeakHashMap<>());
    private static final java.util.concurrent.atomic.AtomicInteger STRETCH_LOGS=new java.util.concurrent.atomic.AtomicInteger();
    public static float factorOfSnapshot(Object visual) { Float f=visual==null ? null : DISPLAY_FACTOR.get(visual); return f==null ? 1f : f; }
    public static float factorOfTexture(Object texture) { Float f=texture==null ? null : TEXTURE_FACTOR.get(texture); return f==null ? 1f : f; }
    /** DeadBodyAtlas.getBodyTexture exit: the atlas still holds the params of the corpse it just looked up. */
    public static void tagTexture(Object atlas,Object texture) {
        try {
            if(atlas==null || texture==null || TEXTURE_FACTOR.containsKey(texture)) return;
            Object params=Reflect.get(atlas,"bodyParams");
            Float f=params==null ? null : DISPLAY_FACTOR.get(Reflect.get(params,"baseVisual"));
            if(f==null) return;
            TEXTURE_FACTOR.put(texture,f);
            if(STRETCH_LOGS.incrementAndGet()<=12) corpseLog("corpse picture will be drawn stretched by "+f);
        } catch(ReflectiveOperationException | RuntimeException e) { WolfRuntime.warn("true-form corpse picture tag",e); }
    }
    /** Entries stretched by a draw call that is still running on this thread. While an entry is in here, its
     *  numbers are already stretched, so nested calls (render inside FBORenderCorpses.render, or the size
     *  getters called by render) must not stretch it a second time. */
    private static final ThreadLocal<java.util.IdentityHashMap<Object,Boolean>> ACTIVE=ThreadLocal.withInitial(java.util.IdentityHashMap::new);
    private static final java.util.concurrent.atomic.AtomicInteger DRAW_LOGS=new java.util.concurrent.atomic.AtomicInteger();
    private static final java.util.concurrent.atomic.AtomicBoolean MEMBERS_LOGGED=new java.util.concurrent.atomic.AtomicBoolean();
    /** Log once which members the picture classes really have in this game version (the reference this
     *  was written from is older than the game), so a failed stretch can be diagnosed from the console. */
    static void logMembers(Object texture) {
        if(texture==null || !MEMBERS_LOGGED.compareAndSet(false,true)) return;
        try {
            StringBuilder sb=new StringBuilder("picture class ").append(texture.getClass().getName()).append(" methods:");
            for(java.lang.reflect.Method m:texture.getClass().getDeclaredMethods()) sb.append(' ').append(m.getName()).append(m.getParameterCount());
            sb.append("; fields:");
            for(java.lang.reflect.Field f:texture.getClass().getDeclaredFields()) sb.append(' ').append(f.getName()).append(':').append(f.getType().getSimpleName());
            corpseLog(sb.toString());
            Object entry=Reflect.get(texture,"entry");
            if(entry!=null) {
                sb=new StringBuilder("atlas entry class ").append(entry.getClass().getName()).append(" fields:");
                for(java.lang.reflect.Field f:entry.getClass().getDeclaredFields()) sb.append(' ').append(f.getName()).append(':').append(f.getType().getSimpleName());
                corpseLog(sb.toString());
            }
        } catch(ReflectiveOperationException | RuntimeException e) { corpseLog("could not list picture members: "+e); }
    }
    /** FBORenderCorpses.render enter: the same stretch, for the whole call. */
    public static Object[] beginChunkDraw(Object body) {
        try {
            if(body==null) return null;
            Object texture=Reflect.call(body,"getAtlasTexture");
            if(texture==null || factorOfTexture(texture)==1f) return null;
            Object[] saved=beginDraw(texture);
            if(DRAW_LOGS.incrementAndGet()<=6) corpseLog("chunk-texture corpse draw: factor "+factorOfTexture(texture)+(saved==null ? ", entry not stretched (not ready or already stretched)" : ", entry stretched for this call"));
            return saved;
        } catch(ReflectiveOperationException | RuntimeException e) { WolfRuntime.warn("true-form corpse chunk draw",e); return null; }
    }
    /** BodyTexture.render / renderObjectPicker enter: stretch the entry's size and offsets about the
     *  tile anchor; returns the saved values for endDraw, or null when nothing was changed. */
    public static Object[] beginDraw(Object texture) {
        float f=factorOfTexture(texture);
        if(f==1f) return null;
        try {
            logMembers(texture);
            Object entry=Reflect.get(texture,"entry");
            if(entry==null || !Boolean.TRUE.equals(Reflect.get(entry,"ready"))) return null;
            if(ACTIVE.get().containsKey(entry)) return null;
            int w=((Number)Reflect.get(entry,"w")).intValue(), h=((Number)Reflect.get(entry,"h")).intValue();
            float ox=((Number)Reflect.get(entry,"offsetX")).floatValue(), oy=((Number)Reflect.get(entry,"offsetY")).floatValue();
            float before=probeWidth(texture);
            Reflect.set(entry,"w",Math.max(1,Math.round(w*f)));
            Reflect.set(entry,"h",Math.max(1,Math.round(h*f)));
            Reflect.set(entry,"offsetX",ox*f);
            Reflect.set(entry,"offsetY",oy*f);
            // Do the size getters read these fields? If so they must stand down while the entry is stretched;
            // if not, they stretch the answer themselves (probe: the stretched answer before vs after).
            float after=probeWidth(texture);
            boolean derived=Float.isNaN(before) || Float.isNaN(after) || Math.abs(after-before)>Math.abs(before*(f-1f))/2f;
            if(derived) ACTIVE.get().put(entry,Boolean.TRUE);
            if(DRAW_LOGS.incrementAndGet()<=6) corpseLog("stretching picture entry "+w+"x"+h+" (offset "+ox+","+oy+") by "+f
                +"; size getter "+(Float.isNaN(before) ? "not available" : derived ? "reads the entry" : "does not read the entry (it stretches itself)"));
            return new Object[]{entry,w,h,ox,oy};
        } catch(ReflectiveOperationException | RuntimeException e) { WolfRuntime.warn("true-form corpse stretch",e); return null; }
    }
    /** getRenderWidth() as the engine would answer now (NaN when the game has no such method). */
    private static float probeWidth(Object texture) {
        try { return ((Number)Reflect.call(texture,"getRenderWidth")).floatValue(); }
        catch(ReflectiveOperationException | RuntimeException e) { return Float.NaN; }
    }
    public static void endDraw(Object saved) {
        if(!(saved instanceof Object[] a)) return;
        try {
            Reflect.set(a[0],"w",a[1]); Reflect.set(a[0],"h",a[2]);
            Reflect.set(a[0],"offsetX",a[3]); Reflect.set(a[0],"offsetY",a[4]);
        } catch(ReflectiveOperationException | RuntimeException e) { WolfRuntime.warn("true-form corpse stretch restore",e); }
        finally { ACTIVE.get().remove(a[0]); }
    }
    /** True while a draw call on this thread has already stretched this picture's entry. */
    private static boolean alreadyStretched(Object texture) {
        java.util.IdentityHashMap<Object,Boolean> active=ACTIVE.get();
        if(active.isEmpty()) return false;
        try { return active.containsKey(Reflect.get(texture,"entry")); } catch(ReflectiveOperationException | RuntimeException e) { return false; }
    }
    private static final java.util.concurrent.atomic.AtomicInteger GETTER_LOGS=new java.util.concurrent.atomic.AtomicInteger();
    /** getRenderWidth / getRenderHeight exit: callers that read the size directly get the stretched size. */
    public static float stretchSize(Object texture,float value,String what) {
        float f=factorOfTexture(texture);
        if(f==1f || alreadyStretched(texture)) return value;
        if(GETTER_LOGS.incrementAndGet()<=6) corpseLog(what+" "+value+" -> "+(value*f)+" (factor "+f+")");
        return value*f;
    }
    /** getRenderX / getRenderY exit: the corner is anchor minus a distance that grows with the picture. */
    public static float stretchOrigin(Object texture,float anchor,float value,String what) {
        float f=factorOfTexture(texture);
        if(f==1f || alreadyStretched(texture)) return value;
        float stretched=anchor-f*(anchor-value);
        if(GETTER_LOGS.incrementAndGet()<=6) corpseLog(what+"("+anchor+") "+value+" -> "+stretched+" (factor "+f+")");
        return stretched;
    }
    /** For tests: the stretched corner and size follow the same rule the draw uses. */
    static float stretchedCorner(float anchor,float corner,float f) { return anchor-f*(anchor-corner); }
    private static final String DEFAULT_COAT="media/textures/Body/WTAGarou_Wolf_Timber.png";
    private static String safeCoat(String path) {
        return path!=null && path.matches("media/textures/Body/WTAGarou_Wolf(?:_[A-Za-z0-9_-]+)?\\.png") ? path : DEFAULT_COAT;
    }
    public static String coatPath(Object body) throws ReflectiveOperationException {
        Object data=value(Reflect.call(body,"getModData"),"WTAGarou");
        Object saved=value(data,"wolfCoatTexture");
        if(saved instanceof String path &&
                path.matches("media/textures/Body/WTAGarou_Wolf(?:_[A-Za-z0-9_-]+)?\\.png")) return path;
        return "media/textures/Body/WTAGarou_Wolf_Timber.png";
    }
    private static final java.util.concurrent.atomic.AtomicInteger LOGGED=new java.util.concurrent.atomic.AtomicInteger();
    /** Next update (log only, 80 lines): what the savage corpse path decided. */
    static void corpseLog(String line) {
        if(LOGGED.incrementAndGet()<=80) System.out.println("[WTAGarou Java][SavageCorpse] "+line);
    }
    /** All init overloads are woven; only a real dead-body input is eligible. */
    public static void prepare(Object params,Object body) {
        if(body==null || !body.getClass().getName().equals("zombie.iso.objects.IsoDeadBody")) return;
        try {
            if(Boolean.TRUE.equals(Reflect.call(body,"isSkeleton"))) return;
            String coat; float scale=1f;
            if(wolfBorn(body)) coat=coatPath(body);
            else {
                SavageCorpses.Entry e=SavageCorpses.forBody(body,
                    ((Number)Reflect.call(body,"getX")).doubleValue(),
                    ((Number)Reflect.call(body,"getY")).doubleValue(),
                    ((Number)Reflect.call(body,"getZ")).intValue());
                if(e==null) { if(SavageCorpses.hasVariant("Crinos")) corpseLog("dead body at "+Reflect.call(body,"getX")+","+Reflect.call(body,"getY")+" matches no registered savage corpse spot"); return; }
                coat=safeCoat(e.coat); scale=e.scale;
                corpseLog("dead body matched a savage "+e.variant+" corpse (coat "+coat+", scale "+scale+")");
                if("Crinos".equals(e.variant)) { prepareCrinos(params,body,coat,scale); return; }
            }
            Object manager=Class.forName("zombie.core.skinnedmodel.ModelManager").getField("instance").get(null);
            Object model=Reflect.call(manager,"getLoadedModel",String.class,"WTAGarou_Lupus");
            WolfClipLoader.ensure(manager,model);
            if(model==null || !Boolean.TRUE.equals(Reflect.call(model,"isReady"))
                    || !Boolean.TRUE.equals(Reflect.call(Reflect.get(model,"mesh"),"isReady"))) return;
            Map<?,?> clips=(Map<?,?>)Reflect.get(Reflect.get(model,"tag"),"animationClips");
            if(!clips.containsKey("Wolf_dead")) return;
            String path=coat;
            Object texture=Class.forName("zombie.core.textures.Texture").getMethod("getSharedTexture",String.class).invoke(null,path);
            if(texture==null || !Boolean.TRUE.equals(Reflect.call(texture,"isReady"))) return;
            Class<?> human=Class.forName("zombie.core.skinnedmodel.visual.HumanVisual");
            Class<?> base=Class.forName("zombie.core.skinnedmodel.visual.BaseVisual");
            Class<?> owner=Class.forName("zombie.core.skinnedmodel.visual.IHumanVisual");
            Object snapshot=human.getConstructor(owner).newInstance(body);
            Reflect.call(snapshot,"copyFrom",base,Reflect.get(params,"baseVisual"));
            Reflect.call(snapshot,"setForceModel",Class.forName("zombie.core.skinnedmodel.model.Model"),model);
            Reflect.call(snapshot,"setForceModelScript",String.class,"WTAGarou_Lupus");
            Reflect.call(snapshot,"setSkinTextureName",String.class,path.substring("media/textures/Body/".length(),path.length()-4));
            // Null/unknown styles are randomized by HumanVisual getters.
            // Empty is native bald/no-beard, not a request for random hair.
            Reflect.call(snapshot,"setHairModel",String.class,"");
            Reflect.call(snapshot,"setBeardModel",String.class,"");
            Class<?> color=Class.forName("zombie.core.ImmutableColor");
            Reflect.call(snapshot,"setSkinColor",color,color.getField("white").get(null));
            Reflect.call(Reflect.call(snapshot,"getBodyVisuals"),"clear");
            // Preflight every changed field before touching the render request.
            for(String f:new String[]{"baseVisual","animSetName","stateName","trackTime","diedBoneTransforms",
                    "primaryHandItem","secondaryHandItem","itemVisuals","attachedModelNames","grappleable","ragdollFall"})
                Reflect.field(params.getClass(),f);
            Reflect.call(Reflect.get(params,"itemVisuals"),"clear");
            Reflect.call(Reflect.get(params,"attachedModelNames"),"clear");
            SNAPSHOT_SCALE.put(snapshot,scale);
            if(!wolfBorn(body)) DISPLAY_FACTOR.put(snapshot,displayFactor(false,scale));
            Reflect.set(params,"baseVisual",snapshot);
            Reflect.set(params,"animSetName",ANIM_SET);
            Reflect.set(params,"stateName","deadbody");
            Reflect.set(params,"trackTime",wolfBorn(body) ? 0f : variantKeyTime(scale));
            Reflect.set(params,"diedBoneTransforms",null); // never apply a human ragdoll to wolf bones
            Reflect.set(params,"primaryHandItem",null);
            Reflect.set(params,"secondaryHandItem",null);
            Reflect.set(params,"grappleable",null);
            Reflect.set(params,"ragdollFall",false);
        } catch(ReflectiveOperationException | RuntimeException e) { WolfRuntime.warn("true-form corpse snapshot",e); }
    }
    /** Texture name of a Crinos coat's corpse fur (the body fur with the head area filled in,
     *  see tools/build_crinos_corpse_textures.py), or null when the coat has no such PNG. */
    static String crinosBodyName(String coatPath) {
        String file=coatPath.substring("media/textures/Body/".length(),coatPath.length()-4);
        return file.startsWith("WTAGarou_Wolf") ? "WTAGarou_CrinosCorpse"+file.substring("WTAGarou_Wolf".length()) : null;
    }
    /** A dead Berserker: the normal human corpse pose and skeleton, with the coat's
     *  Crinos fur on the body and no clothes, hair or beard. The digitigrade legs,
     *  tail and wolf head are separate sub-models that the corpse atlas does not
     *  draw; the corpse texture furs the human head instead of leaving it transparent. Drawing only, like the wolf corpse. */
    private static void prepareCrinos(Object params,Object body,String coatPath,float scale) throws ReflectiveOperationException {
        String name=crinosBodyName(coatPath);
        if(name==null) { corpseLog("Berserker corpse: no corpse fur sheet for coat "+coatPath); return; }
        Object texture=Class.forName("zombie.core.textures.Texture").getMethod("getSharedTexture",String.class)
                .invoke(null,"media/textures/Body/"+name+".png");
        if(texture==null || !Boolean.TRUE.equals(Reflect.call(texture,"isReady"))) {
            corpseLog("Berserker corpse: fur sheet "+name+" is not loaded yet; this corpse stays human until it is drawn again");
            return;
        }
        Class<?> human=Class.forName("zombie.core.skinnedmodel.visual.HumanVisual");
        Class<?> base=Class.forName("zombie.core.skinnedmodel.visual.BaseVisual");
        Class<?> owner=Class.forName("zombie.core.skinnedmodel.visual.IHumanVisual");
        Object snapshot=human.getConstructor(owner).newInstance(body);
        Reflect.call(snapshot,"copyFrom",base,Reflect.get(params,"baseVisual"));
        Reflect.call(snapshot,"setSkinTextureName",String.class,name);
        Reflect.call(snapshot,"setHairModel",String.class,"");
        Reflect.call(snapshot,"setBeardModel",String.class,"");
        Class<?> color=Class.forName("zombie.core.ImmutableColor");
        Reflect.call(snapshot,"setSkinColor",color,color.getField("white").get(null));
        Reflect.call(Reflect.call(snapshot,"getBodyVisuals"),"clear");
        for(String f:new String[]{"baseVisual","itemVisuals","attachedModelNames"}) Reflect.field(params.getClass(),f);
        Reflect.call(Reflect.get(params,"itemVisuals"),"clear");
        Reflect.call(Reflect.get(params,"attachedModelNames"),"clear");
        Reflect.set(params,"baseVisual",snapshot);
        // Next update: draw the Berserker corpse at its Crinos size (1.65 on the human rig).
        SNAPSHOT_SCALE.put(snapshot,scale);
        DISPLAY_FACTOR.put(snapshot,displayFactor(true,scale));
        CRINOS_SNAPSHOTS.put(snapshot,coatPath);
        corpseLog("Berserker corpse prepared: fur sheet "+name+", scale "+scale);
    }
    /** Snapshot -> coat path of a dressed Berserker corpse. */
    private static final Map<Object,String> CRINOS_SNAPSHOTS=java.util.Collections.synchronizedMap(new java.util.WeakHashMap<>());
    /** Next update: start loading the Berserker corpse sheet and parts at the moment of death. */
    public static void preloadCrinos(String coatPath) {
        try { corpseLog("Berserker died; preloading corpse assets for "+coatPath+": "+CrinosCosmetics.preloadCorpseParts(safeCoat(coatPath))); }
        catch(RuntimeException e) { WolfRuntime.warn("true-form corpse preload",e); }
    }
    /** Native atlas has its own AnimatedModel, separate from DrawChar scaling. */
    public static void size(Object animated) { size(animated,null); }
    /** Next update: animated model -> the snapshot it was last given (weak). The engine rebuilds or
     *  pools the model instance after setModelData and resets its scale from the model script, so
     *  the size set there did not stick. It is re-applied right before the atlas draws. */
    private static final Map<Object,Object> LAST_VISUAL=java.util.Collections.synchronizedMap(new java.util.WeakHashMap<>());
    private static final java.util.concurrent.atomic.AtomicInteger RESCALE_LOGS=new java.util.concurrent.atomic.AtomicInteger();
    /** Size a corpse should be drawn at for this snapshot, or null when it is not one of ours. */
    private static Float targetScale(Object animated,Object visual) throws ReflectiveOperationException {
        if(visual==null) return null;
        Float known=SNAPSHOT_SCALE.get(visual);
        if(known==null) return null; // not one of our prepared snapshots: ordinary models cost one map lookup
        if(CRINOS_SNAPSHOTS.get(visual)!=null) return known;
        if(!ANIM_SET.equals(Reflect.call(animated,"GetAnimSetName"))) return null;
        return WolfRuntime.BODY_SCALE*known;
    }
    /** Re-apply the size just before the atlas draws (AnimatedModel.update exit, renderMain enter). */
    public static void resize(Object animated) {
        try {
            Object visual=LAST_VISUAL.get(animated);
            if(visual==null) return;
            Float target=targetScale(animated,visual);
            if(target==null) return;
            Object instance=Reflect.get(animated,"modelInstance");
            if(instance==null) { if(RESCALE_LOGS.incrementAndGet()<=12) corpseLog("corpse model has no instance yet; wanted scale "+target); return; }
            Object now=Reflect.get(instance,"scale");
            if(now instanceof Float f && Math.abs(f-target)<1e-4f) return;
            Reflect.set(instance,"scale",target);
            if(RESCALE_LOGS.incrementAndGet()<=12) corpseLog("corpse size was reset by the engine ("+now+"); set back to "+target);
        } catch(ReflectiveOperationException | RuntimeException e) { WolfRuntime.warn("true-form corpse resize",e); }
    }
    public static void size(Object animated,Object visual) {
        try {
            if(animated!=null) { if(visual!=null) LAST_VISUAL.put(animated,visual); else LAST_VISUAL.remove(animated); }
            String crinosCoat=visual==null ? null : CRINOS_SNAPSHOTS.get(visual);
            Float crinos=crinosCoat!=null ? SNAPSHOT_SCALE.get(visual) : null;
            if(crinos!=null) {
                Object instance=Reflect.get(animated,"modelInstance");
                if(instance!=null) Reflect.set(instance,"scale",crinos);
                String mounted=CrinosCosmetics.mountOnCorpse(animated,crinosCoat);
                if(!"already mounted".equals(mounted)) corpseLog("Berserker corpse drawn at scale "+crinos+"; mounted: "+mounted);
                return;
            }
            if(!ANIM_SET.equals(Reflect.call(animated,"GetAnimSetName"))) return;
            Object instance=Reflect.get(animated,"modelInstance");
            Float known=visual==null ? null : SNAPSHOT_SCALE.get(visual);
            if(instance!=null) Reflect.set(instance,"scale",WolfRuntime.BODY_SCALE*(known==null ? 1f : known));
            WolfRuntime.enforceRig(Reflect.call(animated,"getAnimationPlayer"));
        } catch(ReflectiveOperationException | RuntimeException e) { WolfRuntime.warn("true-form corpse size",e); }
    }
}
