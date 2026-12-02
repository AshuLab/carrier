#ifndef CPTY_H
#define CPTY_H

#include <sys/types.h>

/// Starts `path` with `argv`/`envp` on a new pseudo-terminal of `cols` x `rows` (its own session with the
/// terminal as its controlling one, no other descriptor of the app, default signals; see cpty.c for why fork).
/// Returns the child's pid and stores the master fd in `master_fd`, or returns -1 with errno set.
pid_t cpty_spawn(const char *path, char *const argv[], char *const envp[],
                 const char *cwd, unsigned short cols, unsigned short rows, int *master_fd);

/// Tells the pseudo-terminal its new size; the kernel sends SIGWINCH to the foreground group.
int cpty_resize(int master_fd, unsigned short cols, unsigned short rows,
                unsigned short width_px, unsigned short height_px);

#endif
