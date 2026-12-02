"""Check the reflected Flutter Android plugin entry point in the final TV APK."""

import argparse
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
from xml.etree import ElementTree
from zipfile import ZipFile


def defines_plugin_registrant(api):
    classes = api.findall("./package[@name='io.flutter.plugins']/class[@name='GeneratedPluginRegistrant']")
    for cls in classes:
        for method in cls.findall("./method[@name='registerWith']"):
            if (cls.get("visibility") == "public" and method.get("static") == "true"
                    and method.get("visibility") == "public" and method.get("return") == "void"
                    and len(method.findall("parameter")) == 1):
                return True
    return False


def require_tv_plugin_registrant(apk, build_tools):
    build_tools = Path(build_tools)
    tool = build_tools / "dexdump"
    if not tool.is_file():
        tool = build_tools / "dexdump.exe"
    if not tool.is_file():
        raise ValueError("Android build-tools dexdump is required to verify the TV APK")
    with ZipFile(apk) as archive, TemporaryDirectory() as tmp:
        for name in archive.namelist():
            if not re.fullmatch(r"classes(?:[2-9]|[1-9][0-9]+)?\.dex", name):
                continue
            dex = archive.read(name)
            if b"Lio/flutter/plugins/GeneratedPluginRegistrant;" not in dex:
                continue
            path = Path(tmp) / name
            path.write_bytes(dex)
            result = subprocess.run([str(tool), "-l", "xml", str(path)], check=True, stdout=subprocess.PIPE)
            if defines_plugin_registrant(ElementTree.fromstring(result.stdout)):
                return
    raise ValueError("TV APK is missing the Flutter plugin registrant or its public static registerWith entry point")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("build_tools", type=Path)
    args = parser.parse_args()
    require_tv_plugin_registrant(args.apk, args.build_tools)
