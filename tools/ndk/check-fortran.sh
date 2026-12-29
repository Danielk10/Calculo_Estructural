#!/usr/bin/env bash
source "$(dirname "$0")/fortran.sh" "$@"
out="$build/probe"
mkdir -p "$out"
cd "$out"
cat > sum.f90 <<'F90'
subroutine calc(x,workers) bind(C,name='calc')
 use iso_c_binding
 implicit none
 integer(c_int),intent(out)::x, workers
 integer,external::omp_get_num_threads
 integer i
 x=0
 workers=0
!$omp parallel do reduction(+:x) reduction(max:workers)
 do i=1,100
   x=x+i
   workers=omp_get_num_threads()
 enddo
!$omp end parallel do
end subroutine
F90
cat > main.cc <<'CPP'
#include <cstdio>
extern "C" void calc(int*,int*);
extern "C" void omp_set_num_threads(int);
int main() {
  for (int n = 1; n <= 4; n *= 4) {
    omp_set_num_threads(n);
    int x = -1;
    int workers = 0;
    calc(&x, &workers);
    std::printf("%d: %d\n", workers, x);
    if (workers != n || x != 5050) return 1;
  }
}
CPP
"$FC" -fopenmp -O2 -c sum.f90
"$CXX" -fPIE -pie $ldflags -static-libstdc++ main.cc sum.o "$prefix/lib/libgomp.a" -lm -ldl -o sum
"$bin/llvm-nm" sum | grep -E ' T GOMP_parallel$'
"$READELF" -d sum | grep NEEDED
"$READELF" -lW sum | grep LOAD
# Permite probar el código RISC-V incluso sin una imagen del sistema.
"$CXX" -static $ldflags main.cc sum.o "$prefix/lib/libgomp.a" -lm -ldl -o sum-static
