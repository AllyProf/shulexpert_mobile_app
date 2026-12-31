"""Generate the ShuleXpert explorer models with Blender.

Usage:
  blender --background --python tools/create_explorer_models.py -- <project> <countries.geojson>
"""
import bpy
import bmesh
import json
import math
import os
import random
import sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = args[0] if args else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GEO = args[1] if len(args) > 1 else os.path.join(os.environ.get("TEMP", ""), "shule_countries.geojson")
OUT = os.path.join(ROOT, "assets", "models")
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(7)

with open(GEO, "r", encoding="utf-8") as f:
    world = json.load(f)

countries = []
for feature in world["features"]:
    props = feature["properties"]
    geom = feature["geometry"]
    polys = [geom["coordinates"]] if geom["type"] == "Polygon" else geom["coordinates"]
    rings = [p[0] for p in polys]
    countries.append({
        "name": props.get("NAME_EN") or props.get("NAME") or props.get("ADMIN"),
        "continent": props.get("CONTINENT"),
        "lat": props.get("LABEL_Y", 0),
        "lon": props.get("LABEL_X", 0),
        "rings": rings,
    })

with open(os.path.join(ROOT, "assets", "data", "world_atlas.json"), "w", encoding="utf-8") as f:
    json.dump([
        {
            "name": c["name"],
            "continent": c["continent"],
            "lat": round(c["lat"] or 0, 2),
            "lon": round(c["lon"] or 0, 2),
            "rings": [[[round(x, 2), round(y, 2)] for x, y, *rest in r] for r in c["rings"]],
        }
        for c in countries
    ], f, separators=(",", ":"), ensure_ascii=False)

bounds = []
for c in countries:
    for r in c["rings"]:
        xs = [p[0] for p in r]
        ys = [p[1] for p in r]
        bounds.append((min(xs), max(xs), min(ys), max(ys), r, c["continent"]))


def land(lat, lon):
    for x0, x1, y0, y1, r, continent in bounds:
        if x0 <= lon <= x1 and y0 <= lat <= y1:
            inside = False
            j = len(r) - 1
            for i in range(len(r)):
                xi, yi = r[i][0], r[i][1]
                xj, yj = r[j][0], r[j][1]
                if (yi > lat) != (yj > lat):
                    if lon < (xj - xi) * (lat - yi) / (yj - yi) + xi:
                        inside = not inside
                j = i
            if inside:
                return continent or "land"
    return None


