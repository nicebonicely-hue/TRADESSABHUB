local P=game:GetService("Players")local R=game:GetService("RunService")local U=game:GetService("UserInputService")local H=game:GetService("HttpService")
local L=P.LocalPlayer local FT=firetouchinterest local CF="TPSR6.json"
local FS=type(writefile)=="function"and type(readfile)=="function"
local c={r=12,on=true,vis=false,im=true,bk=false,x=24,y=110}
if FS and type(isfile)=="function"and isfile(CF)then local a,d=pcall(readfile,CF)if a and d then local o,t=pcall(H.JSONDecode,H,d)if o and type(t)=="table"then for k,v in pairs(t)do if c[k]~=nil and type(v)==type(c[k])then c[k]=v end end end end end
local g=Instance.new("ScreenGui")g.Name="TPSR"g.ResetOnSpawn=false g.IgnoreGuiInset=true g.DisplayOrder=9999 g.Parent=L:WaitForChild("PlayerGui")
local f=Instance.new("Frame")f.Size=UDim2.fromOffset(168,154)f.Position=UDim2.fromOffset(c.x,c.y)f.BackgroundColor3=Color3.fromRGB(22,22,27)f.BorderSizePixel=0 f.Active=true f.Parent=g
local co=Instance.new("UICorner")co.CornerRadius=UDim.new(0,8)co.Parent=f
local br=Instance.new("Frame")br.Size=UDim2.new(1,0,0,22)br.BackgroundColor3=Color3.fromRGB(33,33,41)br.BorderSizePixel=0 br.Parent=f
local cb=Instance.new("UICorner")cb.CornerRadius=UDim.new(0,8)cb.Parent=br
local tt=Instance.new("TextLabel")tt.Size=UDim2.new(1,-10,1,0)tt.Position=UDim2.fromOffset(9,0)tt.BackgroundTransparency=1 tt.Text="REACH - TPS"tt.TextXAlignment=Enum.TextXAlignment.Left tt.Font=Enum.Font.GothamBold tt.TextSize=11 tt.TextColor3=Color3.fromRGB(232,232,238)tt.Parent=br
local function nb(t,x,y,w,h,z)local q=Instance.new("TextButton")q.Size=UDim2.fromOffset(w,h)q.Position=UDim2.fromOffset(x,y)q.BackgroundColor3=Color3.fromRGB(42,42,52)q.BorderSizePixel=0 q.Font=Enum.Font.GothamBold q.TextSize=z q.TextColor3=Color3.fromRGB(240,240,245)q.Text=t q.Parent=f local k=Instance.new("UICorner")k.CornerRadius=UDim.new(0,6)k.Parent=q return q end
local mi=nb("-",8,28,32,28,18)local pl=nb("+",124,28,32,28,18)
local vl=Instance.new("TextLabel")vl.Size=UDim2.fromOffset(76,28)vl.Position=UDim2.fromOffset(44,28)vl.BackgroundColor3=Color3.fromRGB(14,14,17)vl.BorderSizePixel=0 vl.Font=Enum.Font.GothamBold vl.TextSize=14 vl.TextColor3=Color3.fromRGB(0,200,255)vl.Text=tostring(c.r)vl.Parent=f
local cv=Instance.new("UICorner")cv.CornerRadius=UDim.new(0,6)cv.Parent=vl
local tg=nb("",8,60,152,26,11)local vs=nb("",8,90,76,26,10)local im=nb("",88,90,72,26,10)
local bk=nb("",8,120,76,26,10)local sv=nb("GUARDAR",88,120,72,26,10)
local bx,ch,hp,ba,bz,hiton local ac,sc,cl=0,0,0
local function rf()
 vl.Text=tostring(c.r)
 tg.Text="ACTIVO: "..(c.on and"SI"or"NO")tg.TextColor3=c.on and Color3.fromRGB(80,255,130)or Color3.fromRGB(255,90,90)
 vs.Text="VER: "..(c.vis and"SI"or"NO")vs.TextColor3=c.vis and Color3.fromRGB(0,200,255)or Color3.fromRGB(150,150,160)
 im.Text="IMAN: "..(c.im and"SI"or"NO")im.TextColor3=c.im and Color3.fromRGB(80,255,130)or Color3.fromRGB(150,150,160)
 bk.Text="VOLVER: "..(c.bk and"SI"or"NO")bk.TextColor3=c.bk and Color3.fromRGB(255,190,70)or Color3.fromRGB(150,150,160)
end
rf()
local function save()c.x=f.Position.X.Offset c.y=f.Position.Y.Offset if FS then pcall(writefile,CF,H:JSONEncode(c))end end
local function kb()if bx and bx.Parent then bx:Destroy()end bx=nil end
local function ap()
 if not hp or not hp.Parent then return end
 if not c.on then kb()return end
 if not bx or not bx.Parent then
  bx=Instance.new("Part")bx.Name="ReachBox"bx.CanCollide=false bx.CanTouch=true bx.Massless=true bx.CastShadow=false
  bx.Color=Color3.fromRGB(0,200,255)bx.Size=Vector3.new(c.r,c.r,c.r)bx.CFrame=hp.CFrame
  local w=Instance.new("WeldConstraint")w.Part0=bx w.Part1=hp w.Parent=bx bx.Parent=ch
 end
 bx.Size=Vector3.new(c.r,c.r,c.r)bx.Transparency=c.vis and .6 or 1
