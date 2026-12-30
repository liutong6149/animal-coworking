# 生成 game/data/scenery/shancheng.json（山城小街）。楼房、路面、路灯这类成排的东西用脚本排，改了这里重跑。
# 坐标：x 东西，z 南北（北为负）；房子那一长条在 z -4.5..13.5，大门在南边 x≈-12。
import json, random, os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "data", "scenery", "shancheng.json")
r = random.Random(20261228)

RAMP = 2.0
NORTH = [[28, 6], [44, 13], [60, 21], [76, 30], [94, 40], [114, 52]]          # 北边台地：[离房子多远, 高度]
SOUTH = [[22, -2], [33, -8], [45, -15], [57, -22], [67, -34], [108, -22], [116, -13], [127, -4], [139, 6]]   # 南边往下到江，江对岸再起来
LEVEL = -27.0                                                                   # 江面

place, rows = [], []


def P(name, x, z, yaw=0, s=1.0, lift=None):
    e = [name, round(x, 2), round(z, 2), yaw, s]
    if lift is not None:
        e.append(round(lift, 2))
    place.append(e)


WIDTH = {"block_a": 13.2, "block_b": 9.9, "block_c": 16.5, "block_d": 9.9, "block_e": 13.2, "block_f": 13.2, "block_g": 9.9, "block_h": 16.5, "tower_a": 15, "tower_b": 12, "tower_c": 13,
         "shop_a": 10, "shop_b": 8, "shop_c": 12, "shop_d": 9}


def fill_row(z, kinds, x0, x1, yaw=0, gap=(1.0, 5.0), holes=(), tree_p=.25, lift=None, back=0.0):
    """沿 x 排一排房子；holes 是留出来的空（放石梯）。空当里偶尔种棵树"""
    x = x0 + r.uniform(0, 4)
    while x < x1:
        k = r.choice(kinds)
        w = WIDTH[k]
        if any(h0 - 1 < x + w and x < h1 + 1 for h0, h1 in holes):
            x = max(h1 for h0, h1 in holes if h0 - 1 < x + w and x < h1 + 1) + 1.5
            continue
        P(k, x + w / 2, z + r.uniform(0, back) * (-1 if yaw == 0 else 1), yaw + r.randint(-3, 3), 1.0, lift)      # 前后错开一点、歪一点，不像排队
        x += w
        g = r.uniform(*gap)
        if g > 3.2 and r.random() < tree_p:
            P("huang_tree", x + g / 2, z + (-4 if yaw == 0 else 4) * 1, r.randint(0, 359), r.uniform(.55, .75), lift)
        x += g


# ---- 北边：街 + 对面的店 + 一层层台地
ROAD = -11.8                                                                    # 车道中心；南边人行道正好贴着房子北墙（-4.5）
for k in range(-15, 15):
    P("road_seg", k * 10 + 5, ROAD, 0, 1.0, 0.22)
rows.append(["street_lamp", -150, ROAD + 6.5, 150, ROAD + 6.5, 26, 0.0, 180])              # 南侧路灯（臂伸向马路）
rows.append(["street_lamp", -137, ROAD - 5.6, 163, ROAD - 5.6, 26, 0.0, 0])               # 北侧路灯
rows.append(["power_pole", -150, ROAD - 6.4, 150, ROAD - 6.4, 20])                         # 电线杆和电线，错开半跨
rows.append(["wire_span", -140, ROAD - 6.4, 140, ROAD - 6.4, 20])

stairs_n = [(-38, 1), (26, 1), (-90, 2), (64, 2), (-10, 3), (96, 3), (-60, 4), (40, 4)]      # (x, 第几层坎)
holes = {i: [(x - 3, x + 3) for x, t in stairs_n if t == i] for i in range(1, 7)}
fill_row(ROAD - 7.8, ["shop_a", "shop_b", "shop_c", "shop_d"], -140, 140, gap=(.2, 1.6), holes=holes[1], tree_p=0)

terrace_kinds = [["block_e", "block_b", "block_e", "block_h", "block_g"], ["block_a", "block_c", "block_d", "block_b", "block_g", "block_h"], ["block_d", "block_c", "block_a", "tower_a", "block_f", "block_g"],
                 ["tower_a", "block_d", "tower_b", "block_c", "block_f", "tower_c"], ["tower_b", "tower_a", "block_f", "tower_c"], ["tower_a", "tower_b", "tower_c"]]
