"""Multi-line terminal URL and path link reassembly (public/app/terminal-links.js).

Covers xterm soft-wraps, herdr-core attach hydration hard-wraps, and coding-agent TUI
hard-wraps (Antigravity, Claude Code, Codex, OpenCode): indented paragraphs, bullet and
numbered lists, hanging indents, box borders, Markdown tables, 3-line URLs, split file
extensions (`.ht` + `ml`), wide Unicode prefixes, wrapped `file:///` and local paths,
and false-positive guards (consecutive URLs, prose after a complete URL, list items,
horizontal rules).

Runs public/app/terminal-links.js under Node against the real @xterm/headless package.
Run: python3 tests/fast/test_terminal_links.py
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

WEB = os.path.join(ROOT, "container", "web", "herdr")
STUDIO = os.path.join(ROOT, "container", "studio")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "@xterm", "headless"))]

HARNESS = r"""
import xt from '@xterm/headless';
import './pathlinks.js';
import { findWrappedUrlLinks, buildWrappedPathRun } from './terminal-links.js';

async function screen(text, cols = 100, rows = 30) {
  const t = new xt.Terminal({ cols, rows, scrollback: 500, allowProposedApi: true });
  await new Promise((r) => t.write(text, r));
  return t;
}

const out = {};

// 1. Native xterm soft-wrap (isWrapped === true)
{
  const t = await screen('See https://preview-abc.trycloudflare.com/reports/2026-12-21/index.html for details', 60);
  out.softRow1 = findWrappedUrlLinks(t, 1);
  out.softRow2 = findWrappedUrlLinks(t, 2);
}

// 2. Hydration hard-wrap (explicit \r\n at terminal right edge, col 0 continuation)
{
  const line1 = 'See https://preview-abc.trycloudflare.com/reports/2026-12-21'; // 60 cols
  const line2 = '/index.html for details';
  const t = await screen(`${line1}\r\n${line2}`, 60);
  out.hardRow1 = findWrappedUrlLinks(t, 1);
  out.hardRow2 = findWrappedUrlLinks(t, 2);
}

// 3. Antigravity TUI indented paragraph wrapping at an internal width (e.g. col 80 in a 140-col terminal)
{
  const t = await screen(
    '  Aqui está o relatório:\r\n' +
    '  https://preview-abc123.trycloudflare.com/projects/swarmbox/reports/2026/index\r\n' +
    '  .html\r\n',
    140,
  );
  out.tuiDotHtmlRow2 = findWrappedUrlLinks(t, 2);
  out.tuiDotHtmlRow3 = findWrappedUrlLinks(t, 3);
}

// 4. TUI wrap right after `/` in a wide terminal
{
  const t = await screen(
    '  Veja o relatório:\r\n' +
    '  https://preview-abc123.trycloudflare.com/projects/swarmbox/reports/2026-12-21/\r\n' +
    '  pixel-audit-report.html\r\n',
    140,
  );
  out.tuiSlashRow2 = findWrappedUrlLinks(t, 2);
  out.tuiSlashRow3 = findWrappedUrlLinks(t, 3);
}

// 5. Split extension across lines (`.ht` + `ml`) with trailing prose
{
  const t = await screen(
    '  Abra https://preview-abc123.trycloudflare.com/projects/swarmbox/index.ht\r\n' +
    '  ml e veja os resultados.\r\n',
    140,
  );
  out.splitExtRow1 = findWrappedUrlLinks(t, 1);
  out.splitExtRow2 = findWrappedUrlLinks(t, 2);
}

// 6. Mid-segment wrap with `.html` on line 2 and trailing prose
{
  const t = await screen(
    '  Acesse https://preview-abc123.trycloudflare.com/projects/swarmbox/rep\r\n' +
    '  ort.html para ver tudo.\r\n',
    140,
  );
  out.midSegRow1 = findWrappedUrlLinks(t, 1);
  out.midSegRow2 = findWrappedUrlLinks(t, 2);
}

