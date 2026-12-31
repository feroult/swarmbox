// The first script of the pages that open on their own (previews.html and others load it in <head>, so the CSP of the pages (gateway/studio.mjs) needs no
// inline script):
// - the ground of the Studio's theme from localStorage, before the first paint; its other colors come with the page's module (app/page-theme.js);
// - in the Studio's Previews panel (?embed=1 inside a frame), body.embed, set once <body> exists and before the page's module runs
//   (the document turns "interactive" before its module scripts run).
(function () {
  try {
    var k = localStorage.getItem('swarmbox-herdr-theme');
    var dark = { catppuccin: '#11111b', 'purple-glow': '#0c0b10', 'tokyo-night': '#16161e', nord: '#242933', 'rose-pine': '#191724', obsidian: '#09090b' };
    var light = { 'catppuccin-latte': '#eff1f5', 'rose-pine-dawn': '#faf4ed', 'tokyo-night-day': '#e6e7ed', 'zinc-light': '#fcfcfd' };
    var ground = dark[k] || light[k];
    if (ground) {
      var root = document.documentElement;
      root.dataset.theme = k;
      root.dataset.colorScheme = light[k] ? 'light' : 'dark';
      root.style.setProperty('--bg', ground);
      root.style.colorScheme = root.dataset.colorScheme;
      var m = document.querySelector('meta[name="theme-color"]');
      if (m) m.setAttribute('content', ground);
    }
  } catch (_) {}
  if (!(new URLSearchParams(location.search).has('embed') && window.parent !== window)) return;
  var embed = function () { document.body.classList.add('embed'); };
  if (document.body) embed();
  else document.addEventListener('readystatechange', function once() {
    if (!document.body) return;
    document.removeEventListener('readystatechange', once);
    embed();
  });
})();
