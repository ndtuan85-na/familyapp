"""Check PWA install resources and deployment-relative URLs without real data."""
import json
import re
import struct
import sys
import unittest
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin

ROOT = Path(sys.argv.pop(1)) if len(sys.argv) > 1 else Path('web')
class Head(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.tags = []
        self.feed(html)
    def handle_starttag(self, tag, attrs):
        self.tags.append((tag, dict(attrs)))

class PwaContract(unittest.TestCase):
    def setUp(self):
        self.manifest = json.loads((ROOT / 'manifest.json').read_text())
        self.html = (ROOT / 'index.html').read_text()
        self.tags = Head(self.html).tags

    def test_install_scope(self):
        origin = 'https://example.test/familyapp/manifest.json'
        for field in ('id', 'scope', 'start_url'):
            self.assertEqual(urljoin(origin, self.manifest[field]), 'https://example.test/familyapp/')
        self.assertEqual(self.manifest['display'], 'standalone')
        self.assertIn('<base href=', self.html)
        self.assertTrue(any(tag == 'link' and attrs.get('rel') == 'manifest' and attrs.get('href') == 'manifest.json' for tag, attrs in self.tags))
        self.assertTrue(any(tag == 'meta' and attrs.get('name') == 'viewport' and 'viewport-fit=cover' in attrs.get('content', '') for tag,attrs in self.tags))

    def test_icon_dimensions(self):
        files = [(i['src'], int(i['sizes'].split('x')[0])) for i in self.manifest['icons']]
        files += [('icons/apple-touch-icon.png', 180), ('favicon.png', 32)]
        for name, size in files:
            with self.subTest(name=name):
                data = (ROOT / name).read_bytes()
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                self.assertEqual(struct.unpack('>II', data[16:24]), (size, size))
        self.assertTrue(any(tag == 'link' and attrs.get('rel') == 'apple-touch-icon' and attrs.get('href') == 'icons/apple-touch-icon.png' for tag,attrs in self.tags))

    def test_release_and_update(self):
        version = re.search(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)', Path('pubspec.yaml').read_text(), re.M)
        info = json.loads((ROOT / 'familyapp-version.json').read_text())
        self.assertEqual(info['version'], version.group(1))
        self.assertEqual(info['build'], int(version.group(2)))
        self.assertIn(info['version'], Path('lib/app_update_web.dart').read_text())
        self.assertIn('familyapp-update.js', self.html)
        self.assertIn("cache: 'no-store'", (ROOT / 'familyapp-update.js').read_text())
        self.assertIn('flutter_bootstrap.js', self.html)

if __name__ == '__main__':
    unittest.main(verbosity=2)
