#include "MLBridge.h"
#include <stdio.h>
int main(int argc, char **argv) {
  for (int i=1; i<argc; ++i) {
    SFEncoder *m=sf_open(argv[i],4);
    if (!m) {fprintf(stderr,"%s\n",sf_error()); return 1;}
    sf_close(m);
  }
  return 0;
}
