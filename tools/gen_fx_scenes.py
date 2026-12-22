#!/usr/bin/env python3
"""生成女巫师七个技能特效场景(assets/fx/sorceress/*.tscn; 任务 113 第三轮: 生图 + VFX)。场景是这个脚本产出的——调样子改这里、再生成, 别手改 .tscn。
    python3 tools/gen_fx_scenes.py [heavy_strike fireball ...]      不写名字 = 七个都生成
画面 = assets/fx/sorceress/painted/ 下切好对齐的生成的图(Obsidian 附件/任务113-女巫师技能特效的生成图/ 里有原图 / 提示词 / 切开的脚本)当 FxLayer
+ 程序画的线和光(fx_marks)+ 热浪(fx_haze)+ 贴着生成的小图的粒子(单张 / 拼图 + fx_atlas)。一层能写哪些参数见 scripts/fx_layer.gd 的文件头。
只用 Pillow(量图的大小)。"""
import os
import sys
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fx", "sorceress") + "/"
PAINTED = "res://assets/fx/sorceress/painted/"
# 切出来的一段序列: (原点, 帧数)。原点 = 这一段的锚点离图左上角多远(切开的时候对齐好的, cut113.json 里的 origin)——几帧一样大、原点一样, FxLayer 换帧不跳
SEQS = {"boom": ([235, 212], 6), "impact": ([225, 235], 6), "arc": ([213, 328], 3), "bolt": ([170, 979], 4), "pillar": ([259, 802], 3),
	"shatter_ice": ([256, 692], 3), "fireball": ([244, 96], 4), "rift": ([147, 234], 4), "dome": ([244, 544], 3), "dust": ([240, 140], 3)}

_ext = []      # 场景文件里引用的资源: (类型, 路径, id)
_sub = []      # sub_resource 的文本块
_nodes = []    # 节点的文本块
_sizes = {}    # 量过的图的大小

def res(kind, path):
	for t, p, i in _ext:
		if p == path:
			return 'ExtResource("%s")' % i
	i = "r%d" % (len(_ext) + 1)
	_ext.append((kind, path, i))
	return 'ExtResource("%s")' % i

def tex(name):
	"""painted/ 下的一张图(名字带不带 .png 都行)"""
	if not name.endswith(".png"):
		name += ".png"
	if name not in _sizes:
		_sizes[name] = Image.open(OUT + "painted/" + name).size
	return res("Texture2D", PAINTED + name)

def f(v):
	"""数字写成场景文件里的样子(整数不带 .0)"""
	if isinstance(v, bool):
		return "true" if v else "false"
	if isinstance(v, int):
		return str(v)
	s = "%.4g" % float(v)
	return s if ("." in s or "e" in s) else s + ".0"

def vec2(x, y):
	return "Vector2(%s, %s)" % (f(round(x, 3)), f(round(y, 3)))

def col(r, g, b, a=1.0):
	return "Color(%s, %s, %s, %s)" % (f(round(r, 4)), f(round(g, 4)), f(round(b, 4)), f(round(a, 4)))

def params(mat):
	"""着色器的参数: (x, y) = Vector2 / [r, g, b(, a)] = Color / 别的是数字"""
	lines = []
	for key, v in mat.items():
		if isinstance(v, tuple):
			lines.append("shader_parameter/%s = %s" % (key, vec2(*v)))
		elif isinstance(v, list):
			lines.append("shader_parameter/%s = %s" % (key, col(*v)))
		else:
			lines.append("shader_parameter/%s = %s" % (key, f(float(v) if isinstance(v, int) and not isinstance(v, bool) else v)))
	return lines

def mark(name, kind, quad, at, life=0.0, color=(1.0, 0.88, 0.6), color2=(1.0, 0.96, 0.84), **more):
	"""程序画的一块四边形: quad = (宽, 高), at = 四边形的中心在节点里的位置(逻辑像素, y 向下为正)"""
	w, h = quad
	_sub.append('[sub_resource type="QuadMesh" id="QuadMesh_%s"]\nsize = %s' % (name, vec2(w, h)))
	lines = ['[sub_resource type="ShaderMaterial" id="ShaderMaterial_%s"]' % name, "shader = %s" % res("Shader", "res://assets/shaders/fx/fx_marks.gdshader"),
		"shader_parameter/kind = %d" % kind, "shader_parameter/center = %s" % vec2(-at[0], -at[1]),
		"shader_parameter/color = %s" % col(*color), "shader_parameter/color2 = %s" % col(*color2)]
	if life > 0.0:
		lines.append("shader_parameter/life = %s" % f(life))
	lines += params(more)
	_sub.append("\n".join(lines))
	_nodes.append('[node name="%s" type="MeshInstance2D" parent="."]\nposition = %s\nmesh = SubResource("QuadMesh_%s")\nmaterial = SubResource("ShaderMaterial_%s")'
		% (name.capitalize(), vec2(*at), name, name))

