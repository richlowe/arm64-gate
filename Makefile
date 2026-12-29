# This prevents GNU make from being able to parse this Makefile. Otherwise, it
# mostly works but with a couple of surprising differences.
$(NOSUCH) GNU_MAKE_CANNOT_PARSE_THIS +=

# The directory where downloaded source is extracted
SRCS=$(PWD)/src

# The directory where build output lands for extra bits
BUILDS=$(PWD)/build
#
# The area where our cross tools land
CROSS=$(BUILDS)/cross

# An AArch64 sysroot to the degree we need one
SYSROOT=$(BUILDS)/sysroot

# The directory where we mark things as built, because we're lazy
STAMPS=$(PWD)/stamps

# Where source archives end up
ARCHIVES=$(PWD)/archives

# Max jobs for sub-builds
MAX_JOBS= 12

BLDENV= $(PWD)/illumos-gate/usr/src/tools/scripts/bldenv
NIGHTLY= $(PWD)/illumos-gate/usr/src/tools/scripts/nightly

# OmniOS puts GMP headers in a weird place, know where to find them.
GMPINCDIR= /usr/include/gmp

HOST_ARCH.cmd= uname -p
HOST_ARCH= $(HOST_ARCH.cmd:sh)

# XXXARM: We can't .KEEP_STATE because something confuses everything
# (directory changes in rules?) and it gets bogus dependencies and always
# rebuilds everything.

all:
	@echo "Targets:"
	@echo
	@echo "    download - fetch required sources"
	@echo "       setup - build all pre-requisites"
	@echo "     illumos - build illumos"
	@echo "       image - build illumos ZFS image"
	@echo "   qemu-disk - build QEMU disk image"
	@echo "   rpi4-disk - build Raspberry Pi 4 disk image"
	@echo "        disk - build all disk images"
	@echo
	@echo "These are usually run one at a time, in the order shown above."
	@echo "See README.md for more information."

SETUP_TARGETS =			\
	arm-trusted-firmware	\
	barn			\
	binutils-gdb		\
	boot-gcc		\
	dtc			\
	gcc			\
	perl			\
	sgs			\
	sysroot			\
	u-boot			\
	u-boot-rpi4		\
	u-boot-qemu

SYSROOT_PUBLISHER=	omnios
EXTRA_PUBLISHERS=	extra.omnios
SYSROOT_REPO=		https://pkg.omnios.org/bloody/braich
SYSROOT_PKGS=						\
	pkg:/library/glib2				\
	pkg:/library/idnkit				\
	pkg:/library/libxml2				\
	pkg:/library/nspr				\
	pkg:/library/security/openssl-3			\
	pkg:/library/zlib				\
	pkg:/media/xorriso				\
	pkg:/shell/bash					\
	pkg:/system/library/c-runtime			\
	pkg:/system/library/dbus			\
	pkg:/system/library/libdbus-glib		\
	pkg:/system/library/mozilla-nss			\
	pkg:/system/management/snmp/net-snmp

DOWNLOADS_i386=gcc perl
DOWNLOADS_aarch64=

DOWNLOADS=				\
	arm-trusted-firmware		\
	barn				\
	binutils-gdb			\
	dtc				\
	$(DOWNLOADS_$(HOST_ARCH))	\
	illumos-gate			\
	$(SYSROOT_PUBLISHER)		\
	rpi-firmware			\
	u-boot

PERLVER=5.44.0
PERLCROSSVER=1.6.4
PERLMAJVER.cmd= echo $(PERLVER) | cut -d. -f1,2
PERLMAJVER= $(PERLMAJVER.cmd:sh)

