pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

/**
 * [rice-recovery] (apply/audio.sh) The sidebar's speaker or mic slider with an arrow beside it.
 * The arrow unfolds the devices to switch between and a volume slider for each app.
 * QuickSliders.qml wraps its own QuickSlider in this, so the slider keeps ii's look.
 */
ColumnLayout {
    id: root
    property bool isSink: true
    property bool expanded: false
    default property alias sliderData: sliderHolder.data
    spacing: 0

    readonly property PwNode current: isSink ? Pipewire.defaultAudioSink : Pipewire.defaultAudioSource
    // EasyEffects' own virtual sink/source follow the default device, so picking one would loop
    readonly property list<var> devices: (isSink ? Audio.outputDevices : Audio.inputDevices)
        .filter(node => !(node.name ?? "").startsWith("easyeffects_"))
    // Streams that record the speakers (visualizers) aren't using the mic
    readonly property list<var> apps: (isSink ? Audio.outputAppNodes : Audio.inputAppNodes)
        .filter(node => isSink || (node.properties ?? {})["stream.capture.sink"] !== "true")
    readonly property var genericTools: ["pw-record", "pw-cat", "pw-play", "pw-loopback", "parec", "paplay", "parecord", "pacat", "arecord", "aplay", "sox", "ffmpeg", "gst-launch-1.0"]

    function deviceName(node) {
        const name = node?.description || node?.nickname || node?.name || Translation.tr("Unknown");
        return name.replace(/ Analog (Stereo|Mono|Surround [0-9.]+)$/, "");
    }
    function deviceIcon(node) {
        const name = node?.name ?? "";
        const p = node?.properties ?? {};
        const ff = p["device.form-factor"] ?? "";
        if (ff === "headset" || (name.startsWith("bluez") && !root.isSink)) return "headset_mic";
        if (ff === "headphone" || name.startsWith("bluez")) return "headphones";
        if (ff === "webcam") return "videocam";
        if (ff === "tv" || name.includes("hdmi") || name.includes("HDMI")) return "tv";
        if (!root.isSink) return (p["device.bus"] === "usb" || ff === "microphone") ? "mic_external_on" : "mic";
        return "speaker";
    }
    function appName(node) {
        const p = node?.properties ?? {};
        const app = p["application.name"] ?? "";
        if ((app === "" || root.genericTools.includes(app)) && node?.description) return node.description;
        return app || node?.description || node?.name || Translation.tr("Unknown");
    }
    function appDetail(node) {
        const media = (node?.properties ?? {})["media.name"] ?? "";
        if (media === "" || media === "-" || /^(audio|playback|record|capture)?\s*stream\s*#?\s*\d*$/i.test(media)) return "";
        return media === root.appName(node) ? "" : media;
    }
    function appIcon(node) {
        const p = node?.properties ?? {};
        if (root.genericTools.includes(p["application.name"] ?? "")) return "";
        const guesses = [p["application.icon-name"], p["application.name"], p["application.process.binary"], node?.name];
        for (const guess of guesses) {
            if (!guess) continue;
            const icon = AppSearch.guessIcon(guess);
            if (AppSearch.iconExists(icon)) return icon;
        }
        return "";
    }

    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (!GlobalStates.sidebarRightOpen) root.expanded = false;
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        RowLayout { // the QuickSlider from QuickSliders.qml lands here
            id: sliderHolder
            Layout.fillWidth: true
            spacing: 0
        }

        RippleButton {
            id: expandButton
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 30
            implicitHeight: 30
            buttonRadius: Appearance.rounding.full
            toggled: root.expanded
            colBackground: Appearance.colors.colSecondaryContainer
            colBackgroundHover: Appearance.colors.colSecondaryContainerHover
            colRipple: Appearance.colors.colSecondaryContainerActive
            onClicked: root.expanded = !root.expanded

            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                iconSize: 20
                text: "keyboard_arrow_down"
                rotation: root.expanded ? 180 : 0
                color: root.expanded ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                Behavior on rotation {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }

            StyledToolTip {
                text: `${root.deviceName(root.current)}\n` + (root.isSink ? Translation.tr("Output devices and app volumes") : Translation.tr("Input devices and app volumes"))
            }
        }
    }

    Item { // folds open below the slider
        id: panel
        Layout.fillWidth: true
        implicitHeight: root.expanded ? panelLoader.implicitHeight : 0
        visible: implicitHeight > 0
        clip: true
        Behavior on implicitHeight {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        Loader {
            id: panelLoader
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            active: root.expanded || panel.implicitHeight > 0
            sourceComponent: panelComponent
        }
    }

    Component {
        id: panelComponent

        ColumnLayout {
            spacing: 2

            PwObjectTracker {
                objects: root.devices.concat(root.apps)
            }

            SectionLabel {
                text: root.isSink ? Translation.tr("Output device") : Translation.tr("Input device")
            }

            Repeater {
                model: ScriptModel {
                    values: root.devices
                }
                delegate: RippleButton {
                    id: deviceRow
                    required property var modelData
                    readonly property bool isCurrent: modelData.id === root.current?.id
                    Layout.fillWidth: true
                    implicitHeight: 34
                    buttonRadius: Appearance.rounding.small
                    toggled: isCurrent
                    colBackground: "transparent"
                    colBackgroundToggled: Appearance.colors.colSecondaryContainer
                    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                    colRippleToggled: Appearance.colors.colSecondaryContainerActive
                    onClicked: {
                        if (isCurrent) return;
                        if (root.isSink) Audio.setDefaultSink(modelData);
                        else Audio.setDefaultSource(modelData);
                    }

                    contentItem: RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 8
                            rightMargin: 8
                        }
                        spacing: 8
                        MaterialSymbol {
                            iconSize: 20
                            text: root.deviceIcon(deviceRow.modelData)
                            color: deviceRow.isCurrent ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            text: root.deviceName(deviceRow.modelData)
                            color: deviceRow.isCurrent ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                        MaterialSymbol {
                            visible: deviceRow.isCurrent
                            iconSize: 18
                            text: "check"
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                SectionLabel {
                    Layout.topMargin: 0
                    Layout.fillWidth: true
                    text: Translation.tr("Apps")
                }
                RippleButton {
                    implicitWidth: 26
                    implicitHeight: 26
                    buttonRadius: Appearance.rounding.full
                    onClicked: {
                        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.volumeMixer}`]);
                        GlobalStates.sidebarRightOpen = false;
                    }
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        iconSize: 18
                        text: "tune"
                        color: Appearance.colors.colSubtext
                    }
                    StyledToolTip {
                        text: Translation.tr("Open the full volume mixer")
                    }
                }
            }

            StyledText {
                visible: root.apps.length === 0
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.bottomMargin: 6
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                text: root.isSink ? Translation.tr("Nothing is playing") : Translation.tr("No app is using the mic")
            }

            StyledFlickable {
                id: appsFlick
                visible: root.apps.length > 0
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                implicitHeight: Math.min(appsColumn.implicitHeight, 4 * 48)
                contentHeight: appsColumn.implicitHeight
                interactive: contentHeight > height
                clip: true

                ColumnLayout {
                    id: appsColumn
                    width: appsFlick.width
                    spacing: 2
                    Repeater {
                        model: ScriptModel {
                            values: root.apps
                        }
                        delegate: RowLayout {
                            id: appRow
                            required property var modelData
                            readonly property bool muted: modelData.audio?.muted ?? false
                            readonly property string icon: root.appIcon(modelData)
                            Layout.fillWidth: true
                            spacing: 8

                            MouseArea {
                                id: muteArea
                                Layout.alignment: Qt.AlignVCenter
                                Layout.leftMargin: 4
                                implicitWidth: 26
                                implicitHeight: 26
                                hoverEnabled: true
                                property bool hovered: containsMouse
                                cursorShape: Qt.PointingHandCursor
                                onClicked: appRow.modelData.audio.muted = !appRow.muted

                                Image {
                                    anchors.fill: parent
                                    visible: appRow.icon !== ""
                                    source: appRow.icon !== "" ? Quickshell.iconPath(appRow.icon, "image-missing") : ""
                                    sourceSize: Qt.size(52, 52)
                                    opacity: appRow.muted ? 0.3 : 1
                                    Behavior on opacity {
                                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                                    }
                                }
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    visible: appRow.icon === "" || appRow.muted
                                    iconSize: 22
                                    text: appRow.muted ? (root.isSink ? "volume_off" : "mic_off")
                                        : appRow.modelData.name === "nearby-music" ? "music_note" : (root.isSink ? "graphic_eq" : "mic")
                                    color: Appearance.colors.colOnLayer1
                                }
                                StyledToolTip {
                                    text: appRow.muted ? Translation.tr("Click to unmute") : Translation.tr("Click to mute")
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: -4

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 4
                                    Layout.rightMargin: 4
                                    spacing: 6
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colOnLayer1
                                        text: {
                                            const detail = root.appDetail(appRow.modelData);
                                            return detail ? `${root.appName(appRow.modelData)} • ${detail}` : root.appName(appRow.modelData);
                                        }
                                    }
                                    StyledText {
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colSubtext
                                        text: appRow.muted ? Translation.tr("Muted") : `${Math.round((appRow.modelData.audio?.volume ?? 0) * 100)}%`
                                    }
                                }

                                StyledSlider {
                                    configuration: StyledSlider.Configuration.S
                                    value: appRow.modelData.audio?.volume ?? 0
                                    onMoved: appRow.modelData.audio.volume = value
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component SectionLabel: StyledText {
        Layout.topMargin: 6
        Layout.leftMargin: 4
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
}
