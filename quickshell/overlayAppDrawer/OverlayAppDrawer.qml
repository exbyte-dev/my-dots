pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets

// [rice-recovery] App drawer: search, category chips, a "Frequently used" row and a grid of
// every app. Super+Space (hypr/custom/keybinds.lua) runs "qs ipc call appDrawer toggle";
// fuzzel is the fallback when the shell isn't running.
// Launch counts live in ~/.local/state/quickshell/user/app-drawer.json.
// Source of truth: ~/.local/share/ii-overlay/quickshell/overlayAppDrawer/ (apply-app-drawer.sh)
Scope {
    id: root
    property bool open: false

    // Freedesktop categories folded into a few chips. An app can sit in more than one.
    readonly property var groups: [
        { id: "all", name: "All", icon: "apps", cats: [] },
        { id: "internet", name: "Internet", icon: "language", cats: ["Network", "WebBrowser", "Email", "Chat", "InstantMessaging", "P2P", "FileTransfer"] },
        { id: "media", name: "Media", icon: "music_note", cats: ["AudioVideo", "Audio", "Video", "Music", "Player", "Recorder", "Mixer"] },
        { id: "graphics", name: "Graphics", icon: "palette", cats: ["Graphics", "Photography", "2DGraphics", "3DGraphics", "RasterGraphics", "VectorGraphics"] },
        { id: "office", name: "Office", icon: "description", cats: ["Office", "Education", "Science", "WordProcessor", "Spreadsheet", "Presentation", "Viewer"] },
        { id: "development", name: "Development", icon: "code", cats: ["Development", "IDE", "Debugger", "RevisionControl"] },
        { id: "games", name: "Games", icon: "sports_esports", cats: ["Game"] },
        { id: "system", name: "System", icon: "settings", cats: ["System", "Settings", "Monitor", "PackageManager", "TerminalEmulator", "HardwareSettings", "Security"] },
        { id: "utilities", name: "Utilities", icon: "handyman", cats: ["Utility", "Accessories", "FileManager", "Archiving", "Calculator", "TextEditor", "Clock"] },
        { id: "other", name: "Other", icon: "category", cats: [] },
    ]

    function inGroup(entry, groupId) {
        if (groupId === "all") return true;
        const cats = Array.from(entry.categories ?? []);
        if (groupId === "other")
            return !root.groups.some(g => g.cats.some(c => cats.includes(c)));
        const g = root.groups.find(g => g.id === groupId);
        return !!g && g.cats.some(c => cats.includes(c));
    }

    readonly property var sortedApps: Array.from(AppSearch.list)
        .sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }))

    // Fuzzy match on the name first (ii's own search), then apps whose generic name,
    // description or keywords contain the text ("browser" finds Zen).
    function search(query) {
        const q = query.trim();
        if (q === "") return root.sortedApps;
        const byName = AppSearch.fuzzyQuery(q);
        const seen = new Set(byName.map(e => e.id));
        const ql = q.toLowerCase();
        const byText = root.sortedApps.filter(e => !seen.has(e.id)
            && [e.genericName, e.comment, ...Array.from(e.keywords ?? [])]
                .some(s => s && s.toLowerCase().includes(ql)));
        return byName.concat(byText);
    }

    // ---- launch history ----
    FileView {
        id: historyFile
        path: FileUtils.trimFileProtocol(`${Directories.state}/user/app-drawer.json`)
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) writeAdapter();
        }
        JsonAdapter {
            id: history
            property var launches: ({}) // desktop id -> { count, last (ms) }
        }
    }

    // Launch count, halved for every two weeks since the last launch
    function frecency(id) {
        const h = history.launches[id];
        if (!h) return 0;
        const ageDays = (Date.now() - (h.last ?? 0)) / 86400000;
        return (h.count ?? 0) * Math.pow(0.5, ageDays / 14);
    }

    readonly property var frequent: root.sortedApps
        .filter(e => root.frecency(e.id) > 0)
        .sort((a, b) => root.frecency(b.id) - root.frecency(a.id))

    function launch(entry) {
        if (!entry) return;
        const launches = Object.assign({}, history.launches);
        const prev = launches[entry.id] ?? { count: 0, last: 0 };
        launches[entry.id] = { count: prev.count + 1, last: Date.now() };
        history.launches = launches;
        historyFile.writeAdapter();

        if (!entry.runInTerminal)
            entry.execute();
        else
            Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(entry.command.join(' '))}'`]);
        root.open = false;
    }

    Loader {
        id: drawerLoader
        active: root.open

        sourceComponent: PanelWindow {
            id: win
            property string query: ""
            property string group: "all"
            property bool navigated: false // arrow keys used: show which tile Enter opens
            property var hoveredEntry: null
            readonly property bool showCurrent: navigated || query.trim() !== ""
            readonly property var matched: root.search(query)
            readonly property var shown: group === "all" ? matched : matched.filter(e => root.inGroup(e, group))
            readonly property var chips: root.groups
                .map(g => Object.assign({ count: g.id === "all" ? matched.length : matched.filter(e => root.inGroup(e, g.id)).length }, g))
                .filter(g => g.id === "all" || g.count > 0 || g.id === win.group)
            readonly property bool showFrequent: query.trim() === "" && group === "all" && root.frequent.length > 0
            readonly property var infoEntry: hoveredEntry ?? (showCurrent ? shown[grid.currentIndex] : null) ?? null

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:appDrawer"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            mask: Region {
                item: card
            }

            Component.onCompleted: GlobalFocusGrab.addDismissable(win)
            Component.onDestruction: GlobalFocusGrab.removeDismissable(win)
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    root.open = false;
                }
            }

            onQueryChanged: resetSelection()
            onGroupChanged: resetSelection()
            function resetSelection() {
                grid.currentIndex = 0;
                grid.positionViewAtBeginning();
            }

            function cycleGroup(step) {
                const ids = win.chips.map(c => c.id);
                win.group = ids[(ids.indexOf(win.group) + step + ids.length) % ids.length];
            }

            function move(fn) {
                if (!win.navigated) {
                    win.navigated = true; // first press only reveals the selection
                    return;
                }
                win.hoveredEntry = null;
                fn();
            }

            StyledRectangularShadow {
                target: card
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: Math.min(1120, win.width * 0.7)
                height: Math.min(740, win.height * 0.8)
                radius: Appearance.rounding.windowRounding
                color: Appearance.colors.colLayer0
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                opacity: 0
                scale: 0.96

                Component.onCompleted: openAnim.start()
                ParallelAnimation {
                    id: openAnim
                    NumberAnimation {
                        target: card
                        property: "opacity"
                        to: 1
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: card
                        property: "scale"
                        to: 1
                        duration: Appearance.animation.elementMoveEnter.duration
                        easing.type: Appearance.animation.elementMoveEnter.type
                        easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 14

                    // ---- search ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 50
                            radius: Appearance.rounding.full
                            color: Appearance.colors.colLayer1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 8
                                spacing: 12

                                MaterialSymbol {
                                    text: "search"
                                    iconSize: 22
                                    color: Appearance.colors.colPrimary
                                }

                                TextField {
                                    id: searchField
                                    Layout.fillWidth: true
                                    focus: true
                                    background: null
                                    padding: 0
                                    placeholderText: "Search apps"
                                    placeholderTextColor: Appearance.colors.colSubtext
                                    color: Appearance.colors.colOnLayer1
                                    selectedTextColor: Appearance.colors.colOnSecondaryContainer
                                    selectionColor: Appearance.colors.colSecondaryContainer
                                    renderType: Text.NativeRendering
                                    font {
                                        family: Appearance.font.family.main
                                        pixelSize: Appearance.font.pixelSize.normal
                                        variableAxes: Appearance.font.variableAxes.main
                                    }
                                    onTextChanged: win.query = text

                                    Keys.onPressed: event => {
                                        const cols = Math.max(1, Math.floor(grid.width / grid.cellWidth));
                                        const page = cols * Math.max(1, Math.floor(grid.height / grid.cellHeight) - 1);
                                        switch (event.key) {
                                        case Qt.Key_Escape:
                                            if (searchField.text !== "") searchField.text = "";
                                            else root.open = false;
                                            break;
                                        case Qt.Key_Return:
                                        case Qt.Key_Enter:
                                            root.launch(win.shown[grid.currentIndex]);
                                            break;
                                        case Qt.Key_Down: win.move(() => grid.moveCurrentIndexDown()); break;
                                        case Qt.Key_Up: win.move(() => grid.moveCurrentIndexUp()); break;
                                        case Qt.Key_Right: win.move(() => grid.moveCurrentIndexRight()); break;
                                        case Qt.Key_Left: win.move(() => grid.moveCurrentIndexLeft()); break;
                                        case Qt.Key_PageDown: win.move(() => grid.currentIndex = Math.min(grid.count - 1, grid.currentIndex + page)); break;
                                        case Qt.Key_PageUp: win.move(() => grid.currentIndex = Math.max(0, grid.currentIndex - page)); break;
                                        case Qt.Key_Tab: win.cycleGroup(1); break;
                                        case Qt.Key_Backtab: win.cycleGroup(-1); break;
                                        default: return;
                                        }
                                        event.accepted = true;
                                    }
                                }

                                RippleButton {
                                    visible: searchField.text !== ""
                                    implicitWidth: 34
                                    implicitHeight: 34
                                    buttonRadius: Appearance.rounding.full
                                    onClicked: searchField.text = ""
                                    contentItem: MaterialSymbol {
                                        horizontalAlignment: Text.AlignHCenter
                                        text: "close"
                                        iconSize: 20
                                        color: Appearance.colors.colOnLayer1
                                    }
                                }
                            }
                        }

                        StyledText {
                            Layout.rightMargin: 6
                            text: `${win.shown.length} app${win.shown.length === 1 ? "" : "s"}`
                            color: Appearance.colors.colSubtext
                            font.pixelSize: Appearance.font.pixelSize.small
                        }
                    }

                    // ---- category chips (the wheel scrolls them sideways when they don't fit) ----
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 36

                        ListView {
                            id: chipList
                            anchors.fill: parent
                            orientation: ListView.Horizontal
                            spacing: 6
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: win.chips

                            WheelHandler {
                                onWheel: event => {
                                    const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                                    chipList.contentX = Math.max(0, Math.min(chipList.contentWidth - chipList.width, chipList.contentX - delta));
                                }
                            }

                            delegate: RippleButton {
                                id: chip
                                required property var modelData
                                readonly property bool selected: modelData.id === win.group
                                implicitHeight: 36
                                horizontalPadding: 12
                                verticalPadding: 0
                                buttonRadius: Appearance.rounding.full
                                toggled: chip.selected
                                colBackground: Appearance.colors.colLayer1
                                colBackgroundHover: Appearance.colors.colLayer1Hover
                                colRipple: Appearance.colors.colLayer1Active
                                colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                colRippleToggled: Appearance.colors.colSecondaryContainerActive
                                onClicked: win.group = modelData.id

                                contentItem: RowLayout {
                                    spacing: 6
                                    MaterialSymbol {
                                        text: chip.modelData.icon
                                        iconSize: 18
                                        fill: chip.selected ? 1 : 0
                                        color: chip.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        text: chip.modelData.name
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        color: chip.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        text: chip.modelData.count
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: chip.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext
                                        opacity: 0.8
                                    }
                                }
                            }
                        }

                        ScrollEdgeFade {
                            target: chipList
                            vertical: false
                            color: card.color
                        }
                    }

                    // ---- grid ----
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        GridView {
                            id: grid
                            anchors.fill: parent
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            readonly property int columns: Math.max(1, Math.floor(width / 116))
                            cellWidth: Math.floor(width / columns)
                            cellHeight: 116
                            model: win.shown
                            currentIndex: 0
                            highlightFollowsCurrentItem: false
                            keyNavigationEnabled: false
                            ScrollBar.vertical: StyledScrollBar {}

                            header: Column {
                                width: grid.width
                                spacing: 6
                                bottomPadding: 6

                                SectionLabel {
                                    visible: win.showFrequent
                                    text: "Frequently used"
                                }
                                Row {
                                    visible: win.showFrequent
                                    Repeater {
                                        model: root.frequent.slice(0, grid.columns)
                                        delegate: AppDrawerTile {
                                            required property var modelData
                                            entry: modelData
                                            width: grid.cellWidth
                                            height: grid.cellHeight
                                            onClicked: root.launch(modelData)
                                            onHoveredChanged: if (hovered) win.hoveredEntry = modelData
                                        }
                                    }
                                }
                                SectionLabel {
                                    visible: win.shown.length > 0
                                    text: win.query.trim() !== "" ? "Results"
                                        : (win.chips.find(c => c.id === win.group)?.name ?? "All") === "All" ? "All apps"
                                        : win.chips.find(c => c.id === win.group).name
                                }
                            }

                            delegate: AppDrawerTile {
                                required property var modelData
                                required property int index
                                entry: modelData
                                width: grid.cellWidth
                                height: grid.cellHeight
                                current: index === grid.currentIndex && win.showCurrent
                                onClicked: root.launch(modelData)
                                onHoveredChanged: if (hovered) win.hoveredEntry = modelData
                            }

                            onCurrentIndexChanged: if (win.navigated) positionViewAtIndex(currentIndex, GridView.Contain)
                        }

                        ScrollEdgeFade {
                            target: grid
                            vertical: true
                            color: card.color
                        }

                        // nothing matches
                        ColumnLayout {
                            anchors.centerIn: parent
                            visible: win.shown.length === 0
                            spacing: 8
                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: "search_off"
                                iconSize: 44
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: `No apps match “${win.query.trim()}”`
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }

                    // ---- info bar: what the highlighted app is, and the keys ----
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            IconImage {
                                visible: win.infoEntry !== null
                                implicitSize: 22
                                source: Quickshell.iconPath(win.infoEntry?.icon ?? "", "application-x-executable")
                            }
                            StyledText {
                                visible: win.infoEntry !== null
                                text: win.infoEntry?.name ?? ""
                                color: Appearance.colors.colOnLayer1
                                font.pixelSize: Appearance.font.pixelSize.small
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: win.infoEntry ? (win.infoEntry.comment || win.infoEntry.genericName || "") : "Type to search, or pick a category"
                                elide: Text.ElideRight
                                color: Appearance.colors.colSubtext
                                font.pixelSize: Appearance.font.pixelSize.smallie
                            }
                            StyledText {
                                text: "↵ open   ←↑↓→ move   Tab category   Esc close"
                                color: Appearance.colors.colSubtext
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                opacity: 0.8
                            }
                        }
                    }
                }
            }
        }
    }

    component SectionLabel: StyledText {
        leftPadding: 8
        topPadding: 2
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }

    IpcHandler {
        target: "appDrawer"

        function toggle(): void {
            root.open = !root.open;
        }
        function open(): void {
            root.open = true;
        }
        function close(): void {
            root.open = false;
        }
    }

    GlobalShortcut {
        name: "appDrawerToggle"
        description: "Toggles the app drawer"
        onPressed: root.open = !root.open
    }
}
