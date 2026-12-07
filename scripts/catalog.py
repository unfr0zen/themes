#!/usr/bin/env python3
"""Validate theme source and update the repository marketplace."""
import argparse
import base64
import gzip
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "themes"
DIST = ROOT / "dist"
REF = (ROOT / "scripts/renderer-ref").read_text().strip()
SITE_URL = "https://unfr0zen.github.io/themes"
BLOB_URL = "https://ghcr.io/v2/unfr0zen/themes/blobs/sha256:"
RESERVED = {"common", "stock", ".marketplace"}
ID = re.compile(r"[a-z0-9][a-z0-9_-]{0,63}")
MEMBER = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")
LIMITS = {".lua": 256 * 1024, ".ttf": 8 * 1024 * 1024, ".otf": 8 * 1024 * 1024,
          ".png": 4 * 1024 * 1024, ".txt": 256 * 1024, ".md": 256 * 1024}
MAX_PACKAGE = 16 * 1024 * 1024
MAX_UNPACKED = 32 * 1024 * 1024
MAX_FILES = 256
# Home Assistant refuses a larger catalogue.
MAX_INDEX = 1024 * 1024
EMAIL = re.compile(r"[^@\s<>]{1,64}@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+")
VERSION = re.compile(r"(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def json_bytes(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def b64(value):
    return base64.b64encode(value).decode("ascii")


def paths(directory):
    files = []
    for path in directory.rglob("*"):
        relative = path.relative_to(directory)
        name = relative.as_posix()
        require(not path.is_symlink(), f"{path}: symlinks are not allowed")
        require(len(name.encode("ascii", errors="replace")) <= 200
                and all(MEMBER.fullmatch(part) for part in relative.parts), f"{path}: invalid path")
        if path.is_dir():
            continue
        require(path.is_file(), f"{path}: must be a regular file")
        if name == "metadata.json":
            continue
        require(path.suffix in LIMITS or path.name in {"LICENSE", "COPYING"},
                f"{path}: unsupported file type")
        require(path.stat().st_size <= LIMITS.get(path.suffix, 256 * 1024), f"{path}: file too large")
        # Verify names fit a standard ustar header.
        tarfile.TarInfo(name).tobuf(format=tarfile.USTAR_FORMAT)
        files.append(path)
    require(len(files) <= MAX_FILES, f"{directory}: too many files")
    require(sum(path.stat().st_size for path in files) <= MAX_UNPACKED,
            f"{directory}: theme is too large unpacked")
    return sorted(files, key=lambda path: path.relative_to(directory).as_posix())


def unique_fields(pairs):
    fields = {}
    for key, value in pairs:
        require(key not in fields, f"duplicate metadata field: {key}")
        fields[key] = value
    return fields


def text(value, where, limit):
    require(isinstance(value, str) and value == value.strip()
            and not any(ord(c) < 32 or ord(c) == 127 for c in value), f"{where}: invalid text")
    require(1 <= len(value.encode("utf-8")) <= limit, f"{where}: invalid length")


def person(value, where):
    """An author or contributor, as npm describes people: a name, and an email
    and a web page to reach them by."""
    require(isinstance(value, dict) and "name" in value and set(value) <= {"name", "email", "url"},
            f"{where}: expected a name, and optionally an email and a url")
    text(value["name"], f"{where} name", 120)
    if "email" in value:
        text(value["email"], f"{where} email", 254)
        require(EMAIL.fullmatch(value["email"]), f"{where}: invalid email")
    if "url" in value:
        text(value["url"], f"{where} url", 512)
        require(re.fullmatch(r"https://[^\s/?#]+(/[^\s]*)?", value["url"]), f"{where}: url must be https")


def translations(value, spec, where):
    """A theme's name and description in the Home Assistant card's other languages."""
    require(isinstance(value, dict) and value and set(value) <= set(spec["propertyNames"]["enum"]),
            f"{where}: translations are for {', '.join(spec['propertyNames']['enum'])}")
    fields = spec["additionalProperties"]["properties"]
    for language, texts in value.items():
        require(isinstance(texts, dict) and texts and set(texts) <= set(fields),
                f"{where}: {language} translation takes a name and a description")
        for field, text_value in texts.items():
            text(text_value, f"{where} {language} {field}", fields[field]["maxLength"])


def validate():
    schema = json.loads((ROOT / "metadata.schema.json").read_text())
    result = []
    for directory in sorted(SOURCE.iterdir()):
        require(directory.is_dir() and not directory.is_symlink(), f"{directory}: expected a theme directory")
        name = directory.name
        require(ID.fullmatch(name) and name not in RESERVED, f"{name}: invalid or reserved theme ID")
        files = paths(directory)
        metadata = json.loads((directory / "metadata.json").read_text(), object_pairs_hook=unique_fields)
        require(isinstance(metadata, dict) and set(schema["required"]) <= set(metadata) <= set(schema["properties"]),
                f"{name}: invalid metadata fields")
        for key, spec in schema["properties"].items():
            if key not in metadata:
                continue
            value = metadata[key]
            if "const" in spec:
                require(type(value) is int and value == spec["const"], f"{name}: invalid {key}")
            elif key == "translations":
                translations(value, spec, name)
            elif spec.get("$ref") == "#/$defs/person":
                person(value, f"{name}: {key}")
            elif spec.get("type") == "array":
                require(isinstance(value, list) and 0 < len(value) <= spec["maxItems"], f"{name}: invalid {key}")
                for item in value:
                    person(item, f"{name}: {key}")
            else:
                require(isinstance(value, str) and value == value.strip()
                        and not any(ord(c) < 32 or ord(c) == 127 for c in value),
                        f"{name}: invalid {key}")
                require(spec.get("minLength", 1) <= len(value.encode("utf-8")) <= spec.get("maxLength", 128),
                        f"{name}: invalid {key} length")
                if "pattern" in spec:
                    require(re.fullmatch(spec["pattern"], value), f"{name}: invalid {key}")
        require(metadata["id"] == name, f"{name}: metadata ID must match folder")
        require((directory / "theme.lua") in files, f"{name}: missing theme.lua")
        require((directory / "LICENSE") in files, f"{name}: missing LICENSE")
        for path in files:
            if path.suffix == ".lua":
                path.read_text(encoding="utf-8")
            if path.suffix == ".png":
                header = path.read_bytes()[:24]
                require(header[:16] == b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
                        and 0 < int.from_bytes(header[16:20], "big") <= 1024
                        and 0 < int.from_bytes(header[20:24], "big") <= 1024,
                        f"{path}: expected PNG with dimensions <= 1024")
        result.append((directory, metadata, files))
    require(bool(result), "catalog has no themes")
    return result


def validate_assets(themes):
    """Decode all packaged images and fonts, even those not used in a scene."""
    from PIL import Image, ImageFont

    for _, _, files in themes:
        for path in files:
            try:
                if path.suffix == ".png":
                    with Image.open(path) as image:
                        require(image.format == "PNG" and max(image.size) <= 1024, f"{path}: invalid PNG")
                        image.verify()
                    with Image.open(path) as image:
                        image.load()
                elif path.suffix in (".ttf", ".otf"):
                    ImageFont.truetype(str(path), size=16)
            except (OSError, SyntaxError, ValueError) as error:
                raise ValueError(f"{path}: invalid theme asset: {error}") from error



# Catalog labels and the corresponding scenes from the pinned renderer.
PREVIEWS = {"cooling": "cooling", "heating": "heating", "off": "off", "idle": "heat-idle"}


def preview_path(theme_id, state):
    return Path("previews") / theme_id / f"{state}.png"


def preview_url(theme_id, state, digest):
    return f"{SITE_URL}/{preview_path(theme_id, state).as_posix()}?v={digest[:32]}"


def package(directory, files):
    output = io.BytesIO()
    unpacked = 0
    with gzip.GzipFile(fileobj=output, filename="", mtime=0, mode="wb", compresslevel=9) as compressed:
        with tarfile.open(fileobj=compressed, mode="w", format=tarfile.USTAR_FORMAT) as archive:
            for path in files:
                data = path.read_bytes()
                unpacked += len(data)
                info = tarfile.TarInfo(path.relative_to(directory).as_posix())
                info.mode = 0o644
                info.size = len(data)
                archive.addfile(info, io.BytesIO(data))
    require(len(output.getvalue()) <= MAX_PACKAGE, f"{directory}: compressed package too large")
    return output.getvalue(), unpacked


def published(first_release=False):
    """The released catalogue on GitHub Pages. A missing one is an error, so
    that an unpublished site cannot lift every version floor, unless this is
    the first release."""
    try:
        with urllib.request.urlopen(f"{SITE_URL}/index.json", timeout=30) as response:
            data = response.read(MAX_INDEX + 1)
    except urllib.error.HTTPError as error:
        if error.code == 404 and first_release:
            return {"schema": 1, "themes": []}
        raise ValueError(f"cannot read the released catalogue (HTTP {error.code}); "
                         "pass --first-release only when none was ever published") from error
    require(len(data) <= MAX_INDEX, "released catalogue is too large")
    index = json.loads(data)
    require(isinstance(index, dict) and isinstance(index.get("themes"), list), "released catalogue is malformed")
    return index


def check_versions(themes, packages, index):
    """A theme's version only increases: a changed package needs a higher
    version than its release, and an unchanged one keeps the released version.
    A release named after its digest (MAJOR.MINOR.PATCH+digest) sets no floor."""
    released = {}
    for entry in index["themes"]:
        claims = json.loads(base64.b64decode(entry["manifest"], validate=True))
        released[entry["id"]] = (claims["version"], claims["sha256"])
    for (_, metadata, _), (data, _) in zip(themes, packages):
        theme_id, version = metadata["id"], metadata["version"]
        old_version, old_digest = released.get(theme_id, (None, None))
        if old_version is None or not VERSION.fullmatch(old_version):
            continue
        if hashlib.sha256(data).hexdigest() == old_digest:
            require(version == old_version,
                    f"{theme_id}: version {version} differs from released {old_version}, but the package is unchanged")
        else:
            require(tuple(map(int, version.split("."))) > tuple(map(int, old_version.split("."))),
                    f"{theme_id}: package changed; raise version {version} above released {old_version}")


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def circle_mask(size=480):
    """Supersample the display edge, then average pixel coverage (no ringing)."""
    from PIL import Image, ImageDraw

    scale = 8
    extent = size * scale
    mask = Image.new("L", (extent, extent))
    ImageDraw.Draw(mask).ellipse((0, 0, extent - 1, extent - 1), fill=255)
    return mask.resize((size, size), Image.Resampling.BOX)


def mask_preview(path, mask):
    """Leave RGB and original interior alpha untouched; clip the dial to a circle."""
    from PIL import Image, ImageChops

    with Image.open(path) as source:
        require(source.size == mask.size, f"renderer did not produce a 480x480 image: {path}")
        image = source.convert("RGBA")
    image.putalpha(ImageChops.multiply(image.getchannel("A"), mask))
    image.save(path, format="PNG")


def previews(themes, renderer):
    """Render every scene with the real pinned renderer in an isolated source tree."""
    validate_assets(themes)
    work = ROOT / ".work"
    work.mkdir(exist_ok=True)
    dest = DIST / "previews"
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    mask = circle_mask()
    with tempfile.TemporaryDirectory(dir=work) as tmp:
        checkout = Path(tmp) / "renderer"
        checkout.mkdir()
        with tempfile.TemporaryFile() as archive:
            run("git", "-C", str(renderer), "archive", REF, stdout=archive)
            archive.seek(0)
            with tarfile.open(fileobj=archive, mode="r:") as tar:
                tar.extractall(checkout, filter="data")
        catalog = checkout / "crates/nestlocal/themes"
        for bundled in catalog.iterdir():
            if bundled.is_dir() and bundled.name != "common":
                shutil.rmtree(bundled)
        env = dict(os.environ, CARGO_TARGET_DIR=str(work / "target"), TZ="UTC",
                   CARGO_PROFILE_RELEASE_LTO="false", CARGO_PROFILE_RELEASE_CODEGEN_UNITS="8",
                   THEME_PREVIEWS=str(dest))
        env.pop("THEME_SIGNING_KEY", None)
        cargo = ("cargo", "test", "--release", "--locked", "-p", "nestlocal-theme", "--no-default-features",
                 "--features", "luajit")
        tests = run(*cargo, "validate_catalog_themes", "--", "--ignored", "--list",
                    cwd=checkout, env=env, stdout=subprocess.PIPE, text=True).stdout
        require(any(line.endswith("::validate_catalog_themes: test") for line in tests.splitlines()),
                "pinned renderer does not expose the catalog validation suite")
        for directory, _, files in themes:
            theme = catalog / directory.name
            require(not theme.exists(), f"{directory.name}: collides with a renderer helper")
            for path in files:
                target = theme / path.relative_to(directory)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(path, target)
            theme_env = dict(env, THEME_PREVIEW_THEMES=directory.name, THEME_PREVIEW_ROOT=str(catalog))
            run(*cargo, "validate_catalog_themes", "--", "--ignored", "--nocapture", cwd=checkout, env=theme_env)
            run(*cargo, "previews", "--", "--ignored", cwd=checkout, env=theme_env)
            shutil.rmtree(theme)
            expected = [f"{directory.name}-{scene}{unit}.png"
                        for scene in ("heat-idle", "heating", "cooling", "range", "off", "rain", "storm",
                                      "snow", "dusk", "night", "night-rain", "dawn", "no-weather", "locked")
                        for unit in ("", "-f")]
            for filename in expected:
                path = dest / filename
                require(path.is_file(), f"renderer did not produce an image: {path}")
                mask_preview(path, mask)
    return dest


def build(themes, renderer=None, rendered=False, index=None, first_release=False):
    packages = [package(directory, files) for directory, _, files in themes]
    require(rendered or renderer is not None, "build requires --renderer or --rendered")
    check_versions(themes, packages, published(first_release) if index is None else index)
    key = base64.b64decode(os.environ["THEME_SIGNING_KEY"], validate=True)
    require(len(key) == 32, "THEME_SIGNING_KEY must encode a 32-byte Ed25519 seed")
    expected_public = base64.b64decode((ROOT / "release.pub").read_text().strip(), validate=True)
    require(len(expected_public) == 32, "release.pub must encode a 32-byte Ed25519 public key")
    dest = DIST / "previews" if rendered else previews(themes, renderer)
    site, archives = DIST / "site", DIST / "packages"
    entries = []
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        private = tmp / "key.der"
        # RFC 8410 PKCS#8 DER containing the Ed25519 seed.
        private.write_bytes(bytes.fromhex("302e020100300506032b657004220420") + key)
        private.chmod(0o600)
        public = run("openssl", "pkey", "-inform", "DER", "-in", str(private),
                     "-pubout", "-outform", "DER", capture_output=True).stdout
        require(public == bytes.fromhex("302a300506032b6570032100") + expected_public,
                "THEME_SIGNING_KEY does not match release.pub")
        for output in (site, archives):
            if output.exists():
                shutil.rmtree(output)
            output.mkdir(parents=True)
        for (_, metadata, _), (data, unpacked) in zip(themes, packages):
            theme_id = metadata["id"]
            digest = hashlib.sha256(data).hexdigest()
            version = metadata["version"]
            manifest = json_bytes({"schema": 1, "id": theme_id, "version": version,
                                   "api": 1, "size": len(data), "sha256": digest,
                                   "unpacked_size": unpacked})
            message = tmp / "manifest.json"
            message.write_bytes(manifest)
            sig = run("openssl", "pkeyutl", "-sign", "-rawin", "-keyform", "DER", "-inkey",
                      str(private), "-in", str(message), capture_output=True).stdout
            require(len(sig) == 64, "invalid Ed25519 signature")
            (archives / f"{theme_id}.tar.gz").write_bytes(data)
            preview_urls = {}
            for state, scene in PREVIEWS.items():
                source = dest / f"{theme_id}-{scene}.png"
                require(source.is_file(), f"missing renderer preview: {source}")
                image = source.read_bytes()
                require(image.startswith(b"\x89PNG\r\n\x1a\n") and image[16:24] == b"\x00\x00\x01\xe0" * 2,
                        f"invalid 480x480 renderer preview: {source}")
                relative = preview_path(theme_id, state)
                target = site / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(image)
                preview_urls[state] = preview_url(theme_id, state, digest)
            entry = {k: metadata[k] for k in ("id", "name", "author", "contributors", "license", "description",
                                              "translations")
                     if k in metadata}
            entry.update(version=version, preview=preview_urls["heating"], previews=preview_urls,
                         url=BLOB_URL + digest, manifest=b64(manifest), signature=b64(sig))
            entries.append(entry)
    index = json_bytes({"schema": 1, "themes": entries}) + b"\n"
    require(len(index) <= MAX_INDEX, "catalogue index exceeds what Home Assistant accepts")
    (site / "index.json").write_bytes(index)
    print(f"Marketplace site: {site}; package blobs: {archives}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("validate")
    versions = sub.add_parser("versions", help="check versions against the released catalogue")
    preview = sub.add_parser("previews")
    preview.add_argument("--renderer", type=Path, required=True, help="local pinned renderer checkout")
    generation = sub.add_parser("build")
    renders = generation.add_mutually_exclusive_group(required=True)
    renders.add_argument("--renderer", type=Path, help="local pinned renderer checkout")
    renders.add_argument("--rendered", action="store_true", help="use previews from the previews command")
    for command in (versions, generation):
        command.add_argument("--first-release", action="store_true", help="no catalogue has been published yet")
    args = parser.parse_args()
    themes = validate()
    if args.command == "validate":
        validate_assets(themes)
        for directory, _, files in themes:
            package(directory, files)
        print(f"Validated {len(themes)} themes")
    elif args.command == "versions":
        check_versions(themes, [package(directory, files) for directory, _, files in themes],
                       published(args.first_release))
        print(f"Versions of {len(themes)} themes only increase")
    elif args.command == "previews":
        print(f"Previews: {previews(themes, args.renderer.resolve())}")
    else:
        build(themes, args.renderer.resolve() if args.renderer else None, args.rendered,
              first_release=args.first_release)


if __name__ == "__main__":
    main()
