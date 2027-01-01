NVC := nvc --std=2008
WORK := build/work
NVCW := $(NVC) --work=$(WORK)

SRC := src/sqrt_stage.vhd src/sqrt.vhd src/div.vhd src/nbody_pipeline.vhd src/nbody_accum.vhd
TBS := sqrt_seq_tb sqrt_pipelined_tb div_seq_tb div_pipelined_tb nbody_pipeline_tb nbody_accum_tb
PKG := pkg/nbody_pkg.vhd pkg/nbody_util.vhd

.PHONY: all compile $(TBS) clean

all: $(TBS)

compile: build/src.stamp

build/src.stamp: $(SRC) $(PKG)
	@mkdir -p build
	$(NVCW) -a $(PKG) $(SRC)
	@touch $@

build/%.analysed: tb/%.vhd build/src.stamp
	$(NVCW) -a $<
	@touch $@

build/%.elab: build/%.analysed
	$(NVCW) -e $*
	@touch $@

$(TBS): %: build/%.elab
	$(NVCW) -r $* --dump-arrays --wave=build/$*.fst
	gtkwave build/$*.fst

clean:
	rm -rf build