def haze(name, quad, at, **more):
	"""热浪: 一块读屏幕的四边形(fx_haze.gdshader), size = 两个半轴"""
	w, h = quad
	_sub.append('[sub_resource type="QuadMesh" id="QuadMesh_%s"]\nsize = %s' % (name, vec2(w, h)))
	lines = ['[sub_resource type="ShaderMaterial" id="ShaderMaterial_%s"]' % name, "shader = %s" % res("Shader", "res://assets/shaders/fx/fx_haze.gdshader"),
		"shader_parameter/size = %s" % vec2(w / 2.0, h / 2.0)] + params(more)
	_sub.append("\n".join(lines))
	_nodes.append('[node name="%s" type="MeshInstance2D" parent="."]\nposition = %s\nmesh = SubResource("QuadMesh_%s")\nmaterial = SubResource("ShaderMaterial_%s")'
		% (name.capitalize(), vec2(*at), name, name))

def layer(name, image, pos=(0.0, 0.0), scale=1.0, anchor="center", modulate=None, mat=None, rot=0.0, parent=".", **fx):
	"""画好的一层(FxLayer): anchor = bottom 时原点在图的下沿中间; (x, y) 时原点离图的左上角多远; parent = 挂在哪个节点下(默认根节点)"""
	tex(image)
	if not image.endswith(".png"):
		image += ".png"
	w, h = _sizes[image]
	_sub.append("\n".join(['[sub_resource type="ShaderMaterial" id="ShaderMaterial_%s"]' % name,
		"shader = %s" % res("Shader", "res://assets/shaders/fx/fx_sprite.gdshader")] + params(mat or {})))
	node = ['[node name="%s" type="Sprite2D" parent="%s"]' % (name.capitalize(), parent), "position = %s" % vec2(*pos), "texture = %s" % tex(image),
		'material = SubResource("ShaderMaterial_%s")' % name, "centered = false"]
	if anchor == "bottom":
		node.append("offset = %s" % vec2(-w / 2.0, -h))
	elif isinstance(anchor, tuple):
		node.append("offset = %s" % vec2(*anchor))
	else:
		node.append("offset = %s" % vec2(-w / 2.0, -h / 2.0))
	node.append("scale = %s" % (vec2(scale, scale) if isinstance(scale, (int, float)) else vec2(*scale)))
	if rot:
		node.append("rotation = %s" % f(rot))
	if modulate:
		node.append("modulate = %s" % col(*modulate))
	node.append("script = %s" % res("Script", "res://scripts/fx_layer.gd"))
	for key in ("frames", "release_frames"):
		if fx.get(key):
			node.append("%s = [%s]" % (key, ", ".join(tex(n) for n in fx.pop(key))))
	for key, v in fx.items():
		if key.endswith("color"):
			node.append("%s = %s" % (key, col(*v)))
		elif isinstance(v, str):
			node.append('%s = "%s"' % (key, v))
		elif isinstance(v, tuple):
			node.append("%s = %s" % (key, vec2(*v)))
		else:
			node.append("%s = %s" % (key, "[%s]" % ", ".join(str(x) for x in v) if isinstance(v, list) else f(v)))
	_nodes.append("\n".join(node))

def files_of(key):
	"""SEQS 里一段序列的几张图(painted/ 下 <key>_<几>.png)"""
	return ["%s_%d.png" % (key, i) for i in range(SEQS[key][1])]

def seq(name, key, pos=(0.0, 0.0), scale=1.0, **fx):
	"""切出来的一段序列(SEQS 里的 key): 几帧一样大、原点一样(对齐过的)"""
	ox, oy = SEQS[key][0]
	files = files_of(key)
	layer(name, files[0], pos=pos, scale=scale, anchor=(-ox, -oy), frames=files, **fx)

def rune(name, image, pos=(0.0, 0.0), width=250.0, squash=0.45, **fx):
	"""地上的法阵: 圆压成 45 度俯视的椭圆。压扁挂在一个外层的空节点上(先转再压)——直接在图上写缩放的话, 一转就歪成斜盘子"""
	s = width / 449.0
	outer = name.capitalize() + "Flat"
	_nodes.append('[node name="%s" type="Node2D" parent="."]\nposition = %s\nscale = %s' % (outer, vec2(*pos), vec2(1.0, squash)))
	layer(name, image, scale=s, parent=outer, **fx)

