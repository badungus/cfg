import QtQuick
import Quickshell.Io
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "desktopBarWidget"

    // Shown defaults come from defaults.json, so untouched settings follow that file.
    property var defs: ({})
    FileView {
        path: Qt.resolvedUrl("defaults.json").toString().replace(/^file:\/\//, "")
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                root.defs = JSON.parse(text()) || {};
            } catch (e) {
                root.defs = {};
            }
        }
    }
    function def(key, fallback) {
        const v = defs ? defs[key] : undefined;
        return (v === undefined || v === null) ? fallback : v;
    }

    readonly property var colorOptions: [
        { label: "Theme (bar widget color)", value: "theme" },
        { label: "Surface", value: "surface" },
        { label: "Surface (high)", value: "surfaceHigh" },
        { label: "Primary", value: "primary" },
        { label: "Secondary", value: "secondary" },
        { label: "Outline", value: "outline" },
        { label: "Custom", value: "custom" }
    ]

    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
        text: "Defaults for all desktop bar widgets live in plugins/desktopBarWidget/defaults.json. Turn off \"Use defaults\" to give this widget its own settings."
    }

    // ---------- Widget ----------
    SelectionSetting {
        settingKey: "widgetId"
        label: "Bar widget"
        description: "Which DankBar widget this desktop icon shows"
        defaultValue: "clock"
        options: [
            { label: "Clock", value: "clock" },
            { label: "Media", value: "music" },
            { label: "Weather", value: "weather" },
            { label: "Battery", value: "battery" },
            { label: "Notifications", value: "notificationButton" },
            { label: "Control Center", value: "controlCenterButton" },
            { label: "Clipboard", value: "clipboard" },
            { label: "Launcher", value: "launcherButton" },
            { label: "Workspaces", value: "workspaceSwitcher" },
            { label: "Focused Window", value: "focusedWindow" },
            { label: "Running Apps", value: "runningApps" },
            { label: "Apps Dock", value: "appsDock" },
            { label: "System Tray", value: "systemTray" },
            { label: "Privacy Indicator", value: "privacyIndicator" },
            { label: "CPU Usage", value: "cpuUsage" },
            { label: "Memory Usage", value: "memUsage" },
            { label: "Disk Usage", value: "diskUsage" },
            { label: "CPU Temperature", value: "cpuTemp" },
            { label: "GPU Temperature", value: "gpuTemp" },
            { label: "Network Speed", value: "network_speed_monitor" },
            { label: "VPN", value: "vpn" },
            { label: "Keyboard Layout", value: "keyboard_layout_name" },
            { label: "Caps Lock", value: "capsLockIndicator" },
            { label: "Idle Inhibitor", value: "idleInhibitor" },
            { label: "Notepad", value: "notepadButton" },
            { label: "Color Picker", value: "colorPicker" },
            { label: "System Update", value: "systemUpdate" },
            { label: "Power Menu", value: "powerMenuButton" }
        ]
    }

    ToggleSetting {
        id: useDefaultsToggle
        settingKey: "useDefaults"
        label: "Use defaults"
        description: "On: this widget uses defaults.json (look, hover and popup settings). Off: use the settings below for this widget only"
        defaultValue: true
    }

    // Per-widget settings: only shown (and only used) when "Use defaults" is off.
    Column {
        id: customSection
        width: parent.width
        spacing: Theme.spacingM
        visible: !useDefaultsToggle.value

    ToggleSetting {
        settingKey: "hoverOpen"
        label: "Open on hover"
        description: "Show the widget's full popout while hovering"
        defaultValue: root.def("hoverOpen", true)
    }

    SliderSetting {
        settingKey: "hoverDelay"
        label: "Hover delay (ms)"
        defaultValue: root.def("hoverDelay", 150)
        minimum: 0
        maximum: 1000
    }

    // ---------- Appearance ----------
    SelectionSetting {
        settingKey: "backgroundStyle"
        label: "Background style"
        description: "Bar pill = bar color. Custom = your own color and padding. None = icons only. Radius and border work in both"
        defaultValue: root.def("backgroundStyle", "bar")
        options: [
            { label: "Bar pill", value: "bar" },
            { label: "Custom", value: "custom" },
            { label: "None", value: "none" }
        ]
    }

    SliderSetting {
        settingKey: "opacity"
        label: "Background opacity (%)"
        description: "Background only — icons and text stay solid"
        defaultValue: root.def("opacity", 100)
        minimum: 0
        maximum: 100
    }

    SliderSetting {
        settingKey: "iconOpacity"
        label: "Icon opacity (%)"
        description: "Icons and text (popouts are unaffected)"
        defaultValue: root.def("iconOpacity", 100)
        minimum: 10
        maximum: 100
    }

    SliderSetting {
        settingKey: "cornerRadius"
        label: "Corner radius (px)"
        description: "-1 = same rounding as the bar. Large values become fully round"
        defaultValue: root.def("cornerRadius", -1)
        minimum: -1
        maximum: 60
    }

    SliderSetting {
        settingKey: "pillPadding"
        label: "Padding (px, custom style)"
        description: "Space between the icons and the background edge"
        defaultValue: root.def("pillPadding", 6)
        minimum: 0
        maximum: 40
    }

    SelectionSetting {
        settingKey: "backgroundColor"
        label: "Background color (custom style)"
        defaultValue: root.def("backgroundColor", "theme")
        options: root.colorOptions
    }

    StringSetting {
        settingKey: "customColor"
        label: "Custom background color"
        description: "Hex, e.g. #1e1e2e (used when Background color = Custom)"
        placeholder: "#1e1e2e"
        defaultValue: root.def("customColor", "#1e1e2e")
    }

    SliderSetting {
        settingKey: "borderWidth"
        label: "Border width (px)"
        defaultValue: root.def("borderWidth", 0)
        minimum: 0
        maximum: 10
    }

    SelectionSetting {
        settingKey: "borderColor"
        label: "Border color"
        defaultValue: root.def("borderColor", "outline")
        options: root.colorOptions
    }

    StringSetting {
        settingKey: "customBorderColor"
        label: "Custom border color"
        description: "Hex (used when Border color = Custom)"
        placeholder: "#ffffff"
        defaultValue: root.def("customBorderColor", "#ffffff")
    }

    SliderSetting {
        settingKey: "borderOpacity"
        label: "Border opacity (%)"
        defaultValue: root.def("borderOpacity", 100)
        minimum: 0
        maximum: 100
    }

    // ---------- Popup ----------
    SelectionSetting {
        settingKey: "popupPlacement"
        label: "Popup position"
        description: "Where the popup opens relative to the widget"
        defaultValue: root.def("popupPlacement", "auto")
        options: [
            { label: "Auto", value: "auto" },
            { label: "Below", value: "below" },
            { label: "Above", value: "above" },
            { label: "Left", value: "left" },
            { label: "Right", value: "right" },
            { label: "Custom (drag on desktop)", value: "custom" }
        ]
    }

    ToggleSetting {
        settingKey: "editPopupLayout"
        label: "Edit popup on desktop"
        description: "Drag/resize the popup area directly on screen (shortcut: middle-click the widget). Saving switches position to Custom"
        defaultValue: false
    }

    SliderSetting {
        settingKey: "popupGap"
        label: "Popup distance (px)"
        defaultValue: root.def("popupGap", 8)
        minimum: 0
        maximum: 200
    }

    SliderSetting {
        settingKey: "popupOffsetX"
        label: "Popup offset X (px)"
        description: "Shift the popup left (−) or right (+)"
        defaultValue: root.def("popupOffsetX", 0)
        minimum: -800
        maximum: 800
    }

    SliderSetting {
        settingKey: "popupOffsetY"
        label: "Popup offset Y (px)"
        description: "Shift the popup up (−) or down (+)"
        defaultValue: root.def("popupOffsetY", 0)
        minimum: -800
        maximum: 800
    }

    SliderSetting {
        settingKey: "popupWidth"
        label: "Popup width (%)"
        description: "100 = normal size. Content reflows to the new width"
        defaultValue: root.def("popupWidth", 100)
        minimum: 50
        maximum: 200
    }

    SliderSetting {
        settingKey: "popupHeight"
        label: "Popup height (%)"
        description: "100 = normal size. Too small may cut off content"
        defaultValue: root.def("popupHeight", 100)
        minimum: 50
        maximum: 200
    }

    // ---------- Defaults ----------
    ToggleSetting {
        settingKey: "saveAsDefaults"
        label: "Save this widget's look as default"
        description: "Writes this widget's current settings to defaults.json (used by every widget that hasn't overridden them)"
        defaultValue: false
    }

    ToggleSetting {
        settingKey: "resetToDefaults"
        label: "Reset this widget to defaults"
        description: "Clears this widget's own overrides so it follows defaults.json again (a custom popup box is kept)"
        defaultValue: false
    }
    }

    // The popup editor works in both modes (a box placed there always applies).
    ToggleSetting {
        visible: useDefaultsToggle.value
        settingKey: "editPopupLayout"
        label: "Edit popup on desktop"
        description: "Drag/resize this widget's popup directly on screen (shortcut: middle-click the widget)"
        defaultValue: false
    }
}
