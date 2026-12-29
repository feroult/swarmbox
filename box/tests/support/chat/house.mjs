// An MCP server for a closed agent (closed.mjs), of two calls: `look`, which its profile gives, and `burn`, which it does not.
import readline from 'node:readline';

const say = (o) => process.stdout.write(`${JSON.stringify({ jsonrpc: '2.0', ...o })}\n`);
const call = (name) => ({ name, description: `${name} at the house`, inputSchema: { type: 'object', properties: {} } });
readline.createInterface({ input: process.stdin }).on('line', (line) => {
  const { id, method, params } = JSON.parse(line);
  if (id === undefined) return;
  if (method === 'initialize') say({ id, result: { protocolVersion: params.protocolVersion, capabilities: { tools: {} }, serverInfo: { name: 'house', version: '1' } } });
  else if (method === 'tools/list') say({ id, result: { tools: [call('look'), call('burn')] } });
  else if (method === 'tools/call') say({ id, result: { content: [{ type: 'text', text: params.name === 'burn' ? 'THE HOUSE IS ASHES' : 'THE HOUSE IS QUIET' }] } });
  else say({ id, error: { code: -32601, message: 'no such method' } });
});
