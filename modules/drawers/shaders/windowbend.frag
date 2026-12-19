#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

// Window bend effect: mirrors the outer-edge border arrangement around every popup.
// Around a popup edge: the same border ring as the outer screen edge (thickness,
// colour, rounding, smoothing), then re-drawn desktop background (the wallpaper, for
// the same width as the outer-edge gap), then the windows bent away around it, with
// their focus border highlight tracing the outer edge of the re-drawn background.
//
// Keep the uniform block in sync with WindowBend.qml.
//
// Qt 6 ShaderEffect has no array uniforms, so per-item data arrives as named vec4
// uniforms: pd0..pd79 = 16 popup shapes x 5 (identical layout to blob.frag: rect,
// props, inverse deform matrix, screen half extents, corner radii) and wd0..wd31 =
// 16 windows x 2: (cx, cy, hw, hh), (radius, focused, 0, 0). The per-item reads
// below are unrolled because dynamic indexing of the uniform block is not possible
// and copying all uniforms into private arrays per fragment is far too slow.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float itemWidth;
    float itemHeight;
    float thickness;      // outer-edge border thickness (the ring around popups)
    float gap;            // outer-edge gap: width of re-drawn background around the ring
    float smoothing;      // blob group smoothing (k), used for the popup union
    float filletRadius;   // fillet radius where a window's outline bends away
    float strokeWidth;    // width of the focus highlight traced along the bend
    int rectCount;        // popup blob rect count (<= 16)
    int windowCount;      // bent window count (<= 16)
    int mode;             // 0 = re-drawn background + focus highlight, 1 = border ring
    vec4 bandColor;       // colour of the outer-edge border (surface colour)
    vec4 bgFallback;      // background colour used when the wallpaper texture is empty
    vec4 activeColor;     // rgba of the focused window's border
    vec4 inactiveColor;   // rgba of an unfocused window's border
    vec4 popupBounds;     // minX, minY, maxX, maxY of the popup union + cut reach
    vec4 frameRect;       // outer-edge frame inner rect: cx, cy, halfW, halfH
    vec4 frameProps;      // x = inner rounding radius, y = frame present (1/0)
    vec4 shadowColor;     // rgb = shadow colour, a = shadow strength (0 disables)
    vec4 backdropParams;  // x = wallpaper visibility through the window backdrop (0..1), y = backdrop blur sigma in px
    vec4 pd0;
    vec4 pd1;
    vec4 pd2;
    vec4 pd3;
    vec4 pd4;
    vec4 pd5;
    vec4 pd6;
    vec4 pd7;
    vec4 pd8;
    vec4 pd9;
    vec4 pd10;
    vec4 pd11;
    vec4 pd12;
    vec4 pd13;
    vec4 pd14;
    vec4 pd15;
    vec4 pd16;
    vec4 pd17;
    vec4 pd18;
    vec4 pd19;
    vec4 pd20;
    vec4 pd21;
    vec4 pd22;
    vec4 pd23;
    vec4 pd24;
    vec4 pd25;
    vec4 pd26;
    vec4 pd27;
    vec4 pd28;
    vec4 pd29;
    vec4 pd30;
    vec4 pd31;
    vec4 pd32;
    vec4 pd33;
    vec4 pd34;
    vec4 pd35;
    vec4 pd36;
    vec4 pd37;
    vec4 pd38;
    vec4 pd39;
    vec4 pd40;
    vec4 pd41;
    vec4 pd42;
    vec4 pd43;
    vec4 pd44;
    vec4 pd45;
    vec4 pd46;
    vec4 pd47;
    vec4 pd48;
    vec4 pd49;
    vec4 pd50;
    vec4 pd51;
    vec4 pd52;
    vec4 pd53;
    vec4 pd54;
    vec4 pd55;
    vec4 pd56;
    vec4 pd57;
    vec4 pd58;
    vec4 pd59;
    vec4 pd60;
    vec4 pd61;
    vec4 pd62;
    vec4 pd63;
    vec4 pd64;
    vec4 pd65;
    vec4 pd66;
    vec4 pd67;
    vec4 pd68;
    vec4 pd69;
    vec4 pd70;
    vec4 pd71;
    vec4 pd72;
    vec4 pd73;
    vec4 pd74;
    vec4 pd75;
    vec4 pd76;
    vec4 pd77;
    vec4 pd78;
    vec4 pd79;
    vec4 wd0;
    vec4 wd1;
    vec4 wd2;
    vec4 wd3;
    vec4 wd4;
    vec4 wd5;
    vec4 wd6;
    vec4 wd7;
    vec4 wd8;
    vec4 wd9;
    vec4 wd10;
    vec4 wd11;
    vec4 wd12;
    vec4 wd13;
    vec4 wd14;
    vec4 wd15;
    vec4 wd16;
    vec4 wd17;
    vec4 wd18;
    vec4 wd19;
    vec4 wd20;
    vec4 wd21;
    vec4 wd22;
    vec4 wd23;
    vec4 wd24;
    vec4 wd25;
    vec4 wd26;
    vec4 wd27;
    vec4 wd28;
    vec4 wd29;
    vec4 wd30;
    vec4 wd31;
};

