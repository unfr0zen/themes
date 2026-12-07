import base64
import gzip
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import shutil
import tarfile
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

import catalog


class CatalogTests(unittest.TestCase):
    def test_deterministic_package_and_metadata(self):
        for directory, metadata, files in catalog.validate():
            with self.subTest(theme=metadata["id"]):
                first, size = catalog.package(directory, files)
                second, _ = catalog.package(directory, files)
                self.assertEqual(first, second)
                with tarfile.open(fileobj=io.BytesIO(gzip.decompress(first)), mode="r:") as archive:
                    members = archive.getmembers()
                    self.assertEqual(sum(m.size for m in members), size)
                    self.assertEqual([m.name for m in members], sorted(m.name for m in members))
                    self.assertNotIn("metadata.json", archive.getnames())
                    self.assertIn("theme.lua", archive.getnames())
                    for member in members:
                        self.assertTrue(member.isfile())
                        self.assertEqual(member.mtime, 0)
                        self.assertEqual(member.mode, 0o644)
                        self.assertEqual(member.uid, 0)
                        self.assertEqual(member.gid, 0)
                        self.assertEqual(archive.extractfile(member).read(),
                                         (directory / member.name).read_bytes())
                self.assertEqual(metadata["id"], directory.name)

    def test_reject_unsafe_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            (directory / ".hidden").write_text("hidden")
            with self.assertRaisesRegex(ValueError, "invalid path"):
                catalog.paths(directory)
            (directory / ".hidden").unlink()
            (directory / "link.lua").symlink_to("/etc/passwd")
            with self.assertRaisesRegex(ValueError, "symlinks"):
                catalog.paths(directory)
            (directory / "link.lua").unlink()
            (directory / "run.sh").write_text("unsupported")
            with self.assertRaisesRegex(ValueError, "unsupported file"):
                catalog.paths(directory)

    def test_source_versions_are_plain_major_minor_patch(self):
        directory, metadata, _ = catalog.validate()[0]
        for _, theme, _ in catalog.validate():
            self.assertRegex(theme["version"], r"^\d+\.\d+\.\d+$")
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "themes"
            source.mkdir()
            destination = source / directory.name
            shutil.copytree(directory, destination)
            shutil.copyfile(catalog.ROOT / "metadata.schema.json", root / "metadata.schema.json")
            with patch.object(catalog, "ROOT", root), patch.object(catalog, "SOURCE", source):
                for version in ("1.0.0+0123456789abcdef", "v1.0.0", "1.0", "01.0.0", "1.0.0-beta"):
                    with self.subTest(version=version):
                        (destination / "metadata.json").write_text(json.dumps(dict(metadata, version=version)))
                        with self.assertRaisesRegex(ValueError, "invalid version"):
                            catalog.validate()
                (destination / "metadata.json").write_text(
                    json.dumps({k: v for k, v in metadata.items() if k != "version"}))
                with self.assertRaisesRegex(ValueError, "invalid metadata fields"):
                    catalog.validate()

    def test_required_theme_files_and_metadata(self):
        _, metadata, _ = catalog.validate()[0]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "themes"
            directory = source / metadata["id"]
            directory.mkdir(parents=True)
            shutil.copyfile(catalog.ROOT / "metadata.schema.json", root / "metadata.schema.json")
            lua = directory / "theme.lua"
            license_file = directory / "LICENSE"
            manifest = directory / "metadata.json"
            lua.write_text("return {}")
            license_file.write_text("example license")
            manifest.write_text(json.dumps(metadata))
            with patch.object(catalog, "ROOT", root), patch.object(catalog, "SOURCE", source):
                self.assertEqual(len(catalog.validate()), 1)
                for field, value, error in (
                    ("schema", True, "invalid schema"),
                    ("api", 2, "invalid api"),
                    ("id", "another-theme", "metadata ID must match folder"),
                    ("name", "", "invalid name length"),
                    ("author", "Author Name", "author: expected a name"),
                    ("author", {"name": "author\nname"}, "author name: invalid text"),
                    ("author", {"name": "A", "phone": "1"}, "author: expected a name"),
                    ("author", {"name": "A", "email": "not an email"}, "author: invalid email"),
                    ("author", {"name": "A", "url": "http://example.com"}, "author: url must be https"),
                    ("contributors", [], "invalid contributors"),
                    ("contributors", [{"email": "a@example.com"}], "contributors: expected a name"),
                    ("translations", {"xx": {"name": "X"}}, "translations are for"),
                    ("translations", {"de": {}}, "de translation takes a name and a description"),
                    ("translations", {"de": {"title": "X"}}, "de translation takes a name and a description"),
                    ("translations", {"de": {"name": "x" * 65}}, "de name: invalid length"),
                    ("description", "x" * 513, "invalid description length"),
                    ("license", 123, "invalid license"),
                ):
                    with self.subTest(field=field):
                        manifest.write_text(json.dumps(dict(metadata, **{field: value})))
                        with self.assertRaisesRegex(ValueError, error):
                            catalog.validate()
                people = {"author": {"name": "Ada", "email": "ada@example.com", "url": "https://example.com/ada"},
                          "contributors": [{"name": "Grace"}, {"name": "Linus", "email": "linus@example.org"}]}
                manifest.write_text(json.dumps(dict(metadata, **people)))
                self.assertEqual(catalog.validate()[0][1]["contributors"][1]["email"], "linus@example.org")
                manifest.write_text(json.dumps(metadata))
                for path in (lua, license_file):
                    with self.subTest(path=path.name):
                        contents = path.read_bytes()
                        path.unlink()
                        with self.assertRaisesRegex(ValueError, f"missing {path.name}"):
                            catalog.validate()
                        path.write_bytes(contents)
                lua.write_bytes(bytes([255]))
                with self.assertRaises(UnicodeDecodeError):
                    catalog.validate()

    def test_duplicate_metadata_fields_are_rejected(self):
        with self.assertRaisesRegex(ValueError, "duplicate metadata field"):
            json.loads('{"id":"sample","id":"other"}', object_pairs_hook=catalog.unique_fields)

    def test_all_package_assets_are_decodable(self):
        themes = catalog.validate()
        catalog.validate_assets(themes)
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            image = directory / "valid.png"
            Image.new("RGBA", (16, 16), (20, 40, 60, 255)).save(image)
            catalog.validate_assets([(directory, {}, [image])])
            invalid = directory / "truncated.png"
            invalid.write_bytes(image.read_bytes()[:24])
            with self.assertRaisesRegex(ValueError, "invalid theme asset"):
                catalog.validate_assets([(directory, {}, [invalid])])
            invalid.write_bytes(image.read_bytes()[:-12])
            with self.assertRaisesRegex(ValueError, "invalid theme asset"):
                catalog.validate_assets([(directory, {}, [invalid])])
            font = directory / "broken.ttf"
            font.write_bytes(b"invalid font")
            with self.assertRaisesRegex(ValueError, "invalid theme asset"):
                catalog.validate_assets([(directory, {}, [font])])

    def test_package_limits(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            lua = directory / "theme.lua"
            lua.write_bytes(b"return {}")
            with patch.object(catalog, "MAX_FILES", 0):
                with self.assertRaisesRegex(ValueError, "too many files"):
                    catalog.paths(directory)
            with patch.object(catalog, "MAX_UNPACKED", 1):
                with self.assertRaisesRegex(ValueError, "too large unpacked"):
                    catalog.paths(directory)
            with patch.object(catalog, "MAX_PACKAGE", 1):
                with self.assertRaisesRegex(ValueError, "compressed package too large"):
                    catalog.package(directory, [lua])

    def test_package_bytes_do_not_drift_with_the_toolchain(self):
        # A different gzip or tar implementation would change every released
        # digest and demand a version bump for unchanged themes.
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            (directory / "theme.lua").write_bytes(b"return {api = 1}\n")
            (directory / "LICENSE").write_bytes(b"MIT\n")
            data, _ = catalog.package(directory, [directory / "LICENSE", directory / "theme.lua"])
        self.assertEqual(hashlib.sha256(data).hexdigest(),
                         "4aa185895559c7dc9919a2a2108edf136e285c94afc67c91ab4104cecbed2d13")

    def test_released_catalogue_must_exist_and_fit(self):
        import urllib.error

        def missing(*args, **kwargs):
            raise urllib.error.HTTPError(catalog.SITE_URL, 404, "Not Found", {}, None)

        with patch.object(catalog.urllib.request, "urlopen", missing):
            with self.assertRaisesRegex(ValueError, "first-release"):
                catalog.published()
            self.assertEqual(catalog.published(first_release=True), {"schema": 1, "themes": []})

        class Response(io.BytesIO):
            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

        for body, error in ((b" " * (catalog.MAX_INDEX + 1), "too large"), (b'{"schema": 1}', "malformed")):
            with self.subTest(error=error), patch.object(catalog.urllib.request, "urlopen",
                                                         lambda *a, body=body, **k: Response(body)):
                with self.assertRaisesRegex(ValueError, error):
                    catalog.published()

    def test_versions_only_increase_from_the_released_catalogue(self):
        def release(version, data):
            claims = {"version": version, "sha256": hashlib.sha256(data).hexdigest()}
            return {"themes": [{"id": "dial", "manifest": catalog.b64(json.dumps(claims).encode())}]}

        def check(version, data, index):
            catalog.check_versions([(None, {"id": "dial", "version": version}, None)], [(data, 0)], index)

        released, changed = b"released package", b"changed package"
        check("0.1.0", released, release("0.1.0", released))
        check("0.1.1", changed, release("0.1.0", released))
        check("1.0.0", changed, release("0.9.9", released))
        check("0.1.0", changed, {"themes": []})
        # Digest-named releases from before versions are no floor.
        check("0.1.0", changed, release("1.0.0+" + "a" * 32, released))
        check("0.1.0", released, release("1.0.0+" + "a" * 32, released))
        with self.assertRaisesRegex(ValueError, "package changed; raise version 0.1.0 above released 0.1.0"):
            check("0.1.0", changed, release("0.1.0", released))
        with self.assertRaisesRegex(ValueError, "raise version 0.9.0 above released 0.10.0"):
            check("0.9.0", changed, release("0.10.0", released))
        with self.assertRaisesRegex(ValueError, "differs from released 0.1.0, but the package is unchanged"):
            check("0.2.0", released, release("0.1.0", released))
        with self.assertRaisesRegex(ValueError, "differs from released 0.2.0"):
            check("0.1.0", released, release("0.2.0", released))

    def test_round_preview_preserves_pixels_and_existing_alpha(self):
        mask = catalog.circle_mask()
        self.assertEqual(mask.size, (480, 480))
        self.assertEqual(mask.getpixel((240, 240)), 255)
        corners = [(0, 0), (0, 479), (479, 0), (479, 479)]
        for point in corners:
            self.assertEqual(mask.getpixel(point), 0)
        # A coverage sample between 0 and 255 proves the edge is anti-aliased.
        edge = next((x, y) for y in range(480) for x in range(480)
                    if 64 <= mask.getpixel((x, y)) <= 192)

        rgba = Image.new("RGBA", (480, 480), (12, 200, 81, 137))
        rgba.putpixel((200, 200), (240, 4, 13, 0))
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "preview.png"
            rgba.save(path)
            catalog.mask_preview(path, mask)
            with Image.open(path) as clipped:
                self.assertEqual(clipped.mode, "RGBA")
                self.assertEqual(clipped.size, rgba.size)
                # Clipping never changes color channels, including pixels
                # already partially transparent or fully transparent.
                self.assertEqual(clipped.convert("RGB").tobytes(), rgba.convert("RGB").tobytes())
                self.assertEqual(clipped.getpixel((240, 240)), rgba.getpixel((240, 240)))
                self.assertEqual(clipped.getpixel((200, 200)), rgba.getpixel((200, 200)))
                for point in corners:
                    self.assertEqual(clipped.getpixel(point)[3], 0)
                self.assertEqual(clipped.getpixel(edge)[3], 137 * mask.getpixel(edge) // 255)

    def test_round_preview_converts_rgb_to_rgba(self):
        mask = catalog.circle_mask()
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "rgb.png"
            rgb = Image.new("RGB", (480, 480), (30, 60, 90))
            rgb.save(path)
            catalog.mask_preview(path, mask)
            with Image.open(path) as clipped:
                self.assertEqual(clipped.mode, "RGBA")
                self.assertEqual(clipped.getchannel("A").tobytes(), mask.tobytes())
                self.assertEqual(clipped.convert("RGB").tobytes(), rgb.tobytes())

    def test_signed_index(self):
        # RFC 8032 test vector: only for tests, never used for release signing.
        seed = bytes.fromhex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
        public_key = bytes.fromhex("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")
        themes = catalog.validate()
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            dist = root / "dist"
            previews = dist / "previews"
            previews.mkdir(parents=True)
            (root / "README.md").write_text("# Community themes\n")
            # Signing consumes preview artifacts, rendering is exercised separately in CI.
            header = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR" + b"\x00\x00\x01\xe0" * 2
            for _, metadata, _ in themes:
                for scene in catalog.PREVIEWS.values():
                    (previews / f"{metadata['id']}-{scene}.png").write_bytes(
                        header + f"{metadata['id']}:{scene}".encode())
            (root / "release.pub").write_text(catalog.b64(public_key))
            with patch.object(catalog, "ROOT", root), patch.object(catalog, "DIST", dist), \
                    patch.dict(os.environ, {"THEME_SIGNING_KEY": catalog.b64(seed)}):
                catalog.build(themes, rendered=True, index={"themes": []})
            site, packages = dist / "site", dist / "packages"
            index = json.loads((site / "index.json").read_bytes())
            self.assertEqual(index["schema"], 1)
            self.assertEqual(len(list(site.glob("previews/*/*.png"))), 4 * len(themes))
            self.assertEqual(len(list(packages.glob("*.tar.gz"))), len(themes))
            self.assertEqual(list(site.rglob("*.tar.gz")), [])
            self.assertEqual([entry["id"] for entry in index["themes"]],
                             [metadata["id"] for _, metadata, _ in themes])
            public = root / "public.der"
            public.write_bytes(bytes.fromhex("302a300506032b6570032100") + public_key)
            for entry in index["themes"]:
                manifest = base64.b64decode(entry["manifest"], validate=True)
                claims = json.loads(manifest)
                data = (packages / f"{entry['id']}.tar.gz").read_bytes()
                message = root / "manifest.json"
                signature = root / "signature"
                message.write_bytes(manifest)
                signature.write_bytes(base64.b64decode(entry["signature"], validate=True))
                subprocess.run(["openssl", "pkeyutl", "-verify", "-rawin", "-pubin",
                                "-keyform", "DER", "-inkey", str(public),
                                "-in", str(message), "-sigfile", str(signature)],
                               check=True, capture_output=True)
                self.assertEqual(claims["id"], entry["id"])
                self.assertEqual(claims["version"], entry["version"])
                self.assertEqual(claims["size"], len(data))
                self.assertEqual(claims["sha256"], hashlib.sha256(data).hexdigest())
                digest = hashlib.sha256(data).hexdigest()
                self.assertEqual(entry["version"], next(m["version"] for _, m, _ in themes if m["id"] == entry["id"]))
                self.assertEqual(entry["url"], catalog.BLOB_URL + digest)
                self.assertEqual(entry["preview"], entry["previews"]["heating"])
                self.assertEqual(set(entry["previews"]), set(catalog.PREVIEWS))
                for state, scene in catalog.PREVIEWS.items():
                    relative = catalog.preview_path(entry["id"], state)
                    self.assertEqual(entry["previews"][state], f"{catalog.SITE_URL}/{relative.as_posix()}?v={digest[:32]}")
                    self.assertEqual((site / relative).read_bytes(), header + f"{entry['id']}:{scene}".encode())
                with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as archive:
                    self.assertEqual(claims["unpacked_size"], sum(m.size for m in archive))
            # Renderer or metadata changes do not affect signed package identity.
            entry = index["themes"][0]
            original_package = (packages / f"{entry['id']}.tar.gz").read_bytes()
            (previews / f"{entry['id']}-heating.png").write_bytes(header + b"refreshed")
            directory, metadata, files = themes[0]
            changed = [(directory, dict(metadata, description="Updated description"), files), *themes[1:]]
            with patch.object(catalog, "ROOT", root), patch.object(catalog, "DIST", dist), \
                    patch.dict(os.environ, {"THEME_SIGNING_KEY": catalog.b64(seed)}):
                catalog.build(changed, rendered=True, index={"themes": []})
            self.assertEqual((packages / f"{entry['id']}.tar.gz").read_bytes(), original_package)
            self.assertEqual((site / catalog.preview_path(entry["id"], "heating")).read_bytes(), header + b"refreshed")
            refreshed = json.loads((site / "index.json").read_bytes())["themes"][0]
            self.assertEqual(refreshed["signature"], entry["signature"])
            self.assertEqual(refreshed["manifest"], entry["manifest"])
            self.assertEqual(refreshed["description"], "Updated description")
            self.assertEqual((root / "README.md").read_text(), "# Community themes\n")

            # Removing source cleans stale site assets and package build files;
            # restoring its identical bytes recreates its same GHCR identity.
            with patch.object(catalog, "ROOT", root), patch.object(catalog, "DIST", dist), \
                    patch.dict(os.environ, {"THEME_SIGNING_KEY": catalog.b64(seed)}):
                catalog.build(themes[1:], rendered=True, index={"themes": []})
                self.assertNotIn(entry["id"], [item["id"] for item in json.loads(
                    (site / "index.json").read_bytes())["themes"]])
                self.assertFalse((packages / f"{entry['id']}.tar.gz").exists())
                self.assertFalse((site / "previews" / entry["id"]).exists())
                catalog.build(themes, rendered=True, index={"themes": []})
            restored = json.loads((site / "index.json").read_bytes())["themes"][0]
            self.assertEqual(entry["url"], restored["url"])
            self.assertEqual(entry["manifest"], restored["manifest"])
            self.assertEqual(entry["signature"], restored["signature"])


if __name__ == "__main__":
    unittest.main()