$(STAMPS)/download-perl-stamp:
	wget -O $(ARCHIVES)/perl-$(PERLVER).tar.gz \
	    https://www.cpan.org/src/5.0/perl-$(PERLVER).tar.gz
	/bin/tar -xf archives/perl-$(PERLVER).tar.gz -C $(SRCS)
	wget -O $(ARCHIVES)/perl-cross-$(PERLCROSSVER).tar.gz \
	    https://github.com/arsv/perl-cross/releases/download/$(PERLCROSSVER)/perl-cross-$(PERLCROSSVER).tar.gz
	/bin/tar -xf $(ARCHIVES)/perl-cross-$(PERLCROSSVER).tar.gz -C $(SRCS)
	rsync -a $(SRCS)/perl-cross-$(PERLCROSSVER)/* $(SRCS)/perl-$(PERLVER)/
	cd $(SRCS)/perl-$(PERLVER) && \
	    patch -p1 < $(PWD)/patches/perl-configure.patch && \
	    patch -p1 < $(PWD)/patches/perl-5.44.0.patch && \
	touch $@

$(STAMPS)/download-gcc-stamp:
	git clone --shallow-since=2019-01-01 -b il-14_3_0-arm64 \
	    https://github.com/richlowe/gcc $(SRCS)/gcc && \
	touch $@

BINUTILSVER=2.43.1
BINUTILSVERDASH.cmd= echo $(BINUTILSVER) | tr . -
BINUTILSVERDASH= $(BINUTILSVERDASH.cmd:sh)
$(STAMPS)/download-binutils-gdb-stamp:
	git clone --shallow-since=2019-01-01 -b illumos-arm64-$(BINUTILSVERDASH) \
	    https://github.com/richlowe/binutils-gdb $(SRCS)/binutils-gdb && \
	touch $@

$(STAMPS)/download-illumos-gate-stamp:
	git clone -b arm64-gate https://github.com/richlowe/illumos-gate && \
	touch $@

UBOOTVER=v2025.10
$(STAMPS)/download-u-boot-stamp:
	git clone --shallow-since=2019-01-01 -b $(UBOOTVER) \
	    https://github.com/u-boot/u-boot $(SRCS)/u-boot && \
	cd $(SRCS)/u-boot && patch -p1 < $(PWD)/patches/u-boot.patch && \
	touch $@

ARMFWVER=lts-v2.10.11
$(STAMPS)/download-arm-trusted-firmware-stamp:
	git clone --depth=1 --branch $(ARMFWVER) \
	    https://github.com/ARM-software/arm-trusted-firmware \
	    $(SRCS)/arm-trusted-firmware && \
	touch $@

$(STAMPS)/download-barn-stamp:
	curl -fLo $(SRCS)/barn.c \
	    https://github.com/omniosorg/kayak/raw/master/src/barn.c && \
	touch $@

RPIFWVER=1.20241126
$(STAMPS)/download-rpi-firmware-stamp:
	wget -O $(ARCHIVES)/firmware-$(RPIFWVER).tar.gz \
	    https://github.com/raspberrypi/firmware/archive/refs/tags/$(RPIFWVER).tar.gz
	/bin/tar -xf $(ARCHIVES)/firmware-$(RPIFWVER).tar.gz -C $(SRCS) \
	    firmware-$(RPIFWVER)/boot && \
	touch $@

# XXXARM: We specify what we extract, because the release tarball contains a
# GNU tar-ism we don't understand.
DTCVER=1.7.2
$(STAMPS)/download-dtc-stamp:
	wget -O $(ARCHIVES)/dtc-$(DTCVER).tar.gz \
	    https://git.kernel.org/pub/scm/utils/dtc/dtc.git/snapshot/dtc-$(DTCVER).tar.gz
	/bin/tar -xf $(ARCHIVES)/dtc-$(DTCVER).tar.gz -C $(SRCS) dtc-$(DTCVER) && \
	touch $@

# there are publishers we set for the images but we don't download any packages
# from these to the local package cache (since we don't need it for the build and neither
# seed anything from it to the image);
# pkg(7) gets upset if one of the package repositories does not know about a publisher,
# so we set additional publishers to the cache package repository
$(ARCHIVES)/$(SYSROOT_PUBLISHER): $(ARCHIVES)
	pkgrepo -s $@ create
	pkgrepo -s $@ add-publisher $(EXTRA_PUBLISHERS)

download-$(SYSROOT_PUBLISHER): $(ARCHIVES)/$(SYSROOT_PUBLISHER)
	pkgrecv -s $(SYSROOT_REPO) -r -m latest -d $^ entire build-essential $(SYSROOT_PKGS)

$(STAMPS)/download-$(SYSROOT_PUBLISHER)-stamp: $(ARCHIVES)/$(SYSROOT_PUBLISHER)
	pkgrecv -s $(SYSROOT_REPO) -r -m latest -d $(ARCHIVES)/$(SYSROOT_PUBLISHER) \
	    entire build-essential $(SYSROOT_PKGS) && \
	touch $@

download: $(DOWNLOADS:%=$(STAMPS)/download-%-stamp)
$(DOWNLOADS:%=$(STAMPS)/download-%-stamp): $(ARCHIVES) $(SRCS) $(STAMPS)

setup: $(SETUP_TARGETS:%=$(STAMPS)/%-stamp)
$(SETUP_TARGETS:%=$(STAMPS)/%-stamp): $(BUILDS) $(STAMPS)

sysroot: $(STAMPS)/sysroot-stamp
$(STAMPS)/sysroot-stamp:
	pkg image-create -f --zone \
	    --publisher $(SYSROOT_PUBLISHER)=$(ARCHIVES)/$(SYSROOT_PUBLISHER) \
	    --variant variant.arch=aarch64 \
	    --facet osnet-lock=false \
	    --facet doc.man=false \
	    $(SYSROOT) && \
	pkg -R $(SYSROOT) install $(SYSROOT_PKGS) && \
	touch $@

update-sysroot: $(STAMPS)/sysroot-stamp
	PKG_SUCCESS_ON_NOP=1 pkg -R $(SYSROOT) update

binutils-gdb: $(STAMPS)/binutils-gdb-stamp
$(STAMPS)/binutils-gdb-stamp: $(STAMPS)/sysroot-stamp
	mkdir -p $(BUILDS)/binutils-gdb && \
	(cd $(BUILDS)/binutils-gdb && \
	$(SRCS)/binutils-gdb/configure \
	    CFLAGS='-std=gnu17' \
	    --with-sysroot \
	    --build=$(HOST_ARCH)-unknown-solaris2.11 \
	    --target=aarch64-unknown-solaris2.11 \
	    --with-gmp-include="$(GMPINCDIR)" \
	    --prefix=$(CROSS) \
	    --enable-initfini-array && \
	gmake -j $(MAX_JOBS) -L CPPFLAGS+='-I/usr/xpg4/include -I$(GMPINCDIR)' && \
	gmake -j $(MAX_JOBS) install) && \
	if [ "$(HOST_ARCH)" = "aarch64" ]; then \
	    cd $(CROSS)/bin && \
	    for t in addr2line ar as c++filt elfedit gprof ld ld.bfd nm objcopy objdump ranlib readelf size strings strip; do \
	        [ -x "$$t" ] && ln -sf "$$t" "aarch64-unknown-solaris2.11-$$t"; \
	    done; \
	fi && \
	touch $@

# Build a tools ld and headers and copy them into the sysroot (in the normal
# place)
sgs: $(STAMPS)/sgs-stamp
$(STAMPS)/sgs-stamp: $(STAMPS)/sysroot-stamp
	(cd illumos-gate && \
	 $(BLDENV) -T aarch64 ../env/aarch64 'cd usr/src/; make -j $(MAX_JOBS) bldtools sgs' && \
	 rsync -a usr/src/tools/proto/root_$(HOST_ARCH)-nd/ $(CROSS)/ && \
	 mkdir -p $(SYSROOT)/usr/include && \
	 rsync -a proto/root_aarch64/usr/include/ $(SYSROOT)/usr/include/) && \
	touch $@

# Skip building boot-gcc, gcc, and perl on native AArch64, symlink host tools
# into $(CROSS) instead:

boot-gcc: $(STAMPS)/boot-gcc-stamp
$(STAMPS)/boot-gcc-stamp: $(STAMPS)/sgs-stamp $(STAMPS)/binutils-gdb-stamp
	$(BOOT_GCC_CMD_$(HOST_ARCH)) && \
	touch $@

WITH_HEADERS_i386    = --with-headers=$(SYSROOT)/usr/include
WITH_HEADERS_aarch64 =

WITH_LD_i386    = -with-ld=$(CROSS)/opt/onbld/bin/amd64/ld
WITH_LD_aarch64 = -with-ld=$(CROSS)/opt/onbld/bin/aarch64/ld

# Note lp64 only, the default is multilib
COMMON_GCC_OPTS=						\
	--with-gmp-include=$(GMPINCDIR)				\
	--target=aarch64-unknown-solaris2.11			\
	--with-abi=lp64						\
	--prefix=$(CROSS)					\
	--enable-languages=c,c++				\
	--with-build-sysroot=$(SYSROOT)				\
	--enable-c99						\
	--disable-libquadmath					\
	--disable-libmudflag					\
	--disable-libgomp					\
	--disable-decimal-float					\
	--disable-libitm					\
	--disable-libsanitizer					\
	--disable-libvtv					\
	--disable-libcilkcrts					\
	--with-system-zlib					\
	--enable-__cxa-atexit					\
	--enable-initfini-array					\
	$(WITH_HEADERS_$(HOST_ARCH))				\
	--with-gnu-as						\
	--with-as=$(CROSS)/bin/aarch64-unknown-solaris2.11-as	\
	--without-gnu-ld					\
	$(WITH_LD_$(HOST_ARCH))

# This is the bootstrap GCC used to build bootstrap bits we can then use when
# building a real GCC
BOOT_GCC_CMD_aarch64 = @true
BOOT_GCC_CMD_i386 = \
	mkdir -p $(BUILDS)/boot-gcc && \
	(cd $(BUILDS)/boot-gcc; \
	$(SRCS)/gcc/configure $(COMMON_GCC_OPTS) \
	    --disable-shared \
	    --disable-libstdcxx \
	    --disable-libatomic \
	    --enable-warn-rwx-segments=no && \
	gmake -j $(MAX_JOBS) && \
	gmake -j $(MAX_JOBS) install && \
	rm -fr $(CROSS)/lib/gcc/aarch64-unknown-solaris2.11/10.4.0/include-fixed)

gcc: $(STAMPS)/gcc-stamp
$(STAMPS)/gcc-stamp: $(STAMPS)/boot-gcc-stamp
	$(GCC_CMD_$(HOST_ARCH)) && \
	touch $@

HOST_GCC_DIR=/opt/gcc-14

GCC_CMD_aarch64 = \
	mkdir -p $(CROSS)/bin && \
	for t in gcc g++ cpp gcov gcc-ar gcc-nm gcc-ranlib; do \
	    [ -x "$(HOST_GCC_DIR)/bin/$$t" ] && \
	        ln -sf "$(HOST_GCC_DIR)/bin/$$t" "$(CROSS)/bin/aarch64-unknown-solaris2.11-$$t" && \
	        ln -sf "$(HOST_GCC_DIR)/bin/$$t" "$(CROSS)/bin/$$t"; \
	done
GCC_CMD_i386 = \
	mkdir -p $(BUILDS)/gcc && \
	(cd $(BUILDS)/gcc; \
	env CFLAGS_FOR_TARGET="-g -O2 -mno-outline-atomics -mtls-dialect=trad" \
	    CXXFLAGS_FOR_TARGET="-g -O2 -mno-outline-atomics -mtls-dialect=trad" \
	$(SRCS)/gcc/configure $(COMMON_GCC_OPTS) && \
	gmake -j $(MAX_JOBS) && \
	gmake -j $(MAX_JOBS) install && \
	rm -fr $(CROSS)/lib/gcc/aarch64-unknown-solaris2.11/10.4.0/include-fixed)

perl: $(STAMPS)/perl-stamp
$(STAMPS)/perl-stamp: $(STAMPS)/gcc-stamp
	$(PERL_CMD_$(HOST_ARCH)) && \
	touch $@

PERL_CMD_aarch64 = \
	mkdir -p $(CROSS)/usr/perl5 && \
	ln -sfn /usr/perl5/$(PERLMAJVER) $(CROSS)/usr/perl5/$(PERLMAJVER)

# XXXARM:
# out of tree build is broken for the cross miniperl
# the cross miniperl build requires gnu tools
# miniperl is racy (i.e. xconfig.h is not re-generated before the build uses it)
# configure breaks with certain locale settings
PERL_CMD_i386 = \
	(cd $(SRCS)/perl-$(PERLVER) && \
	env PATH="/usr/gnu/bin:$$PATH" LC_ALL=C.UTF-8 \
	./configure \
	    --target=aarch64-unknown-solaris2.11 \
	    --host-libs="m" \
	    --host-set-osname=solaris \
	    --sysroot=$(SYSROOT) \
	    -Dccdlflags= \
	    -Dusethreads \
	    -Duseshrplib \
	    -Dusemultiplicity \
	    -Duselargefiles \
	    -Duse64bitall \
	    -Dmyhostname=localhost \
	    -Umydomain \
	    -Dmyuname=sunos \
	    -Dosname=solaris \
	    -Dmake=gmake \
	    -Dcc=$(CROSS)/bin/aarch64-unknown-solaris2.11-gcc \
	    -Dcpp=$(CROSS)/bin/aarch64-unknown-solaris2.11-cpp \
	    -Dar=$(CROSS)/bin/aarch64-unknown-solaris2.11-ar \
	    -Dnm=$(CROSS)/bin/aarch64-unknown-solaris2.11-nm \
	    -Dranlib=$(CROSS)/bin/aarch64-unknown-solaris2.11-ranlib \
	    -Dreadelf=$(CROSS)/bin/aarch64-unknown-solaris2.11-readelf \
	    -Dobjdump=$(CROSS)/bin/aarch64-unknown-solaris2.11-objdump \
	    -Doptimize="-O3" \
	    -Dprefix=$(CROSS)/usr/perl5/$(PERLMAJVER) \
	    -Ulocincpth= \
	    -Uloclibpth= && \
	sed -i "s/^d_setenv=.*/d_setenv='undef'/g" xconfig.sh && \
	sed -i "s/^d_unsetenv=.*/d_unsetenv='undef'/g" xconfig.sh && \
	gmake miniperl && \
	gmake -j $(MAX_JOBS) modules && \
	mkdir -p $(CROSS)/usr/perl5/$(PERLMAJVER)/bin && \
	mkdir -p $(CROSS)/usr/perl5/$(PERLMAJVER)/lib/aarch64-solaris-64/CORE && \
	cp -f miniperl $(CROSS)/usr/perl5/$(PERLMAJVER)/bin/perl && \
	rsync -a lib/* $(CROSS)/usr/perl5/$(PERLMAJVER)/lib/aarch64-solaris-64/ && \
	ln -sf ./aarch64-solaris-64/ExtUtils $(CROSS)/usr/perl5/$(PERLMAJVER)/lib/ExtUtils && \
	cp -f *.h $(CROSS)/usr/perl5/$(PERLMAJVER)/lib/aarch64-solaris-64/CORE/)

