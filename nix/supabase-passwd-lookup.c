/*
 * `dscacheutil -q user -a uid <uid>`, the one query the Supabase CLI makes of it: the user's
 * passwd entry, read through getpwuid, as `name:`, `uid:` and `dir:` lines. The CLI reads `dir:`
 * alone, the home its port registry lives under. It exists ON PURPOSE for a PATH without the
 * system's own directories, where the real `dscacheutil` is out of reach.
 */
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
  if (argc != 6 || strcmp(argv[1], "-q") != 0 || strcmp(argv[2], "user") != 0 ||
      strcmp(argv[3], "-a") != 0 || strcmp(argv[4], "uid") != 0) {
    fprintf(stderr, "usage: dscacheutil -q user -a uid <uid>\n");
    return 2;
  }
  char *end;
  unsigned long uid = strtoul(argv[5], &end, 10);
  if (*argv[5] == '\0' || *end != '\0') {
    fprintf(stderr, "dscacheutil: not a uid: %s\n", argv[5]);
    return 2;
  }
  struct passwd *pw = getpwuid((uid_t)uid);
  if (pw == NULL) return 1;
  printf("name: %s\nuid: %u\ndir: %s\n", pw->pw_name, (unsigned)pw->pw_uid, pw->pw_dir);
  return 0;
}
