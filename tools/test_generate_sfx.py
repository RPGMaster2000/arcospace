"""Verify committed audio sources without the offline synthesis dependencies."""

import array
import hashlib
import json
from pathlib import Path
import unittest
import wave


ROOT = Path(__file__).resolve().parents[1]
SFX_FOLDER = ROOT / 'assets/sound/sfx'
ENGINE_LOOP = 'engine_loop.wav'


class SoundAssetTests(unittest.TestCase):
    def test_catalog_sources_are_lossless_and_click_free(self):
        # stdlib-only check: CI does not need NumPy to validate existing assets.
        manifest = json.loads((SFX_FOLDER / 'manifest.json').read_text())
        self.assertEqual((manifest['events'], manifest['files']), (28, 44))
        one_shots = {entry['file'] for entry in manifest['assets']}
        self.assertEqual(len(one_shots), manifest['files'])
        self.assertEqual({path.name for path in SFX_FOLDER.glob('*.wav')}, one_shots | {ENGINE_LOOP})
        self.assertEqual(manifest['total_bytes'], sum((SFX_FOLDER / name).stat().st_size for name in one_shots))
        catalog = (ROOT / 'resources/audio/sound_catalog.tres').read_text()
        for entry in manifest['assets']:
            with self.subTest(file=entry['file']):
                path = SFX_FOLDER / entry['file']
                self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), entry['sha256'])
                with wave.open(str(path)) as wav:
                    self.assertEqual((wav.getnchannels(), wav.getsampwidth(), wav.getframerate()), (1, 2, 48000))
                    data = array.array('h', wav.readframes(wav.getnframes()))
                self.assertEqual(data[0], 0)
                self.assertEqual(data[-1], 0)
                self.assertLess(max(map(abs, data)), 14745)
                self.assertIn('res://assets/sound/sfx/' + path.name, catalog)
                self.assertIn('compress/mode=0', path.with_suffix('.wav.import').read_text())

    def test_engine_loop_is_lossless_and_wraps_smoothly(self):
        source = SFX_FOLDER / ENGINE_LOOP
        self.assertEqual(hashlib.sha256(source.read_bytes()).hexdigest(),
                         'e471c0166f62163de5f60002f39008463fe7f83cb0057bf424330c7fb66d211f')
        with wave.open(str(source)) as wav:
            self.assertEqual((wav.getnchannels(), wav.getsampwidth(), wav.getframerate()), (1, 2, 24000))
            self.assertEqual(wav.getnframes(), 48000)
            samples = array.array('h', wav.readframes(wav.getnframes()))
        wrap_step = samples[0] - samples[-1]
        self.assertLess(abs(wrap_step), 512)
        self.assertLess(abs(wrap_step - (samples[1] - samples[0])), 16)
        self.assertLess(abs(wrap_step - (samples[-1] - samples[-2])), 16)
        self.assertIn('res://assets/sound/sfx/' + source.name,
                      (ROOT / 'resources/audio/sound_catalog.tres').read_text())
        self.assertIn('compress/mode=0', source.with_suffix('.wav.import').read_text())


if __name__ == '__main__':
    unittest.main()
