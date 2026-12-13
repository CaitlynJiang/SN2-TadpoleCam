-- The desk owns the component and its widget. Only transient presentation
-- state belongs to the local viewer. Never reparent or destroy the widget.
return function(valid,same)
    local M={}
    local hidden,shown=1,3
    local function label(w,value)
        if value then w:SetText(FText(value)) end
        w:SetVisibility(value and shown or hidden)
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
        local w=s.monitor
        if valid(s.feed) then
            pcall(function() s.feed:SetVisibility(hidden) end)
            pcall(function() s.feed:SetBrushResourceObject(nil) end)
        end
        if valid(w) then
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
            label(w.TCHeading,heading)
            label(w.TCHint,hint)
            for i=1,5 do label(w["TCRow"..i],lines[i] and lines[i].text) end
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
        end
        s.display:RequestRenderUpdate()
    end
    return M
end
