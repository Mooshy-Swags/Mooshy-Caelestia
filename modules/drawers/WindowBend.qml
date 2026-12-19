import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Blobs
import Caelestia.Config
import Caelestia.Shaders
import qs.services
import qs.utils

// Re-draws the drawers' border around each popup edge over the application
// windows underneath, bending the windows' outlines away from the popup with
// the same border (thickness, smoothing, colour) as the outer edge border.
//
// The popup contours are evaluated with the exact same SDF maths as the blob
// group (rounded boxes, deformation, corner fill, pairwise smooth min), so the
// band tracks the rendered popups frame by frame.
ShaderEffect {
    id: root

    required property ShellScreen screen
    required property Item blobHost // Item that owns the blob shapes (coordinate origin)
    required property BlobGroup group
    required property BlobInvertedRect edgeFrame
    required property HyprlandMonitor monitor
    required property real borderThickness // animated outer edge border thickness (0 in fullscreen)
    required property real roundingScale
    required property color surfaceColour // drawers border / popup background colour

    readonly property int maxRects: 16
    readonly property int maxWindows: 16

    // ------------------------------------------------------------------ tunables
    // Optional overrides, e.g. ~/.config/caelestia/window-bend.json:
    //   { "enabled": true, "thickness": 10, "filletRadius": 20, "strokeWidth": 2 }
    // A negative value (or missing key) means "use the default below".
    property var overrides: ({})

    readonly property bool bendEnabled: overrides.enabled ?? true
    readonly property real thickness: {
        const t = overrides.thickness;
        if (t === undefined || t < 0)
            return borderThickness;
        return Math.min(t, borderThickness);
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
    property color activeBorderColour: Qt.alpha(Colours.palette.m3primary, 0.9)
    property color inactiveBorderColour: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.07)

    Process {
        id: hyprOptionsProc

        command: [
            "sh",
            "-c",
            "hyprctl -j getoption general:border_size; " + "hyprctl -j getoption decoration:rounding; " + "hyprctl -j getoption general:col.active_border; " + "hyprctl -j getoption general:col.inactive_border"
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
            else if (o.option === "general:col.active_border")
                activeBorderColour = parseHyprColour(o, activeBorderColour);
            else if (o.option === "general:col.inactive_border")
                inactiveBorderColour = parseHyprColour(o, inactiveBorderColour);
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

    property var shapeInfo: buildShapeInfo()

    function buildShapeInfo(): var {
        // Inner area of the outer edge border (the area the windows live in).
        // Panels resting inside the border band (closed drawers) must not
        // contribute: thickening them would leak the band over the windows.
        let innerLeft = -1e9;
        let innerTop = -1e9;
        let innerRight = 1e9;
        let innerBottom = 1e9;
        let hasInv = false;
        let icx = 0;
        let icy = 0;
        let ihw = 0;
        let ihh = 0;
        if (edgeFrame) {
            const ocx = edgeFrame.x + edgeFrame.width / 2;
            const ocy = edgeFrame.y + edgeFrame.height / 2;
            const ohw = edgeFrame.width / 2;
            const ohh = edgeFrame.height / 2;
            icx = ocx + (edgeFrame.borderLeft - edgeFrame.borderRight) / 2;
            icy = ocy + (edgeFrame.borderTop - edgeFrame.borderBottom) / 2;
            ihw = ohw - (edgeFrame.borderLeft + edgeFrame.borderRight) / 2;
            ihh = ohh - (edgeFrame.borderTop + edgeFrame.borderBottom) / 2;
            hasInv = ihw > 0 && ihh > 0;
            if (hasInv) {
                innerLeft = icx - ihw;
                innerRight = icx + ihw;
                innerTop = icy - ihh;
                innerBottom = icy + ihh;
            }
        }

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

    // ------------------------------------------------------------------ uniforms
    property real itemWidth: width
    property real itemHeight: height
    property real smoothing: group.smoothing

    property int rectCount: shapeInfo.length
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

    property vector4d pd0: panelVecs[0]
    property vector4d pd1: panelVecs[1]
    property vector4d pd2: panelVecs[2]
    property vector4d pd3: panelVecs[3]
    property vector4d pd4: panelVecs[4]
    property vector4d pd5: panelVecs[5]
    property vector4d pd6: panelVecs[6]
    property vector4d pd7: panelVecs[7]
    property vector4d pd8: panelVecs[8]
    property vector4d pd9: panelVecs[9]
    property vector4d pd10: panelVecs[10]
    property vector4d pd11: panelVecs[11]
    property vector4d pd12: panelVecs[12]
    property vector4d pd13: panelVecs[13]
    property vector4d pd14: panelVecs[14]
    property vector4d pd15: panelVecs[15]
    property vector4d pd16: panelVecs[16]
    property vector4d pd17: panelVecs[17]
    property vector4d pd18: panelVecs[18]
    property vector4d pd19: panelVecs[19]
    property vector4d pd20: panelVecs[20]
    property vector4d pd21: panelVecs[21]
    property vector4d pd22: panelVecs[22]
    property vector4d pd23: panelVecs[23]
    property vector4d pd24: panelVecs[24]
    property vector4d pd25: panelVecs[25]
    property vector4d pd26: panelVecs[26]
    property vector4d pd27: panelVecs[27]
    property vector4d pd28: panelVecs[28]
    property vector4d pd29: panelVecs[29]
    property vector4d pd30: panelVecs[30]
    property vector4d pd31: panelVecs[31]
    property vector4d pd32: panelVecs[32]
    property vector4d pd33: panelVecs[33]
    property vector4d pd34: panelVecs[34]
    property vector4d pd35: panelVecs[35]
    property vector4d pd36: panelVecs[36]
    property vector4d pd37: panelVecs[37]
    property vector4d pd38: panelVecs[38]
    property vector4d pd39: panelVecs[39]
    property vector4d pd40: panelVecs[40]
    property vector4d pd41: panelVecs[41]
    property vector4d pd42: panelVecs[42]
    property vector4d pd43: panelVecs[43]
    property vector4d pd44: panelVecs[44]
    property vector4d pd45: panelVecs[45]
    property vector4d pd46: panelVecs[46]
    property vector4d pd47: panelVecs[47]
    property vector4d pd48: panelVecs[48]
    property vector4d pd49: panelVecs[49]
    property vector4d pd50: panelVecs[50]
    property vector4d pd51: panelVecs[51]
    property vector4d pd52: panelVecs[52]
    property vector4d pd53: panelVecs[53]
    property vector4d pd54: panelVecs[54]
    property vector4d pd55: panelVecs[55]
    property vector4d pd56: panelVecs[56]
    property vector4d pd57: panelVecs[57]
    property vector4d pd58: panelVecs[58]
    property vector4d pd59: panelVecs[59]
    property vector4d pd60: panelVecs[60]
    property vector4d pd61: panelVecs[61]
    property vector4d pd62: panelVecs[62]
    property vector4d pd63: panelVecs[63]
    property vector4d pd64: panelVecs[64]
    property vector4d pd65: panelVecs[65]
    property vector4d pd66: panelVecs[66]
    property vector4d pd67: panelVecs[67]
    property vector4d pd68: panelVecs[68]
    property vector4d pd69: panelVecs[69]
    property vector4d pd70: panelVecs[70]
    property vector4d pd71: panelVecs[71]
    property vector4d pd72: panelVecs[72]
    property vector4d pd73: panelVecs[73]
    property vector4d pd74: panelVecs[74]
    property vector4d pd75: panelVecs[75]
    property vector4d pd76: panelVecs[76]
    property vector4d pd77: panelVecs[77]
    property vector4d pd78: panelVecs[78]
    property vector4d pd79: panelVecs[79]

    property var windowList: buildWindowList()
    property int windowCount: windowList.length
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
            // focusHistoryID 0 is the most recently focused window (the active one). Prefer
            // it over `activated`: Quickshell only sets `activated` from activewindowv2
            // events, so it stays false for windows that already existed when the shell
            // (re)started until the next focus change.
            const focusId = typeof ipc.focusHistoryID === "number" && ipc.focusHistoryID >= 0 ? ipc.focusHistoryID : 1e6;
            out.push({
                cx: at[0] - screen.x + size[0] / 2,
                cy: at[1] - screen.y + size[1] / 2,
                hw: size[0] / 2,
                hh: size[1] / 2,
                focused: focusId === 0 || t.activated === true,
                order: focusId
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

    property vector4d wd0: windowVecs[0]
    property vector4d wd1: windowVecs[1]
    property vector4d wd2: windowVecs[2]
    property vector4d wd3: windowVecs[3]
    property vector4d wd4: windowVecs[4]
    property vector4d wd5: windowVecs[5]
    property vector4d wd6: windowVecs[6]
    property vector4d wd7: windowVecs[7]
    property vector4d wd8: windowVecs[8]
    property vector4d wd9: windowVecs[9]
    property vector4d wd10: windowVecs[10]
    property vector4d wd11: windowVecs[11]
    property vector4d wd12: windowVecs[12]
    property vector4d wd13: windowVecs[13]
    property vector4d wd14: windowVecs[14]
    property vector4d wd15: windowVecs[15]
    property vector4d wd16: windowVecs[16]
    property vector4d wd17: windowVecs[17]
    property vector4d wd18: windowVecs[18]
    property vector4d wd19: windowVecs[19]
    property vector4d wd20: windowVecs[20]
    property vector4d wd21: windowVecs[21]
    property vector4d wd22: windowVecs[22]
    property vector4d wd23: windowVecs[23]
    property vector4d wd24: windowVecs[24]
    property vector4d wd25: windowVecs[25]
    property vector4d wd26: windowVecs[26]
    property vector4d wd27: windowVecs[27]
    property vector4d wd28: windowVecs[28]
    property vector4d wd29: windowVecs[29]
    property vector4d wd30: windowVecs[30]
    property vector4d wd31: windowVecs[31]

    // Border colours as straight RGBA vec4s (vector4d avoids QColor's
    // premultiplication; the names must match the shader's uniform block).
    property vector4d bandColor: Qt.vector4d(surfaceColour.r, surfaceColour.g, surfaceColour.b, 1)
    property vector4d activeColor: Qt.vector4d(activeBorderColour.r, activeBorderColour.g, activeBorderColour.b, activeBorderColour.a)
    property vector4d inactiveColor: Qt.vector4d(inactiveBorderColour.r, inactiveBorderColour.g, inactiveBorderColour.b, inactiveBorderColour.a)

    // Bounding box (minX, minY, maxX, maxY) of every popup shape dilated by the band
    // and fillet reach, so the fragment shader can reject most pixels immediately.
    property vector4d popupBounds: {
        const info = shapeInfo;
        if (info.length === 0)
            return Qt.vector4d(0, 0, -1, -1);
        const pad = thickness + Math.max(smoothing, filletRadius) + 4;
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

    readonly property bool activeBend: bendEnabled && thickness > 0.5 && roundingScale > 0 && rectCount > 0

    // Hyprland emits no IPC event for floating-window moves/resizes (and Quickshell's
    // lastIpcObject only refreshes on a sparse set of events), so poll the toplevel
    // geometry while the effect is active to keep the bend aligned with the windows.
    Timer {
        interval: 50
        repeat: true
        running: root.activeBend
        onTriggered: Hyprland.refreshToplevels()
    }

    // ------------------------------------------------------------------ shaders
    visible: activeBend
    vertexShader: Shaders.passthrough
    fragmentShader: Qt.resolvedUrl(Quickshell.shellPath("modules/drawers/shaders/windowbend.frag.qsb"))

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
