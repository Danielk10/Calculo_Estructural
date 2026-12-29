#!/usr/bin/env bash
# Una sola tabla de unidades de E/S compartida por dos bibliotecas Fortran.
source "$(dirname "$0")/fortran.sh" "$@"
mkdir -p "$build/probe"
cd "$build/probe"
cat > writer.f90 <<'F90'
subroutine begin_io() bind(C)
 implicit none
 open(unit=44, status='scratch', form='formatted', action='readwrite')
 write(44,*) 5050
 rewind(44)
end subroutine
F90
cat > reader.f90 <<'F90'
subroutine end_io(value) bind(C)
 use iso_c_binding
 implicit none
 integer(c_int),intent(out)::value
 logical isopen
 inquire(unit=44,opened=isopen)
 value=-1
 if (isopen) then
   read(44,*) value
   close(44)
 endif
end subroutine
F90
cat > io.c <<'C'
#include <stdio.h>
extern void begin_io(void);
extern void end_io(int *);
int main(void) {
  int n=0;
  begin_io();
  end_io(&n);
  printf("Fortran I/O unit 44 = %d\n", n);
  return n != 5050;
}
C
"$FC" -O2 -c writer.f90 reader.f90
"$CC" -shared $ldflags -Wl,-soname,libwriter.so -o libwriter.so writer.o \
  -L"$prefix/lib" -lgfortran -lgomp -lm -ldl
"$CC" -shared $ldflags -Wl,-soname,libreader.so -o libreader.so reader.o \
  -L"$prefix/lib" -lgfortran -lgomp -lm -ldl
"$CC" $ldflags -fPIE -pie io.c -L. -L"$prefix/lib" -lreader -lwriter -lgfortran -lgomp -o io
"$CC" $ldflags -static io.c reader.o writer.o "$prefix/lib/libgfortran.a" \
  "$prefix/lib/libbacktrace.a" -lm -ldl -o io-static
