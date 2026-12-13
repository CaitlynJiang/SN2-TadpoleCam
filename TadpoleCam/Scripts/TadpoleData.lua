-- Read-only adapters for local game state. No save edits or rename RPCs.
return function(api)
    local M={}
    local valid,try=api.valid,api.try
    local tagName
    local function docked(boat)
        local asc=boat.UWEAbilitySystemComponent
        if not valid(asc) then return end
        tagName=tagName or FName("Vehicle.Tadpole.Docked")
        local count=asc:GetGameplayTagCount({TagName=tagName})
        if type(count)=="number" and count>=0 then return count>0 end
    end
    function M.docked(boat)
        -- A missing client tag binding must not hide the entire fleet.
        return try(docked,boat)
    end
    local function guid(g)
        if not g then return end
        local a,b,c,d=g.A,g.B,g.C,g.D
        if not (a and b and c and d) or (a==0 and b==0 and c==0 and d==0) then return end
        return table.concat({a,b,c,d},"/")
    end
    local function clean(value)
        if not value then return end
        local text=type(value)=="string" and value or value:ToString()
        text=text:gsub("%c"," "):match("^%s*(.-)%s*$")
        if text=="" then return end
        return text
    end
    local function short(text)
        -- Preserve full UTF-8 code points, including CJK names.
        local width=0
        for i,cp in utf8.codes(text) do
            width=width+(cp<128 and 1 or 2)
            if width>24 then return text:sub(1,i-1) end
        end
        return text
    end
    local function custom(value,original)
        local name=clean(value)
        if name and name~=clean(original) and name:lower()~="tadpole" then
            return short(name)
        end
    end
    local function pingIndex(world)
        local lib=StaticFindObject("/Script/UWEPingSystem.Default__UWEPingSystemStatics")
        if not valid(lib) then return end
        local system=lib:GetPingSystemComponent(world)
        if not valid(system) then return end
        local index={ids={},tracked={}}
        system.ActivePings:ForEach(function(_,elem)
            local p=elem:get()
            local id=guid(p.UniqueID)
            local record={name=try(custom,p.DisplayName,p.OriginalName)}
            if id then index.ids[id]=record end
            -- PingID may be unset on clients. Accept only one persistent
            -- tracking signal, never a temporary player ping or nearest boat.
            local actor=p.TrackingActor
            if valid(actor) and p.bShouldSave==true then
                local key=actor:GetAddress()
                if index.tracked[key] then index.tracked[key]={ambiguous=true}
                else index.tracked[key]=record end
            end
        end)
        return index
    end
    function M.index(world) return try(pingIndex,world) end
    local function marker(boat)
        local signal=boat.SignalActor
        if not valid(signal) then return end
        local m=signal.UWEPingMarker
        if valid(m) then return custom(m:GetPingDisplayName(),m.OriginalName) end
    end
    function M.name(boat,index)
        local id=try(function() return guid(boat.PingID) end)
        if index then
            local record=index.ids[id]
            if record then return record.name,"id" end
            local link=index.tracked[boat:GetAddress()]
            if link and not link.ambiguous then return link.name,"tracking" end
        end
        local name=try(marker,boat)
        return name,name and "marker" or (index and "unmatched" or "unavailable")
    end
    function M.title(i,name)
        if name then return ("%02d  %s"):format(i,name) end
        return ("TADPOLE %02d"):format(i)
    end
    return M
end
