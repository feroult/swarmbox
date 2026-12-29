// The files of the box for who looks at them (files.mjs). Their bytes have an address of their own (`files/raw`, api.mjs).
import { badRequest } from '../../api/refusal.mjs';

const PICTURE_BYTES = 20 << 20;

export default ({ files }) => {
  const of = (f) => (q) => f(q.get('path') || '', q.get('in') || '');
  return {
    read: () => ({ roots: files.roots }),
    views: {
      stat: of((p, base) => files.stat(p, base)),
      list: of((p, base) => files.list(p || '~', base)),
      text: of((p, base) => files.text(p, base)),
      find: async (q) => ({ files: await files.find(q.get('in') || '', q.get('q') || '') }),
    },
    actions: {
      keep_image(_, { data }) {
        if (typeof data !== 'string' || !data || data.length > PICTURE_BYTES * 4 / 3 || !/^[A-Za-z0-9+/]+={0,2}$/.test(data)) throw badRequest('data is a picture in base64, of 20 MB at most');
        return files.keep(Buffer.from(data, 'base64'));
      },
    },
  };
};
