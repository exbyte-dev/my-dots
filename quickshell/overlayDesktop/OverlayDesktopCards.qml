pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

// [rice-recovery] Cards on the desktop: now playing (+ synced lyrics, heard today) and a GitHub dev card.
// Drawn inside ii's wallpaper window (Background.qml imports this folder and creates it; patched by
// apply-desktop.sh), so they sit on the wallpaper like ii's clock: under your windows, hidden on the
// lock screen. A separate layer can't work here: ii's wallpaper shares the "bottom" layer and covers it.
// Drag a card to move it. Settings: OverlaySettings.options.desktopCards (Settings > Extras > Desktop cards).
// Source of truth: ~/.local/share/ii-overlay/quickshell/overlayDesktop/ (all files in that folder)
Item {
    id: root
    anchors.fill: parent
    readonly property var opts: OverlaySettings.options.desktopCards
    readonly property var screen: root.QsWindow.window?.screen ?? null

    NowPlayingCard {
        id: nowPlaying
        shown: (root.opts?.nowPlaying ?? false) && hasContent
        defaultX: 32
        defaultY: root.height * 0.76 - height - 24 // above the visualizer
        savedX: root.opts?.nowPlayingX ?? -1
        savedY: root.opts?.nowPlayingY ?? -1
        onMoved: (fx, fy) => {
            OverlaySettings.options.desktopCards.nowPlayingX = fx;
            OverlaySettings.options.desktopCards.nowPlayingY = fy;
        }
    }

    DevCard {
        id: devCard
        shown: root.opts?.dev ?? false // shows "Loading…" or the error until data arrives
        defaultX: root.width - width - 32
        defaultY: Appearance.sizes.barHeight + 40
        savedX: root.opts?.devX ?? -1
        savedY: root.opts?.devY ?? -1
        onMoved: (fx, fy) => {
            OverlaySettings.options.desktopCards.devX = fx;
            OverlaySettings.options.desktopCards.devY = fy;
        }
    }

    function cardInfo(card) {
        return { shown: card.shown, visible: card.visible, opacity: card.opacity,
                 x: Math.round(card.x), y: Math.round(card.y), w: Math.round(card.width), h: Math.round(card.height) };
    }

    // qs -c ii ipc call desktopCards geometry | snapshot  (debugging without uncovering the desktop)
    IpcHandler {
        target: "desktopCards"
        enabled: root.screen === null || root.screen === Quickshell.screens[0]

        function geometry(): string {
            return JSON.stringify({ area: [root.width, root.height, root.visible], nowPlaying: root.cardInfo(nowPlaying), dev: root.cardInfo(devCard) });
        }
        function snapshot(): string {
            const dir = Quickshell.env("XDG_RUNTIME_DIR") || "/tmp";
            for (const [name, card] of [["now-playing", nowPlaying], ["dev", devCard]]) {
                if (card.visible && card.width > 0) card.grabToImage(result => result.saveToFile(`${dir}/overlay-card-${name}.png`));
            }
            return `${dir}/overlay-card-*.png`;
        }
    }
}
