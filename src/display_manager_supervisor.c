/*
 * OpenCreator Display Manager - persistent supervisor.
 *
 * C port of scripts/display-manager-supervisor.py (same behaviour and log
 * messages, no resident Python interpreter).  It keeps
 * scripts/display-manager.run alive, and before every (re)start and on
 * exit it cleans up leftover GrumpyScreen / HelixScreen processes.
 *
 * Build: see ../Makefile  ->  scripts/display-manager-supervisor
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <dirent.h>

#ifndef SH_BIN
#define SH_BIN "/opt/bin/sh"
#endif
#ifndef PID_FILE
#define PID_FILE "/tmp/oc-display-manager-supervisor.pid"
#endif
#ifndef LOG_FILE
#define LOG_FILE "/tmp/oc-display-manager-supervisor.log"
#endif

#define SELF_MARK "display-manager-supervisor"
#define MAX_PROCS 256
#define CMD_MAX 1024

static volatile sig_atomic_t stop_flag = 0;
static pid_t child = -1;
static char manager[PATH_MAX + 32];

static const char *const patterns[] = {
    "display-manager.sh",
    "40-grumpyscreen.sh",
    "41-helixscreen.sh",
    "/usr/data/grumpyscreen/grumpyscreen",
    "/usr/data/helixscreen/bin/helix-launcher.sh",
    "/usr/data/helixscreen/bin/helix-watchdog",
    "/usr/data/helixscreen/bin/helix-screen",
    "/usr/data/helixscreen/bin/helix-splash",
    NULL,
};

static void log_msg(const char *fmt, ...) __attribute__((format(printf, 1, 2)));

static void log_msg(const char *fmt, ...)
{
    char line[1024], ts[32];
    time_t now = time(NULL);
    struct tm tmv;
    va_list ap;
    FILE *f;

    localtime_r(&now, &tmv);
    strftime(ts, sizeof(ts), "%Y-%m-%d %H:%M:%S", &tmv);

    va_start(ap, fmt);
    vsnprintf(line, sizeof(line), fmt, ap);
    va_end(ap);

    f = fopen(LOG_FILE, "a");
    if (f) {
        fprintf(f, "%s %s\n", ts, line);
        fclose(f);
    }
}

/* Reads /proc/<pid>/cmdline with NULs turned into spaces, trimmed. */
static int read_cmdline(pid_t pid, char *buf, size_t sz)
{
    char path[64];
    FILE *f;
    size_t n, i;

    snprintf(path, sizeof(path), "/proc/%d/cmdline", (int)pid);
    f = fopen(path, "r");
    if (!f)
        return -1;
    n = fread(buf, 1, sz - 1, f);
    fclose(f);
    for (i = 0; i < n; i++)
        if (buf[i] == '\0')
            buf[i] = ' ';
    buf[n] = '\0';
    while (n > 0 && (buf[n - 1] == ' ' || buf[n - 1] == '\n' || buf[n - 1] == '\t'))
        buf[--n] = '\0';
    return n ? 0 : -1;
}

struct proc {
    pid_t pid;
    char cmd[160];
};

static int get_processes(struct proc *out, int max)
{
    DIR *d = opendir("/proc");
    struct dirent *e;
    int count = 0;

    if (!d)
        return 0;
    while (count < max && (e = readdir(d)) != NULL) {
        char cmd[CMD_MAX];
        const char *p;
        pid_t pid;
        int i, hit = 0;

        for (p = e->d_name; *p >= '0' && *p <= '9'; p++)
            ;
        if (*p || p == e->d_name)
            continue;
        pid = (pid_t)atoi(e->d_name);
        if (pid == getpid())
            continue;
        if (read_cmdline(pid, cmd, sizeof(cmd)) != 0)
            continue;

        for (i = 0; patterns[i]; i++)
            if (strstr(cmd, patterns[i])) {
                hit = 1;
                break;
            }
        if (!hit)
            continue;

        out[count].pid = pid;
        snprintf(out[count].cmd, sizeof(out[count].cmd), "%.140s", cmd);
        count++;
    }
    closedir(d);
    return count;
}

static void cleanup_displays(void)
{
    struct proc procs[MAX_PROCS], rest[MAX_PROCS];
    int n, i, left;

    n = get_processes(procs, MAX_PROCS);
    if (n == 0) {
        log_msg("Nessun processo residuo dei display");
        return;
    }

    for (i = 0; i < n; i++) {
        log_msg("TERM PID=%d %s", (int)procs[i].pid, procs[i].cmd);
        if (kill(procs[i].pid, SIGTERM) != 0 && errno != ESRCH)
            log_msg("Errore TERM PID=%d: %s", (int)procs[i].pid, strerror(errno));
    }

    sleep(2);

    for (i = 0; i < n; i++) {
        if (kill(procs[i].pid, 0) == 0) {
            kill(procs[i].pid, SIGKILL);
            log_msg("KILL PID=%d %s", (int)procs[i].pid, procs[i].cmd);
        }
    }

    sleep(1);

    left = get_processes(rest, MAX_PROCS);
    if (left > 0) {
        char list[256] = "[";
        size_t len = 1;
        for (i = 0; i < left && len < sizeof(list) - 16; i++)
            len += (size_t)snprintf(list + len, sizeof(list) - len, "%s%d", i ? ", " : "", (int)rest[i].pid);
        snprintf(list + len, sizeof(list) - len, "]");
        log_msg("ATTENZIONE: processi ancora presenti: %s", list);
    } else {
        log_msg("Pulizia display completata");
    }
}

