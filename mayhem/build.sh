#!/usr/bin/env bash
#
# mayhem/build.sh — build this repo's fuzz harness(es). EDIT per repo.
#
# Runs inside the commit image (mayhem/Dockerfile) as `mayhem` in /mayhem. The base image
# (ghcr.io/savantenvs/base) already exports the build contract — use these, don't redefine:
#   CC, CXX             stock clang / clang++
#   LIB_FUZZING_ENGINE  -fsanitize=fuzzer   (link into each harness that has a LLVMFuzzer entry)
#   SANITIZER_FLAGS     -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer
#                       (ASan + UBSan, both set to HALT — so Mayhem catches memory AND UB defects)
#   DEBUG_FLAGS         -g -gdwarf-3   (DWARF debug info — always on for fuzz/standalone builds,
#                       independent of the sanitizer off-switch; DWARF version must be < 4)
#   RUST_DEBUG_FLAGS    -C debuginfo=2 -C force-frame-pointers=yes -C llvm-args=-gdwarf-3
#                       (thread through RUSTFLAGS on every cargo-fuzz build)
#   GO_DEBUG_FLAGS      -gcflags=all=-N -l
#                       (thread through go build / go-fuzz-build so the linked ELF keeps symbols)
#   SRC                 /mayhem (the repo source)
#
# Contract: build EVERYTHING here — one runnable binary per fuzz harness, AND the project's test
# suite (so mayhem/test.sh only has to RUN it, never compile). Keep it ADDITIVE (build upstream as
# upstream documents; don't edit upstream files). IMPORTANT: build the PROJECT ITSELF with
# $SANITIZER_FLAGS and $DEBUG_FLAGS (not just the harness) so the fuzzed code is instrumented
# AND carries DWARF < 4 symbols — otherwise ASan/UBSan only see the harness, not the library
# you're trying to find bugs in, and backtraces won't resolve project source lines. Build the TEST
# suite with the project's NORMAL flags (a clean, independent build) so test.sh stays an honest
# functional oracle and won't false-fail on benign UB. Leave the test binary/runner where test.sh
# expects it.
set -euo pipefail

# clang rejects SOURCE_DATE_EPOCH='' (empty) — it must be unset or a valid integer.
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

# Build knobs come from the ENVIRONMENT (overridable), with sane defaults — no if-statements,
# just parameter-expansion fallbacks. Default sanitizers are the base's ASan+UBSan (halting); override
# per build via the Dockerfile's `--build-arg SANITIZER_FLAGS="..."`.
# NB: SANITIZER_FLAGS uses `=` (no colon) on purpose — `=` only fills when the var is UNSET, so an
# explicit EMPTY value (`--build-arg SANITIZER_FLAGS=`) is honored and builds with NO sanitizers
# (useful when you want the program's natural crash / full backtrace, not an ASan report). The other
# knobs use `:=` (default on empty too). MAYHEM_JOBS sets build parallelism (falls back to nproc).
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
# DEBUG_FLAGS carries DWARF debug info INDEPENDENTLY of the sanitizer off-switch (so an empty
# SANITIZER_FLAGS still yields DWARF symbols). DWARF MUST be < 4 (Mayhem triage can't read >=4); clang-19's
# plain `-g` emits DWARF-5, so `-gdwarf-3` is explicit. Apply $DEBUG_FLAGS to the fuzz/harness/standalone
# builds (NOT the test/oracle build). Rust/Go carry the same intent via their language flags below.
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${RUST_DEBUG_FLAGS:=-C debuginfo=2 -C force-frame-pointers=yes -C llvm-args=-gdwarf-3}"
: "${GO_DEBUG_FLAGS:=-gcflags=all=-N -l}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
# COVERAGE_FLAGS: empty by default → no effect on the normal oracle build. Set it via the Dockerfile's
# `--build-arg COVERAGE_FLAGS="-fprofile-instr-generate -fcoverage-mapping"` to instrument the TEST
# build for source-coverage measurement (how much of the project the test suite actually exercises —
# a quality signal for the oracle; complements the anti-reward-hack sabotage check). APPEND it to the
# test build's compile+link flags in step 3 (NOT the fuzz build); after `test.sh` runs, merge with
# `llvm-profdata` and report with `llvm-cov`. Empty value is honored (`=`, not `:=`).
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS RUST_DEBUG_FLAGS GO_DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"

AFF3CT_VER=3.0.2
TARGETS="esn0_to_sigma alist qc interleaver_user codebook frozenbits_file pretransform_file"

