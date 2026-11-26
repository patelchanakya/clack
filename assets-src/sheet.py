import sys
from PIL import Image
d=sys.argv[1]; out=sys.argv[2]
names=["key_round_black_up","key_round_black_down","key_pill_black_up","key_pill_black_down","key_pill_red_up","key_pill_red_down","typebars"]
ims=[Image.open(f"{d}/{n}.png") for n in names]
W=max(i.width for i in ims)+40; H=sum(i.height+20 for i in ims)+20
bg=Image.new("RGBA",(W,H),(222,223,227,255)); y=20
for i in ims: bg.alpha_composite(i,(20,y)); y+=i.height+20
bg.convert("RGB").save(out)
