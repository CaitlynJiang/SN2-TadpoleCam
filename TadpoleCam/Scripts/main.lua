-- Tadpole Cam | local viewer. The desk and upgrade are content plugin assets.
-- No standing timers. The legacy console path remains available for diagnostics.
local helpers=require("UEHelpers")
local view=require("TadpoleCamView")
local VERSION="v0.3.2-ui-test"
local station
local PREFIX="[TadpoleCam] "
local defaults={interval=100}
local tuning={interval=defaults.interval}
local running,installed,choices=nil,nil,{}
local forward,up=270,35 -- Unreal units, tunable while watching
local light,ev=1,nil -- session only; 0 legacy, 1 persistent view, 2 persistent + GI request
local function look(level,bias)
    return ("light=%d ev=%s"):format(level,bias==nil and "auto" or ("%+.1f"):format(bias))
end
local function settings(s)
    local t=s or tuning
    local current=s and look(s.light,s.ev) or look(light,ev)
    if s and s.raw then current="light=raw (bypass)" end
    local night=t.nightEV and ("%+.1f"):format(t.nightEV) or "auto"
    if s and s.nightEV then
        night=night..(s.isNight==nil and "(clock unavailable)" or s.isNight and "(night)" or "(day)")
    end
    return ("%s interval=%dms grain=%s night_ev=%s"):format(current,t.interval,
        t.grain and ("%g"):format(t.grain) or "auto",night)
end
local last="idle"
local function log(msg) print(PREFIX..msg.."\n") end
local function try(fn,...)
    local ok,x=pcall(fn,...)
    if ok then return x end
    return nil
end
local function valid(x) return x~=nil and try(function() return x:IsValid() end)==true end
local function same(a,b)
    return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()
end
local function key(o) return tostring(o:GetAddress()).."/"..o:GetFullName() end
local function check(ok,msg) if not ok then error(msg,0) end end
local function localPlayer(c)
    return valid(c) and try(function() return c:IsLocalPlayerController() end)==true
end
local function context()
    local pc=try(helpers.GetPlayerController)
    if not localPlayer(pc) then
        pc=nil
        for _,c in ipairs(FindAllOf("PlayerController") or {}) do
            if localPlayer(c) then pc=c;break end
        end
    end
    check(pc,"Enter a playable world first.")
    local world=pc:GetWorld()
    check(valid(world),"No active world.")
    return pc,world
end
local function isBoat(o,world)
    if not valid(o) or o:GetFullName():find("Default__",1,true) then return false end
    return o:IsA("/Script/Subnautica2.SN2Tadpole") and not o:IsActorBeingDestroyed()
        and same(o:GetWorld(),world)
