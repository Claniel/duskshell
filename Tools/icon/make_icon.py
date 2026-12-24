#!/usr/bin/env python3
"""Draws the icon: a terminal cursor that goes down like the sun. Own drawing, no font, no foreign shapes.

Writes three SVG files. `render.sh` turns them into the 1024 pictures from which Xcode makes all sizes.
"""
import pathlib

HERE = pathlib.Path(__file__).parent
HORIZON = 652
WIDTH, TOP = 252, 268
LEFT = 512 - WIDTH / 2


def picture(sky, sun, ground, halo, line, mirror, background=True):
    stops = lambda colours: "".join(f'<stop offset="{at}" stop-color="{c}" stop-opacity="{o}"/>' for at, c, o in colours)
    ground_ = f'<rect y="{HORIZON}" width="1024" height="{1024 - HORIZON}" fill="{ground}"/>' if background else ""
    sky_ = '<rect width="1024" height="1024" fill="url(#sky)"/>' if background else ""
    radius = 44
    sun_path = (f"M{LEFT} {HORIZON} V{TOP + radius} Q{LEFT} {TOP} {LEFT + radius} {TOP} H{LEFT + WIDTH - radius} "
                f"Q{LEFT + WIDTH} {TOP} {LEFT + WIDTH} {TOP + radius} V{HORIZON} Z")
    bars = "".join(
        f'<rect x="{LEFT + inset}" y="{HORIZON + y}" width="{WIDTH - 2 * inset}" height="{h}" rx="{h / 2}" fill="{mirror}" opacity="{o}"/>'
        for y, h, inset, o in ((48, 26, 8, 0.62), (106, 22, 34, 0.42), (158, 18, 62, 0.26), (206, 14, 90, 0.14)))
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="{HORIZON}" gradientUnits="userSpaceOnUse">{stops(sky)}</linearGradient>
<linearGradient id="sun" x1="0" y1="{TOP}" x2="0" y2="{HORIZON}" gradientUnits="userSpaceOnUse">{stops(sun)}</linearGradient>
<radialGradient id="halo" cx="512" cy="{HORIZON}" r="520" gradientUnits="userSpaceOnUse">{stops(halo)}</radialGradient>
<linearGradient id="line" x1="0" y1="0" x2="1024" y2="0" gradientUnits="userSpaceOnUse">{stops(line)}</linearGradient>
</defs>
{sky_}<rect width="1024" height="{HORIZON}" fill="url(#halo)"/>{ground_}
<path d="{sun_path}" fill="url(#sun)"/>
<rect y="{HORIZON - 7}" width="1024" height="14" fill="url(#line)"/>{bars}
</svg>
"""


SUN = [(0, "#FFE9C7", 1), (0.45, "#FFB48C", 1), (1, "#EE8E9E", 1)]
LINE = [(0, "#EE8E9E", 0.25), (0.28, "#EE8E9E", 1), (0.5, "#FFF0DA", 1), (0.72, "#EE8E9E", 1), (1, "#EE8E9E", 0.25)]
HALO = [(0, "#FFB48C", 0.55), (0.45, "#EE8E9E", 0.2), (1, "#EE8E9E", 0)]

pictures = {
    "icon": picture([(0, "#141C30", 1), (0.6, "#243056", 1), (1, "#4A4470", 1)], SUN, "#271E2C", HALO, LINE, "#FFB48C"),
    "icon-dark": picture([(0, "#0B1020", 1), (0.6, "#141C30", 1), (1, "#2C2A48", 1)], SUN, "#19131D", HALO, LINE, "#FFB48C"),
    # iOS colours this one by itself, so it only has light and shadow.
    "icon-tinted": picture([(0, "#000000", 1), (1, "#1C1C1C", 1)], [(0, "#FFFFFF", 1), (1, "#B8B8B8", 1)], "#000000",
                           [(0, "#FFFFFF", 0.3), (1, "#FFFFFF", 0)],
                           [(0, "#FFFFFF", 0.2), (0.5, "#FFFFFF", 1), (1, "#FFFFFF", 0.2)], "#C8C8C8"),
}
for name, svg in pictures.items():
    (HERE / f"{name}.svg").write_text(svg)
