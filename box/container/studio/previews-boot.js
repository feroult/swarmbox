// The Previews page's first script (previews.html loads it in <head>, so the CSP of the pages (gateway/studio.mjs) needs no inline script):
// - the Studio's theme from localStorage, before the first paint, with the matching theme-color;
// - in the Studio's Previews panel (?embed=1 inside a frame), body.embed, set once <body> exists and before previews.js runs
//   (the document turns "interactive" before its module scripts run).
(function () {
  try {
    var k = localStorage.getItem('swarmbox-herdr-theme');
    var b = {
      catppuccin: '#11111b',
      'purple-glow': '#0c0b10',
      'tokyo-night': '#16161e',
      nord: '#242933',
      'rose-pine': '#191724',
      'catppuccin-latte': '#eff1f5',
      'rose-pine-dawn': '#faf4ed',
      'tokyo-night-day': '#e6e7ed',
    };
    if (k && b[k]) {
      document.documentElement.dataset.theme = k;
      var m = document.querySelector('meta[name="theme-color"]');
      if (m) m.setAttribute('content', b[k]);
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
