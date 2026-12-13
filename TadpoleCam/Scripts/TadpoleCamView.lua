-- The only objects created here are transient UMG widgets and a local,
-- non-replicated SceneCapture2D. No modification of the boat or its camera.
local M={}
local function valid(o)
    if not o then return false end
    local ok,yes=pcall(function() return o:IsValid() end)
    return ok and yes==true
end
local function get(path)
    local obj=StaticFindObject(path)
    assert(valid(obj),"Missing "..path)
    return obj
end
local function same(a,b)
    return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()
end
local screen=require("TadpoleScreen")(valid,same)
M.screen=screen
local function widget(outer,name)
    local obj=StaticConstructObject(get("/Script/UMG."..name),outer)
    assert(valid(obj),"Cannot create "..name)
    obj:SetVisibility(3) -- HitTestInvisible, including all children.
    return obj
end
local function canvas(hud)
    local tree=hud.WidgetTree
    if valid(tree) and valid(tree.RootWidget) and tree.RootWidget:IsA("/Script/UMG.CanvasPanel") then
        return tree.RootWidget,tree
    end
    local c=hud.WBP_Compass
    local last
    for _=1,16 do
        if not valid(c) then break end
        if c:IsA("/Script/UMG.CanvasPanel") then last=c end
        c=c:GetParent()
    end
    return last,valid(tree) and tree or hud
end
local function findCanvas(pc)
    for _,h in ipairs(FindAllOf("WBP_HUDScreen_C") or {}) do
        if valid(h) and not h:GetFullName():find("Default__",1,true) then
            local ok,panel,tree=pcall(function()
                if h:IsVisible() and same(h:GetOwningPlayer(),pc) then return canvas(h) end
            end)
            if ok and valid(panel) then return panel,tree end
        end
    end
    error("Local HUD not ready. Close the PDA and try again.")
end
local function xy(x,y) return {X=x,Y=y} end
local function add(panel,child,x,y,w,h,z,right)
    local slot=panel:AddChildToCanvas(child)
    assert(valid(slot),"Canvas rejected child")
    local a=right and 1 or 0
    slot:SetAnchors({Minimum=xy(a,0),Maximum=xy(a,0)})
    slot:SetAlignment(xy(a,0))
    slot:SetPosition(xy(x,y))
    slot:SetSize(xy(w,h))
    slot:SetZOrder(z)
end
local function color(r,g,b,a) return {R=r,G=g,B=b,A=a or 1} end
local function label(panel,tree,caption,x,y,w,size,c)
    local text=widget(tree,"TextBlock")
    text.Font.Size=size
    text:SetText(FText(caption))
    text:SetColorAndOpacity({SpecifiedColor=c,ColorUseRule=0})
    add(panel,text,x,y,w,23,3)
    return text
end
-- Keep the menu independent of the camera. No RT allocation while selecting.
function M.card(pc,heading,lines,hint)
    local panel,tree=findCanvas(pc)
    local root=widget(tree,"CanvasPanel")
    local ok,err=pcall(function()
        local width=392
        local height=78+30*#lines
        local bg=widget(tree,"Image")
        bg:SetColorAndOpacity(color(0.005,0.025,0.049,0.97))
        add(root,bg,0,0,width,height,0)
        local strip=widget(tree,"Image")
        strip:SetColorAndOpacity(color(0.06,0.88,0.84))
        add(root,strip,0,0,4,35,1)
        label(root,tree,heading,16,9,width-22,13,color(0.58,0.95,1))
        for i,line in ipairs(lines) do
            local y=39+30*(i-1)
            if line.active then
                local bgLine=widget(tree,"Image")
                bgLine:SetColorAndOpacity(color(0.02,0.18,0.24,1))
                add(root,bgLine,9,y-2,width-18,28,1)
            end
            label(root,tree,line.text,18,y,width-30,12,
                line.active and color(0.26,1,0.82) or color(0.78,0.88,0.93))
        end
        label(root,tree,hint,16,height-29,width-24,11,color(0.48,0.73,0.83))
        add(panel,root,-28,92,width,height,121,true)
        assert(same(root:GetParent(),panel),"Menu not attached")
    end)
    if not ok then
        pcall(function() root:RemoveFromParent() end)
        error(err,0)
    end
    return root
end
function M.distance(s)
    if s.link then s.monitor.TCHeading:SetText(FText(screen.heading(s))) end
