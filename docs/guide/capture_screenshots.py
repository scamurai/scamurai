#!/usr/bin/env python3
"""Capture the four guide screens on a fresh, SMS-capable Android emulator."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile
import time
import xml.etree.ElementTree as ET


PACKAGES = {"com.safesms.app", "com.technion.scamurai"}
SMS_ROLE = "android.app.role.SMS"
SENDER = "15555215586"
DRAFT = "Thank you"
UI_DUMP = "/data/local/tmp/scamurai-guide-ui.xml"
SCREENS = {
    "he": ("התחילו", "אין הודעות עדיין", "הודעות", "שלח", "ניפגש מחר בשעה עשר"),
    "ar": ("ابدأ", "لا توجد رسائل بعد", "الرسائل", "إرسال", "نلتقي غدًا الساعة العاشرة"),
}


def wait_for(adb, package, *labels):
    """Return visible nodes for all requested labels on the same screen."""
    def matches(node, label):
        return label == node.get("class") or any(
            label in node.get(attribute, "") for attribute in ("text", "content-desc")
        )

    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        dump = adb("shell", "uiautomator", "dump", UI_DUMP)
        if UI_DUMP.encode() in dump:
            root = ET.fromstring(adb("exec-out", "cat", UI_DUMP))
            nodes = [node for node in root.iter("node") if node.get("package") == package]
            found = [next((node for node in nodes if matches(node, label)), None) for label in labels]
            if all(node is not None for node in found):
                return found
        time.sleep(0.4)
    raise RuntimeError(f"Expected {', '.join(labels)} on screen. Check the app and emulator state.")


def tap(adb, node):
    left, top, right, bottom = map(int, re.findall(r"\d+", node.attrib["bounds"]))
    adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))


def screenshot(adb, destination):
    png = adb("exec-out", "screencap", "-p")
    if not png.startswith(b"\x89PNG\r\n\x1a\n"):
        raise RuntimeError("The emulator did not return a PNG screenshot.")
    destination.write_bytes(png)


def capture(adb, package, language, directory):
    start, empty, inbox, send, message = SCREENS[language]
    if package in adb("shell", "cmd", "role", "get-role-holders", SMS_ROLE).decode().splitlines():
        raise RuntimeError("Start with SafeSMS installed but not yet the default SMS app.")

    def launch():
        adb("shell", "am", "force-stop", package)
        adb("shell", "am", "start", "-W", "-n", f"{package}/.MainActivity")

    adb("shell", "cmd", "locale", "set-app-locales", package, "--user", "0", "--locales", language)
    launch()
    wait_for(adb, package, start)
    screenshot(adb, directory / "01-setup.png")

    adb("shell", "cmd", "role", "add-role-holder", "--user", "0", SMS_ROLE, package)
    adb("shell", "pm", "grant", package, "android.permission.READ_CONTACTS")
    adb("shell", "pm", "grant", package, "android.permission.POST_NOTIFICATIONS")
    launch()
    wait_for(adb, package, inbox, empty)
    result = adb("emu", "sms", "send", SENDER, message)
    if b"OK" not in result or b"KO" in result:
        raise RuntimeError(f"The emulator rejected the synthetic SMS: {result.decode().strip()}")
    _, row = wait_for(adb, package, inbox, message)
    # Give Android's notification banner time to clear the inbox title.
    time.sleep(8)
    screenshot(adb, directory / "02-inbox.png")

    tap(adb, row)
    _, reply_box = wait_for(adb, package, message, "android.widget.EditText")
    screenshot(adb, directory / "03-reading.png")

    tap(adb, reply_box)
    adb("shell", "input", "text", DRAFT.replace(" ", "%s"))
    wait_for(adb, package, DRAFT, send)
    screenshot(adb, directory / "04-replying.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("language", choices=SCREENS)
    parser.add_argument("--serial", required=True, help="ADB emulator serial, such as emulator-5554")
    parser.add_argument("--package", choices=sorted(PACKAGES), help="Choose an app if both are installed")
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parent / "screenshots")
    args = parser.parse_args()

    if not re.fullmatch(r"emulator-\d+", args.serial):
        parser.error("--serial must identify an Android emulator, never a physical phone")

    def adb(*command):
        return subprocess.check_output(["adb", "-s", args.serial, *command], timeout=35)

    try:
        if b"OK" not in adb("emu", "avd", "name"):
            raise RuntimeError("Connect the requested Android emulator before running this script.")
        installed = set(adb("shell", "pm", "list", "packages").decode().splitlines())
        packages = {package for package in PACKAGES if f"package:{package}" in installed}
        if args.package:
            packages &= {args.package}
        if len(packages) != 1:
            raise RuntimeError("Install SafeSMS or use --package to choose the installed app to capture.")

        args.output.mkdir(parents=True, exist_ok=True)
        destination = args.output / args.language
        with tempfile.TemporaryDirectory(dir=args.output) as staging:
            try:
                capture(adb, packages.pop(), args.language, Path(staging))
            finally:
                adb("shell", "rm", "-f", UI_DUMP)
            destination.mkdir(exist_ok=True)
            for image in sorted(Path(staging).glob("*.png")):
                image.replace(destination / image.name)
                print(destination / image.name)
    except (OSError, RuntimeError, ET.ParseError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Screenshot capture failed: {error}\n")


if __name__ == "__main__":
    main()