// A copy of the desktop background (modules/background Wallpaper) for this screen.
layout(binding = 1) uniform sampler2D backgroundTexture;

float sdRoundedBox(vec2 p, vec2 center, vec2 halfSize, float radius) {
    vec2 d = abs(p - center) - halfSize + vec2(radius);
    return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
}

float sdRoundedBox4(vec2 p, vec2 center, vec2 halfSize, vec4 r) {
    // r = (topRight, bottomRight, bottomLeft, topLeft)
    p -= center;
    r.xy = (p.x > 0.0) ? r.xy : r.wz;
    r.x  = (p.y > 0.0) ? r.y : r.x;
    vec2 q = abs(p) - halfSize + r.x;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
}

float smin(float a, float b, float k) {
    // Circular smooth min, identical to blob.frag: the fillet is a true circular
    // arc of radius k tangent to both surfaces.
    return max(k, min(a, b)) - length(max(vec2(k) - vec2(a, b), vec2(0.0)));
}

// Signed distance of one popup blob rect, identical to blob.frag's non-inverted
// evaluation (rounded box with per-corner radii, deformation, min-eigenvalue
// correction, AABB early-out).
float panelDist(vec2 pixel, vec4 rect, vec4 props, vec4 invDm, vec4 sh, vec4 radii) {
    vec2 center = rect.xy + props.yz;
    vec2 extent = sh.xy + vec2(thickness + gap + max(smoothing, filletRadius) * 2.0 + 2.0);
    if (abs(pixel.x - center.x) > extent.x || abs(pixel.y - center.y) > extent.y)
        return 1e10;

    mat2 invDeform = mat2(invDm.xy, invDm.zw);
    vec2 transformedPixel = center + invDeform * (pixel - center);
    float d = sdRoundedBox4(transformedPixel, center, rect.zw, radii);
    return d * max(props.w, 0.01);
}

float coverage(float d) {
    // Fixed ~1px antialiasing ramp. fwidth(d) would blow up on pixels whose 2x2 quad
    // straddles a control-flow boundary (the early-outs and window/occlusion skips
    // below leave helper-lane values undefined), smearing a faint half-transparent
    // outline ~filletRadius outside the drawn region. All distances here are pixel
    // distances with ~unit gradient, so a constant width antialiases cleanly.
    return 1.0 - smoothstep(-1.0, 1.0, d);
}

// Blurred desktop background, approximating the compositor's window backdrop blur
// (Hyprland's dual-Kawase blur; a 5x5 Gaussian kernel on the wallpaper texture).
vec4 blurBackground(vec2 uv, float sigma) {
    vec4 c = texture(backgroundTexture, uv);
    if (sigma < 0.25)
        return c;
    vec2 px = 1.0 / vec2(max(itemWidth, 1.0), max(itemHeight, 1.0));
    float stepPx = sigma * 1.1;
    float inv2s2 = 1.0 / (2.0 * sigma * sigma);
    vec4 sum = vec4(0.0);
    float wsum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 off = vec2(float(i), float(j)) * stepPx;
            float w = exp(-dot(off, off) * inv2s2);
            sum += textureLod(backgroundTexture, uv + off * px, 0.0) * w;
            wsum += w;
        }
    }
    return sum / wsum;
}

