# Etch EDA: Unified Makefile Automation

.PHONY: all test test-verbose verify bench build demo clean native

CC ?= cc

ifeq ($(shell uname -s),Darwin)
    SHLIB_EXT := dylib
    SHLIB_FLAGS := -dynamiclib
else
    SHLIB_EXT := so
    SHLIB_FLAGS := -shared
endif

all: verify test

native:
	@mkdir -p build
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 -O3 -Wall -Wextra -fPIC $(SHLIB_FLAGS) src/native/fast_grid.c $(LDFLAGS) -lm -o build/libfastgrid.$(SHLIB_EXT)

test:
	@./node_modules/.bin/coffee tests/runner.coffee

verify:
	@python3 verify_no_em_dashes.py

bench:
	@./node_modules/.bin/coffee scripts/benchmark.coffee

demo:
	@./bin/etch demo

build:
	@mkdir -p dist
	@./node_modules/.bin/coffee -c -o dist src

clean:
	@rm -rf build dist fab_output test_output
