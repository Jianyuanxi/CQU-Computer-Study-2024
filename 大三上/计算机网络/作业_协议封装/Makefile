CC      ?= gcc
CFLAGS  ?= -std=c99 -Wall -Wextra -O2
CFLAGS  += -Iinclude
LIB      = src/common.c src/fileio.c src/udp_encap.c src/udp_decap.c \
           src/ip_encap.c src/ip_decap.c src/ip_frag.c src/eth_encap.c src/eth_decap.c

all: build/netpdu build/test_layers

build/netpdu: $(LIB) src/main.c include/proto.h
	@mkdir -p build
	$(CC) $(CFLAGS) -o $@ $(LIB) src/main.c

build/test_layers: $(LIB) tests/test_layers.c tests/vectors.h include/proto.h
	@mkdir -p build
	$(CC) $(CFLAGS) -Itests -o $@ $(LIB) tests/test_layers.c

test: build/test_layers
	./build/test_layers

clean:
	rm -rf build frame.bin frame.pcap

.PHONY: all test clean
