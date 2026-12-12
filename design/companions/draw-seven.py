#!/usr/bin/env python3
"""Draws the seven hand-drawn companions (see README.md). Usage: python3 draw-seven.py <out-dir>"""
import sys, os

O = "#4A1D37"      # outline
EYE = "#3A1830"
BLUSH = "#F4A6B8"
SW = 1.7


def S(fill, sw=SW):
    return f'fill="{fill}" stroke="{O}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round"'


def L(sw=1.4, color=O):
    return f'fill="none" stroke="{color}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round"'


def mirror(inner):
    return f'<g transform="matrix(-1 0 0 1 176 0)">{inner}</g>'


def both(inner):
    return inner + mirror(inner)


def eyes(y=76, dx=18, rx=4.3, ry=5.4):
    out = ""
    for x in (88 - dx, 88 + dx):
        out += f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{EYE}"/>'
        out += f'<circle cx="{x + 1.3}" cy="{y - 1.9}" r="1.5" fill="#FFFFFF"/>'
    return out


def blush(y=87, dx=31, color=BLUSH, rx=6.5, ry=4):
    return "".join(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{color}"/>' for x in (88 - dx, 88 + dx))


def smile(y=86, w=8):
    return f'<path d="M{88 - w / 2} {y} q{w / 2} {w * 0.45} {w} 0" {L()}/>'


def wmouth(y=86, w=9):
    h = w / 4
    return f'<path d="M{88 - w / 2} {y} q{h} 3 {2 * h} 0 q{h} 3 {2 * h} 0" {L()}/>'


def nose(y=81, w=5.5, color=O):
    return (f'<path d="M{88 - w / 2} {y} h{w} q-{w * 0.2} {w * 0.62} -{w / 2} {w * 0.62} '
            f'q-{w * 0.3} 0 -{w / 2} -{w * 0.62}z" fill="{color}" stroke="{color}" stroke-width="0.8" stroke-linejoin="round"/>')


BODY = "M66 98 C53 110 48 130 55 139 C62 147 114 147 121 139 C128 130 123 110 110 98 Z"


def body(fill, d=BODY):
    return f'<path d="{d}" {S(fill)}/>'


def belly(fill, cy=126, rx=18, ry=17):
    return f'<ellipse cx="88" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}"/>'


def hind_feet(fill, cx=25, cy=141, rx=11, ry=7):
    return "".join(f'<ellipse cx="{x}" cy="{cy}" rx="{rx}" ry="{ry}" {S(fill)}/>' for x in (88 - cx, 88 + cx))


def front_legs(fill, cap=None, top=116, bottom=143):
    out = ""
    b = bottom
    for x in (77, 89):
        if fill != "none":
            out += f'<path d="M{x} {top + 4} V{b - 6} Q{x} {b} {x + 5} {b} Q{x + 10} {b} {x + 10} {b - 6} V{top + 4} Z" fill="{fill}"/>'
        if cap:
            out += f'<path d="M{x} {b - 9} V{b - 6} Q{x} {b} {x + 5} {b} Q{x + 10} {b} {x + 10} {b - 6} V{b - 9} Z" fill="{cap}"/>'
        out += f'<path d="M{x} {top} V{b - 6} Q{x} {b} {x + 5} {b} Q{x + 10} {b} {x + 10} {b - 6} V{top}" {S("none")}/>'
    return out


def tube(d, fill, width=3.2):
    return (f'<path d="{d}" {L(width + 2 * SW)}/>'
            f'<path d="{d}" {L(width, fill)}/>')


def svg(inner, defs=""):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="176" height="176" viewBox="0 0 176 176">'
            + (f"<defs>{defs}</defs>" if defs else "") + inner + "</svg>\n")


