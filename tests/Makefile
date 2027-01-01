CFLAGS += -std=c11 -Wall -Wextra -Werror -g -fsanitize=address,undefined

test: build/test_core
	./build/test_core

build/%: %.c ../core.h
	@mkdir -p build
	$(CC) $(CFLAGS) -o $@ $<

clean:
	rm -rf build

.PHONY: test clean
