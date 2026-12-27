# 스토어 상품 그림(1024×1024). 저장소 맨 위에서 돌린다.
# - 패롯 넷: 앱 안 패롯 그림(assets/currency/parrot_coin_512.png)만 가운데에. 개수는 1·3·5·10.
#   캐릭터와 숫자는 넣지 않는다(사용자, 12-23). Play·앱스토어가 같은 그림을 쓴다.
# - Play는 제품 아이콘에 글자를 넣지 말라고 하고 32비트 PNG(512~1080, 1:1)만 받는다.
#   앱스토어는 투명 없는 PNG(1024)를 받는다 → .claude/store-iap-images 에 따로 둔다.
# - Play가 아이콘을 육각형으로 잘라 보여 줘서, 그림을 가운데 원 안에 둔다.
import os

from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageFont

APPLE = '.claude/store-iap-images'
OUT = 'store-assets/play/product-icons'
N = 1024
S = 2  # 두 배로 그려서 줄인다


def background():
    """위가 조금 더 파란 하늘색 바탕(전 그림과 같은 색)."""
    a, b = ImageColor.getrgb('#C9E5FF'), ImageColor.getrgb('#F0F8FF')
    out = Image.new('RGB', (N, N))
    d = ImageDraw.Draw(out)
    for y in range(N):
        t = min(max((y - 212) / 728, 0), 1)
        d.line([(0, y), (N, y)], fill=tuple(round(p + (q - p) * t) for p, q in zip(a, b)))
    return out


# 줄마다 놓을 개수(위에서 아래로)와 패롯 하나의 지름(Play, 앱스토어).
# 열 개짜리는 아래 두 귀퉁이가 Play 육각형에 잘려서 Play 것만 줄인다.
STACKS = {
    'coins_1': ((1,), 600, 640),
    'coins_3': ((1, 2), 370, 400),
    'coins_5': ((2, 3), 280, 310),
    'coins_10': ((1, 2, 3, 4), 188, 232),
}
APPLE_NAME = {
    'coins_1': 'coins_1_88', 'coins_3': 'coins_3_264',
    'coins_5': 'coins_5_440', 'coins_10': 'coins_10_880',
}
coin = Image.open('assets/currency/parrot_coin_512.png').convert('RGBA')
coin = coin.crop(coin.getbbox())



def stack(rows, size):
    d = size * S
    c = coin.resize((d, d), Image.LANCZOS)
    dx, dy = round(d * 0.94), round(d * 0.80)
    layer = Image.new('RGBA', (N * S, N * S))
    top = (N * S - (d + dy * (len(rows) - 1))) // 2
    dark = Image.new('RGBA', (d, d), (6, 60, 50, 90))
    for r, count in enumerate(rows):
        left = (N * S - (d + dx * (count - 1))) // 2
        for k in range(count):
            x, y = left + dx * k, top + dy * r
            # 겹치는 자리에서 뒤 패롯과 갈라 보이게 얇은 그림자를 깐다.
            edge = Image.new('RGBA', (N * S, N * S))
            edge.paste(dark, (x, y + round(d * 0.025)), c.getchannel('A'))
            layer.alpha_composite(edge.filter(ImageFilter.GaussianBlur(d * 0.03)))
            layer.alpha_composite(c, (x, y))
    out = background().convert('RGBA')
    out.alpha_composite(layer.resize((N, N), Image.LANCZOS))
    return out


for name, (rows, play, apple) in STACKS.items():
    stack(rows, play).save(f'{OUT}/{name}.png', optimize=True)
    stack(rows, apple).convert('RGB').save(
        f'{APPLE}/{APPLE_NAME[name]}.png', optimize=True)

bg = background().convert('RGBA')
art = Image.open('assets/icons/store_ads_removed.png').convert('RGBA')
art = art.resize((520, 520), Image.LANCZOS)
bg.alpha_composite(art, ((N - 520) // 2, (N - 520) // 2))
bg.save(f'{OUT}/remove_ads.png', optimize=True)

# 구독 넷. 결제 화면·앱 안 구독 줄과 같은 단계 그림(lib/features/settings/shared/store_badges.dart)
# 하나만 크게 둔다. 앵무새와 패롯을 넣으면 패롯 충전 상품과 똑같아 보인다(사용자, 12-23).
FONT = os.path.expanduser(
    '~/Development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
TIERS = {
    'sub_light': (0xf5ca, '#7DD3FC', '#0284C7'),
    'sub_plus': (0xf01d4, '#FCD34D', '#F59E0B'),
    'sub_pro': (0xf0306, '#A78BFA', '#6D28D9'),
    'sub_max': (0xf0372, '#E879F9', '#A21CAF'),
}
SIZE = 560
for name, (code, start, end) in TIERS.items():
    glyph = Image.new('L', (SIZE * 2, SIZE * 2), 0)
    ImageDraw.Draw(glyph).text((SIZE, SIZE), chr(code), 255, anchor='mm',
                               font=ImageFont.truetype(FONT, SIZE))
    glyph = glyph.crop(glyph.getbbox())
    # 왼쪽 위에서 오른쪽 아래로 흐르는 두 색(앱과 같다).
    a, b = ImageColor.getrgb(start), ImageColor.getrgb(end)
    w, h = glyph.size
    fill = Image.new('RGB', glyph.size)
    fill.putdata([
        tuple(round(p + (q - p) * (x / w + y / h) / 2) for p, q in zip(a, b))
        for y in range(h) for x in range(w)
    ])
    bg = background().convert('RGBA')
    bg.paste(fill, ((N - w) // 2, (N - h) // 2), glyph)
    bg.save(f'{OUT}/{name}.png', optimize=True)