// 7. Bullet list, numbered list, and hanging URL indent
{
  const t = await screen(
    '  • https://preview-abc.trycloudflare.com/reports/2026-12-21/dashboard\r\n' +
    '    /index.html\r\n' +
    '\r\n' +
    '  1. https://preview-abc.trycloudflare.com/reports/2026-12-21/metrics\r\n' +
    '     /summary.html\r\n' +
    '\r\n' +
    '  Preview: https://preview-abc.trycloudflare.com/reports/2026-12-21/app\r\n' +
    '           /live.html\r\n',
    120,
  );
  out.bullet = findWrappedUrlLinks(t, 1);
  out.numbered = findWrappedUrlLinks(t, 5);
  out.hanging = findWrappedUrlLinks(t, 8);
}

// 8. Box borders (with and without inner padding) and Markdown table cell
{
  const t = await screen(
    '┌──────────────────────────────────────────────────────────┐\r\n' +
    '│ https://preview-abc.trycloudflare.com/reports/2026/index │\r\n' +
    '│ .html                                                    │\r\n' +
    '└──────────────────────────────────────────────────────────┘\r\n' +
    '│ Preview │ https://preview-abc.trycloudflare.com/reports/in │\r\n' +
    '│         │ dex.html                                         │\r\n' +
    '│https://preview-abc.trycloudflare.com/reports/2026/tight│\r\n' +
    '│.html                                                   │\r\n',
    100,
  );
  out.boxRow2 = findWrappedUrlLinks(t, 2);
  out.boxRow3 = findWrappedUrlLinks(t, 3);
  out.tableRow5 = findWrappedUrlLinks(t, 5);
  out.tableRow6 = findWrappedUrlLinks(t, 6);
  out.tightBox = findWrappedUrlLinks(t, 7);
}

// 9. 3-line wrapped URL (e.g. OAuth / query string)
{
  const t = await screen(
    '  https://accounts.google.com/o/oauth2/v2/auth?client_id=1234567890-abcdef\r\n' +
    '  ghijklmnop.apps.googleusercontent.com&redirect_uri=http%3A%2F%2F127.0.0.\r\n' +
    '  1%3A8085%2Foauth2callback&response_type=code&scope=openid\r\n',
    120,
  );
  out.threeLine1 = findWrappedUrlLinks(t, 1);
  out.threeLine2 = findWrappedUrlLinks(t, 2);
  out.threeLine3 = findWrappedUrlLinks(t, 3);
}

// 10. Markdown link wrapping across two lines (closing `)` must be excluded)
{
  const t = await screen(
    '  Veja [o relatório](https://preview-abc.trycloudflare.com/reports/2026/in\r\n' +
    '  dex.html) agora.\r\n',
    120,
  );
  out.markdownLink = findWrappedUrlLinks(t, 2);
}

// 11. Wide Unicode characters (CJK / emoji) before wrapped URL: exact 1-based cell columns
{
  const t = await screen(
    '中文 https://preview-abc.trycloudflare.com/reports/2026-12-21/index\r\n' +
    '.html',
    80,
  );
  out.wideChar = findWrappedUrlLinks(t, 1);
}

// 12. Narrow phone viewport (42 cols)
{
  const t = await screen(
    '  https://preview-abc.trycloudflare.com/\r\n' +
    '  reports/index.html',
    42,
  );
  out.phone = findWrappedUrlLinks(t, 1);
}

// 13. Scheme split (`https://` + host, `https:` + `//host`), TLD split, `:port` split, and bare-segment after `/`
{
  const t = await screen(
    '  Link: https://\r\n' +
    '  example.com/report.html\r\n' +
    '\r\n' +
    '  Link: https:\r\n' +
    '  //example.com/other.html\r\n' +
    '\r\n' +
    '  https://my-long-preview-subdomain-12345.trycloud\r\n' +
    '  flare.com\r\n' +
    '\r\n' +
    '  https://my-long-preview-subdomain-12345.example.com\r\n' +
    '  :8080/index.html\r\n' +
    '\r\n' +
    '  Veja o preview em https://brave-tiger-4291.trycloudflare.com/some/long/\r\n' +
    '  dashboard\r\n',
    140,
  );
  out.schemeSlash = findWrappedUrlLinks(t, 1);
  out.schemeColon = findWrappedUrlLinks(t, 4);
  out.tldSplit = findWrappedUrlLinks(t, 7);
  out.portSplit = findWrappedUrlLinks(t, 10);
  out.bareSegAfterSlash = findWrappedUrlLinks(t, 13);
}