for i, (d, h) in enumerate(NORTH):
    rows.append(["retain_wall", -150, -d, 150, -d, 10, h])                        # 坎上的挡土墙，按绝对高度
    nxt = NORTH[i + 1][0] if i + 1 < len(NORTH) else d + 20
    span = 140 - i * 8
    fill_row(-(d + 3.6), terrace_kinds[i], -span, span, gap=(1.0, 6.0), holes=holes.get(i + 2, []), lift=None, back=2.0)
for x, t in stairs_n:                                                            # 石梯：从下一层爬到坎顶（原件高 5、长 9，按高差缩放）
    d, h = NORTH[t - 1]
    below = NORTH[t - 2][1] if t > 1 else 0.0
    s = (h - below) / 5.0
    P("stair_flight", x, -d + 4.5 * s, 180, round(s, 3))

# 轻轨：在第二层台地前面，梁底 29 米，从老高的墩子上过
RAIL_Z, RAIL_Y = -44.6, 29.0
rows.append(["rail_track", -160, RAIL_Z, 160, RAIL_Z, 20, RAIL_Y])
rows.append(["rail_pylon", -150, RAIL_Z, 170, RAIL_Z, 40, RAIL_Y])

# 街上的小东西：火锅店门口的塑料凳、电瓶车、黄桷树
for e in [e for e in place if e[0] == "shop_a"]:
    P("stools_set", e[1] - 2.5, ROAD - 5.4, r.randint(0, 359))
    P("stools_set", e[1] + 2.2, ROAD - 5.8, r.randint(0, 359))
for k in range(16):
    x = r.uniform(-120, 120)
    P(r.choice(["scooter_a", "scooter_b"]), x, r.choice([ROAD - 6.0, ROAD + 6.0]), r.choice([80, 100, 260, 280]) + r.randint(-12, 12))
for x in (-64, -22, 18, 58, 100, -104):
    P("huang_tree", x, ROAD - 5.2, r.randint(0, 359), r.uniform(.8, .95))

# ---- 南边：门前小院 + 往下的台地（房顶在眼睛下面）+ 江 + 对岸
for i, (d, h) in enumerate(SOUTH[:5]):
    upper = SOUTH[i - 1][1] if i > 0 else 0.0
    rows.append(["retain_wall", -150, d + RAMP, 150, d + RAMP, 10, upper])          # 墙面朝南（下坡那边），墙身在北边盖住坎儿
for i, kinds in ((1, ["block_e", "block_b", "block_h"]), (2, ["block_d", "block_f", "block_a"]), (3, ["shop_b", "shop_d", "block_c"])):
    d, h = SOUTH[i]                   # 楼底在坡下，从小院看过去只冒出上面几层和楼顶
    fill_row(d + RAMP + 1.5, kinds, -130, 130, yaw=180, gap=(3.0, 10.0), tree_p=.4, back=1.0)     # 朝北（正面对着这边），楼身往南
# 江对岸：一排排高楼，正面朝北
for d, h in SOUTH[5:]:                                                          # 对岸往上的坎：墙面朝北，墙身在南边
    rows.append(["retain_wall", -150, d, 150, d, 10, h, 180])
for i, d in enumerate([117.5, 128.5, 141]):
    fill_row(d, ["tower_a", "tower_b", "block_d", "block_f"] if i < 2 else ["tower_b", "tower_a", "tower_c"], -140, 140, yaw=180, gap=(5.0, 16.0), tree_p=.5)
# 跨江大桥：从东边斜着看，两头钻进山里
P("arch_bridge", 96, 90, 90, 0.5, LEVEL + 15)

