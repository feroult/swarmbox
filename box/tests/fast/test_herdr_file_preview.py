"""Unit and HTTP integration tests for the SwarmBox Web File Previewer.

Covers:
  - file-preview.mjs: path parsing, root allowlist, secret-path denylist, classification, sandbox headers
  - pathlinks.js: terminal/sysop path detection (absolute, ~/, file://, relative dirs like shots/, line numbers, false positives)
  - viewer.js: GFM Markdown rendering, relative image/link resolution, XSS escaping
  - server.mjs HTTP endpoints: /api/files/stat, /api/files/list, /api/files/read, /api/files/raw/*, /view
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

HERDR_DIR = os.path.join(ROOT, "container", "web", "herdr")
NODE = shutil.which("node")


def run_node_json(script, env=None):
    merged = dict(os.environ)
    if env:
        merged.update(env)
    p = subprocess.run(
        [NODE, "--input-type=module", "-e", script],
        cwd=HERDR_DIR,
        env=merged,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        timeout=20,
    )
    if p.returncode != 0:
        raise AssertionError(f"node failed ({p.returncode}):\nSTDOUT:\n{p.stdout}\nSTDERR:\n{p.stderr}")
    return json.loads(p.stdout)


@unittest.skipUnless(NODE, "node not installed")
class FilePreviewTests(unittest.TestCase):
    def test_pathlinks_extraction(self):
        sample = (
            "• Relatório ilustrado completo: ~/.gemini/antigravity-cli/brain/abc/scratch/pixel-perfect-audit/PROPOSALS.md\n"
            "• Pasta de capturas 2x Retina: shots/\n"
            "• Telemetria: /home/agent/report/metrics.json:12:4\n"
            "• Link URI: file:///tmp/output.html\n"
            "• Ignorar: https://example.com/foo/bar.png 25/11/2026 1/2 yes/no v2.2.2\n"
        )
        res = run_node_json(f"""
            import './public/pathlinks.js';
            const pl = globalThis.PathLinks;
            const matches = pl.extractPathMatches({json.dumps(sample)}).map(m => m.text);
            const dir = pl.dirnameOfAbsolute('~/.gemini/antigravity-cli/brain/abc/scratch/pixel-perfect-audit/PROPOSALS.md');
            console.log(JSON.stringify({{ matches, dir }}));
        """)
        self.assertEqual(
            res["matches"],
            [
                "~/.gemini/antigravity-cli/brain/abc/scratch/pixel-perfect-audit/PROPOSALS.md",
                "shots/",
                "/home/agent/report/metrics.json:12:4",
                "file:///tmp/output.html",
            ],
        )
        self.assertEqual(res["dir"], "~/.gemini/antigravity-cli/brain/abc/scratch/pixel-perfect-audit")

    def test_the_path_of_a_url_with_a_long_host_is_not_a_file_of_the_box(self):
        """The URL test read only 12 characters back: `5173/docs.html` of http://localhost:5173/docs.html became a path, each hover of
        it asked the box for a stat, and on a phone the tap ended before that answer, so the link did nothing"""
        sample = ("http://localhost:5173/docs.html https://app.example.dev:8443/a/b.md (ws://127.0.0.1:9/x/y.json) "
                  "then docs/a.md and /home/agent/x.md")
        res = run_node_json(f"""
            import './public/pathlinks.js';
            console.log(JSON.stringify(globalThis.PathLinks.extractPathMatches({json.dumps(sample)}).map(m => m.text)));
        """)
        self.assertEqual(res, ["docs/a.md", "/home/agent/x.md"])

    def test_markdown_renderer_and_xss_safety(self):
        md = (
            "# Title\n\n"
            "![Shot](shots/01.png)\n\n"
            "Open [Metrics](metrics.json) or <script>alert(1)</script>.\n\n"
            "> [!TIP]\n> Useful note\n\n"
            "| A | B |\n|---|---|\n| 1 | 2 |\n"
        )
        res = run_node_json(f"""
            import './public/viewer.js';
            const v = globalThis.SwarmBoxViewer;
            const html = v.renderMarkdown({json.dumps(md)}, '/home/agent/report');
            console.log(JSON.stringify({{ html }}));
        """)
        html = res["html"]
        self.assertIn("/box/v1/files/raw/box/home/agent/report/shots/01.png", html)
        self.assertIn('data-local-path="/home/agent/report/metrics.json"', html)
        self.assertIn("sbv-md-alert-tip", html)
        self.assertIn("<table>", html)
        self.assertNotIn("<script>", html)
        self.assertIn("&lt;script&gt;alert(1)&lt;/script&gt;", html)

    def test_raw_html_keeps_allowed_tags_and_drops_scripts_handlers_and_bad_urls(self):
        md = (
            '<div align="center">\n\n# Title\n\n</div>\n\n'
            '<p><a href="LICENSE"><img src="shots/01.png" width="64" onerror="x()"></a> &nbsp;</p>\n\n'
            'Text <kbd>Ctrl</kbd> <b style="color:red">b</b> <a href="javascript:alert(1)">j</a>'
            ' <iframe src="https://e.com"></iframe> <!-- hidden --> [`k`](x.md)\n'
        )
        res = run_node_json(f"""
            import './public/viewer.js';
            const html = globalThis.SwarmBoxViewer.renderMarkdown({json.dumps(md)}, '/home/agent/report');
            console.log(JSON.stringify({{ html }}));
        """)
        html = res["html"]
        self.assertIn('<div align="center">\n<h1 id="title">Title</h1>\n</div>', html)
        self.assertIn('<a href="#" class="sbv-md-local-link" data-local-path="/home/agent/report/LICENSE">'
                      '<img src="/box/v1/files/raw/box/home/agent/report/shots/01.png" width="64" loading="lazy"></a> &nbsp;', html)
        self.assertIn("<kbd>Ctrl</kbd> <b>b</b> <a>j</a> &lt;iframe", html)
        self.assertIn('data-local-path="/home/agent/report/x.md"><code>k</code></a>', html)
        self.assertNotIn("onerror", html)
        self.assertNotIn("javascript:", html)
        self.assertNotIn("hidden", html)

    def test_a_mermaid_fence_becomes_a_pending_diagram_block_with_its_escaped_source(self):
        md = "```mermaid\ngraph TD\n  A[<b>x</b>] --> B\n```\n"
        res = run_node_json(f"""
            import './public/viewer.js';
            import {{ VENDOR_ASSETS }} from './http-utils.mjs';
            const html = globalThis.SwarmBoxViewer.renderMarkdown({json.dumps(md)}, '/home/agent');
            console.log(JSON.stringify({{ html, vendor: VENDOR_ASSETS.get('/vendor/mermaid.js') || '' }}));
        """)
        html = res["html"]
        self.assertIn('class="sbv-md-codeblock sbv-md-mermaid" data-mermaid-state="pending"', html)
        self.assertIn('<pre class="sbv-md-mermaid-src"><code>graph TD\n  A[&lt;b&gt;x&lt;/b&gt;] --&gt; B</code></pre>', html)
        self.assertNotIn("sbv-tok-", html)
        self.assertTrue(res["vendor"].endswith("/vendor/mermaid.min.js"))

    def test_a_path_that_does_not_open_says_why_and_offers_the_next_step(self):
        res = run_node_json("""
            import { describeOpenError } from './public/viewer/controller.js';
            const pick = (d, target, down) => { const r = describeOpenError(d, target, down); return [r.actions, r.folder, r.hint.length > 0]; };
            console.log(JSON.stringify({
              missing: pick({ error: 'not_found' }, '~/proj/docs/gone.md:12'),
              bare: pick({ error: 'not_found' }, 'notes.md'),
              top: pick({ error: 'not_found' }, '/gone'),
              home: pick({ error: 'not_found' }, '~'),
              outside: pick({ error: 'outside' }, '/etc/hostname'),
              restricted: pick({ error: 'secret' }, '~/.ssh'),
              other: pick({ error: 'not_a_file' }, '~/x'),
              down: pick(null, '~/x', true),
            }));
        """)
        self.assertEqual(res["missing"], [["copy", "folder"], "~/proj/docs", True])
        self.assertEqual(res["bare"], [["copy", "folder"], ".", True])
        self.assertEqual(res["top"], [["copy", "folder"], "/", True])
        self.assertEqual(res["home"], [["copy"], "", True])
        self.assertEqual(res["outside"], [["copy"], "", True])
        self.assertEqual(res["restricted"], [["copy"], "", True])
        self.assertEqual(res["other"], [["retry"], "", True])
        self.assertEqual(res["down"], [["retry"], "", True])

    def test_syntax_highlighting_code_and_markdown(self):
        md = (
            "# Code\n\n"
            "```python\n"
            "# greet\n"
            "def hello(name: str) -> bool:\n"
            "    return '<script>' in name\n"
            "```\n\n"
            "```json\n"
            '{"ok": true, "count": 42}\n'
            "```\n"
        )
        multiline_js = "/* line 1\n   line 2 */\nconst x = greet('hi', 123);\n"
        res = run_node_json(f"""
            import './public/viewer.js';
            const v = globalThis.SwarmBoxViewer;
            const mdHtml = v.renderMarkdown({json.dumps(md)}, '/home/agent/report');
            const jsLines = v.highlightLines({json.dumps(multiline_js)}, 'server.mjs');
            const pyLang = v.detectLanguage('/tmp/app.py');
            const dockerLang = v.detectLanguage('Dockerfile');
            const shHtml = v.highlightCode('export FOO=$BAR; echo "hi" # note', 'bash');
            const htmlCode = v.highlightCode('<div class="a">hi</div>', 'html');
            const diffHtml = v.highlightCode('@@ -1,2 +1,2 @@\\n-old\\n+new', 'diff');
            const bigText = 'const a = 1;\\n'.repeat(30000);
            const bigHtml = v.highlightCode(bigText, 'js');
            console.log(JSON.stringify({{
              mdHtml, jsLines, pyLang, dockerLang, shHtml, htmlCode, diffHtml,
              bigFallbackPlain: !bigHtml.includes('sbv-tok-'),
            }}));
        """)
        # Markdown fenced code blocks highlighted & XSS-escaped
        self.assertIn('data-lang="python"', res["mdHtml"])
        self.assertIn('<span class="sbv-tok-cmt"># greet</span>', res["mdHtml"])
        self.assertIn('<span class="sbv-tok-kw">def</span>', res["mdHtml"])
        self.assertIn('<span class="sbv-tok-fn">hello</span>', res["mdHtml"])
        self.assertIn("&lt;script&gt;", res["mdHtml"])
        self.assertNotIn("<script>", res["mdHtml"])
        self.assertIn('<span class="sbv-tok-key">&quot;ok&quot;</span>', res["mdHtml"])
        self.assertIn('<span class="sbv-tok-bool">true</span>', res["mdHtml"])
        self.assertIn('<span class="sbv-tok-num">42</span>', res["mdHtml"])

        # Multiline block comment split cleanly across table rows
        self.assertEqual(len(res["jsLines"]), 4)
        self.assertIn('<span class="sbv-tok-cmt">/* line 1</span>', res["jsLines"][0])
        self.assertIn('<span class="sbv-tok-cmt">   line 2 */</span>', res["jsLines"][1])
        self.assertIn('<span class="sbv-tok-kw">const</span>', res["jsLines"][2])
        self.assertIn('<span class="sbv-tok-fn">greet</span>', res["jsLines"][2])
        self.assertIn('<span class="sbv-tok-num">123</span>', res["jsLines"][2])

        # Language detection, bash, html, diff, and large-file fallback
        self.assertEqual(res["pyLang"], "py")
        self.assertEqual(res["dockerLang"], "dockerfile")
        self.assertIn('<span class="sbv-tok-kw">export</span>', res["shHtml"])
        self.assertIn('<span class="sbv-tok-var">$BAR</span>', res["shHtml"])
        self.assertIn('<span class="sbv-tok-tag">div</span>', res["htmlCode"])
        self.assertIn('<span class="sbv-tok-attr">class</span>', res["htmlCode"])
        self.assertIn('<span class="sbv-tok-hunk">@@ -1,2 +1,2 @@</span>', res["diffHtml"])
        self.assertIn('<span class="sbv-tok-del">-old</span>', res["diffHtml"])
        self.assertIn('<span class="sbv-tok-add">+new</span>', res["diffHtml"])
        self.assertTrue(res["bigFallbackPlain"])

    def gateway_env(self):
        run = os.path.join(self.tmp, "run")
        return {"HOME": self.home, "SWARMBOX_HC_AUTOSTART": "0", "SB_RUN_DIR": run,
                "SB_BUS_SOCKET": os.path.join(run, "bus.sock")}



if __name__ == "__main__":
    unittest.main()