end
-- Change only the transient capture. Keep the source, render target format,
-- main player camera and game scalability settings unchanged.
-- 0 is the exact 0.1.0 capture path. 1 retains temporal history between
-- manual captures. 2 additionally requests Lumen diffuse GI, not reflections.
-- A readback proves the local override was written, not that the GPU uses it.
local function lighting(s,cap)
    if s.raw or s.light==0 then return end
    cap.bAlwaysPersistRenderingState=true
    assert(cap.bAlwaysPersistRenderingState==true,"No persistent view state flag")
    if s.light==2 or s.ev~=nil then
        local pp=cap.PostProcessSettings
        if s.light==2 then
            pp.DynamicGlobalIlluminationMethod=1 -- EDynamicGlobalIlluminationMethod::Lumen, UE 5.7
            pp.bOverride_DynamicGlobalIlluminationMethod=true
        end
        if s.ev~=nil then
            pp.AutoExposureBias=s.ev
            pp.bOverride_AutoExposureBias=true
        end
        cap.PostProcessBlendWeight=1.0
        local check=cap.PostProcessSettings
        if s.light==2 then
            assert(check.bOverride_DynamicGlobalIlluminationMethod==true and
                check.DynamicGlobalIlluminationMethod==1,"GI override not applied")
        end
        if s.ev~=nil then
            assert(check.bOverride_AutoExposureBias==true and
                math.abs(check.AutoExposureBias-s.ev)<0.001,"EV override not applied")
        end
    end
end
-- Apply optional controls in place. A failed write must not leave a partial
-- override or force a new SceneCapture and a cold exposure history.
local function override(s,field,value)
    local cap=s.cap
    local pp=cap.PostProcessSettings
    local flag="bOverride_"..field
    local old,enabled=pp[field],pp[flag]
    local ok,err=pcall(function()
        if value~=nil then pp[field]=value end
        pp[flag]=value~=nil
        local check=cap.PostProcessSettings
        assert(check[flag]==(value~=nil) and
            (value==nil or math.abs(check[field]-value)<0.001),field.." override unavailable")
    end)
    if not ok then
        pcall(function() pp[field]=old;pp[flag]=enabled end)
        error(err,0)
    end
end
function M.grain(s,value)
    override(s,"FilmGrainIntensity",value)
    s.grain=value
end
local function isNight(s)
    if not valid(s.clock) then s.clock=get("/Script/UWETimeOfDay.Default__UWETimeOfDayStatics") end
    return s.clock:IsNight(s.pc)
end
function M.night(s,value)
    local state
    if value~=nil then
        local ok,result=pcall(isNight,s)
        if ok and type(result)=="boolean" then state=result end
    end
    -- Unknown time and dawn both restore tc_ev, including the automatic case.
    local before=s.isNight and s.nightEV or s.ev
    local after=state and value or s.ev
    if before~=after then override(s,"AutoExposureBias",after) end
    s.nightEV,s.isNight=value,state
end
local function mount(s,panel,tree)
    local root=widget(tree,"CanvasPanel")
    s.root=root
    local width=448
    pcall(function()
        local library=get("/Script/UMG.Default__WidgetLayoutLibrary")
        local size=library:GetViewportSize(s.pc)
        local scale=library:GetViewportScale(s.pc)
        if scale>0 and size.X>0 and size.Y>0 then
            width=math.max(288,math.min(512,16*math.floor(math.min(size.X*0.32,size.Y*0.65)/scale/16)))
        end
    end)
    local height=width*9/16
    local bg=widget(tree,"Image")
    bg:SetColorAndOpacity(color(0.005,0.024,0.046,0.97))
    add(root,bg,0,0,width+4,height+34,0)
    local stripe=widget(tree,"Image")
    stripe:SetColorAndOpacity(color(0.05,0.78,0.85))
    add(root,stripe,0,0,4,30,1)
    local pic=widget(tree,"Image")
    s.pic=pic
    pic:SetBrushResourceObject(s.rt)
    assert(same(pic.Brush.ResourceObject,s.rt),"HUD did not bind render target")
    add(root,pic,2,30,width,height,2)
    -- Typography is optional on builds with a different SlateFontInfo binding.
    pcall(function()
        local mode=s.raw and "RAW" or "L"..s.light
        if not s.raw and s.ev~=nil then mode=mode..(" %+.1f"):format(s.ev) end
        label(root,tree,("TADPOLE %02d  %s"):format(s.index,mode),12,5,width-138,12,color(0.68,0.95,1))
        label(root,tree,s.still and "STILL" or "LIVE",width-124,6,55,11,
            s.still and color(1,0.60,0.12) or color(0.15,1,0.73))
        label(root,tree,"tc_off",width-65,6,64,11,color(0.62,0.79,0.83))
    end)
    add(panel,root,-28,92,width+4,height+34,120,true)
    assert(same(root:GetParent(),panel),"HUD attachment failed")
    s.parent=panel
