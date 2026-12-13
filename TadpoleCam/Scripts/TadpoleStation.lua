-- Gate normal viewing on the dedicated placed desk and exact upgrade asset.
-- All state is local and transient. No edits to inventories, saves or input modes.
return function(api)
    local M={}
    local valid,same,try,key=api.valid,api.same,api.try,api.key
    local ITEM="/TadpoleLink/DA_TC_Camera_Item.DA_TC_Camera_Item"
    local DESK="/TadpoleLink/BP_TC_Monitor.BP_TC_Monitor_C"
    local menu
    local screen=api.view.screen
    local data=require("TadpoleData")(api)
    local function getItem()
        local it=try(StaticFindObject,ITEM)
        if not valid(it) and type(LoadAsset)=="function" then it=try(LoadAsset,ITEM) end
        if valid(it) then return it end
    end
    local function hasCamera(boat,it)
        if not valid(it) then return nil end
        local inv=try(function() return boat.UpgradeInventoryComponent end)
        if not valid(inv) then return nil end
        local ok=try(function() return inv:HasAnyOfItemType(it) end)
        if type(ok)=="boolean" then return ok end
        local n=try(function() return inv:GetItemCountByType(it) end)
        if type(n)=="number" then return n>0 end
    end
    local function near(pc,world,desk,radius)
        if not valid(desk) or desk:IsActorBeingDestroyed()
            or desk:GetFullName():find("Default__",1,true)
            or not same(desk:GetWorld(),world) or not desk:IsA(DESK) then return end
        if try(function() return desk.bHidden end)==true then return end
        if try(function() return desk:GetActorEnableCollision() end)==false then return end
        local pawn=pc:K2_GetPawn()
        if not valid(pawn) then return end
        local cm=pawn:GetDistanceTo(desk)
        if cm>=0 and cm<=radius then return cm end
    end
    local function nearby(pc,world)
        local best,range=nil,320
        for _,d in ipairs(try(FindAllOf,"BP_TC_Monitor_C") or {}) do
            local cm=try(near,pc,world,d,range)
            if cm then best,range=d,cm end
        end
        return best
    end
    local function meters(pc,boat)
        local d=pc:K2_GetPawn():GetDistanceTo(boat)
        assert(type(d)=="number" and d>=0 and d<1e10,"No boat position")
        return math.floor(d/100+0.5)
    end
    function M.dismiss()
        local old=menu
        menu=nil
        if old and old.desk then
            screen.release(old)
        elseif old and valid(old.root) then
            try(function() old.root:SetVisibility(1) end)
            try(function() old.root:RemoveFromParent() end)
        end
    end
    local function present(m,heading,lines,hint,lifetime)
        M.dismiss()
        if m.desk then screen.show(m,heading,lines,hint)
        else m.root=api.view.card(m.pc,heading,lines,hint) end
        menu=m
        -- Every callback checks ownership so an old timeout cannot close a new feed.
        local function wait()
            ExecuteWithDelay(500,function()
                if menu~=m then return end
                ExecuteInGameThread(function()
                    if menu~=m then return end
                    lifetime=lifetime-1
                    local ok=try(function()
                        if lifetime<=0 or not valid(m.pc) or not same(m.pc:GetWorld(),m.world) then return false end
                        if m.desk then return screen.attached(m) and near(m.pc,m.world,m.desk,450) end
                        return valid(m.root) and valid(m.root:GetParent())
                    end)
                    if ok and m.refresh then ok=try(m.refresh,m) end
                    if menu~=m then return end
                    if ok then wait() else M.dismiss() end
                end)
            end)
        end
        wait()
    end
    local function note(pc,world,msg,hint,desk)
        api.log(msg)
        present({pc=pc,world=world,desk=desk},"TADPOLE MONITOR",{{text=msg}},hint or "Ctrl+M   Browse again",6)
    end
    function M.lost(s)
        local pc,world=api.context()
        if same(s.pc,pc) and same(s.world,world) and try(near,pc,world,s.desk,450)
            and try(screen.attached,s) then
            note(pc,world,s.link.reason or "Feed disconnected.",("Peak distance   %d m"):format(s.link.maximum),s.desk)
        end
    end
    local function scan(pc,world)
        local item=getItem()
        local boats=api.listBoats(world)
        local rows,unknown,docked={},0,0
        if not item then return rows,"Camera item unavailable. Check plugin." end
        local index=data.index(world)
        for i,e in ipairs(boats) do
            local equipped=hasCamera(e.boat,item)
            local d=try(meters,pc,e.boat)
            local parked=data.docked(e.boat)
            local name,source=data.name(e.boat,index)
            api.log(("Station #%d | dock=%s ping=%s custom=%s"):format(i,
                parked==nil and "unknown" or tostring(parked),source,tostring(name~=nil)))
            if parked then
                if equipped then docked=docked+1 end
            elseif equipped and d then
                e.index=i
                e.title=data.title(i,name)
                e.distance=d
                e.piloted=try(function() return e.boat:IsPiloted() end)
                rows[#rows+1]=e
            elseif equipped==nil or not d then unknown=unknown+1 end
        end
        api.log(("Station scan | visible=%d available=%d dockedEquipped=%d unknown=%d"):format(#boats,#rows,docked,unknown))
        if #rows>0 then return rows end
        if #boats==0 then return rows,"No Tadpoles in local range." end
        if unknown>0 then return rows,"Upgrade data unavailable on this client." end
        if docked>0 then return rows,"placeholder text",true end
        return rows,"No equipped cameras detected."
    end
    local function selection(rows,selected)
        local lines={}
        local first=math.floor((selected-1)/5)*5+1
        for i=first,math.min(first+4,#rows) do
            local e=rows[i]
            lines[#lines+1]={active=i==selected,text=("%s  %s     %d m     %s"):format(
                i==selected and ">" or "  ",e.title,e.distance,e.piloted and "Piloted" or "Idle")}
        end
        return ("TADPOLE MONITOR     /     %d OF %d"):format(selected,#rows),lines,
            "Ctrl+M   Watch        Ctrl+N   Next        Walk away to exit"
    end
    local function prune(m)
        local chosen=m.rows[m.selected]
        local changed=false
        for i=#m.rows,1,-1 do
            local e=m.rows[i]
            if not valid(e.boat) or e.boat:IsActorBeingDestroyed() or data.docked(e.boat) then
                if e==chosen then
                    -- Never silently move a pending confirmation to another boat.
                    note(m.pc,m.world,"Selected camera is no longer available.",nil,m.desk)
                    return false
                end
                table.remove(m.rows,i)
                if i<m.selected then m.selected=m.selected-1 end
                changed=true
            end
        end
        if changed then screen.show(m,selection(m.rows,m.selected)) end
        return true
    end
    local function show(pc,world,desk,rows,selected)
        local heading,lines,hint=selection(rows,selected)
        present({pc=pc,world=world,desk=desk,rows=rows,selected=selected,refresh=prune},
            heading,lines,hint,40)
    end
    local function interact(nextBoat)
        local current=api.current()
        if current then
            if nextBoat and not current.link then return end
            api.log(api.stop("viewer closed"))
            if not nextBoat then return end
        end
        local pc,world=api.context()
        local old=menu
        if old and old.rows then
            M.dismiss()
            if not same(pc,old.pc) or not same(world,old.world)
                or not try(near,pc,world,old.desk,450) or not try(screen.attached,old) then return end
            -- Re-scan on confirmation and match identity, never the old row number.
            local chosen=old.rows[old.selected]
            local rows,why=scan(pc,world)
            if nextBoat then
                if #rows==0 then return note(pc,world,why,nil,old.desk) end
                for i,e in ipairs(rows) do
                    if e.id==chosen.id then return show(pc,world,old.desk,rows,i%#rows+1) end
                end
                return show(pc,world,old.desk,rows,1)
            end
            for _,e in ipairs(rows) do
                if e.id==chosen.id and same(e.boat,chosen.boat) then
                    local link={desk=old.desk,item=getItem(),distance=e.distance,maximum=e.distance,title=e.title}
                    if not api.connect(pc,world,e,link) then note(pc,world,"Unable to open camera.",nil,old.desk) end
                    return
                end
            end
            return note(pc,world,"Selected camera is no longer available.",nil,old.desk)
        end
        if nextBoat and not current then return end
        M.dismiss()
        local desk
        if current and current.link then
            -- Returning from live view must not activate a nearer second desk.
            desk=current.link.desk
            if not same(current.pc,pc) or not same(current.world,world)
                or not try(near,pc,world,desk,450) or not try(screen.attached,current) then return end
        else
            desk=nearby(pc,world)
        end
        if not desk then return note(pc,world,"Stand beside a Tadpole Monitor.","Use the dedicated desk in Habitat Systems.") end
        local rows,why,parked=scan(pc,world)
        if #rows==0 then
            local hint=not parked and "Install a Tadpole Camera in an upgrade slot." or nil
            return note(pc,world,why,hint,desk)
        end
        show(pc,world,desk,rows,1)
    end
    function M.check(s)
        local t=s.link
        if not try(near,s.pc,s.world,t.desk,450) then
            t.reason="Monitor out of reach."
        elseif data.docked(s.boat) then
            api.log("Station | docked during feed")
            t.reason="Feed disconnected."
        elseif hasCamera(s.boat,t.item)~=true then
            t.reason="Camera removed or signal unavailable."
        end
        if t.reason then error(t.reason,0) end
        local d=meters(s.pc,s.boat)
        if math.floor(d/100)>math.floor(t.maximum/100) then api.log(("Station | %d m"):format(d)) end
        t.distance=d
        t.maximum=math.max(d,t.maximum)
        try(api.view.distance,s)
    end
    local function bind(k,nextBoat)
        local success,err=pcall(function()
            RegisterKeyBind(Key[k],{ModifierKey.CONTROL},function()
                ExecuteInGameThread(function()
                    local ok,reason=pcall(interact,nextBoat)
                    if not ok then M.dismiss();api.log("Station | "..tostring(reason)) end
                end)
            end)
        end)
        if not success then api.log("Unable to bind Ctrl+"..k.." | "..tostring(err)) end
    end
    bind("M",false)
    bind("N",true)
    return M
end
