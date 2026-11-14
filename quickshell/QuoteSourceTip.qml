import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets

// [rice-recovery] Tooltip with who said the desktop clock quote.
// Installed into ii's modules/common/ (the clock files already import
// qs.modules.common, so they need no import changes). Put it inside the item
// that shows the quote; it fills that item.
// quote.sh writes ~/.local/state/ii-overlay/quote.json ({shown, character, anime});
// the tooltip only appears when "shown" equals the quote on screen, so a quote
// typed by hand in ii's settings never gets someone else's name.
// Source of truth: ~/.local/share/ii-overlay/quickshell/QuoteSourceTip.qml
Item {
    id: root
    required property string quoteText
    property string label: ""

    anchors.fill: parent

    function readSource() {
        try {
            const q = JSON.parse(sourceFile.text());
            root.label = (q.shown === root.quoteText && q.character)
                ? q.character + (q.anime ? ", " + q.anime : "") : "";
        } catch (e) {
            root.label = "";
        }
    }
    onQuoteTextChanged: readSource()

    FileView {
        id: sourceFile
        path: Quickshell.env("HOME") + "/.local/state/ii-overlay/quote.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readSource()
        onLoadFailed: root.label = ""
    }

    HoverHandler {
        id: hover
        onHoveredChanged: if (hovered) console.log("[rice-recovery] quote hovered; source: " + (root.label || "(none)"))
    }

    StyledToolTip {
        text: root.label
        extraVisibleCondition: hover.hovered && root.label !== ""
    }
}