end
function M.prepare(s,pose)
    local panel,tree
    if s.link then
        s.stage="connecting"
        s.desk=s.link.desk
        screen.show(s,screen.heading(s),{},"placeholder text")
    else
        s.stage="HUD"
        panel,tree=findCanvas(s.pc)
    end
    s.stage="render-target"
    s.lib=get("/Script/Engine.Default__KismetRenderingLibrary")
    -- FinalColorLDR. The alternative uses SceneColorHDRNoAlpha for alpha troubleshooting.
    s.rt=s.lib:CreateRenderTarget2D(s.pc,512,288,s.raw and 6 or 2,color(0.002,0.012,0.026),false,false)
    assert(valid(s.rt),"Could not allocate 512x288 target")
    s.stage="local-camera"
    local cls=get("/Script/Engine.SceneCapture2D")
    local cdo=get("/Script/Engine.Default__SceneCapture2D")
    assert(cdo.bReplicates==false,"Unexpected replicated capture class")
    local actor=s.world:SpawnActor(cls,pose.location,pose.rotation)
    assert(valid(actor),"Could not spawn SceneCapture2D")
    s.camera=actor
    assert(actor.bReplicates==false and same(actor:GetWorld(),s.world),"Unexpected capture world or replication")
    s.stage="capture-settings"
    local cap=actor.CaptureComponent2D
    assert(valid(cap),"No capture component")
    s.cap=cap
    cap.bCaptureEveryFrame=false
    cap.bCaptureOnMovement=false
    assert(cap.bCaptureEveryFrame==false and cap.bCaptureOnMovement==false,"Automatic capture is still enabled")
    cap.FOVAngle=88.0
    cap.CaptureSource=s.raw and 1 or 2
    s.stage="lighting"
    lighting(s,cap)
    s.stage="capture-settings"
    cap.TextureTarget=s.rt
    assert(same(cap.TextureTarget,s.rt),"Capture target binding failed")
    -- Hide only the selected hull in this view; never hide it in the game.
    pcall(function() cap:HideActorComponents(s.boat,true) end)
    s.stage="monitor"
    if not s.link then mount(s,panel,tree) end
end
function M.validate(s)
    if s.link then
        assert(screen.attached(s),"Monitor disconnected")
        if s.frames>0 then assert(same(s.feed.Brush.ResourceObject,s.rt),"Monitor target changed") end
    else
        assert(valid(s.root) and same(s.root:GetParent(),s.parent),"Monitor removed from HUD")
    end
end
function M.capture(s,pose)
    s.stage="update"
    assert(valid(s.camera) and valid(s.cap) and valid(s.rt),"Capture no longer available")
    if s.frames==0 then M.validate(s) end
    assert(same(s.cap.TextureTarget,s.rt),"Render target changed")
    if s.frames>0 or s.link then
        assert(s.camera:K2_SetActorLocationAndRotation(pose.location,pose.rotation,false,{},true)~=false,
            "Camera transform failed")
    end
    s.stage="capture"
    s.cap:CaptureScene()
    s.frames=s.frames+1
    if s.link then screen.live(s) end
    s.stage=s.still and "still" or "live"
end
function M.close(s)
    -- Failures in one cleanup operation must not prevent the others.
    local faults={}
    local function step(what,obj,fn)
        if valid(obj) and not pcall(fn,obj) then faults[#faults+1]=what end
    end
    if s.link then screen.release(s) end
    step("hide",s.root,function(r) r:SetVisibility(1) end)
    step("remove",s.root,function(r) r:RemoveFromParent() end)
    step("image",s.pic,function(i) i:SetBrushResourceObject(nil) end)
    step("unbind",s.cap,function(c) c.TextureTarget=nil end)
    step("camera",s.camera,function(c)
        if not c:IsActorBeingDestroyed() then c:K2_DestroyActor() end
    end)
    step("target",s.rt,function(t) s.lib:ReleaseRenderTarget2D(t) end)
    return table.concat(faults,",")
end
return M
