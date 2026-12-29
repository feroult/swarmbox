// The picture of a tab of the box's browser: the socket of the client joined to the DevTools of Chromium, which it speaks by itself.
import net from 'node:net';

// Chromium refuses who comes with an Origin, which keeps every web page off its port: that, and who the person is, stay here
const OURS = /^(host|origin|cookie|authorization|referer|forwarded|x-.*|cf-.*|swarmbox-.*)$/i;

/** `browser()`: { port } of it, running. */
export function joinPicture({ tab, req, socket, head, browser, failed }) {
  const lines = [];
  for (let i = 0; i + 1 < req.rawHeaders.length; i += 2) if (!OURS.test(req.rawHeaders[i])) lines.push(`${req.rawHeaders[i]}: ${req.rawHeaders[i + 1]}\r\n`);
  return browser().then(({ port }) => {
    if (socket.destroyed) return;
    let joined = false;
    const up = net.connect(port, '127.0.0.1', () => {
      joined = true;
      up.write(`GET /devtools/page/${tab} HTTP/1.1\r\nHost: 127.0.0.1:${port}\r\n${lines.join('')}\r\n`);
      if (head.length) up.write(head);
      up.pipe(socket);
      socket.pipe(up);
    });
    up.setNoDelay(true);
    up.on('error', (err) => (joined ? socket.destroy() : failed(err))).on('close', () => { if (joined) socket.destroy(); });
    socket.on('close', () => up.destroy());
  }, failed);
}
