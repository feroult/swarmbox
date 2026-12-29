/**
 * What went wrong with the box. `code` is what it answered, or one of ours: `offline` (nothing answered), `away` (something answered and it was not the
 * box: a tunnel with nobody behind it, a gateway whose block starts), `sign_in` (the login that stands before the box wants the person), `unreadable`.
 */
export class BoxError extends Error {
  code: string;
  status: number;
  retryable: boolean;
  constructor(code: string, message: string, { status = 0, retryable = false }: { status?: number; retryable?: boolean } = {}) {
    super(message);
    this.name = 'BoxError';
    this.code = code;
    this.status = status;
    this.retryable = retryable;
  }
}

/** The box is not there now, and may be in a moment. */
export const isAway = (err: unknown): boolean => err instanceof BoxError && ['offline', 'away', 'unavailable'].includes(err.code);
export const codeOf = (err: unknown): string => (err instanceof BoxError ? err.code : 'unreadable');
