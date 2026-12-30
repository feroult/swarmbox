/* What a test reads of the repository: a library that every program of a unit is started with (LD_PRELOAD), see reads.py.
   One line a thing, in the log of the unit: R a file it opened, L a folder it listed, E a name it asked about (there or not); "! " when a line was lost.
   Its three variables are taken out of the environment of each program and given back to what that program starts: no test sees them. */
#define _GNU_SOURCE
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

extern char **environ;
static char lib[PATH_MAX], logv[PATH_MAX + 16], rootv[PATH_MAX + 16];      /* the last two as variables: NAME=value */
static char *const logf_ = logv + 12, *const root = rootv + 13;
static size_t rootn;
static unsigned long said[8192];
static int lost;

#define REAL(ret, name, ...) static ret (*r)(__VA_ARGS__); if (!r) r = (ret (*)(__VA_ARGS__))dlsym(RTLD_NEXT, #name)

static void to(const char *log) { snprintf(logv, sizeof logv, "SBREADS_LOG=%s", log ? log : ""); }
static void lend(int yes) {
    if (yes) { setenv("LD_PRELOAD", lib, 1); setenv("SBREADS_LOG", logf_, 1); setenv("SBREADS_ROOT", root, 1); }
    else { unsetenv("LD_PRELOAD"); unsetenv("SBREADS_LOG"); unsetenv("SBREADS_ROOT"); }
}
__attribute__((constructor)) static void begin(void) {
    const char *l = getenv("LD_PRELOAD"), *rest = l ? strchr(l, ':') : NULL;
    snprintf(lib, sizeof lib, "%.*s", l ? (rest ? (int)(rest - l) : (int)strlen(l)) : 0, l ? l : "");
    to(getenv("SBREADS_LOG"));
    snprintf(rootv, sizeof rootv, "SBREADS_ROOT=%s", getenv("SBREADS_ROOT") ? getenv("SBREADS_ROOT") : "");
    rootn = strlen(root);
    if (rest) { char own[strlen(rest)]; strcpy(own, rest + 1); lend(0); setenv("LD_PRELOAD", own, 1); } else lend(0);
}
/* for reads.py: the tree that is followed; the log of a unit just forked; whether a folder is listed only to find a module; a name an import asks about */
const char *sbreads_root(void) { return root; }
void sbreads_to(const char *path) { memset(said, 0, sizeof said); to(path); }
static __thread int importing;
void sbreads_importing(int yes) { importing = yes; }

