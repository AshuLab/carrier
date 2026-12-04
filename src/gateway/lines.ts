import type { Socket } from 'node:net';

/**
 * The next line a client sends, read as raw bytes: `rest` is whatever came after it in the same chunk, to be kept for the next reader.
 * null when the line is longer than `maxBytes`, the client takes longer than `timeoutMs`, or it hangs up. The socket is left paused.
 */
export function readLine(socket: Socket, { maxBytes, timeoutMs, initial = Buffer.alloc(0) }: { maxBytes: number; timeoutMs: number; initial?: Buffer }): Promise<{ line: string; rest: Buffer } | null> {
  return new Promise((resolve) => {
    let received = initial;
    const finish = (value: { line: string; rest: Buffer } | null) => {
      clearTimeout(timer);
      socket.removeListener('data', onData);
      socket.removeListener('close', onClose);
      socket.pause();
      resolve(value);
    };
    const check = () => {
      const end = received.indexOf(0x0a);
      if (end > maxBytes || (end < 0 && received.length > maxBytes)) return finish(null);
      if (end >= 0) finish({ line: received.subarray(0, end).toString('utf8'), rest: received.subarray(end + 1) });
    };
    const onData = (chunk: Buffer) => {
      received = Buffer.concat([received, chunk]);
      check();
    };
    const onClose = () => finish(null);
    const timer = setTimeout(() => finish(null), timeoutMs);
    socket.on('data', onData);
    socket.once('close', onClose);
    socket.resume();
    check();
  });
}