// 14. Two URLs where first is single-line and second wraps
{
  const t = await screen(
    '  Compare https://a.example.com and https://preview-abc.trycloudflare.com/in\r\n' +
    '  dex.html\r\n',
    120,
  );
  out.twoUrlsOneWraps = findWrappedUrlLinks(t, 1);
}

// 15. Wrapped `file:///` and local paths via buildWrappedPathRun + PathLinks
{
  const t = await screen(
    '  Relatório: file:///home/agent/.local/share/swarmbox/worktrees/swarmbox/index\r\n' +
    '  .html\r\n' +
    '\r\n' +
    '│ /home/agent/.gemini/antigravity-cli/brain/abc/scratch/report │\r\n' +
    '│ .html                                                        │\r\n' +
    '\r\n' +
    '  /home/agent/first.html\r\n' +
    '  /home/agent/second.html\r\n',
    140,
  );
  const pl = globalThis.PathLinks;
  const r1 = buildWrappedPathRun(t.buffer.active, 1, 140);
  const r2 = buildWrappedPathRun(t.buffer.active, 4, 140);
  const r3 = buildWrappedPathRun(t.buffer.active, 6, 140);
  out.wrappedFileUri = pl.extractPathMatches(r1.logical).map((m) => ({
    text: m.text,
    start: r1.posForOffset(m.start, false),
    end: r1.posForOffset(m.end, true),
  }));
  out.wrappedBoxPath = pl.extractPathMatches(r2.logical).map((m) => ({
    text: m.text,
    start: r2.posForOffset(m.start, false),
    end: r2.posForOffset(m.end, true),
  }));
  out.separatePaths = pl.extractPathMatches(r3.logical).map((m) => m.text);
}

// 16. False-positive guards: NONE of these may produce a wrapped multi-row URL
{
  const t = await screen(
    '  https://a.example.com/first.html\r\n' +
    '  https://b.example.com/second.html\r\n' +
    '\r\n' +
    '  https://example.com/\r\n' +
    '  Clique acima para abrir o relatório.\r\n' +
    '\r\n' +
    '  Abra o preview em https://example.com/reports/2026-12/index.html\r\n' +
    '  e veja os resultados completos.\r\n' +
    '\r\n' +
    '  Open https://example.com/reports/2026-12/index.html\r\n' +
    '  and then click the button.\r\n' +
    '\r\n' +
    '  Veja https://example.com/very/long/path/to/the/report/page\r\n' +
    '  - outro item da lista\r\n' +
    '\r\n' +
    '  Veja https://example.com/very/long/path/to/the/report/page\r\n' +
    '  ──────────────────────────────────────────────────────────\r\n' +
    '\r\n' +
    '  Single line: https://example.com/only-one-line.html\r\n',
    70,
  );
  out.fpConsecutiveUrls = findWrappedUrlLinks(t, 1);
  out.fpShortUrlProse = findWrappedUrlLinks(t, 4);
  out.fpCompleteHtmlPtProse = findWrappedUrlLinks(t, 7);
  out.fpCompleteHtmlEnProse = findWrappedUrlLinks(t, 10);
  out.fpBulletAfterUrl = findWrappedUrlLinks(t, 13);
  out.fpRuleAfterUrl = findWrappedUrlLinks(t, 16);
  out.fpSingleLine = findWrappedUrlLinks(t, 19);
}

