import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Blobs
import Caelestia.Config
import Caelestia.Multimedia
import Caelestia.Shaders
import qs.services
import qs.utils

// Mirrors the outer-edge border arrangement around every popup, over the
// application windows underneath: the same border ring as the screen edge,
// then re-drawn desktop background (the wallpaper as it shows through the
// translucent blurred windows, for the outer-edge gap width), then the windows
// bending away around it with their focus highlight tracing the outer edge of
// the re-drawn background.
//
// The popup contours are evaluated with the exact same SDF maths as the blob
// group (rounded boxes, deformation, corner fill, pairwise smooth min), so the
// ring/gap track the rendered popups frame by frame.
Item {
    id: root

    required property ShellScreen screen
    required property Item blobHost // Item that owns the blob shapes (coordinate origin)
    required property BlobGroup group
    required property BlobInvertedRect edgeFrame
    required property HyprlandMonitor monitor
    required property real borderThickness // animated outer edge border thickness (0 in fullscreen)
    required property real roundingScale
    required property color surfaceColour // drawers border / popup background colour
    // Drop shadow cast by the re-drawn background onto the bent windows (rgb + alpha strength;
    // alpha 0 disables it). Drawn in the shader rather than as a layer effect so it only
    // falls on windows, never on the real desktop outside the window silhouettes.
    property color shadowColour: "black"
    // 0 = re-drawn background + focus highlight (drawn under the drawers blob layer),
    // 1 = border ring only (drawn in the blob layer so it shadows the background patch)
    property int mode: 0

    readonly property int maxRects: 16
    readonly property int maxWindows: 16

    // ------------------------------------------------------------------ tunables
    // Optional overrides, e.g. ~/.config/caelestia/window-bend.json:
    //   { "enabled": true, "thickness": 10, "gap": 20, "filletRadius": 20, "strokeWidth": 2 }
    // A negative value (or missing key) means "use the default below".
    property var overrides: ({})

    readonly property bool bendEnabled: overrides.enabled ?? true
    readonly property real thickness: {
        const t = overrides.thickness;
        if (t === undefined || t < 0)
            return borderThickness;
        return Math.min(t, borderThickness);
    }
    // Width of the re-drawn background between the border ring and the bent windows;
    // defaults to the outer-edge gap (Hyprland general:gaps_out) so the arrangement
    // around a popup matches the screen edge.
    readonly property real gap: {
        const g = overrides.gap;
        if (g === undefined || g < 0)
            return hyprGap;
        return g;
    }
    // Scales the fillet with the (animating) border thickness so it shrinks to 0
    // during a fullscreen transition instead of snapping off at the end.
    readonly property real thicknessRatio: Math.max(0, Math.min(1, borderThickness / Math.max(1, Config.border.thickness)))
    readonly property real filletRadius: {
        if (!bendEnabled || thickness <= 0.5 || roundingScale <= 0)
            return 0;
        const f = overrides.filletRadius;
        const base = f === undefined || f < 0 ? Config.border.smoothing : f;
        return base * thicknessRatio;
    }
    readonly property real strokeWidth: {
        const s = overrides.strokeWidth;
        return s !== undefined && s >= 0 ? s : hyprBorderSize;
    }

    // ------------------------------------------------------------ hyprland state
    // Border size / rounding / colours are read from the compositor so that the
    // traced highlight matches the windows' real focus border.
    property real hyprBorderSize: 2
    property real hyprRounding: 20
    property real hyprGap: 20
    property color activeBorderColour: Qt.alpha(Colours.palette.m3primary, 0.9)
    property color inactiveBorderColour: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.07)
    property color backgroundFallbackColour: Qt.alpha(Colours.palette.m3surfaceContainer, 1)
    property bool hyprBlurEnabled: true
    property int hyprBlurSize: 8
    property int hyprBlurPasses: 2

    // Effective blur sigma approximating Hyprland's window backdrop blur for the
    // configured size/passes (dual-Kawase; the measured spread is ~1/3 of its damage
    // radius 2 * size * (2^passes - 1)). Used to re-draw the background as it shows
    // through the blurred windows around a popup.
    readonly property real hyprBlurSigma: hyprBlurEnabled ? Math.min(12, Math.max(0, hyprBlurSize) * (Math.pow(2, Math.max(1, hyprBlurPasses)) - 1) / 1.5) : 0

    // How the re-drawn background is shown in the gap: as the wallpaper looks through the
    // translucent, blurred windows around the popup (e.g. foot at alpha 0.78), i.e. blurred
    // and mostly covered by the surface colour, so the gap blends with the surrounding
    // windows instead of ending in a bright band. Tunable in window-bend.json:
    //   "backdropVisibility" (0..1 wallpaper visibility, default 0.21),
    //   "backdropBlur" (blur sigma in px, default: derived from Hyprland's blur config).
    readonly property real backdropVisibility: {
        const v = overrides.backdropVisibility;
        return v === undefined || v < 0 ? 0.21 : Math.min(1, v);
    }
    readonly property real backdropBlur: {
        const b = overrides.backdropBlur;
        return b !== undefined && b >= 0 ? b : hyprBlurSigma;
    }

    Process {
        id: hyprOptionsProc

        command: [
            "sh",
            "-c",
            "hyprctl -j getoption general:border_size; " + "hyprctl -j getoption decoration:rounding; " + "hyprctl -j getoption general:gaps_out; " + "hyprctl -j getoption general:col.active_border; " + "hyprctl -j getoption general:col.inactive_border; " + "hyprctl -j getoption misc:background_color; " + "hyprctl -j getoption decoration:blur:enabled; " + "hyprctl -j getoption decoration:blur:size; " + "hyprctl -j getoption decoration:blur:passes"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.applyHyprOptions(text)
        }
    }

    Component.onCompleted: hyprOptionsProc.running = true

    Connections {
        target: Hypr
        function onConfigReloaded(): void {
            hyprOptionsProc.running = true;
        }
    }

    function applyHyprOptions(raw: string): void {
        const lines = String(raw).split("\n");
        for (const line of lines) {
            const s = line.trim();
            if (!s.startsWith("{"))
                continue;
            let o;
            try {
                o = JSON.parse(s);
            } catch (e) {
                continue;
            }
            if (!o || !o.option)
                continue;
            if (o.option === "general:border_size" && typeof o.int === "number")
                hyprBorderSize = Math.max(0, o.int);
            else if (o.option === "decoration:rounding" && typeof o.int === "number")
                hyprRounding = Math.max(0, o.int);
            else if (o.option === "general:gaps_out") {
                const m = String(o.css ?? o.custom ?? o.str ?? "").match(/-?\d+/);
                if (m)
                    hyprGap = Math.max(0, parseInt(m[0]));
            } else if (o.option === "misc:background_color" && typeof o.int === "number") {
                const c = o.int >>> 0;
                backgroundFallbackColour = Qt.rgba(((c >> 16) & 0xff) / 255, ((c >> 8) & 0xff) / 255, (c & 0xff) / 255, 1);
            }
            else if (o.option === "general:col.active_border")
                activeBorderColour = parseHyprColour(o, activeBorderColour);
            else if (o.option === "general:col.inactive_border")
                inactiveBorderColour = parseHyprColour(o, inactiveBorderColour);
            else if (o.option === "decoration:blur:enabled")
                hyprBlurEnabled = o.bool === true;
            else if (o.option === "decoration:blur:size" && typeof o.int === "number")
                hyprBlurSize = Math.max(0, o.int);
            else if (o.option === "decoration:blur:passes" && typeof o.int === "number")
                hyprBlurPasses = Math.max(1, o.int);
        }
    }

    function hexColour(hex: string, argb: bool, fallback: color): color {
        if (hex.length === 8) {
            const a = parseInt(argb ? hex.slice(0, 2) : hex.slice(6, 8), 16) / 255;
            const o = argb ? 2 : 0;
            return Qt.rgba(parseInt(hex.slice(o, o + 2), 16) / 255, parseInt(hex.slice(o + 2, o + 4), 16) / 255, parseInt(hex.slice(o + 4, o + 6), 16) / 255, a);
        }
        if (hex.length === 6)
            return Qt.rgba(parseInt(hex.slice(0, 2), 16) / 255, parseInt(hex.slice(2, 4), 16) / 255, parseInt(hex.slice(4, 6), 16) / 255, 1);
        return fallback;
    }

    function parseHyprColour(o: var, fallback: color): color {
        try {
            if (typeof o.gradient === "string" && o.gradient.trim() !== "")
                return hexColour(o.gradient.trim().split(/\s+/)[0], true, fallback);
            if (typeof o.custom === "string") {
                const s = o.custom.trim();
                const m = s.match(/rgba?\(\s*([0-9a-fA-F]+)\s*\)/);
                if (m)
                    return hexColour(m[1], false, fallback);
                if (/^(0x)?[0-9a-fA-F]{6,8}$/.test(s))
                    return hexColour(s.replace(/^0x/, ""), true, fallback);
            }
            if (typeof o.str === "string") {
                const m = o.str.match(/rgba?\(\s*([0-9a-fA-F]+)\s*\)/);
                if (m)
                    return hexColour(m[1], false, fallback);
            }
            if (typeof o.int === "number")
                return hexColour((o.int >>> 0).toString(16).padStart(8, "0"), true, fallback);
        } catch (e) {
            // fall through
        }
        return fallback;
    }

    // ----------------------------------------------------------- popup blob data

    function sdBox2d(px: real, py: real, cx: real, cy: real, hw: real, hh: real): real {
        const dx = Math.abs(px - cx) - hw;
        const dy = Math.abs(py - cy) - hh;
        const mdx = Math.max(dx, 0);
        const mdy = Math.max(dy, 0);
        return Math.sqrt(mdx * mdx + mdy * mdy) + Math.min(Math.max(dx, dy), 0);
    }

    function smoothstep(e0: real, e1: real, x: real): real {
        if (e1 === e0)
            return x < e0 ? 0 : 1;
        const t = Math.max(0, Math.min(1, (x - e0) / (e1 - e0)));
        return t * t * (3 - 2 * t);
    }

    function cornerFillFactor(sd: real, k: real): real {
        return Math.max(smoothstep(0, k, sd), smoothstep(0, -k, sd));
    }

    function listHas(list: var, item: var): bool {
        if (!list || list.length === undefined)
            return false;
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (e === item)
                return true;
            // Fallback identity check in case QML wraps the object anew each access
            if (e && item && e.deformScale === item.deformScale && e.radius === item.radius && e.x === item.x && e.y === item.y && e.width === item.width && e.height === item.height)
                return true;
        }
        return false;
    }

    // Outer-edge border frame geometry, mirroring BlobShape::cacheInvertedRect:
    // the inner rounded rect of the frame (the area the windows live in).
    readonly property var frameGeom: computeFrameGeom()

    function computeFrameGeom(): var {
        const g = { hasInv: false, icx: 0, icy: 0, ihw: 0, ihh: 0, radius: 0 };
        if (edgeFrame) {
            const ocx = edgeFrame.x + edgeFrame.width / 2;
            const ocy = edgeFrame.y + edgeFrame.height / 2;
            const ohw = edgeFrame.width / 2;
            const ohh = edgeFrame.height / 2;
            g.icx = ocx + (edgeFrame.borderLeft - edgeFrame.borderRight) / 2;
            g.icy = ocy + (edgeFrame.borderTop - edgeFrame.borderBottom) / 2;
            g.ihw = ohw - (edgeFrame.borderLeft + edgeFrame.borderRight) / 2;
            g.ihh = ohh - (edgeFrame.borderTop + edgeFrame.borderBottom) / 2;
            g.hasInv = g.ihw > 0 && g.ihh > 0;
            g.radius = Math.max(0, Math.min(edgeFrame.radius ?? 0, Math.min(g.ihw, g.ihh)));
        }
        return g;
    }

    // Frame inner rect for the shader: (cx, cy, hw, hh) and (radius, hasInv, 0, 0).
    readonly property vector4d frameRect: {
        const g = frameGeom;
        return g.hasInv ? Qt.vector4d(g.icx, g.icy, g.ihw, g.ihh) : Qt.vector4d(0, 0, 1e5, 1e5);
    }
    readonly property vector4d frameProps: Qt.vector4d(frameGeom.radius, frameGeom.hasInv ? 1 : 0, 0, 0)

    property var shapeInfo: buildShapeInfo()

    function buildShapeInfo(): var {
        // Inner area of the outer edge border (the area the windows live in).
        // Panels resting inside the border band (closed drawers) must not
        // contribute: thickening them would leak the band over the windows.
        const fg = frameGeom;
        const hasInv = fg.hasInv;
        const icx = fg.icx;
        const icy = fg.icy;
        const ihw = fg.ihw;
        const ihh = fg.ihh;
        const innerLeft = hasInv ? icx - ihw : -1e9;
        const innerRight = hasInv ? icx + ihw : 1e9;
        const innerTop = hasInv ? icy - ihh : -1e9;
        const innerBottom = hasInv ? icy + ihh : 1e9;

        const out = [];
        const shapes = [];
        const kids = blobHost ? blobHost.children : [];
        for (let i = 0; i < kids.length; i++) {
            const c = kids[i];
            if (!c || c === root)
                continue;
            if (c.group !== group || c.deformScale === undefined)
                continue;
            if (!(c.width > 0) || !(c.height > 0))
                continue;
            shapes.push(c);
        }

        const count = Math.min(shapes.length, maxRects);
        if (shapes.length > maxRects)
            console.warn(`WindowBend: ${shapes.length} popup shapes exceed the limit of ${maxRects}; extra shapes ignored`);

        for (let i = 0; i < count; i++) {
            const s = shapes[i];
            const w = s.width;
            const h = s.height;
            const hw = w / 2;
            const hh = h / 2;
            const dm = s.rawDeformMatrix;
            const m00 = dm.m11;
            const m01 = dm.m12;
            const m10 = dm.m21;
            const m11 = dm.m22;
            const det = m00 * m11 - m01 * m10;
            const invDet = Math.abs(det) > 1e-6 ? 1 / det : 1;
            const halfTr = 0.5 * (m00 + m11);
            const halfDiff = 0.5 * (m00 - m11);
            const maxR = Math.min(w, h) * 0.5;
            const base = Math.min(s.radius, maxR);
            const info = {
                shape: s,
                cx: s.x + hw,
                cy: s.y + hh,
                hw: hw,
                hh: hh,
                offX: dm.m14,
                offY: dm.m24,
                inv0: m11 * invDet,
                inv1: -m10 * invDet,
                inv2: -m01 * invDet,
                inv3: m00 * invDet,
                minEig: halfTr - Math.sqrt(halfDiff * halfDiff + m01 * m01),
                shX: Math.abs(m00) * hw + Math.abs(m01) * hh,
                shY: Math.abs(m10) * hw + Math.abs(m11) * hh,
                radii: [Math.min(s.topRightRadius >= 0 ? s.topRightRadius : base, maxR), Math.min(s.bottomRightRadius >= 0 ? s.bottomRightRadius : base, maxR), Math.min(s.bottomLeftRadius >= 0 ? s.bottomLeftRadius : base, maxR), Math.min(s.topLeftRadius >= 0 ? s.topLeftRadius : base, maxR)],
                mask: 0,
                exclude: s.exclude,
                excludeCorners: s.excludeCorners
            };
            // Skip panels that do not reach into the inner area (closed drawers
            // resting inside the border band).
            if (hasInv) {
                const acx = info.cx + info.offX;
                const acy = info.cy + info.offY;
                const minX = acx - info.shX;
                const maxX = acx + info.shX;
                const minY = acy - info.shY;
                const maxY = acy + info.shY;
                if (maxX <= innerLeft || minX >= innerRight || maxY <= innerTop || minY >= innerBottom)
                    continue;
            }
            out.push(info);
        }

        // Pairwise exclusions (bit j on entry i: i and j must not smooth-merge)
        for (let i = 0; i < out.length; i++) {
            for (let j = i + 1; j < out.length; j++) {
                const a = out[i];
                const b = out[j];
                if (listHas(a.exclude, b.shape) || listHas(b.exclude, a.shape)) {
                    a.mask |= 1 << j;
                    b.mask |= 1 << i;
                }
            }
        }

        // Corner fill: square off corners that sit near a neighbouring shape or
        // the outer edge border, like BlobShape::applyCornerFill does on the CPU.
        if (out.length > 0 && group.cornerFill) {
            const k = group.smoothing;
            for (let i = 0; i < out.length; i++) {
                const a = out[i];
                const cornerX = [a.cx + a.hw, a.cx + a.hw, a.cx - a.hw, a.cx - a.hw];
                const cornerY = [a.cy - a.hh, a.cy + a.hh, a.cy + a.hh, a.cy - a.hh];
                const factors = [1, 1, 1, 1];
                for (let j = 0; j < out.length; j++) {
                    if (j === i)
                        continue;
                    const b = out[j];
                    if ((a.mask & (1 << j)) !== 0)
                        continue;
                    if (listHas(a.excludeCorners, b.shape) || listHas(b.excludeCorners, a.shape))
                        continue;
                    for (let c = 0; c < 4; c++) {
                        const f = cornerFillFactor(sdBox2d(cornerX[c], cornerY[c], b.cx, b.cy, b.hw, b.hh), k);
                        if (f < factors[c])
                            factors[c] = f;
                    }
                }
                if (hasInv) {
                    for (let c = 0; c < 4; c++) {
                        const f = smoothstep(0, k, -sdBox2d(cornerX[c], cornerY[c], icx, icy, ihw, ihh));
                        if (f < factors[c])
                            factors[c] = f;
                    }
                }
                for (let c = 0; c < 4; c++)
                    a.radii[c] = Math.max(a.radii[c] * factors[c], 2);
            }
        }

        return out;
    }

    // ------------------------------------------------------------ shader data
    readonly property real smoothing: group.smoothing
    property var panelVecs: buildPanelVecs()

    function buildPanelVecs(): var {
        const info = shapeInfo;
        const vecs = [];
        for (let i = 0; i < maxRects; i++) {
            const r = info[i];
            if (r) {
                vecs.push(Qt.vector4d(r.cx, r.cy, r.hw, r.hh));
                vecs.push(Qt.vector4d(r.mask, r.offX, r.offY, r.minEig));
                vecs.push(Qt.vector4d(r.inv0, r.inv1, r.inv2, r.inv3));
                vecs.push(Qt.vector4d(r.shX, r.shY, 0, 0));
                vecs.push(Qt.vector4d(r.radii[0], r.radii[1], r.radii[2], r.radii[3]));
            } else {
                for (let j = 0; j < 5; j++)
                    vecs.push(Qt.vector4d(0, 0, 0, 0));
            }
        }
        return vecs;
    }


    property var windowList: buildWindowList()
    property var windowVecs: buildWindowVecs()

    function buildWindowList(): var {
        const out = [];
        const mon = monitor;
        if (!mon || !screen)
            return out;
        const activeAddr = mon.activeWorkspace?.address ?? "";
        const specialAddr = Hypr.specialWorkspaceFor(mon)?.address ?? "";
        const toplevels = Hyprland.toplevels.values;
        for (let i = 0; i < toplevels.length; i++) {
            const t = toplevels[i];
            const ipc = t.lastIpcObject;
            if (!ipc || !ipc.mapped || ipc.hidden)
                continue;
            const addr = t.workspace?.address ?? "";
            if (!addr || (addr !== activeAddr && (specialAddr === "" || addr !== specialAddr)))
                continue;
            const at = ipc.at;
            const size = ipc.size;
            if (!at || !size || !(size[0] > 0) || !(size[1] > 0))
                continue;
            // focusHistoryID 0 is the most recently focused window (the active one). Use
            // it alone when present: Quickshell's `activated` is only driven by
            // activewindowv2 events and can be stale (it may stay true on windows that
            // are no longer focused, and stays false for windows that already existed
            // when the shell started). Fall back to `activated` only if Hyprland does
            // not report a focus history id.
            const hasHist = typeof ipc.focusHistoryID === "number" && ipc.focusHistoryID >= 0;
            const focusId = hasHist ? ipc.focusHistoryID : 1e6;
            out.push({
                cx: at[0] - screen.x + size[0] / 2,
                cy: at[1] - screen.y + size[1] / 2,
                hw: size[0] / 2,
                hh: size[1] / 2,
                focused: hasHist ? focusId === 0 : t.activated === true,
                order: hasHist ? focusId : t.activated === true ? 0 : 1e6
            });
        }
        // Bottom to top: Hyprland's focusHistoryID is 0 for the most recently focused.
        // Sorting descending puts the oldest first, so the last maxWindows entries are
        // the most recently focused / topmost ones; keep those.
        out.sort((a, b) => b.order - a.order);
        if (out.length > maxWindows)
            console.warn(`WindowBend: ${out.length} windows exceed the limit of ${maxWindows}; keeping the ${maxWindows} most recently focused`);
        return out.slice(-maxWindows);
    }

    function buildWindowVecs(): var {
        const list = windowList;
        const b = hyprBorderSize;
        const radius = Math.max(0, hyprRounding) + Math.max(0, b);
        const vecs = [];
        for (let i = 0; i < maxWindows; i++) {
            const w = list[i];
            if (w) {
                // Silhouette = content rect + compositor border (the border is drawn outside `at`/`size`)
                vecs.push(Qt.vector4d(w.cx, w.cy, w.hw + b, w.hh + b));
                vecs.push(Qt.vector4d(radius, w.focused ? 1 : 0, 0, 0));
            } else {
                vecs.push(Qt.vector4d(0, 0, 0, 0));
                vecs.push(Qt.vector4d(0, 0, 0, 0));
            }
        }
        return vecs;
    }


    // Border colours as straight RGBA vec4s (vector4d avoids QColor's
    // premultiplication; the names must match the shader's uniform block).
    readonly property vector4d bandColor: Qt.vector4d(surfaceColour.r, surfaceColour.g, surfaceColour.b, 1)
    readonly property vector4d shadowColor: Qt.vector4d(shadowColour.r, shadowColour.g, shadowColour.b, shadowColour.a)
    readonly property vector4d bgFallback: Qt.vector4d(backgroundFallbackColour.r, backgroundFallbackColour.g, backgroundFallbackColour.b, 1)
    readonly property vector4d activeColor: Qt.vector4d(activeBorderColour.r, activeBorderColour.g, activeBorderColour.b, activeBorderColour.a)
    readonly property vector4d inactiveColor: Qt.vector4d(inactiveBorderColour.r, inactiveBorderColour.g, inactiveBorderColour.b, inactiveBorderColour.a)

    // Bounding box (minX, minY, maxX, maxY) of every popup shape dilated by the
    // ring, background gap and fillet reach, so the fragment shader can reject most
    // pixels immediately.
    readonly property vector4d popupBounds: {
        const info = shapeInfo;
        if (info.length === 0)
            return Qt.vector4d(0, 0, -1, -1);
        const pad = thickness + gap + Math.max(smoothing, filletRadius) + 4;
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (let i = 0; i < info.length; i++) {
            const r = info[i];
            const cx = r.cx + r.offX;
            const cy = r.cy + r.offY;
            x0 = Math.min(x0, cx - r.shX - pad);
            x1 = Math.max(x1, cx + r.shX + pad);
            y0 = Math.min(y0, cy - r.shY - pad);
            y1 = Math.max(y1, cy + r.shY + pad);
        }
        return Qt.vector4d(x0, y0, x1, y1);
    }

    readonly property bool activeBend: bendEnabled && thickness > 0.5 && roundingScale > 0 && shapeInfo.length > 0

    // Hyprland emits no IPC event for floating-window moves/resizes (and Quickshell's
    // lastIpcObject only refreshes on a sparse set of events), so poll the toplevel
    // geometry while the effect is active to keep the bend aligned with the windows.
    Timer {
        interval: 50
        repeat: true
        running: root.activeBend
        onTriggered: Hyprland.refreshToplevels()
    }

    // --------------------------------------------- re-drawn desktop background
    // Hidden copy of this screen's wallpaper, sampled (and blurred/tinted like a
    // translucent window backdrop) by the shader to re-draw the background between
    // the border ring and the bent windows. Matches the background layer's Wallpaper
    // (same Visual component) so the patch blends seamlessly.
    // Only loaded for the background pass (mode 0).
    Loader {
        id: backgroundLoader

        anchors.fill: parent
        active: root.mode === 0

        sourceComponent: Visual {
            anchors.fill: parent
            source: Wallpapers.current
            playing: false
            animate: false
        }
    }

    ShaderEffectSource {
        id: backgroundCapture

        sourceItem: backgroundLoader.item
        hideSource: true
        live: true
        recursive: false
    }

    // ------------------------------------------------------------------ shader
    ShaderEffect {
        id: effect

        anchors.fill: parent
        visible: root.activeBend
        vertexShader: Shaders.passthrough
        fragmentShader: Qt.resolvedUrl(Quickshell.shellPath("modules/drawers/shaders/windowbend.frag.qsb"))

        // Uniform block members (names must match windowbend.frag).
        property real itemWidth: root.width
        property real itemHeight: root.height
        property real thickness: root.thickness
        property real gap: root.gap
        property real smoothing: root.smoothing
        property real filletRadius: root.filletRadius
        property real strokeWidth: root.strokeWidth
        property int rectCount: root.shapeInfo.length
        property int windowCount: root.windowList.length
        property int mode: root.mode
        property vector4d bandColor: root.bandColor
        property vector4d bgFallback: root.bgFallback
        property vector4d activeColor: root.activeColor
        property vector4d inactiveColor: root.inactiveColor
        property vector4d popupBounds: root.popupBounds
        property vector4d frameRect: root.frameRect
        property vector4d frameProps: root.frameProps
        property vector4d shadowColor: root.shadowColor
        property vector4d backdropParams: Qt.vector4d(root.backdropVisibility, root.backdropBlur, 0, 0)
        property Item backgroundTexture: backgroundCapture
        property vector4d pd0: root.panelVecs[0]
        property vector4d pd1: root.panelVecs[1]
        property vector4d pd2: root.panelVecs[2]
        property vector4d pd3: root.panelVecs[3]
        property vector4d pd4: root.panelVecs[4]
        property vector4d pd5: root.panelVecs[5]
        property vector4d pd6: root.panelVecs[6]
        property vector4d pd7: root.panelVecs[7]
        property vector4d pd8: root.panelVecs[8]
        property vector4d pd9: root.panelVecs[9]
        property vector4d pd10: root.panelVecs[10]
        property vector4d pd11: root.panelVecs[11]
        property vector4d pd12: root.panelVecs[12]
        property vector4d pd13: root.panelVecs[13]
        property vector4d pd14: root.panelVecs[14]
        property vector4d pd15: root.panelVecs[15]
        property vector4d pd16: root.panelVecs[16]
        property vector4d pd17: root.panelVecs[17]
        property vector4d pd18: root.panelVecs[18]
        property vector4d pd19: root.panelVecs[19]
        property vector4d pd20: root.panelVecs[20]
        property vector4d pd21: root.panelVecs[21]
        property vector4d pd22: root.panelVecs[22]
        property vector4d pd23: root.panelVecs[23]
        property vector4d pd24: root.panelVecs[24]
        property vector4d pd25: root.panelVecs[25]
        property vector4d pd26: root.panelVecs[26]
        property vector4d pd27: root.panelVecs[27]
        property vector4d pd28: root.panelVecs[28]
        property vector4d pd29: root.panelVecs[29]
        property vector4d pd30: root.panelVecs[30]
        property vector4d pd31: root.panelVecs[31]
        property vector4d pd32: root.panelVecs[32]
        property vector4d pd33: root.panelVecs[33]
        property vector4d pd34: root.panelVecs[34]
        property vector4d pd35: root.panelVecs[35]
        property vector4d pd36: root.panelVecs[36]
        property vector4d pd37: root.panelVecs[37]
        property vector4d pd38: root.panelVecs[38]
        property vector4d pd39: root.panelVecs[39]
        property vector4d pd40: root.panelVecs[40]
        property vector4d pd41: root.panelVecs[41]
        property vector4d pd42: root.panelVecs[42]
        property vector4d pd43: root.panelVecs[43]
        property vector4d pd44: root.panelVecs[44]
        property vector4d pd45: root.panelVecs[45]
        property vector4d pd46: root.panelVecs[46]
        property vector4d pd47: root.panelVecs[47]
        property vector4d pd48: root.panelVecs[48]
        property vector4d pd49: root.panelVecs[49]
        property vector4d pd50: root.panelVecs[50]
        property vector4d pd51: root.panelVecs[51]
        property vector4d pd52: root.panelVecs[52]
        property vector4d pd53: root.panelVecs[53]
        property vector4d pd54: root.panelVecs[54]
        property vector4d pd55: root.panelVecs[55]
        property vector4d pd56: root.panelVecs[56]
        property vector4d pd57: root.panelVecs[57]
        property vector4d pd58: root.panelVecs[58]
        property vector4d pd59: root.panelVecs[59]
        property vector4d pd60: root.panelVecs[60]
        property vector4d pd61: root.panelVecs[61]
        property vector4d pd62: root.panelVecs[62]
        property vector4d pd63: root.panelVecs[63]
        property vector4d pd64: root.panelVecs[64]
        property vector4d pd65: root.panelVecs[65]
        property vector4d pd66: root.panelVecs[66]
        property vector4d pd67: root.panelVecs[67]
        property vector4d pd68: root.panelVecs[68]
        property vector4d pd69: root.panelVecs[69]
        property vector4d pd70: root.panelVecs[70]
        property vector4d pd71: root.panelVecs[71]
        property vector4d pd72: root.panelVecs[72]
        property vector4d pd73: root.panelVecs[73]
        property vector4d pd74: root.panelVecs[74]
        property vector4d pd75: root.panelVecs[75]
        property vector4d pd76: root.panelVecs[76]
        property vector4d pd77: root.panelVecs[77]
        property vector4d pd78: root.panelVecs[78]
        property vector4d pd79: root.panelVecs[79]
        property vector4d wd0: root.windowVecs[0]
        property vector4d wd1: root.windowVecs[1]
        property vector4d wd2: root.windowVecs[2]
        property vector4d wd3: root.windowVecs[3]
        property vector4d wd4: root.windowVecs[4]
        property vector4d wd5: root.windowVecs[5]
        property vector4d wd6: root.windowVecs[6]
        property vector4d wd7: root.windowVecs[7]
        property vector4d wd8: root.windowVecs[8]
        property vector4d wd9: root.windowVecs[9]
        property vector4d wd10: root.windowVecs[10]
        property vector4d wd11: root.windowVecs[11]
        property vector4d wd12: root.windowVecs[12]
        property vector4d wd13: root.windowVecs[13]
        property vector4d wd14: root.windowVecs[14]
        property vector4d wd15: root.windowVecs[15]
        property vector4d wd16: root.windowVecs[16]
        property vector4d wd17: root.windowVecs[17]
        property vector4d wd18: root.windowVecs[18]
        property vector4d wd19: root.windowVecs[19]
        property vector4d wd20: root.windowVecs[20]
        property vector4d wd21: root.windowVecs[21]
        property vector4d wd22: root.windowVecs[22]
        property vector4d wd23: root.windowVecs[23]
        property vector4d wd24: root.windowVecs[24]
        property vector4d wd25: root.windowVecs[25]
        property vector4d wd26: root.windowVecs[26]
        property vector4d wd27: root.windowVecs[27]
        property vector4d wd28: root.windowVecs[28]
        property vector4d wd29: root.windowVecs[29]
        property vector4d wd30: root.windowVecs[30]
        property vector4d wd31: root.windowVecs[31]
    }

    // ----------------------------------------------------------- user tunables
    FileView {
        path: `${Paths.config}/window-bend.json`
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onLoadFailed: root.overrides = ({})
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.overrides = data && typeof data === "object" ? data : ({});
            } catch (e) {
                console.warn("WindowBend: invalid window-bend.json:", e);
                root.overrides = ({});
            }
        }
    }
}