CELLS = {"p_ember": 72, "p_star": 72, "p_ice": 72, "p_arcane": 72, "p_mote": 48, "p_feather": 96, "p_smoke": 200, "p_frost": 200}   # 拼图一格多大(单张的就是它自己的大小)

def emitter(name, image, pos=(0.0, 0.0), amount=8, lifetime=0.5, one_shot=True, explosiveness=1.0, randomness=0.3, rect=(60.0, 60.0),
		direction=(0.0, -1.0), spread=180.0, gravity=(0.0, 0.0), velocity=(30.0, 90.0), size=(10.0, 20.0), ramp=((1.0, 1.0, 1.0, 0.0), (1.0, 1.0, 1.0, 0.9), (0.8, 0.8, 0.8, 0.0)),
		seed=1, curve=((0.0, 0.7), (0.25, 1.0), (1.0, 0.3)), local=True, angle=None, spin=None, damping=None):
	"""贴一张画好的小图(p_*.png)的粒子。横着好几格的拼图挂 fx_atlas 的材质、每一粒按自己的随机数取一格; 一格的就直接贴(不挂材质)。
	size = 一粒多少像素(乘到 scale_amount 上)"""
	if not image.endswith(".png"):
		image += ".png"
	tex(image)
	cell = CELLS[image[:-4]]
	frames = _sizes[image][0] // cell
	_sub.append('[sub_resource type="Gradient" id="Gradient_%s"]\noffsets = %s\ncolors = %s' % (name, "PackedFloat32Array(" + ", ".join(f(i / (len(ramp) - 1.0)) for i in range(len(ramp))) + ")",
		"PackedColorArray(" + ", ".join(", ".join(f(round(x, 4)) for x in c) for c in ramp) + ")"))
	# 曲线的 _data: 每个点五项——位置、进 / 出的手柄、左 / 右的权重(都写 0 = 自动)
	_sub.append('[sub_resource type="Curve" id="Curve_%s"]\n_data = [%s]\npoint_count = %d' % (name, ", ".join("Vector2(%s, %s), 0.0, 0.0, 0, 0" % (f(a), f(b)) for a, b in curve), len(curve)))
	if frames > 1:
		_sub.append("\n".join(['[sub_resource type="ShaderMaterial" id="ShaderMaterial_%s"]' % name, "shader = %s" % res("Shader", "res://assets/shaders/fx/fx_atlas.gdshader"),
			"shader_parameter/frames = %d" % frames, "shader_parameter/cell = %s" % f(float(cell))]))
	node = ['[node name="%s" type="CPUParticles2D" parent="."]' % name.capitalize(), "position = %s" % vec2(*pos), "texture = %s" % tex(image)]
	if frames > 1:
		node.append('material = SubResource("ShaderMaterial_%s")' % name)
	node += ["emitting = true", "amount = %d" % amount, "lifetime = %s" % f(lifetime), "one_shot = %s" % f(one_shot), "explosiveness = %s" % f(explosiveness),
		"randomness = %s" % f(randomness), "local_coords = %s" % f(local), "emission_shape = 3", "emission_rect_extents = %s" % vec2(*rect), "direction = %s" % vec2(*direction),
		"spread = %s" % f(spread), "gravity = %s" % vec2(*gravity), "initial_velocity_min = %s" % f(velocity[0]), "initial_velocity_max = %s" % f(velocity[1]),
		"scale_amount_min = %s" % f(size[0] / cell), "scale_amount_max = %s" % f(size[1] / cell), "scale_amount_curve = SubResource(\"Curve_%s\")" % name,
		"color_ramp = SubResource(\"Gradient_%s\")" % name]
	if angle:
		node += ["angle_min = %s" % f(angle[0]), "angle_max = %s" % f(angle[1])]
	if spin:
		node += ["angular_velocity_min = %s" % f(spin[0]), "angular_velocity_max = %s" % f(spin[1])]
	if damping:
		node += ["damping_min = %s" % f(damping[0]), "damping_max = %s" % f(damping[1])]
	node += ["use_fixed_seed = true", "seed = %d" % seed]
	_nodes.append("\n".join(node))

