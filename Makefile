NVC := nvc --std=2008
WORK := build/work
NVCW := $(NVC) --work=$(WORK)

SRC := src/sqrt_stage.vhd src/sqrt.vhd src/div.vhd

TBS := sqrt_seq_tb sqrt_pipelined_tb div_seq_tb div_pipelined_tb

.PHONY: all compile $(TBS) clean

all: $(TBS)

compile: build/src.stamp

build/src.stamp: $(SRC)
	@mkdir -p build
	$(NVCW) -a $(SRC)
	@touch $@

build/%.analysed: tb/%.vhd build/src.stamp
	$(NVCW) -a $<
	@touch $@

build/%.elab: build/%.analysed
	$(NVCW) -e $*
	@touch $@

$(TBS): %: build/%.elab
	$(NVCW) -r $* --wave=build/$*.fst
	gtkwave build/$*.fst

clean:
	rm -rf build
