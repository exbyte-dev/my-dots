#!/usr/bin/env python3
# [rice-recovery] Data balance of the personal Glo line, read off the phone through KDE Connect.
# The router's SIM runs on data shared from the personal line, so *323# on the router only says
# "no data plan". Instead this texts INFO to 312 from the phone's Glo SIM; Glo answers by SMS from
# 312, e.g.
#   "You are on N5000_CVM_30D, expires 28/12/2026 00:41,Your data balance is 23989 MB and browsed for 897 Min."
# Prints exactly one JSON object and always exits 0:
#   glo-phone.py balance [--max-age MIN] [--min-gap MIN] [--force]
#     {"ok": true, "text": <Glo's newest reply>, "at": <its unix time>, "pending": <asked again, no answer yet>,
#      "sent": <an INFO went out on this run>, ...}
#     {"ok": false, "error": ..., "unreachable": true}   (phone not connected and no reply remembered)
# When the phone isn't connected, the last reply seen is returned with "cached": true.
# A new INFO goes out only when the newest reply is older than --max-age (default 180) and the last INFO
# is older than --min-gap (default 20), so the phone's inbox doesn't fill up with these.
# --force (the pill's "Ask Glo now" button) asks right away, unless an INFO went out in the last
# 2 minutes (--min-gap still applies), so a double click doesn't send two.
# Once read, Glo's balance replies are marked read on the phone by pressing "Mark as read" on the
# messaging app's notification (KDE Connect can't touch the SMS store, and Android only lets the
# default SMS app delete texts); if the app has no such button the notification is just dismissed.
# Expiry alerts are left alone so they still get noticed.
# Needs kdeconnectd with the phone paired and reachable, dbus-python and PyGObject (system python3).
# The last reply is remembered in ~/.local/state/ii-overlay/glo-phone.json.
# Source of truth: ~/.local/share/ii-overlay/glo/glo-phone.py
import json
import os
import re
import sys
import time

REQUEST_TO = "312"  # 127 doesn't answer INFO
REQUEST_TEXT = "INFO"
SENDERS = {"312"}  # Glo answers INFO from 312; plan alerts come from 312 too
RELEVANT = re.compile(r"data balance is|has expired|(?:do not|don't) have (?:a|any) data plan", re.I)
PENDING_FOR = 10 * 60  # after this long without an answer, stop calling a request "pending"
BALANCE_REPLY = re.compile(r"data balance is", re.I)  # the answers to INFO, safe to mark read
MARK_READ = "Mark as read"  # Google Messages' notification button (KDE Connect matches it by title)
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                     "ii-overlay", "glo-phone.json")


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


def load_state():
    try:
        with open(STATE) as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def save_state(state):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, STATE)


def cached(state, extra):
    reply = state.get("reply") or {}
    if reply.get("text"):
        return {"ok": True, "cached": True, "text": reply["text"], "at": reply.get("at", 0),
                "pending": False, "requestedAt": state.get("requestedAt", 0), **extra}
    return {"ok": False, **extra}


def phone_messages(bus, dbus, GLib, conv, path):
    """Newest messages of the Glo short-code threads, as plain dicts."""
    msgs = {}
    last = [time.monotonic()]

    def on_msg(m):
        # ConversationMessage: event, body, addresses, date, type, read, threadID, uID, subID, attachments
        rec = {"body": str(m[1]), "addrs": {str(a[0]).strip() for a in m[2]}, "date": int(m[3]),
               "type": int(m[4]), "thread": int(m[6]), "uid": int(m[7]), "sub": int(m[8])}
        msgs[(rec["thread"], rec["uid"])] = rec
        last[0] = time.monotonic()

    def wait_quiet(quiet, longest):
        loop = GLib.MainLoop()
        start = time.monotonic()

        def tick():
            now = time.monotonic()
            if now - last[0] >= quiet or now - start >= longest:
                loop.quit()
                return False
            return True

        last[0] = time.monotonic()
        GLib.timeout_add(250, tick)
        loop.run()

    iface = "org.kde.kdeconnect.device.conversations"
    for sig in ("conversationCreated", "conversationUpdated"):
        bus.add_signal_receiver(on_msg, sig, iface, path=path)

    conv.requestAllConversationThreads()  # the newest message of every thread, fresh from the phone
    wait_quiet(1.5, 10)
    for m in conv.activeConversations():
        on_msg(m)
    threads = {r["thread"] for r in msgs.values() if r["addrs"] & SENDERS}
    for tid in threads:  # a few more per thread, in case a promo landed after the balance reply
        conv.requestConversation(dbus.Int64(tid), dbus.Int32(0), dbus.Int32(15), signature="xii")
    if threads:
        wait_quiet(1.5, 6)
    return [r for r in msgs.values() if r["addrs"] & SENDERS]


