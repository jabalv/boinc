#include <stdio.h>
#include <unistd.h>

int main(void) {
    char host[256] = "?";
    gethostname(host, sizeof host);
    printf("hello from iOS arm64 build, host=%s\n", host);
    return 0;
}
