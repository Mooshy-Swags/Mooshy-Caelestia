pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// Bar button that toggles the standalone media page (the dashboard's former
// Media tab, anchored to the top-left of the screen).
StyledRect {
    id: root

    required property ScreenState screenState

    readonly property bool active: screenState.media
    readonly property color colour: active ? Colours.palette.m3primary : Colours.palette.m3secondary

    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: icon.implicitHeight + Tokens.padding.medium * 2

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.full

    StateLayer {
        onClicked: root.screenState.media = !root.screenState.media
    }

    MaterialIcon {
        id: icon

        anchors.centerIn: parent

        animate: true
        text: "queue_music"
        color: root.colour
        fontStyle: Tokens.font.icon.medium
        fill: root.active ? 1 : 0
    }
}