def emit(file, look, root, linger=0.0):
	global _ext, _sub, _nodes
	_ext, _sub, _nodes = [], [], []
	res("Script", "res://scripts/skill_fx.gd")
	_ext[0] = ("Script", "res://scripts/skill_fx.gd", "1_fx")
	res("Shader", "res://assets/shaders/fx/fx_sprite.gdshader")
	_ext[1] = ("Shader", "res://assets/shaders/fx/fx_sprite.gdshader", "2_spr")
	res("Shader", "res://assets/shaders/fx/fx_marks.gdshader")
	_ext[2] = ("Shader", "res://assets/shaders/fx/fx_marks.gdshader", "5_mark")
	root()
	head = "[gd_scene load_steps=%d format=3]\n\n" % (len(_ext) + len(_sub) + 1)
	text = head + "\n\n".join('[ext_resource type="%s" path="%s" id="%s"]' % e for e in _ext) + "\n\n"
	text += "\n\n".join(_sub) + "\n\n"
	root_name = "".join(p.capitalize() for p in file.split("_"))
	text += '[node name="%s" type="Node2D"]\nscript = ExtResource("1_fx")\nlook = "%s"\n' % (root_name, look)
	if linger:
		text += "linger = %s\n" % f(linger)
	text += "\n" + "\n\n".join(_nodes) + "\n"
	open(OUT + file + ".tscn", "w", encoding="utf-8").write(text)
	print("%-14s load_steps=%d ext=%d sub=%d nodes=%d" % (file, len(_ext) + len(_sub) + 1, len(_ext), len(_sub), len(_nodes)))

VIOLET = [0.80, 0.58, 1.0, 1.0]
CREAM = [1.0, 0.94, 0.82, 1.0]
WARM = [1.0, 0.84, 0.55, 1.0]
COLD = [0.92, 0.98, 1.0, 1.0]
FADE_IN = ((1.0, 1.0, 1.0, 0.0), (1.0, 1.0, 1.0, 1.0), (1.0, 1.0, 1.0, 0.0))

def tinted(ramp, rgb):
	"""渐变的每一站乘一个淡淡的颜色(不写纯白——粒子的小图本来就有颜色, 这里只是带一点偏暖 / 偏冷)"""
	return tuple(tuple(c[i] * rgb[i] for i in range(3)) + (c[3],) for c in ramp)

WARM_T = (1.0, 0.95, 0.84)       # 暖的白
COOL_T = (0.91, 0.98, 1.0)       # 冷的白
VIOLET_T = (0.94, 0.90, 1.0)     # 偏紫的白

# ----------------------------------------------------------------------------------------------- 重击: 打中的地方(胸口, 地面在它下面 120)炸开
def heavy_strike():
	G = 120.0
	rune("rune", "rune_arcane", pos=(0.0, G), width=230.0, appear=0.05, from_scale=0.35, overshoot=0.15, spin=160.0, fade_out=(0.10, 0.32),
		mat={"born_flash": 0.6, "flash_color": VIOLET})
	seq("dust", "dust", pos=(0.0, G), scale=0.5, loop=False, holds=[3, 3, 14], fade_out=(0.14, 0.32), modulate=(0.95, 0.9, 1.0, 0.85))
	mark("glow", 0, (560, 560), (0, 0), life=0.34, color=(0.62, 0.42, 1.0), color2=(0.80, 0.58, 1.0), size=(150, 150), strength=0.5, dark=0.4, squash=1.0)
	# 法杖带出来的那道弧光从打中的地方扫过去(三格: 细的 -> 最饱满 -> 散成光丝), 扫过去之后光丝顺着方向滑走、淡掉
	seq("arc", "arc", pos=(-130.0, 0.0), scale=0.55, loop=False, holds=[2, 3, 15], drift=(700.0, 0.0), fade_out=(0.09, 0.28),
		mat={"born_flash": 0.5, "flash_color": VIOLET})
	mark("lines", 4, (760, 760), (0, 0), life=0.34, color2=(0.93, 0.86, 1.0), size=(110, 340), strength=0.6, span=0.13, lines=44.0)
	seq("burst", "impact", scale=0.72, loop=False, holds=[2, 3, 2, 3, 3, 7], grow=0.6, fade_out=(0.17, 0.33), hide_at=0.34,
		mat={"silhouette": 1, "sil_time": 0.034, "sil_color": [1.0, 0.9, 0.74, 1.0], "born_flash": 0.5, "flash_color": VIOLET, "boil": 0.004})
	mark("shock", 1, (640, 640), (0, 0), life=0.34, color=(0.55, 0.36, 1.0), color2=(0.90, 0.82, 1.0), size=(60, 310), squash=1.0, strength=0.85, span=0.2)
	emitter("shards", "p_arcane", amount=10, lifetime=0.55, explosiveness=1.0, randomness=0.4, rect=(50.0, 50.0), gravity=(0.0, 520.0), velocity=(220.0, 460.0),
		damping=(120.0, 240.0), angle=(0.0, 360.0), spin=(-320.0, 320.0), size=(30.0, 56.0), ramp=tinted(FADE_IN, VIOLET_T), seed=61, curve=((0.0, 0.8), (0.3, 1.0), (1.0, 0.6)))
	emitter("stars", "p_star", amount=8, lifetime=0.45, explosiveness=1.0, randomness=0.5, rect=(60.0, 60.0), gravity=(0.0, 160.0), velocity=(140.0, 380.0),
		size=(22.0, 40.0), ramp=tinted(FADE_IN, WARM_T), seed=62, curve=((0.0, 0.4), (0.2, 1.0), (1.0, 0.1)))