# ---------------------------------------------------------------- squirrel
def squirrel():
    R, C, CAP, NUT = "#D9824F", "#FFF1DC", "#8A5A3C", "#C6905F"
    tail = ("M106 143 C132 151 161 136 161 104 C161 76 151 54 133 52 C117 50 108 63 114 73 "
            "C119 81 130 79 130 71 C137 84 135 100 123 110 C114 118 108 128 106 143 Z")
    head = '<ellipse cx="88" cy="74" rx="42" ry="35"'
    defs = (f'<clipPath id="t"><path d="{tail}"/></clipPath>'
            f'<clipPath id="h">{head}/></clipPath>')
    ear = (f'<path d="M51 52 C47 38 51 27 58 23 C67 29 74 38 77 46 Z" {S(R)}/>'
           f'<path d="M56 46 C54 38 56 33 59 30 C64 34 68 39 70 44 Z" fill="{BLUSH}"/>')
    o = f'<path d="{tail}" fill="{R}"/>'
    o += (f'<g clip-path="url(#t)"><path d="M104 90 C110 80 118 86 124 78 C130 86 137 78 143 85 '
          f'C149 79 156 87 163 82 L164 40 L104 40 Z" fill="{C}"/></g>')
    o += f'<path d="{tail}" {S("none")}/>'
    o += both(ear)
    o += body(R) + belly(C) + hind_feet(R)
    o += f'{head} fill="{R}"/>'
    o += f'<g clip-path="url(#h)"><ellipse cx="88" cy="99" rx="31" ry="21" fill="{C}"/></g>'
    o += f'{head} {S("none")}/>'
    o += eyes(75, 19) + blush(87, 31) + nose(82) + f'<path d="M88 85.4 v1.2" {L()}/>' + wmouth(86.6)
    # acorn held in both paws
    o += f'<path d="M79.5 115 C79.5 125 84 131 88 132.5 C92 131 96.5 125 96.5 115 Z" {S(NUT)}/>'
    o += f'<path d="M77 115.5 C76 105.5 100 105.5 99 115.5 C99 117.5 77 117.5 77 115.5 Z" {S(CAP)}/>'
    o += f'<path d="M88 108 v-3.5" {L(1.7)}/>'
    o += both(f'<ellipse cx="75.5" cy="121" rx="5.6" ry="4.4" transform="rotate(-24 75.5 121)" {S(R)}/>')
    return svg(f'<g transform="translate(-7 0)">{o}</g>', defs)


# ---------------------------------------------------------------- pig
def pig():
    P, D, LIGHT = "#F9C3CF", "#EF93A8", "#FCDDE4"
    ear = (f'<path d="M50 55 C43 40 46 29 53 25 C63 28 73 36 77 47 Z" {S(P)}/>'
           f'<path d="M54.5 47 C51 38 53 33 56 30.5 C62 33.5 67 39 70 45 Z" fill="{D}"/>')
    o = tube("M119 135 C127 137 135 133 135 126 C135 119 144 118 145 125 C146 131 139 133 138 128", P, 3)
    o += both(ear)
    o += body(P) + belly(LIGHT, 127, 17, 15) + hind_feet(P)
    o += both(f'<path d="M53.5 143.5 q9.5 6 19 0 q-2 4.5 -9.5 4.5 q-7.5 0 -9.5 -4.5z" fill="{D}"/>')
    o += hind_feet("none")
    o += front_legs(P, D)
    o += f'<ellipse cx="88" cy="74" rx="44" ry="36" {S(P)}/>'
    o += eyes(72, 22) + blush(86, 32, "#F196AC")
    o += f'<ellipse cx="88" cy="84.5" rx="13.5" ry="9.5" {S(D)}/>'
    o += both(f'<ellipse cx="83.3" cy="84.5" rx="1.9" ry="2.9" fill="{EYE}"/>')
    o += smile(97.5, 8)
    return svg(o)


# ---------------------------------------------------------------- donkey
def donkey():
    G, C, M = "#B9B3C2", "#FFF1DC", "#7E768C"
    head = '<ellipse cx="88" cy="73" rx="43" ry="36"'
    defs = f'<clipPath id="h">{head}/></clipPath>'
    ear = (f'<ellipse cx="60" cy="31" rx="10" ry="25" transform="rotate(-13 60 31)" {S(G)}/>'
           f'<ellipse cx="60.5" cy="33" rx="4.8" ry="17" transform="rotate(-13 60.5 33)" fill="{C}"/>')
    o = tube("M116 134 C128 136 138 132 144 124", G, 2.6)
    o += f'<path d="M143 127 C146 116 158 116 158 126 C158 134 148 137 143 127 Z" {S(M)}/>'
    o += both(ear)
    o += body(G) + belly(C) + hind_feet(M)
    o += front_legs(G, M)
    o += f'{head} fill="{G}"/>'
    o += f'<g clip-path="url(#h)"><ellipse cx="88" cy="101" rx="35" ry="22" {S(C)}/></g>'
    o += f'{head} {S("none")}/>'
    o += (f'<path d="M73 45 C69 33 78 26 86 31 C91 24 103 27 103 38 C108 42 104 50 97 48 '
          f'C94 53 86 52 84 47 C80 51 74 50 73 45 Z" {S(M)}/>')
    o += eyes(71, 21) + blush(82, 33)
    o += both(f'<ellipse cx="81.5" cy="93" rx="1.7" ry="2.5" fill="{EYE}"/>')
    o += smile(100, 9)
    return svg(o, defs)


