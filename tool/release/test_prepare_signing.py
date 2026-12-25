"""Exercise the Gradle signing setup with an ephemeral key, never the Play key."""

import base64
import hashlib
import os
import secrets
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

if __package__:
    from . import prepare_signing
else:
    import prepare_signing


class PrepareSigningTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.passwords = {
            "ANDROID_STORE_PASSWORD": secrets.token_hex(12),
            "ANDROID_KEY_PASSWORD": " " + secrets.token_hex(12) + r"=x\z",
        }
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "temporary.jks"
            args = ["-keystore", str(path), "-storetype", "JKS", "-alias", "scamurai",
                    "-storepass:env", "ANDROID_STORE_PASSWORD"]
            env = {**os.environ, **cls.passwords}
            subprocess.run(
                ["keytool", "-genkeypair", *args, "-keypass:env", "ANDROID_KEY_PASSWORD",
                 "-keyalg", "RSA", "-keysize", "2048", "-dname", "CN=Local test"],
                env=env, check=True, capture_output=True, stdin=subprocess.DEVNULL,
            )
            cert = subprocess.check_output(["keytool", "-exportcert", *args],
                                           env=env, stderr=subprocess.DEVNULL)
            cls.sha256 = hashlib.sha256(cert).digest().hex(":").upper()
            cls.jks = path.read_bytes()

    def setUp(self):
        work = tempfile.TemporaryDirectory(prefix="release test ")
        self.addCleanup(work.cleanup)
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(work.name)
        Path("android").mkdir()
        self.store = Path("scamurai-upload.jks")
        self.props = Path("android/key.properties")
        env = patch.dict(os.environ, **self.passwords, RUNNER_TEMP=work.name,
                         ANDROID_KEYSTORE_BASE64=base64.encodebytes(self.jks).decode())
        env.start()
        self.addCleanup(env.stop)

    def test_writes_owner_only_files_and_escapes_properties(self):
        prepare_signing.prepare(self.sha256)
        self.assertEqual(self.store.read_bytes(), self.jks)
        for path in [self.store, self.props]:
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
        data = self.props.read_text()
        self.assertIn("keyAlias=scamurai\n", data)
        self.assertIn("storeFile=" + str(self.store.resolve()).replace(" ", "\\ "), data)
        self.assertIn("keyPassword=\\ ", data)
        self.assertIn("=x\\\\z\n", data)

    def test_cli_never_accepts_alternate_pin_or_logs_secrets(self):
        result = subprocess.run(
            [sys.executable, prepare_signing.__file__], capture_output=True, text=True,
            env={**os.environ, "UPLOAD_SHA256": self.sha256},
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("certificate", result.stderr)
        for password in self.passwords.values():
            self.assertNotIn(password, result.stderr + result.stdout)
        self.assertFalse(self.store.exists() or self.props.exists())

    def test_invalid_inputs_leave_no_signing_files(self):
        for name, value in [
            ("ANDROID_KEYSTORE_BASE64", "invalid!"),
            ("ANDROID_STORE_PASSWORD", "badpassword"),
            ("ANDROID_KEY_PASSWORD", "badpassword"),
            ("ANDROID_KEY_PASSWORD", ""),
        ]:
            with self.subTest(name=name), patch.dict(os.environ, {name: value}):
                with self.assertRaises((ValueError, subprocess.CalledProcessError)):
                    prepare_signing.prepare(self.sha256)
                self.assertFalse(self.store.exists() or self.props.exists())

    def test_existing_files_are_never_replaced(self):
        self.props.write_text("original")
        with self.assertRaises(FileExistsError):
            prepare_signing.prepare(self.sha256)
        self.assertFalse(self.store.exists())
        self.assertEqual(self.props.read_text(), "original")
        self.store.symlink_to("missing")
        with self.assertRaises(FileExistsError):
            prepare_signing.prepare(self.sha256)
        self.assertTrue(self.store.is_symlink())
        self.assertFalse(Path("missing").exists())


if __name__ == "__main__":
    unittest.main()