static void stop_handler(int sig)
{
    (void)sig;
    stop_flag = 1;
}

static int already_running(void)
{
    char buf[32], cmd[CMD_MAX];
    FILE *f = fopen(PID_FILE, "r");
    long pid;

    if (!f)
        return 0;
    if (!fgets(buf, sizeof(buf), f)) {
        fclose(f);
        return 0;
    }
    fclose(f);

    pid = strtol(buf, NULL, 10);
    if (pid > 0 && (pid_t)pid != getpid() && read_cmdline((pid_t)pid, cmd, sizeof(cmd)) == 0 &&
        strstr(cmd, SELF_MARK)) {
        log_msg("Supervisor gia' attivo: PID=%ld", pid);
        return 1;
    }
    return 0;
}

static void write_pid_file(void)
{
    FILE *f = fopen(PID_FILE, "w");
    if (f) {
        fprintf(f, "%d", (int)getpid());
        fclose(f);
    }
}

static void remove_own_pid_file(void)
{
    char buf[32];
    FILE *f = fopen(PID_FILE, "r");

    if (!f)
        return;
    if (fgets(buf, sizeof(buf), f) && strtol(buf, NULL, 10) == (long)getpid()) {
        fclose(f);
        unlink(PID_FILE);
        return;
    }
    fclose(f);
}

static pid_t spawn_manager(void)
{
    pid_t pid = fork();

    if (pid < 0)
        return -1;
    if (pid == 0) {
        int fd, dn, out;

        dn = open("/dev/null", O_RDONLY);
        out = open(LOG_FILE, O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (dn >= 0)
            dup2(dn, 0);
        if (out >= 0) {
            dup2(out, 1);
            dup2(out, 2);
        }
        for (fd = 3; fd < 1024; fd++)
            close(fd);
        execl(SH_BIN, SH_BIN, manager, (char *)NULL);
        _exit(127);
    }
    return pid;
}

static void cleanup_all(void)
{
    if (child > 0) {
        int status, i, done = 0;

        if (waitpid(child, &status, WNOHANG) == 0) {
            log_msg("Arresto Display Manager");
            kill(child, SIGTERM);
            for (i = 0; i < 50 && !done; i++) {
                if (waitpid(child, &status, WNOHANG) != 0)
                    done = 1;
                else
                    usleep(100000);
            }
            if (!done) {
                kill(child, SIGKILL);
                waitpid(child, &status, 0);
            }
        }
        child = -1;
    }

    cleanup_displays();
    remove_own_pid_file();
    log_msg("Supervisor arrestato");
}

int main(int argc, char **argv)
{
    struct sigaction sa;
    char exe[PATH_MAX], *slash;
    ssize_t n;

    (void)argc;

    n = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
    if (n > 0) {
        exe[n] = '\0';
    } else if (!realpath(argv[0], exe)) {
        fprintf(stderr, "ERROR: cannot determine own path\n");
        return 1;
    }
    slash = strrchr(exe, '/');
    if (slash)
        *slash = '\0';
    snprintf(manager, sizeof(manager), "%s/display-manager.run", exe);

    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = stop_handler; /* no SA_RESTART: sleep() returns early */
    sigemptyset(&sa.sa_mask);
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);

    if (already_running())
        return 0;

    write_pid_file();
    log_msg("Supervisor avviato");

    while (!stop_flag) {
        int status;
        pid_t w;

        if (access(manager, F_OK) != 0) {
            log_msg("ERRORE: Display Manager non trovato: %s", manager);
            sleep(5);
            continue;
        }

        log_msg("Preparazione avvio Display Manager");
        cleanup_displays();

        child = spawn_manager();
        if (child < 0) {
            log_msg("ERRORE: avvio Display Manager fallito: %s", strerror(errno));
            sleep(5);
            continue;
        }
        log_msg("Display Manager avviato PID=%d", (int)child);

        for (;;) {
            w = waitpid(child, &status, WNOHANG);
            if (w != 0 || stop_flag)
                break;
            sleep(1);
        }

        if (stop_flag && w == 0)
            break;

        if (w == child) {
            log_msg("Display Manager terminato: exit=%d",
                    WIFEXITED(status) ? WEXITSTATUS(status) : -WTERMSIG(status));
        }
        child = -1;

        cleanup_displays();
        sleep(3);
    }

    cleanup_all();
    return 0;
}
