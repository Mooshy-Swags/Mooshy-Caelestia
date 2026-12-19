#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

// Window bend effect: re-draws the drawers' border around every popup blob and
// bends the outlines of the windows below away from the popup, with the same
// border (thickness, smoothing, colour) as the outer edge frame.
//
// Keep the uniform block in sync with WindowBend.qml.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float itemWidth;
    float itemHeight;
    float thickness;      // border thickness of the band around popups
    float smoothing;      // blob group smoothing (k), used for the popup union
    float filletRadius;   // fillet radius where a window's outline bends away
    float strokeWidth;    // width of the focus highlight traced along the bend
    int rectCount;        // popup blob rect count (<= 16)
    int windowCount;      // bent window count (<= 16)
    vec4 bandColor;       // rgb of the border colour (same as the outer edge border)
    vec4 activeColor;     // rgba of the focused window's border
    vec4 inactiveColor;   // rgba of an unfocused window's border
    // Qt 6 ShaderEffect has no array uniforms, so per-item data is passed as
    // individually named vec4s: 16 popup shapes x 5 (identical layout to
    // blob.frag) followed by 16 windows x 2: (cx, cy, hw, hh),
    // (radius, focused, 0, 0).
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


// Unpack the named uniforms into arrays (see uniform block above).
vec4 rectData[80];
vec4 windowData[32];

void unpackData() {
    rectData[0] = pd0;
    rectData[1] = pd1;
    rectData[2] = pd2;
    rectData[3] = pd3;
    rectData[4] = pd4;
    rectData[5] = pd5;
    rectData[6] = pd6;
    rectData[7] = pd7;
    rectData[8] = pd8;
    rectData[9] = pd9;
    rectData[10] = pd10;
    rectData[11] = pd11;
    rectData[12] = pd12;
    rectData[13] = pd13;
    rectData[14] = pd14;
    rectData[15] = pd15;
    rectData[16] = pd16;
    rectData[17] = pd17;
    rectData[18] = pd18;
    rectData[19] = pd19;
    rectData[20] = pd20;
    rectData[21] = pd21;
    rectData[22] = pd22;
    rectData[23] = pd23;
    rectData[24] = pd24;
    rectData[25] = pd25;
    rectData[26] = pd26;
    rectData[27] = pd27;
    rectData[28] = pd28;
    rectData[29] = pd29;
    rectData[30] = pd30;
    rectData[31] = pd31;
    rectData[32] = pd32;
    rectData[33] = pd33;
    rectData[34] = pd34;
    rectData[35] = pd35;
    rectData[36] = pd36;
    rectData[37] = pd37;
    rectData[38] = pd38;
    rectData[39] = pd39;
    rectData[40] = pd40;
    rectData[41] = pd41;
    rectData[42] = pd42;
    rectData[43] = pd43;
    rectData[44] = pd44;
    rectData[45] = pd45;
    rectData[46] = pd46;
    rectData[47] = pd47;
    rectData[48] = pd48;
    rectData[49] = pd49;
    rectData[50] = pd50;
    rectData[51] = pd51;
    rectData[52] = pd52;
    rectData[53] = pd53;
    rectData[54] = pd54;
    rectData[55] = pd55;
    rectData[56] = pd56;
    rectData[57] = pd57;
    rectData[58] = pd58;
    rectData[59] = pd59;
    rectData[60] = pd60;
    rectData[61] = pd61;
    rectData[62] = pd62;
    rectData[63] = pd63;
    rectData[64] = pd64;
    rectData[65] = pd65;
    rectData[66] = pd66;
    rectData[67] = pd67;
    rectData[68] = pd68;
    rectData[69] = pd69;
    rectData[70] = pd70;
    rectData[71] = pd71;
    rectData[72] = pd72;
    rectData[73] = pd73;
    rectData[74] = pd74;
    rectData[75] = pd75;
    rectData[76] = pd76;
    rectData[77] = pd77;
    rectData[78] = pd78;
    rectData[79] = pd79;
    windowData[0] = wd0;
    windowData[1] = wd1;
    windowData[2] = wd2;
    windowData[3] = wd3;
    windowData[4] = wd4;
    windowData[5] = wd5;
    windowData[6] = wd6;
    windowData[7] = wd7;
    windowData[8] = wd8;
    windowData[9] = wd9;
    windowData[10] = wd10;
    windowData[11] = wd11;
    windowData[12] = wd12;
    windowData[13] = wd13;
    windowData[14] = wd14;
    windowData[15] = wd15;
    windowData[16] = wd16;
    windowData[17] = wd17;
    windowData[18] = wd18;
    windowData[19] = wd19;
    windowData[20] = wd20;
    windowData[21] = wd21;
    windowData[22] = wd22;
    windowData[23] = wd23;
    windowData[24] = wd24;
    windowData[25] = wd25;
    windowData[26] = wd26;
    windowData[27] = wd27;
    windowData[28] = wd28;
    windowData[29] = wd29;
    windowData[30] = wd30;
    windowData[31] = wd31;
}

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

