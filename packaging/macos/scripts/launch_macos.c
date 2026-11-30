#include <limits.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(void)
{
    char executable_path[PATH_MAX];
    char bootstrap_path[PATH_MAX];
    uint32_t path_size = sizeof(executable_path);
    const char bootstrap_suffix[] = "/../Resources/scripts/bootstrap_" APP_PACKAGE "_macos.sh";

    if (_NSGetExecutablePath(executable_path, &path_size) != 0 ||
        realpath(executable_path, bootstrap_path) == NULL) {
        fputs("Could not resolve the launcher executable path.\n", stderr);
        return 1;
    }

    char *filename = strrchr(bootstrap_path, '/');
    if (filename == NULL ||
        (size_t)(filename - bootstrap_path) + sizeof(bootstrap_suffix) > sizeof(bootstrap_path)) {
        fputs("Could not construct the bootstrap path.\n", stderr);
        return 1;
    }
    memcpy(filename, bootstrap_suffix, sizeof(bootstrap_suffix));

    char *const arguments[] = {"/bin/bash", bootstrap_path, NULL};
    execv(arguments[0], arguments);
    perror("Could not start the bundled bootstrap");
    return 1;
}
