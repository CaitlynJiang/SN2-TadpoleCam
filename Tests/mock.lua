-- Run from the source package with lua Tests/mock.lua. Does not load the game.
package.path="TadpoleCam/Scripts/?.lua;"..package.path
local cmds,logLines,jobs,threads={},{},{},{}
local failAt,loadMap,world,pcm,pc,tree,panel,boats
local objects,requests,releaseCount,actorCount,aliveTargets,aliveActors=0,0,0,0,0,0
local lastCam,lastTarget,lastRoot,lastCap
local desks,hot={},{}
Key={M="M",N="N"}
ModifierKey={CONTROL="Ctrl"}
function RegisterKeyBind(k,mods,f)
    assert(not hot[k] and mods[1]=="Ctrl")
    hot[k]=f
end
local function obj(t)
    t=t or {};objects=objects+1;t.id=objects
    function t:GetAddress() return self.id end
    function t:GetFullName() return (self.kind or "Obj").." /Game/Tests."..self.id end
    function t:IsValid() return not self.dead end
    function t:IsA(n) return self.kind and n:match("[^.]+$")==self.kind end
    return t
end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function makeBoat(w)
    local b=obj({kind="SN2Tadpole",world=w or world,p=vec(100,200,300),
        r={Pitch=0,Yaw=0,Roll=0},f=vec(1,0,0),u=vec(0,0,1),
        CameraSocketName="ik_camera",Mesh={DoesSocketExist=function(_,n) return n=="ik_camera" end}})
    function b:GetWorld() return self.world end
    function b:IsActorBeingDestroyed() return self.dying or false end
    function b:K2_GetActorLocation() return self.p end
    function b:K2_GetActorRotation() return self.r end
    function b:GetActorForwardVector() return self.f end
    function b:GetActorUpVector() return self.u end
    function b:IsPiloted() return self.pilot~=nil end
    function b:GetPilot() return self.pilot end
    return b
end
local function ui(kind)
    local w=obj({kind=kind,children={},Font={},Brush={}})
    function w:GetParent() return self.parent end
    function w:SetVisibility(v) self.vis=v end
    function w:SetRenderOpacity(value) self.opacity=value end
    function w:RemoveFromParent()
        if self.parent then self.parent.children[self.id]=nil end
        self.parent=nil
    end
    function w:SetText(txt) self.text=txt end
    function w:SetColorAndOpacity(c) self.tint=c end
    function w:SetBrushTintColor(c)
        assert(self.kind=="Image" and c.ColorUseRule==0 and c.SpecifiedColor.A==1)
        self.brushTint=c.SpecifiedColor
    end
    function w:SetBrushResourceObject(rt)
        if failAt~="image" then self.Brush.ResourceObject=rt end
    end
    function w:AddChildToCanvas(child)
        local slot=obj();child.slot=slot
        for _,k in ipairs({"Anchors","Position","Alignment","Size","ZOrder"}) do
            slot["Set"..k]=function(self,v)
                if failAt=="slot" and child==lastRoot then error("simulated slot failure") end
                self[k]=v
            end
        end
        if self==panel then lastRoot=child end
        self.children[child.id]=child
        child.parent=self
        return slot
    end
    return w
end
local render=obj({reads=0})
function render:ReadRenderTargetPixel(p,rt,x,y)
    assert(p==pc and rt==lastTarget and x==256 and y==144)
    self.reads=self.reads+1
    return {R=7,G=19,B=88,A=255}
end
function render:CreateRenderTarget2D(p,w,h,fmt,clear,mips,uav)
    assert(p==pc and w==512 and h==288 and clear.A==1 and not mips and not uav)
    if failAt=="allocate" then return end
    aliveTargets=aliveTargets+1
    lastTarget=obj({fmt=fmt})
    return lastTarget
end
function render:ReleaseRenderTarget2D(rt)
    assert(not rt.done);rt.done=true;releaseCount=releaseCount+1;aliveTargets=aliveTargets-1
end
local layout=obj()
function layout:GetViewportSize() return {X=1440,Y=810} end
function layout:GetViewportScale() return 1 end
local cdo=obj({bReplicates=false})
local cameraItem=obj()
local pings={}
local system=obj({ActivePings={}})
function system.ActivePings:ForEach(fn)
    for i,p in ipairs(pings) do fn(i,{get=function() return p end}) end
