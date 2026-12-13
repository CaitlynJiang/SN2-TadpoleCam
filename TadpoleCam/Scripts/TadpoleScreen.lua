-- The desk owns the component and its widget. Only transient presentation
-- state belongs to the local viewer. Never reparent or destroy the widget.
return function(valid,same)
    local M={}
    local hidden,shown=1,3
    local blinkPeriod=3 -- seconds, independent of tc_interval
    local defaultUI,defaultREC=0.06,0.025
    local uiLevel,recLevel=defaultUI,defaultREC
    local current
    -- Tint the existing white brushes, not the whole component. The standby
    -- image keeps its blue base color. The feed and blink alpha are untouched.
    local function slate(rgb)
        return {SpecifiedColor={R=rgb,G=rgb,B=rgb,A=1},ColorUseRule=0}
    end
    local function paint(w,name)
        local target=w[name]
        if not valid(target) then return end
        if name=="TCStandby" or name=="TCLens" or name=="TCRec" or name=="TCRecordingLight" then
            target:SetBrushTintColor(slate(name=="TCRec" and recLevel or uiLevel))
        else
            target:SetColorAndOpacity(slate(uiLevel))
        end
    end
    local layers={"TCStandby","TCLens","TCRec","TCRecordingLight","TCHeading","TCHint",
        "TCRow1","TCRow2","TCRow3","TCRow4","TCRow5"}
    local function apply(w)
        for _,name in ipairs(layers) do
            local ok,err=pcall(paint,w,name)
            if not ok then print("[TadpoleCam] Tint "..name.." | "..tostring(err).."\n") end
        end
    end
    function M.brightness(ui,rec)
        if ui~=nil then
            if ui=="auto" then ui,rec=defaultUI,defaultREC end
            uiLevel,recLevel=ui,rec or ui
            if current and M.attached(current) then
                apply(current.monitor)
                current.display:RequestRenderUpdate()
            end
        end
        return ("ui=%g rec=%g"):format(uiLevel,recLevel)
    end
    local function label(w,value)
        if value then w:SetText(FText(value)) end
        w:SetVisibility(value and shown or hidden)
    end
    -- Older monitor assets have only TCFeed. Leave their live path intact.
    -- The three optional brushes always belong to the widget blueprint.
    local function overlays(w,visibility)
        local lens,rec,light=w.TCLens,w.TCRec,w.TCRecordingLight
        if valid(lens) then lens:SetVisibility(visibility) end
        if valid(rec) then rec:SetVisibility(visibility) end
        if valid(light) then
            light:SetVisibility(visibility)
            return light
        end
    end
    local function blink(s)
        -- Sample elapsed real time on capture. Neither a dropped frame nor
        -- a tc_interval change should stretch the pulse.
        if not s.fxClock then s.fxClock=StaticFindObject("/Script/Engine.Default__GameplayStatics") end
        local now=s.fxClock:GetRealTimeSeconds(s.pc)
        s.fxStart=s.fxStart or now
        local phase=(now-s.fxStart)%blinkPeriod
        local opacity=1
        if phase>blinkPeriod-0.10 then opacity=1-(blinkPeriod-phase)*10
        elseif phase>=0.55 then opacity=0
        elseif phase>0.45 then opacity=(0.55-phase)*10 end
        if opacity~=s.fxOpacity then
            s.fxLight:SetRenderOpacity(opacity)
            s.fxOpacity=opacity
        end
    end
    function M.attached(s)
        return valid(s.desk) and not s.desk:IsActorBeingDestroyed()
            and same(s.desk.TCDisplay,s.display) and same(s.display:GetWidget(),s.monitor)
            and same(s.monitor.TCFeed,s.feed)
    end
    -- Change only the current viewer's component, in seconds. The widget
    -- still redraws on request, never on an independent repeating timer.
    function M.interval(s,ms)
        if s.originalRedraw==nil then
            if ms==100 then return end
            s.originalRedraw=s.display:GetRedrawTime()
            assert(type(s.originalRedraw)=="number","Cannot read display interval")
        end
        local seconds=ms==100 and s.originalRedraw or ms/1000
        s.display:SetRedrawTime(seconds)
        assert(math.abs(s.display:GetRedrawTime()-seconds)<0.00001,"Display interval rejected")
    end
    function M.release(s)
        if current==s then current=nil end
        local w=s.monitor
        if valid(s.feed) then
            pcall(function() s.feed:SetVisibility(hidden) end)
            pcall(function() s.feed:SetBrushResourceObject(nil) end)
        end
        if valid(w) then
            pcall(overlays,w,hidden)
            for _,k in ipairs({"TCHeading","TCHint","TCRow1","TCRow2","TCRow3","TCRow4","TCRow5"}) do
                pcall(function() label(w[k],nil) end)
            end
        end
        if valid(s.display) then
            pcall(function() s.display:SetVisibility(false,false) end)
            pcall(function() s.display:SetComponentTickEnabled(false) end)
            if s.originalRedraw then
                pcall(function() s.display:SetRedrawTime(s.originalRedraw) end)
            end
        end
    end
    function M.show(s,heading,lines,hint)
        s.display=s.desk.TCDisplay
        assert(valid(s.display),"Missing TCDisplay")
        local w=s.display:GetWidget()
        assert(valid(w),"Monitor widget not initialized")
        s.monitor=w
        s.feed=w.TCFeed
        assert(valid(s.feed),"Missing TCFeed")
        local ok,err=pcall(function()
            s.feed:SetVisibility(hidden)
            pcall(overlays,w,hidden)
            label(w.TCHeading,heading)
            label(w.TCHint,hint)
            for i=1,5 do label(w["TCRow"..i],lines[i] and lines[i].text) end
            current=s
            apply(w)
            s.display:SetVisibility(true,false)
            s.display:RequestRenderUpdate()
        end)
        if not ok then M.release(s);error(err,0) end
    end
    local function pilot(boat)
        if not boat:IsPiloted() then return end
        local p=boat:GetPilot()
        if not valid(p) or not valid(p.PlayerState) then return end
        local name=p.PlayerState:GetPlayerName()
        if type(name)~="string" then name=name:ToString() end
        if name and #name<=48 and not name:find("[%c]") then return name end
    end
    function M.heading(s)
        local title=("%s    %d m"):format(s.link.title,s.link.distance)
        local ok,name=pcall(pilot,s.boat)
        if ok and name and name~="" then title=title.."    "..name end
        return title
    end
    function M.live(s)
        if s.frames==1 then
            s.feed:SetBrushResourceObject(s.rt)
            assert(same(s.feed.Brush.ResourceObject,s.rt),"TCFeed binding failed")
            s.feed:SetVisibility(shown)
            label(s.monitor.TCHint,"LIVE     Ctrl+M")
            local ok,light=pcall(overlays,s.monitor,shown)
            if ok then s.fxLight=light end
        end
        if s.fxLight and not pcall(blink,s) then
            -- A missing time or opacity binding should not stop the feed.
            pcall(function() s.fxLight:SetRenderOpacity(1) end)
            s.fxLight=nil
        end
        s.display:RequestRenderUpdate()
    end
    return M
end