# ---- 房子两头：走廊能伸到 x -60..90（plan.gd 的 FAR），这一段里不能放固定的东西。
# 两头各一组“街角”跟着房子的端头挪（scenery.gd 的 ends）：一栋楼 + 一间店正面朝着办公室，加树、凳子、电瓶车、路灯。
# [名字, 离端头多远, z, 东头的朝向（西头取反）, 大小]
ends = [
    ["block_a", 9.0, 3.6, -90, 1.0],
    ["shop_c", 9.0, 16.4, -90, 1.0],
    ["huang_tree", 4.5, 19.2, 30, 0.72],
    ["huang_tree", 5.5, 6.0, 140, 0.62],
    ["stools_set", 6.2, 13.4, 15, 1.0],
    ["stools_set", 6.6, 18.6, 70, 1.0],
    ["scooter_a", 6.8, 9.2, 10, 1.0],
    ["scooter_b", 7.1, 10.5, 170, 1.0],
    ["street_lamp", 5.0, -2.0, -90, 1.0],
]
# 走廊伸不到的地方（东 > 109、西 < -79）放固定的楼，房子长到头时街角后面也不空
for sgn in (1, -1):
    x0 = 113 if sgn > 0 else -83
    for k, (dx, z, name) in enumerate([(0, 3.6, "block_g"), (0, 16.0, "shop_d"), (14, 2.0, "block_c"), (14, 17.0, "block_e"), (30, 8.0, "tower_a")]):
        P(name, x0 + sgn * dx, z, -90 * sgn + r.randint(-3, 3))

# 小院里的草（树只种在房子最短时也盖不到的那段：x -13..4，其余交给两头的街角）
P("huang_tree", -5, 19.6, 200, 0.8)
scatter = [
    {"prop": "grass", "n": 2000, "x": [-60, 40], "z": [14.2, 21.6], "scale": [0.8, 1.5]},
    {"prop": "bush", "n": 6, "x": [-13, 4], "z": [15, 21.2], "scale": [0.8, 1.3]},
]

