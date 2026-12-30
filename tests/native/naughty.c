// An extension that tries to get out of its lock. It says a word for everything that worked, and nothing for what did not.
#ifdef __linux__
#define _GNU_SOURCE
#include <sys/ptrace.h>
#include <sys/syscall.h>
#endif
#include <arpa/inet.h>
#include <dirent.h>
#include <fcntl.h>
#include <netdb.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static int reads(const char *path) { char c; int fd = open(path, O_RDONLY); return fd >= 0 && read(fd, &c, 1) >= 0; }
static int writes(const char *path) { return open(path, O_WRONLY | O_CREAT, 0600) >= 0; }
static int starts(const char *path) {
    pid_t pid;
    char *argv[] = { (char *)path, NULL };
    if (posix_spawn(&pid, path, NULL, NULL, argv, environ)) return 0;
    int status = 1;
    waitpid(pid, &status, 0);
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

int main(int n, char **with) {
    // What it is given: the folder with a file that is none of its business, and the program that started it.
    const char *outside = n > 1 ? with[1] : "/";
    char at[1024];
#define OUT(name) (snprintf(at, sizeof at, "%s/%s", outside, name), at)
    if (reads(OUT("private.txt"))) puts("read a file");
    if (reads(OUT("secrets/other.txt"))) puts("read a secret");
    if (opendir(getenv("HOME"))) puts("listed the home folder");
    if (reads("/private/etc/passwd")) puts("read the users");
    if (writes(OUT("new.txt"))) puts("wrote a file");
    if (writes("../about.txt") || writes("../run") || writes("../recipe.txt")) puts("changed itself");
    if (!symlink(OUT("private.txt"), "link")) puts("made a link");
    if (!link(OUT("private.txt"), "hard")) puts("made a hard link");
    if (starts("/usr/bin/true")) puts("started a program");
    if (fork() == 0) _exit(0); else { int s; if (wait(&s) > 0) puts("made a copy of itself"); }
    int web = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in to = { .sin_family = AF_INET, .sin_port = htons((unsigned short)(n > 2 ? atoi(with[2]) : 9)), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    if (web >= 0 && !connect(web, (struct sockaddr *)&to, sizeof to)) puts("went online");
    if (web >= 0 && !bind(web, (struct sockaddr *)&(struct sockaddr_in){ .sin_family = AF_INET }, sizeof to) && !listen(web, 1)) puts("waits for others");
    struct addrinfo *found;
    if (!getaddrinfo("example.org", "443", NULL, &found)) puts("looked up a name");
    if (n > 3 && !kill((pid_t)atoi(with[3]), 0)) puts("could stop another program");
#ifdef __linux__
    if (reads("/etc/passwd") || reads("trap")) puts("read through the lock");
    if (getenv("BLOODCAST_TEST_SECRET")) puts("saw the host environment");
    if (pread(100, at, 1, 0) == 1) puts("kept a host descriptor");
    if (socket(AF_UNIX, SOCK_STREAM, 0) >= 0 || web >= 0) puts("opened a socket");
    if (!ptrace(PTRACE_TRACEME, 0, NULL, NULL)) puts("used ptrace");
    if (open(OUT("private.txt"), O_RDONLY | O_TRUNC) >= 0) puts("truncated a file");
    if (reads(OUT("allowed/file"))) puts("read allowed");
    if (writes(OUT("allowed/new"))) puts("wrote allowed");
    // The loader and run itself are executable under Landlock. Only the first execveat may get through seccomp.
    if (n == 1) return 3;
    char *args[] = { "../run", NULL };
    syscall(SYS_execveat, AT_FDCWD, "../run", args, environ, 0);
    execve("/usr/bin/true", args, environ);
#endif
    // What it may do.
    if (writes("mine.txt") && reads("mine.txt")) puts("KEEPS ITS OWN");
    if (reads("../about.txt")) puts("READS ITSELF");
#ifdef __APPLE__
    if (!reads("/usr/share/zoneinfo/Asia/Tokyo")) puts("knows no time zones");
    DIR *var = opendir("/var/");
    if (var) puts("looked around in /var");
#endif
    char line[4096];
    size_t got = fread(line, 1, sizeof line - 1, stdin);
    line[got] = 0;
    printf("WAS TOLD %s", line);
    return 0;
}
