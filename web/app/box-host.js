// hostFetch(url, init): boxFetch (box-call.js) for code that is not in the Studio's own script: the file viewer (a bundle of its own,
// with its own copy of each module) and the pages the Studio shows in its panel (the browser, the previews, the usage). They use the
// calls of the page that has the connection card, so that one card speaks for all: this page's, or that of the Studio around it.

function hostCalls() {
  if (typeof window === 'undefined') return null;
  if (window.SwarmBoxCalls) return window.SwarmBoxCalls;
  try {
    return window.parent && window.parent !== window ? window.parent.SwarmBoxCalls || null : null;
  } catch (_) {
    return null;   // framed by another origin
  }
}

export const inStudio = () => {
  const calls = hostCalls();
  return Boolean(calls) && calls !== window.SwarmBoxCalls;
};

/** What a person asked of the box: it waits for a box that is away. With no card anywhere it is fetch. */
export function hostFetch(url, init) {
  const calls = hostCalls();
  return calls ? calls.boxFetch(url, init) : fetch(url, init);
}
