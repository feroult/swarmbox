// The page of an address that nobody has: the gateway gives it with a 404.
import { applyI18n } from './app/i18n.js';
import { followTheme } from './app/page-theme.js';

followTheme();
applyI18n(document);
let address = location.pathname;
try { address = decodeURIComponent(address); } catch (_) { /* as it came */ }
document.getElementById('lost-address').textContent = address;
