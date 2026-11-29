#!/usr/bin/env python3
# [rice-recovery] Register (or unregister) an extra Android-style quick toggle in ii's sidebar:
# a DelegateChoice in AndroidToggleDelegateChooser.qml and the type in AndroidQuickPanel.qml's
# availableToggleTypes (so it shows up in the sidebar's edit mode). Idempotent; also cleans up
# unmarked copies of the same toggle.
#   quick-toggle.py add TYPE COMPONENT [II_DIR]
#   quick-toggle.py remove TYPE [II_DIR]
# Source of truth: ~/.local/share/ii-overlay/lib/quick-toggle.py
import os
import re
import sys

MARK = "// [rice-recovery] toggle"


def main(argv):
    if len(argv) < 3 or argv[1] not in ("add", "remove"):
        sys.exit("usage: quick-toggle.py add TYPE COMPONENT [II_DIR] | remove TYPE [II_DIR]")
    action, typ = argv[1], argv[2]
    comp = argv[3] if action == "add" else None
    ii = argv[4] if action == "add" and len(argv) > 4 else (argv[3] if action == "remove" and len(argv) > 3 else
                                                            os.path.expanduser("~/.config/quickshell/ii"))
    qt = os.path.join(ii, "modules/ii/sidebarRight/quickToggles")
    chooser = os.path.join(qt, "androidStyle/AndroidToggleDelegateChooser.qml")
    panel = os.path.join(qt, "AndroidQuickPanel.qml")

    # --- chooser ---
    text = open(chooser).read()
    block_re = re.compile(r"    DelegateChoice \{ roleValue: \"" + re.escape(typ) + r"\";[^\n]*\n(?:.*\n)*?    \} \}\n\n?")
    text_wo, n_removed = block_re.subn("", text)
    if action == "add":
        block = (f'    DelegateChoice {{ roleValue: "{typ}"; {comp} {{ {MARK}\n'
                 "        required property int index\n"
                 "        required property var modelData\n"
                 "        buttonIndex: root.startingIndex + index\n"
                 "        buttonData: modelData\n"
                 "        editMode: root.editMode\n"
                 "        expandedSize: modelData.size > 1\n"
                 "        baseCellWidth: root.baseCellWidth\n"
                 "        baseCellHeight: root.baseCellHeight\n"
                 "        cellSpacing: root.spacing\n"
                 "        cellSize: modelData.size\n"
                 "    } }\n\n")
        anchor = '    DelegateChoice { roleValue: "network";'
        if text_wo.count(anchor) != 1:
            sys.exit(f"!! {chooser}: expected the network DelegateChoice once. Not patching.")
        text_wo = text_wo.replace(anchor, block + anchor)
    if text_wo != text:
        open(chooser, "w").write(text_wo)

    # --- available types ---
    ptext = open(panel).read()
    m = re.search(r"(readonly property list<string> availableToggleTypes: \[)([^\]]*)(\])", ptext)
    if not m:
        sys.exit(f"!! {panel}: availableToggleTypes not found. Not patching.")
    items = [x.strip() for x in m.group(2).split(",") if x.strip()]
    items = [x for x in items if x != f'"{typ}"']
    if action == "add":
        items.append(f'"{typ}"')
    new = m.group(1) + ", ".join(items) + m.group(3)
    if new != m.group(0):
        open(panel, "w").write(ptext[:m.start()] + new + ptext[m.end():])
    print(f"quick toggle {typ}: {'registered' if action == 'add' else 'removed'}")


if __name__ == "__main__":
    main(sys.argv)