static void put(char kind, const char *path) {
    char line[PATH_MAX + 8];
    unsigned long h = 14695981039346656037UL ^ (unsigned char)kind;
    for (const char *p = path; *p; p++) h = (h ^ (unsigned char)*p) * 1099511628211UL;
    if (said[h % 8192] == h) return;
    int n = snprintf(line, sizeof line, "%s%c %s\n", lost ? "! \n" : "", kind, path + rootn);
    if (n <= 0 || n >= (int)sizeof line) { lost = 1; return; }
    for (char *p = line + (lost ? 3 : 0); p < line + n - 1; p++) if (*p == '\n') *p = 1;      /* a name with a new line */
    int f = syscall(SYS_openat, AT_FDCWD, logf_, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
    if (f < 0 || write(f, line, n) != n) lost = 1; else { said[h % 8192] = h; lost = 0; }
    if (f >= 0) syscall(SYS_close, f);
}
__attribute__((destructor)) static void end(void) {
    if (!lost || !*logf_) return;
    int f = syscall(SYS_openat, AT_FDCWD, logf_, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0600);
    if (f >= 0) { if (write(f, "! \n", 3) == 3) lost = 0; syscall(SYS_close, f); }
}
static int elsewhere(const char *p) {
    static const char *const no[] = {"/usr/", "/proc/", "/lib", "/etc/", "/dev/", "/sys/", 0};
    for (int i = 0; no[i]; i++) if (!strncmp(p, no[i], strlen(no[i]))) return 1;
    return 0;
}
/* where a name leads in the end, whatever links are on the way */
static char *leads(const char *p, char *out) { REAL(char *, realpath, const char *, char *); return r(p, out); }
/* the same for a name that is not there: its folder is; "" when that is not there either */
static void leads_or_would(char *p, char *out) {
    if (leads(p, out)) return;
    char *cut = strrchr(p, '/');
    *out = 0;
    if (!cut || cut == p || !cut[1]) return;
    *cut = 0;
    if (!leads(p, out) || strlen(out) + strlen(cut + 1) + 2 > PATH_MAX) *out = 0; else { strcat(out, "/"); strcat(out, cut + 1); }
    *cut = '/';
}
/* the name as it was asked, made absolute, without "." and ".."; `real`: where it leads */
static int plain(int dir, const char *p, char *out, char *real) {
    char in[2 * PATH_MAX], fd[64], *at = out;
    if (*p == '/') snprintf(in, sizeof in, "%s", p);
    else {
        if (dir == AT_FDCWD) { if (syscall(SYS_getcwd, at, PATH_MAX) <= 0) return 0; }
        else { snprintf(fd, sizeof fd, "/proc/self/fd/%d", dir); ssize_t n = syscall(SYS_readlinkat, AT_FDCWD, fd, at, PATH_MAX - 1); if (n <= 0) return 0; at[n] = 0; }
        snprintf(in, sizeof in, "%s/%s", at, p);
    }
    leads_or_would(in, real);
    size_t n = 0;
    for (char *save, *w = strtok_r(in, "/", &save); w; w = strtok_r(NULL, "/", &save)) {
        if (!strcmp(w, ".")) continue;
        if (!strcmp(w, "..")) { while (n && out[--n] != '/') {} out[n] = 0; continue; }
        size_t k = strlen(w);
        if (n + k + 2 > PATH_MAX) return 0;
        out[n++] = '/'; memcpy(out + n, w, k + 1); n += k;
    }
    return n > 0;
}
static void opened(char kind, int dir, const char *p, int ok) {
    if (!rootn || !*logf_ || !p || !*p || elsewhere(p)) return;
    int e = errno;
    char a[PATH_MAX], real[PATH_MAX];
    if (plain(dir, p, a, real)) {
        if (!strncmp(a, root, rootn)) put(ok ? kind : 'E', a);
        if (strcmp(a, real) && !strncmp(real, root, rootn)) put(ok ? kind : 'E', real);
    }
    errno = e;
}
static void asked(int dir, const char *p) { opened('E', dir, p, 1); }
void sbreads_ask(const char *p) { asked(AT_FDCWD, p); }
#define READS(f) (((f) & O_ACCMODE) != O_WRONLY && !((f) & O_TRUNC))
#define MODE int m = 0; if (f & (O_CREAT | O_TMPFILE)) { va_list v; va_start(v, f); m = va_arg(v, int); va_end(v); }
#define OPEN(name) int name(const char *p, int f, ...) { REAL(int, name, const char *, int, ...); MODE int d = r(p, f, m); if (READS(f)) opened(f & O_DIRECTORY ? 'L' : 'R', AT_FDCWD, p, d >= 0); return d; }
#define OPENAT(name) int name(int h, const char *p, int f, ...) { REAL(int, name, int, const char *, int, ...); MODE int d = r(h, p, f, m); if (READS(f)) opened(f & O_DIRECTORY ? 'L' : 'R', h, p, d >= 0); return d; }
#define FOPEN(name) FILE *name(const char *p, const char *o) { REAL(FILE *, name, const char *, const char *); FILE *d = r(p, o); if (*o == 'r') opened('R', AT_FDCWD, p, d != NULL); return d; }
OPEN(open) OPEN(open64) OPENAT(openat) OPENAT(openat64) FOPEN(fopen) FOPEN(fopen64)
/* the same, as a program built with _FORTIFY_SOURCE calls them */
#define OPEN_2(name) int name(const char *p, int f) { REAL(int, name, const char *, int); int d = r(p, f); if (READS(f)) opened(f & O_DIRECTORY ? 'L' : 'R', AT_FDCWD, p, d >= 0); return d; }
#define OPENAT_2(name) int name(int h, const char *p, int f) { REAL(int, name, int, const char *, int); int d = r(h, p, f); if (READS(f)) opened(f & O_DIRECTORY ? 'L' : 'R', h, p, d >= 0); return d; }
OPEN_2(__open_2) OPEN_2(__open64_2) OPENAT_2(__openat_2) OPENAT_2(__openat64_2)
DIR *opendir(const char *p) { REAL(DIR *, opendir, const char *); DIR *d = r(p); if (!importing) opened('L', AT_FDCWD, p, d != NULL); return d; }
#define SCANDIR(name, type) int name(const char *p, struct type ***l, int (*c)(const struct type *), int (*o)(const struct type **, const struct type **)) { \
    REAL(int, name, const char *, struct type ***, int (*)(const struct type *), int (*)(const struct type **, const struct type **)); int d = r(p, l, c, o); opened('L', AT_FDCWD, p, d >= 0); return d; }
