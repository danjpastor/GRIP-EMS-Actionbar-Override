local NS={ActionBarOverrides={}}
local abo=NS.ActionBarOverrides
local interface,version=120107,'v2.4.25'
GetBuildInfo=function() return '12.1.7','71423',nil,interface end
C_AddOns={GetAddOnMetadata=function() return version end}
assert(loadfile((arg[1] or '.')..'/ActionBarOverrides/Visuals.lua'))('addon',NS)
local function frame()
 local f={a={},refs={},advanced=0}
 function f:GetAttribute(k) return self.a[k] end
 function f:SetAttribute(k,v) self.a[k]=v end
 function f:GetFrameRef(k) return self.refs[k] end
 function f:SetFrameRef(k,v) self.refs[k]=v end
 function f:RegisterForClicks(...) self.phases={...} end
 function f:WrapScript(_,s,pre,post)
   assert(s=='OnClick')
   self.pre=assert(load('return function(self,button,down) '..pre..' end'))()
   self.post=assert(load('return function(self) '..post..' end'))()
   self.wraps=(self.wraps or 0)+1
 end
 function f:RunAttribute(k,...)
   local fn=assert(load('return function(self,...) '..assert(self.a[k])..' end'))()
   return fn(self,...)
 end
 return f
end
local function target()
 local t=frame()
 t.a.type='macro'
 t.a.step=1
 t._emsClickBody=[[
 self.advanced = self.advanced + 1
 local step = self:GetAttribute("step")
 self:SetAttribute("step",step%3+1)
 self:SetAttribute("macrotext","step"..step)
 ]]
 return t
end
local function click(r,b,d)
 local allowed,post=r.pre(r,b,d)
 local did=allowed~=false and r.a.type1=='macro' and r.a.macrotext1 or nil
 if post then r.post(r) end
 return did
end
local r,t=frame(),target()
abo._armMouseRoute(r,t)
assert(r.phases[1]=='AnyDown' and r.phases[2]=='LeftButtonUp')
assert(not click(r,'LeftButton',true) and t.a.step==1)
assert(not click(r,'RightButton',false) and t.a.step==1)
assert(click(r,'LeftButton',false)=='step1' and t.a.step==2)
assert(not r.a.type1 and not r.a.macrotext1 and not r.a.useOnKeyDown)
assert(click(r,'LeftButton',false)=='step2' and t.a.step==3)
abo._armMouseRoute(r,t); assert(r.wraps==1)
assert(click(r,'LeftButton',false)=='step3' and t.a.step==1)
print('PASS: physical release only, one step, right-click ignored, clean attributes, idempotent re-arm')
t._emsClickBody='self:SetAttribute("macrotext","")'
abo._armMouseRoute(r,t)
assert(not click(r,'LeftButton',false) and not r.a.type1)
print('PASS: empty/channel-suppressed action does not reuse older macro')
local old=t
t=target(); abo._armMouseRoute(r,t); assert(click(r,'LeftButton',false)=='step1'); assert(old.a.step==1)
print('PASS: refresh points overlay to replacement target')
t.a.type=nil
local before=t.advanced
assert(not click(r,'LeftButton',false) and t.advanced==before)
print('PASS: retired target neither casts nor advances')
C_AddOns.GetAddOnMetadata=function() error("click route must not read GRIP version") end
for _, v in ipairs({"v2.4.25","v2.4.26","v2.4.27","v9.9.9","unknown"}) do
 version=v
 local route, newTarget=frame(),target()
 abo._armMouseRoute(route,newTarget)
 assert(click(route,'LeftButton',false)=='step1' and newTarget.advanced==1)
 assert(not click(route,'LeftButton',true) and newTarget.advanced==1)
end
C_AddOns=nil
local route,newTarget=frame(),target()
abo._armMouseRoute(route,newTarget)
assert(click(route,'LeftButton',false)=='step1')
print('PASS: compatible Retail click routes work without any GRIP version metadata')

local function fallback(targetButton)
 local r=frame()
 abo._armMouseRoute(r,targetButton)
 assert(r.a.type1=='click' and not r.a.aboMouseRoute and not r.pre)
end
local noBody=target(); noBody._emsClickBody=nil; fallback(noBody)
local blankBody=target(); blankBody._emsClickBody="  "; fallback(blankBody)
local nonMacro=target(); nonMacro.a.type="spell"; fallback(nonMacro)
local immutable=target(); immutable.SetAttribute=function() error("write rejected") end; fallback(immutable)
interface=16001; fallback(target())
interface=120107
print('PASS: incompatible button capabilities and Forever use the original fallback')

local function dropRoute()
 local over=frame()
 local r=frame()
 function r:SetScript(k,fn) self[k]=fn end
 r._gripActionButton={}
 abo._pulseOverlayGlow=function() end
 abo._installSkyridingRouteMouseScripts(r,over)
 return r
end
local isDragging,locked,drops=false,false,0
InCombatLockdown=function() return locked end
abo.IsDraggingSequence=function() return isDragging end
abo.DropSequenceOnButton=function(_,btn) assert(btn); isDragging=false; drops=drops+1 end
local function markDrop(r)
 isDragging=true
 r:OnMouseUp("LeftButton")
 assert(not isDragging)
end
local dt, dr=target(),dropRoute()
abo._armMouseRoute(dr,dt)
markDrop(dr)
assert(drops==1)
assert(not click(dr,'LeftButton',false) and dt.advanced==0 and not dr.a.aboMouseDropRelease)
assert(click(dr,'LeftButton',false)=='step1' and dt.advanced==1)
markDrop(dr)
assert(not click(dr,'RightButton',false) and dr.a.aboMouseDropRelease)
assert(not click(dr,'LeftButton',true) and not dr.a.aboMouseDropRelease)
assert(click(dr,'LeftButton',false)=='step2' and dt.advanced==2)
markDrop(dr)
local replacement=target()
abo._armMouseRoute(dr,replacement)
assert(not click(dr,'LeftButton',false) and replacement.advanced==0 and dt.advanced==2)
assert(click(dr,'LeftButton',false)=='step1')
locked=true
local set=dr.SetAttribute
function dr:SetAttribute(k,v) assert(not locked); set(self,k,v) end
markDrop(dr)
assert(not dr.a.aboMouseDropRelease)
locked=false
print('PASS: drag releases suppress only the same click, including mid-drop rearm; missing click does not block next press; no protected writes from drag hook in combat')