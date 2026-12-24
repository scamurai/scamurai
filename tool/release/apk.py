"""Build the universal APK and prepare the three files for a tagged release."""

import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

from prepare_signing import UPLOAD_SHA256

REPORT_URL = "https://scamurai-link-reputation.scamurai-project.workers.dev"
APK = Path("build/app/outputs/flutter-apk/app-release.apk")
OUTPUT = Path("build/release")
VERSION_FILE = Path("lib/lists/version.json")


def build_flags():
    # Reports are opt-in. Automatic reputation lookups remain off.
    flags = [f"--dart-define=REPORT_ENDPOINT={REPORT_URL}"]
    if VERSION_FILE.is_file():  # #66 and #128 can land in either order.
        endpoint = os.getenv("LIST_ENDPOINT", "")
        key = os.getenv("LIST_PUBLIC_KEY", "")
        if not re.fullmatch(r"https://[a-zA-Z0-9.-]+/lists/v1", endpoint):
            raise ValueError("Set LIST_ENDPOINT to the production HTTPS /lists/v1 URL")
        raw = base64.b64decode(key, validate=True)
        if len(raw) != 32 or base64.b64encode(raw).decode() != key:
            raise ValueError("Set LIST_PUBLIC_KEY to the base64 Ed25519 public key")
        flags.extend([f"--dart-define=LIST_ENDPOINT={endpoint}",
                      f"--dart-define=LIST_PUBLIC_KEY={key}"])
    return flags


def inspect_apk(certs, badging, expected):
    digests = re.findall(r"^Signer #\d+ certificate SHA-256 digest: (\w+)$", certs, re.M)
    if digests != [expected.replace(":", "").lower()]:
        raise ValueError("APK was not signed by the expected upload certificate")
    package = re.search(
        r"^package: name='com\.technion\.scamurai' versionCode='(\d+)' versionName='([^']+)'",
        badging, re.M,
    )
    if not package or "application-debuggable" in badging:
        raise ValueError("Expected the Scamurai release package")
    return package.groups()


def package_apk(expected=UPLOAD_SHA256):
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools/36.0.0"
    certs = subprocess.check_output(
        [tools / "apksigner", "verify", "--print-certs", APK], text=True)
    badging = subprocess.check_output([tools / "aapt", "dump", "badging", APK], text=True)
    code, name = inspect_apk(certs, badging, expected)
    version = subprocess.check_output(["flutter", "--version", "--machine"], text=True)
    flutter = json.loads(version).get("frameworkVersion")
    if not isinstance(flutter, str) or not flutter.strip():
        raise ValueError("Missing Flutter framework version")
    OUTPUT.mkdir(parents=True, exist_ok=False)
    apk = OUTPUT / "Scamurai.apk"
    shutil.copyfile(APK, apk)
    info = OUTPUT / "BUILD_INFO.txt"
    info.write_text(
        f"Tag: {os.environ['GITHUB_REF_NAME']}\n"
        f"Commit: {os.environ['GITHUB_SHA']}\n"
        f"Android: com.technion.scamurai {name}+{code}\n"
        f"Upload certificate SHA-256: {expected}\n"
        f"Flutter: {flutter.strip()}\n", encoding="utf-8")
    with (OUTPUT / "SHA256SUMS").open("w", encoding="ascii") as sums:
        for path in (apk, info):
            sums.write(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n")


if __name__ == "__main__":
    subprocess.run(["flutter", "build", "apk", "--release", "--no-pub", *build_flags()],
                   check=True)
    package_apk()
