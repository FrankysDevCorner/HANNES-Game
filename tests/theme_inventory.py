"""Check the six shipped theme files and matching actor resources, offline."""
import base64
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'hannes_assets'
EXAMPLES = ROOT / 'docs/examples/themes'
THEMES = ('Ember-Vale', 'Deadwood', 'Frost-Relay', 'Rust-County', 'Sunny-Shores', 'Signal-Ridge')
ROLES = set('relay battery weapon ammo medkit food water wood camp campfire survey_marker'.split())


def gltf(blob):
    magic, version, size, length, kind = struct.unpack_from('<4sIII4s', blob)
    if (magic, version, size, kind) != (b'glTF', 2, len(blob), b'JSON'):
        raise ValueError('bad GLB header')
    return json.loads(blob[20:20+length])


class Coverage(unittest.TestCase):
    def test_inventory(self):
        catalog = json.loads((ASSETS / 'catalog.json').read_bytes())['assets']
        keys = {row['id'] for row in catalog if row['role'] != 'actor'} | {'crate'}
        self.assertEqual(len(keys), 117)
        actors = set()
        for theme in THEMES:
            with self.subTest(theme=theme):
                raw = (EXAMPLES / (theme + '.hannespack')).read_bytes()
                self.assertLessEqual(len(raw), 12 * 1024**2)
                p = json.loads(raw)
                self.assertEqual((p['format'], p['version'], p['author'], p['id'], p['design']),
                                 ('hannes-asset-pack', 3, 'HANNES Game', theme.lower(), theme.lower()))
                models = {'local:' + m['id']: m for m in p['models']}
                self.assertEqual(len(models), len(p['models']))
                self.assertEqual(set(p['replacements']), keys)
                self.assertEqual(set(p['replacements'].values()), set(models))
                self.assertEqual(len(models), len(keys))
                self.assertEqual(set(p['roles']), ROLES)
                for ref in list(p['roles'].values()) + [p['replacements']['crate']]:
                    self.assertEqual(models[ref]['category'], 'Props')
                pools = p['vegetation']
                self.assertEqual(len(pools), 10)
                refs = [ref for pool in pools.values() for ref in pool]
                self.assertEqual(len(refs), 63)
                self.assertEqual(set(refs), {k for k,m in models.items() if m['category'] != 'Props'})
                for category, pool in pools.items():
                    self.assertTrue(1 <= len(pool) <= 16)
                    for ref in pool:
                        self.assertEqual(models[ref]['category'], category)
                for m in models.values():
                    data = gltf(base64.b64decode(m['glb'], validate=True))
                    self.assertTrue(data['meshes'])
                    self.assertFalse(data.get('skins'))
                if theme == 'Signal-Ridge':
                    seed = json.loads((ROOT / 'tools/signal-ridge-seed.json').read_bytes())
                    self.assertIn('CC0', p['notice'])
                    for m in seed['models']:
                        self.assertEqual(models['local:'+m['id']]['glb'], m['glb'])
                prefix = '' if theme == 'Ember-Vale' else theme.lower() + '-'
                for kind in ('Ranger', 'Wanderer'):
                    blob = (ASSETS / 'runtime' / (prefix + kind + '.bin')).read_bytes()
                    actors.add(blob)
                    data = gltf(blob)
                    self.assertEqual(len(data['skins'][0]['joints']), 11)
                    self.assertEqual(len(data['animations']), 6)
        self.assertEqual(len(actors), 12)


if __name__ == '__main__':
    unittest.main()
