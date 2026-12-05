import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// [rice-recovery] Claude Code menu: the bar's top-left button (replaces ii's Gemini sidebar button).
// Click: a menu with "New session", recent sessions (click = resume) and recent project folders
// (click = new session there), plus the Claude desktop app. Sessions open in kitty through zsh, so
// you land in a shell in that folder when Claude exits.
// Data: ~/.local/share/ii-overlay/claude/sessions.py (reads ~/.claude/projects).
// IPC (focused screen's bar): qs -c ii ipc call claudeMenu toggle
// Source of truth: ~/.local/share/ii-overlay/quickshell/ClaudeCodeButton.qml
// (installed next to OverlayBarContent.qml by ~/.local/share/ii-overlay/apply/bar-layout.sh).
RippleButton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.local/share/ii-overlay/claude/sessions.py"
    readonly property color brandColor: "#D97757"

    property bool menuOpen: false
    property real closedAt: 0
    property var sessions: []
    property var projects: []
    property string home: Quickshell.env("HOME")
    property string error: ""
    property bool loaded: false

    implicitWidth: 30
    implicitHeight: 30
    buttonRadius: Appearance.rounding.full
    colBackgroundHover: Appearance.colors.colLayer1Hover
    colRipple: Appearance.colors.colLayer1Active
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    toggled: menuOpen
    downAction: () => root.toggleMenu()

    function toggleMenu() {
        if (menuOpen) closeMenu();
        else if (Date.now() - closedAt > 300) openMenu(); // the click that dismissed it shouldn't reopen it
    }
    function openMenu() {
        menuOpen = true;
        listProc.running = true;
    }
    function closeMenu() {
        if (!menuOpen) return;
        menuOpen = false;
        closedAt = Date.now();
    }

    // Open a terminal in `dir` running `claude <args>`, then an interactive zsh when it exits
    function launch(dir, args) {
        Quickshell.execDetached(["kitty", "-1", "--directory", dir,
            "zsh", "-ic", 'claude "$@"; exec zsh -i', "zsh", ...args]);
        closeMenu();
    }

    function shortPath(p) {
        return p === home ? "~" : p.startsWith(home + "/") ? "~" + p.slice(home.length) : p;
    }
    function ago(t) {
        const s = Math.max(0, Date.now() / 1000 - t);
        if (s < 60) return Translation.tr("now");
        if (s < 3600) return Translation.tr("%1m").arg(Math.floor(s / 60));
        if (s < 86400) return Translation.tr("%1h").arg(Math.floor(s / 3600));
        if (s < 7 * 86400) return Translation.tr("%1d").arg(Math.floor(s / 86400));
        return Qt.formatDate(new Date(t * 1000), "d MMM");
    }

    Process {
        id: listProc
        command: ["python3", "-I", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(this.text.trim().split("\n").pop());
                    if (!r.ok) throw new Error(r.error);
                    root.sessions = r.sessions;
                    root.projects = r.projects;
                    root.home = r.home;
                    root.error = "";
                } catch (e) {
                    root.error = String(e.message || e) || "sessions.py failed";
                }
                root.loaded = true;
            }
        }
    }

    IpcHandler {
        target: "claudeMenu"
        enabled: Hyprland.focusedMonitor?.name === root.QsWindow.window?.screen?.name
        function toggle(): void { root.toggleMenu(); }
        function open(): void { if (!root.menuOpen) root.openMenu(); }
        function close(): void { root.closeMenu(); }
    }

    component ClaudeLogo: Item {
        id: logo
        property color color
        property real size: 18
        implicitWidth: size
        implicitHeight: size
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: logo.color
                strokeWidth: -1
                scale: Qt.size(logo.size / 24, logo.size / 24)
                PathSvg { // the Claude mark, 24x24 (arc flags spelled out for Qt's parser)
                    path: "M4.709 15.955l4.72-2.647.08-.23-.08-.128H9.2l-.79-.048-2.698-.073-2.339-.097-2.266-.122-.571-.121L0 11.784l.055-.352.48-.321.686.06 1.52.103 2.278.158 1.652.097 2.449.255h.389l.055-.157-.134-.098-.103-.097-2.358-1.596-2.552-1.688-1.336-.972-.724-.491-.364-.462-.158-1.008.656-.722.881.06.225.061.893.686 1.908 1.476 2.491 1.833.365.304.145-.103.019-.073-.164-.274-1.355-2.446-1.446-2.49-.644-1.032-.17-.619a2.97 2.97 0 0 1 -.104 -.729L6.283.134 6.696 0l.996.134.42.364.62 1.414 1.002 2.229 1.555 3.03.456.898.243.832.091.255h.158V9.01l.128-1.706.237-2.095.23-2.695.08-.76.376-.91.747-.492.584.28.48.685-.067.444-.286 1.851-.559 2.903-.364 1.942h.212l.243-.242.985-1.306 1.652-2.064.73-.82.85-.904.547-.431h1.033l.76 1.129-.34 1.166-1.064 1.347-.881 1.142-1.264 1.7-.79 1.36.073.11.188-.02 2.856-.606 1.543-.28 1.841-.315.833.388.091.395-.328.807-1.969.486-2.309.462-3.439.813-.042.03.049.061 1.549.146.662.036h1.622l3.02.225.79.522.474.638-.079.485-1.215.62-1.64-.389-3.829-.91-1.312-.329h-.182v.11l1.093 1.068 2.006 1.81 2.509 2.33.127.578-.322.455-.34-.049-2.205-1.657-.851-.747-1.926-1.62h-.128v.17l.444.649 2.345 3.521.122 1.08-.17.353-.608.213-.668-.122-1.374-1.925-1.415-2.167-1.143-1.943-.14.08-.674 7.254-.316.37-.729.28-.607-.461-.322-.747.322-1.476.389-1.924.315-1.53.286-1.9.17-.632-.012-.042-.14.018-1.434 1.967-2.18 2.945-1.726 1.845-.414.164-.717-.37.067-.662.401-.589 2.388-3.036 1.44-1.882.93-1.086-.006-.158h-.055L4.132 18.56l-1.13.146-.487-.456.061-.746.231-.243 1.908-1.312-.006.006z"
                }
            }
        }
    }

    component SectionLabel: StyledText {
        Layout.topMargin: 6
        Layout.leftMargin: 4
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        color: Appearance.colors.colSubtext
    }

    ClaudeLogo {
        anchors.centerIn: parent
        size: 18
        color: root.toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0
    }

    LazyLoader {
        active: root.menuOpen

        component: PopupWindow {
            id: menuWindow
            visible: true
            color: "transparent"

            anchor {
                item: root
                edges: Edges.Bottom | Edges.Left
                gravity: Edges.Bottom | Edges.Right
                adjustment: PopupAdjustment.SlideX
                margins.left: -Appearance.sizes.elevationMargin // card's left edge lines up with the button
                margins.bottom: 4
            }

            implicitWidth: card.implicitWidth + Appearance.sizes.elevationMargin * 2
            implicitHeight: card.implicitHeight + Appearance.sizes.elevationMargin * 2

            HyprlandFocusGrab { // click anywhere else = close
                active: true
                windows: [menuWindow]
                onCleared: root.closeMenu()
            }

            StyledRectangularShadow {
                target: card
            }

            Rectangle {
                id: card
                x: Appearance.sizes.elevationMargin
                y: Appearance.sizes.elevationMargin
                implicitWidth: 340
                implicitHeight: menuColumn.implicitHeight + 12 * 2
                color: Appearance.m3colors.m3surfaceContainer
                radius: Appearance.rounding.normal
                border.width: 1
                border.color: Appearance.colors.colLayer0Border

                opacity: 0
                transform: Translate { id: slide; y: -6 }
                Component.onCompleted: { opacity = 1; slide.y = 0; }
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                FocusScope {
                    anchors.fill: parent
                    focus: true
                    Keys.onEscapePressed: root.closeMenu()

                    ColumnLayout {
                        id: menuColumn
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            margins: 12
                        }
                        spacing: 2

                        RowLayout { // header
                            Layout.fillWidth: true
                            Layout.bottomMargin: 6
                            spacing: 10

                            ClaudeLogo {
                                Layout.leftMargin: 4
                                size: 22
                                color: root.brandColor
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: "Claude Code"
                                font.pixelSize: Appearance.font.pixelSize.larger
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer1
                            }
                            RippleButtonWithIcon {
                                materialIcon: "add"
                                mainText: Translation.tr("New session")
                                onClicked: root.launch(root.home, [])
                            }
                        }

                        SectionLabel {
                            text: Translation.tr("Recent")
                        }

                        StyledText {
                            visible: root.sessions.length === 0
                            Layout.fillWidth: true
                            Layout.margins: 4
                            wrapMode: Text.Wrap
                            text: root.error !== "" ? root.error : root.loaded ? Translation.tr("No sessions yet") : Translation.tr("Loading…")
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }

                        Repeater {
                            model: root.sessions
                            delegate: RippleButton {
                                id: sessionRow
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: sessionContent.implicitHeight + 12
                                buttonRadius: Appearance.rounding.small
                                onClicked: root.launch(modelData.cwd, ["--resume", modelData.id])

                                RowLayout {
                                    id: sessionContent
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                        leftMargin: 8
                                        rightMargin: 8
                                    }
                                    spacing: 10

                                    MaterialSymbol {
                                        text: "history"
                                        iconSize: Appearance.font.pixelSize.larger
                                        color: Appearance.colors.colSubtext
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: sessionRow.modelData.title
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            color: Appearance.colors.colOnLayer1
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: root.shortPath(sessionRow.modelData.cwd)
                                            textFormat: Text.PlainText
                                            elide: Text.ElideMiddle
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtext
                                        }
                                    }
                                    StyledText {
                                        text: root.ago(sessionRow.modelData.mtime)
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }
                        }

                        SectionLabel {
                            visible: root.projects.length > 0
                            text: Translation.tr("New session in")
                        }

                        Flow {
                            visible: root.projects.length > 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 2
                            spacing: 6

                            Repeater {
                                model: root.projects
                                delegate: RippleButtonWithIcon {
                                    required property var modelData
                                    materialIcon: "folder"
                                    mainText: modelData.name.length > 22 ? modelData.name.slice(0, 21) + "…" : modelData.name
                                    colBackground: Appearance.colors.colLayer2
                                    onClicked: root.launch(modelData.cwd, [])
                                    StyledToolTip {
                                        text: root.shortPath(modelData.cwd)
                                    }
                                }
                            }
                        }

                        Rectangle { // divider
                            Layout.fillWidth: true
                            Layout.topMargin: 8
                            Layout.bottomMargin: 4
                            implicitHeight: 1
                            color: Appearance.colors.colOutlineVariant
                        }

                        RowLayout { // footer
                            Layout.fillWidth: true
                            spacing: 6
                            RippleButtonWithIcon {
                                visible: DesktopEntries.byId("com.anthropic.Claude") !== null
                                materialIcon: "chat"
                                mainText: Translation.tr("Claude app")
                                onClicked: {
                                    DesktopEntries.byId("com.anthropic.Claude")?.execute();
                                    root.closeMenu();
                                }
                            }
                            RippleButtonWithIcon {
                                materialIcon: "play_arrow"
                                mainText: Translation.tr("Continue last")
                                onClicked: root.launch(root.home, ["--continue"])
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }
        }
    }
}
