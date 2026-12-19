pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.modules.dashboard as Dashboard

// Standalone media page, separated out of the dashboard tabs and anchored to
// the top-left of the screen. Toggled through `screenState.media` (shortcut
// `caelestia:media` / `drawers toggle media` IPC).
Item {
    id: root

    required property ScreenState screenState

    readonly property bool shouldBeActive: screenState.media && Config.dashboard.showMedia
    property real offsetScale: shouldBeActive ? 0 : 1

    visible: offsetScale < 1
    anchors.topMargin: (-implicitHeight - 5) * offsetScale
    implicitHeight: content.implicitHeight
    implicitWidth: content.implicitWidth || Tokens.sizes.dashboard.mediaTabWidth
    opacity: 1 - offsetScale

    Behavior on offsetScale {
        Anim {}
    }

    Loader {
        id: content

        anchors.top: parent.top
        anchors.left: parent.left

        active: root.shouldBeActive || root.visible

        sourceComponent: Dashboard.Media {
            screenState: root.screenState
        }
    }
}