// Merged SDF of the popup blob shapes. Mirrors the non-inverted part of
// blob.frag (rounded box evaluation, deformation, minimum-eigenvalue
// correction, pairwise smooth min with exclusions) so that the offset band and
// fillets track the rendered popup contour exactly.
float popupSdf(vec2 pixel) {
    float dArr[16];
    for (int i = 0; i < rectCount; i++) {
        vec4 rect = rectData[i * 5];         // cx, cy, hw, hh
        vec4 props = rectData[i * 5 + 1];    // excludeMask, offsetX, offsetY, minEig
        vec4 invDm = rectData[i * 5 + 2];    // inverse deform matrix
        vec4 sh = rectData[i * 5 + 3];       // screenHalfX, screenHalfY, 0, 0
        vec4 radii = rectData[i * 5 + 4];    // effective per-corner radii (tr, br, bl, tl)

        vec2 center = rect.xy + props.yz;

        // Early-out: the band and its fillet can only be influenced while the
        // rect's SDF is below thickness + smoothing, so pad the AABB by both.
        vec2 extent = sh.xy + vec2(thickness + max(smoothing, filletRadius) * 2.0 + 2.0);
        if (abs(pixel.x - center.x) > extent.x || abs(pixel.y - center.y) > extent.y) {
            dArr[i] = 1e10;
            continue;
        }

        mat2 invDeform = mat2(invDm.xy, invDm.zw);
        vec2 transformedPixel = center + invDeform * (pixel - center);
        float d = sdRoundedBox4(transformedPixel, center, rect.zw, radii);

        d *= max(props.w, 0.01);
        dArr[i] = d;
    }

    float mergedSdf = 1e10;
    for (int i = 0; i < rectCount; i++)
        mergedSdf = min(mergedSdf, dArr[i]);

    for (int i = 0; i < rectCount; i++) {
        if (dArr[i] >= 1e9)
            continue;
        int excludeMask = int(rectData[i * 5 + 1].x + 0.5);
        for (int j = i + 1; j < rectCount; j++) {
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

float coverage(float d) {
    float w = fwidth(d);
    return 1.0 - smoothstep(-w, w, d);
}

void main() {
    unpackData();

    vec2 pixel = qt_TexCoord0 * vec2(itemWidth, itemHeight);

    // The band is the popup union thickened by the outer-edge border thickness,
    // i.e. the same border that is drawn along the outer edge of the screen.
    float dBand = popupSdf(pixel) - thickness;
    if (dBand > filletRadius + 1.0) {
        fragColor = vec4(0.0);
        return;
    }
    float material = dBand;

    // Window silhouettes (content + compositor border). A window's outline bends
    // away from the popup with the same circular fillet the outer edge frame uses
    // where it joins a popup, so the cut region is smin(band, outside-of-window).
    float dSArr[16];
    float dHArr[16];
    for (int i = 0; i < windowCount; i++) {
        vec4 wrect = windowData[i * 2];
        vec4 wprops = windowData[i * 2 + 1];
        float wr = min(wprops.x, min(wrect.z, wrect.w));
        float dS = sdRoundedBox(pixel, wrect.xy, wrect.zw, wr);
        float dH = 1e10;

        // Only windows whose boundary is near the band can be bent by it.
        if (dS <= filletRadius + 2.0) {
            if (dBand >= filletRadius)
                dH = -dS;
            else
                dH = smin(dBand, -dS, filletRadius);
            material = min(material, max(dS, dH));
        }

        dSArr[i] = dS;
        dHArr[i] = dH;
    }

    float a = coverage(material);
    vec3 color = bandColor.rgb;
    vec4 outCol = vec4(color * a, a);

    // Focus highlight: trace the border width on the visible side of each bent
    // window outline, limited to the bend region so untouched window edges keep
    // their compositor-drawn border. Windows are ordered bottom to top.
    for (int i = 0; i < windowCount; i++) {
        if (dHArr[i] >= 1e9)
            continue;

        float strip = max(max(dHArr[i] - strokeWidth, -dHArr[i]), max(dSArr[i], dBand - filletRadius));
        float s = coverage(strip);
        if (s > 0.0) {
            vec4 c = windowData[i * 2 + 1].y > 0.5 ? activeColor : inactiveColor;
            float sa = s * c.a;
            outCol.rgb = c.rgb * sa + outCol.rgb * (1.0 - sa);
            outCol.a = sa + outCol.a * (1.0 - sa);
        }
    }

    fragColor = outCol * qt_Opacity;
}
