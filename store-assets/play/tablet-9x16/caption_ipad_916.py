# iPad 13" 캡션: 아이폰과 같은 구도(제목 2줄·부제·흰 테두리 화면이 아래로 넘침), 2064x2752
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
RAW, OUT = sys.argv[1], sys.argv[2]
W, H = 2016, 3584  # 9:16(Play 태블릿)
FONT = "/System/Library/Fonts/AppleSDGothicNeo.ttc"
BLUE, LIGHT, NAVY = (0,100,255), (243,248,253), (11,35,64)
k = 2752 / 2868.0  # 글자 크기는 App Store판과 같게 #                       # 아이폰 1320x2868 기준값을 높이로 맞춘다
t = 1.25                             # 넓은 화면이라 글자를 조금 키운다
items = [
    ("01-home.png",        "좋아하는 영상이\n나만의 교재가 됩니다", "오늘 할 연습을 앵무새가 챙겨 줘요"),
    ("02-captions.png",    "영상에 자막이\n저절로 붙어요",         "원문·발음·뜻을 한 줄씩 나란히"),
    ("03-shadowing.png",   "한 문장씩 듣고\n소리 내어 따라 말해요", "익숙해질수록 단계가 올라가요"),
    ("04-add-sentence.png","한 칸만 적으면\n나머지는 AI가",        "뜻·발음·원문을 대신 채워 줘요"),
    ("05-study-start.png", "따라 말할지,\n반복해 들을지",          "오늘 방식을 고르고 바로 시작해요"),
    ("06-clips.png",       "영상은 폴더에\n정리해 둬요",           "자막까지 같이 저장돼요"),
    ("07-sentences.png",   "내 문장이\n차곡차곡 쌓여요",           "연습할수록 익숙함 단계가 올라가요"),
    ("08-review.png",      "잊을 때쯤\n다시 물어봐요",             "복습 단계에 맞춰 단어를 꺼내 줘요"),
    ("09-community.png",   "남의 문장도\n내 것으로",               "저장해서 바로 연습해요"),
    ("10-wallet.png",      "패롯으로\nAI 기능을 써요",             "광고를 보거나 구독해서 채워요"),
]
import os
head = ImageFont.truetype(FONT, int(96*k*t), index=2)
sub  = ImageFont.truetype(FONT, int(46*k*t), index=1)
for i, (name, cap, subt) in enumerate(items):
    p = os.path.join(RAW, name)
    if not os.path.exists(p): print("없음", name); continue
    dark = (i % 2 == 0)
    bg, fg = (BLUE,(255,255,255)) if dark else (LIGHT, NAVY)
    sfg = (205,226,255) if dark else (96,118,145)
    shot = Image.open(p).convert("RGB")
    canvas = Image.new("RGB",(W,H),bg); d = ImageDraw.Draw(canvas); y = int(170*k)
    for ln in cap.split("\n"):
        bb = d.textbbox((0,0), ln, font=head)
        d.text(((W-(bb[2]-bb[0]))/2-bb[0], y), ln, font=head, fill=fg); y += int(124*k*t)
    y += int(22*k*t)
    bb = d.textbbox((0,0), subt, font=sub)
    d.text(((W-(bb[2]-bb[0]))/2-bb[0], y), subt, font=sub, fill=sfg)
    sw = int(W*0.90); sh = int(shot.height*sw/shot.width)
    small = shot.resize((sw,sh), Image.LANCZOS)
    pad, r = int(18*k), int(56*k); fw, fh = sw+pad*2, sh+pad*2
    frame = Image.new("RGB",(fw,fh),(255,255,255))
    im = Image.new("L",(sw,sh),0); ImageDraw.Draw(im).rounded_rectangle([0,0,sw,sh], radius=r, fill=255)
    frame.paste(small,(pad,pad),im)
    mask = Image.new("L",(fw,fh),0)
    ImageDraw.Draw(mask).rounded_rectangle([0,0,fw,fh], radius=r+pad, fill=255)
    top,left = y + int(46*k*t) + sub.size + int(60*k), (W-fw)//2
    s_img = Image.new("RGBA",(W,H),(0,0,0,0))
    ImageDraw.Draw(s_img).rounded_rectangle([left,top+int(20*k),left+fw,top+fh+int(20*k)],
        radius=r+pad, fill=(0,20,50, 90 if dark else 55))
    canvas = Image.alpha_composite(canvas.convert("RGBA"),
        s_img.filter(ImageFilter.GaussianBlur(int(34*k)))).convert("RGB")
    canvas.paste(frame,(left,top),mask)
    canvas.save(os.path.join(OUT, name),"PNG")
    print(name, "top", top, "보이는 높이", H-top, "/", fh)
