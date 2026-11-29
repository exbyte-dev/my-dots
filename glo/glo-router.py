#!/usr/bin/env python3
# [rice-recovery] Glo router helper for the bar pill (quickshell/GloRouter.qml).
# Prints exactly one JSON object and always exits 0, so the shell can parse it.
#   glo-router.py status           configured network mode, current network, signal
#   glo-router.py balance [LABEL] [--force]
#                                  data balance: the personal line's, read off the phone (glo-phone.py,
#                                  KDE Connect), since the router runs on data shared from that line;
#                                  else a saved glorouter USSD code on the router (default "Data Balance").
#                                  --force (the popup's "Ask Glo now" button) texts Glo for a new answer now.
#   glo-router.py set MODE         auto | 4g | 4g3g | 3g | 2g, then the new status
# Goes through the glorouter dashboard (glorouter-web.service, http://127.0.0.1:8464) when it runs:
# the router allows one admin session, and the dashboard already holds it. Otherwise it logs in
# itself with glorouter's client (~/.config/glorouter/config).
# Runs with glorouter's own Python (see glo-router.sh); glo-phone.py runs with the system python3.
# Source of truth: ~/.local/share/ii-overlay/glo/glo-router.py
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


try:
    from glorouter.client import GloClient, GloError
    from glorouter.config import load_config
    from glorouter import ussd_store
except Exception as e:  # noqa: BLE001 - report anything as a readable error
    out({"ok": False, "error": f"glorouter isn't installed: {e}"})

# Router NetworkMode value -> the mode names the pill uses (glorouter accepts the same names)
MODES = {"00": "auto", "03": "4g", "0302": "4g3g", "02": "3g", "01": "2g"}

# Huawei CurrentNetworkTypeEx -> (short, long)
NETWORK_TYPES = {
    "0": ("No service", "No service"),
    "1": ("2G", "GSM"), "2": ("2G", "GPRS"), "3": ("2G", "EDGE"),
    "41": ("3G", "WCDMA"), "42": ("3G", "HSDPA"), "43": ("3G", "HSUPA"),
    "44": ("3G", "HSPA"), "45": ("3G", "HSPA+"), "46": ("3G", "DC-HSPA+"),
    "61": ("3G", "TD-SCDMA"), "62": ("3G", "TD-HSDPA"), "63": ("3G", "TD-HSUPA"),
    "64": ("3G", "TD-HSPA"), "65": ("3G", "TD-HSPA+"),
    "19": ("4G", "LTE"), "101": ("4G", "LTE"), "1011": ("4G+", "LTE-A"),
    "111": ("5G", "5G NR"),
}

AMOUNT = re.compile(r"(\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?)\s*(TB|GB|MB|KB)\b", re.I)
NO_PLAN = re.compile(r"expired|do not have|don't have|no (?:active )?data (?:plan|bundle)", re.I)
EXPIRES = re.compile(
    r"(?:expir\w*|valid\s+(?:till|until|to|thru))\s*(?:on|:|at)?\s*"
    r"([0-9]{1,2}[/.-][0-9]{1,2}(?:[/.-][0-9]{2,4})?(?:\s*[0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?)?)",
    re.I,
)


def parse_balance(text):
    amounts = AMOUNT.findall(text)
    amount = ""
    if amounts:
        number, unit = amounts[0]
        number, unit = number.replace(",", ""), unit.upper()
        if unit == "MB" and float(number) >= 1024:  # Glo says "23989 MB"; the pill has room for "23.4 GB"
            amount = f"{float(number) / 1024:.1f} GB"
        else:
            amount = f"{number} {unit}"
    expires = EXPIRES.search(text)
    return {
        "text": text,
        "amount": amount,
        "noPlan": not amounts and bool(NO_PLAN.search(text)),
        "expires": expires.group(1) if expires else "",
    }


DASHBOARD = os.environ.get("GLO_DASHBOARD", "http://127.0.0.1:8464").rstrip("/")


