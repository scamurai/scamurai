import base64
from hashlib import sha256
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import apk


CERTS = ("Signer #1 certificate SHA-256 digest: " +
         apk.UPLOAD_SHA256.replace(":", "").lower() + "\n")
BADGING = ("package: name='com.technion.scamurai' versionCode='42' "
           "versionName='1.0.0' platformBuildVersionName='16'\n")
KEY = base64.b64encode(bytes(range(32))).decode()
URL = "https://updates.example.org/lists/v1"


class ApkTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(work.name)
        env = patch.dict(os.environ, LIST_ENDPOINT=URL, LIST_PUBLIC_KEY=KEY,
                         GITHUB_REF_NAME="v0.2.0", GITHUB_SHA="a" * 40, ANDROID_HOME="/sdk")
        env.start()
        self.addCleanup(env.stop)

    def test_build_before_and_after_signed_lists_land(self):
        report = f"--dart-define=REPORT_ENDPOINT={apk.REPORT_URL}"
        self.assertEqual(apk.build_flags(), [report])
        apk.VERSION_FILE.parent.mkdir(parents=True)
        apk.VERSION_FILE.write_text("1")
        self.assertEqual(apk.build_flags(), [
            report, f"--dart-define=LIST_ENDPOINT={URL}", f"--dart-define=LIST_PUBLIC_KEY={KEY}",
        ])

    def test_signed_list_build_cannot_silently_disable_updates(self):
        apk.VERSION_FILE.parent.mkdir(parents=True)
        apk.VERSION_FILE.write_text("1")
        for name, value in [
            ("LIST_PUBLIC_KEY", ""), ("LIST_PUBLIC_KEY", "invalid"),
            ("LIST_PUBLIC_KEY", "YWJj"), ("LIST_ENDPOINT", ""),
            ("LIST_ENDPOINT", "http://example.org/lists/v1"),
            ("LIST_ENDPOINT", URL + "?query"), ("LIST_ENDPOINT", "https://example.org/"),
        ]:
            with self.subTest(name=name, value=value), patch.dict(os.environ, {name: value}):
                with self.assertRaises(ValueError):
                    apk.build_flags()

    def test_rejects_unexpected_signers_and_packages(self):
        for certs, info in [
            ("", BADGING), (CERTS.replace("90bc", "aabb"), BADGING),
            (CERTS + CERTS.replace("#1", "#2"), BADGING),
            (CERTS, BADGING.replace("scamurai", "other")),
            (CERTS, BADGING + "application-debuggable\n"),
        ]:
            with self.subTest(certs=certs, info=info), self.assertRaises(ValueError):
                apk.inspect_apk(certs, info, apk.UPLOAD_SHA256)

    def test_requires_a_flutter_version_before_packaging(self):
        for version in ['{}', '{"frameworkVersion": " "}', '{"frameworkVersion": null}']:
            with self.subTest(version=version), patch(
                "subprocess.check_output", side_effect=[CERTS, BADGING, version]
            ):
                with self.assertRaisesRegex(ValueError, "Flutter framework version"):
                    apk.package_apk()
                self.assertFalse(apk.OUTPUT.exists())

    def test_packages_only_the_checked_apk_and_metadata(self):
        apk.APK.parent.mkdir(parents=True)
        apk.APK.write_bytes(b"test-release")
        version = '\n{"frameworkVersion": "3.44.0"}\n'
        with patch("subprocess.check_output", side_effect=[CERTS, BADGING, version]) as run:
            apk.package_apk()
        run.assert_called_with(["flutter", "--version", "--machine"], text=True)
        files = {file.name: file.read_bytes() for file in apk.OUTPUT.iterdir()}
        checksums = files.pop("SHA256SUMS").decode()
        self.assertEqual(set(files), {"Scamurai.apk", "BUILD_INFO.txt"})
        self.assertEqual(files["Scamurai.apk"], apk.APK.read_bytes())
        for field in ["v0.2.0", "a" * 40, "1.0.0+42", apk.UPLOAD_SHA256, "Flutter: 3.44.0\n"]:
            self.assertIn(field, files["BUILD_INFO.txt"].decode())
        self.assertEqual(set(checksums.splitlines()), {
            f"{sha256(contents).hexdigest()}  {name}" for name, contents in files.items()
        })