M64_i386 = -m64
M64_aarch64 =

HOSTLDLIBS_aarch64 = -L/opt/ooce/lib -lnsl -lsocket
HOSTLDLIBS_i386 = -L/opt/ooce/lib/amd64 -lnsl -lsocket

U_BOOT_ARGS =							\
	HOSTCC="gcc $(M64_$(HOST_ARCH))"			\
	AR=gar							\
	HOSTCFLAGS="-I/opt/ooce/include"			\
	HOSTLDLIBS="$(HOSTLDLIBS_$(HOST_ARCH))"			\
	NO_PYTHON=1

u-boot: $(STAMPS)/u-boot-stamp
$(STAMPS)/u-boot-stamp: $(STAMPS)/sysroot-stamp
	mkdir -p $(BUILDS)/u-boot && \
	gmake -C $(SRCS)/u-boot V=1 O=$(BUILDS)/u-boot \
	    $(U_BOOT_ARGS) sandbox_defconfig && \
	gmake -C $(SRCS)/u-boot V=1 O=$(BUILDS)/u-boot \
	    $(U_BOOT_ARGS) tools && \
	touch $@

u-boot-rpi4: $(STAMPS)/u-boot-rpi4-stamp
$(STAMPS)/u-boot-rpi4-stamp: $(STAMPS)/u-boot-stamp $(STAMPS)/gcc-stamp
	mkdir -p $(BUILDS)/u-boot-rpi4
	gmake -C $(SRCS)/u-boot V=1 O=$(BUILDS)/u-boot-rpi4 \
	    $(U_BOOT_ARGS) \
	    CROSS_COMPILE=$(CROSS)/bin/aarch64-unknown-solaris2.11- \
	    ARCH=arm rpi_4_defconfig u-boot u-boot.bin && \
	touch $@