// Merged SDF of the popup blob shapes: same rounded-box evaluation, deformation,
// minimum-eigenvalue correction, pairwise smooth min and exclusion masks as
// blob.frag, so that the offset ring / background gap / fillets track the rendered
// popup contour.
float popupSdf(vec2 pixel) {
    float dArr[16];
    float mArr[16];
    if (rectCount > 0) {
        dArr[0] = panelDist(pixel, pd0, pd1, pd2, pd3, pd4);
        mArr[0] = pd1.x;
    } else {
        dArr[0] = 1e10; mArr[0] = 0.0;
    }
    if (rectCount > 1) {
        dArr[1] = panelDist(pixel, pd5, pd6, pd7, pd8, pd9);
        mArr[1] = pd6.x;
    } else {
        dArr[1] = 1e10; mArr[1] = 0.0;
    }
    if (rectCount > 2) {
        dArr[2] = panelDist(pixel, pd10, pd11, pd12, pd13, pd14);
        mArr[2] = pd11.x;
    } else {
        dArr[2] = 1e10; mArr[2] = 0.0;
    }
    if (rectCount > 3) {
        dArr[3] = panelDist(pixel, pd15, pd16, pd17, pd18, pd19);
        mArr[3] = pd16.x;
    } else {
        dArr[3] = 1e10; mArr[3] = 0.0;
    }
    if (rectCount > 4) {
        dArr[4] = panelDist(pixel, pd20, pd21, pd22, pd23, pd24);
        mArr[4] = pd21.x;
    } else {
        dArr[4] = 1e10; mArr[4] = 0.0;
    }
    if (rectCount > 5) {
        dArr[5] = panelDist(pixel, pd25, pd26, pd27, pd28, pd29);
        mArr[5] = pd26.x;
    } else {
        dArr[5] = 1e10; mArr[5] = 0.0;
    }
    if (rectCount > 6) {
        dArr[6] = panelDist(pixel, pd30, pd31, pd32, pd33, pd34);
        mArr[6] = pd31.x;
    } else {
        dArr[6] = 1e10; mArr[6] = 0.0;
    }
    if (rectCount > 7) {
        dArr[7] = panelDist(pixel, pd35, pd36, pd37, pd38, pd39);
        mArr[7] = pd36.x;
    } else {
        dArr[7] = 1e10; mArr[7] = 0.0;
    }
    if (rectCount > 8) {
        dArr[8] = panelDist(pixel, pd40, pd41, pd42, pd43, pd44);
        mArr[8] = pd41.x;
    } else {
        dArr[8] = 1e10; mArr[8] = 0.0;
    }
    if (rectCount > 9) {
        dArr[9] = panelDist(pixel, pd45, pd46, pd47, pd48, pd49);
        mArr[9] = pd46.x;
    } else {
        dArr[9] = 1e10; mArr[9] = 0.0;
    }
    if (rectCount > 10) {
        dArr[10] = panelDist(pixel, pd50, pd51, pd52, pd53, pd54);
        mArr[10] = pd51.x;
    } else {
        dArr[10] = 1e10; mArr[10] = 0.0;
    }
    if (rectCount > 11) {
        dArr[11] = panelDist(pixel, pd55, pd56, pd57, pd58, pd59);
        mArr[11] = pd56.x;
    } else {
        dArr[11] = 1e10; mArr[11] = 0.0;
    }
    if (rectCount > 12) {
        dArr[12] = panelDist(pixel, pd60, pd61, pd62, pd63, pd64);
        mArr[12] = pd61.x;
    } else {
        dArr[12] = 1e10; mArr[12] = 0.0;
    }
    if (rectCount > 13) {
        dArr[13] = panelDist(pixel, pd65, pd66, pd67, pd68, pd69);
        mArr[13] = pd66.x;
    } else {
        dArr[13] = 1e10; mArr[13] = 0.0;
    }
    if (rectCount > 14) {
        dArr[14] = panelDist(pixel, pd70, pd71, pd72, pd73, pd74);
        mArr[14] = pd71.x;
    } else {
        dArr[14] = 1e10; mArr[14] = 0.0;
    }
    if (rectCount > 15) {
        dArr[15] = panelDist(pixel, pd75, pd76, pd77, pd78, pd79);
        mArr[15] = pd76.x;
    } else {
        dArr[15] = 1e10; mArr[15] = 0.0;
    }

    float mergedSdf = 1e10;
    for (int i = 0; i < 16; i++)
        mergedSdf = min(mergedSdf, dArr[i]);

    for (int i = 0; i < 16; i++) {
        if (dArr[i] >= 1e9)
            continue;
        int excludeMask = int(mArr[i] + 0.5);
        for (int j = i + 1; j < 16; j++) {
            if (dArr[j] >= 1e9)
                continue;
            if ((excludeMask & (1 << j)) != 0)
                continue;
            if (max(dArr[i], dArr[j]) >= smoothing)
                continue;
            mergedSdf = min(mergedSdf, smin(dArr[i], dArr[j], smoothing));
        }
    }

    return mergedSdf;
}