# ---------------------------------------------------------------- otter
def otter():
    B, C, DARK = "#A9765A", "#FFF1DC", "#8A5A45"
    ear = (f'<circle cx="51" cy="50" r="8.5" {S(B)}/>'
           f'<circle cx="52" cy="51" r="4.2" fill="{DARK}"/>')
    o = f'<path d="M106 133 C124 124 151 124 159 134 C163 141 155 147 144 147 C130 148 116 147 106 145 Z" {S(B)}/>'
    o += both(ear)
    o += body(B) + belly(C, 125, 20, 18) + hind_feet(B)
    o += f'<ellipse cx="88" cy="73" rx="44" ry="35" {S(B)}/>'
    o += f'<ellipse cx="88" cy="89" rx="21" ry="13" fill="{C}"/>'
    o += eyes(72, 22) + blush(84, 33)
    o += nose(81.5, 8.5) + f'<path d="M88 86.6 v1.8" {L()}/>' + wmouth(88.2, 10)
    o += both(f'<path d="M68.5 90 L59.5 89.4 M68.8 93.2 L60.5 95.6" {L(1.1)}/>')
    o += both(f'<ellipse cx="82" cy="114" rx="6.8" ry="5.2" transform="rotate(-18 82 114)" {S(B)}/>')
    return svg(o)


# ---------------------------------------------------------------- alpaca
def cloud(circles, fill):
    out = "".join(f'<circle cx="{x}" cy="{y}" r="{r}" {S(fill)}/>' for x, y, r in circles)
    out += "".join(f'<circle cx="{x}" cy="{y}" r="{r - SW / 2 + 0.05}" fill="{fill}"/>' for x, y, r in circles)
    return out


def alpaca():
    C, F, SC, SCD = "#FFF1DC", "#EBCBB0", "#EF6E8E", "#D9577A"
    ear = (f'<ellipse cx="65" cy="31" rx="6" ry="12.5" transform="rotate(-24 65 31)" {S(C)}/>'
           f'<ellipse cx="65.5" cy="32" rx="2.8" ry="8" transform="rotate(-24 65.5 32)" fill="{BLUSH}"/>')
    o = hind_feet(F, 20, 147, 9.5, 6)
    o += cloud([(69, 125, 12), (62, 137, 11), (73, 144, 9.5), (88, 146, 10), (103, 144, 9.5),
                (114, 137, 11), (107, 125, 12), (88, 132, 18)], C)
    o += front_legs(F, None, 133, 149)
    o += cloud([(88, 100, 13), (81, 110, 11), (95, 110, 11)], C)
    o += both(ear)
    o += cloud([(67, 49, 11.5), (61, 62, 11.5), (66, 76, 11.5), (80, 84, 11.5), (96, 84, 11.5),
                (110, 76, 11.5), (115, 62, 11.5), (109, 49, 11.5), (88, 63, 27)], C)
    o += cloud([(77, 33, 10.5), (88, 27, 12.5), (99, 33, 10.5), (88, 39, 11.5)], C)
    o += f'<ellipse cx="88" cy="66" rx="21.5" ry="17" {S(F)}/>'
    o += eyes(63, 11.5, 3.7, 4.7) + blush(71, 15.5, BLUSH, 4, 2.6)
    o += f'<path d="M85.8 68.6 q2.2 2 4.4 0 M88 69.7 v2.8" {L(1.3)}/>' + wmouth(72.5, 7)
    o += f'<path d="M96 104 L99.5 126 L109.5 124 L106 102 Z" {S(SC)}/>'
    o += f'<path d="M101.3 121 l0.8 4.4 M104.7 120.4 l0.8 4.4" {L(1.1, SCD)}/>'
    o += f'<path d="M69 96 C79 104 97 104 107 96 L108.5 105 C97 114 79 114 67.5 105 Z" {S(SC)}/>'
    return svg(o)


