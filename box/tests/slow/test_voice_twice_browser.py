"""Speak twice in a row, in a real headless Chromium: the second recording must carry sound like the first.

The Studio's own voice.js runs against a fake microphone (Chromium's --use-fake-device-for-media-stream with a WAV file looped as the
input). The box's voice is stood in for by the page itself (an init script answers /voice/v1 and measures every WAV
the page posts), so what is asserted is what the browser records: each posted WAV has seconds of audio and a level above silence.

Needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets it) and skips with a reason without hc, node or chromium.
"""
import math
import os
import struct
import sys
import tempfile
import unittest
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
ROUNDS = 3
SPEAK_SECONDS = 1.5

# the page's stand-in for voice-v1: it says that Whisper runs on a CPU; every posted WAV is measured (peak and RMS of its 16-bit samples)
STUB = """
(() => {
  try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); localStorage.setItem('swarmbox-voice-engine', 'box'); } catch (_) {}
  window.__posts = [];
  const real = window.fetch.bind(window);
  const json = (o) => new Response(JSON.stringify(o), { status: 200, headers: { 'Content-Type': 'application/json' } });
  window.fetch = async (url, opts) => {
    const u = typeof url === 'string' ? url : url.url;
    if (u === '/voice/v1') return json({ ready: true, recognizer: 'whisper', runs_on: 'cpu', language: 'en', vocabulary: '' });
    if (u === '/voice/v1/transcriptions') {
      const buf = await opts.body.arrayBuffer();
      const v = new DataView(buf);
      let peak = 0, sum = 0;
      const n = (buf.byteLength - 44) >> 1;
      for (let i = 0; i < n; i++) { const x = v.getInt16(44 + i * 2, true) / 32768; peak = Math.max(peak, Math.abs(x)); sum += x * x; }
      window.__posts.push({ bytes: buf.byteLength, seconds: n / 16000, peak, rms: Math.sqrt(sum / Math.max(1, n)) });
      return json({ text: '', confidence: null });   // nobody spoke: a tone
    }
    return real(url, opts);
  };
})();
"""


def tone(path, seconds=3, rate=48000):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(12000 * math.sin(2 * math.pi * 440 * i / rate))) for i in range(int(seconds * rate))))


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class SpeakTwice(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.mkdtemp(prefix="swarmbox-test-voice-")
        cls.wav = os.path.join(cls.dir, "mic.wav")
        tone(cls.wav)
        cls.stack = studio_support.StudioStack(tabs=("alpha",), browser_args=(
            "--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream", "--use-file-for-fake-audio-capture=" + cls.wav))
        try:
            cls.stack.start()
        except BaseException:
            cls.stack.stop()
            raise
        cls.addClassCleanup(cls.stack.stop)

    def test_every_recording_carries_sound(self):
        page = self.stack.browser.new_page(1280, 860)
        self.addCleanup(page.close)
        page.add_init_script(STUB)
        page.navigate(self.stack.url + "/")
        page.wait_for("!!document.querySelector('#terminal .xterm')", 20, "the Studio to mount a terminal")
        page.wait_for("document.getElementById('btn-mic') && !!document.getElementById('btn-mic').offsetParent", 10, "the mic button")
        posts = []
        for n in range(1, ROUNDS + 1):
            # the stack runs no Sysop, which turns the mic off: it is turned on again for the tap
            page.eval("(() => { const b = document.getElementById('btn-mic'); b.disabled = false; b.click(); })()")
            page.wait_for("document.getElementById('app').dataset.voiceState === 'recording'", 10, "recording %d to start" % n)
            page.eval("new Promise((r) => setTimeout(r, %d))" % int(SPEAK_SECONDS * 1000))
            page.eval("document.getElementById('btn-desktop-rec-send').click()")
            page.wait_for("window.__posts.length === %d" % n, 15, "recording %d to be posted" % n)
            page.wait_for("document.getElementById('app').dataset.voiceState === 'idle'", 10, "the state to return to idle after %d" % n)
            posts = page.eval("window.__posts")
            print("round %d: %s" % (n, posts[-1]), file=sys.stderr)
        for n, p in enumerate(posts, 1):
            self.assertGreater(p["seconds"], SPEAK_SECONDS * 0.6, "recording %d is too short: %s" % (n, p))
            self.assertGreater(p["rms"], 0.01, "recording %d is silent: %s" % (n, p))


if __name__ == "__main__":
    unittest.main()
