// The previews of the box as this page reaches them (contracts/box-v1, group `previews`): at home by their addresses there, at the port this page came by;
// from outside by the public ones. The previews page, the toolbar's badge and the links of the Studio share it.

const LOOPBACK = new Set(['localhost', '127.0.0.1', '[::1]', '0.0.0.0']);
export const isLoopback = (host) => LOOPBACK.has(host);
export const isHome = (host) => LOOPBACK.has(host) || host.endsWith('.localhost');

function atPort(url, port) {
  const u = new URL(url);
  u.port = port;
  return u.href;
}

/** { inPanel, domains, previews }: `inPanel`: a preview lets this page show it in a frame. */
export function previewsHere(state, loc = location) {
  return {
    inPanel: loc.hostname === 'localhost' || loc.hostname === '127.0.0.1' || state.hosts.includes(loc.hostname),
    domains: state.domains.map((d) => d.name),
    previews: state.previews.map((p) => ({ ...p, urls: { ...p.urls, local: isHome(loc.hostname) ? p.urls.local.map((u) => atPort(u, loc.port)) : p.urls.local } })),
  };
}

/** The address a preview opens at from here. */
export const addressHere = ({ urls }, loc = location) => (isHome(loc.hostname) ? urls.local[0] : urls.public[0]) || urls.local[0] || '';