class Dashboard:
    """The same calls as GloClient, through the running glorouter dashboard."""

    def _call(self, method, path, body=None, timeout=45):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(DASHBOARD + path, data=data, method=method,
                                     headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            try:
                detail = json.loads(e.read()).get("detail")
            except Exception:  # noqa: BLE001
                detail = None
            raise GloError(detail or f"dashboard said HTTP {e.code}") from None

    def get_monitoring_status(self):
        self._status = self._call("GET", "/api/status")
        return self._status.get("data") or {}

    def get_net_plmn(self):
        return (getattr(self, "_status", None) or self._call("GET", "/api/status")).get("plmn") or {}

    def get_net_mode(self):
        return self._call("GET", "/api/net")

    def set_net_mode(self, mode):
        return self._call("POST", "/api/net", {"mode": mode})

    def ussd_send(self, code):
        r = self._call("POST", "/api/ussd/send", {"code": code})
        if r.get("state") == "error":
            raise GloError(r.get("text") or "USSD failed")
        return r.get("text") or ""


def dashboard_running():
    # Is anything listening on the dashboard's port? Don't time an HTTP answer: a busy dashboard
    # (its own page polling, a USSD session) can be slow, and logging in ourselves while it holds
    # the router's only admin session always fails, which used to hide the pill.
    u = urllib.parse.urlsplit(DASHBOARD)
    try:
        with socket.create_connection((u.hostname or "127.0.0.1", u.port or 80), timeout=1):
            return True
    except OSError:
        return False


def status(client):
    st = client.get_monitoring_status()
    nm = client.get_net_mode()
    plmn = client.get_net_plmn()
    short, long_name = NETWORK_TYPES.get(str(st.get("CurrentNetworkTypeEx") or ""), ("?", "Unknown"))

    def as_int(value, default):
        try:
            return int(value)
        except (TypeError, ValueError):
            return default

    return {
        "ok": True,
        "action": "status",
        "mode": MODES.get(nm.get("configured"), nm.get("friendly") or "auto"),
        "network": short,
        "networkLong": long_name,
        "provider": plmn.get("ShortName") or plmn.get("FullName") or "",
        "signal": as_int(st.get("SignalIcon"), 0),
        "maxSignal": as_int(st.get("maxsignal"), 5),
        "connected": str(st.get("ConnectionStatus")) == "901",
    }


PHONE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "glo-phone.py")
PHONE_REPLY_MAX_AGE = 24 * 3600  # older than this, a remembered phone reply is no better than the router's


def phone_balance(force):
    """glo-phone.py's answer (a dict), or None when it can't run."""
    py = "/usr/bin/python3" if os.access("/usr/bin/python3", os.X_OK) else shutil.which("python3")
    if not py or not os.path.exists(PHONE):
        return None
    args = [py, "-I", PHONE, "balance"] + (["--force"] if force else [])
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=25)
        return json.loads(r.stdout.strip().splitlines()[-1])
    except Exception:  # noqa: BLE001 - timeout, bad output: fall back to the router
        return None


def balance(client, label, force=False):
    phone = phone_balance(force) or {"error": "glo-phone.py didn't answer"}
    # How the phone side went, for the popup: sent an INFO now / still waiting / why it couldn't
    asked = {"pending": bool(phone.get("pending")), "sent": bool(phone.get("sent")),
             "requestedAt": int(phone.get("requestedAt") or 0),
             "phoneError": "" if phone.get("ok") and not phone.get("cached") else (phone.get("error") or "")}
    if phone.get("ok") and phone.get("text") and time.time() - phone.get("at", 0) < PHONE_REPLY_MAX_AGE:
        return {"ok": True, "action": "balance", "source": "phone", "at": int(phone["at"]),
                "cached": bool(phone.get("cached")), **asked, **parse_balance(phone["text"])}
    match = next((c for c in ussd_store.load_codes() if c["label"].strip().lower() == label.strip().lower()), None)
    if match is None:
        out({"ok": False, "action": "balance",
             "error": f"No saved USSD code called '{label}'. Save one with: glorouter ussd save"})
    text = (client.ussd_send(match["code"]) or "").strip()
    if not text:
        out({"ok": False, "action": "balance", "error": "The network sent an empty reply; trying again shortly"})
    return {"ok": True, "action": "balance", "source": "router", "code": match["code"], "at": int(time.time()),
            **asked, **parse_balance(text)}


def set_mode(client, mode):
    if mode not in MODES.values():
        out({"ok": False, "action": "set", "error": f"Unknown mode '{mode}'"})
    client.set_net_mode(mode)
    time.sleep(2)  # let the router report the new mode
    result = status(client)
    result["action"] = "set"
    return result


def main(argv):
    action = argv[1] if len(argv) > 1 else "status"
    try:
        if dashboard_running():
            client = Dashboard()
        else:
            cfg = load_config()
            client = GloClient(host=cfg.host, username=cfg.username, password=cfg.password)
        if action == "status":
            out(status(client))
        if action == "balance":
            rest = [a for a in argv[2:] if a != "--force"]
            out(balance(client, rest[0] if rest else "Data Balance", force="--force" in argv))
        if action == "set" and len(argv) > 2:
            out(set_mode(client, argv[2].lower()))
        out({"ok": False, "action": action, "error": "usage: glo-router.py status | balance [LABEL] [--force] | set MODE"})
    except GloError as e:  # the dashboard passes the router's errors through as text
        msg = str(e)
        offline = any(k in msg.lower() for k in ("connect", "timed out", "timeout", "unreachable", "no route"))
        out({"ok": False, "action": action, "offline": offline, "error": msg})
    except Exception as e:  # noqa: BLE001 - httpx connection errors and the like
        name = type(e).__name__
        offline = any(k in name for k in ("Connect", "Timeout", "Network")) or "connect" in str(e).lower()
        out({"ok": False, "action": action, "offline": offline, "error": str(e) or name})


if __name__ == "__main__":
    main(sys.argv)