SCANDIR(scandir, dirent) SCANDIR(scandir64, dirent64)      /* node */
#define ASKS(ret, name, at, p, params, args, ...) ret name params { REAL(ret, name, __VA_ARGS__); ret d = r args; asked(at, p); return d; }
#define STAT(name, type) ASKS(int, name, AT_FDCWD, p, (const char *p, struct type *s), (p, s), const char *, struct type *)
STAT(stat, stat) STAT(lstat, stat) STAT(stat64, stat64) STAT(lstat64, stat64)
#define XSTAT(name, type) ASKS(int, name, AT_FDCWD, p, (int v, const char *p, struct type *s), (v, p, s), int, const char *, struct type *)
XSTAT(__xstat, stat) XSTAT(__lxstat, stat) XSTAT(__xstat64, stat64) XSTAT(__lxstat64, stat64)      /* a program built with an older C library */
ASKS(int, fstatat, h, p, (int h, const char *p, struct stat *s, int f), (h, p, s, f), int, const char *, struct stat *, int)
ASKS(int, fstatat64, h, p, (int h, const char *p, struct stat64 *s, int f), (h, p, s, f), int, const char *, struct stat64 *, int)
ASKS(int, statx, h, p, (int h, const char *restrict p, int f, unsigned m, struct statx *restrict s), (h, p, f, m, s), int, const char *, int, unsigned, struct statx *)
ASKS(int, access, AT_FDCWD, p, (const char *p, int m), (p, m), const char *, int)
ASKS(int, eaccess, AT_FDCWD, p, (const char *p, int m), (p, m), const char *, int)
ASKS(int, faccessat, h, p, (int h, const char *p, int m, int f), (h, p, m, f), int, const char *, int, int)
ASKS(ssize_t, readlink, AT_FDCWD, p, (const char *p, char *b, size_t n), (p, b, n), const char *, char *, size_t)
ASKS(ssize_t, readlinkat, h, p, (int h, const char *p, char *b, size_t n), (h, p, b, n), int, const char *, char *, size_t)
ASKS(char *, realpath, AT_FDCWD, p, (const char *restrict p, char *restrict b), (p, b), const char *, char *)
long syscall(long n, ...) {      /* node asks with statx by its number */
    REAL(long, syscall, long, ...);
    va_list v; va_start(v, n); long a[6]; for (int i = 0; i < 6; i++) a[i] = va_arg(v, long); va_end(v);
    long d = r(n, a[0], a[1], a[2], a[3], a[4], a[5]);
    if (n == SYS_statx) asked((int)a[0], (const char *)a[1]);
    return d;
}

/* a program that is started with an environment of its own is followed too */
static const char *preload(char *const e[]) { for (int i = 0; e && e[i]; i++) if (!strncmp(e[i], "LD_PRELOAD=", 11)) return e[i] + 11; return ""; }
static int many(char *const e[]) { int n = 0; while (e && e[n]) n++; return n; }
static char *const *with(char *const e[], char **out, char *own) {
    int n = 0;
    if (!*lib || !*logf_) return e;
    for (int i = 0; e && e[i]; i++) {
        if (!strncmp(e[i], "SBREADS_ROOT=", 13) && strcmp(e[i] + 13, root)) return e;      /* a loop inside a test: of another tree */
        if (strncmp(e[i], "LD_PRELOAD=", 11) && strncmp(e[i], "SBREADS_", 8)) out[n++] = e[i];
    }
    const char *theirs = preload(e);
    sprintf(own, "LD_PRELOAD=%s%s%s", lib, *theirs ? ":" : "", theirs);
    out[n++] = own; out[n++] = logv; out[n++] = rootv; out[n] = NULL;
    return out;
}
#define WITH(e) char *v_[many(e) + 4], o_[strlen(lib) + strlen(preload(e)) + 16]; char *const *env_ = with(e, v_, o_)
int execve(const char *p, char *const a[], char *const e[]) { REAL(int, execve, const char *, char *const[], char *const[]); WITH(e); asked(AT_FDCWD, p); return r(p, a, env_); }
int execvpe(const char *p, char *const a[], char *const e[]) { REAL(int, execvpe, const char *, char *const[], char *const[]); WITH(e); if (strchr(p, '/')) asked(AT_FDCWD, p); return r(p, a, env_); }
int execvp(const char *p, char *const a[]) { return execvpe(p, a, environ); }
int execv(const char *p, char *const a[]) { return execve(p, a, environ); }
#define SPAWN(name) int name(pid_t *i, const char *p, const posix_spawn_file_actions_t *f, const posix_spawnattr_t *t, char *const a[], char *const e[]) { \
    REAL(int, name, pid_t *, const char *, const posix_spawn_file_actions_t *, const posix_spawnattr_t *, char *const[], char *const[]); \
    WITH(e); if (strchr(p, '/')) asked(AT_FDCWD, p); return r(i, p, f, t, a, env_); }
SPAWN(posix_spawn) SPAWN(posix_spawnp)
int system(const char *c) { REAL(int, system, const char *); int ours = *lib && *logf_ && !getenv("SBREADS_LOG"); if (ours) lend(1); int d = r(c); if (ours) lend(0); return d; }
FILE *popen(const char *c, const char *m) { REAL(FILE *, popen, const char *, const char *); int ours = *lib && *logf_ && !getenv("SBREADS_LOG"); if (ours) lend(1); FILE *d = r(c, m); if (ours) lend(0); return d; }
