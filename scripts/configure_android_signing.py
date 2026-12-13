#!/usr/bin/env python3
"""Configure a stable Android release key from GitHub Actions secrets.

The keystore and generated key.properties stay on the ephemeral CI runner and
are never committed or uploaded as build artifacts.
"""
from __future__ import annotations

import base64
import os
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path("android")
APP = ROOT / "app"
KEYSTORE = APP / "release-key.jks"
PROPERTIES = ROOT / "key.properties"

REQUIRED = (
    "ANDROID_KEYSTORE_BASE64",
    "ANDROID_KEYSTORE_PASSWORD",
    "ANDROID_KEY_PASSWORD",
    "ANDROID_KEY_ALIAS",
)


def fail(message: str) -> None:
    raise SystemExit(f"Android signing setup failed: {message}")


def prop_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace(":", "\\:")
        .replace("=", "\\=")
        .replace("#", "\\#")
        .replace("!", "\\!")
    )


def main() -> None:
    # GitHub Secrets pasted from text files may contain terminal CR/LF characters.
    # Normalize only surrounding whitespace; never print secret values.
    secrets = {name: os.environ.get(name, "").strip() for name in REQUIRED}
    missing = [name for name, value in secrets.items() if not value]
    if missing:
        fail("missing required GitHub Actions secrets: " + ", ".join(missing))

    if not APP.is_dir():
        fail("android/app was not generated.")

    encoded = re.sub(r"\s+", "", secrets["ANDROID_KEYSTORE_BASE64"])
    try:
        keystore_bytes = base64.b64decode(encoded, validate=True)
    except Exception as exc:
        fail(f"ANDROID_KEYSTORE_BASE64 is not valid base64 ({exc}).")
    if len(keystore_bytes) < 512:
        fail("decoded keystore is unexpectedly small; check the uploaded JKS file.")

    KEYSTORE.write_bytes(keystore_bytes)
    KEYSTORE.chmod(0o600)

    # Validate the decoded keystore before Gradle starts. Never print secrets.
    store_check = subprocess.run(
        [
            "keytool", "-list", "-keystore", str(KEYSTORE),
            "-storepass", secrets["ANDROID_KEYSTORE_PASSWORD"],
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if store_check.returncode != 0:
        KEYSTORE.unlink(missing_ok=True)
        fail(
            "the decoded JKS could not be opened with ANDROID_KEYSTORE_PASSWORD. "
            "This isolates the failure to the keystore bytes or store password; "
            "the alias and private-key password have not been tested yet. "
            "No secret values were printed."
        )

    # Validate the configured alias. If it is stale or mistyped, safely
    # recover only when the keystore contains exactly one private-key entry.
    alias_listing = subprocess.run(
        [
            "keytool", "-list", "-v", "-keystore", str(KEYSTORE),
            "-storepass", secrets["ANDROID_KEYSTORE_PASSWORD"],
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if alias_listing.returncode != 0:
        KEYSTORE.unlink(missing_ok=True)
        fail("the JKS opened, but its entries could not be inspected.")

    entry_blocks = re.findall(
        r"(?ms)^Alias name:\\s*(.*?)\\s*\\n((?:(?!^Alias name:).*(?:\\n|$))*)",
        alias_listing.stdout,
    )
    private_aliases = [
        alias.strip()
        for alias, details in entry_blocks
        if re.search(r"(?m)^Entry type:\\s*PrivateKeyEntry\\s*$", details)
    ]
    configured_alias = secrets["ANDROID_KEY_ALIAS"]
    if configured_alias not in private_aliases:
        if len(private_aliases) == 1:
            secrets["ANDROID_KEY_ALIAS"] = private_aliases[0]
            print(
                "Configured alias did not match; safely selected the only "
                "private-key entry found in the keystore."
            )
        else:
            KEYSTORE.unlink(missing_ok=True)
            fail(
                "the configured alias was not found and the keystore does not "
                "contain exactly one private-key entry; refusing to guess."
            )

    with tempfile.TemporaryDirectory(prefix="android-signing-check-") as temp_dir:
        request_file = Path(temp_dir) / "key-check.csr"
        key_check = subprocess.run(
            [
                "keytool", "-certreq", "-noprompt",
                "-keystore", str(KEYSTORE),
                "-storepass", os.environ["ANDROID_KEYSTORE_PASSWORD"],
                "-alias", os.environ["ANDROID_KEY_ALIAS"],
                "-keypass", secrets["ANDROID_KEY_PASSWORD"],
                "-file", str(request_file),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if key_check.returncode != 0 or not request_file.is_file():
            KEYSTORE.unlink(missing_ok=True)
            fail(
                "the JKS opened, but ANDROID_KEY_PASSWORD could not unlock the "
                "private key for the configured alias. Check the key password; "
                "no secret values were printed."
            )

    values = {
        "storePassword": os.environ["ANDROID_KEYSTORE_PASSWORD"],
        "keyPassword": os.environ["ANDROID_KEY_PASSWORD"],
        "keyAlias": os.environ["ANDROID_KEY_ALIAS"],
        "storeFile": "release-key.jks",
    }
    PROPERTIES.write_text(
        "".join(f"{key}={prop_escape(value)}\n" for key, value in values.items()),
        encoding="utf-8",
    )
    PROPERTIES.chmod(0o600)

    kts = APP / "build.gradle.kts"
    groovy = APP / "build.gradle"
    if kts.is_file():
        path = kts
        source = path.read_text(encoding="utf-8")
        if "signingProperties" in source or 'create("release")' in source:
            fail("release signing configuration already exists; refusing to duplicate it.")
        android_anchor = re.search(r"(?m)^android\s*\{", source)
        if not android_anchor:
            fail("could not safely locate the android block in build.gradle.kts.")
        # Kotlin DSL does not reliably resolve java.util/java.io as fully qualified
        # names in this generated script context. Add explicit imports before plugins.
        imports = "import java.util.Properties\nimport java.io.FileInputStream\n\n"
        if "import java.util.Properties" not in source:
            source = imports + source
            android_anchor = re.search(r"(?m)^android\s*\{", source)
        loader = (
            'val signingProperties = Properties()\n'
            'val signingPropertiesFile = rootProject.file("key.properties")\n'
            'if (signingPropertiesFile.exists()) {\n'
            '    signingProperties.load(FileInputStream(signingPropertiesFile))\n'
            '}\n\n'
        )
        source = source[:android_anchor.start()] + loader + source[android_anchor.start():]
        match = re.search(r"(?m)^([ \t]*)buildTypes[ \t]*\{", source)
        if not match:
            fail("could not safely locate buildTypes in build.gradle.kts.")
        indent = match.group(1)
        signing = (
            f'{indent}signingConfigs {{\n'
            f'{indent}    create("release") {{\n'
            f'{indent}        keyAlias = signingProperties.getProperty("keyAlias")\n'
            f'{indent}        keyPassword = signingProperties.getProperty("keyPassword")\n'
            f'{indent}        storeFile = file(signingProperties.getProperty("storeFile"))\n'
            f'{indent}        storePassword = signingProperties.getProperty("storePassword")\n'
            f'{indent}    }}\n'
            f'{indent}}}\n'
        )
        source = source[:match.start()] + signing + source[match.start():]
        source, count = re.subn(
            r'signingConfig\s*=\s*signingConfigs\.(?:debug|getByName\("debug"\))',
            'signingConfig = signingConfigs.getByName("release")',
            source,
            count=1,
        )
    elif groovy.is_file():
        path = groovy
        source = path.read_text(encoding="utf-8")
        if "signingProperties" in source or re.search(r"signingConfigs\s*\{\s*release", source):
            fail("release signing configuration already exists; refusing to duplicate it.")
        android_anchor = re.search(r"(?m)^android\s*\{", source)
        if not android_anchor:
            fail("could not safely locate the android block in build.gradle.")
        loader = (
            "def signingProperties = new java.util.Properties()\n"
            "def signingPropertiesFile = rootProject.file('key.properties')\n"
            "if (signingPropertiesFile.exists()) {\n"
            "    signingProperties.load(new java.io.FileInputStream(signingPropertiesFile))\n"
            "}\n\n"
        )
        source = source[:android_anchor.start()] + loader + source[android_anchor.start():]
        match = re.search(r"(?m)^([ \t]*)buildTypes[ \t]*\{", source)
        if not match:
            fail("could not safely locate buildTypes in build.gradle.")
        indent = match.group(1)
        signing = (
            f"{indent}signingConfigs {{\n"
            f"{indent}    release {{\n"
            f"{indent}        keyAlias signingProperties['keyAlias']\n"
            f"{indent}        keyPassword signingProperties['keyPassword']\n"
            f"{indent}        storeFile file(signingProperties['storeFile'])\n"
            f"{indent}        storePassword signingProperties['storePassword']\n"
            f"{indent}    }}\n"
            f"{indent}}}\n"
        )
        source = source[:match.start()] + signing + source[match.start():]
        source, count = re.subn(
            r"signingConfig\s*(?:=\s*)?signingConfigs\.debug",
            "signingConfig signingConfigs.release",
            source,
            count=1,
        )
    else:
        fail("neither android/app/build.gradle.kts nor build.gradle exists.")

    if count != 1:
        fail("could not safely replace the generated debug release signing config.")
    path.write_text(source, encoding="utf-8")
    print("Stable Android release signing configured from repository secrets.")


if __name__ == "__main__":
    main()
