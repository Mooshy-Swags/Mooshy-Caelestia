pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.modules.dashboard as Dashboard

// Standalone media page, separated out of the dashboard tabs and anchored to
// the top-left of the screen. Toggled through `screenState.media` (shortcut
// `caelestia:media`, bar button, `drawers toggle media` IPC); it stays open
// until toggled off. `dodgeOffset` slides it below the dashboard when both
// pages are open and would overlap; the lyrics section collapses first to make room.
Item {
    id: root

    required property ScreenState screenState

    readonly property real pageWidth: Tokens.sizes.dashboard.mediaTabWidth
    readonly property real pageHeight: Tokens.sizes.dashboard.mediaTabHeight
    // Page width with the lyrics section collapsed.
    readonly property real condensedWidth: pageWidth - Tokens.sizes.dashboard.mediaSectionWidth - Tokens.spacing.extraLarge
    readonly property bool shouldBeActive: screenState.media && Config.dashboard.showMedia
    property real offsetScale: shouldBeActive ? 0 : 1
    // Collapse the lyrics section / slide below the dashboard when both are open.
    property bool hideLyrics: false
    property real dodgeOffset: 0

    visible: offsetScale < 1
    // Only apply the dodge while the page is on screen (offsetScale 0 = open): the
    // panel blob is drawn from this item's geometry even while closed, so a non-zero
    // dodge on a closed page would leave a ghost panel in the blob layer.
    anchors.topMargin: (-implicitHeight - 5) * offsetScale + dodgeOffset * (1 - offsetScale)
    implicitHeight: content.implicitHeight || pageHeight
    implicitWidth: content.implicitWidth || pageWidth
    opacity: 1 - offsetScale

    // Clear the persisted open state whenever the page cannot be active (e.g. the
    // media page toggle is disabled in Nexus) so re-enabling starts closed.
    onShouldBeActiveChanged: {
        if (!shouldBeActive && screenState.media)
            screenState.media = false;
    }

    Behavior on offsetScale {
        Anim {}
    }

    Behavior on dodgeOffset {
        Anim {}
    }

    Loader {
        id: content

        anchors.top: parent.top
        anchors.left: parent.left

        active: root.shouldBeActive || root.visible

        sourceComponent: Dashboard.Media {
            screenState: root.screenState
            showLyrics: !root.hideLyrics
        }
    }
}
