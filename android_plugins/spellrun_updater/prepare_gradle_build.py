#!/usr/bin/env python3
"""Prepare Godot's Gradle Android build template with the SpellRunUpdater v2 plugin."""

from __future__ import annotations

import argparse
import os
from pathlib import Path
import shutil
import stat
import sys
import xml.etree.ElementTree as ET
import zipfile

ANDROID_NS = "http://schemas.android.com/apk/res/android"
TOOLS_NS = "http://schemas.android.com/tools"
DEFAULT_GODOT_VERSION = "4.7.2.stable"

ANDROID_NAME_ATTR = f"{{{ANDROID_NS}}}name"
ANDROID_AUTHORITIES_ATTR = f"{{{ANDROID_NS}}}authorities"
ANDROID_EXPORTED_ATTR = f"{{{ANDROID_NS}}}exported"
ANDROID_GRANT_URI_ATTR = f"{{{ANDROID_NS}}}grantUriPermissions"
ANDROID_RESOURCE_ATTR = f"{{{ANDROID_NS}}}resource"
REQUIRED_PERMISSION = "android.permission.REQUEST_INSTALL_PACKAGES"
REQUIRED_PROVIDER = "com.emccooty.spellrun.updater.SpellRunUpdateFileProvider"
REQUIRED_AUTHORITIES = "${applicationId}.updater.fileprovider"
REQUIRED_PATHS_RESOURCE = "@xml/spellrun_updater_paths"
REQUIRED_PLUGIN_META = "org.godotengine.plugin.v2.SpellRunUpdater"


def find_android_source_zip(explicit_path: str | None, godot_version: str) -> Path:
    """Resolve Godot's android_source.zip archive across supported host platforms."""
    candidates: list[Path] = []
    if explicit_path:
        candidates.append(Path(explicit_path))
    env_zip = os.environ.get("GODOT_ANDROID_SOURCE_ZIP", "").strip()
    if env_zip:
        candidates.append(Path(env_zip))

    appdata = os.environ.get("APPDATA", "").strip()
    if appdata:
        candidates.append(
            Path(appdata) / "Godot" / "export_templates" / godot_version / "android_source.zip"
        )
    home = Path.home()
    candidates.extend(
        [
            home / ".local" / "share" / "godot" / "export_templates" / godot_version / "android_source.zip",
            home / "Library" / "Application Support" / "Godot" / "export_templates" / godot_version / "android_source.zip",
        ]
    )

    for candidate in candidates:
        if candidate.is_file():
            return candidate
    searched = ", ".join(str(p) for p in candidates)
    raise FileNotFoundError(f"Could not locate android_source.zip (searched: {searched})")


