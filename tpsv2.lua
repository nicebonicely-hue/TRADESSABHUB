local P=game:GetService("Players")
local R=game:GetService("RunService")
local U=game:GetService("UserInputService")
local H=game:GetService("HttpService")
local L=P.LocalPlayer
local FT=firetouchinterest
local CF="TPSR6.json"
local FS=type(writefile)=="function" and type(readfile)=="function"
local c={r=12,on=true,vis=false,im=true,bk=false,x=24,y=110}
if FS and type(isfile)=="function" and isfile(CF) then
 local a,d=pcall(readfile,CF)
 if a and d then
  local o,t=pcall(H.JSONDecode,H,d)
  if o and type(t)=="table" then
   for k,v in pairs(t) do if type(v)==type(c[k]) then c[k]=v end end
  end
 end
end
local rgb=Color3.fromRGB
local offset=UDim2.fromOffset
local function panel(kind,parent,x,y,w,h,color,radius)
 local obj=Instance.new(kind)
 obj.Size=offset(w,h)
 obj.Position=offset(x,y)
 obj.BackgroundColor3=color
 obj.BorderSizePixel=0
 local corner=Instance.new("UICorner")
 corner.CornerRadius=UDim.new(0,radius)
 corner.Parent=obj
 obj.Parent=parent
 return obj
end
local g=Instance.new("ScreenGui")
g.Name="TPSR"
g.ResetOnSpawn=false
g.IgnoreGuiInset=true
g.DisplayOrder=9999
g.Parent=L:WaitForChild("PlayerGui")
local f=panel("Frame",g,c.x,c.y,168,154,rgb(22,22,27),8)
f.Active=true
local br=panel("Frame",f,0,0,168,22,rgb(33,33,41),8)
local tt=Instance.new("TextLabel")
tt.Size=UDim2.new(1,-10,1,0)
tt.Position=offset(9,0)
tt.BackgroundTransparency=1
tt.Text="REACH - TPS"
tt.TextXAlignment=Enum.TextXAlignment.Left
tt.Font=Enum.Font.GothamBold
tt.TextSize=11
tt.TextColor3=rgb(232,232,238)
tt.Parent=br
local function nb(t,x,y,w,h,z)
 local q=panel("TextButton",f,x,y,w,h,rgb(42,42,52),6)
 q.Font=Enum.Font.GothamBold
 q.TextSize=z
 q.TextColor3=rgb(240,240,245)
 q.Text=t
 return q
end
local mi=nb("-",8,28,32,28,18)
local pl=nb("+",124,28,32,28,18)
local vl=panel("TextLabel",f,44,28,76,28,rgb(14,14,17),6)
vl.Font=Enum.Font.GothamBold
vl.TextSize=14
vl.TextColor3=rgb(0,200,255)
local tg=nb("",8,60,152,26,11)
local vs=nb("",8,90,76,26,10)
local im=nb("",88,90,72,26,10)
local bk=nb("",8,120,76,26,10)
local sv=nb("GUARDAR",88,120,72,26,10)
local bx,ch,hp,ba,bz,hiton
local ac,sc,cl=0,0,0
local function rf()
 vl.Text=tostring(c.r)
 tg.Text="ACTIVO: "..(c.on and "SI" or "NO")
 tg.TextColor3=c.on and rgb(80,255,130) or rgb(255,90,90)
 vs.Text="VER: "..(c.vis and "SI" or "NO")
 vs.TextColor3=c.vis and rgb(0,200,255) or rgb(150,150,160)
 im.Text="IMAN: "..(c.im and "SI" or "NO")
 im.TextColor3=c.im and rgb(80,255,130) or rgb(150,150,160)
 bk.Text="VOLVER: "..(c.bk and "SI" or "NO")
 bk.TextColor3=c.bk and rgb(255,190,70) or rgb(150,150,160)
end
rf()
local function save()
 c.x=f.Position.X.Offset
 c.y=f.Position.Y.Offset
 if FS then pcall(writefile,CF,H:JSONEncode(c)) end
end
local function kb()
 if bx and bx.Parent then bx:Destroy() end
 bx=nil
end
local function ap()
 if not hp or not hp.Parent then return end
 if not c.on then kb() return end
 if not bx or not bx.Parent then
  bx=Instance.new("Part")
  bx.Name="ReachBox"
  bx.CanCollide=false
  bx.CanTouch=true
  bx.Massless=true
  bx.CastShadow=false
  bx.Color=rgb(0,200,255)
  bx.Size=Vector3.new(c.r,c.r,c.r)
  bx.CFrame=hp.CFrame
  local w=Instance.new("WeldConstraint")
  w.Part0=bx
  w.Part1=hp
  w.Parent=bx
  bx.Parent=ch
 end
 bx.Size=Vector3.new(c.r,c.r,c.r)
 bx.Transparency=c.vis and .6 or 1
end
local function fb()
 local be,bd=nil,9e9
 local o=hp.Position
 for _,d in ipairs(workspace:GetDescendants()) do
  if d:IsA("BasePart") and d.Name:lower():find("ball") and not d:IsDescendantOf(ch) then
   local q=(d.Position-o).Magnitude
   if q<bd then be,bd=d,q end
  end
 end
 return be
end
local function sb(n)
 if ba==n then return end
 if ba and ba.Parent and bz then ba.Size=bz end
 ba=n
 bz=n and n.Size or nil
 if ba then pcall(function() ba.CanTouch=true end) end
end
local function clear()
 hiton=nil
 hp,ch,ba,bz=nil,nil,nil,nil
 ac,sc,cl=0,0,0
 kb()