# ----------------------------------------------------------------------------------------------- 火球: 朝右飞, 尾焰在左
def fireball():
	mark("glow", 0, (340, 340), (0, 0), color=(1.0, 0.5, 0.12), color2=(1.0, 0.78, 0.35), size=(110, 110), strength=0.45, squash=1.0)
	haze("haze", (300, 220), (-40.0, 0.0), strength=0.010, rise=3.5)
	# 残影: 同一段循环晚 2 / 4 帧再播一遍, 摆在头后面, 压暗压红——拖尾
	seq("ghost2", "fireball", pos=(-48.0, 2.0), scale=0.56, delay=2.0 / 60.0, holds=[4, 4, 4, 4], modulate=(1.0, 0.62, 0.25, 0.55), on_release=1)
	seq("ghost3", "fireball", pos=(-90.0, 5.0), scale=0.52, delay=4.0 / 60.0, holds=[4, 4, 4, 4], modulate=(0.95, 0.4, 0.14, 0.3), on_release=1)
	emitter("trail", "p_ember", pos=(-70.0, 0.0), amount=16, lifetime=0.35, one_shot=False, explosiveness=0.0, randomness=0.4, rect=(12.0, 22.0), local=False,
		direction=(-1.0, 0.0), spread=22.0, gravity=(-20.0, -60.0), velocity=(60.0, 150.0), size=(12.0, 22.0), ramp=((1.0, 0.9, 0.6, 0.0), (1.0, 0.6, 0.25, 0.8), (0.7, 0.2, 0.08, 0.0)),
		seed=24, curve=((0.0, 0.7), (0.25, 1.0), (1.0, 0.3)))
	emitter("smoke", "p_smoke", pos=(-110.0, 0.0), amount=5, lifetime=0.55, one_shot=False, explosiveness=0.0, randomness=0.5, rect=(10.0, 14.0), local=False,
		direction=(-1.0, -0.25), spread=30.0, gravity=(0.0, -30.0), velocity=(40.0, 80.0), size=(26.0, 40.0), ramp=((0.9, 0.8, 0.75, 0.0), (0.85, 0.72, 0.66, 0.28), (0.8, 0.7, 0.66, 0.0)),
		seed=25, curve=((0.0, 0.5), (0.5, 1.0), (1.0, 1.3)))
	seq("body", "fireball", scale=0.72, holds=[4, 4, 4, 4], breathe_x=0.03, breathe_y=0.04, breathe_hz=5.0, on_release=1,
		mat={"boil": 0.012, "boil_fps": 12.0, "born_flash": 0.6, "silhouette": 1, "sil_time": 0.05, "sil_color": WARM, "flash_color": WARM})