def unpack_template(
    template_zip: Path,
    build_dir: Path,
    version_file: Path,
    godot_version: str,
    clean: bool,
) -> None:
    """Extract Godot's android_source.zip cleanly into android/build/ on clean/mismatch/corrupt."""
    has_build_gradle = (build_dir / "build.gradle").is_file()
    has_manifest = (build_dir / "src" / "main" / "AndroidManifest.xml").is_file()
    version_matches = (
        version_file.is_file()
        and version_file.read_text(encoding="utf-8").strip() == godot_version
    )
    needs_extract = clean or not (has_build_gradle and has_manifest and version_matches)

    if needs_extract:
        if version_file.is_file():
            version_file.unlink()
        if build_dir.exists():
            shutil.rmtree(build_dir)
        build_dir.mkdir(parents=True, exist_ok=True)
        try:
            with zipfile.ZipFile(template_zip, "r") as zf:
                zf.extractall(build_dir)
        except Exception:
            shutil.rmtree(build_dir, ignore_errors=True)
            raise

    gradlew = build_dir / "gradlew"
    if gradlew.is_file() and os.name != "nt":
        current_mode = gradlew.stat().st_mode
        gradlew.chmod(current_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def copy_plugin_sources(plugin_dir: Path, build_dir: Path) -> None:
    """Copy SpellRunUpdater Java sources and XML resources into android/build/src/main/."""
    src_main = plugin_dir / "src" / "main"
    dest_main = build_dir / "src" / "main"
    if not src_main.is_dir():
        raise FileNotFoundError(f"Missing plugin source directory: {src_main}")
    # Remove any renamed/orphaned Java sources in our own plugin package before copying.
    updater_pkg_dir = dest_main / "java" / "com" / "emccooty" / "spellrun" / "updater"
    if updater_pkg_dir.is_dir():
        shutil.rmtree(updater_pkg_dir)
    for item in src_main.rglob("*"):
        if item.is_file():
            rel = item.relative_to(src_main)
            target = dest_main / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(item, target)


def _upsert_by_android_name(parent: ET.Element, child: ET.Element) -> None:
    """Replace an existing child element sharing tag + android:name, or append cleanly."""
    target_name = child.attrib.get(ANDROID_NAME_ATTR)
    if target_name:
        for idx, existing in enumerate(list(parent)):
            if existing.tag == child.tag and existing.attrib.get(ANDROID_NAME_ATTR) == target_name:
                parent.remove(existing)
                parent.insert(idx, child)
                return
    parent.append(child)


def merge_manifest(base_manifest: Path, overlay_manifest: Path) -> None:
    """Idempotently merge overlay permissions, providers, and plugin metadata into AndroidManifest.xml."""
    ET.register_namespace("android", ANDROID_NS)
    ET.register_namespace("tools", TOOLS_NS)

    base_tree = ET.parse(base_manifest)
    base_root = base_tree.getroot()
    overlay_root = ET.parse(overlay_manifest).getroot()

    base_app = base_root.find("application")
    if base_app is None:
        raise ValueError(f"Base manifest has no <application> element: {base_manifest}")

    for child in overlay_root:
        if child.tag == "application":
            for app_child in child:
                _upsert_by_android_name(base_app, app_child)
        else:
            _upsert_by_android_name(base_root, child)

    ET.indent(base_tree, space="    ")
    base_tree.write(base_manifest, encoding="utf-8", xml_declaration=True)


def verify_prepared_template(build_dir: Path) -> None:
    """Validate prepared Gradle template manifest and copied native plugin files."""
    manifest_path = build_dir / "src" / "main" / "AndroidManifest.xml"
    paths_xml = build_dir / "src" / "main" / "res" / "xml" / "spellrun_updater_paths.xml"
    java_pkg = build_dir / "src" / "main" / "java" / "com" / "emccooty" / "spellrun" / "updater"
    updater_java = java_pkg / "SpellRunUpdater.java"
    provider_java = java_pkg / "SpellRunUpdateFileProvider.java"
    for required_file in (manifest_path, paths_xml, updater_java, provider_java):
        if not required_file.is_file():
            raise FileNotFoundError(f"Expected prepared Gradle file missing: {required_file}")

    root = ET.parse(manifest_path).getroot()
    perm_names = [el.attrib.get(ANDROID_NAME_ATTR) for el in root.findall("uses-permission")]
    if REQUIRED_PERMISSION not in perm_names:
        raise ValueError(f"Merged manifest missing {REQUIRED_PERMISSION}")

    app_el = root.find("application")
    if app_el is None:
        raise ValueError("Merged manifest missing <application>")
    providers = [
        el
        for el in app_el.findall("provider")
        if el.attrib.get(ANDROID_NAME_ATTR) == REQUIRED_PROVIDER
    ]
    if len(providers) != 1:
        raise ValueError(f"Expected single {REQUIRED_PROVIDER} provider, found {len(providers)}")
    provider = providers[0]
    if provider.attrib.get(ANDROID_EXPORTED_ATTR) != "false":
        raise ValueError("Provider must set android:exported=\"false\"")
    if provider.attrib.get(ANDROID_GRANT_URI_ATTR) != "true":
        raise ValueError("Provider must set android:grantUriPermissions=\"true\"")
    if provider.attrib.get(ANDROID_AUTHORITIES_ATTR) != REQUIRED_AUTHORITIES:
        raise ValueError(f"Provider authorities must equal {REQUIRED_AUTHORITIES}")
    provider_meta = provider.find("meta-data")
    if (
        provider_meta is None
        or provider_meta.attrib.get(ANDROID_RESOURCE_ATTR) != REQUIRED_PATHS_RESOURCE
    ):
        raise ValueError(f"Provider missing meta-data resource {REQUIRED_PATHS_RESOURCE}")

    meta_names = [el.attrib.get(ANDROID_NAME_ATTR) for el in app_el.findall("meta-data")]
    if REQUIRED_PLUGIN_META not in meta_names:
        raise ValueError(f"Merged manifest missing {REQUIRED_PLUGIN_META}")


def prepare(
    project_root: Path, template_zip_arg: str | None, godot_version: str, clean: bool
) -> None:
    """Assemble and validate android/build/ with SpellRunUpdater native sources."""
    plugin_dir = project_root / "android_plugins" / "spellrun_updater"
    overlay_manifest = plugin_dir / "manifest_overlay.xml"
    android_dir = project_root / "android"
    build_dir = android_dir / "build"
    version_file = android_dir / ".build_version"

    template_zip = find_android_source_zip(template_zip_arg, godot_version)
    unpack_template(template_zip, build_dir, version_file, godot_version, clean)

    (android_dir / ".gdignore").write_text("", encoding="utf-8")

    copy_plugin_sources(plugin_dir, build_dir)
    merge_manifest(build_dir / "src" / "main" / "AndroidManifest.xml", overlay_manifest)
    verify_prepared_template(build_dir)
    version_file.write_text(f"{godot_version}\n", encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint for preparing the Godot Android Gradle build directory."""
    parser = argparse.ArgumentParser(
        description="Unpack Godot android_source.zip and overlay SpellRunUpdater plugin."
    )
    parser.add_argument("--project-root", default=".", help="Path to Godot project root.")
    parser.add_argument("--template-zip", default=None, help="Explicit path to android_source.zip.")
    parser.add_argument(
        "--godot-version",
        default=DEFAULT_GODOT_VERSION,
        help="Godot export template folder version.",
    )
    parser.add_argument(
        "--clean",
        action="store_true",
        help="Delete and re-extract android/build/ cleanly before overlaying.",
    )
    args = parser.parse_args(argv)
    prepare(Path(args.project_root).resolve(), args.template_zip, args.godot_version, args.clean)
    print("Prepared Gradle Android build template with SpellRunUpdater successfully.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