end
local function oc(n)
 clear()
 ch=n
 local root=n:WaitForChild("HumanoidRootPart",10)
 if ch~=n or L.Character~=n then return end
 hp=root
 ap()
end
L.CharacterRemoving:Connect(function(n) if n==ch then clear() end end)
L.CharacterAdded:Connect(oc)
if L.Character then oc(L.Character) end
local function sr(v)
 c.r=math.clamp(math.floor(v),1,1000)
 rf()
 ap()
end
local function pointer(i)
 return i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch
end
local function rp(b,fn)
 local hd=false
 b.InputBegan:Connect(function(i)
  if not pointer(i) then return end
  fn()
  hd=true
  task.spawn(function()
   local t=0
   while hd do
    task.wait(.12)
    t=t+.12
    if hd and t>=.3 then fn() end
   end
  end)
 end)
 b.InputEnded:Connect(function(i) if pointer(i) then hd=false end end)
end
rp(mi,function() sr(c.r-1) end)
rp(pl,function() sr(c.r+1) end)
tg.MouseButton1Click:Connect(function() c.on=not c.on rf() ap() save() end)
vs.MouseButton1Click:Connect(function() c.vis=not c.vis rf() ap() save() end)
im.MouseButton1Click:Connect(function() c.im=not c.im rf() save() end)
bk.MouseButton1Click:Connect(function() c.bk=not c.bk rf() save() end)
sv.MouseButton1Click:Connect(function()
 save()
 sv.Text="OK"
 task.delay(1,function() sv.Text="GUARDAR" end)
end)
local dg,ds,sp
br.InputBegan:Connect(function(i)
 if not pointer(i) then return end
 dg=true
 ds=i.Position
 sp=f.Position
 i.Changed:Connect(function()
  if i.UserInputState==Enum.UserInputState.End then dg=false save() end
 end)
end)
U.InputChanged:Connect(function(i)
 if dg and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then
  local d=i.Position-ds
  f.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)
 end
end)

-- Solo girar sobre el eje vertical. Mantener la altura actual del personaje.
local function flat(v)
 return Vector3.new(v.X,0,v.Z)
end
local function target(root,ball,radius,alpha)
 local pos=root.Position
 local delta=flat(ball.Position-pos)
 local distance=delta.Magnitude
 if distance<.1 then return nil end
 local direction=delta.Unit
 local nextPos=pos+direction*((distance-radius)*alpha)
 return CFrame.lookAt(nextPos,nextPos+direction)
end
local function alive()
 if not c.on or not ch or ch~=L.Character or not hp or hp.Parent~=ch then return end
 local h=ch:FindFirstChildOfClass("Humanoid")
 if h and h.Health>0 then return h end
end
local function movable(h)
 if not h or hp.Anchored or h.Sit or h.PlatformStand then return false end
 local state=h:GetState()
 local states=Enum.HumanoidStateType
 return state==states.Running or state==states.RunningNoPhysics
  or state==states.Jumping or state==states.Freefall or state==states.Landed
end
local function touch(ball,part)
 if FT then
  pcall(FT,ball,part,0)
  pcall(FT,ball,part,1)
 end
end
local function hit()
 if hiton or not movable(alive()) or not ba or not ba.Parent then return end
 if (hp.Position-ba.Position).Magnitude>c.r then return end
 local root,ball=hp,ba
 local home=root.CFrame
 local goal=target(root,ball,2.2,1)
 local token={}
 hiton=token
 cl=os.clock()+.7
 if goal then root.CFrame=goal end
 touch(ball,root)
 task.wait(.08)
 if hiton~=token then return end
 if root==hp and movable(alive()) and ball.Parent and ba==ball then
  touch(ball,root)
 end
 task.wait(.08)
 if hiton~=token then return end
 hiton=nil
 if goal and c.bk and root==hp and movable(alive()) then
  local pos=Vector3.new(home.X,root.Position.Y,home.Z)
  local look=flat(home.LookVector)
  if look.Magnitude>.001 then root.CFrame=CFrame.lookAt(pos,pos+look.Unit) end
 end
end
U.InputBegan:Connect(function(i,processed)
 if processed or not pointer(i) then return end
 local a,s=f.AbsolutePosition,f.AbsoluteSize
 if i.Position.X>=a.X and i.Position.X<=a.X+s.X and i.Position.Y>=a.Y and i.Position.Y<=a.Y+s.Y then return end
 hit()
end)
R.Heartbeat:Connect(function(dt)
 local h=alive()
 if not h then return end
 sc=sc+dt
 if sc>=1.5 or not ba or not ba.Parent then sc=0 sb(fb()) end
 if not ba or not ba.Parent then return end
 local diff=ba.Position-hp.Position
 local d=diff.Magnitude
 if c.im and not hiton and h.MoveDirection.Magnitude>.1 and ba.AssemblyLinearVelocity.Magnitude<35
  and os.clock()>=cl and d<=c.r and flat(diff).Magnitude>3.4 and movable(h) then
  local goal=target(hp,ba,3.4,math.clamp(dt*9,0,1))
  if goal then hp.CFrame=goal end
 end
 if not FT then return end
 ac=ac+dt
 if ac<.08 then return end
 ac=0
 if d>c.r+15 then return end
 local bp=ba.Position
 for _,p in ipairs(ch:GetDescendants()) do
  if p:IsA("BasePart") and (p.Position-bp).Magnitude<=c.r then touch(ba,p) end
 end
end)
print("[TPSR6] listo r="..c.r)
