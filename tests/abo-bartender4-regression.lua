local path = arg[1]
local NS = {ActionBarOverrides={}}
local abo = NS.ActionBarOverrides
local callbacks, hookCounts, keys, n = {}, {}, {}, 0
local lab = { RegisterCallback = function(owner, event, fn)
    assert(owner == abo)
    callbacks[event] = fn
    n = n + 1
end }
LibStub = function(name)
    if name == "LibActionButton-1.0" then return lab end
    return {GetLocale=function() return {} end}
end
local loaded = false
C_AddOns = {IsAddOnLoaded=function(name) return loaded and name=="Bartender4" end}
GetBindingKey = function(command) return keys[command] end
hooksecurefunc = function(obj, method, hook)
    local orig = obj[method]
    obj[method] = function(...) orig(...); hook(...) end
    hookCounts[method]=(hookCounts[method] or 0)+1
end
local function frame(name, slot)
    local f={ action=777, current=slot, kind="action", bar={config={enabled=true}} }
    function f:GetName() return name end
    function f:GetAttribute(k) if k=="statehidden" then return self.hidden end end
    function f:GetAction() return self.kind,self.current end
    function f:GetParent() return self.bar end
    return f
end
assert(loadfile(path.."/ActionBarOverrides/ButtonScanner.lua"))("addon",NS)
assert(loadfile(path.."/ActionBarOverrides/Bindings.lua"))("addon",NS)
assert(loadfile(path.."/ActionBarOverrides/Visuals.lua"))("addon",NS)
ActionButton1 = {GetName=function() return "ActionButton1" end,action=1}
BT4Button145 = frame("BT4Button145",145)
BT4Button157 = frame("BT4Button157",157)
BT4Button169 = frame("BT4Button169",169)
BT4Button171 = frame("BT4Button171",171)
BT4Button121 = frame("BT4Button121",121)
BT4PetButton1 = frame("BT4PetButton1",1)
BT4Button171.hidden=true
assert(abo:GetActionButtons()[1].frame == ActionButton1)
loaded = true
local buttons = abo:GetActionButtons()
assert(#buttons==3 and buttons[1].frame==BT4Button145 and buttons[3].frame==BT4Button169)
assert(abo._getCanonicalButtonID(BT4Button145)=="page:13:1")
assert(abo._getCanonicalButtonID("MultiBar5Button1")=="page:13:1")
BT4Button1 = frame("BT4Button1",25)
BT4Button1.action=1
assert(abo._getButtonSlot(BT4Button1)==25)
assert(abo._getCanonicalButtonID(BT4Button1)=="main:1")
keys["CLICK BT4Button1:Keybind"]="Q"
keys["CLICK BT4Button1:LeftButton"]="W"
keys["ACTIONBUTTON1"]="W"
keys["CLICK BT4Button145:Keybind"]="E"
keys["MULTIACTIONBAR5BUTTON1"]="R"
local target={ GetName=function() return "GRIPEMS_Test" end }
abo._ensureSV=function() return {enabled=true} end
abo.GetDefaults=function() return {} end
abo._resolveAssignedOverride=function() end
abo._resolveSequenceFromActionSlot=function(slot)
    if slot==25 or slot==145 then return {seqName="test",source="macro"} end
end
abo._getVariantButtonMap=function() return {plain=target} end
local row,stats=abo:BuildMatrix()
assert(stats.keys==4 and #row==4)
assert(row[1].key=="Q" and row[1].slot==25 and row[2].key=="W")
assert(row[3].key=="E" and row[4].key=="R" and row[4].slot==145)
assert(not row[1].bartenderInherited and row[2].bartenderInherited)
assert(not row[3].bartenderInherited and row[4].bartenderInherited)
local attrs, refs, driver = {}, {}, {}
function driver:SetAttribute(k,v) attrs[k]=v end
function driver:GetAttribute(k) return attrs[k] end
function driver:GetFrameRef(k) return refs[k] end
function driver:ClearBindings() self.binds={} end
function driver:SetBindingClick(priority,key,frame,button)
    assert(frame==target and button=="LeftButton")
    self.binds[key]=priority
end
abo.EnsureDriver=function() return driver end
SecureHandlerSetFrameRef=function(_,k,v) refs[k]=v end
SecureHandlerExecute=function(obj,s)
    local compile=loadstring or load
    return assert(compile("return function(self) "..s.." end"))()(obj)
end
abo._writeMatrixToDriver(row)
abo._applyDriverNow()
assert(driver.binds.Q==false and driver.binds.W==true and driver.binds.E==false and driver.binds.R==true)
attrs.aboCurrentState="suspend"
abo._applyDriverNow()
assert(next(driver.binds)==nil)
attrs.aboCurrentState=nil
abo._getSlotOverrides=function() return {BT4Button1={buttonName="BT4Button1",seqName="test",slot=1}} end
abo._splitAssignmentStorageKey=function(k) return nil,k end
abo._findActionButtonInfoForAssignment=function() return {frame=BT4Button1} end
local restore=abo:BuildPreparedNormalContextMatrix()
assert(#restore==2 and restore[1].key=="Q" and not restore[1].bartenderInherited)
assert(restore[2].key=="W" and restore[2].bartenderInherited)
abo._writeMatrixToDriver(restore)
abo._applyDriverNow()
assert(driver.binds.Q==false and driver.binds.W==true)
print("PASS: prepared normal bar preserves inherited Bartender priority after skyriding")
BT4Button1.current=37
local paged=abo:BuildMatrix()
assert(#paged==2 and paged[1].slot==145)
BT4Button1.kind, BT4Button1.current = "custom", 25
assert(abo._getButtonSlot(BT4Button1)==nil)
BT4Button1.kind, BT4Button1.current = "action", 0
assert(abo._getButtonSlot(BT4Button1)==nil)
BT4Button145.bar.config.enabled=false
assert(abo._getButtonSlot(BT4Button145)==nil)
BT4Button145.bar.config.enabled=true
local count=0
abo.pluginEnabled=true
abo.ScheduleRefresh=function(_,reason,delay) assert(reason=="bartender4" and delay==0.05); count=count+1 end
local noop=function() end
local bars={EnableBar=noop,DisableBar=noop,ReassignBindings=noop,ApplyConfig=noop}
Bartender4={GetModule=function() return bars end,ActionBar={UpdateButtons=noop}}
abo:InstallBartenderRefreshHooks()
abo:InstallBartenderRefreshHooks()
assert(n==1 and hookCounts.UpdateButtons==1)
bars:ReassignBindings()
Bartender4.ActionBar:UpdateButtons()
assert(count==2)
callbacks.OnButtonUpdate("OnButtonUpdate",BT4Button145)
callbacks.OnButtonUpdate("OnButtonUpdate",BT4Button145)
callbacks.OnButtonUpdate("OnButtonUpdate",ActionButton1)
assert(count==2)
BT4Button145.current=146
callbacks.OnButtonUpdate("OnButtonUpdate",BT4Button145)
assert(count==3)
abo.pluginEnabled=false
bars:DisableBar()
assert(count==3)
print("PASS: optional provider, hidden/custom buttons, current page, canonical assignments, direct and inherited keys, refresh lifecycle")
