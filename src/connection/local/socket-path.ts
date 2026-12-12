const MAX_SOCKET_PATH_BYTES = 103; // macOS: sun_path holds 104 with its terminator

/** The longest path a Unix socket takes, for a message that names the limit. */
export const maxSocketPathBytes = MAX_SOCKET_PATH_BYTES;

/** Measured in bytes, never left to Node: 22.22.0 truncates a longer path and binds a mangled name, 24 to 26 throw EINVAL. */
export function socketPathFits(path: string): { fits: boolean; bytes: number } {
  const bytes = Buffer.byteLength(path);
  return { fits: bytes <= MAX_SOCKET_PATH_BYTES, bytes };
}