# ----------------------------------------------------------------------------------------------- 火球炸开
def fireball_hit():
	haze("haze", (520, 440), (0.0, -20.0), strength=0.014, rise=2.2)
	mark("glow", 0, (600, 600), (0, -10), life=0.5, color=(1.0, 0.45, 0.12), color2=(1.0, 0.72, 0.3), size=(230, 190), strength=0.55, squash=1.0)
	mark("lines", 4, (860, 860), (0, -10), life=0.5, color2=(1.0, 0.92, 0.66), size=(130, 370), strength=0.55, span=0.13, lines=44.0)
	mark("shock", 1, (660, 660), (0, -10), life=0.5, color=(1.0, 0.5, 0.15), color2=(1.0, 0.88, 0.55), size=(50, 290), squash=0.72, strength=0.8, span=0.2)
	# 炸开的那一下身后闪一下火纹的印: 对着看的人的一张圆印(炸点在打中的地方、不在地上, 不压扁), 转着长大、两三帧就淡掉
	layer("seal", "rune_fire", pos=(0.0, -10.0), scale=0.95, appear=0.04, from_scale=0.5, overshoot=0.1, spin=200.0, fade_out=(0.08, 0.24), hide_at=0.25,
		modulate=(1.0, 0.9, 0.72, 0.85), mat={"born_flash": 0.5, "flash_color": WARM})
	seq("burst", "boom", pos=(0.0, -10.0), scale=0.82, appear=0.04, from_scale=0.6, overshoot=0.12, loop=False, holds=[2, 3, 4, 5, 7, 9], hide_at=0.5,
		mat={"silhouette": 1, "sil_time": 0.034, "sil_color": WARM, "born_flash": 0.5, "flash_color": WARM, "boil": 0.006})
	emitter("embers", "p_ember", pos=(0.0, -10.0), amount=18, lifetime=0.7, explosiveness=0.9, randomness=0.4, rect=(60.0, 60.0), gravity=(0.0, 300.0), velocity=(260.0, 620.0),
		damping=(140.0, 260.0), angle=(0.0, 360.0), spin=(-300.0, 300.0), size=(16.0, 32.0), ramp=((1.0, 0.92, 0.6, 0.0), (1.0, 0.7, 0.3, 1.0), (0.75, 0.3, 0.1, 0.0)),
		seed=33, curve=((0.0, 0.7), (0.3, 1.0), (1.0, 0.5)))
	emitter("stars", "p_star", pos=(0.0, -10.0), amount=6, lifetime=0.4, explosiveness=1.0, randomness=0.5, rect=(70.0, 70.0), gravity=(0.0, 120.0), velocity=(120.0, 300.0),
		size=(24.0, 44.0), ramp=tinted(FADE_IN, WARM_T), seed=34, curve=((0.0, 0.4), (0.2, 1.0), (1.0, 0.1)))
	emitter("smoke", "p_smoke", pos=(0.0, -30.0), amount=7, lifetime=0.6, explosiveness=0.35, randomness=0.5, rect=(70.0, 50.0), direction=(0.0, -1.0), spread=80.0,
		gravity=(0.0, -70.0), velocity=(30.0, 80.0), size=(60.0, 100.0), ramp=((0.9, 0.8, 0.75, 0.0), (0.85, 0.72, 0.66, 0.4), (0.8, 0.7, 0.66, 0.0)),
		seed=35, curve=((0.0, 0.6), (0.4, 1.0), (1.0, 1.3)))

# ----------------------------------------------------------------------------------------------- 冰柱: 从地里升起来, 放开的时候碎掉(碎的三格是另出的一张: 塌成残根 -> 炸开 -> 散开)
def ice_pillar():
	rune("rune", "rune_ice", width=210.0, appear=0.08, from_scale=0.4, overshoot=0.1, spin=40.0, on_release=4, modulate=(1.0, 1.0, 1.0, 0.95),
		mat={"born_flash": 0.5, "flash_color": COLD})
	seq("dust", "dust", scale=0.55, loop=False, holds=[3, 4, 60], fade_out=(0.14, 0.34), modulate=(0.85, 0.95, 1.0, 0.85))
	mark("shock", 1, (500, 260), (0, 0), color=(0.6, 0.85, 1.0), color2=(0.9, 0.98, 1.0), size=(40, 210), squash=0.4, strength=0.7, span=0.22)
	mark("glow", 0, (480, 240), (0, -30), color=(0.6, 0.85, 1.0), color2=(0.80, 0.95, 1.0), size=(190, 70), strength=0.3, squash=1.0)
	seq("pillar", "pillar", scale=0.42, loop=False, holds=[3, 4], shake=5.0, shake_until=0.2, breathe_y=0.006, breathe_hz=1.6, on_release=5, release_scale=1.3,
		holds_on_release=[2, 3, 31], release_frames=files_of("shatter_ice"),
		mat={"born_flash": 0.7, "flash_color": COLD, "sweep": 1.6, "sweep_color": COLD})
	emitter("shards", "p_ice", pos=(0.0, -20.0), amount=12, lifetime=0.7, explosiveness=1.0, randomness=0.4, rect=(60.0, 20.0), direction=(0.0, -1.0), spread=70.0,
		gravity=(0.0, 760.0), velocity=(260.0, 520.0), angle=(0.0, 360.0), spin=(-420.0, 420.0), size=(26.0, 50.0), ramp=((0.92, 0.98, 1.0, 0.0), (0.92, 0.98, 1.0, 1.0), (0.8, 0.93, 1.0, 0.0)),
		seed=43, curve=((0.0, 0.7), (0.3, 1.0), (1.0, 0.8)))
	emitter("snow", "p_frost", pos=(0.0, -20.0), amount=4, lifetime=1.1, one_shot=False, explosiveness=0.0, randomness=0.5, rect=(90.0, 16.0), direction=(0.0, -1.0), spread=50.0,
		gravity=(0.0, -18.0), velocity=(12.0, 30.0), size=(60.0, 100.0), ramp=tinted(((1.0, 1.0, 1.0, 0.0), (1.0, 1.0, 1.0, 0.4), (1.0, 1.0, 1.0, 0.0)), COOL_T),
		seed=44, curve=((0.0, 0.5), (0.4, 1.0), (1.0, 1.4)))
	emitter("glints", "p_star", pos=(0.0, -130.0), amount=4, lifetime=0.9, one_shot=False, explosiveness=0.0, randomness=0.6, rect=(80.0, 100.0), direction=(0.0, -1.0), spread=180.0,
		gravity=(0.0, 0.0), velocity=(4.0, 14.0), size=(12.0, 22.0), ramp=tinted(((1.0, 1.0, 1.0, 0.0), (1.0, 1.0, 1.0, 0.9), (1.0, 1.0, 1.0, 0.0)), COOL_T),
		seed=45, curve=((0.0, 0.2), (0.3, 1.0), (1.0, 0.1)))

