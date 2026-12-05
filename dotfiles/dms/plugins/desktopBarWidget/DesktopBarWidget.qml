import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.Modules.Plugins
import qs.Modules.DBar
import qs.Modules.SurfaceWidgets

// Hosts one real DankBar widget on the desktop via the shell's own SurfaceWidgetFactory
// (the same renderer the bar and dock use). Hovering opens that widget's normal popout
// next to the icon. Middle-click opens an on-desktop editor for the popup's position/size.
// Relies on internal DMS modules (tested on v2.1.2).
DesktopPluginComponent {
    id: root

    property var screen: null

    // ---- Defaults file (defaults.json next to this file, live-reloaded) ----
    property var defaults: ({})
    FileView {
        id: defaultsFile
        path: Qt.resolvedUrl("defaults.json").toString().replace(/^file:\/\//, "")
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.defaults = JSON.parse(text()) || {};
            } catch (e) {
                console.warn("desktopBarWidget: defaults.json is not valid JSON:", e);
            }
        }
        onLoadFailed: root.defaults = ({})
    }

    // "Use defaults" switch (per widget, on unless turned off): when on, defaultable keys ignore
    // this widget's own values and come from defaults.json.
    readonly property bool useDefaults: (pluginData ? pluginData.useDefaults : undefined) !== false

    // Instance value (only when not using defaults) > defaults.json > built-in fallback. null = unset.
    function opt(key, fallback) {
        const governed = useDefaults && defaultableKeys.indexOf(key) !== -1;
        const v = pluginData ? pluginData[key] : undefined;
        if (!governed && v !== undefined && v !== null)
            return v;
        const d = defaults ? defaults[key] : undefined;
        if (d !== undefined && d !== null)
            return d;
        return fallback;
    }

    // Keys that defaults.json can provide (and that "save as default"/"reset" act on).
    readonly property var defaultableKeys: ["hoverOpen", "hoverDelay", "backgroundStyle", "opacity", "iconOpacity", "cornerRadius", "pillPadding", "backgroundColor", "customColor", "borderWidth", "borderColor", "customBorderColor", "borderOpacity", "popupPlacement", "popupGap", "popupOffsetX", "popupOffsetY", "popupWidth", "popupHeight"]

    readonly property string widgetId: pluginData.widgetId ?? "clock"
    readonly property bool hoverOpen: opt("hoverOpen", true)
    readonly property int hoverDelay: opt("hoverDelay", 150)

    // ---- Background ----
    readonly property string bgStyle: opt("backgroundStyle", "bar") // bar | custom | none
    readonly property bool customBg: bgStyle === "custom" // custom color + padding
    readonly property real pillPadding: Math.max(0, opt("pillPadding", 6))
    // Extra space between pill and background edge: only in custom style (bar style matches the bar pill).
    readonly property real padding: customBg ? pillPadding : 0
    readonly property real cornerRadiusSetting: opt("cornerRadius", -1)
    readonly property real borderWidth: Math.max(0, opt("borderWidth", 0))
    readonly property real borderOpacity: opt("borderOpacity", 100) / 100

    function themeColor(mode, custom) {
        switch (mode) {
        case "surface":
            return Theme.surfaceContainer;
        case "surfaceHigh":
            return Theme.surfaceContainerHigh;
        case "primary":
            return Theme.primary;
        case "secondary":
            return Theme.secondary;
        case "outline":
            return Theme.outline;
        case "custom":
            return custom;
        default:
            return Theme.widgetBaseBackgroundColor;
        }
    }
    readonly property color bgColor: themeColor(opt("backgroundColor", "theme"), opt("customColor", "#1e1e2e"))
    readonly property color borderColor: themeColor(opt("borderColor", "outline"), opt("customBorderColor", "#ffffff"))

    minWidth: 32
    minHeight: 24

    readonly property real defaultWidth: 120
    readonly property real defaultHeight: 44

    // Bar config the widgets read styling/options from: the first real bar, made always-visible.
    readonly property var baseBarConfig: SettingsData.getPrimaryBarConfig() ?? ({})

    // Crisp scaling: lay the widget out natively at the desktop size instead of stretching a
    // bar-sized render. Icons follow bar thickness; text follows fontScale (barTextSize steps
    // by thickness band, so fontScale is corrected to keep text proportional).
    readonly property real innerPad: baseBarConfig.innerPadding ?? SettingsData.barInnerPaddingDefault
    readonly property real baseCross: Theme.barWidgetThickness(innerPad, 1)
    readonly property real baseBarCross: Theme.barThickness(innerPad, 1)
    readonly property real nativeK: Math.max(0.5, Math.round(((root.height - padding * 2) / baseCross) * 100) / 100)
    readonly property real cross: Math.round(baseCross * nativeK)
    readonly property real barCross: Math.round(baseBarCross * nativeK)
    readonly property real baseFontScale: baseBarConfig.fontScale ?? 1
    readonly property real nativeFontScale: {
        const maxText = baseBarConfig.maximizeWidgetText ?? false;
        const t0 = Theme.barTextSize(baseBarCross, baseFontScale, maxText);
        const t1 = Theme.barTextSize(barCross, 1, maxText);
        return t1 > 0 ? (t0 * nativeK) / t1 : baseFontScale * nativeK;
    }

    readonly property var desktopConfig: Object.assign({}, baseBarConfig, {
        id: "desktop-" + (instanceId || widgetId),
        enabled: true,
        visible: true,
        autoHide: false,
        position: 0,
        widgetExpansion: "popout-none",
        clickThrough: false,
        fontScale: nativeFontScale,
        // The pill's own background is always hidden; the plugin draws it (so corner radius etc. work
        // in every style). "bar" style uses the bar's pill color.
        noBackground: true,
        // Pill fill alpha comes from barWidgetTransparency(); override it so the background fades
        // independently of icons/text. Unset => follow the bar's own style.
        widgetFollowInterfaceStyle: hasOpacity ? false : (baseBarConfig.widgetFollowInterfaceStyle ?? true),
        widgetTransparency: hasOpacity ? pillOpacity : (baseBarConfig.widgetTransparency ?? 1)
    })

    // "opacity" = background; "iconOpacity" = icons/text.
    readonly property bool hasOpacity: opt("opacity", null) !== null
    readonly property real pillOpacity: opt("opacity", 100) / 100
    readonly property real widgetOpacity: opt("iconOpacity", 100) / 100

    // Residual transform scale (≈1, or <1 when the box is narrower than the pill) — no upscaling blur.
    // Visible pill size: bar widgets are barThickness tall but draw their pill (widgetThickness
    // tall) centered inside, exposed as visualWidth/visualHeight. Size everything to that.
    readonly property real pillW: Math.max(1, widgetHost.item?.visualWidth || widgetHost.item?.width || widgetHost.width)
    readonly property real pillH: Math.max(1, widgetHost.item?.visualHeight || widgetHost.item?.height || widgetHost.height)
    readonly property real fitScale: Math.max(0.1, Math.min(1, (root.width - padding * 2) / pillW, (root.height - padding * 2) / pillH))

    // Pin the visible pill to the edge the widget is anchored to (as saved by the desktop editor),
    // instead of centering it in its box: a box with slack then still lines up with the screen
    // edge and with its neighbours. start = left/top, end = right/bottom, center = centered.
    readonly property var storedPos: SessionData.desktopWidgetInstancePositions?.[instanceId]?.[SettingsData.getScreenDisplayName(screen)] ?? null
    readonly property real bgW: Math.min(root.width, root.pillW * root.fitScale + root.padding * 2)
    readonly property real bgH: Math.min(root.height, root.pillH * root.fitScale + root.padding * 2)
    function edgeShift(anchor, extent, size) {
        const slack = (extent - size) / 2;
        return anchor === "center" ? 0 : anchor === "end" ? slack : -slack;
    }
    readonly property real shiftX: edgeShift(storedPos?.anchorX ?? "start", root.width, bgW)
    readonly property real shiftY: edgeShift(storedPos?.anchorY ?? "start", root.height, bgH)

    // ---- Popup placement / size settings ----
    // A popup box placed with the desktop editor always applies, even when using defaults.
    readonly property string popupPlacement: (pluginData.popupPlacement === "custom" && pluginData.popupCustomW !== undefined) ? "custom" : opt("popupPlacement", "auto")
    readonly property int popupOffsetX: opt("popupOffsetX", 0)
    readonly property int popupOffsetY: opt("popupOffsetY", 0)
    readonly property int popupGap: opt("popupGap", 8)
    readonly property real popupWidthScale: opt("popupWidth", 100) / 100
    readonly property real popupHeightScale: opt("popupHeight", 100) / 100
    // Custom rectangle (set by dragging in the popup editor), relative to the widget's top-left.
    readonly property bool hasCustomRect: pluginData.popupCustomW !== undefined && pluginData.popupCustomH !== undefined
    readonly property bool useCustom: popupPlacement === "custom" && hasCustomRect
    readonly property real customRelX: pluginData.popupRelX ?? 0
    readonly property real customRelY: pluginData.popupRelY ?? 0
    readonly property real customW: pluginData.popupCustomW ?? 0
    readonly property real customH: pluginData.popupCustomH ?? 0

    // Natural size of this widget's popout, remembered for the editor's default box.
    property real lastNaturalW: 0
    property real lastNaturalH: 0

    AxisContext {
        id: axisCtx
        edge: "top"
    }

    QtObject {
        id: fakeHost
        readonly property var screen: root.screen
        readonly property var axis: axisCtx
        readonly property real effectiveBarThickness: root.barCross
        readonly property real widgetThickness: root.cross
        readonly property int notificationCount: NotificationService.notifications.length
        readonly property bool editMode: false
        readonly property bool reveal: true
        readonly property bool isBarVisible: true
        readonly property var hostWindow: null
        readonly property var hyprlandOverviewLoader: null
    }

    SurfaceContext {
        id: ctx
        kind: "bar"
        host: fakeHost
        config: root.desktopConfig

        // Place the popout next to the desktop icon instead of against a bar edge.
        function positionPopout(popout, item, section, visual, width, record) {
            return root.placePopout(popout, item);
        }
    }

    SurfaceWidgetFactory {
        id: factory
        surfaceContext: ctx
    }

    // Screen-local rectangle of the whole widget box.
    function widgetScreenRect() {
        const p = root.mapToItem(null, 0, 0);
        let ox = 0, oy = 0;
        for (let it = root.parent; it; it = it.parent) {
            if (it.geometry && it.geometry.widgetX !== undefined) {
                ox = it.geometry.widgetX;
                oy = it.geometry.widgetY;
                break;
            }
        }
        return {
            x: p.x + ox,
            y: p.y + oy,
            width: root.width,
            height: root.height
        };
    }

    function placePopout(popout, item) {
        if (!popout?.setTriggerPosition || !root.screen)
            return false;
        applySizeOverride(popout);
        const r = widgetScreenRect();
        const P = SettingsData.Position;
        let pos, tx, ty, tw;

        if (useCustom) {
            // Top-anchored with triggerWidth == popup width puts the popup's top-left exactly at (tx, ty).
            pos = P.Top;
            tx = r.x + customRelX;
            ty = r.y + customRelY;
            tw = customW;
        } else {
            const gap = root.popupGap;
            const sw = root.screen.width, sh = root.screen.height;
            const ph = overrideH > 0 ? overrideH : (popout.popupHeight > 0 ? popout.popupHeight : 480);
            const spaceBelow = sh - (r.y + r.height + gap);
            const spaceAbove = r.y - gap;
            let side = root.popupPlacement;
            if (side !== "below" && side !== "above" && side !== "left" && side !== "right") {
                // Auto: below/above if it fits, otherwise beside the icon toward the screen centre.
                if (ph <= spaceBelow && (spaceBelow >= spaceAbove || ph > spaceAbove))
                    side = "below";
                else if (ph <= spaceAbove)
                    side = "above";
                else
                    side = (r.x + r.width / 2 < sw / 2) ? "right" : "left";
            }
            switch (side) {
            case "below":
                pos = P.Top; tx = r.x; ty = r.y + r.height + gap; tw = r.width; break;
            case "above":
                pos = P.Bottom; tx = r.x; ty = r.y - gap; tw = r.width; break;
            case "right":
                pos = P.Left; tx = r.x + r.width + gap; ty = r.y + r.height / 2; tw = r.height; break;
            default:
                pos = P.Right; tx = r.x - gap; ty = r.y + r.height / 2; tw = r.height; break;
            }
            tx += root.popupOffsetX;
            ty += root.popupOffsetY;
        }
        if (popout.setBarContext)
            popout.setBarContext(pos, 0);
        popout.setTriggerPosition(tx, ty, tw, "center", root.screen, pos, 0, 0, root.desktopConfig, item);
        return true;
    }

    // ---- Size override ----
    // Popouts are shared with the bar, so the size override is applied only while this widget's
    // popout is open and the original bindings are restored on close (Binding.RestoreBindingOrValue).
    // trackedPopout = the shared popout while it is open from this desktop widget.
    property var trackedPopout: null
    property real overrideW: 0
    property real overrideH: 0

    function applySizeOverride(popout) {
        if (trackedPopout === popout)
            return;
        trackedPopout = null;
        overrideW = 0;
        overrideH = 0;
        const natW = popout.popupWidth, natH = popout.popupHeight;
        if (natW > 0 && natH > 0) {
            lastNaturalW = natW;
            lastNaturalH = natH;
        }
        if (useCustom) {
            overrideW = customW;
            overrideH = customH;
        } else {
            if (popupWidthScale !== 1 && natW > 0)
                overrideW = Math.round(natW * popupWidthScale);
            if (popupHeightScale !== 1 && natH > 0)
                overrideH = Math.round(natH * popupHeightScale);
        }
        trackedPopout = popout;
    }

    function releaseSizeOverride() {
        trackedPopout = null;
        overrideW = 0;
        overrideH = 0;
    }

    Binding {
        target: root.trackedPopout
        when: root.trackedPopout !== null && root.overrideW > 0
        property: "popupWidth"
        value: root.overrideW
        restoreMode: Binding.RestoreBindingOrValue
    }

    Binding {
        target: root.trackedPopout
        when: root.trackedPopout !== null && root.overrideH > 0
        property: "popupHeight"
        value: root.overrideH
        restoreMode: Binding.RestoreBindingOrValue
    }

    // A popout normally lays a full-screen click-to-dismiss layer over everything except the bar.
    // That layer covers this desktop widget, so the popout thinks the pointer left and closes,
    // the widget is hovered again, it reopens... Disable that layer while hover-opened from here.
    Binding {
        target: root.trackedPopout
        // Stay off while the popout is closing too (closing clears hoverDismissEnabled; restoring the
        // layer mid-animation covered the next widget and made its popout close/reopen). Only a
        // click-pin of a still-open popout turns it back on; trackedPopout is cleared on popoutClosed.
        when: root.trackedPopout !== null && (root.trackedPopout.hoverDismissEnabled !== false || !root.trackedPopout.shouldBeVisible)
        property: "backgroundInteractive"
        value: false
        restoreMode: Binding.RestoreBindingOrValue
    }

    // Don't let the popout's own hover-dismiss fire while the pointer is on this widget
    // (the bar gets the same treatment via PopoutManager.cursorOverBar).
    Binding {
        target: root.trackedPopout
        when: root.trackedPopout !== null && hover.hovered
        property: "hoverDismissSuspended"
        value: true
        restoreMode: Binding.RestoreBindingOrValue
    }

    Connections {
        target: root.trackedPopout
        function onPopoutClosed() {
            root.releaseSizeOverride();
        }
    }

    Connections {
        target: PopoutManager
        function onPopoutChanged() {
            // Another trigger (e.g. the bar) took over this popout: give it its normal size back.
            const p = root.trackedPopout;
            if (!p || !root.screen)
                return;
            const name = p.screen?.name ?? root.screen.name;
            const trig = PopoutManager.currentPopoutTriggers?.[name];
            // Only when this same popout is now shown for a different trigger. (When a different
            // popout becomes active ours closes and popoutClosed releases; releasing here instead
            // fired mid-handoff — closing the previous popout emits popoutChanged before ours is
            // registered — and re-enabled the full-screen layer on the popout being opened.)
            if (PopoutManager.currentPopoutsByScreen?.[name] === p && root.openedTrigger !== undefined && trig !== root.openedTrigger)
                root.releaseSizeOverride();
        }
    }

    Component.onDestruction: releaseSizeOverride()


    // ---- Hover to open ----
    // Copy of DBarHoverController._hoverSpecs (DMS 2.1.2).
    readonly property var hoverSpecs: ({
            launcherButton: { loader: "appDrawerLoader", triggerSource: "appDrawer" },
            clipboard: { loader: "clipboardHistoryPopoutLoader", triggerSource: "clipboard", prepare: popout => popout.activeTab = "recents" },
            clock: { loader: "dankDashPopoutLoader", dashTab: "overview" },
            music: { loader: "dankDashPopoutLoader", dashTab: "media" },
            weather: { loader: "dankDashPopoutLoader", dashTab: "weather" },
            cpuUsage: { loader: "processListPopoutLoader", triggerSource: "cpu" },
            memUsage: { loader: "processListPopoutLoader", triggerSource: "memory" },
            cpuTemp: { loader: "processListPopoutLoader", triggerSource: "cpu_temp" },
            gpuTemp: { loader: "processListPopoutLoader", triggerSource: "gpu_temp" },
            notificationButton: { loader: "notificationCenterLoader", triggerSource: "notifications", setTriggerScreen: true },
            battery: { loader: "batteryPopoutLoader", triggerSource: "battery" },
            layout: { loader: "layoutPopoutLoader", triggerSource: "layout" },
            vpn: { loader: "vpnPopoutLoader", triggerSource: "vpn" },
            powerMenuButton: { loader: "powerMenuPopoutLoader", triggerSource: "powerMenu" },
            colorPicker: { loader: "colorPickerPopoutLoader", triggerSource: "colorPicker" },
            controlCenterButton: { loader: "controlCenterLoader", triggerSource: "controlCenter", setTriggerScreen: true },
            systemUpdate: { loader: "systemUpdateLoader", triggerSource: "systemUpdate" }
        })

    property var openedTrigger: undefined

    function openHover() {
        const item = widgetHost.item;
        if (!item || !root.screen || popupEditor.active)
            return;
        if (typeof item.triggerHoverPopout === "function") {
            item.triggerHoverPopout(widgetId);
            openedTrigger = undefined;
            return;
        }
        const spec = hoverSpecs[widgetId];
        if (!spec)
            return;
        const trigger = spec.dashTab ? ctx.configId + "-center-" + spec.dashTab : spec.triggerSource;
        const request = {
            widgetItem: item,
            section: "center",
            mode: "hover",
            loader: PopoutService[spec.loader],
            triggerSource: trigger
        };
        if (spec.dashTab) {
            request.prepare = popout => popout.requestTab(spec.dashTab);
            request.setTriggerScreen = true;
        }
        if (spec.prepare)
            request.prepare = spec.prepare;
        if (spec.setTriggerScreen)
            request.setTriggerScreen = true;
        openedTrigger = trigger;
        factory.openWidgetPopout(request);
        if (widgetId === "controlCenterButton" && NetworkService.wifiEnabled)
            NetworkService.scanWifi();
    }

    property real cursorAtOpenX: 0
    property real cursorAtOpenY: 0

    function ourPopoutOpen() {
        if (!root.screen || openedTrigger === undefined)
            return null;
        const popout = PopoutManager.getActivePopout(root.screen);
        if (!popout || PopoutManager.currentPopoutTriggers?.[root.screen.name] !== openedTrigger)
            return null;
        return popout;
    }

    function maybeClose() {
        if (hover.hovered)
            return;
        const popout = ourPopoutOpen();
        if (!popout)
            return;
        if (popout.hoverDismissEnabled === false)
            return; // pinned by a click
        // If the pointer made it into the popout, its own hover-dismiss takes over.
        const cx = PopoutManager.hoverCursorGlobalX, cy = PopoutManager.hoverCursorGlobalY;
        const moved = cx !== cursorAtOpenX || cy !== cursorAtOpenY;
        if (moved && popout.containsGlobalPoint && popout.containsGlobalPoint(cx, cy))
            return;
        PopoutManager.dismissHoverPopoutForScreen(root.screen);
        openedTrigger = undefined;
    }

    Timer {
        id: openTimer
        interval: Math.max(0, root.hoverDelay)
        onTriggered: {
            if (!hover.hovered)
                return;
            root.cursorAtOpenX = PopoutManager.hoverCursorGlobalX;
            root.cursorAtOpenY = PopoutManager.hoverCursorGlobalY;
            root.openHover();
        }
    }

    Timer {
        id: closeTimer
        interval: 450
        onTriggered: root.maybeClose()
    }

    // ---- Popup editor (middle-click, or the "Edit popup on desktop" setting) ----
    function startPopupEditor() {
        if (!root.screen || popupEditor.active)
            return;
        openTimer.stop();
        if (ourPopoutOpen())
            PopoutManager.dismissHoverPopoutForScreen(root.screen);
        const r = widgetScreenRect();
        let w, h, x, y;
        if (hasCustomRect) {
            w = customW; h = customH;
            x = r.x + customRelX; y = r.y + customRelY;
        } else {
            const spec = hoverSpecs[widgetId];
            const loaded = spec ? PopoutService[spec.loader]?.item : null;
            w = lastNaturalW > 0 ? lastNaturalW : (loaded?.popupWidth > 0 ? loaded.popupWidth : 420);
            h = lastNaturalH > 0 ? lastNaturalH : (loaded?.popupHeight > 0 ? loaded.popupHeight : 420);
            w = Math.round(w * popupWidthScale);
            h = Math.round(h * popupHeightScale);
            x = r.x + r.width / 2 - w / 2;
            y = r.y + r.height + popupGap;
            if (y + h > root.screen.height)
                y = r.y - popupGap - h;
        }
        popupEditor.widgetRect = r;
        popupEditor.initRect = Qt.rect(x, y, w, h);
        popupEditor.active = true;
    }

    function finishPopupEditor(save, reset) {
        const g = popupEditor.item?.ghostRect;
        const r = popupEditor.widgetRect;
        const updates = { editPopupLayout: false };
        if (reset) {
            updates.popupPlacement = "auto";
            updates.popupRelX = undefined;
            updates.popupRelY = undefined;
            updates.popupCustomW = undefined;
            updates.popupCustomH = undefined;
        } else if (save && g && r) {
            updates.popupPlacement = "custom";
            updates.popupRelX = Math.round(g.x - r.x);
            updates.popupRelY = Math.round(g.y - r.y);
            updates.popupCustomW = Math.round(g.width);
            updates.popupCustomH = Math.round(g.height);
        }
        popupEditor.active = false;
        if (root.instanceId)
            SettingsData.updateDesktopWidgetInstanceConfig(root.instanceId, updates);
    }

    readonly property bool editRequested: pluginData.editPopupLayout === true
    onEditRequestedChanged: if (editRequested) Qt.callLater(startPopupEditor)
    Component.onCompleted: if (editRequested) Qt.callLater(startPopupEditor)

    Loader {
        id: popupEditor
        active: false
        property var widgetRect: null
        property rect initRect: Qt.rect(0, 0, 400, 400)

        sourceComponent: PanelWindow {
            id: editorWin
            property alias ghostRect: ghost
            screen: root.screen
            color: "transparent"
            WlrLayershell.namespace: "dms:desktop-bar-widget-popup-editor"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors {
                left: true
                right: true
                top: true
                bottom: true
            }

            FocusScope {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.finishPopupEditor(false, false)
                Keys.onReturnPressed: root.finishPopupEditor(true, false)
                Keys.onEnterPressed: root.finishPopupEditor(true, false)

                Rectangle {
                    anchors.fill: parent
                    color: "black"
                    opacity: 0.45
                }

                // The widget itself, for reference.
                Rectangle {
                    x: popupEditor.widgetRect?.x ?? 0
                    y: popupEditor.widgetRect?.y ?? 0
                    width: popupEditor.widgetRect?.width ?? 0
                    height: popupEditor.widgetRect?.height ?? 0
                    radius: Theme.cornerRadius
                    color: "transparent"
                    border.color: Theme.secondary
                    border.width: 2
                }

                Rectangle {
                    id: ghost
                    readonly property real minW: 160
                    readonly property real minH: 120
                    x: popupEditor.initRect.x
                    y: popupEditor.initRect.y
                    width: popupEditor.initRect.width
                    height: popupEditor.initRect.height
                    radius: Theme.cornerRadius
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                    border.color: Theme.primary
                    border.width: 2

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        drag.target: ghost
                        drag.minimumX: 0
                        drag.minimumY: 0
                        drag.maximumX: editorWin.width - ghost.width
                        drag.maximumY: editorWin.height - ghost.height
                        drag.threshold: 0
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Popup: " + root.widgetId
                            color: "white"
                            font.pixelSize: 16
                            font.bold: true
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Math.round(ghost.width) + " × " + Math.round(ghost.height)
                            color: "white"
                            font.pixelSize: 13
                        }
                    }

                    // Corner resize handles: [xSign, ySign] — which edges each corner moves.
                    Repeater {
                        model: [[-1, -1], [1, -1], [-1, 1], [1, 1]]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property int sx: modelData[0]
                            readonly property int sy: modelData[1]
                            width: 18
                            height: 18
                            radius: 9
                            color: Theme.primary
                            border.color: "white"
                            border.width: 2
                            x: sx < 0 ? -width / 2 : ghost.width - width / 2
                            y: sy < 0 ? -height / 2 : ghost.height - height / 2

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6
                                cursorShape: (parent.sx * parent.sy > 0) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                                property real startX
                                property real startY
                                property rect startRect
                                onPressed: mouse => {
                                    const p = mapToItem(editorWin.contentItem, mouse.x, mouse.y);
                                    startX = p.x;
                                    startY = p.y;
                                    startRect = Qt.rect(ghost.x, ghost.y, ghost.width, ghost.height);
                                }
                                onPositionChanged: mouse => {
                                    if (!pressed)
                                        return;
                                    const p = mapToItem(editorWin.contentItem, mouse.x, mouse.y);
                                    const dx = p.x - startX, dy = p.y - startY;
                                    const s = startRect;
                                    if (parent.sx > 0) {
                                        ghost.width = Math.max(ghost.minW, Math.min(editorWin.width - s.x, s.width + dx));
                                    } else {
                                        const nx = Math.max(0, Math.min(s.x + s.width - ghost.minW, s.x + dx));
                                        ghost.width = s.width + (s.x - nx);
                                        ghost.x = nx;
                                    }
                                    if (parent.sy > 0) {
                                        ghost.height = Math.max(ghost.minH, Math.min(editorWin.height - s.y, s.height + dy));
                                    } else {
                                        const ny = Math.max(0, Math.min(s.y + s.height - ghost.minH, s.y + dy));
                                        ghost.height = s.height + (s.y - ny);
                                        ghost.y = ny;
                                    }
                                }
                            }
                        }
                    }
                }

                // Toolbar
                Rectangle {
                    id: toolbar
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 40
                    width: barRow.implicitWidth + 24
                    height: barRow.implicitHeight + 16
                    radius: height / 2
                    color: Theme.surfaceContainer

                    Row {
                        id: barRow
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Drag to move · drag corners to resize · Enter save · Esc cancel"
                            color: Theme.surfaceText
                            font.pixelSize: 13
                        }

                        Repeater {
                            model: [
                                { label: "Reset to auto", action: "reset" },
                                { label: "Cancel", action: "cancel" },
                                { label: "Save", action: "save" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: lbl.implicitWidth + 24
                                height: lbl.implicitHeight + 12
                                radius: height / 2
                                color: modelData.action === "save" ? Theme.primary : (btnMouse.containsMouse ? Theme.surfaceContainerHigh : "transparent")
                                border.color: Theme.outline
                                border.width: modelData.action === "save" ? 0 : 1
                                Text {
                                    id: lbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: modelData.action === "save" ? Theme.primaryText : Theme.surfaceText
                                    font.pixelSize: 13
                                    font.bold: modelData.action === "save"
                                }
                                MouseArea {
                                    id: btnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.action === "save")
                                            root.finishPopupEditor(true, false);
                                        else if (modelData.action === "reset")
                                            root.finishPopupEditor(false, true);
                                        else
                                            root.finishPopupEditor(false, false);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Save-as-default / reset actions (toggles in the widget's settings) ----
    function saveAsDefaults() {
        const out = { _comment: (defaults && defaults._comment) || "Defaults for every Desktop Bar Widget." };
        for (const k of defaultableKeys) {
            // This widget's own value if it has one, otherwise the current default.
            const own = pluginData ? pluginData[k] : undefined;
            let v = (own !== undefined && own !== null) ? own : (defaults ? defaults[k] : null);
            if (v === undefined)
                v = null;
            if (k === "popupPlacement" && v === "custom")
                v = "auto"; // custom popup boxes are per widget
            out[k] = v;
        }
        defaultsFile.setText(JSON.stringify(out, null, 2) + "\n");
        if (root.instanceId)
            SettingsData.updateDesktopWidgetInstanceConfig(root.instanceId, { saveAsDefaults: false });
    }

    function resetToDefaults() {
        const updates = { resetToDefaults: false };
        for (const k of defaultableKeys) {
            if (k === "popupPlacement" && pluginData.popupPlacement === "custom")
                continue; // keep a custom popup box; use the editor's "Reset to auto" for that
            updates[k] = undefined;
        }
        if (root.instanceId)
            SettingsData.updateDesktopWidgetInstanceConfig(root.instanceId, updates);
    }

    readonly property bool saveRequested: pluginData.saveAsDefaults === true
    readonly property bool resetRequested: pluginData.resetToDefaults === true
    onSaveRequestedChanged: if (saveRequested) Qt.callLater(saveAsDefaults)
    onResetRequestedChanged: if (resetRequested) Qt.callLater(resetToDefaults)

    // ---- Visuals ----
    // Background, drawn tightly around the (scaled) pill. Bar style = bar pill color; custom = own color.
    Item {
        id: customBgItem
        visible: root.bgStyle !== "none"
        anchors.centerIn: parent
        transform: Translate { x: root.shiftX; y: root.shiftY }
        width: root.bgW
        height: root.bgH
        // -1 = same rounding as the bar's pills; otherwise px, capped at half the shorter side.
        readonly property real themeR: BarMetrics.pillRadius(root.cross, BarMetrics.widgetStyle(root.desktopConfig)) * root.fitScale
        readonly property real r: Math.min(root.cornerRadiusSetting < 0 ? themeR : root.cornerRadiusSetting, height / 2, width / 2)

        Rectangle {
            anchors.fill: parent
            radius: customBgItem.r
            color: root.customBg ? root.bgColor : BarMetrics.widgetFill(root.desktopConfig)
            opacity: root.customBg ? root.pillOpacity : 1 // bar color already carries the opacity
        }
        // Hover highlight (the pill's own one is disabled along with its background).
        Rectangle {
            anchors.fill: parent
            radius: customBgItem.r
            color: Theme.surfaceText
            opacity: hover.hovered ? 0.08 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: 120
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            visible: root.borderWidth > 0
            radius: customBgItem.r
            color: "transparent"
            border.width: root.borderWidth
            border.color: root.borderColor
            opacity: root.borderOpacity
        }
    }

    Item {
        id: hostArea
        anchors.fill: parent
        opacity: root.widgetOpacity

        HoverHandler {
            id: hover
            enabled: root.hoverOpen
            onHoveredChanged: {
                if (hovered) {
                    closeTimer.stop();
                    openTimer.restart();
                } else {
                    openTimer.stop();
                    closeTimer.restart();
                }
            }
        }

        TapHandler {
            acceptedButtons: Qt.MiddleButton
            onTapped: root.startPopupEditor()
        }

        SurfaceWidgetHost {
            id: widgetHost
            anchors.centerIn: parent
            transform: Translate { x: root.shiftX; y: root.shiftY }
            scale: root.fitScale
            widgetId: root.widgetId
            widgetData: ({
                    id: root.widgetId,
                    enabled: true
                })
            instanceId: "desktop-" + (root.instanceId || root.widgetId)
            components: factory.componentMap
            surfaceContext: ctx
            axis: axisCtx
            section: "center"
            parentScreen: root.screen
            widgetThickness: root.cross
            barThickness: root.barCross
            barSpacing: 0
            barConfig: root.desktopConfig
            isInColumn: false
            isFirst: true
            isLast: true

            // Keep desktop copies out of BarWidgetService: its liveness check rejects
            // widgets whose bar isn't a real layout instance, which would block popouts.
            function registerWidgetIfEligible() {
                unregisterWidget();
            }
        }
    }
}
