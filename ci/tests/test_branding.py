import importlib.util
from pathlib import Path
import plistlib
import tempfile
import unittest
import zipfile
import struct
import zlib

spec = importlib.util.spec_from_file_location('ayugram_branding', Path(__file__).resolve().parents[1] / 'ayugram_branding.py')
branding = importlib.util.module_from_spec(spec)
spec.loader.exec_module(branding)


class BrandingArtifactTests(unittest.TestCase):
    def ipa(self, path, name='AyuGram', icons=True, images=True, correct_size=True, optimized=False, official=True):
        info = {'CFBundleDisplayName': name}
        keys = branding.AYU_ICONS + (branding.OFFICIAL_ICONS if official else [])
        if icons:
            alternates = {key: {'CFBundleIconFiles': sorted([key] + (branding.small_icon_names(key) if key.startswith('Ayu') else []))} for key in keys}
            if official:
                # rules_apple lists every image name found in the .alticon folder.
                alternates['BlueIcon'] = {'CFBundleIconFiles': ['BlueIcon', 'BlueIconIpad', 'BlueNotificationIcon']}
            info['CFBundleIcons'] = {'CFBundleAlternateIcons': alternates}
        with zipfile.ZipFile(path, 'w') as archive:
            archive.writestr('Payload/Telegram.app/Info.plist', plistlib.dumps(info))
            if images:
                for key in keys:
                    files = [(key + '@' + str(scale) + 'x.png', size) for scale, size in [(2, 120), (3, 180)]]
                    if key.startswith('Ayu'):
                        files += branding.small_icon_images(key)
                    for filename, size in files:
                        def chunk(kind, data):
                            return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
                        width = size if correct_size else 1
                        image = b'\x89PNG\r\n\x1a\n'
                        if optimized:
                            image += chunk(b'CgBI', b'\x50\x00\x20\x06')
                        image += chunk(b'IHDR', struct.pack('>IIBBBBB', width, size, 8, 2, 0, 0, 0))
                        image += chunk(b'IDAT', zlib.compress(b'\x00' * ((width * 3 + 1) * size))) + chunk(b'IEND', b'')
                        archive.writestr('Payload/Telegram.app/' + filename, image)
        return path

    def test_expected_branding(self):
        with tempfile.TemporaryDirectory() as tmp:
            branding.verify_branding_ipa(self.ipa(Path(tmp) / 'app.ipa'))

    def test_missing_alternates_fail_delivery(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError, 'alternate icons'):
                branding.verify_branding_ipa(self.ipa(Path(tmp) / 'app.ipa', icons=False))

    def test_wrong_display_name_fails_delivery(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError, 'display name'):
                branding.verify_branding_ipa(self.ipa(Path(tmp) / 'app.ipa', name='Swiftgram'))

    def test_declared_but_missing_icon_images_fail_delivery(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError, 'Missing alternate icon image'):
                branding.verify_branding_ipa(self.ipa(Path(tmp) / 'app.ipa', images=False))

    def test_incorrect_icon_dimensions_fail_delivery(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError, 'Invalid alternate icon image'):
                branding.verify_branding_ipa(self.ipa(Path(tmp) / 'app.ipa', correct_size=False))

    def test_apple_optimized_png_icon_headers(self):
        with tempfile.TemporaryDirectory() as tmp:
            branding.verify_branding_ipa(self.ipa(Path(tmp) / 'app.ipa', optimized=True))

    def test_missing_notification_sizes_fail_delivery(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = self.ipa(Path(tmp) / 'app.ipa')
            stripped = Path(tmp) / 'stripped.ipa'
            with zipfile.ZipFile(path) as source, zipfile.ZipFile(stripped, 'w') as target:
                for item in source.namelist():
                    if 'AyuRedNotification@3x' not in item:
                        target.writestr(item, source.read(item))
            with self.assertRaisesRegex(ValueError, 'Missing alternate icon image'):
                branding.verify_branding_ipa(stripped)

    def test_missing_telegram_icons_fail_delivery(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError, 'Telegram alternate icons'):
                branding.verify_branding_ipa(self.ipa(Path(tmp) / 'app.ipa', official=False))
