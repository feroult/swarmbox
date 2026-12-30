// Which port each preview address goes to, as the core tells it (contracts/box-v1, `previews/routes`): kept here, because every request asks. It is read
// again when the core says that it changed, and when an address is not known (it may have been shared a moment ago).
const NONE = { ports: [], domains: [], hosts: [], flat: [] };
function shaped(o) {
  const splitAt = (h) => ({ label: h.slice(0, h.indexOf('.')), parent: h.slice(h.indexOf('.') + 1) });
  return {
    ports: new Set(o.ports.map((p) => p.port)), doors: new Map(o.ports.filter((p) => p.door).map((p) => [p.port, p.door])), names: new Map(o.ports.filter((p) => p.name).map((p) => [p.name, p.port])),
    domains: new Set(['localhost', ...o.domains]), studio: new Set(o.hosts), flat: new Map(o.flat.map((h) => [h, splitAt(h)])),
  };
}

/** `read()`: the state of previews/routes. `now()`: { ports, doors, names, domains, studio, flat }; `known()`: whether the core said it once. */
export function createPreviewRoutes({ read }) {
  let routes = shaped(NONE);
  let known = false;
  let reading = null;
  const refresh = () => (reading ||= read().then((o) => { routes = shaped(o); known = true; }, () => {}).finally(() => { reading = null; }));
  return {
    now: () => routes,
    known: () => known,
    /** Reads them now. What is being read already may be from before: it is read once more, once for all who ask meanwhile. */
    read: () => (reading ? reading.then(refresh) : refresh()),
  };
}