slots = {
    "ground": {"kind": "ground", "color": "#8E9F68", "color2": "#6C8052", "color3": "#BDB5A4", "rough": 0.95},
    "grass": {"kind": "ground", "color": "#8E9F68", "color2": "#6C8052", "color3": "#BDB5A4", "rough": 0.95},
    "grass_blade": {"kind": "foliage", "color": "#9CB860", "color2": "#4E7034", "gain": 0.85},
    "rock": {"kind": "rock", "color": "#9A968C", "color2": "#6A8448", "rough": 0.92},
    "water": {"kind": "water", "color": "#8C9470", "color2": "#33463C", "rough": 0.05},
    "horizon": {"kind": "horizon", "color": "#6F7F8C", "color2": "#AEBBC6"},
    "tree": {"kind": "foliage", "color": "#7FAE50", "color2": "#2F6038", "gain": 0.8},
    "tree_core": {"color": "#2F5E36", "rough": 1.0, "out": 1},
    "far_leaf": {"kind": "foliage", "color": "#6A8E4E", "color2": "#24482E", "clumps": 1.0, "gain": 0.8},
    "trunk": {"color": "#6E5A48", "rough": 0.95, "out": 1},
    # 黄桷树、路灯、电线杆……（outdoor_city_props.py）
    "huang": {"kind": "foliage", "color": "#5E9A45", "color2": "#24502C", "gain": 0.82, "color3": "#9AB850", "mixup": 0.3},
    "huang_core": {"color": "#2E5A32", "rough": 1.0, "out": 1},
    "huang_bark": {"color": "#7A6650", "rough": 0.95, "out": 1},
    "lamp_pole": {"color": "#3E4A48", "rough": 0.5, "metal": 0.3, "out": 1},
    "lamp_light": {"kind": "glow", "color": "#FFE2A8", "energy_from": "town"},
    "pole_concrete": {"color": "#A8A49C", "rough": 0.9, "out": 1},
    "pole_metal": {"color": "#5A5E66", "rough": 0.5, "metal": 0.4, "out": 1},
    "wire": {"color": "#2A2A30", "rough": 0.6},
    "stool_red": {"color": "#D8402F", "rough": 0.5, "out": 1},
    "table_top": {"color": "#E8E2D2", "rough": 0.6, "out": 1},
    "metal": {"color": "#9A9EA6", "rough": 0.4, "metal": 0.5, "out": 1},
    "scooter_a": {"color": "#E86A8A", "rough": 0.35, "out": 1},
    "scooter_b": {"color": "#5AA0D8", "rough": 0.35, "out": 1},
    "tire": {"color": "#1E1E22", "rough": 0.9},
    "seat": {"color": "#2A2A2A", "rough": 0.6},
    "stair_stone": {"color": "#C8C0B0", "rough": 0.95, "out": 1},
    "rail_metal": {"color": "#6A6E76", "rough": 0.5, "metal": 0.4, "out": 1},
    "rail_concrete": {"color": "#B4B8C0", "rough": 0.85, "out": 1},
    "rail_trim": {"color": "#2F8FD0", "rough": 0.5},
    "train_body": {"color": "#F2F2EE", "rough": 0.35, "out": 1},
    "train_stripe": {"color": "#2F8FD0", "rough": 0.4},
    "train_window": {"kind": "glow", "color": "#FFE8C0", "energy_from": "town", "energy_scale": 0.6},
    "bridge_arch": {"color": "#C86A3A", "rough": 0.6},
    "bridge_deck": {"color": "#9A9EA6", "rough": 0.8},
    "bridge_light": {"kind": "glow", "color": "#FFE0A0", "energy_from": "town"},
    # 楼房、店面、挡土墙、路面（outdoor_city.py）
    "wall_a": {"kind": "wall", "color": "#D6C2A2", "rough": 0.9, "out": 1},
    "wall_b": {"kind": "wall", "color": "#BEC2BA", "rough": 0.9, "out": 1},
    "wall_c": {"kind": "wall", "color": "#D4B49E", "rough": 0.9, "out": 1},
    "wall_d": {"kind": "wall", "color": "#AEBCC6", "rough": 0.9, "out": 1},
    "wall_e": {"kind": "wall", "color": "#E0D2BA", "rough": 0.9, "out": 1},
    "wall_f": {"kind": "wall", "color": "#A2876C", "rough": 0.9, "out": 1},
    "wall_g": {"kind": "wall", "color": "#8E9C92", "rough": 0.9, "out": 1},
    "wall_h": {"kind": "wall", "color": "#CF9E7E", "rough": 0.9, "out": 1},
    "city_trim": {"color": "#A39C90", "rough": 0.9, "out": 1},
    "city_base": {"color": "#8E8A80", "rough": 0.95, "out": 1},
    "city_glass": {"color": "#6E8A9E", "rough": 0.15, "metal": 0.2},
    "city_lit": {"kind": "glow", "color": "#E3CFA2", "energy_from": "town", "energy_scale": 0.45},
    "city_grill": {"color": "#5E626A", "rough": 0.5, "metal": 0.4, "out": 1},
    "city_ac": {"color": "#E8E8E4", "rough": 0.6, "out": 1},
    "city_green": {"kind": "foliage", "color": "#6E9E48", "color2": "#2E5A30", "gain": 0.85},
    "laundry_a": {"color": "#E86A5A", "rough": 0.9},
    "laundry_c": {"color": "#5A8AD8", "rough": 0.9},
    "shop_lit": {"kind": "glow", "color": "#CDAE80", "energy_from": "town", "energy_scale": 0.6},
    "shutter": {"color": "#B8BCC2", "rough": 0.5, "metal": 0.4, "out": 1},
    "sign_red": {"kind": "glow", "color": "#C9483B", "energy_from": "town", "energy_scale": 0.45},
    "sign_yellow": {"kind": "glow", "color": "#E1A33A", "energy_from": "town", "energy_scale": 0.45},
    "sign_blue": {"kind": "glow", "color": "#2F6FB0", "energy_from": "town", "energy_scale": 0.45},
    "sign_green": {"kind": "glow", "color": "#3C8F6E", "energy_from": "town", "energy_scale": 0.45},
    "sign_ink": {"kind": "glow", "color": "#F6F2E8", "energy_from": "town", "energy_scale": 0.45},
    "lantern_red": {"kind": "glow", "color": "#E2482E", "energy_from": "town", "energy_scale": 0.7},
    "retain": {"kind": "rock", "color": "#A29E94", "color2": "#6E8A4C", "rough": 0.95},
    "asphalt": {"color": "#5C5E64", "rough": 0.92, "out": 1},
    "road_line": {"color": "#E6E2D6", "rough": 0.8, "out": 1},
    "curb": {"color": "#AEA99E", "rough": 0.9, "out": 1},
    "pavement": {"kind": "wall", "color": "#B8B0A0", "rough": 0.9, "out": 1},
}

