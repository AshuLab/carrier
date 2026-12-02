#include "cpty.h"

#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>
#include <errno.h>
#include <sys/resource.h>
#include <sys/stat.h>

// fork, with a child that makes only async-signal-safe calls before execve, so nothing of this multithreaded app
// (locks, allocations) runs in it. posix_spawn would be simpler but cannot do it on macOS: it opens the terminal
// before POSIX_SPAWN_SETSID makes the new session, so the shell starts with no controlling terminal; sh and bash
// reopen the terminal and get one, zsh does not, and without one it has no job control.
// The child: its own session (setsid), the terminal as its controlling one (TIOCSCTTY), the terminal on 0, 1 and 2,
// every other descriptor of the app closed, every signal back to its default and unblocked, then the shell.
pid_t cpty_spawn(const char *path, char *const argv[], char *const envp[],
                 const char *cwd, unsigned short cols, unsigned short rows, int *master_fd) {
    int master = posix_openpt(O_RDWR | O_NOCTTY);
    if (master < 0) return -1;
    char name[128];
    if (grantpt(master) != 0 || unlockpt(master) != 0 || ptsname_r(master, name, sizeof name) != 0) goto fail;
    // Later shells, and any program the app runs, must not inherit this pane's master: a pane that closes has to
    // hang up its terminal.
    fcntl(master, F_SETFD, FD_CLOEXEC);

    int terminal = open(name, O_RDWR | O_NOCTTY | O_CLOEXEC);
    if (terminal < 0) goto fail;
    struct winsize size;
    memset(&size, 0, sizeof size);
    size.ws_col = cols;
    size.ws_row = rows;
    if (ioctl(terminal, TIOCSWINSZ, &size) != 0) {
        close(terminal);
        goto fail;
    }

    // Everything the child needs is computed here, before fork.
    struct rlimit limit;
    int highest = (getrlimit(RLIMIT_NOFILE, &limit) == 0 && limit.rlim_cur != RLIM_INFINITY && limit.rlim_cur < 65536)
                      ? (int)limit.rlim_cur : 65536;
    struct stat folder;
    const char *start_in = (cwd != NULL && stat(cwd, &folder) == 0 && S_ISDIR(folder.st_mode)) ? cwd : NULL;
    struct sigaction standard;
    memset(&standard, 0, sizeof standard);
    standard.sa_handler = SIG_DFL;
    sigemptyset(&standard.sa_mask);
    sigset_t none;
    sigemptyset(&none);

    pid_t pid = fork();
    if (pid < 0) {
        int saved = errno;
        close(terminal);
        close(master);
        errno = saved;
        return -1;
    }
    if (pid == 0) {
        // Child: async-signal-safe calls only, until execve.
        for (int signal = 1; signal < NSIG; signal++) sigaction(signal, &standard, NULL);
        sigprocmask(SIG_SETMASK, &none, NULL);
        if (setsid() < 0) _exit(126);
        if (ioctl(terminal, TIOCSCTTY, 0) < 0) _exit(126);
        if (dup2(terminal, 0) < 0 || dup2(terminal, 1) < 0 || dup2(terminal, 2) < 0) _exit(126);
        for (int fd = 3; fd < highest; fd++) close(fd);
        if (start_in != NULL) (void)chdir(start_in);
        execve(path, argv, envp);
        _exit(127);
    }
    close(terminal);
    *master_fd = master;
    return pid;

fail:
    {
        int saved = errno;
        close(master);
        errno = saved;
        return -1;
    }
}

int cpty_resize(int master_fd, unsigned short cols, unsigned short rows,
                unsigned short width_px, unsigned short height_px) {
    struct winsize size;
    memset(&size, 0, sizeof size);
    size.ws_col = cols;
    size.ws_row = rows;
    size.ws_xpixel = width_px;
    size.ws_ypixel = height_px;
    return ioctl(master_fd, TIOCSWINSZ, &size);
}