end
local function fb()
 local be,bd=nil,9e9 local mc=L.Character local o=hp and hp.Position or Vector3.zero
 for _,d in ipairs(workspace:GetDescendants())do
  if d:IsA("BasePart")and d.Name:lower():find("ball")and(not mc or not d:IsDescendantOf(mc))then local q=(d.Position-o).Magnitude if q<bd then be,bd=d,q end end
 end
 return be
end
local function sb(n)
 if ba==n then return end
 if ba and ba.Parent and bz then ba.Size=bz end
 ba=n bz=n and n.Size or nil
 if ba then pcall(function()ba.CanTouch=true end)end
end
local function sd(o,p)local d=(o-p)*Vector3.new(1,0,1)if d.Magnitude<.1 then d=Vector3.new(0,0,1)end return d.Unit end
local function oc(n)ch=n hp=n:WaitForChild("HumanoidRootPart",10)ba=nil bz=nil kb()ap()end
if L.Character then oc(L.Character)end
L.CharacterAdded:Connect(oc)
local function sr(v)c.r=math.clamp(math.floor(v),1,1000)rf()ap()end
local function rp(b,fn)
 local hd=false
 b.InputBegan:Connect(function(i)
  if not(i.UserInputType.Name:find("MouseButton1")or i.UserInputType.Name=="Touch")then return end
  fn()hd=true
  task.spawn(function()local t=0 while hd do task.wait(.12)t=t+.12 if not hd then break end if t>=.3 then fn()end end end)
 end)
 b.InputEnded:Connect(function(i)
  if i.UserInputType.Name:find("MouseButton1")or i.UserInputType.Name=="Touch"then hd=false end
 end)
end
rp(mi,function()sr(c.r-1)end)rp(pl,function()sr(c.r+1)end)
tg.MouseButton1Click:Connect(function()c.on=not c.on rf()ap()save()end)
vs.MouseButton1Click:Connect(function()c.vis=not c.vis rf()ap()save()end)
im.MouseButton1Click:Connect(function()c.im=not c.im rf()save()end)
bk.MouseButton1Click:Connect(function()c.bk=not c.bk rf()save()end)
sv.MouseButton1Click:Connect(function()save()sv.Text="OK"task.delay(1,function()sv.Text="GUARDAR"end)end)
local dg,ds,sp
br.InputBegan:Connect(function(i)
 if not(i.UserInputType.Name:find("MouseButton1")or i.UserInputType.Name=="Touch")then return end
 dg=true ds=i.Position sp=f.Position
 i.Changed:Connect(function()if i.UserInputState==Enum.UserInputState.End then dg=false save()end end)
end)
U.InputChanged:Connect(function(i)if dg and(i.UserInputType.Name=="MouseMovement"or i.UserInputType.Name=="Touch")then local d=i.Position-ds f.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)end end)
local function hit()
 if not c.on or hiton or not hp or not hp.Parent or not ba or not ba.Parent then return end
 if hp.Anchored then return end
 local h=hp.Parent:FindFirstChildOfClass("Humanoid")if h and h.Health<=0 then return end
 local d=(hp.Position-ba.Position).Magnitude if d>c.r then return end
 hiton=true cl=os.clock()+.7
 local hm=hp.CFrame local dr=sd(hp.Position,ba.Position)
 hp.CFrame=CFrame.lookAt(ba.Position+dr*2.2+Vector3.new(0,2,0),ba.Position)
 if FT then pcall(FT,ba,hp,0)pcall(FT,ba,hp,1)end
 task.wait(.08)
 if FT and ba.Parent and hp.Parent then pcall(FT,ba,hp,0)pcall(FT,ba,hp,1)end
 task.wait(.08)
 if c.bk and hp.Parent then hp.CFrame=hm end
 hiton=false
end
U.InputBegan:Connect(function(i)
 if not(i.UserInputType.Name:find("MouseButton1")or i.UserInputType.Name=="Touch")then return end
 local a,s=f.AbsolutePosition,f.AbsoluteSize
 if i.Position.X>=a.X and i.Position.X<=a.X+s.X and i.Position.Y>=a.Y and i.Position.Y<=a.Y+s.Y then return end
 hit()
end)
R.Heartbeat:Connect(function(dt)
 if not c.on or not hp or not hp.Parent or not ch then return end
 sc=sc+dt if sc>=1.5 or not ba or not ba.Parent then sc=0 sb(fb())end
 if not ba or not ba.Parent then return end
 local d=(hp.Position-ba.Position).Magnitude
 local h=hp.Parent:FindFirstChildOfClass("Humanoid")
 local mv=h and h.MoveDirection.Magnitude>.1
 if c.im and not hiton and mv and ba.AssemblyLinearVelocity.Magnitude<35 and os.clock()>=cl and d<=c.r and d>3.4 and not hp.Anchored then
  local dr=sd(hp.Position,ba.Position)
  hp.CFrame=hp.CFrame:Lerp(CFrame.lookAt(ba.Position+dr*3.4+Vector3.new(0,2.2,0),ba.Position),math.clamp(dt*9,0,1))
 end
 if not FT then return end
 ac=ac+dt if ac<.08 then return end ac=0
 if d>c.r+15 then return end
 local bp=ba.Position
 for _,p in ipairs(ch:GetDescendants())do
  if p:IsA("BasePart")and(p.Position-bp).Magnitude<=c.r then pcall(FT,ba,p,0)pcall(FT,ba,p,1)end
 end
end)
print("[TPSR6] listo r="..c.r)
