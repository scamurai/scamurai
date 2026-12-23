"""Prepare #90's upload key for one Android release build on a clean runner."""

import base64
import hashlib
import os
import subprocess
import sys
from contextlib import ExitStack
from pathlib import Path

# Public upload certificate recorded in PR #90. Never take this from tag inputs.
UPLOAD_SHA256 = (
    "90:BC:5D:64:C1:FC:99:A0:73:79:06:C9:52:75:C3:D0:"
    "9A:0F:CC:BD:75:CE:FE:E2:89:FD:E1:39:35:4C:A6:FA"
)


class SigningError(ValueError):
    """A signing error safe to display in workflow logs."""


def _required(name):
    value = os.environ.get(name, "")
    if not value.strip():
        raise SigningError(f"Missing {name}")
    return value


def _escape(value):
    # Gradle reads the file with java.util.Properties.load(Reader).
    return (value.replace("\\", "\\\\").replace(" ", "\\ ").replace("\t", "\\t")
            .replace("\n", "\\n").replace("\r", "\\r").replace("\f", "\\f"))


def _create(files, path, data):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    files.callback(path.unlink, missing_ok=True)
    with os.fdopen(fd, "wb") as output:
        output.write(data)


def prepare(expected_sha256=UPLOAD_SHA256):
    """Only local tests inject a different certificate fingerprint."""
    store = Path(_required("RUNNER_TEMP")).resolve(strict=True) / "scamurai-upload.jks"
    values = {
        "storeFile": str(store),
        "keyAlias": "scamurai",
        "storePassword": _required("ANDROID_STORE_PASSWORD"),
        "keyPassword": _required("ANDROID_KEY_PASSWORD"),
    }
    encoded = "".join(_required("ANDROID_KEYSTORE_BASE64").split())
    try:
        data = base64.b64decode(encoded, validate=True)
    except ValueError:
        raise SigningError("Invalid ANDROID_KEYSTORE_BASE64") from None

    def keytool(*command):
        return subprocess.run(
            ["keytool", *command, "-keystore", str(store), "-storetype", "JKS",
             "-alias", values["keyAlias"], "-storepass:env", "ANDROID_STORE_PASSWORD"],
            check=True, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        ).stdout

    with ExitStack() as files:
        _create(files, store, data)
        cert = keytool("-exportcert")
        if hashlib.sha256(cert).hexdigest() != expected_sha256.replace(":", "").lower():
            raise SigningError("The upload certificate does not match PR #90")
        # Ensure the alias holds a usable private key. Discard the local request.
        keytool("-certreq", "-keypass:env", "ANDROID_KEY_PASSWORD")
        props = "".join(f"{name}={_escape(value)}\n" for name, value in values.items())
        _create(files, Path("android/key.properties"), props.encode("utf-8"))
        files.pop_all()  # The workflow deletes both files after the build.


if __name__ == "__main__":
    try:
        prepare()
    except SigningError as error:
        sys.exit(str(error))
    except FileExistsError:
        sys.exit("Refusing to overwrite existing signing files")
    except (OSError, ValueError, subprocess.CalledProcessError):
        sys.exit("Could not prepare signing. Check the JKS, alias, passwords and runner.")