console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and @xterm/headless")
class TerminalLinksTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-termlinks.")
        os.symlink(MODULES[0], os.path.join(cls.tmp, "node_modules"))
        shutil.copyfile(os.path.join(STUDIO, "app", "terminal-links.js"), os.path.join(cls.tmp, "terminal-links.js"))
        shutil.copyfile(os.path.join(STUDIO, "pathlinks.js"), os.path.join(cls.tmp, "pathlinks.js"))
        with open(os.path.join(cls.tmp, "package.json"), "w") as f:
            f.write('{"type":"module"}\n')
        with open(os.path.join(cls.tmp, "run.mjs"), "w") as f:
            f.write(HARNESS)
        p = subprocess.run(["node", "run.mjs"], cwd=cls.tmp, capture_output=True, text=True, timeout=30)
        if p.returncode != 0:
            raise AssertionError(f"harness failed ({p.returncode}):\n{p.stdout}\n{p.stderr}")
        cls.got = json.loads(p.stdout)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_soft_wrap_and_hydration_hard_wrap_reassemble_full_url_from_either_row(self):
        want = "https://preview-abc.trycloudflare.com/reports/2026-12-21/index.html"
        for key in ("softRow1", "softRow2", "hardRow1", "hardRow2"):
            with self.subTest(key=key):
                links = self.got[key]
                self.assertEqual(len(links), 1, links)
                self.assertEqual(links[0]["text"], want)
                self.assertEqual(links[0]["range"], {"start": {"x": 5, "y": 1}, "end": {"x": 11, "y": 2}})

    def test_antigravity_tui_indented_wraps_reassemble_from_either_row(self):
        self.assertEqual(self.got["tuiDotHtmlRow2"], self.got["tuiDotHtmlRow3"])
        self.assertEqual(
            self.got["tuiDotHtmlRow2"][0]["text"],
            "https://preview-abc123.trycloudflare.com/projects/swarmbox/reports/2026/index.html",
        )
        self.assertEqual(
            self.got["tuiDotHtmlRow2"][0]["range"],
            {"start": {"x": 3, "y": 2}, "end": {"x": 7, "y": 3}},
        )

        self.assertEqual(self.got["tuiSlashRow2"], self.got["tuiSlashRow3"])
        self.assertEqual(
            self.got["tuiSlashRow2"][0]["text"],
            "https://preview-abc123.trycloudflare.com/projects/swarmbox/reports/2026-12-21/pixel-audit-report.html",
        )

        self.assertEqual(self.got["splitExtRow1"], self.got["splitExtRow2"])
        self.assertEqual(
            self.got["splitExtRow1"][0]["text"],
            "https://preview-abc123.trycloudflare.com/projects/swarmbox/index.html",
        )
        self.assertEqual(
            self.got["splitExtRow1"][0]["range"],
            {"start": {"x": 8, "y": 1}, "end": {"x": 4, "y": 2}},
        )

        self.assertEqual(self.got["midSegRow1"], self.got["midSegRow2"])
        self.assertEqual(
            self.got["midSegRow1"][0]["text"],
            "https://preview-abc123.trycloudflare.com/projects/swarmbox/report.html",
        )
        self.assertEqual(
            self.got["midSegRow1"][0]["range"],
            {"start": {"x": 10, "y": 1}, "end": {"x": 10, "y": 2}},
        )

    def test_lists_hanging_indent_boxes_tables_and_three_line_urls(self):
        self.assertEqual(
            self.got["bullet"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/2026-12-21/dashboard/index.html",
        )
        self.assertEqual(
            self.got["numbered"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/2026-12-21/metrics/summary.html",
        )
        self.assertEqual(
            self.got["hanging"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/2026-12-21/app/live.html",
        )

        self.assertEqual(self.got["boxRow2"], self.got["boxRow3"])
        self.assertEqual(
            self.got["boxRow2"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/2026/index.html",
        )
        self.assertEqual(self.got["tableRow5"], self.got["tableRow6"])
        self.assertEqual(
            self.got["tableRow5"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/index.html",
        )
        self.assertEqual(
            self.got["tightBox"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/2026/tight.html",
        )

        want_oauth = (
            "https://accounts.google.com/o/oauth2/v2/auth?client_id=1234567890-abcdef"
            "ghijklmnop.apps.googleusercontent.com&redirect_uri=http%3A%2F%2F127.0.0."
            "1%3A8085%2Foauth2callback&response_type=code&scope=openid"
        )
        self.assertEqual(self.got["threeLine1"], self.got["threeLine2"])
        self.assertEqual(self.got["threeLine2"], self.got["threeLine3"])
        self.assertEqual(self.got["threeLine1"][0]["text"], want_oauth)
        self.assertEqual(self.got["threeLine1"][0]["range"]["start"]["y"], 1)
        self.assertEqual(self.got["threeLine1"][0]["range"]["end"]["y"], 3)

    def test_markdown_wide_chars_phone_scheme_split_and_multiple_urls(self):
        self.assertEqual(
            self.got["markdownLink"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/2026/index.html",
        )
        # `中文` takes 4 terminal cells + 1 space = URL starts at 1-based column 6
        self.assertEqual(
            self.got["wideChar"][0]["text"],
            "https://preview-abc.trycloudflare.com/reports/2026-12-21/index.html",
        )
        self.assertEqual(self.got["wideChar"][0]["range"], {"start": {"x": 6, "y": 1}, "end": {"x": 5, "y": 2}})
        self.assertEqual(self.got["phone"][0]["text"], "https://preview-abc.trycloudflare.com/reports/index.html")
        self.assertEqual(self.got["schemeSlash"][0]["text"], "https://example.com/report.html")
        self.assertEqual(self.got["schemeColon"][0]["text"], "https://example.com/other.html")
        self.assertEqual(self.got["tldSplit"][0]["text"], "https://my-long-preview-subdomain-12345.trycloudflare.com")
        self.assertEqual(self.got["portSplit"][0]["text"], "https://my-long-preview-subdomain-12345.example.com:8080/index.html")
        self.assertEqual(self.got["bareSegAfterSlash"][0]["text"], "https://brave-tiger-4291.trycloudflare.com/some/long/dashboard")
        self.assertEqual(len(self.got["twoUrlsOneWraps"]), 1)
        self.assertEqual(
            self.got["twoUrlsOneWraps"][0]["text"],
            "https://preview-abc.trycloudflare.com/index.html",
        )

    def test_wrapped_file_uris_and_boxed_paths_reassemble_without_joining_separate_paths(self):
        self.assertEqual(
            self.got["wrappedFileUri"],
            [{
                "text": "file:///home/agent/.local/share/swarmbox/worktrees/swarmbox/index.html",
                "start": {"x": 14, "y": 1},
                "end": {"x": 7, "y": 2},
            }],
        )
        self.assertEqual(
            self.got["wrappedBoxPath"],
            [{
                "text": "/home/agent/.gemini/antigravity-cli/brain/abc/scratch/report.html",
                "start": {"x": 3, "y": 4},
                "end": {"x": 7, "y": 5},
            }],
        )
        self.assertEqual(self.got["separatePaths"], ["/home/agent/first.html"])

    def test_false_positives_are_never_joined(self):
        for key in (
            "fpConsecutiveUrls",
            "fpShortUrlProse",
            "fpCompleteHtmlPtProse",
            "fpCompleteHtmlEnProse",
            "fpBulletAfterUrl",
            "fpRuleAfterUrl",
            "fpSingleLine",
        ):
            with self.subTest(key=key):
                self.assertEqual(self.got[key], [], f"{key} falsely joined: {self.got[key]}")

    def test_wrapped_url_provider_is_registered_before_path_and_web_links_providers(self):
        with open(os.path.join(STUDIO, "app", "terminal.js"), encoding="utf-8") as f:
            src = f.read()
        wrapped = src.index("createWrappedUrlLinkProvider(term)")
        paths = src.index("createTerminalPathLinkProvider(term, address)")
        weblinks = src.index("new window.WebLinksAddon.WebLinksAddon(")
        self.assertLess(wrapped, paths)
        self.assertLess(paths, weblinks)


if __name__ == "__main__":
    unittest.main()