end
local pingLib=obj({GetPingSystemComponent=function(_,w) assert(w==world);return system end})
local clock=obj({night=false,queries=0})
local gameplay=obj({seconds=42.125,calls=0})
function gameplay:GetRealTimeSeconds(context)
    assert(context==pc)
    self.calls=self.calls+1
    if self.unavailable then error("Missing real-time binding") end
    return self.seconds
end
function clock:IsNight(context)
    assert(context==pc)
    self.queries=self.queries+1
    if self.unavailable then error("No clock") end
    return self.night
end
function FName(value) return value end
function StaticFindObject(path)
    if path=="/Script/Engine.Default__GameplayStatics" then return gameplay end
    if path=="/Script/UWETimeOfDay.Default__UWETimeOfDayStatics" then return clock end
    if path=="/Script/UWEPingSystem.Default__UWEPingSystemStatics" then return pingLib end
    if path=="/TadpoleLink/DA_TC_Camera_Item.DA_TC_Camera_Item" then return cameraItem end
    if path=="/Script/Engine.Default__KismetRenderingLibrary" then return render end
    if path=="/Script/UMG.Default__WidgetLayoutLibrary" then return layout end
    if path=="/Script/Engine.Default__SceneCapture2D" then return cdo end
    return obj({name=path:match("[^.]+$")})
end
function StaticConstructObject(cls,outer)
    assert(outer==tree or outer==tree.hud)
    return ui(cls.name)
end
local function makeWorld()
    world=obj({kind="World"})
    pc=obj({world=world,pawn=obj({GetDistanceTo=function() return 1450 end})})
    function pc:IsLocalPlayerController() return true end
    function pc:GetWorld() return self.world end
    function pc:K2_GetPawn() return self.pawn end
    pcm=obj({IsLocalPlayerController=function() return false end})
    tree=obj();panel=ui("CanvasPanel");tree.RootWidget=panel
    tree.hud=obj({WidgetTree=tree,IsVisible=function() return failAt~="hud" end,
        GetOwningPlayer=function() return pc end})
    function world:SpawnActor(cls,at,r)
        assert(cls.name=="SceneCapture2D" and not cdo.bReplicates)
        if failAt=="spawn" then return end
        local cam=obj({world=self,at=at,rot=r,bReplicates=false})
        local cap=obj({bCaptureEveryFrame=true,bCaptureOnMovement=true,
            PostProcessBlendWeight=1,
            PostProcessSettings={DynamicGlobalIlluminationMethod=0,AutoExposureBias=0,FilmGrainIntensity=0.3}})
        if failAt=="history" then
            setmetatable(cap,{__newindex=function(t,k,v)
                if k=="bAlwaysPersistRenderingState" then error("simulated unavailable history") end
                rawset(t,k,v)
            end})
        elseif failAt=="override" then
            -- Mimic a build where writes to the nested settings don't stick.
            cap.PostProcessSettings=setmetatable({},{__newindex=function() end})
        end
        function cam:GetWorld() return self.world end
        function cam:IsActorBeingDestroyed() return self.dead or false end
        function cam:K2_SetActorLocationAndRotation(p,rotation,sweep,hit,tp)
            assert(not sweep and tp and type(hit)=="table")
            if failAt=="move" then return false end
            self.at=p;self.rot=rotation;return true
        end
        function cam:K2_DestroyActor()
            assert(not self.dead); self.dead=true;aliveActors=aliveActors-1
        end
        function cap:HideActorComponents(b,child) self.hidden=b end
        function cap:CaptureScene()
            assert(not cam.dead and not self.bCaptureEveryFrame and not self.bCaptureOnMovement)
            assert(self.TextureTarget==lastTarget and not self.TextureTarget.done)
            if failAt=="capture" then error("simulated capture error") end
            requests=requests+1
        end
        if failAt~="component" then cam.CaptureComponent2D=cap end
        actorCount=actorCount+1;aliveActors=aliveActors+1;lastCam=cam;lastCap=cap
        return cam
    end
end
package.preload.UEHelpers=function() return {GetPlayerController=function() return pcm end} end
function FindAllOf(c)
    if c=="BP_TC_Monitor_C" then return desks end
    if c=="PlayerController" then return {pcm,pc} end
    if c=="WBP_HUDScreen_C" then return {tree.hud} end
    if c=="BP_Tadpole_C" or c=="SN2Tadpole" then return boats end
    error("unexpected lookup "..c)
