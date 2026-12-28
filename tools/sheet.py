# 스크린샷 여러 장을 한 장으로: python3 tools/sheet.py crew1,guns 960 → tools/out/shots/sheet.png
import sys, os
from PIL import Image
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),'out/shots/')
n=sys.argv[1].split(','); w=int(sys.argv[2]) if len(sys.argv)>2 else 800; h=w*9//16
W=Image.new('RGB',(w*2,h*((len(n)+1)//2)))
for i,k in enumerate(n):
    W.paste(Image.open(D+k+'.png').convert('RGB').resize((w,h),Image.LANCZOS),((i%2)*w,(i//2)*h))
W.save(D+'sheet.png')
