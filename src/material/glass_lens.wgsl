// 内置暗色透镜。直接取样岛体背后的桌面，控件由宿主随后绘制。
fn lens_glint(distance : f32, width : f32) -> f32 {
    let d = distance / width;
    return 0.63 * exp(-d * d * 2.1) + 0.30 * exp(-d * d * 0.24);
}

fn material(i : MaterialIn) -> vec4<f32> {
    let p = i.px;
    let distance = body_sdf_exact(p);
    if (distance >= 0.65) {
        return vec4<f32>(0.0);
    }
    let ppp = max(frame.env.z, 0.01);
    let size = max(frame.body.zw, vec2<f32>(1.0));
    let uv = (p - frame.body.xy) / size;
    let centered = uv - vec2<f32>(0.5);
    let phase = frame.env.x * (6.2831853 / 7.0) * param(0u);
    let wave = sin(phase);
    let drift = cos(phase);

    // 中央轻微放大，靠边的弧面把图案向内折射得更明显。
    let step_x = vec2<f32>(1.0, 0.0);
    let step_y = vec2<f32>(0.0, 1.0);
    let gradient = vec2<f32>(
        body_sdf_exact(p + step_x) - body_sdf_exact(p - step_x),
        body_sdf_exact(p + step_y) - body_sdf_exact(p - step_y)
    );
    let normal = gradient / max(length(gradient), 0.001);
    let short_side = min(size.x, size.y) / ppp;
    let band = clamp(short_side * 0.40, 5.0, 34.0);
    let bevel = pow(clamp(1.0 + distance / (band * ppp), 0.0, 1.0), 1.65);
    let bend = band * 0.46 * ppp;
    let magnify = 0.14 - 0.06 * min(dot(centered, centered) * 2.0, 1.0);
    let refracted = p - centered * size * magnify - normal * bevel * bend;
    let desktop = sample_backdrop(refracted);
    let brightness = dot(desktop, vec3<f32>(0.2126, 0.7152, 0.0722));
    let transmission = 0.60 - 0.24 * smoothstep(0.28, 1.0, brightness);
    let smoke = vec3<f32>(0.067, 0.071, 0.083);
    var color = mix(smoke, desktop, transmission);

    // 明亮的反光只沿局部曲面扫过，保留玻璃内部的细弧、宽柔光和色散。
    let u = uv.x;
    let v = uv.y;
    let crest = 0.105 + 0.21 * (1.0 - exp(-max(u - 0.23 - 0.035 * wave, 0.0) * 10.0))
        + 0.035 * sin(u * 13.0 + phase);
    let foot = 0.90 - 0.18 * (1.0 - exp(-max(0.83 - u + 0.028 * drift, 0.0) * 8.5))
        + 0.032 * sin(u * 12.0 - phase);
    let left = 0.10 + 0.026 * sin(v * 5.2 - 1.35 + 0.22 * wave);
    let right = 0.90 - 0.022 * sin(v * 5.4 - 1.55 - 0.42 * wave);
    let horizontal = max(0.95 * ppp / size.y, 0.006);
    let vertical = max(0.95 * ppp / size.x, 0.002);
    let warm_mask = smoothstep(0.015, 0.14, u) * (1.0 - smoothstep(0.34, 0.79, u));
    let ice_mask = smoothstep(0.26, 0.77, u) * (1.0 - smoothstep(0.85, 0.97, u));
    let side_mask = smoothstep(0.12, 0.62, v) * (1.0 - smoothstep(0.94, 1.03, v));
    let pearl = warm_mask * lens_glint(v - crest, horizontal);
    let ice = ice_mask * lens_glint(v - foot, horizontal);
    let warm_fringe = 0.22 * warm_mask * lens_glint(v - crest - horizontal * 2.0, horizontal);
    let cool_fringe = 0.25 * ice_mask * lens_glint(v - foot + horizontal * 2.4, horizontal);
    let sides = side_mask * (lens_glint(u - left, vertical * 1.4)
        + lens_glint(u - right, vertical * 1.3));
    let sheen_uv = (uv - vec2<f32>(0.12, 0.11)) * vec2<f32>(6.3, 8.0);
    let sheen = 0.21 * exp(-dot(sheen_uv, sheen_uv));
    let shine = pearl * vec3<f32>(0.91, 0.83, 0.74) + ice * vec3<f32>(0.56, 0.73, 1.0)
        + warm_fringe * vec3<f32>(0.83, 0.56, 0.37) + cool_fringe * vec3<f32>(0.36, 0.60, 1.0)
        + sides * vec3<f32>(0.43, 0.52, 0.64) + sheen * vec3<f32>(0.83, 0.78, 0.73);
    let glint_strength = mix(0.96, 0.66, clamp(frame.shape.y, 0.0, 1.0));
    color = clamp(color + glint_strength * shine * (vec3<f32>(1.0) - color), vec3<f32>(0.0), vec3<f32>(1.0));
    let alpha = 1.0 - smoothstep(-0.65, 0.65, distance);
    return vec4<f32>(color * alpha, alpha);
}