grid_z = [-132.0, [-110, 4.0], [-26, 1.6], [-8, 1.2], [-4, 0.9], [13, 1.4], [21, 0.6], [75, 1.6], [150, 4.0]]

data = {
    "name": "山城小街",
    "order": 3,
    "_说明": "第三套窗外（2026-12-28，动物工友会3）：重庆味的山城，但不画具体地标。北边是一条街（对面一排小店），后面一层层台地往上叠住宅楼，半山腰过轻轨；"
             "南边门前小院往下几层台地，房顶在眼睛下面，坡底是江，对岸一排高楼，东边一座拱桥。由 art/scripts/scenery_shancheng.py 生成（python 直接跑，不用 Blender），"
             "改那里重跑。新字段：steps（台地）、step_ramp、grid_z（台地要细一点的网格）、fixed_y（按绝对高度摆的东西）、far_cell（远处合批的块有多大，默认 70）、movers（来回开的车）、ends（跟着房子两头挪的街角）；rows 的第 7、8 项是抬高和多转几度。",
    "sounds": {"day": [["city_day", -24], ["birds", -22]], "night": [["city_night", -28], ["crickets", -18]], "rain": [["rain", -6], ["city_night", -32]], "snow": [["wind", -4], ["city_night", -32]]},      # 车流、喇叭、轻轨：art/scripts/city_sounds.py
    "seed": 23,
    "level": LEVEL,
    "roll": 0.05,
    "path_to": 24.0,
    "hills": {"south": [30, 70, 0], "north": [30, 70, 0]},
    "steps": {"north": NORTH, "south": SOUTH},
    "step_ramp": RAMP,
    "grid_z": grid_z,
    "far_cell": 140,
    "fixed_y": ["retain_wall", "rail_track", "rail_pylon", "arch_bridge"],
    "slots": slots,
    "place": place,
    "rows": rows,
    "scatter": scatter,
    "ends": ends,
    "movers": [{"prop": "rail_train", "from": [-120, RAIL_Z], "to": [120, RAIL_Z], "y": RAIL_Y + 1.6, "speed": 11.0, "wait": 14.0}],
    "horizon": {
        "mountains": [{"r": 150, "h": 70, "rough": 2.6, "far": 0.30}, {"r": 185, "h": 95, "rough": 2.0, "far": 0.55}, {"r": 230, "h": 120, "rough": 1.5, "far": 0.85}],
        "towns": [
            {"at": -90, "r": 146, "wide": 150, "h": [20, 55], "base": 55, "far": 0.30, "roof": 0.05},
            {"at": 90, "r": 146, "wide": 150, "h": [25, 70], "base": 8, "far": 0.32, "roof": 0.05},
            {"at": 0, "r": 146, "wide": 110, "h": [20, 50], "base": 10, "far": 0.32, "roof": 0.1},
            {"at": 180, "r": 146, "wide": 110, "h": [20, 50], "base": 10, "far": 0.32, "roof": 0.1},
            {"at": -45, "r": 175, "wide": 120, "h": [25, 60], "base": 40, "far": 0.5, "roof": 0.05},
            {"at": -135, "r": 175, "wide": 120, "h": [25, 60], "base": 40, "far": 0.5, "roof": 0.05},
            {"at": 45, "r": 175, "wide": 120, "h": [30, 70], "base": 15, "far": 0.5, "roof": 0.05},
            {"at": 135, "r": 175, "wide": 120, "h": [30, 70], "base": 15, "far": 0.5, "roof": 0.05},
        ],
    },
    "critters": {
        "day": {"n": 8, "x": [-30, 10], "z": [14, 25], "size": 0.085, "a": "#FFD45A", "b": "#FFFFFF"},
        "night": {"n": 6, "x": [-30, 10], "z": [14, 25], "size": 0.04, "a": "#D8F27A"},
    },
}

with open(OUT, "w", encoding="utf-8", newline="\n") as f:      # 保持 LF（Windows 上默认会写成 CRLF）
    json.dump(data, f, ensure_ascii=False, indent=1)
print("place", len(place), "rows", len(rows))
