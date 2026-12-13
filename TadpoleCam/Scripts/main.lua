-- Tadpole Cam 0.1.0 | UE4SS console prototype, local viewer only.
-- Nothing runs until a command is used. All camera work is on the game thread.
local helpers=require("UEHelpers")
local view=require("TadpoleCamView")
local VERSION="v0.1.0"
local PREFIX="[TadpoleCam] "
local PERIOD=100
local running,installed,choices=nil,nil,{}
local forward,up=270,35 -- Unreal units, tunable while watching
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
    local s=running
    running=nil -- invalidates callbacks, including ones already in the game-thread queue.
    if s then
        local ok,issues=pcall(view.close,s)
        local warning=""
        if not ok then warning=" cleanup error"
        elseif issues~="" then warning=" cleanup: "..issues end
        last=("%s; capture requests=%d%s"):format(why,s.frames,warning)
    elseif why~="off" then last=why end
    return "OFF | "..last
end
local function active(s)
    check(localPlayer(s.pc) and valid(s.world) and same(s.pc:GetWorld(),s.world),"World changed")
    check(isBoat(s.boat,s.world) and key(s.boat)==s.id,"Tadpole no longer available")
    check(valid(s.parent) and valid(s.root) and same(s.root:GetParent(),s.parent),"HUD closed")
end
local function fail(s,err)
    if running~=s then return "Already closed." end
    return stop("Failed at "..s.stage.." | "..tostring(err))
end
local function schedule(s)
    -- One pending callback, no catch-up frames. Only a pointer comparison
    -- happens outside the game thread. A still frame also checks for map unload.
    ExecuteWithDelay(s.still and 500 or PERIOD,function()
        if running~=s then return end
        ExecuteInGameThread(function()
            if running~=s then return end
            local ok,err=pcall(function()
                active(s)
                if not s.still then view.capture(s,sample(s.boat)) end
                schedule(s)
            end)
            if not ok then log(fail(s,err)) end
        end)
    end)
end
local function start(param,mode)
    local pc,world,boat,token=pick(param)
    local pose=sample(boat)
    if running then stop("switching feed") end
    installed=token
    local s={pc=pc,world=world,boat=boat,id=token.id,index=token.index,
        stage="starting",frames=0,still=mode=="still",raw=mode=="raw"}
    running=s
    local ok,err=pcall(function()
        view.prepare(s,pose)
        view.capture(s,pose)
        schedule(s)
    end)
    if not ok then return fail(s,err) end
    return ("#%d %s | 512x288 | %s | tc_off to close"):format(token.index,mode,
        s.still and "one capture requested" or "up to 10 captures/s")
end
local function status()
    local s=running
    local summary=VERSION.." | "..(installed and "mounted #"..installed.index or "unmounted")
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
        "tc_mount [N] | tc_clear | tc_offset 270 35 | tc_pixel | local test only"
end)
if type(RegisterLoadMapPreHook)=="function" then
    pcall(RegisterLoadMapPreHook,function()
        if running then log(stop("map change")) end
        installed=nil;choices={}
    end)
end
log(VERSION.." loaded. tc_on | tc_off | tc_help")