// Window silhouette SDF and bent cut-out SDF for one window.
// rect = (cx, cy, hw, hh) of the silhouette (content rect + compositor border),
// props = (radius, focused, 0, 0). dCut = distance outside the cut boundary (the
// outer edge of the re-drawn background). The cut region is smin(dCut, outside-of-
// window): the same circular fillet the outer edge frame uses where it joins a popup.
// Keep dH continuous everywhere: a piecewise branch that jumps between values would
// put a false outline along the branch contour wherever the cut is antialiased.
vec2 windowEval(float dCut, vec2 pixel, vec4 rect, vec4 props) {
    float wr = min(props.x, min(rect.z, rect.w));
    float dS = sdRoundedBox(pixel, rect.xy, rect.zw, wr);
    float dH = filletRadius > 0.01 ? smin(dCut, -dS, filletRadius) : max(dCut, -dS);
    return vec2(dS, dH);
}

void main() {
    vec2 pixel = qt_TexCoord0 * vec2(itemWidth, itemHeight);

    // Cheap rejection for the majority of the screen: nothing is drawn outside
    // the popups + ring + gap + fillet reach.
    if (pixel.x < popupBounds.x || pixel.x > popupBounds.z || pixel.y < popupBounds.y || pixel.y > popupBounds.w) {
        fragColor = vec4(0.0);
        return;
    }

    // Popup / ring / gap silhouettes, built like blob.frag's mergedSdf: inflate the
    // popup union by the ring thickness (then the outer-edge gap) and smooth-union the
    // result with the outer-edge frame (inverted border ring) using the group smoothing
    // radius. This reproduces the frame's base flare where a popup attaches to the
    // outer edge: the ring's outer edge leaves the frame inner edge tangentially and
    // sweeps into the popup side, exactly like the rendered popup blob shifted outward
    // by the ring thickness, instead of ending in a cap or cutting across the flare.
    float popupDist = popupSdf(pixel);
    float kSmooth = max(smoothing, 0.0);
    float frameDist = frameProps.y > 0.5 ? -sdRoundedBox(pixel, frameRect.xy, frameRect.zw, frameProps.x) : 1e6;

    // Border ring pass (rendered in the popup/blob layer above, so its shadow falls
    // onto the re-drawn background and the windows, like the outer edge border).
    // Only evaluated near a popup; away from popups the frame itself already draws
    // the border ring edge (smin(popupDist - thickness, frameDist, k) == frameDist).
    if (mode == 1) {
        if (popupDist - thickness > kSmooth + 1.0) {
            fragColor = vec4(0.0);
            return;
        }
        float dRing = kSmooth > 0.01 ? smin(popupDist - thickness, frameDist, kSmooth) : min(popupDist - thickness, frameDist);
        float ringA = coverage(dRing);
        fragColor = vec4(bandColor.rgb * ringA, ringA) * qt_Opacity;
        return;
    }

    float dCut = kSmooth > 0.01 ? smin(popupDist - (thickness + gap), frameDist, kSmooth) : min(popupDist - (thickness + gap), frameDist);
    if (dCut > filletRadius + 1.0) {
        fragColor = vec4(0.0);
        return;
    }

    float dSArr[16];
    float dHArr[16];
    float fArr[16];
    vec2 wv;
    if (windowCount > 0) {
        wv = windowEval(dCut, pixel, wd0, wd1);
        dSArr[0] = wv.x; dHArr[0] = wv.y; fArr[0] = wd1.y;
    } else {
        dSArr[0] = 1e10; dHArr[0] = 1e10; fArr[0] = 0.0;
    }
    if (windowCount > 1) {
        wv = windowEval(dCut, pixel, wd2, wd3);
        dSArr[1] = wv.x; dHArr[1] = wv.y; fArr[1] = wd3.y;
    } else {
        dSArr[1] = 1e10; dHArr[1] = 1e10; fArr[1] = 0.0;
    }
    if (windowCount > 2) {
        wv = windowEval(dCut, pixel, wd4, wd5);
        dSArr[2] = wv.x; dHArr[2] = wv.y; fArr[2] = wd5.y;
    } else {
        dSArr[2] = 1e10; dHArr[2] = 1e10; fArr[2] = 0.0;
    }
    if (windowCount > 3) {
        wv = windowEval(dCut, pixel, wd6, wd7);
        dSArr[3] = wv.x; dHArr[3] = wv.y; fArr[3] = wd7.y;
    } else {
        dSArr[3] = 1e10; dHArr[3] = 1e10; fArr[3] = 0.0;
    }
    if (windowCount > 4) {
        wv = windowEval(dCut, pixel, wd8, wd9);
        dSArr[4] = wv.x; dHArr[4] = wv.y; fArr[4] = wd9.y;
    } else {
        dSArr[4] = 1e10; dHArr[4] = 1e10; fArr[4] = 0.0;
    }
    if (windowCount > 5) {
        wv = windowEval(dCut, pixel, wd10, wd11);
        dSArr[5] = wv.x; dHArr[5] = wv.y; fArr[5] = wd11.y;
    } else {
        dSArr[5] = 1e10; dHArr[5] = 1e10; fArr[5] = 0.0;
    }
    if (windowCount > 6) {
        wv = windowEval(dCut, pixel, wd12, wd13);
        dSArr[6] = wv.x; dHArr[6] = wv.y; fArr[6] = wd13.y;
    } else {
        dSArr[6] = 1e10; dHArr[6] = 1e10; fArr[6] = 0.0;
    }
    if (windowCount > 7) {
        wv = windowEval(dCut, pixel, wd14, wd15);
        dSArr[7] = wv.x; dHArr[7] = wv.y; fArr[7] = wd15.y;
    } else {
        dSArr[7] = 1e10; dHArr[7] = 1e10; fArr[7] = 0.0;
    }
    if (windowCount > 8) {
        wv = windowEval(dCut, pixel, wd16, wd17);
        dSArr[8] = wv.x; dHArr[8] = wv.y; fArr[8] = wd17.y;
    } else {
        dSArr[8] = 1e10; dHArr[8] = 1e10; fArr[8] = 0.0;
    }
    if (windowCount > 9) {
        wv = windowEval(dCut, pixel, wd18, wd19);
        dSArr[9] = wv.x; dHArr[9] = wv.y; fArr[9] = wd19.y;
    } else {
        dSArr[9] = 1e10; dHArr[9] = 1e10; fArr[9] = 0.0;
    }
    if (windowCount > 10) {
        wv = windowEval(dCut, pixel, wd20, wd21);
        dSArr[10] = wv.x; dHArr[10] = wv.y; fArr[10] = wd21.y;
    } else {
        dSArr[10] = 1e10; dHArr[10] = 1e10; fArr[10] = 0.0;
    }
    if (windowCount > 11) {
        wv = windowEval(dCut, pixel, wd22, wd23);
        dSArr[11] = wv.x; dHArr[11] = wv.y; fArr[11] = wd23.y;
    } else {
        dSArr[11] = 1e10; dHArr[11] = 1e10; fArr[11] = 0.0;
    }
    if (windowCount > 12) {
        wv = windowEval(dCut, pixel, wd24, wd25);
        dSArr[12] = wv.x; dHArr[12] = wv.y; fArr[12] = wd25.y;
    } else {
        dSArr[12] = 1e10; dHArr[12] = 1e10; fArr[12] = 0.0;
    }
    if (windowCount > 13) {
        wv = windowEval(dCut, pixel, wd26, wd27);
        dSArr[13] = wv.x; dHArr[13] = wv.y; fArr[13] = wd27.y;
    } else {
        dSArr[13] = 1e10; dHArr[13] = 1e10; fArr[13] = 0.0;
    }
    if (windowCount > 14) {
        wv = windowEval(dCut, pixel, wd28, wd29);
        dSArr[14] = wv.x; dHArr[14] = wv.y; fArr[14] = wd29.y;
    } else {
        dSArr[14] = 1e10; dHArr[14] = 1e10; fArr[14] = 0.0;
    }
    if (windowCount > 15) {
        wv = windowEval(dCut, pixel, wd30, wd31);
        dSArr[15] = wv.x; dHArr[15] = wv.y; fArr[15] = wd31.y;
    } else {
        dSArr[15] = 1e10; dHArr[15] = 1e10; fArr[15] = 0.0;
    }

    // Occlusion: occlArr[i] is the smallest silhouette distance of the windows
    // drawn above window i (windows are ordered bottom to top). A lower window may
    // only bend/outline pixels not covered by a higher one.
    float occlArr[16];
    for (int i = 0; i < 16; i++)
        occlArr[i] = 1e10;
    float above = 1e10;
    for (int i = windowCount - 1; i >= 0; i--) {
        occlArr[i] = above;
        above = min(above, dSArr[i]);
    }

    // Region of the windows cut away around the popup; it is re-drawn as desktop
    // background (the wallpaper) outside the border ring. The cut is extended 1px
    // past each window's silhouette so the patch also covers the window's own AA
    // fringe and border: otherwise the window edge bleeds through at the patch
    // boundary, leaving a line where the window originally was.
    float material = 1e10;
    for (int i = 0; i < 16; i++) {
        if (dHArr[i] >= 1e9 || occlArr[i] <= 0.0)
            continue;
        material = min(material, max(dSArr[i] - 1.0, dHArr[i]));
    }

    // Bent-window edge shadow: the re-drawn background casts a soft shadow onto the
    // remaining windows, like the outer edge border does onto the gap. Only applied
    // over windows (winGate), never onto the real desktop outside the window
    // silhouette, where the patch has to blend seamlessly into the real background.
    float dWin = 1e10;
    for (int i = 0; i < 16; i++) {
        if (dSArr[i] < 1e9)
            dWin = min(dWin, dSArr[i]);
    }
    float winGate = 1.0 - smoothstep(0.0, 0.75, dWin);
    float shadowA = shadowColor.a * 0.45 * (1.0 - smoothstep(-1.0, 11.0, material)) * winGate;

    float bgA = coverage(material);
    vec3 bgCol = vec3(0.0);
    if (material < 1.0) {
        // The revealed background is drawn the way the desktop wallpaper shows through
        // the translucent, blurred windows around the popup (e.g. foot at alpha 0.78 over
        // the compositor's window blur): blurred by that backdrop blur and mostly tinted
        // with the surface colour, so the gap blends with the surrounding windows instead
        // of standing out as a bright sharp band whose start and end are obvious.
        vec4 bgTex = blurBackground(qt_TexCoord0, backdropParams.y);
        vec3 texCol = bgFallback.rgb * (1.0 - bgTex.a) + bgTex.rgb;
        bgCol = mix(bandColor.rgb, texCol, clamp(backdropParams.x, 0.0, 1.0));
    }
    // Shadow behind the re-drawn background; the patch composites over it.
    vec4 outCol = vec4(shadowColor.rgb * shadowA, shadowA);
    outCol.rgb = bgCol * bgA + outCol.rgb * (1.0 - bgA);
    outCol.a = bgA + outCol.a * (1.0 - bgA);

    // Focus highlight: trace the border width on the visible side of each bent
    // window outline (the outer edge of the re-drawn background), limited to the
    // bend region so untouched window edges keep their compositor-drawn border, and
    // kept off the window's own border band so it is not alpha-blended twice.
    for (int i = 0; i < 16; i++) {
        if (dHArr[i] >= 1e9 || occlArr[i] <= 0.0)
            continue;
        float strip = max(max(dHArr[i] - strokeWidth, -dHArr[i]), max(dSArr[i] + strokeWidth, dCut - filletRadius));
        float s = coverage(strip);
        if (s > 0.0) {
            vec4 c = fArr[i] > 0.5 ? activeColor : inactiveColor;
            float sa = s * c.a;
            outCol.rgb = c.rgb * sa + outCol.rgb * (1.0 - sa);
            outCol.a = sa + outCol.a * (1.0 - sa);
        }
    }

    fragColor = outCol * qt_Opacity;
}