end
local function listBoats(world)
    local list,seen={},{}
    for _,className in ipairs({"BP_Tadpole_C","SN2Tadpole"}) do
        for _,b in ipairs(try(FindAllOf,className) or {}) do
            if try(isBoat,b,world) then
                local id=key(b)
                if not seen[id] then
                    seen[id]=true
                    list[#list+1]={boat=b,id=id}
                end
            end
        end
    end
    table.sort(list,function(a,b) return a.id<b.id end)
    return list
end
local function number(v) return type(v)=="number" and v==v and math.abs(v)<1e12 end
local function xyz(p) return p and number(p.X) and number(p.Y) and number(p.Z) end
local function sample(b)
    local p=b:K2_GetActorLocation()
    local r=b:K2_GetActorRotation()
    local f=b:GetActorForwardVector()
    local u=b:GetActorUpVector()
    check(xyz(p) and xyz(f) and xyz(u) and number(r.Pitch) and number(r.Yaw) and number(r.Roll),
        "No valid hull transform.")
    local at={}
    for _,axis in ipairs({"X","Y","Z"}) do
        at[axis]=p[axis]+forward*f[axis]+up*u[axis]
    end
    return {location=at,rotation={Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll},
        hull={X=p.X,Y=p.Y,Z=p.Z}}
end
local function diagnose(pc,b)
    local p=sample(b)
    local pilot=try(function()
        if not b:IsPiloted() then return "empty" end
        if same(pc:K2_GetPawn(),b) then return "you" end
        return valid(b:GetPilot()) and "occupied" or "unresolved"
    end) or "?"
    local sock=try(function() return b.Mesh:DoesSocketExist(b.CameraSocketName) end)
    local dist=try(function() return math.floor(pc:K2_GetPawn():GetDistanceTo(b)*0.01+0.5) end)
    return ("pilot=%s d=%sm socket=%s xyz_m=(%.1f,%.1f,%.1f) pitch/yaw/roll=%.0f/%.0f/%.0f"):format(
        pilot,dist or "?",sock==nil and "?" or (sock and "yes" or "no"),
        p.hull.X/100,p.hull.Y/100,p.hull.Z/100,p.rotation.Pitch,p.rotation.Yaw,p.rotation.Roll)
end
local function list()
    local pc,world=context()
    local entries=listBoats(world)
    choices={}
    local lines={"Visible Tadpoles on this client: "..#entries}
    for i,item in ipairs(entries) do
        choices[i]={id=item.id,world=key(world),index=i}
        lines[#lines+1]=("#%d %s%s"):format(i,
            installed and item.id==installed.id and "[mounted] " or "",
            try(diagnose,pc,item.boat) or "pose unavailable")
    end
    lines[#lines+1]=#entries==0 and "Build or approach a Tadpole, then retry." or "Use tc_on N to select one."
    return table.concat(lines,"\n")
end
local function pick(param)
    local pc,world=context()
    local entries=listBoats(world)
    local token
    if param then
        local n=tonumber(param)
        check(n and n>=1 and n%1==0 and choices[n],"Use tc_list first, then tc_on N.")
        token=choices[n]
    elseif installed then
        token=installed
    else
        check(#entries>0,"No local Tadpole. Build/approach one and use tc_list.")
        check(#entries==1,"Multiple Tadpoles. Use tc_list, then tc_on N.")
        token={id=entries[1].id,world=key(world),index=1}
    end
    for _,item in ipairs(entries) do
        if key(world)==token.world and item.id==token.id then return pc,world,item.boat,token end
    end
    error("Signal lost. No automatic reassignment. Use tc_clear then tc_list.",0)
end
local function stop(why)
    if station then station.dismiss() end
    local s=running
    running=nil -- invalidates callbacks, including ones already in the game-thread queue.
    if s then
        local ok,issues=pcall(view.close,s)
        local warning=""
        if not ok then warning=" cleanup error"
        elseif issues~="" then warning=" cleanup: "..issues end
        local stat=s.link and (" max=%dm"):format(s.link.maximum) or ""
        last=("%s; capture requests=%d%s%s"):format(why,s.frames,stat,warning)
    elseif why~="off" then last=why end
    return "OFF | "..last
end
local function active(s)
    check(localPlayer(s.pc) and valid(s.world) and same(s.pc:GetWorld(),s.world),"World changed")
    check(isBoat(s.boat,s.world) and key(s.boat)==s.id,"Tadpole no longer available")
    view.validate(s)
end
local function fail(s,err)
    if running~=s then return "Already closed." end
    return stop("Failed at "..s.stage.." | "..tostring(err))
end
local function interval(s,value)
    if s.link then
        local ok,err=pcall(view.screen.interval,s,value)
        if not ok then
            pcall(view.screen.interval,s,s.interval)
            error(err,0)
        end
    end
    s.interval=value
end
local function optional(fn,s,value)
    local ok,err=pcall(fn,s,value)
    if not ok then log("Tuning unavailable | "..tostring(err)) end
    return ok
end
local function schedule(s)
    -- One pending callback, no catch-up frames. Only a pointer comparison
    -- happens outside the game thread. A still frame also checks for map unload.
    local delay=s.still and 500 or s.interval
    ExecuteWithDelay(delay,function()
        if running~=s then return end
        ExecuteInGameThread(function()
            if running~=s then return end
            local ok,err=pcall(function()
                active(s)
                -- Count scheduled milliseconds, not frames. Faster capture
                -- must not multiply the inventory or day/night query rate.
                s.checkMs=s.checkMs+delay
                if s.frames==0 or s.checkMs>=500 then
                    s.checkMs=0
                    if s.link then station.check(s) end
                    if not s.still and s.nightEV~=nil and s.frames>0 then
                        local updated,why=pcall(view.night,s,s.nightEV)
                        if not updated and not s.clockFault then log("Night EV unavailable | "..tostring(why)) end
                        s.clockFault=not updated
                    end
                end
                if not s.still then view.capture(s,sample(s.boat)) end
                schedule(s)
            end)
            if not ok then
                log(fail(s,err))
                if s.link then try(station.lost,s) end
            end
        end)
    end)
end
local function open(pc,world,boat,token,mode,level,bias,link)
    local pose=sample(boat)
    if station then station.dismiss() end
    if running then
        local previous=stop("switching feed")
        if previous:find("cleanup",1,true) then return previous end
    end
    installed=token
    local s={pc=pc,world=world,boat=boat,id=token.id,index=token.index,link=link,
        stage="starting",frames=0,still=mode=="still",raw=mode=="raw",light=level,ev=bias,
        interval=defaults.interval,checkMs=0}
    running=s
    local ok,err=pcall(function()
        view.prepare(s,pose)
        if tuning.interval~=defaults.interval then optional(interval,s,tuning.interval) end
        if not s.raw and level>0 then
            if tuning.grain~=nil then optional(view.grain,s,tuning.grain) end
            if tuning.nightEV~=nil then optional(view.night,s,tuning.nightEV) end
        end
        -- Give the world widget a redraw interval for the connection state.
        -- The first deferred capture checks the same desk, boat and upgrade again.
        if link then s.stage="connecting" else view.capture(s,pose) end
        schedule(s)
    end)
    if not ok then
        local why=fail(s,err)
        -- Discard the partially configured camera before retrying the known-good path.
        if s.stage=="lighting" and not s.raw and level>0 and not why:find("cleanup",1,true) then
            light,ev=0,nil
            log(why)
            return "Lighting unavailable, restored L0: "..open(pc,world,boat,token,mode,0,nil,link)
        end
        return why
    end
    if not s.raw then light,ev=level,bias end
    return ("#%d %s | %s | 512x288 | %s | %s to close"):format(token.index,mode,settings(s),
        s.still and "one capture requested" or "manual capture",link and "Ctrl+M" or "tc_off")
end
local function start(param,mode)
    local pc,world,boat,token=pick(param)
    return open(pc,world,boat,token,mode,light,ev)
end
local function relight(level,bias)
    local s=running
    if not s then
        light,ev=level,bias
        return settings().." | next tc_on or tc_still"
    end
    local ok,err=pcall(active,s)
    if not ok then return fail(s,err) end
    if not s.raw and s.light==level and s.ev==bias then return settings(s).." | unchanged" end
    -- Do not resolve the old list number again: tc_list can reorder while watching.
    return open(s.pc,s.world,s.boat,installed,s.still and "still" or "live",level,bias,s.link)
end
local function status()
    local s=running
    local summary=VERSION.." | "..(installed and "mounted #"..installed.index or "unmounted").." | "..settings(s).." | "..view.screen.brightness()
    if not s then return summary.." | OFF | "..last end
    local ok,err=pcall(active,s)
    if not ok then return fail(s,err) end
    return ("%s | %s%s | requests=%d offset=%d,%d cm\n%s"):format(summary,s.stage,
        s.raw and " HDR" or "",s.frames,forward,up,try(diagnose,s.pc,s.boat) or "pose unavailable")
end
local function command(name,maxArgs,run)
    RegisterConsoleCommandHandler(name,function(_,params,ar)
        params=params or {}
        local line
        if params[maxArgs+1] then line="Too many arguments. Use tc_help."
        else
            local ok,msg=pcall(run,params)
            line=ok and tostring(msg) or ("Error: "..tostring(msg))
        end
        for part in line:gmatch("[^\r\n]+") do
            log(part)
            if ar then pcall(function() ar:Log(PREFIX..part) end) end
        end
        return true
    end)
end
command("tc_list",0,list)
command("tc_mount",1,function(args)
    local pc,_,b,t=pick(args[1])
    if running and running.id~=t.id then stop("different mount") end
    installed=t
    return ("Local test mount #%d | %s"):format(t.index,diagnose(pc,b))
end)
command("tc_on",1,function(args) return start(args[1],"live") end)
command("tc_still",1,function(args) return start(args[1],"still") end)
command("tc_raw",1,function(args) return start(args[1],"raw") end)
command("tc_light",1,function(args)
    if not args[1] then return settings(running).." | 0 legacy, 1 history, 2 history + Lumen GI request" end
    local level=tonumber(args[1])
    check(level==0 or level==1 or level==2,"Use tc_light 0, 1 or 2.")
    -- Every named profile resets manual EV, so A/B comparisons are repeatable.
    return relight(level,nil)
end)
command("tc_ev",1,function(args)
    if not args[1] then return settings(running).." | tc_ev auto or -3..3" end
    check(not (running and running.raw) and light~=0,"Select tc_light 1 or 2 first.")
    if tostring(args[1]):lower()=="auto" then return relight(light,nil) end
    local value=tonumber(args[1])
    check(number(value) and math.abs(value)<=3,"Use tc_ev auto or -3..3.")
    return relight(light,tonumber(("%.1f"):format(value)))
end)
local function control(name,key,low,high,apply)
    local usage=("%s auto | %g..%g"):format(name,low,high)
    command(name,1,function(args)
        if not args[1] then return settings(running).." | "..usage end
        local value=defaults[key]
        if tostring(args[1]):lower()~="auto" then
            value=tonumber(args[1])
            check(number(value) and value>=low and value<=high,usage)
            if key=="interval" then
                check(value%1==0,"Use whole milliseconds.")
            elseif key=="nightEV" then
                value=tonumber(("%.1f"):format(value))
            end
        end
        local s=running
        if s and not s.still then
            if key~="interval" then check(not s.raw and s.light>0,"Select tc_light 1 or 2 first.") end
            active(s)
            apply(s,value)
            if key=="nightEV" then s.clockFault=nil end
        end
        tuning[key]=value
        if s and not s.still then return settings(s) end
        return settings().." | next capture session"
    end)
end
control("tc_interval","interval",50,250,interval)
control("tc_grain","grain",0,1,view.grain)
control("tc_night_ev","nightEV",-3,3,view.night)
command("tc_ui",2,function(args)
    local usage="tc_ui auto | tc_ui 0.01..1 [REC 0.01..1]"
    if not args[1] then return view.screen.brightness().." | "..usage end
    if tostring(args[1]):lower()=="auto" and not args[2] then return view.screen.brightness("auto") end
    local ui,rec=tonumber(args[1]),tonumber(args[2])
    check(number(ui) and ui>=0.01 and ui<=1,usage)
    check(not args[2] or (number(rec) and rec>=0.01 and rec<=1),usage)
    return view.screen.brightness(ui,rec)
end)
command("tc_status",0,status)
-- Explicit diagnostic only. Never perform a GPU readback in the refresh loop.
command("tc_pixel",0,function()
    local s=running
    check(s and valid(s.rt),"Open a feed first.")
    active(s)
    local c=s.lib:ReadRenderTargetPixel(s.pc,s.rt,256,144)
    return ("Target center RGBA = %d,%d,%d,%d"):format(c.R,c.G,c.B,c.A)
end)
command("tc_off",0,function() return stop("off") end)
command("tc_clear",0,function()
    stop("mount cleared");installed=nil;choices={}
    return "Local mount and list cleared."
end)
command("tc_offset",2,function(args)
    local x,z=tonumber(args[1]),tonumber(args[2])
    check(number(x) and number(z) and x%1==0 and z%1==0 and x>=0 and x<=600 and math.abs(z)<=250,
        "Use tc_offset FORWARD UP in whole cm. Forward 0..600, up -250..250.")
    forward,up=x,z
    return ("Lens offset: %d forward, %d up (cm)."):format(x,z)
end)
command("tc_help",0,function()
    return "tc_on [N] | tc_off | tc_list | tc_status | tc_still [N] | tc_raw [N]\n"..
        "tc_light 0/1/2 (legacy/history/GI) | tc_ev auto or -3..3\n"..
        "tc_interval 50..250 ms | tc_grain 0..1 | tc_night_ev -3..3 | auto resets each\n"..
        "tc_ui 0.01..1 [REC 0.01..1] | tc_ui 1 original | tc_ui auto dim\n"..
        "tc_mount [N] | tc_clear | tc_offset 270 35 | tc_pixel | local test only"
end)
station=require("TadpoleStation")({
    valid=valid,same=same,try=try,key=key,log=log,context=context,listBoats=listBoats,
    view=view,stop=stop,current=function() return running end,
    connect=function(pc,world,entry,link)
        local t={id=entry.id,world=key(world),index=entry.index}
        log(open(pc,world,entry.boat,t,"live",light,ev,link))
        return running~=nil and running.link==link
    end
})
if type(RegisterLoadMapPreHook)=="function" then
    pcall(RegisterLoadMapPreHook,function()
        station.dismiss()
        if running then log(stop("map change")) end
        installed=nil;choices={}
    end)
end
log(VERSION.." loaded. Ctrl+M at a Tadpole Monitor | Ctrl+N next | tc_help diagnostics")
