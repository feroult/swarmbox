// The Usage page's first script (usage.html loads it at the top of <body>, so the CSP of the pages (gateway/studio.mjs) needs no inline script):
// in the Studio's Usage panel (?embed=1 inside a frame), body.embed before anything is painted.
if (new URLSearchParams(location.search).has('embed') && window.parent !== window) document.body.classList.add('embed');