def mark_replies_read(bus, dbus, GLib, path):
    """Press "Mark as read" on the phone's notifications for Glo's balance replies; returns how many."""
    npath = path + "/notifications"
    niface = "org.kde.kdeconnect.device.notifications"
    try:
        notes = dbus.Interface(bus.get_object("org.kde.kdeconnect", npath), niface)
        hits = []
        for nid in notes.activeNotifications():
            obj = bus.get_object("org.kde.kdeconnect", f"{npath}/{nid}")
            props = obj.GetAll(niface + ".notification", dbus_interface="org.freedesktop.DBus.Properties")
            if str(props.get("title", "")).strip() in SENDERS and BALANCE_REPLY.search(str(props.get("text", ""))):
                notes.sendAction(props["internalId"], MARK_READ)
                hits.append((str(nid), obj))
        if not hits:
            return 0
        # The app clears the notification once it has marked the text read. One still up after a
        # moment had no such button: dismiss it, so at least it stops sitting on the phone.
        loop = GLib.MainLoop()
        GLib.timeout_add(2500, loop.quit)
        loop.run()
        still = {str(n) for n in notes.activeNotifications()}
        for nid, obj in hits:
            if nid in still:
                obj.dismiss(dbus_interface=niface + ".notification")
        return len(hits)
    except dbus.exceptions.DBusException:  # notifications plugin off on either side: nothing to do
        return 0


def balance(max_age, min_gap):
    state = load_state()
    try:
        import dbus
        from dbus.mainloop.glib import DBusGMainLoop
        from gi.repository import GLib
    except ImportError as e:
        return cached(state, {"error": f"dbus-python / PyGObject missing: {e}"})

    DBusGMainLoop(set_as_default=True)
    try:
        bus = dbus.SessionBus()
        daemon = dbus.Interface(bus.get_object("org.kde.kdeconnect", "/modules/kdeconnect"),
                                "org.kde.kdeconnect.daemon")
        device = None
        for dev_id in daemon.devices(True, True, signature="bb"):  # reachable and paired
            path = f"/modules/kdeconnect/devices/{dev_id}"
            dev = dbus.Interface(bus.get_object("org.kde.kdeconnect", path), "org.kde.kdeconnect.device")
            if dev.hasPlugin("kdeconnect_sms"):
                device = (str(dev_id), path, str(dev.Get("org.kde.kdeconnect.device", "name",
                                                          dbus_interface="org.freedesktop.DBus.Properties")))
                break
        if device is None:
            return cached(state, {"unreachable": True, "error": "The phone isn't connected to KDE Connect"})

        dev_id, path, name = device
        obj = bus.get_object("org.kde.kdeconnect", path)
        conv = dbus.Interface(obj, "org.kde.kdeconnect.device.conversations")
        msgs = phone_messages(bus, dbus, GLib, conv, path)

        replies = [m for m in msgs if m["type"] == 1 and RELEVANT.search(m["body"])]
        newest = max(replies, key=lambda m: m["date"], default=None)
        if newest and newest["date"] / 1000 > (state.get("reply") or {}).get("at", 0):
            state["reply"] = {"at": newest["date"] / 1000, "text": newest["body"].strip()}
        asked = [m["date"] / 1000 for m in msgs
                 if m["type"] == 2 and REQUEST_TO in m["addrs"] and m["body"].strip().upper() == REQUEST_TEXT]
        state["requestedAt"] = max([state.get("requestedAt", 0)] + asked)
        # The Glo SIM: the one Glo's own texts arrive on
        glo_subs = [m["sub"] for m in sorted(msgs, key=lambda m: m["date"], reverse=True) if m["sub"] >= 0]
        sub = glo_subs[0] if glo_subs else None

        now = time.time()
        reply_at = (state.get("reply") or {}).get("at", 0)
        note = ""
        sent = False
        if now - reply_at > max_age * 60 and now - state["requestedAt"] > min_gap * 60:
            if sub is None:
                note = "Couldn't tell which SIM is the Glo one (no texts from Glo on the phone yet)"
            else:
                sms = dbus.Interface(bus.get_object("org.kde.kdeconnect", path + "/sms"),
                                     "org.kde.kdeconnect.device.sms")
                to = dbus.Array([dbus.Struct((dbus.String(REQUEST_TO),), signature="s", variant_level=1)],
                                signature="v")
                sms.sendSms(to, dbus.String(REQUEST_TEXT), dbus.Array([], signature="v"), dbus.Int64(sub),
                            signature="avsavx")
                state["requestedAt"] = now
                sent = True
        save_state(state)
        marked = mark_replies_read(bus, dbus, GLib, path)

        pending = state["requestedAt"] > reply_at and now - state["requestedAt"] < PENDING_FOR
        reply = state.get("reply") or {}
        result = {"device": name, "pending": pending, "sent": sent, "requestedAt": int(state["requestedAt"]),
                  "sub": sub, "markedRead": marked}
        if note:
            result["note"] = note
        if reply.get("text"):
            return {"ok": True, "text": reply["text"], "at": int(reply["at"]), **result}
        return {"ok": False, "error": "Waiting for Glo's answer to INFO" if pending else (note or
                "No balance text from Glo on the phone yet"), **result}
    except dbus.exceptions.DBusException as e:
        return cached(state, {"unreachable": True, "error": f"KDE Connect: {e.get_dbus_message() or e}"})


def main(argv):
    action = argv[1] if len(argv) > 1 else ""
    if action != "balance":
        out({"ok": False, "error": "usage: glo-phone.py balance [--max-age MIN] [--min-gap MIN] [--force]"})

    def opt(name, default):
        if name in argv:
            try:
                return max(0.0, float(argv[argv.index(name) + 1]))
            except (IndexError, ValueError):
                out({"ok": False, "error": f"{name} needs a number of minutes"})
        return default

    if "--force" in argv:
        out(balance(0.0, opt("--min-gap", 2.0)))
    out(balance(opt("--max-age", 180.0), opt("--min-gap", 20.0)))


if __name__ == "__main__":
    main(sys.argv)
