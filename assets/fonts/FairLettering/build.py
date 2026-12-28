"""Draw the original, rounded display lettering for Sauce IT! signs.

Run from the project root with fonttools and skia-pathops. Then run
tools/Invoke-GodotCheck.ps1 -Script res://tools/bake_fair_lettering.gd
to pack the face for Godot. No desktop font or external outlines are used.
"""
import os
import re
import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

INITIAL = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
VOWEL = "ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ"
FINAL = " ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ"
PAIR = dict(zip("ㄲㄸㅃㅆㅉㄳㄵㄶㄺㄻㄼㄽㄾㄿㅀㅄ",
                "ㄱㄱ ㄷㄷ ㅂㅂ ㅅㅅ ㅈㅈ ㄱㅅ ㄴㅈ ㄴㅎ ㄹㄱ ㄹㅁ ㄹㅂ ㄹㅅ ㄹㅌ ㄹㅍ ㄹㅎ ㅂㅅ".split()))
MIXED = dict(zip("ㅘㅙㅚㅝㅞㅟㅢ", "ㅗㅏ ㅗㅐ ㅗㅣ ㅜㅓ ㅜㅔ ㅜㅣ ㅡㅣ".split()))


class Block:
    """Work in sign coordinates, y down. Union the brush strokes before export."""
    def __init__(self):
        self.ink = pathops.Path()

    def shape(self, points, radius=39):
        def ease(a, b):
            dx, dy = b[0] - a[0], b[1] - a[1]
            t = min(.5, radius / max(1, (dx*dx + dy*dy) ** .5))
            return a[0] + dx*t, a[1] + dy*t

        p = pathops.Path()
        p.moveTo(*ease(points[0], points[-1]))
        for i, pt in enumerate(points):
            nxt = points[(i + 1) % len(points)]
            p.quadTo(*pt, *ease(pt, nxt))
            p.lineTo(*ease(nxt, pt))
        p.close()
        if not p.clockwise:
            p.reverse()
        self.ink.addPath(p)

    def bar(self, x, y, right, base, radius=39):
        assert right > x and base > y, (x, y, right, base)
        self.shape([(x,y), (right,y), (right,base), (x,base)], radius)

    def oval(self, x, y, r, b, tx, ty):
        # Slightly squared bowls give the small counters extra room.
        def bowl(l, t, w, h):
            cx, cy = l + w/2, t + h/2
            u, v = w*.244, h*.244
            p = pathops.Path()
            p.moveTo(cx, t)
            for a, c, d, e in [(1,-1,1,0), (1,1,0,1), (-1,1,-1,0), (-1,-1,0,-1)]:
                p.quadTo(cx + (a*u if d else a*w/2), cy + (c*h/2 if d else c*v),
                         cx + a*w*.372, cy + c*h*.372)
                p.quadTo(cx + (a*w/2 if d else a*u), cy + (c*v if d else c*h/2),
                         cx + d*w/2, cy + e*h/2)
            p.close()
            return p
        w, h = r-x, b-y
        outer = bowl(x,y,w,h)
        inner = bowl(x+tx,y+ty,w-2*tx,h-2*ty)
        for p, direction in [(outer,True), (inner,False)]:
            if p.clockwise != direction:
                p.reverse()
            self.ink.addPath(p)

    def consonant(self, c, l, t, r, b, thick):
        w, h = r-l, b-t
        mid = (l+r)/2
        if c in PAIR:
            first, second = PAIR[c]
            gap = min(48, w*.082)
            self.consonant(first, l,t,mid-gap/2,b,thick*.88)
            self.consonant(second,mid+gap/2,t,r,b,thick*.88)
            return
        x = min(thick, w*.323)
        y = min(thick*.92, h*.384)
        if c in "ㄱㅋ":
            self.bar(l,t,r,t+y)
            if c == "ㅋ":
                m = t + h*.54
                self.bar(l,m-y*.32,r,m+y*.49)
            self.bar(r-x,t,r,b)
        elif c in "ㄴㄷㅌㅁ":
            if c == "ㅌ":
                y = min(y,h*.246)
                self.bar(l,(t+b-y)/2,r-6,(t+b+y)/2)
            if c != "ㄴ":
                self.bar(l,t,r,t+y)
            self.bar(l,t,l+x,b)
            self.bar(l,b-y,r,b)
            if c == "ㅁ":
                self.bar(r-x,t,r,b)
        elif c == "ㅇ":
            self.oval(l,t,r,b,min(x,w*.294),min(y,h*.325))
        elif c == "ㄹ":
            y = min(y,h*.232)
            m = (t+b)/2
            self.bar(l,t,r-7,t+y)
            self.bar(r-x-7,t,r-7,m+y/2)
            self.bar(l,m-y/2,r-7,m+y/2)
            self.bar(l,m-y/2,l+x,b)
            self.bar(l,b-y,r,b)
        elif c == "ㅂ":
            y = min(y,h*.278)
            self.bar(l,t,l+x,b)
            self.bar(r-x,t,r,b)
            self.bar(l,t+h*.22,r,t+h*.22+y*.92)
            self.bar(l,b-y,r,b)
        elif c == "ㅍ":
            y = min(y,h*.311)
            x = min(x,w*.236)
            self.bar(l,t,r,t+y)
            self.bar(l,b-y,r,b)
            for u in (l+w*.11,r-w*.11-x):
                self.bar(u,t,u+x,b)
        elif c in "ㅅㅈㅊ":
            if c == "ㅊ":
                self.bar(mid-.242*w,t,mid+.242*w,t+.175*h)
                t += .289*h
            if c != "ㅅ":
                y = min(y,(b-t)*.297)
                self.bar(l,t,r,t+y)
                t += y*.60
            h = b-t
            x = min(thick*.90,w*.36)
            # The forks flare at the baseline like cut sign-painter's paper.
            self.shape([(mid-x*.47,t), (mid+x*.47,t), (mid+x*.47,t+.21*h),
                        (r,t+.675*h), (r-.119*w,b), (mid,t+.48*h),
                        (l+.119*w,b), (l,t+.675*h), (mid-x*.47,t+.21*h)], 38)
        elif c == "ㅎ":
            self.bar(mid-.249*w,t,mid+.249*w,t+.174*h)
            self.bar(l,t+.244*h,r,t+.422*h)
            self.oval(l+w*.05,t+.485*h,r-w*.05,b,x*.84,min(y,h*.174))
        else:
            raise ValueError(c)

    def vertical(self, v, l,t,r,b,thick):
        w, h = r-l, b-t
        y = min(thick*.856,h*.259)
        split = v in "ㅐㅒㅔㅖ"
        x = min(thick,w*.36 if split else w*.50)
        if v == "ㅣ":
            self.bar(r-thick,t,r,b)
            return
        if split:
            self.bar(r-x,t,r,b)
            if v in "ㅐㅒ":
                r -= x*.64
                x = min(x,w*.335)
            else:
                r -= x+w*.155
        stem = l if v in "ㅏㅐㅑㅒ" else r-x
        self.bar(stem,t+(.022*h if split else 0),stem+x,b)
        arms = [.31,.635] if v in "ㅑㅒㅕㅖ" else [.474]
        for k in arms:
            self.bar(l,t+k*h-y/2,r,t+k*h+y/2)

    def horizontal(self, v, l,t,r,b,thick):
        w, h = r-l,b-t
        y = h if v == 'ㅡ' else min(h*.50,thick*.91)
        up = v in "ㅗㅛ"
        y0 = b-y if up else t
        self.bar(l,y0,r,y0+y)
        if v != "ㅡ":
            for k in ([.308,.692] if v in "ㅛㅠ" else [.5]):
                center = l+k*w
                self.bar(center-thick/2,t,center+thick/2,b,24)

    def syllable(self, char):
        i, k = divmod(ord(char)-0xac00,28)
        c, v, f = INITIAL[i//21], VOWEL[i%21], FINAL[k]
        final = k != 0
        bottom = 506 if f in "ㄹㄺㄻㄼㄽㄾㄿㅀㅌㅎㅊ" else (625 if f in "ㄱㄴ" else 555)
        if not final:
            bottom = 918
        thick = 140 if final else 161
        if v in "ㅗㅛㅜㅠㅡ":
            span = bottom-20
            band = min(thick*.89,span*.206) if v == "ㅡ" else span*(.317 if c in "ㅊㅈㅎ" else .36)
            split = bottom-band
            self.consonant(c,143,19,847,split-span*.086,thick)
            self.horizontal(v,38,split,948,bottom,thick)
        else:
            mixed = v in MIXED
            side = MIXED[v][1] if mixed else v
            left = {"ㅏ":610,"ㅑ":610,"ㅐ":524,"ㅒ":524,
                    "ㅓ":558,"ㅕ":558,"ㅔ":472,"ㅖ":472,"ㅣ":766}[side]
            right = 936 if side in "ㅏㅑ" else 898
            if mixed:
                main = MIXED[v][0]
                self.consonant(c,78,48,left-58,bottom*.565,thick*.85)
                self.horizontal(main,26,bottom*.64,left-29,bottom*.974,thick*.82)
            else:
                self.consonant(c,54 if side != "ㅣ" else 84,
                               42 if final else 128,left-(100 if side == "ㅣ" else 62),
                               bottom-(36 if final else 119),thick)
            self.vertical(side,left,18,right,bottom,thick)
        if final:
            self.consonant(f,117,bottom+56,882,948,149)

    def numeral(self, c):
        # Short, tabular counters keep a changing percent or floor number still.
        if c == "0":
            self.oval(40,101,612,866,173,166)
        elif c == "1":
            self.bar(255,116,429,850)
            self.bar(92,695,584,850)
            self.shape([(59,233),(263,116),(398,116),(301,260),(117,375)])
        elif c == "2":
            self.oval(45,101,603,584,167,145)
            self.shape([(46,702),(455,360),(532,501),(295,700),(607,700),(607,850),(46,850)])
            self.erase(20,337,384,586)
            self.shape([(46,702),(441,373),(510,503),(221,746)])
        elif c == "3":
            self.oval(53,101,580,554,157,138)
            self.oval(40,410,605,866,158,138)
            self.erase(22,302,302,669)
            self.bar(197,410,376,554)
        elif c == "4":
            self.shape([(217,116),(405,116),(207,554),(631,554),(631,699),(32,699),(32,545)])
            self.bar(369,255,538,854)
        elif c == "5":
            self.bar(60,117,586,266)
            self.bar(60,120,223,501)
            self.oval(40,341,610,866,166,146)
            self.erase(34,509,268,607)
        elif c == "6" or c == "9":
            self.oval(39,101,587,619,163,147)
            self.erase(198,304,617,632)
            self.bar(39,314,202,604)
            self.oval(39,359,604,866,163,141)
            if c == "9":
                self.ink = self.ink.transform(-1,0,0,-1,652,967)
        elif c == "7":
            self.shape([(40,117),(599,117),(599,262),(334,851),(138,851),(419,281),(40,281)])
        elif c == "8":
            self.oval(67,101,585,555,157,137)
            self.oval(36,410,616,866,161,142)
        elif c == "%":
            self.oval(38,94,418,501,119,115)
            self.oval(526,461,906,868,119,115)
            self.shape([(610,117),(755,117),(334,851),(189,851)])
        elif c == "/":
            self.shape([(334,51),(468,51),(161,930),(27,930)])
        elif c == "·":
            self.bar(89,396,259,566,85)

    def erase(self,l,t,r,b):
        mask = Block()
        mask.bar(l,t,r,b,10)
        self.ink = pathops.op(self.ink,mask.ink,pathops.PathOp.DIFFERENCE,clockwise=True)

    def glyph(self):
        self.ink.simplify()
        pen = TTGlyphPen(None)
        self.ink.transform(1,0,0,-1,0,854).draw(pen)
        return pen.glyph()

def build():
    with open('scripts/i18n/messages.gd', encoding='utf8') as source:
        chars = sorted(set(re.findall('[가-힣]',source.read())))
    glyphs = {'.notdef':TTGlyphPen(None).glyph(), 'space':TTGlyphPen(None).glyph()}
    cmap = {32:'space'}
    metrics = {'.notdef':(1000,0),'space':(328,0)}
    for ch in chars + list('0123456789%/·'):
        name = "uni%04X" % ord(ch)
        block = Block()
        if ch >= '가':
            block.syllable(ch)
            advance = 990
        else:
            block.numeral(ch)
            advance = {'%':944, '/':494, '·':348}.get(ch,652)
        char = block.glyph()
        glyphs[name] = char
        cmap[ord(ch)] = name
        metrics[name] = (advance, min(c[0] for c in char.coordinates))

    font = FontBuilder(1000,isTTF=True)
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap(cmap)
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics(metrics)
    font.setupHorizontalHeader(ascent=906,descent=-146)
    font.setupNameTable(dict(familyName="Sauce Fair",styleName="Bold",uniqueFontIdentifier="SauceFair-Bold 1",
                             fullName="Sauce Fair Bold",psName="SauceFair-Bold",version="Version 1.0"))
    font.setupOS2(sTypoAscender=906,sTypoDescender=-146,usWinAscent=906,usWinDescent=146,
                  usWeightClass=800,sCapHeight=812,sxHeight=600)
    font.setupPost()
    font.font.recalcTimestamp = False
    font.font["head"].created = font.font["head"].modified = 3849984000
    os.makedirs('../outputs/texas_signs',exist_ok=True)
    font.save('../outputs/texas_signs/SauceFair.ttf')
    print(len(chars), "hand-lettered syllable blocks")

if __name__ == '__main__':
    build()
