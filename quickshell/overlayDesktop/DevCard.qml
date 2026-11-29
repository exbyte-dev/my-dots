pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// [rice-recovery] Desktop dev card: GitHub contribution heatmap (17 weeks), streak, open PRs,
// review requests and CI on your most recently pushed repos (DevStats.qml, gh CLI).
// Click a row to open it on GitHub; click the header to refresh.
// Source of truth: ~/.local/share/ii-overlay/quickshell/overlayDesktop/DevCard.qml
DesktopCard {
    id: root
    readonly property var d: DevStats.data
    readonly property int cell: 13
    readonly property int gap: 3

    function level(count) {
        if (count <= 0 || !d || d.peak <= 0) return 0;
        return Math.min(4, Math.ceil(4 * count / d.peak));
    }
    function ciIcon(state) {
        if (state === "SUCCESS") return "check_circle";
        if (state === "FAILURE" || state === "ERROR") return "cancel";
        if (state === "PENDING" || state === "EXPECTED") return "pending";
        return "remove";
    }
    function ciColor(state) {
        if (state === "FAILURE" || state === "ERROR") return Appearance.m3colors.m3error;
        if (state === "SUCCESS") return Appearance.colors.colPrimary;
        return Appearance.colors.colSubtext;
    }

    ColumnLayout {
        width: 17 * (root.cell + root.gap)
        spacing: 10

        RippleButton { // header: click to refresh
            Layout.fillWidth: true
            implicitHeight: headerRow.implicitHeight + 6
            buttonRadius: Appearance.rounding.small
            onClicked: DevStats.refresh()
            contentItem: RowLayout {
                id: headerRow
                spacing: 6
                MaterialSymbol {
                    text: DevStats.loading ? "sync" : "code"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.d?.login ?? "GitHub"
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    text: Translation.tr("%1 this year").arg((root.d?.total ?? 0).toLocaleString(Qt.locale(), "f", 0))
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
        }

        StyledText {
            visible: !DevStats.ready
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: DevStats.error ? Translation.tr("Couldn't reach GitHub, retrying: %1").arg(DevStats.error) : Translation.tr("Loading GitHub…")
            font.pixelSize: Appearance.font.pixelSize.small
            color: DevStats.error ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
        }

        // ---- heatmap: columns are weeks, rows are weekdays ----
        Row {
            visible: DevStats.ready
            spacing: root.gap
            Repeater {
                model: root.d?.weeks ?? []
                delegate: Column {
                    id: weekColumn
                    required property var modelData
                    spacing: root.gap
                    Repeater {
                        model: weekColumn.modelData
                        delegate: Rectangle {
                            required property var modelData
                            width: root.cell
                            height: root.cell
                            radius: 3
                            opacity: modelData >= 0 ? 1 : 0 // keep the slot: padding days line weekdays up
                            color: root.level(modelData) === 0 ? ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.88)
                                : ColorUtils.transparentize(Appearance.colors.colPrimary, 1 - [0, 0.3, 0.5, 0.75, 1][root.level(modelData)])
                        }
                    }
                }
            }
        }

        RowLayout {
            visible: DevStats.ready
            spacing: 14
            RowLayout {
                spacing: 4
                MaterialSymbol {
                    text: "local_fire_department"
                    iconSize: Appearance.font.pixelSize.normal
                    color: (root.d?.streak ?? 0) > 0 ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                StyledText {
                    text: Translation.tr("%1-day streak").arg(root.d?.streak ?? 0)
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer0
                }
            }
            StyledText {
                text: Translation.tr("%1 today").arg(root.d?.today ?? 0)
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }

        // ---- pull requests ----
        Repeater {
            model: !DevStats.ready ? [] : [
                { icon: "merge", label: Translation.tr("%1 open PRs").arg(root.d?.authored?.count ?? 0), url: "https://github.com/pulls" },
                { icon: "rate_review", label: Translation.tr("%1 waiting on your review").arg(root.d?.reviews?.count ?? 0), url: "https://github.com/pulls/review-requested" }
            ]
            delegate: RippleButton {
                id: prRow
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: prContent.implicitHeight + 6
                buttonRadius: Appearance.rounding.small
                onClicked: Qt.openUrlExternally(modelData.url)
                contentItem: RowLayout {
                    id: prContent
                    spacing: 6
                    MaterialSymbol {
                        Layout.leftMargin: 4
                        text: prRow.modelData.icon
                        iconSize: Appearance.font.pixelSize.normal
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: prRow.modelData.label
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
        }

        // ---- CI on recently pushed repos ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Repeater {
                model: root.d?.repos ?? []
                delegate: RippleButton {
                    id: repoRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: repoContent.implicitHeight + 6
                    buttonRadius: Appearance.rounding.small
                    onClicked: Qt.openUrlExternally(modelData.ciUrl)
                    contentItem: RowLayout {
                        id: repoContent
                        spacing: 6
                        MaterialSymbol {
                            Layout.leftMargin: 4
                            text: root.ciIcon(repoRow.modelData.ci)
                            fill: 1
                            iconSize: Appearance.font.pixelSize.normal
                            color: root.ciColor(repoRow.modelData.ci)
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: repoRow.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            Layout.rightMargin: 4
                            text: repoRow.modelData.ci === "NONE" ? Translation.tr("no CI") : repoRow.modelData.ci.toLowerCase()
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
        }

        StyledText {
            visible: DevStats.ready && DevStats.error !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: DevStats.error
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.m3colors.m3error
        }
    }
}
