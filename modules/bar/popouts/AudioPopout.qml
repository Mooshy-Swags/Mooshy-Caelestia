pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property PopoutState popouts

    // Playback streams shown as per-app volume controls. Recording streams are
    // represented by the microphone section / input device selection below.
    readonly property var appStreams: Audio.streams.filter(s => (s.properties["media.class"] ?? "") !== "Stream/Input/Audio")

    implicitWidth: Tokens.sizes.bar.audioWidth
    implicitHeight: layout.implicitHeight + Tokens.padding.medium * 2

    ButtonGroup {
        id: sinks
    }

    ButtonGroup {
        id: sources
    }

    ColumnLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacing.small

        // ---- Output (master volume) ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.padding.medium
            spacing: Tokens.spacing.small

            MaterialIcon {
                animate: true
                text: Icons.getVolumeIcon(Audio.volume, Audio.muted)
                color: Audio.muted ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3primary
                fill: 1
            }

            StyledText {
                Layout.fillWidth: true
                text: Tr.trCtx("Output", "audio output")
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
            }

            StyledText {
                text: Strings.percentOne(Audio.volume)
                color: Colours.palette.m3outline
                font: Tokens.font.body.small
            }

            IconButton {
                type: IconButton.Text
                isToggle: true
                checked: Audio.muted
                icon: Audio.muted ? "volume_off" : "volume_up"
                font: Tokens.font.icon.small
                padding: Tokens.padding.extraSmall
                activeOnColour: Colours.palette.m3error
                inactiveOnColour: Colours.palette.m3onSurfaceVariant
                onClicked: Audio.setMuted(!Audio.muted)
            }
        }

        VolumeSlider {
            value: Audio.volume
            onMoved: v => Audio.setVolume(v)
            onStep: d => d > 0 ? Audio.incrementVolume() : Audio.decrementVolume()
        }

        // ---- Applications ----
        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: Tr.tr("Applications")
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        StyledText {
            visible: root.appStreams.length === 0
            text: Tr.tr("No apps playing audio")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        Repeater {
            model: ScriptModel {
                values: root.appStreams
            }

            ColumnLayout {
                id: stream

                required property PwNode modelData
                readonly property bool muted: stream.modelData?.audio?.muted ?? false
                readonly property real volume: stream.modelData?.audio?.volume ?? 0

                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        animate: true
                        text: "music_note"
                        color: stream.muted ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3secondary
                        fontStyle: Tokens.font.icon.small
                        fill: 1
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Audio.getStreamName(stream.modelData)
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        text: Strings.percentOne(stream.volume)
                        color: Colours.palette.m3outline
                        font: Tokens.font.body.small
                    }

                    IconButton {
                        type: IconButton.Text
                        isToggle: true
                        checked: stream.muted
                        icon: stream.muted ? "volume_off" : "volume_up"
                        font: Tokens.font.icon.small
                        padding: Tokens.padding.extraSmall
                        activeOnColour: Colours.palette.m3error
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: Audio.setStreamMuted(stream.modelData, !stream.muted)
                    }
                }

                VolumeSlider {
                    value: stream.volume
                    onMoved: v => Audio.setStreamVolume(stream.modelData, v)
                    onStep: d => {
                        const v = Math.max(0, Math.min(GlobalConfig.services.maxVolume, stream.volume + d * GlobalConfig.services.audioIncrement));
                        Audio.setStreamVolume(stream.modelData, v);
                    }
                }
            }
        }

        // ---- Microphone / input ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.small

            MaterialIcon {
                animate: true
                text: Icons.getMicVolumeIcon(Audio.sourceVolume, Audio.sourceMuted)
                color: Audio.sourceMuted ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3primary
                fill: 1
            }

            StyledText {
                Layout.fillWidth: true
                text: Tr.trCtx("Microphone", "audio input")
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
            }

            StyledText {
                text: Strings.percentOne(Audio.sourceVolume)
                color: Colours.palette.m3outline
                font: Tokens.font.body.small
            }

            IconButton {
                type: IconButton.Text
                isToggle: true
                checked: Audio.sourceMuted
                icon: Audio.sourceMuted ? "mic_off" : "mic"
                font: Tokens.font.icon.small
                padding: Tokens.padding.extraSmall
                activeOnColour: Colours.palette.m3error
                inactiveOnColour: Colours.palette.m3onSurfaceVariant
                onClicked: Audio.setSourceMuted(!Audio.sourceMuted)
            }
        }

        VolumeSlider {
            value: Audio.sourceVolume
            onMoved: v => Audio.setSourceVolume(v)
            onStep: d => d > 0 ? Audio.incrementSourceVolume() : Audio.decrementSourceVolume()
        }

        // ---- Output device selection ----
        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: Tr.trCtx("Output device", "audio output device")
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        StyledText {
            visible: Audio.sinks.length === 0
            text: Tr.tr("No output devices")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        Repeater {
            model: Audio.sinks

            StyledRadioButton {
                id: sinkControl

                required property PwNode modelData

                Layout.fillWidth: true
                ButtonGroup.group: sinks
                checked: Audio.sink?.id === sinkControl.modelData.id
                onClicked: Audio.setAudioSink(sinkControl.modelData)
                text: sinkControl.modelData.description || sinkControl.modelData.name
            }
        }

        // ---- Input device selection ----
        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: Tr.trCtx("Input device", "audio input device")
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        StyledText {
            visible: Audio.sources.length === 0
            text: Tr.tr("No input devices")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        Repeater {
            model: Audio.sources

            StyledRadioButton {
                id: sourceControl

                required property PwNode modelData

                Layout.fillWidth: true
                ButtonGroup.group: sources
                checked: Audio.source?.id === sourceControl.modelData.id
                onClicked: Audio.setAudioSource(sourceControl.modelData)
                text: sourceControl.modelData.description || sourceControl.modelData.name
            }
        }

        IconTextButton {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            inactiveColour: Colours.palette.m3primaryContainer
            inactiveOnColour: Colours.palette.m3onPrimaryContainer
            verticalPadding: Tokens.padding.extraSmall
            text: Tr.tr("Open settings")
            icon: "settings"

            onClicked: root.popouts.detachRequested("audio")
        }
    }

    component VolumeSlider: CustomMouseArea {
        id: sliderArea

        property real value
        signal moved(v: real)
        signal step(direction: int)

        Layout.fillWidth: true
        implicitHeight: Tokens.padding.medium * 3

        onWheel: event => {
            if (event.angleDelta.y > 0)
                sliderArea.step(1);
            else if (event.angleDelta.y < 0)
                sliderArea.step(-1);
        }

        StyledSlider {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: parent.implicitHeight

            value: sliderArea.value
            onInteraction: value => sliderArea.moved(value)
        }
    }
}