# ----------------------------------------------------------------------------------------------- 雷击: 从天上劈下来(技能表里放大 1.45), 地上留一道劈痕
def thunder():
	layer("decal", "decal_bolt", scale=(0.56, 0.5), appear=0.06, from_scale=0.6, overshoot=0.05, fade_in=0.05, fade_out=(1.7, 3.0), linger=True,
		mat={"born_flash": 0.5, "flash_color": [0.9, 0.85, 1.0, 1.0]})
	rune("rune", "rune_thunder", width=300.0, appear=0.04, from_scale=0.5, overshoot=0.1, spin=240.0, fade_out=(0.1, 0.36),
		mat={"born_flash": 0.6, "flash_color": VIOLET})
	seq("dust", "dust", scale=0.75, loop=False, holds=[3, 4, 26], fade_out=(0.12, 0.38), modulate=(1.0, 1.0, 1.0, 0.75))
	mark("glow", 0, (620, 320), (0, -70), life=0.5, color=(0.62, 0.42, 1.0), color2=(0.86, 0.66, 1.0), size=(260, 150), strength=0.5, squash=1.0)
	mark("lines", 4, (960, 720), (0, -80), life=0.5, color2=(0.94, 0.88, 1.0), size=(80, 380), strength=0.6, span=0.14, lines=44.0)
	mark("shock", 1, (760, 380), (0, 0), life=0.5, color=(0.55, 0.36, 1.0), color2=(0.94, 0.86, 1.0), size=(60, 350), squash=0.4, strength=0.95, span=0.28)
	# 四道形状不同的闪电噼啪地跳(30 个物理帧 = 它活的 0.5 秒): 数字 = 画第几道(全亮), - = 不画, d = 第 4 道压到四成亮(余辉, 再淡出去)
	seq("bolt", "bolt", scale=0.56, steps="000-111-2222-3333" + "3" + "d" * 12, fade_out=(0.27, 0.49),
		mat={"silhouette": 1, "sil_time": 0.034, "sil_color": [0.96, 0.9, 1.0, 1.0], "born_flash": 0.8, "flash_color": [0.95, 0.85, 1.0, 1.0], "slice": 0.05, "slice_rows": 16.0})
	emitter("sparks", "p_star", pos=(0.0, -40.0), amount=10, lifetime=0.5, explosiveness=1.0, randomness=0.5, rect=(70.0, 30.0), gravity=(0.0, 500.0), velocity=(200.0, 520.0),
		size=(18.0, 34.0), ramp=((1.0, 0.95, 1.0, 0.0), (0.92, 0.78, 1.0, 0.95), (0.6, 0.4, 1.0, 0.0)), seed=55, curve=((0.0, 0.5), (0.2, 1.0), (1.0, 0.2)))

# ----------------------------------------------------------------------------------------------- 空间裂缝: 地上裂开一张口(技能表里放大 1.27)
def void_rift():
	mark("ground", 0, (600, 320), (0, -20), color=(0.42, 0.16, 0.78), color2=(0.75, 0.5, 1.0), size=(230, 92), strength=0.28, dark=0.5, rim=0.3, squash=1.0)
	rune("rune", "rune_void", width=270.0, appear=0.12, from_scale=0.3, overshoot=0.08, spin=70.0, on_release=4, modulate=(1.0, 1.0, 1.0, 0.95),
		mat={"beat_flash": 0.4, "flash_decay": 0.12, "flash_color": [0.88, 0.70, 1.0, 1.0], "born_flash": 0.5})
	seq("dust", "dust", scale=0.75, loop=False, holds=[3, 4, 30], fade_out=(0.1, 0.3), modulate=(0.62, 0.45, 0.82, 0.75))
	seq("tear", "rift", pos=(0.0, -150.0), scale=0.64, holds=[6, 6, 6, 6], appear=0.1, from_scale=0.2, overshoot=0.08, breathe_x=0.03, breathe_y=0.05, breathe_hz=1.5, on_release=3,
		mat={"boil": 0.008, "boil_fps": 10.0, "beat_flash": 0.7, "flash_decay": 0.12, "flash_color": [0.88, 0.70, 1.0, 1.0], "born_flash": 0.6})
	mark("arcs", 2, (600, 460), (0, -110), color2=(0.91, 0.82, 1.0), size=(150.0, 190.0))
	mark("slash", 3, (600, 460), (0, -110), color2=(0.91, 0.82, 1.0), size=(70.0, 190.0))
	# 往口子里卷的暗紫光点: 四面八方各一路, 朝着当中飘
	for i, (at, d, rect) in enumerate((((-240.0, -100.0), (1.0, 0.1), (20.0, 70.0)), ((240.0, -100.0), (-1.0, 0.1), (20.0, 70.0)), ((0.0, -340.0), (0.0, 1.0), (70.0, 16.0)), ((0.0, 6.0), (0.0, -1.0), (70.0, 12.0)))):
		emitter("motes%d" % i, "p_mote", pos=at, amount=5, lifetime=0.9, one_shot=False, explosiveness=0.0, randomness=0.5, rect=rect, direction=d, spread=25.0,
			gravity=(0.0, 0.0), velocity=(170.0, 260.0), size=(14.0, 26.0), ramp=tinted(((1.0, 1.0, 1.0, 0.0), (1.0, 1.0, 1.0, 0.95), (1.0, 1.0, 1.0, 0.0)), VIOLET_T),
			seed=71 + i, curve=((0.0, 0.6), (0.3, 1.0), (1.0, 0.7)))

# ----------------------------------------------------------------------------------------------- 魔法护盾: 青色的罩子从脚底升起来罩在人物身上
def magic_shield():
	rune("rune", "rune_ward", width=300.0, appear=0.06, from_scale=0.4, overshoot=0.15, spin=90.0, fade_out=(0.36, 0.55),
		mat={"born_flash": 0.5, "flash_color": [0.8, 0.98, 1.0, 1.0]})
	mark("shock", 1, (600, 300), (0, 0), life=0.55, color=(0.3, 0.85, 1.0), color2=(0.9, 0.99, 1.0), size=(60, 280), squash=0.36, strength=0.8, span=0.3)
	mark("glow", 0, (560, 420), (0, -120), life=0.55, color=(0.25, 0.85, 1.0), color2=(0.7, 0.97, 1.0), size=(200, 170), strength=0.35, squash=1.0)
	seq("dome", "dome", scale=0.62, loop=False, holds=[4, 4], breathe_x=0.015, breathe_y=0.02, breathe_hz=2.6, fade_out=(0.40, 0.55),
		mat={"sweep": 0.9, "sweep_color": [0.9, 0.99, 1.0, 1.0], "born_flash": 0.5, "silhouette": 1, "sil_time": 0.034, "sil_color": [0.86, 0.99, 1.0, 1.0], "flash_color": [0.85, 0.98, 1.0, 1.0]})
	emitter("feathers", "p_feather", pos=(0.0, -120.0), amount=9, lifetime=0.8, explosiveness=0.6, randomness=0.5, rect=(110.0, 90.0), direction=(0.0, -1.0), spread=180.0,
		gravity=(0.0, -40.0), velocity=(50.0, 130.0), angle=(0.0, 360.0), spin=(-120.0, 120.0), size=(40.0, 70.0), ramp=tinted(((1.0, 1.0, 1.0, 0.0), (1.0, 1.0, 0.96, 0.95), (1.0, 1.0, 1.0, 0.0)), COOL_T),
		seed=81, curve=((0.0, 0.4), (0.25, 1.0), (1.0, 0.6)))

SCENES = {"heavy_strike": ("impact", heavy_strike, 0.0), "fireball": ("fireball", fireball, 0.0), "fireball_hit": ("explosion", fireball_hit, 0.0),
	"ice_pillar": ("pillar", ice_pillar, 0.0), "thunder": ("thunder", thunder, 3.0), "void_rift": ("rift", void_rift, 0.0), "magic_shield": ("shield_ring", magic_shield, 0.0)}

if __name__ == "__main__":
	for file in (sys.argv[1:] or list(SCENES)):
		if file not in SCENES:
			sys.exit("没有这个特效 %s(现在只有 %s)" % (file, ", ".join(sorted(SCENES))))
		emit(file, SCENES[file][0], SCENES[file][1], SCENES[file][2])