# 0) The git submodules are cached in the image (Dockerfile). A checkout that did not init them has
#    empty lib/<dep> directories: fill them from the cache (idempotent; never overwrites).
dep() { # <lib dir> <cache dir> <marker file>
  if [ ! -e "$SRC/lib/$1/$3" ]; then
    mkdir -p "$SRC/lib/$1"
    cp -rn /opt/toolchains/deps/$2/src/. "$SRC/lib/$1/"
  fi
}
dep streampu streampu-1b46d98 CMakeLists.txt
dep cli cli-1469711 src/cli.hpp
dep MIPP MIPP-9582f84 include/mipp.h
dep date date-e5c69d8 include/date/date.h

CMAKE_COMMON=(-DAFF3CT_OVERRIDE_VERSION=$AFF3CT_VER -DAFF3CT_COMPILE_STATIC_LIB=ON -DAFF3CT_COMPILE_SHARED_LIB=OFF
              -DAFF3CT_EXT_STRINGS=ON)

# 1) Sanitized library + CLI (the fuzzed code is instrumented, DWARF 3). The CLI links lsan_off.o too
#    (LeakSanitizer off, see mayhem/lsan_off.cc).
mkdir -p build-fuzz
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$SRC/build-fuzz/lsan_off.o"
cmake -S . -B build-fuzz -G Ninja "${CMAKE_COMMON[@]}" -DAFF3CT_COMPILE_EXE=ON \
      -DCMAKE_C_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS" \
      -DCMAKE_CXX_FLAGS="-O1 $SANITIZER_FLAGS $DEBUG_FLAGS" \
      -DCMAKE_EXE_LINKER_FLAGS="$SANITIZER_FLAGS $SRC/build-fuzz/lsan_off.o"
cmake --build build-fuzz -j"$MAYHEM_JOBS"
LIB="$(ls "$SRC"/build-fuzz/lib/libaff3ct-*.a | head -1) $(find "$SRC/build-fuzz/lib/streampu/lib/cpptrace" -name libcpptrace.a | head -1)"
cp "$SRC/build-fuzz/bin/aff3ct-$AFF3CT_VER" /mayhem/aff3ct-GIT-NOTFOUND 2>/dev/null || \
  cp "$(ls "$SRC"/build-fuzz/bin/aff3ct-* | head -1)" /mayhem/aff3ct-GIT-NOTFOUND

INC=(-I"$SRC/include" -I"$SRC/lib/streampu/include" -I"$SRC/lib/streampu/lib/rang/include"
     -I"$SRC/lib/streampu/lib/json/include" -I"$SRC/lib/streampu/lib/cpptrace/include" -I"$SRC/lib/cli/src" -I"$SRC/lib/MIPP/include"
     -I"$SRC/lib/date/include/date" -DAFF3CT_EXT_STRINGS -DAFF3CT_MULTI_PREC -DAFF3CT_POLAR_BIT_PACKING -DMIPP_ENABLE_BACKTRACE -DSPU_COLORS -DSPU_STACKTRACE)

# 2) Harnesses: libFuzzer binary + a standalone run-once reproducer each. lsan_off.o disables LeakSanitizer.
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o /tmp/lsan_off.o
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o /tmp/standalone_main.o
for t in $TARGETS; do
  $CXX -std=gnu++11 -O1 $SANITIZER_FLAGS $DEBUG_FLAGS "${INC[@]}" $LIB_FUZZING_ENGINE \
      "$SRC/mayhem/fuzz_$t.cpp" /tmp/lsan_off.o $LIB -pthread -ldl -o "/mayhem/fuzz_$t"
  $CXX -std=gnu++11 -O1 $SANITIZER_FLAGS $DEBUG_FLAGS "${INC[@]}" \
      "$SRC/mayhem/fuzz_$t.cpp" /tmp/standalone_main.o /tmp/lsan_off.o $LIB -pthread -ldl -o "/mayhem/fuzz_$t-standalone"
done

# 3) Test build: the library with the project's NORMAL flags, no sanitizers, plus the known-answer test.
cmake -S . -B build-tests -G Ninja "${CMAKE_COMMON[@]}" -DAFF3CT_COMPILE_EXE=OFF \
      -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="-O1 $COVERAGE_FLAGS"
cmake --build build-tests -j"$MAYHEM_JOBS"
TLIB="$(ls "$SRC"/build-tests/lib/libaff3ct-*.a | head -1) $(find "$SRC/build-tests/lib/streampu/lib/cpptrace" -name libcpptrace.a | head -1)"
$CXX -std=gnu++11 -O1 $COVERAGE_FLAGS "${INC[@]}" "$SRC/mayhem/kat_test.cpp" $TLIB -pthread -ldl -o /mayhem/aff3ct_kat_test