def linear(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


materials = {}


def material(color):
    color = color.lstrip("#")
    if color in materials:
        return materials[color]
    m = bpy.data.materials.new("color_" + color)
    m.use_nodes = True
    rgb = [linear(int(color[i:i + 2], 16) / 255) for i in (0, 2, 4)]
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = 0.72
    m.diffuse_color = (*rgb, 1)
    materials[color] = m
    return m


parts = {}
current = "main"


def part(name):
    global current
    current = name


def add(verts, faces, color, colors=None):
    p = parts.setdefault(current, {"v": [], "f": [], "c": []})
    offset = len(p["v"])
    p["v"].extend([tuple(v) for v in verts])
    for i, face in enumerate(faces):
        p["f"].append(tuple(offset + k for k in face))
        p["c"].append(colors[i] if colors else color)


def sphere(c, r, color, seg=16, rings=10, deform=None, face_color=None):
    if isinstance(r, (int, float)):
        r = (r, r, r)
    verts = []
    coords = []
    for i in range(rings + 1):
        theta = math.pi * i / rings
        for j in range(seg):
            phi = 2 * math.pi * j / seg
            x = math.sin(theta) * math.cos(phi)
            y = math.sin(theta) * math.sin(phi)
            z = math.cos(theta)
            d = deform(x, y, z) if deform else 1
            verts.append((c[0] + r[0] * x * d, c[1] + r[1] * y * d, c[2] + r[2] * z * d))
            coords.append((x, y, z))
    faces = []
    cols = []
    for i in range(rings):
        for j in range(seg):
            a = i * seg + j
            b = i * seg + (j + 1) % seg
            d = (i + 1) * seg + j
            e = (i + 1) * seg + (j + 1) % seg
            if i == 0:
                face = (a, d, e)
            elif i == rings - 1:
                face = (a, d, b)
            else:
                face = (a, d, e, b)
            faces.append(face)
            if face_color:
                theta = math.pi * (i + 0.5) / rings
                phi = 2 * math.pi * (j + 0.5) / seg
                cols.append(face_color(
                    math.sin(theta) * math.cos(phi),
                    math.sin(theta) * math.sin(phi),
                    math.cos(theta),
                ))
    add(verts, faces, color, cols if face_color else None)


def box(c, s, color, rot=0):
    x, y, z = c
    a, b, h = [v / 2 for v in s]
    verts = []
    for dx, dy, dz in [
        (-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
        (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1),
    ]:
        px, py = dx * a, dy * b
        verts.append((
            x + px * math.cos(rot) - py * math.sin(rot),
            y + px * math.sin(rot) + py * math.cos(rot),
            z + dz * h,
        ))
    faces = [
        (0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
        (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
    ]
    add(verts, faces, color)


def tube(a, b, r1, r2, color, seg=10):
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
    u = axis.cross(ref).normalized()
    v = axis.cross(u).normalized()
    verts = []
    for center, r in ((a, r1), (b, r2)):
        for j in range(seg):
            t = 2 * math.pi * j / seg
            verts.append(center + r * (math.cos(t) * u + math.sin(t) * v))
    faces = [tuple(reversed(range(seg))), tuple(range(seg, 2 * seg))]
    for j in range(seg):
        k = (j + 1) % seg
        faces.append((j, k, seg + k, seg + j))
    add(verts, faces, color)


def cyl(x, y, z, r, h, color, top=None, seg=12):
    tube((x, y, z), (x, y, z + h), r, r if top is None else top, color, seg)


def ring(c, major, minor, color, seg=32, sides=6, tilt=0):
    verts, faces = [], []
    for i in range(seg):
        t = 2 * math.pi * i / seg
        for j in range(sides):
            p = 2 * math.pi * j / sides
            rr = major + minor * math.cos(p)
            x = rr * math.cos(t)
            y = rr * math.sin(t)
            z = minor * math.sin(p)
            verts.append((
                c[0] + x,
                c[1] + y * math.cos(tilt) - z * math.sin(tilt),
                c[2] + y * math.sin(tilt) + z * math.cos(tilt),
            ))
    for i in range(seg):
        for j in range(sides):
            faces.append((
                i * sides + j,
                ((i + 1) % seg) * sides + j,
                ((i + 1) % seg) * sides + (j + 1) % sides,
                i * sides + (j + 1) % sides,
            ))
    add(verts, faces, color)


def path(points, radius, color, seg=8):
    for i in range(len(points) - 1):
        tube(points[i], points[i + 1], radius, radius, color, seg)
        if 0 < i:
            sphere(points[i], radius, color, 6, 4)


def pyramid(x, y, z, w, h, color):
    verts = [
        (x - w / 2, y - w / 2, z), (x + w / 2, y - w / 2, z),
        (x + w / 2, y + w / 2, z), (x - w / 2, y + w / 2, z),
        (x, y, z + h),
    ]
    add(verts, [(0, 3, 2, 1), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], color)


def roof(x, y, z, w, d, h, color):
    verts = [
        (x-w/2, y-d/2, z), (x+w/2, y-d/2, z),
        (x+w/2, y+d/2, z), (x-w/2, y+d/2, z),
        (x-w/2, y, z+h), (x+w/2, y, z+h),
    ]
    add(verts, [
        (0, 3, 2, 1), (0, 1, 5, 4), (3, 4, 5, 2),
        (0, 4, 3), (1, 2, 5),
    ], color)


def tree(x, y, s=1, color="3E8E4F", z=0):
    cyl(x, y, z, .07*s, .45*s, "795548", seg=6)
    cyl(x, y, z+.25*s, .30*s, .65*s, color, top=.01, seg=7)
    cyl(x, y, z+.52*s, .22*s, .50*s, color, top=.01, seg=7)


def acacia(x, y, s=1, z=0):
    tube((x, y, z), (x+.05*s, y, z+.65*s), .07*s, .04*s, "795548", 6)
    tube((x+.03*s, y, z+.4*s), (x-.25*s, y, z+.72*s), .04*s, .03*s, "795548", 6)
    sphere((x, y, z+.78*s), (.52*s, .38*s, .13*s), "5D8A3C", 10, 5)


def base(color="78A85A", r=1.65):
    previous = current
    part("base")
    cyl(0, 0, -.22, r, .22, "8D6E4C", seg=24)
    cyl(0, 0, -.03, r, .05, color, seg=24)
    part(previous)


def house(x, y, s=1, wall="F3E5C8", roof_color="B55239", z=0):
    box((x, y, z+.25*s), (.55*s, .45*s, .5*s), wall)
    roof(x, y, z+.5*s, .65*s, .55*s, .28*s, roof_color)
    box((x, y-.228*s, z+.14*s), (.13*s, .015*s, .28*s), "6D4C41")
    box((x+.16*s, y-.228*s, z+.31*s), (.11*s, .015*s, .11*s), "64B5C6")


def mountain(x, y, r, h, color="7D806C", snow=False):
    cyl(x, y, 0, r, h, color, top=.015, seg=9)
    if snow:
        cyl(x, y, h*.68, r*.32, h*.32, "F5F5F0", top=.01, seg=9)


def cloud(x, y, z, s=1, color="F4F6F8"):
    for dx, dz, r in [(-.25, 0, .22), (0, .08, .30), (.27, 0, .21)]:
        sphere((x+dx*s, y, z+dz*s), (r*s, r*.7*s, r*.65*s), color, 8, 5)


models = {}


def save_model(name, fn):
    global parts, current
    parts = {}
    current = "main"
    random.seed(11)
    fn()
    models[name] = parts


def earth_color(x, y, z):
    lat = math.degrees(math.asin(max(-1, min(1, z))))
    lon = math.degrees(math.atan2(y, x))
    if abs(lat) > 72:
        return "EAF2F2"
    c = land(lat, lon)
    if c is None:
        return "236FB5"
    if c == "Antarctica":
        return "EAF2F2"
    if 15 < lat < 30 and -10 < lon < 55:
        return "D8BD7A"
    return {
        "Africa": "78A94E",
        "Asia": "91AA55",
        "Europe": "6FA85B",
        "North America": "6EAA58",
        "South America": "4F9C4C",
        "Oceania": "B7A45E",
    }.get(c, "78A94E")


def globe():
    sphere((0, 0, 0), 1, "236FB5", 48, 28, face_color=earth_color)


save_model("earth", globe)


def planet(colors, craters=False, rings=False, spot=False):
    def build():
        def color(x, y, z):
            band = int((z + 1) * 5 + .35 * math.sin(x * 5 + y * 3)) % len(colors)
            if spot and y < -.5 and -.35 < z < -.05 and -.45 < x < .15:
                return "B65D3D"
            return colors[band]

        def deform(x, y, z):
            if not craters:
                return 1
            return 1 + .025 * math.sin(11*x + 3*z) * math.cos(9*y - 4*z)

        sphere((0, 0, 0), 1, colors[0], 28, 16, deform=deform, face_color=color)
        if craters:
            for i in range(12):
                z = random.uniform(-.8, .8)
                t = random.uniform(0, 2*math.pi)
                q = math.sqrt(1-z*z)
                n = Vector((q*math.cos(t), q*math.sin(t), z))
                tube(n*.96, n*1.015, .12, .09, colors[-1], 8)
        if rings:
            part("rings")
            ring((0, 0, 0), 1.45, .07, "D8C49A", 48, 4, tilt=.35)
            ring((0, 0, 0), 1.62, .10, "BCA77E", 48, 4, tilt=.35)
            ring((0, 0, 0), 1.80, .04, "E5D5B0", 48, 4, tilt=.35)
    return build


save_model("sun", planet(["FFB300", "FFC107", "FFA000", "FFCA28"]))
save_model("mercury", planet(["9E9890", "AAA49B", "8C867F", "77716B"], craters=True))
save_model("venus", planet(["E6C88E", "DDBB7D", "EDD5A5", "D5AE70"]))
save_model("mars", planet(["C7653D", "D47748", "B95738", "A94E35"], craters=True))
save_model("jupiter", planet(["D8B995", "F0DFC4", "B9825B", "E5CBA9", "C99D76"], spot=True))
save_model("saturn", planet(["E5D3A5", "D4BE8C", "EEDDB5", "CDB27F"], rings=True))
save_model("uranus", planet(["9EDDE0", "AEE5E5", "8FD2D8"]))
save_model("neptune", planet(["315FC4", "3D70D2", "294FAF", "477BD8"]))
save_model("moon", planet(["C5C5C2", "B5B5B2", "D0D0CC", "969694"], craters=True))
save_model("titan", planet(["D99B45", "E0A650", "CC8D3C"]))
save_model("europa", planet(["E8E2D2", "D8CBB5", "F1EBDD", "BFA68C"]))


def star():
    sphere((0, 0, 0), .65, "FFF1B0", 16, 10)
    for d in [(1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1),
              (.6,.6,.5),(-.6,.6,-.5),(.6,-.6,-.5),(-.6,-.6,.5)]:
        v = Vector(d).normalized()
        tube(v*.35, v*1.25, .32, .01, "FFD54F", 6)


save_model("star", star)


def galaxy():
    sphere((0, 0, 0), (.48, .48, .22), "FFF0C2", 16, 8)
    for arm in range(3):
        for i in range(65):
            t = i / 65
            a = arm * 2 * math.pi / 3 + t * 5.2
            r = .18 + t * 1.45
            x = r * math.cos(a) + random.uniform(-.12, .12)
            y = r * math.sin(a) + random.uniform(-.12, .12)
            z = random.uniform(-.08, .08) * (1-t*.6)
            color = ["FFE6A3", "D7B8F3", "9DB8F5", "F0A6D0"][min(3, int(t*4))]
            sphere((x, y, z), random.uniform(.035, .09)*(1.2-t*.5), color, 5, 3)


save_model("galaxy", galaxy)


def solar_system():
    part("Sun")
    sphere((0, 0, 0), .38, "FFC107", 16, 10)
    data = [
        ("Mercury", .58, .07, "A7A098"),
        ("Venus", .76, .11, "E5C58E"),
        ("Earth", .98, .12, "2E78C2"),
        ("Mars", 1.19, .09, "C7653D"),
        ("Jupiter", 1.48, .22, "D8B995"),
        ("Saturn", 1.91, .17, "E5D3A5"),
        ("Uranus", 2.25, .13, "9EDDE0"),
        ("Neptune", 2.52, .13, "315FC4"),
    ]
    for i, (name, orbit, radius, color) in enumerate(data):
        part("orbits")
        ring((0, 0, 0), orbit, .008, "8C96AA", 64, 3)
        part(name)
        a = i * 2.25 + .3
        p = (orbit*math.cos(a), orbit*math.sin(a), 0)
        sphere(p, radius, color, 12, 8)
        if name == "Saturn":
            ring(p, .26, .025, "CDBB91", 24, 4, tilt=.3)


save_model("solar_system", solar_system)


# Human anatomy. Front of the body faces negative Y.
def skeleton():
    part("skeleton")
    bone = "EDE3C8"
    sphere((0, 0, 1.65), (.20, .22, .25), bone, 14, 10)
    box((0, -.10, 1.43), (.22, .20, .10), bone)
    for s in (-1, 1):
        sphere((s*.075, -.198, 1.67), (.055, .025, .06), "403A35", 8, 6)
    for i in range(17):
        z = .12 + i*.078
        cyl(0, .06, z, .055, .06, bone, seg=8)
    for i in range(6):
        z = 1.25 - i*.085
        w = .25 + .06*math.sin(i/5*math.pi)
        for s in (-1, 1):
            pts = []
            for j in range(7):
                a = j/6*math.pi
                pts.append((s*w*math.sin(a), .06*math.cos(a)-.16*math.sin(a*.5)**2, z-.035*j/6))
            path(pts, .022, bone, 6)
    tube((0, -.17, .78), (0, -.17, 1.27), .035, .035, bone)
    for s in (-1, 1):
        tube((0, -.04, 1.32), (s*.38, 0, 1.28), .035, .035, bone)
        tube((s*.38, 0, 1.27), (s*.52, 0, .83), .045, .035, bone)
        tube((s*.52, -.025, .80), (s*.62, -.02, .40), .027, .022, bone)
        tube((s*.55, .035, .80), (s*.66, .03, .40), .025, .02, bone)
        sphere((s*.65, 0, .32), (.07, .035, .10), bone, 8, 5)
        sphere((s*.13, 0, .08), (.15, .11, .16), bone, 10, 6)
        tube((s*.15, 0, .02), (s*.17, 0, -.55), .05, .04, bone)
        sphere((s*.17, -.025, -.58), (.065, .05, .06), bone, 8, 5)
        tube((s*.15, 0, -.62), (s*.16, 0, -1.12), .038, .03, bone)
        tube((s*.21, .01, -.62), (s*.21, .01, -1.12), .022, .02, bone)
        sphere((s*.18, -.07, -1.17), (.08, .16, .045), bone, 8, 5)


def muscles():
    part("muscles")
    red, dark = "B94B45", "9F3938"
    sphere((0, 0, 1.65), (.19, .20, .25), "C98D72", 12, 8)
    tube((0, 0, 1.30), (0, 0, 1.45), .09, .08, red)
    for s in (-1, 1):
        sphere((s*.16, -.02, 1.12), (.19, .15, .17), red, 12, 8)
        sphere((s*.40, 0, 1.23), (.14, .13, .15), dark, 10, 6)
        tube((s*.41, 0, 1.18), (s*.52, 0, .83), .10, .065, red)
        tube((s*.53, 0, .80), (s*.64, 0, .40), .075, .04, dark)
        sphere((s*.65, 0, .31), (.065, .04, .10), "C98D72", 8, 5)
        for i in range(3):
            sphere((s*.09, -.08, .88-i*.14), (.09, .09, .075), red if i % 2 == 0 else dark, 8, 6)
        tube((s*.16, 0, .02), (s*.17, 0, -.54), .14, .08, red)
        tube((s*.17, 0, -.61), (s*.18, 0, -1.10), .095, .045, dark)
        sphere((s*.18, -.07, -1.16), (.08, .16, .05), "C98D72", 8, 5)
    sphere((0, .07, .65), (.25, .12, .55), dark, 12, 8)


def heart_shape(c=(0, 0, 0), s=1):
    x, y, z = c
    sphere((x-.10*s, y, z+.10*s), (.23*s, .20*s, .25*s), "C62828", 12, 8)
    sphere((x+.11*s, y, z+.08*s), (.22*s, .20*s, .24*s), "B71C1C", 12, 8)
    tube((x, y, z+.05*s), (x+.08*s, y-.02*s, z-.43*s), .28*s, .03*s, "C62828", 12)
    path([(x-.08*s,y,z+.25*s),(x-.08*s,y,z+.48*s),(x+.10*s,y,z+.55*s),(x+.22*s,y,z+.40*s)], .065*s, "E05252")
    tube((x+.16*s,y+.03*s,z+.2*s),(x+.25*s,y+.03*s,z+.48*s),.06*s,.06*s,"3F6FB5")


def lungs(c=(0, 0, 0), s=1):
    x, y, z = c
    tube((x,y,z+.15*s),(x,y,z+.65*s),.06*s,.06*s,"D9B8A5")
    for side in (-1, 1):
        tube((x,y,z+.25*s),(x+side*.22*s,y,z+.10*s),.045*s,.04*s,"D9B8A5")
        sphere((x+side*.28*s,y,z),(.23*s,.17*s,.48*s),"E99A9A",14,10)


def brain(c=(0, 0, 0), s=1):
    x, y, z = c
    for side in (-1, 1):
        sphere((x+side*.22*s,y,z),(.30*s,.43*s,.30*s),"E8B0B5",18,12,
               deform=lambda a,b,d: 1+.045*math.sin(15*a+4*b)*math.cos(13*d+5*b))
    sphere((x,y+.30*s,z-.20*s),(.28*s,.18*s,.15*s),"D99BA5",10,6)
    tube((x,y+.12*s,z-.15*s),(x,y+.12*s,z-.48*s),.10*s,.07*s,"D9A0A5")


def stomach(c=(0, 0, 0), s=1):
    x, y, z = c
    path([(x-.15*s,y,z+.55*s),(x-.15*s,y,z+.25*s)],.07*s,"D98C78")
    sphere((x+.08*s,y,z+.12*s),(.30*s,.20*s,.32*s),"D98272",14,10)
    sphere((x,y,z-.15*s),(.38*s,.21*s,.22*s),"D98272",14,10)
    tube((x-.28*s,y,z-.15*s),(x-.48*s,y,z-.02*s),.13*s,.07*s,"C96F63")


def body():
    skeleton()
    muscles()
    part("brain")
    brain((0, 0, 1.67), .38)
    part("heart")
    heart_shape((.04, -.10, 1.05), .30)
    part("lungs")
    lungs((0, 0, 1.04), .52)
    part("liver")
    sphere((-.13, -.08, .72), (.20, .13, .10), "8E4938", 12, 8)
    part("stomach")
    stomach((.13, -.09, .68), .30)
    part("intestines")
    for i in range(4):
        path([(-.16,-.10,.48-i*.09),(.16,-.10,.48-i*.09),(.18,-.10,.44-i*.09)], .045, "D9A078", 6)
    part("kidneys")
    for s in (-1, 1):
        sphere((s*.17,.10,.57),(.07,.06,.12),"8F3D45",10,6)


save_model("human_body", body)
save_model("skeleton", skeleton)
save_model("muscles", muscles)
save_model("heart", lambda: heart_shape())
save_model("lungs", lambda: lungs())
save_model("brain", lambda: brain())
save_model("stomach", lambda: stomach())


def elephant(x, y, s=1):
    c = "8D9296"
    sphere((x,y,.55*s),(.42*s,.25*s,.30*s),c,12,8)
    sphere((x+.38*s,y,.68*s),(.22*s,.20*s,.23*s),c,10,8)
    for side in (-1,1):
        sphere((x+.30*s,y+side*.23*s,.70*s),(.18*s,.05*s,.23*s),"A0A3A5",8,6)
        for dx in (-.25,.23):
            cyl(x+dx*s,y+side*.14*s,0,.08*s,.43*s,c,seg=8)
    path([(x+.55*s,y,.65*s),(x+.65*s,y,.40*s),(x+.62*s,y,.18*s)],.06*s,c)


def giraffe(x, y, s=1):
    c = "D9A441"
    sphere((x,y,.65*s),(.28*s,.14*s,.17*s),c,10,6)
    tube((x+.18*s,y,.7*s),(x+.30*s,y,1.35*s),.09*s,.055*s,c)
    sphere((x+.36*s,y,1.38*s),(.14*s,.07*s,.07*s),c,8,5)
    for dx in (-.18,.18):
        for dy in (-.08,.08):
            tube((x+dx*s,y+dy*s,0),(x+dx*s,y+dy*s,.62*s),.035*s,.04*s,c,6)
    for dx in (-.1,.08):
        sphere((x+dx*s,y-.135*s,.67*s),(.055*s,.015*s,.05*s),"8D5A2B",6,4)


def savanna():
    base("C9B56A")
    acacia(-.9,.65,1.2)
    acacia(.95,.75,.9)
    elephant(-.35,-.25,1.1)
    giraffe(.75,-.35,.9)
    sphere((.1,1.05,.01),(.55,.25,.025),"5FA8C5",12,4)


def rainforest():
    base("4F8F45")
    box((.15,0,.025),(.35,3.0,.025),"4D9EBD")
    for i in range(15):
        a = i*2.399
        r = .45+(i%5)*.24
        x,y=r*math.cos(a),r*math.sin(a)
        if abs(x-.15)<.3:
            x += .55 if x>=.15 else -.55
        tree(x,y,random.uniform(.8,1.5),random.choice(["2E7D32","388E3C","43A047","1B6E45"]))
    for x in (-.55,.65):
        box((x,-.1,.12),(.18,.7,.08),"8D6E4C")
    box((.15,-.1,.16),(1.1,.45,.06),"A17850")


def museum():
    base("B9B5A8")
    box((0,0,.08),(2.5,1.65,.16),"D7D0C0")
    box((0,0,.20),(2.3,1.45,.12),"E5DECF")
    box((0,.15,.85),(1.9,.95,1.2),"EDE5D3")
    for i in range(6):
        x=-1+i*.4
        cyl(x,-.52,.26,.09,1.12,"FAF7EE",seg=10)
    box((0,0,1.43),(2.35,1.5,.14),"D8CFBC")
    roof(0,0,1.5,2.45,1.6,.48,"A65D45")
    box((0,-.335,.65),(.42,.03,.78),"6D5545")
    for s in (-1,1):
        tree(s*1.25,-.85,.65)


def pyramids():
    base("E2C58D")
    pyramid(-.35,.25,0,1.65,1.35,"D2AE6D")
    pyramid(.85,.55,0,1.05,.85,"C9A365")
    pyramid(.65,-.65,0,.65,.50,"DDBB80")
    box((-.65,-.85,.15),(.65,.28,.28),"C6A36A")
    sphere((-.35,-.85,.32),(.15,.14,.20),"C6A36A",8,6)


def castle():
    base("78A85A")
    stone="B8B2A5"
    box((0,0,.45),(1.6,1.2,.9),stone)
    for x in (-.85,.85):
        for y in (-.65,.65):
            cyl(x,y,0,.28,1.3,"A9A395",seg=12)
            cyl(x,y,1.3,.35,.5,"8C3D3D",top=.01,seg=12)
    box((0,-.61,.30),(.38,.04,.60),"5D4037")
    cyl(0,.1,.9,.38,.75,stone,seg=12)
    cyl(0,.1,1.65,.46,.55,"8C3D3D",top=.01,seg=12)
    for i in range(7):
        box((-.65+i*.22,-.57,.98),(.12,.12,.16),stone)


def factory():
    base("A5AA9B")
    box((-.25,.15,.45),(1.65,1.1,.9),"B56D52")
    for i in range(3):
        x=-.8+i*.55
        roof(x,.15,.9,.55,1.15,.30,"607D8B")
    for x in (.85,1.2):
        cyl(x,.55,0,.14,1.8,"8D8D8D",top=.10,seg=10)
        cyl(x,.55,1.55,.115,.12,"D8D8D8",seg=10)
    box((-.25,-.415,.30),(.45,.03,.60),"455A64")
    for x in (-.8,.25):
        box((x,-.415,.58),(.30,.03,.25),"90C5D4")
    for i in range(3):
        box((.65+(i%2)*.32,-.55+(i//2)*.35,.15),(.28,.28,.28),"C49A62")
    part("smoke")
    cloud(.9,.55,2.0,.65,"B0B0B0")


def solar_farm():
    base("A8B878")
    for row in range(3):
        for col in range(3):
            x=-.9+col*.9
            y=-.85+row*.75
            cyl(x,y,0,.04,.35,"757575",seg=6)
            verts=[(x-.36,y-.25,.32),(x+.36,y-.25,.32),(x+.36,y+.25,.55),(x-.36,y+.25,.55),
                   (x-.36,y-.25,.36),(x+.36,y-.25,.36),(x+.36,y+.25,.59),(x-.36,y+.25,.59)]
            add(verts,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],"234E91")
    tube((1.15,.95,0),(1.15,.95,1.65),.06,.035,"EEEEEE")
    for a in range(3):
        t=a*2*math.pi/3
        tube((1.15,.88,1.65),(1.15+.55*math.sin(t),.88,1.65+.55*math.cos(t)),.06,.015,"F5F5F5",5)


def reef():
    base("E4D3A2")
    for i in range(9):
        a=i*2.4
        r=.35+(i%3)*.42
        x,y=r*math.cos(a),r*math.sin(a)
        c=["F07878","F0A04B","B678C8","E86FA8"][i%4]
        tube((x,y,0),(x,y,.55), .07,.05,c,6)
        for s in (-1,1):
            tube((x,y,.25),(x+s*.22,y,.55),.05,.035,c,6)
            tube((x+s*.22,y,.55),(x+s*.25,y,.72),.035,.02,c,6)
    for i in range(5):
        x=-.9+i*.43
        y=-.25+(i%2)*.5
        z=.85+(i%3)*.18
        c=["FFCA28","FF7043","4FC3F7"][i%3]
        sphere((x,y,z),(.18,.06,.10),c,8,5)
        tube((x-.13,y,z),(x-.30,y,z),.02,.12,c,4)


def mountains():
    base("83A86A")
    mountain(-.45,.35,1.0,1.8,snow=True)
    mountain(.65,.55,.8,1.25,"8B8172",snow=True)
    mountain(.85,-.45,.55,.65,"6F8D55")
    for x,y in [(-1,-.5),(-.65,-.9),(-.1,-.8),(.25,-1.05),(-1.15,.1)]:
        tree(x,y,.7)
    sphere((.15,-.35,.025),(.45,.30,.025),"559FC2",12,4)


def volcano():
    base("8C8065")
    cyl(0,0,0,1.25,1.35,"75604F",top=.38,seg=16)
    cyl(0,0,1.35,.38,.025,"F06432",seg=16)
    path([(0,-.38,1.36),(.08,-.65,.98),(-.05,-.91,.57),(.12,-1.2,.08)],.07,"EF6C32")
    cloud(0,0,1.85,.8,"777777")
    tree(-1.1,-.8,.55)
    tree(1.05,-.75,.65)


def river():
    base("8DB568")
    pts=[(-.4,1.45),(-.15,.9),(.25,.4),(.1,-.1),(-.3,-.6),(-.05,-1.4)]
    for i in range(len(pts)-1):
        a,b=pts[i],pts[i+1]
        tube((a[0],a[1],.025),(b[0],b[1],.025),.25,.25,"4B9FC5",8)
        sphere((a[0],a[1],.015),(.27,.27,.035),"4B9FC5",10,4)
    mountain(-.9,.65,.55,1.1,snow=True)
    mountain(.85,.75,.6,.85)
    house(.9,-.35,.8)
    tree(-.95,-.4,.9)
    tree(-.8,-.95,.65)
    box((.08,-.1,.30),(1.0,.25,.08),"8D6E4C")


save_model("savanna", savanna)
save_model("rainforest", rainforest)
save_model("museum", museum)
save_model("pyramids", pyramids)
save_model("castle", castle)
save_model("factory", factory)
save_model("solar_farm", solar_farm)
save_model("reef", reef)
save_model("mountains", mountains)
save_model("volcano", volcano)
save_model("river", river)


def climate():
    base("83AD5B")
    positions=[(-1.15,.25),(-.95,.8),(-.55,1.1),(-.05,1.2),(.5,1.1),
               (1.0,.75),(1.2,.2),(-1.2,-.35),(-.65,.45),(-.15,.65),
               (.4,.5),(.85,.15),(-.75,-.15),(-1.0,-.85)]
    for i,(x,y) in enumerate(positions):
        part("trees_%d" % i)
        tree(x,y,.85+(i%3)*.12)
        part("stumps_%d" % i)
        cyl(x,y,0,.08,.13,"8D6E4C",seg=7)
    part("community")
    house(-.25,-.65,.85)
    house(.55,-.65,.85,"E8D8B8","547C9C")
    house(1.05,-.15,.6)
    part("water")
    cyl(0,0,.025,1.64,.035,"438FC0",seg=24)
    part("pollution")
    cyl(.95,.65,0,.16,1.25,"777777",top=.12,seg=10)
    cloud(.85,.6,1.55,.9,"777777")
    cloud(-.2,.4,1.75,1.0,"999999")
    cloud(-1.0,-.1,1.45,.65,"858585")
    part("rain")
    cloud(0,0,1.9,1.5,"D5DDE3")
    for i in range(16):
        x=random.uniform(-1.1,1.1)
        y=random.uniform(-.8,.8)
        z=random.uniform(.65,1.5)
        tube((x,y,z),(x-.025,y,z+.12),.018,.018,"4C9FE0",4)
    part("dry")
    cyl(0,0,.018,1.64,.012,"C5A66B",seg=24)


save_model("climate", climate)


def flag(name, colors, kind="vertical", emblem=None):
    def build():
        cyl(-.85,0,0,.38,.08,"6D6D6D",seg=12)
        cyl(-.85,0,.08,.035,1.85,"B0B0B0",seg=8)
        sphere((-.85,0,1.95),.06,"D4AF37",8,5)
        n=len(colors)
        if kind == "vertical":
            for i,c in enumerate(colors):
                box((-.82+(i+.5)*1.7/n,0,1.32),(1.7/n,.045,1.05),c)
        elif kind == "horizontal":
            for i,c in enumerate(colors):
                box((.03,0,1.845-(i+.5)*1.05/n),(1.7,.045,1.05/n),c)
        elif kind == "diagonal":
            # Tanzania flag: green upper triangle, blue lower triangle,
            # black diagonal band bordered by yellow.
            def poly(points, color, depth):
                verts=[]
                for yy in (depth-.012,depth+.012):
                    for u,v in points:
                        verts.append((-.82+u*1.7,yy,.795+v*1.05))
                k=len(points)
                faces=[tuple(range(k)),tuple(reversed(range(k,2*k)))]
                for i in range(k):
                    j=(i+1)%k
                    faces.append((i,j,k+j,k+i))
                add(verts,faces,color)
            poly([(0,0),(0,1),(1,1)],colors[0],0)
            poly([(0,0),(1,1),(1,0)],colors[2],0)
            # Clip diagonal bands to the unit rectangle.
            def clip(poly_pts, boundary, keep_greater):
                out=[]
                def inside(p):
                    d=p[1]-p[0]-boundary
                    return d >= -1e-9 if keep_greater else d <= 1e-9
                for i,p in enumerate(poly_pts):
                    q=poly_pts[(i+1)%len(poly_pts)]
                    if inside(p):
                        out.append(p)
                    if inside(p)!=inside(q):
                        dp=p[1]-p[0]-boundary
                        dq=q[1]-q[0]-boundary
                        t=dp/(dp-dq)
                        out.append((p[0]+t*(q[0]-p[0]),p[1]+t*(q[1]-p[1])))
                return out
            for width,c,depth in [(.34,colors[3],-.025),(.21,colors[1],-.05)]:
                p=clip([(0,0),(1,0),(1,1),(0,1)],-width,True)
                p=clip(p,width,False)
                poly(p,c,depth)
        if emblem:
            c,shape=emblem
            if shape=="circle":
                tube((.03,-.035,1.32),(.03,-.065,1.32),.19,.19,c,20)
            elif shape=="ring":
                ring((.03,-.05,1.32),.12,.018,c,20,4,tilt=math.pi/2)
        # Mirror the emblem onto the back is unnecessary for a stylized flag.
    save_model(name,build)


flag("flag_tz",["1EB53A","000000","00A3DD","FCD116"],"diagonal")
flag("flag_ke",["111111"],"horizontal")
current="main"
parts=models["flag_ke"]
for i,(c,z0,z1) in enumerate([
    ("111111",1.495,1.845),
    ("F5F5F5",1.455,1.495),
    ("BB0000",1.185,1.455),
    ("F5F5F5",1.145,1.185),
    ("006600",.795,1.145),
]):
    box((.03,-.008, (z0+z1)/2),(1.7,.045,z1-z0),c)
for s in (-1,1):
    tube((.03-s*.25,-.035,1.02),(.03+s*.25,-.035,1.62),.012,.012,"F5F5F5",6)
sphere((.03,-.055,1.32),(.13,.025,.32),"BB0000",12,8)
box((.03,-.081,1.32),(.035,.012,.60),"F5F5F5")
flag("flag_jp",["FFFFFF"],"horizontal",("BC002D","circle"))
flag("flag_in",["FF9933","FFFFFF","138808"],"horizontal",("000080","ring"))
flag("flag_fr",["0055A4","FFFFFF","EF4135"],"vertical")
flag("flag_it",["009246","FFFFFF","CE2B37"],"vertical")
flag("flag_ng",["008751","FFFFFF","008751"],"vertical")
flag("flag_br",["009C3B"],"horizontal")


def brazil_flag():
    # Replace the simple Brazilian model with a diamond and blue disc.
    pass


# Add Brazilian emblem directly to the generated geometry.
current="main"
parts=models["flag_br"]
add([(-.65,-.035,1.32),(.03,-.035,1.76),(.71,-.035,1.32),(.03,-.035,.88),
     (-.65,-.025,1.32),(.03,-.025,1.76),(.71,-.025,1.32),(.03,-.025,.88)],
    [(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],"FFDF00")
tube((.03,-.04,1.32),(.03,-.07,1.32),.22,.22,"002776",20)


def pagoda():
    base("8DAE70")
    for i in range(3):
        z=i*.52
        w=1.25-i*.25
        box((0,0,z+.23),(w*.72,w*.72,.46),"B84C3C")
        pyramid(0,0,z+.43,w+.45,.30,"343D46")
    cyl(0,0,1.65,.035,.4,"C9A44C",seg=8)
    for x in (-1.15,1.15):
        cyl(x,-.5,0,.06,.65,"795548",seg=6)
        sphere((x,-.5,.8),(.35,.32,.30),"EFAFC0",10,6)


def hut():
    base("B9A66B")
    for x,y,s in [(-.45,.25,1),(.65,.35,.75),(.15,-.75,.6)]:
        cyl(x,y,0,.48*s,.65*s,"B77B4D",seg=14)
        cyl(x,y,.65*s,.62*s,.55*s,"CDAE68",top=.01,seg=14)
        box((x,y-.48*s,.22*s),(.22*s,.03,.44*s),"5D4037")
    cyl(-1,-.8,0,.18,.35,"8D4E32",seg=10)
    cyl(-1,-.8,.35,.21,.04,"E5D5B0",seg=10)


def eiffel():
    base("8EAE70")
    c="8C6D4F"
    levels=[(0,.75),(.55,.43),(1.15,.22),(1.95,.04)]
    for i in range(3):
        z0,w0=levels[i]
        z1,w1=levels[i+1]
        for sx in (-1,1):
            for sy in (-1,1):
                tube((sx*w0,sy*w0,z0),(sx*w1,sy*w1,z1),.07,.045,c,6)
        box((0,0,z1),(w1*2+.18,w1*2+.18,.08),c)
    tube((0,0,1.95),(0,0,2.2),.025,.005,c,6)


def taj():
    base("8EAE70")
    white="F1EBDD"
    box((0,0,.12),(2.3,1.8,.24),"DDD4C2")
    box((0,0,.65),(1.25,1.1,.85),white)
    cyl(0,0,1.05,.43,.18,white,seg=16)
    sphere((0,0,1.43),(.48,.48,.48),white,16,10)
    cyl(0,0,1.85,.06,.25,"D4B56A",top=.005,seg=8)
    box((0,-.56,.52),(.36,.03,.58),"A99B80")
    for x in (-.98,.98):
        for y in (-.7,.7):
            cyl(x,y,.24,.09,1.25,white,top=.07,seg=10)
            sphere((x,y,1.53),(.12,.12,.13),white,8,5)


def chichen():
    base("9DB66D")
    for i in range(6):
        w=2.0-i*.27
        box((0,0,.09+i*.18),(w,w,.18),"CDB98D" if i%2==0 else "BFA97D")
    box((0,0,1.27),(.62,.62,.38),"D8C79E")
    box((0,0,1.49),(.72,.72,.08),"A9946B")
    box((0,-.315,1.25),(.20,.025,.30),"594C39")
    for i in range(12):
        h=(i+1)*.09
        y=-1.12+i*.065
        box((0,y,h/2),(.34,.09,h),"E5D6B1")
    for x,y in [(-1.2,-.85),(1.2,-.85),(-1.15,.95),(1.15,.95)]:
        tree(x,y,.65)


save_model("chichen", chichen)
save_model("pagoda", pagoda)
save_model("hut", hut)
save_model("eiffel", eiffel)
save_model("taj", taj)


# Build Blender objects and export one GLB per model.
scene = bpy.context.scene
all_objects = []
for index, (name, model) in enumerate(models.items()):
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)
    objects = []
    for part_name, data in model.items():
        mesh = bpy.data.meshes.new(part_name)
        mesh.from_pydata(data["v"], [], data["f"])
        mesh.update()
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        palette = list(dict.fromkeys(data["c"]))
        for c in palette:
            mesh.materials.append(material(c))
        lookup = {c:i for i,c in enumerate(palette)}
        for polygon, c in zip(mesh.polygons, data["c"]):
            polygon.material_index = lookup[c]
        obj = bpy.data.objects.new(part_name, mesh)
        collection.objects.link(obj)
        obj["part"] = part_name
        objects.append(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    # Object names must match part names in each exported file.
    for obj in all_objects:
        obj.name = "saved_" + obj.name
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, name + ".glb"),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_extras=True,
        export_normals=True,
    )
    for obj in objects:
        obj.name = name + "__" + obj["part"]
        obj.location.x = (index % 8) * 6
        obj.location.y = (index // 8) * 6
    all_objects.extend(objects)
    print("EXPORTED", name)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "tools", "explorer_models.blend"))
