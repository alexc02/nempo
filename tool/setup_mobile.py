"""Generate Flutter's mobile runners and prepare a local nearby_cross copy."""

import hashlib
import json
import plistlib
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import unquote, urlparse

ROOT = Path(__file__).resolve().parent.parent
ANDROID_NS = "http://schemas.android.com/apk/res/android"
OVERRIDE = "dependency_overrides:\n  nearby_cross:\n    path: .dart_tool/nearby_cross\n"


def flutter(*args, cwd=ROOT):
    subprocess.run(["flutter", *args], cwd=cwd, check=True)


def prepare_plugin():
    config_path = ROOT / ".dart_tool/package_config.json"
    override_path = ROOT / "pubspec_overrides.yaml"
    plugin = ROOT / ".dart_tool/nearby_cross"
    if override_path.exists():
        if override_path.read_text() != OVERRIDE:
            raise SystemExit("Existing pubspec_overrides.yaml requires manual review.")
        if not plugin.is_dir():
            override_path.unlink()

    if not plugin.is_dir():
        flutter("pub", "get")
        packages = json.loads(config_path.read_text())["packages"]
        entry = next(entry for entry in packages if entry["name"] == "nearby_cross")
        source = urlparse(entry["rootUri"])
        source_path = config_path.parent / unquote(source.path)
        shutil.copytree(source_path, plugin)

    gradle = plugin / "android/build.gradle"
    build = gradle.read_text()
    if "namespace " not in build:
        gradle.write_text(build.replace(
            "android {", "android {\n    namespace 'com.example.nearby_cross'", 1
        ))
    manifest = plugin / "android/src/main/AndroidManifest.xml"
    manifest.write_text(re.sub(
        r'\s+package="com\.example\.nearby_cross"', "", manifest.read_text(), count=1
    ))

    swift = plugin / "ios/Classes/NearbyCrossPlugin.swift"
    code = swift.read_text()
    for name, method in (("discoverer", "stopDiscovering"), ("advertiser", "stopAdvertising")):
        stop = f"            {name}?.{method}()\n"
        reset = stop + f"            {name} = nil\n"
        if reset not in code:
            if stop not in code:
                raise SystemExit(f"Unexpected nearby_cross implementation of {method}.")
            code = code.replace(stop, reset, 1)
    send = """            if (discoverer != nil) {
                var _ = discoverer?.sendData(data: Data(data.data), to: endpointId)
            } else if (advertiser != nil) {
                var _ = advertiser?.sendData(data: Data(data.data), to: endpointId)
            }"""
    routed_send = """            if discoverer?.connectedEndpoints.contains(endpointId) == true {
                _ = discoverer?.sendData(data: Data(data.data), to: endpointId)
            } else if advertiser?.connectedEndpoints.contains(endpointId) == true {
                _ = advertiser?.sendData(data: Data(data.data), to: endpointId)
            }"""
    if routed_send not in code:
        if send not in code:
            raise SystemExit("Unexpected nearby_cross implementation of sendData.")
        code = code.replace(send, routed_send, 1)
    connector = swift.with_name("Connector.swift")
    connector_code = connector.read_text()
    if "var connectedEndpoints = Set<EndpointID>()" not in connector_code:
        connector_code = connector_code.replace(
            "     var endpointsFounds",
            "     var connectedEndpoints = Set<EndpointID>()\n     var endpointsFounds", 1
        ).replace(
            "                 callbacks.onSuccessfulConnection",
            "                 connectedEndpoints.insert(endpointID)\n"
            "                 callbacks.onSuccessfulConnection", 1
        ).replace(
            "                callbacks.onDisconnected",
            "                connectedEndpoints.remove(endpointID)\n"
            "                callbacks.onDisconnected", 1
        )
        connector.write_text(connector_code)
    swift.write_text(code)
    for source_file in (plugin / "ios/Classes").rglob("*.swift"):
        code = source_file.read_text()
        if "import NearbyConnections" not in code:
            source_file.write_text("import NearbyConnections\n" + code)
    override_path.write_text(OVERRIDE)


def configure_android():
    path = ROOT / "android/app/src/main/AndroidManifest.xml"
    ET.register_namespace("android", ANDROID_NS)
    tree = ET.parse(path)
    root = tree.getroot()
    android = "{" + ANDROID_NS + "}"
    permissions = {
        "ACCESS_WIFI_STATE": {},
        "CHANGE_WIFI_STATE": {},
        "BLUETOOTH": {"maxSdkVersion": "30"},
        "BLUETOOTH_ADMIN": {"maxSdkVersion": "30"},
        "ACCESS_COARSE_LOCATION": {"maxSdkVersion": "32"},
        "ACCESS_FINE_LOCATION": {"maxSdkVersion": "32"},
        "BLUETOOTH_ADVERTISE": {},
        "BLUETOOTH_CONNECT": {},
        "BLUETOOTH_SCAN": {"usesPermissionFlags": "neverForLocation"},
        "NEARBY_WIFI_DEVICES": {"usesPermissionFlags": "neverForLocation"},
    }
    declared = {node.get(android + "name") for node in root.findall("uses-permission")}
    for permission, attributes in permissions.items():
        name = f"android.permission.{permission}"
        if name not in declared:
            root.insert(0, ET.Element("uses-permission", {
                android + "name": name,
                **{android + key: val for key, val in attributes.items()},
            }))
    ET.indent(tree, space="    ")
    tree.write(path, encoding="unicode")


def configure_ios():
    path = ROOT / "ios/Runner/Info.plist"
    info = plistlib.loads(path.read_bytes())
    dart = (ROOT / "lib/nearby_lobby.dart").read_text()
    service_id = re.search(r"static const serviceId = '([^']+)';", dart)
    if service_id is None:
        raise SystemExit("Could not find the Nearby service ID in lib/nearby_lobby.dart.")
    service_hash = hashlib.sha256(service_id[1].encode()).hexdigest()[:12].upper()
    info.update(
        NSBluetoothAlwaysUsageDescription="Find and join nearby Hot Potato lobbies.",
        NSLocalNetworkUsageDescription="Connect to nearby Hot Potato players.",
        NSLocationWhenInUseUsageDescription="Connect directly to a nearby player’s Wi-Fi hotspot when available.",
    )
    services = info.setdefault("NSBonjourServices", [])
    service = f"_{service_hash}._tcp"
    if service not in services:
        services.append(service)
    path.write_bytes(plistlib.dumps(info, sort_keys=False))


def main():
    if not shutil.which("flutter"):
        raise SystemExit("Install Flutter and add it to PATH before setting up the mobile app.")
    missing = [platform for platform in ("android", "ios") if not (ROOT / platform).exists()]
    if missing:
        with tempfile.TemporaryDirectory() as scratch:
            scaffolding = Path(scratch) / "hot_potato"
            flutter(
                "create", "--no-pub", "--org", "com.hotpotato",
                "--platforms", ",".join(missing), str(scaffolding),
            )
            for platform in missing:
                shutil.copytree(scaffolding / platform, ROOT / platform)
    configure_android()
    configure_ios()
    prepare_plugin()
    flutter("pub", "get")


if __name__ == "__main__":
    main()