# ---------------------------------------------------------------- capybara
def capybara():
    SND, MUZ, ORG, LEAF, LIGHT = "#C9966B", "#A9765A", "#F59A4A", "#7DB36B", "#DDB48E"
    ear = (f'<ellipse cx="55" cy="45" rx="7" ry="6" transform="rotate(-30 55 45)" {S(SND)}/>'
           f'<ellipse cx="55.6" cy="45.8" rx="3.4" ry="2.8" transform="rotate(-30 55.6 45.8)" fill="{MUZ}"/>')
    wide = "M64 98 C50 110 45 130 53 139 C60 147 116 147 123 139 C131 130 126 110 112 98 Z"
    o = both(ear)
    o += body(SND, wide) + belly(LIGHT, 127, 19, 16) + hind_feet(MUZ, 27)
    o += front_legs(SND, MUZ)
    o += f'<rect x="43" y="40" width="90" height="67" rx="31" ry="30" {S(SND)}/>'
    o += f'<rect x="64" y="80" width="48" height="23" rx="11.5" {S(MUZ)}/>'
    o += both(f'<ellipse cx="81.5" cy="87.5" rx="1.7" ry="2.3" fill="{EYE}"/>')
    o += smile(94.5, 8)
    o += eyes(69, 25) + blush(81, 35)
    o += f'<circle cx="88" cy="31" r="10.5" {S(ORG)}/>'
    o += f'<path d="M82.5 27 q1.6 -3 4.6 -3.6" {L(1.3, "#FFD9A8")}/>'
    o += f'<path d="M88.5 21.5 C91 14.5 98 14 101 16.5 C99 22.5 93 24 88.5 21.5 Z" {S(LEAF)}/>'
    return svg(o)


# ---------------------------------------------------------------- unicorn
def unicorn():
    Wt, LIL, H, HD, R, V = "#FFFFFF", "#EFE6F5", "#F7B544", "#D9932A", "#EF6E8E", "#C9A7E0"
    head = '<ellipse cx="88" cy="74" rx="43" ry="36"'
    mane = ("M112 44 C136 40 150 58 142 74 C152 82 150 100 137 105 C143 114 132 123 120 117 "
            "C112 104 110 62 112 44 Z")
    tail = ("M112 136 C124 116 150 118 156 134 C159 144 150 151 141 146 C144 153 132 156 125 149 "
            "C118 152 108 146 112 136 Z")
    defs = (f'<clipPath id="h">{head}/></clipPath>'
            f'<clipPath id="m"><path d="{mane}"/></clipPath>'
            f'<clipPath id="t"><path d="{tail}"/></clipPath>'
            f'<clipPath id="b"><path d="{BODY}"/></clipPath>')
    ear = (f'<path d="M51 54 C45 39 49 28 56 25 C65 29 73 37 77 47 Z" {S(Wt)}/>'
           f'<path d="M55.5 47 C52.5 38 54.5 33 57.5 30.5 C63 34 67.5 39 70 45 Z" fill="{BLUSH}"/>')
    o = f'<path d="{mane}" fill="{R}"/>'
    o += (f'<g clip-path="url(#m)"><path d="M128 44 C142 56 136 70 138 80 C142 92 134 100 132 112" '
          f'{L(7, V)}/></g>')
    o += f'<path d="{mane}" {S("none")}/>'
    o += f'<path d="{tail}" fill="{R}"/>'
    o += f'<g clip-path="url(#t)"><path d="M118 142 C128 126 144 128 152 140" {L(7, V)}/></g>'
    o += f'<path d="{tail}" {S("none")}/>'
    o += both(ear)
    o += f'<path d="{BODY}" fill="{Wt}"/>'
    o += f'<g clip-path="url(#b)"><ellipse cx="88" cy="150" rx="40" ry="16" fill="{LIL}"/></g>'
    o += f'<path d="{BODY}" {S("none")}/>'
    o += hind_feet(V) + front_legs(Wt, V)
    o += f'<path d="M81.5 41 L88 11.5 L94.5 41 Z" {S(H)}/>'
    o += f'<path d="M84.6 31.5 l6.2 -3.4 M83.4 38 l8.8 -4.6 M86.2 24.6 l3.4 -1.9" {L(1.2, HD)}/>'
    o += f'{head} fill="{LIL}"/>'
    o += f'<g clip-path="url(#h)"><ellipse cx="88" cy="68" rx="45" ry="37" fill="{Wt}"/></g>'
    o += f'{head} {S("none")}/>'
    o += (f'<path d="M67 46 C70 34 88 30 101 36 C110 40 112 50 105 56 C104 50 98 46 92 48 '
          f'C93 55 86 60 78 57 C81 53 78 48 72 51 C67 52 65 49 67 46 Z" {S(R)}/>')
    o += (f'<path d="M82 37.5 C91 32.5 104 37 107 47.5 C103 43.5 97 41.5 91 43.5 C89.5 40.5 86 38.5 82 37.5 Z" '
          f'{S(V)}/>')
    o += eyes(77, 19) + blush(88, 31) + smile(87, 8)
    return svg(o, defs)


ANIMALS = {"squirrel": squirrel, "pig": pig, "donkey": donkey, "otter": otter,
           "alpaca": alpaca, "capybara": capybara, "unicorn": unicorn}

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in ANIMALS.items():
        with open(os.path.join(out, f"{name}.svg"), "w") as f:
            f.write(fn())
    print("wrote", ", ".join(ANIMALS))
