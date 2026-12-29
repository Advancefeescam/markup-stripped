#!/usr/bin/env python3
"""Automated privacy & ABI verification gate for Google Markup stripped APK."""

from __future__ import annotations

import struct
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ANDROID_NS = "http://schemas.android.com/apk/res/android"
ELF_MACHINE_AARCH64 = 183

ALLOWED_COMPONENTS = {
    ("activity", "com.google.android.markup.AnnotateActivity"),
    ("provider", "androidx.core.content.FileProvider"),
}


def audit_manifest(decoded_dir: Path, errors: list[str]) -> None:
    tree = ET.parse(decoded_dir / "AndroidManifest.xml")
    root = tree.getroot()

    for child in root:
        tag = child.tag.split("}")[-1]
        name = child.attrib.get(f"{{{ANDROID_NS}}}name", "")
        if tag in {"uses-permission", "uses-permission-sdk-23", "permission"}:
            errors.append(f"Unexpected permission declared: <{tag} {name}> (expected 0 permissions)")
        elif tag == "queries":
            errors.append("Unexpected <queries> element in manifest")

    app = root.find("application")
    if app is None:
        errors.append("Missing <application> element")
        return

    if app.attrib.get(f"{{{ANDROID_NS}}}allowBackup") != "false":
        errors.append("application@allowBackup is not set to false")

    found_components: set[tuple[str, str]] = set()
    for child in app:
        tag = child.tag.split("}")[-1]
        name = child.attrib.get(f"{{{ANDROID_NS}}}name", "")
        if tag in {"activity", "service", "receiver", "provider"}:
            found_components.add((tag, name))
            if (tag, name) not in ALLOWED_COMPONENTS:
                errors.append(f"Unexpected component in manifest: <{tag} {name}>")
        elif tag == "meta-data":
            errors.append(f"Unexpected application <meta-data {name}>")

    for req in ALLOWED_COMPONENTS:
        if req not in found_components:
            errors.append(f"Missing required component: <{req[0]} {req[1]}>")


def audit_apk(apk_path: Path, errors: list[str]) -> None:
    with zipfile.ZipFile(apk_path, "r") as zf:
        arm64_count = 0
        for name in sorted(zf.namelist()):
            if not name.startswith("lib/") or not name.endswith(".so"):
                continue
            parts = name.split("/")
            if len(parts) < 3:
                continue
            abi = parts[1]
            if abi != "arm64-v8a":
                errors.append(f"Non-arm64 native library present: {name}")
                continue
            data = zf.read(name)
            if len(data) < 20 or data[:4] != b"\x7fELF":
                errors.append(f"Invalid ELF header in {name}")
                continue
            e_machine = struct.unpack("<H", data[18:20])[0]
            if e_machine != ELF_MACHINE_AARCH64:
                errors.append(f"{name} has ELF e_machine={e_machine}, expected {ELF_MACHINE_AARCH64}")
                continue
            arm64_count += 1

        if arm64_count == 0:
            errors.append("Expected arm64-v8a native libraries, found 0")
        else:
            print(f"Verified {arm64_count} native AArch64 (arm64-v8a) .so libraries; 0 non-arm64 libs.")


def main() -> int:
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <path/to/apktool-decoded-dir> <path/to/built.apk>", file=sys.stderr)
        return 2

    decoded_dir = Path(sys.argv[1])
    apk_path = Path(sys.argv[2])
    errors: list[str] = []

    audit_manifest(decoded_dir, errors)
    audit_apk(apk_path, errors)

    if errors:
        print(f"PRIVACY AUDIT FAILED ({len(errors)} issue(s)):", file=sys.stderr)
        for err in errors:
            print(f"  [FAIL] {err}", file=sys.stderr)
        return 1

    print("PRIVACY AUDIT PASSED: 0 permissions, allowBackup=false, minimal components, arm64-v8a verified.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