end
function RegisterConsoleCommandHandler(k,f) assert(not cmds[k]);cmds[k]=f end
function RegisterLoadMapPreHook(f) loadMap=f end
function FText(v) return v end
local lastDelay
function ExecuteWithDelay(ms,f)
    assert(ms==500 or (ms>=50 and ms<=250 and ms%1==0))
    lastDelay=ms
    jobs[#jobs+1]=f
end
function ExecuteInGameThread(f) threads[#threads+1]=f end
local function post() local q=jobs;jobs={};for _,f in ipairs(q) do f() end end
local function flush() local q=threads;threads={};for _,f in ipairs(q) do f() end end
local function tick() post();flush() end
local function run(k,...)
    logLines={}
    local ar={Log=function(_,s) logLines[#logLines+1]=s end}
    assert(cmds[k](k,{...},ar)==true)
    return table.concat(logLines,"\n")
end
local function noLeaks()
    assert(aliveActors==0 and aliveTargets==0 and next(panel.children)==nil)
    local prev=requests;tick();tick();assert(requests==prev and #jobs==0 and #threads==0)
end
makeWorld();boats={}
dofile("TadpoleCam/Scripts/main.lua")
assert(actorCount==0 and #jobs==0)
assert(run("tc_on"):find("No local"));noLeaks()
local a,b=makeBoat(),makeBoat()
local cdoBoat=makeBoat()
function cdoBoat:GetFullName() return "BP_Tadpole_C /Game/Default__BP_Tadpole_C" end
boats={cdoBoat,makeBoat(obj()),a}
assert(run("tc_mount"):find("socket=yes"));assert(actorCount==0)
assert(run("tc_on"):find("live"));assert(requests==1 and lastRoot.vis==3)
assert(lastCam.at.X==370 and lastCam.at.Y==200 and lastCam.at.Z==335)
assert(lastCap.hidden==a and lastCap.CaptureSource==2 and lastTarget.fmt==2)
assert(lastCap.bAlwaysPersistRenderingState and run("tc_status"):find("light=1 ev=auto"))
assert(not lastCap.PostProcessSettings.bOverride_DynamicGlobalIlluminationMethod)
a.p=vec(0,100,0);a.f=vec(0,1,0);a.r.Yaw=90;a.pilot=pc.pawn
tick();assert(lastCam.at.Y==370 and lastCam.rot.Yaw==90)
assert(run("tc_status"):find("pilot=occupied"))
assert(render.reads==0 and run("tc_pixel"):find("7,19,88,255",1,true))
assert(run("tc_offset","-1","0"):find("whole cm"))
assert(run("tc_offset","100","0"):find("offset"));tick();assert(lastCam.at.Y==200)
post();run("tc_off");flush();noLeaks();assert(lastRoot.vis==1)
-- Changing order or dropping a boat must not silently retarget an old list index.
run("tc_clear");boats={a,b}
assert(run("tc_on"):find("Multiple"))
assert(run("tc_list"):find("client: 2"))
boats={b,a}
assert(run("tc_on","1"):find("live"))
local first=lastCap.hidden
boats=first==a and {b} or {a}
assert(run("tc_on","1"):find("Signal lost"))
first.dying=true;tick();noLeaks()
assert(run("tc_on"):find("Signal lost"));run("tc_clear")
assert(run("tc_still"):find("one capture"))
local n=requests;tick();tick();assert(requests==n)
assert(run("tc_raw"):find("raw"));assert(lastCap.CaptureSource==1 and lastTarget.fmt==6)
tick();assert(requests==n+2 and #jobs==1)
loadMap();noLeaks()
for i=1,10 do assert(run("tc_on"):find("live"));tick();run("tc_off");noLeaks() end
for _,case in ipairs({"hud","allocate","spawn","component","image","slot","capture"}) do
    failAt=case;assert(run("tc_on"):find("Failed at"),case);noLeaks()
end
failAt=nil;assert(run("tc_on"):find("live"));failAt="move";tick();noLeaks()
failAt=nil;cdo.bReplicates=true;assert(run("tc_on"):find("replicated"));noLeaks()
cdo.bReplicates=false
tree.RootWidget=nil;tree.hud.WBP_Compass=ui("Compass");tree.hud.WBP_Compass.parent=panel
assert(run("tc_on"):find("live"));lastRoot:RemoveFromParent();tick();noLeaks()
assert(run("tc_on"):find("live"));pc.world=obj();tick();noLeaks()
assert(run("tc_status"):find("OFF"))
assert(run("tc_pixel"):find("Open a feed") and render.reads==1)
-- Lighting is entirely local. Direct changes preserve the original boat even
-- when the player refreshes a list whose index 1 belongs to a different boat.
makeWorld();run("tc_clear");local near,far=makeBoat(),makeBoat()
boats={far}
assert(run("tc_list"):find("client: 1"))
assert(run("tc_on","1"):find("light=1 ev=auto"))
boats={near,far};run("tc_list")
local previous=lastCam
post()
assert(run("tc_light","2"):find("light=2 ev=auto"))
assert(previous.dead and lastCap.hidden==far and lastCap.bAlwaysPersistRenderingState)
assert(lastCap.PostProcessSettings.bOverride_DynamicGlobalIlluminationMethod)
assert(lastCap.PostProcessSettings.DynamicGlobalIlluminationMethod==1)
assert(lastCap.PostProcessBlendWeight==1 and lastTarget.fmt==2 and lastCap.CaptureSource==2)
local current=requests;flush();assert(requests==current)
assert(run("tc_ev","1.5"):find("ev=+1.5",1,true))
assert(lastCap.PostProcessSettings.bOverride_AutoExposureBias and lastCap.PostProcessSettings.AutoExposureBias==1.5)
previous=lastCam
assert(run("tc_ev","1.5"):find("unchanged"))
for _,bad in ipairs({"-4","3.1","nan","?"}) do assert(run("tc_ev",bad):find("Error")) end
for _,bad in ipairs({"-1","3","1.5","abc"}) do assert(run("tc_light",bad):find("Error")) end
assert(lastCam==previous and not previous.dead)
assert(run("tc_ev","auto"):find("ev=auto"))
assert(not lastCap.PostProcessSettings.bOverride_AutoExposureBias)
assert(run("tc_ev","-0.5"):find("ev=-0.5",1,true))
assert(run("tc_light","0"):find("light=0 ev=auto"))
assert(not lastCap.bAlwaysPersistRenderingState and not lastCap.PostProcessSettings.bOverride_AutoExposureBias)
assert(not lastCap.PostProcessSettings.bOverride_DynamicGlobalIlluminationMethod and lastCap.hidden==far)
assert(run("tc_ev","1"):find("Select tc_light"))
run("tc_off");noLeaks()
assert(run("tc_light","1"):find("next tc_on"))
assert(run("tc_ev","2"):find("next tc_on"))
assert(run("tc_still"):find("ev=+2.0",1,true))
assert(lastCap.hidden==far and run("tc_light","2"):find("one capture"))
current=requests;tick();tick();assert(requests==current)
assert(run("tc_raw"):find("bypass") and lastTarget.fmt==6 and lastCap.CaptureSource==1)
assert(not lastCap.bAlwaysPersistRenderingState and run("tc_ev","0"):find("Select tc_light"))
assert(run("tc_light","1"):find("live"))
for i=1,12 do
    run("tc_light",tostring(i%3));tick()
    assert(aliveActors==1 and aliveTargets==1 and #jobs==1 and lastCap.hidden==far)
end
for _,what in ipairs({"history","override"}) do
    failAt=what
    assert(run("tc_light","2"):find("restored L0"))
    assert(run("tc_status"):find("light=0 ev=auto") and not lastCap.bAlwaysPersistRenderingState)
    assert(aliveActors==1 and aliveTargets==1 and not lastCam.dead)
    tick();assert(#jobs==1)
end
failAt=nil
assert(run("tc_light","1"):find("live"))
far.dying=true;assert(run("tc_light","2"):find("Tadpole no longer available"))
noLeaks();assert(render.reads==1)
print("PASS | light 0/1/2, EV, raw/still, 12 profile switches, guarded fallback and no retarget")
print(("PASS | %d capture requests, %d camera spawns, %d RT releases, no outstanding jobs or objects"):format(requests,actorCount,releaseCount))

-- Monitor, menu and inventory tests. All callbacks are deferred as in UE4SS.
makeWorld();run("tc_clear")
local function press(k) hot[k or "M"]();flush() end
local function advance(n) for i=1,n do tick() end end
local function contains(v)
    local source=lastRoot
    if not lastRoot:GetParent() then source=desks[1].TCDisplay.widget end
    for _,w in pairs(source.children) do
        if w.vis==3 and w.text and w.text:find(v,1,true) then return true end
    end
    return false
end
local function display(legacy)
    local w=ui("UserWidget")
    w.TCStandby=ui("Image")
    for _,n in ipairs({"TCHeading","TCHint","TCFeed","TCRow1","TCRow2","TCRow3","TCRow4","TCRow5"}) do
        w[n]=ui(n=="TCFeed" and "Image" or "TextBlock")
        w[n].vis=1
        w:AddChildToCanvas(w[n])
    end
    if not legacy then
        for _,name in ipairs({"TCLens","TCRec","TCRecordingLight"}) do
            local image=ui("Image")
            image.vis=1
            image.Brush.ResourceObject=name
            w[name]=image
            w:AddChildToCanvas(image)
        end
    end
    local c=obj({widget=w,updates=0,visible=false,ticking=false,redraw=0.1})
    function c:GetRedrawTime() return self.redraw end
    function c:SetRedrawTime(value) if not self.reject then self.redraw=value end end
    function c:GetWidget() return self.widget end
    function c:SetVisibility(value,children) assert(children==false);self.visible=value end
    function c:SetComponentTickEnabled(value) self.ticking=value end
    function c:RequestRenderUpdate()
        assert(self.visible)
        if w.TCRecordingLight then
            assert(w.TCLens.vis==w.TCFeed.vis and w.TCRec.vis==w.TCFeed.vis)
            assert(w.TCRecordingLight.vis==w.TCFeed.vis)
            self.drawnOpacity=w.TCRecordingLight.opacity
        end
        self.ticking=true
        self.updates=self.updates+1
    end
    return c
end
local function desk(w,kind)
    local d=obj({kind=kind or "BP_TC_Monitor_C",world=w or world,cm=150})
    function d:GetWorld() return self.world end
    function d:IsActorBeingDestroyed() return self.dying end
    function d:GetActorEnableCollision() return not self.preview end
    d.TCDisplay=display()
    return d
end
function pc.pawn:GetDistanceTo(other) return other.cm or 9000 end
local function ship(cm)
    local b=makeBoat()
    b.UWEAbilitySystemComponent=obj()
    function b.UWEAbilitySystemComponent:GetGameplayTagCount(tag)
        assert(tag.TagName=="Vehicle.Tadpole.Docked")
        if b.noTag then error("Tag unavailable") end
        return b.docked and 1 or 0
    end
    local inv=obj()
    function inv:HasAnyOfItemType(it)
        assert(it==cameraItem)
        if not self.countOnly then return self.equipped==true end
    end
    function inv:GetItemCountByType(it)
        assert(it==cameraItem)
        return self.equipped and 1 or 0
    end
    b.UpgradeInventoryComponent=inv
    b.cm=cm
    return b
end
local d,ordinary,wrongWorld=desk(),desk(world,"BP_Desk_C"),desk(obj())
assert(run("tc_ui"):find("ui=0.06 rec=0.025",1,true))
assert(run("tc_ui","auto","0.1"):find("Error"))
assert(run("tc_ui","0"):find("Error"))
assert(run("tc_ui","0.4","bad"):find("Error"))
assert(run("tc_ui","0.4","1.1"):find("Error"))
assert(#jobs==0 and d.TCDisplay.updates==0)
local function standby(desk)
    assert(not desk.TCDisplay.visible and not desk.TCDisplay.ticking)
    assert(desk.TCDisplay.redraw==0.1)
    local widget=desk.TCDisplay.widget
    for _,w in pairs(widget.children) do assert(w.vis==1) end
    assert(not widget.TCFeed.Brush.ResourceObject)
    if widget.TCRecordingLight then
        assert(widget.TCLens.Brush.ResourceObject=="TCLens")
        assert(widget.TCRec.Brush.ResourceObject=="TCRec")
        assert(widget.TCRecordingLight.Brush.ResourceObject=="TCRecordingLight")
    end
end
local one,two,other=ship(15250),ship(62210),ship(800)
one.UpgradeInventoryComponent.equipped=true
two.UpgradeInventoryComponent.equipped=true
two.UpgradeInventoryComponent.countOnly=true
other.UpgradeInventoryComponent.otherVanillaItem=true
boats={one,two,other}
desks={ordinary,wrongWorld}
press("N");noLeaks()
press();assert(contains("Stand beside") and aliveActors==0);advance(6);noLeaks()
desks={d}
d.preview=true;press();assert(contains("Stand beside"));d.preview=false
d.cm=330;press();assert(contains("Stand beside"));d.cm=190
failAt="hud" -- Normal use must work even while the HUD is unavailable.
cameraItem.dead=true;press();assert(contains("item unavailable"));cameraItem.dead=nil
boats={other};press();assert(contains("No equipped"));advance(6);noLeaks()
boats={one,two,other};press()
assert(contains("1 OF 2") and contains("153 m") and contains("622 m") and aliveActors==0)
do
    local w=d.TCDisplay.widget
    assert(w.TCStandby.brushTint.R==0.06 and w.TCRow1.tint.SpecifiedColor.B==0.06)
    run("tc_ui","0.12","0.04")
    assert(w.TCHeading.tint.SpecifiedColor.R==0.12 and w.TCRow2.tint.SpecifiedColor.A==1)
    assert(w.TCRec.brushTint.R==0.04 and w.TCRec.vis==1)
    assert(not w.TCFeed.brushTint and not w.TCFeed.tint)
end
local ordered={one,two}
table.sort(ordered,function(x,y) return tostring(x.id).."/"..x:GetFullName()<tostring(y.id).."/"..y:GetFullName() end)
press("N");assert(contains("2 OF 2"))
boats={ordered[1],other}
press();assert(contains("no longer available") and aliveActors==0)
boats={one,two,other}
press();press("N");press()
assert(contains("placeholder text") and d.TCDisplay.widget.TCFeed.vis==1)
assert(d.TCDisplay.widget.TCRecordingLight.vis==1 and gameplay.calls==0)
tick()
assert(lastCap.hidden==ordered[2] and aliveActors==1 and contains("Ctrl+M"))
assert(next(panel.children)==nil and d.TCDisplay.widget.TCFeed.Brush.ResourceObject==lastTarget)
assert(d.TCDisplay.widget.TCFeed.vis==3 and d.TCDisplay.updates>0)
assert(d.TCDisplay.drawnOpacity==1)
do
    local w=d.TCDisplay.widget
    local count,actors,prev,reads=requests,actorCount,lastTarget,render.reads
    local updates=d.TCDisplay.updates
    assert(w.TCRec.brushTint.G==0.04 and w.TCLens.brushTint.G==0.12)
    assert(run("tc_ui","1"):find("ui=1 rec=1",1,true))
    assert(w.TCStandby.brushTint.B==1 and w.TCHeading.tint.SpecifiedColor.G==1)
    assert(w.TCRec.brushTint.G==1 and w.TCRecordingLight.brushTint.G==1)
    run("tc_ui","auto")
    assert(d.TCDisplay.updates==updates+2 and d.TCDisplay.drawnOpacity==1)
    assert(w.TCHint.tint.SpecifiedColor.R==0.06 and w.TCRec.brushTint.R==0.025)
    assert(w.TCRecordingLight.opacity==1 and w.TCRec.opacity==nil)
    assert(requests==count and actorCount==actors and render.reads==reads)
    assert(w.TCFeed.Brush.ResourceObject==prev and not w.TCFeed.brushTint and not w.TCFeed.tint)
    assert(w.TCRec.Brush.ResourceObject=="TCRec" and w.TCRec.vis==3)
    print("PASS | independent UI and REC, original tint, menu and live updates without capture, unchanged feed")
end
local start=gameplay.seconds
local samples={{0.45,1},{0.50,0.5},{0.55,0},{1,0},{2,0},{2.9,0},{2.95,0.5},{3,1},{3.5,0.5},{5,0},{6.2,1}}
for _,sample in ipairs(samples) do
    gameplay.seconds=start+sample[1]
    tick()
    local w=d.TCDisplay.widget
    assert(math.abs(d.TCDisplay.drawnOpacity-sample[2])<0.00001)
    assert(w.TCLens.vis==3 and w.TCRec.vis==3 and w.TCRecordingLight.vis==3)
    assert(not w.TCLens.opacity and not w.TCRec.opacity and w.TCFeed.Brush.ResourceObject==lastTarget)
end
assert(gameplay.calls==1+#samples and aliveActors==1 and #jobs==1)
local second=desk()
second.cm=105
desks={d,second}
press("N");assert(aliveActors==0 and contains("1 OF 2"))
assert(d.TCDisplay.widget.TCLens.vis==1 and d.TCDisplay.widget.TCRecordingLight.vis==1)
standby(second)
desks={d}
gameplay.seconds=start+7.75
press();tick();assert(lastCap.hidden==ordered[1])
assert(d.TCDisplay.drawnOpacity==1)
ordered[1].cm=73700
advance(5);assert(contains("737 m") and aliveActors==1)
ordered[1].UpgradeInventoryComponent.equipped=false
advance(5);assert(contains("removed") and contains("737 m") and aliveActors==0)
advance(6);noLeaks()
press();press();tick();assert(lastCap.hidden==ordered[2] and aliveActors==1)
d.cm=460;advance(5);standby(d);noLeaks()
d.cm=140;press();press();d.dying=true;advance(5);assert(aliveActors==0);advance(6);noLeaks()
d.dying=false;press();advance(40);noLeaks()
press();press();press();noLeaks()
press();loadMap();noLeaks()
press();press();loadMap();noLeaks()
standby(d)
local old=d.TCDisplay
press();d.TCDisplay=display(true);press();noLeaks();standby(d)
press();press();advance(2)
assert(aliveActors==1 and d.TCDisplay.widget.TCFeed.Brush.ResourceObject==lastTarget)
d.TCDisplay=old;tick();noLeaks();standby(d)
gameplay.unavailable=true
press();press();tick();tick()
assert(aliveActors==1 and d.TCDisplay.drawnOpacity==1 and d.TCDisplay.widget.TCFeed.vis==3)
gameplay.unavailable=false
press();noLeaks();standby(d)
print("PASS | live-only CameraFX, three-second real-time blink, image brushes, clock fallback and legacy display")
for _,fault in ipairs({"image","capture","allocate","component"}) do
    failAt=fault;press();press();advance(8);noLeaks();standby(d)
end
failAt=nil
ordered[2].pilot=obj({PlayerState=obj({GetPlayerName=function() return "TestPilot" end})})
press();press();advance(2);assert(contains("TestPilot"))
ordered[2].dying=true;tick();assert(contains("disconnected"));advance(6);noLeaks();standby(d)
ordered[2].dying=false
press();press()
local before=requests
ordered[2].UpgradeInventoryComponent.equipped=false
tick();assert(requests==before and aliveActors==0 and contains("removed"))
advance(6);standby(d);noLeaks()
ordered[2].UpgradeInventoryComponent.equipped=true
local function guid(n) return {A=n,B=0,C=-2,D=3} end
local function text(v) return {ToString=function() return v end} end
local a,b=ordered[1],ordered[2]
a.UpgradeInventoryComponent.equipped=true
a.PingID=guid(11)
b.PingID=guid(22)
pings={{UniqueID=guid(22),OriginalName=text("Tadpole"),DisplayName=text("Kelp")},
    {UniqueID=guid(11),OriginalName=text("Tadpole"),DisplayName=text("\u{6d77}\u{661f}")}}
b.docked=true
press()
assert(d.TCDisplay.visible and contains("1 OF 1") and contains("\u{6d77}\u{661f}") and not contains("Kelp"))
press();tick();assert(lastCap.hidden==a and contains("\u{6d77}\u{661f}"))
a.docked=true
advance(5);assert(aliveActors==0 and contains("disconnected"));advance(6);standby(d);noLeaks()
press();assert(not contains("Install a Tadpole Camera") and not contains("1 OF"))
advance(6);standby(d);noLeaks()
a.docked=false;b.docked=false
press();press("N");assert(contains("2 OF 2"))
a.docked=true;tick();assert(contains("1 OF 1") and contains("Kelp"))
b.docked=true;tick();assert(contains("no longer available"))
advance(6);standby(d);noLeaks()
a.docked=false;b.docked=false
press();assert(contains("1 OF 2"))
a.docked=true
press();assert(contains("no longer available") and aliveActors==0);advance(6);standby(d);noLeaks()
press();assert(contains("1 OF 1") and contains("Kelp"))
press();b.docked=true;before=requests;tick();assert(requests==before and aliveActors==0)
advance(6);standby(d);noLeaks()
b.docked=false;b.noTag=true;b.PingID=nil
pings[1].TrackingActor=b;pings[1].bShouldSave=true
press();assert(contains("Kelp"));advance(40);standby(d);noLeaks()
pings[3]={TrackingActor=b,bShouldSave=true,DisplayName=text("Wrong")}
press();assert(not contains("Wrong") and not contains("Kelp") and contains("TADPOLE 02"))
advance(40);standby(d);noLeaks()
b.PingID=guid(22);pings[1].DisplayName=text("Tadpole")
press();assert(contains("TADPOLE 02"));advance(40);standby(d);noLeaks()
system.dead=true
press();assert(contains("TADPOLE 02"));advance(40);standby(d);noLeaks()
print("PASS | dock filter, revalidation, docking mid-feed, name match, ambiguous signal, unknown client state, screen power")
-- Tuning a live monitor must not reset the view state, capture an extra
-- frame, leak display settings to another viewer, or create extra timers.
assert(clock.queries==0)
assert(run("tc_help"):find("tc_night_ev"))
assert(run("tc_interval"):find("interval=100ms"))
for cmd,values in pairs({tc_interval={"49","251","67.1","nan"},tc_grain={"-0.1","1.1","?"},tc_night_ev={"-4","4","?"}}) do
    for _,v in ipairs(values) do assert(run(cmd,v):find("Error")) end
end
assert(run("tc_interval","67"):find("interval=67ms"))
assert(run("tc_grain","0"):find("grain=0"))
assert(run("tc_night_ev","0.5"):find("night_ev=+0.5",1,true))
assert(#jobs==0 and clock.queries==0)
press();press();tick()
local display=d.TCDisplay
local camera,target,pp=lastCam,lastTarget,lastCap.PostProcessSettings
assert(display.redraw==0.067 and lastDelay==67 and #jobs==1)
assert(pp.FilmGrainIntensity==0 and pp.bOverride_FilmGrainIntensity)
assert(not pp.bOverride_AutoExposureBias and run("tc_status"):find("(day)",1,true))
before=requests
assert(run("tc_grain","0.15"):find("grain=0.15",1,true) and pp.FilmGrainIntensity==0.15)
assert(run("tc_interval","50"):find("interval=50ms") and display.redraw==0.05)
assert(requests==before and lastCam==camera and lastTarget==target and #jobs==1)
clock.night=true
local queries=clock.queries
advance(10)
assert(clock.queries==queries+1 and lastDelay==50 and requests==before+10)
assert(pp.bOverride_AutoExposureBias and pp.AutoExposureBias==0.5)
assert(run("tc_night_ev","-0.3"):find("(night)",1,true) and pp.AutoExposureBias==-0.3)
clock.unavailable=true;advance(10)
assert(not pp.bOverride_AutoExposureBias and run("tc_status"):find("clock unavailable"))
clock.unavailable=false;advance(10)
assert(pp.bOverride_AutoExposureBias and pp.AutoExposureBias==-0.3)
clock.night=false;advance(10);assert(not pp.bOverride_AutoExposureBias)
display.reject=true
assert(run("tc_interval","67"):find("Error") and run("tc_status"):find("interval=50ms"))
display.reject=false
assert(run("tc_grain","auto"):find("grain=auto") and not pp.bOverride_FilmGrainIntensity)
assert(run("tc_interval","auto"):find("interval=100ms") and display.redraw==0.1)
assert(lastCam==camera and lastTarget==target and #jobs==1)
run("tc_interval","250");press();standby(d);noLeaks()
run("tc_ev","-0.7");clock.night=true
press();press();tick()
pp=lastCap.PostProcessSettings
assert(lastDelay==250 and pp.AutoExposureBias==-0.3 and display.redraw==0.25)
clock.night=false;advance(2)
assert(pp.bOverride_AutoExposureBias and pp.AutoExposureBias==-0.7)
clock.night=true;advance(2);assert(pp.AutoExposureBias==-0.3)
run("tc_night_ev","auto");assert(pp.AutoExposureBias==-0.7)
queries=clock.queries;advance(6);assert(clock.queries==queries)
press();standby(d);noLeaks()
run("tc_interval","auto");run("tc_ev","auto")
run("tc_grain","0.2");run("tc_night_ev","0.8")
assert(run("tc_raw"):find("bypass"))
assert(not lastCap.PostProcessSettings.bOverride_FilmGrainIntensity)
assert(not lastCap.PostProcessSettings.bOverride_AutoExposureBias)
assert(run("tc_grain","0"):find("Select tc_light"))
assert(run("tc_light","0"):find("light=0"))
assert(not lastCap.PostProcessSettings.bOverride_FilmGrainIntensity and clock.queries==queries)
assert(run("tc_light","1"):find("light=1"))
assert(lastCap.PostProcessSettings.FilmGrainIntensity==0.2 and lastCap.PostProcessSettings.AutoExposureBias==0.8)
assert(run("tc_still"):find("one capture"))
before=requests
run("tc_night_ev","auto");run("tc_grain","auto");tick();tick()
assert(requests==before and #jobs==1)
run("tc_off");noLeaks()
assert(render.reads==1 and second.TCDisplay.redraw==0.1)
print("PASS | in-place interval, screen redraw restore, grain, night/day/unknown, EV priority, limits and single timer")
desks={};failAt="slot";press();failAt=nil;noLeaks()
print("PASS | world widget without HUD, stale widget, pilot, rebind, fault cleanup and disconnect")
print("PASS | dedicated desk, previews, upgrade filter, stale selection, switching, >500m, module removal, distance, teardown")