u-boot-qemu: $(STAMPS)/u-boot-qemu-stamp
$(STAMPS)/u-boot-qemu-stamp: $(STAMPS)/u-boot-stamp $(STAMPS)/gcc-stamp
	mkdir -p $(BUILDS)/u-boot-qemu
	gmake -C $(SRCS)/u-boot V=1 O=$(BUILDS)/u-boot-qemu \
	    $(U_BOOT_ARGS) \
	    CROSS_COMPILE=$(CROSS)/bin/aarch64-unknown-solaris2.11- \
	    ARCH=arm qemu_arm64_defconfig u-boot u-boot.bin && \
	touch $@

arm-trusted-firmware: $(STAMPS)/arm-trusted-firmware-stamp
$(STAMPS)/arm-trusted-firmware-stamp: $(STAMPS)/gcc-stamp $(STAMPS)/dtc-stamp
	rsync -a $(SRCS)/arm-trusted-firmware/ \
	    $(BUILDS)/arm-trusted-firmware/ && \
	rm -rf $(BUILDS)/arm-trusted-firmware/.git && \
	CROSS_COMPILE=$(CROSS)/bin/aarch64-unknown-solaris2.11- \
	DTC=$(CROSS)/bin/dtc \
	gmake -C $(BUILDS)/arm-trusted-firmware -j $(MAX_JOBS) \
	    PLAT=rpi4 DEBUG=1 SMC_PCI_SUPPORT=1 bl31 && \
	touch $@

