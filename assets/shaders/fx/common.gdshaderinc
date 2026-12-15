// 女巫师技能特效共用的函数(任务 113): 由 assets/shaders/fx/ 下的着色器 #include, 自己没有 shader_type。
// 约定: 坐标是节点本地的像素(原点 = 特效的锚点, 和场景里一样 y 向上为负); t = 这个特效活了几秒;
//       k = 收尾(1 = 完整, 宿主放开之后退到 0); 颜色都是 vec4, 最亮的地方也留着颜色(不写纯白, 防过曝光)。
// 不用贴图、不用随机数: 噪声全是从坐标算出来的, 同一个 t 画出来的一模一样(截图两遍逐字节一样靠这个)。

// ---------------------------------------------------------------- 噪声
float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// 值噪声, 0 ~ 1
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 四层的分形噪声, 0 ~ 1(两头收着)
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 17.3;
		a *= 0.5;
	}
	return v / 0.9375;
}

// 三角波, 0 ~ 1(画闪电的折线用)
float tri(float x) {
	return abs(fract(x) * 2.0 - 1.0);
}

// ---------------------------------------------------------------- 曲线
// 0 ~ 1 的一段进度, 先快后慢
float ease_out(float x) {
	float c = clamp(x, 0.0, 1.0);
	return 1.0 - (1.0 - c) * (1.0 - c);
}

// 先快后慢、过了头再回来一点(冰晶从地里长出来那种)
float ease_back(float x) {
	float c = clamp(x, 0.0, 1.0);
	float u = c - 1.0;
	return 1.0 + 2.2 * u * u * u + 1.2 * u * u;
}

// ---------------------------------------------------------------- 颜色
// 颜色按 x(夹在 0 ~ 1) 在三段里过渡: c0 -> c1 -> c2 -> c3(各占三分之一)
vec4 ramp4(float x, vec4 c0, vec4 c1, vec4 c2, vec4 c3) {
	float u = clamp(x, 0.0, 1.0) * 3.0;
	if (u < 1.0) {
		return mix(c0, c1, u);
	}
	if (u < 2.0) {
		return mix(c1, c2, u - 1.0);
	}
	return mix(c2, c3, u - 2.0);
}

// 纸纹: 细细的颗粒, 0.9 ~ 1.0(乘在颜色上, 像水彩纸的颗粒; 静止的, 不随时间变)
float grain(vec2 p) {
	return 0.9 + 0.1 * vnoise(p * 0.9);
}

// ---------------------------------------------------------------- 合成
// 把一层压在已经画好的上面(都是直通的颜色 + 透明度, 也就是"上层挡着下层"): 挡着的部分看不见了。
// 合成出来的颜色夹在两层自己的颜色之间——几层光叠在一起也不会泛白(V3 防过曝光: 最亮的地方也留着颜色)。
// 从没有东西的 vec4(0.0) 起头, 一层层 over 上去, 最后把结果直接写进 COLOR
vec4 over(vec4 acc, vec4 layer) {
	float a_in = clamp(acc.a, 0.0, 1.0);
	float a_layer = clamp(layer.a, 0.0, 1.0);
	float a_out = a_layer + a_in * (1.0 - a_layer);
	vec3 rgb = vec3(0.0);
	if (a_out > 1e-4) {
		rgb = (layer.rgb * a_layer + acc.rgb * a_in * (1.0 - a_layer)) / a_out;
	}
	return vec4(rgb, a_out);
}

// 一个柔柔的圆点: 中心最实, 到 r 处没有了(d = 到中心的距离)
float soft_dot(float d, float r) {
	return clamp(1.0 - d / r, 0.0, 1.0);
}

// 椭圆的"到边的距离"(近似, 像素): p 是相对椭圆中心的坐标, r 是两个半轴
float ellipse_d(vec2 p, vec2 r) {
	return (length(p / r) - 1.0) * min(r.x, r.y);
}