barn: $(STAMPS)/barn-stamp
$(STAMPS)/barn-stamp: $(SRCS)/barn.c
	gcc $(M64_$(HOST_ARCH)) -o $(BUILDS)/barn $(SRCS)/barn.c -lnvpair && \
	touch $@

dtc: $(STAMPS)/dtc-stamp
$(STAMPS)/dtc-stamp: $(STAMPS)/sysroot-stamp
	rsync -a $(SRCS)/dtc-$(DTCVER)/ $(BUILDS)/dtc-$(DTCVER)/ && \
	rm -rf $(BUILDS)/dtc-$(DTCVER)/.git && \
	gmake -C $(BUILDS)/dtc-$(DTCVER) \
	    NO_PYTHON=1 \
	    SHAREDLIB_LDFLAGS="-shared -Wl,-soname" && \
	gmake -C $(BUILDS)/dtc-$(DTCVER) PREFIX=$(CROSS) \
	    NO_YAML=1 \
	    NO_PYTHON=1 \
	    INSTALL=/usr/gnu/bin/install install && \
	touch $@

illumos: $(STAMPS)/illumos-stamp
$(STAMPS)/illumos-stamp: $(SETUP_TARGETS:%=$(STAMPS)/%-stamp)
	(cd illumos-gate && \
	 $(NIGHTLY) -T aarch64 ../env/aarch64) && \
	touch $@

image: $(PWD)/out/illumos.zfs
$(PWD)/out/illumos.zfs: $(STAMPS)/illumos-stamp
	ksh tools/build_image.sh

qemu-disk: $(PWD)/out/illumos.zfs
	ksh tools/build_qemu.sh

rpi4-disk: $(PWD)/out/illumos.zfs
	ksh tools/build_rpi4.sh

disk: qemu-disk rpi4-disk

$(BUILDS):
	mkdir -p $@
$(STAMPS):
	mkdir -p $@
$(ARCHIVES):
	mkdir -p $@
$(SRCS):
	mkdir -p $@
$(CROSS):
	mkdir -p $@

clean-illumos:
	(cd illumos-gate && \
	 rm -fr packages && \
	 rm -fr proto && \
	 $(BLDENV) -T aarch64 ../env/aarch64 \
	     'cd usr/src; make -j $(MAX_JOBS) clobber') && \
	 rm -f $(STAMPS)/illumos-stamp

clean: clean-illumos
	rm -fr $(BUILDS) $(STAMPS)

clobber:
	rm -fr $(BUILDS) $(STAMPS) $(ARCHIVES) $(SRCS) illumos-gate

FRC:
