SHELL := /usr/bin/env bash
export TREZOR_FIRMWARE_DIR ?= $(abspath ../trezor-firmware)
USB_GADGET_SUPERVISOR_DIR ?= $(abspath ../usb-gadget-supervisor)

.DEFAULT_GOAL := check

.PHONY: all check check-legacy-usb check-safe3-usb check-platform check-upstream check-worker-boundary check-safe3-random init \
	init-baseline safe3-baseline safe3-display safe3-input upstream-baseline \
	safe3-usb worker

all: check

init:
	./scripts/init-upstream.sh

init-baseline: init

check: check-upstream check-worker-boundary check-platform check-safe3-random check-legacy-usb check-safe3-usb

check-upstream:
	./scripts/check-upstream.sh

check-worker-boundary:
	@grep -q 'TREZOR_MODEL=T3B1' mk/safe3-worker.mk
	@grep -q 'build/safe3-t3b1' mk/safe3-worker.mk
	@grep -q 'legacy/firmware/udp.c' mk/worker-sources.mk
	@grep -q 'legacy/emulator/udp.c' mk/worker-sources.mk
	@grep -q 'legacy/emulator/setup.c' mk/worker-sources.mk
	@grep -q 'KIND_CONFIGURE' platform/raspberry-pi/usb_functionfs.c
	@grep -q 'run_control_transfer' platform/raspberry-pi/usb_functionfs.c
	@grep -q 'KIND_USB_ENDPOINTS' platform/raspberry-pi/usb_functionfs.c
	@grep -q 'ugsp_discover_usb_personality' platform/raspberry-pi/usb_functionfs.c
	@grep -q 'GPIO_V2_LINE_GET_VALUES_IOCTL' platform/raspberry-pi/buttons_gpio.c
	@grep -q 'workerButtonLinesFd' platform/raspberry-pi/buttons_gpio.c
	@grep -q 'service_virtual_usb_until_resumed' \
		platform/raspberry-pi/usb_functionfs.c
	@grep -q 'worker_timer_suspend' platform/raspberry-pi/usb_functionfs.c
	@grep -q 'endpoint_thread_main' \
		platform/raspberry-pi/usb_functionfs.c
	@grep -q 'write(endpoint->functionfs_fd' \
		platform/raspberry-pi/usb_functionfs.c
	@grep -q 'timer_linux.c' scripts/build-pi-worker.sh
	@grep -q 'filter-out ../vendor/trezor-crypto/rand_insecure.o' \
		mk/worker-firmware.mk
	@grep -q 'fopen("/dev/urandom", "rb")' \
		platform/raspberry-pi/random_linux.c
	@grep -Fq 'rng_use_flag_set(RNG_TYPE_MCU)' \
		"$(TREZOR_FIRMWARE_DIR)/core/embed/sys/rng/unix/rng.c"
	@grep -q 'fopen("/dev/urandom", "rb")' \
		"$(TREZOR_FIRMWARE_DIR)/core/embed/sys/rng/unix/rng.c"
	@grep -q 'display_backends_create' platform/raspberry-pi/display_linux.c
	@grep -q 'DISPLAY_BACKENDS_MONO1_MSB_REVERSE_PAGE' platform/raspberry-pi/display_linux.c
	@grep -q 'DISPLAY_BACKENDS_MONO8' platform/safe3/display_core.c
	@grep -q 'display_backends_write_frame' platform/safe3/display_core.c
	@grep -q 'VIRTUAL_TREZOR_DISPLAY_CONFIG_SOURCE' \
		scripts/build-safe3-display.sh "$(TREZOR_FIRMWARE_DIR)/core/embed/io/display/build.rs"
	@grep -q 'display-ssd1306-i2c' platform/safe3/usb_supervisor.c
	@grep -q 'display-sh1106-i2c' platform/safe3/usb_supervisor.c
	@grep -q 'display-sh1106-spi' platform/safe3/usb_supervisor.c
	@grep -q 'display-st7789-spi' platform/safe3/usb_supervisor.c
	@grep -q 'virtual_trezor_wait_for_interrupt' \
		platform/safe3/usb_supervisor.c "$(TREZOR_FIRMWARE_DIR)/core/embed/sys/task/sysevent.c"
	@grep -q 'VIRTUAL_TREZOR_HEADLESS_DISPLAY' \
		"$(TREZOR_FIRMWARE_DIR)/core/embed/projects/firmware/build.rs"
	@! grep -q '#include .*SDL' platform/safe3/button_gpio.c \
		platform/safe3/button_headless.c \
		platform/safe3/button_resources.c platform/safe3/display_core.c \
		platform/safe3/display_resources.c
	@grep -q 'button_gpio_pressed' platform/safe3/button_gpio.c
	@grep -q 'GPIO_V2_LINE_GET_VALUES_IOCTL' \
		platform/safe3/button_resources.c
	@grep -q 'display_backends_write_frame' platform/raspberry-pi/display_linux.c
	@grep -q 'DISPLAY_ST7789_SPI' platform/raspberry-pi/worker_config.h
	@grep -q 'libdisplay_backends.a' mk/worker-firmware.mk
	@test -x tools/protoc
	@! grep -R -q '#include <SDL' platform/raspberry-pi/buttons_gpio.c \
		platform/raspberry-pi/display_linux.c
	@! grep -q 'platform_sdl\|emulator/oled.c' mk/worker-firmware.mk
	@echo "Worker boundary replaces UDP, SDL display, and SDL buttons."

check-safe3-random:
	python3 tests/test_safe3_random.py

SAFE3_TEST_FLAGS = \
	-DTREZOR_EMULATOR -DTREZOR_MODEL_T3B1 \
	-D'MODEL_HEADER="T3B1/model_T3B1.h"' \
	-D'VERSIONS_HEADER="T3B1/versions.h"' \
	-D'TREZOR_BOARD="T3B1/boards/t3b1-unix.h"' \
	-DKERNEL_MODE=1 -DSTM32U585xx -DMCU_TYPE=STM32U585xx \
	-I"$(TREZOR_FIRMWARE_DIR)/core" \
	-I"$(TREZOR_FIRMWARE_DIR)/core/embed/models" \
	-I"$(TREZOR_FIRMWARE_DIR)/core/embed/sys/bsp/inc" \
	-I"$(TREZOR_FIRMWARE_DIR)/core/embed/sys/inc"

check-platform:
	@mkdir -p build/tests
	$(CC) -std=c11 -Wall -Wextra -Werror -pedantic \
		-Iplatform/raspberry-pi \
		platform/raspberry-pi/worker_config.c \
		tests/test_platform_config.c \
		-o build/tests/test_platform_config
	@build/tests/test_platform_config
	$(CC) -std=c11 -Wall -Wextra -Werror -pedantic \
		-Iplatform/raspberry-pi \
		tests/test_platform_timer.c \
		-o build/tests/test_platform_timer
	@build/tests/test_platform_timer
	$(CC) -std=c11 -Wall -Wextra -Werror -pedantic \
		platform/raspberry-pi/random_linux.c \
		tests/test_platform_random.c \
		-o build/tests/test_platform_random
	@build/tests/test_platform_random
	$(CC) -std=c11 -Wall -Wextra -Werror -pedantic \
		-I$(USB_GADGET_SUPERVISOR_DIR)/worker \
		tests/test_worker_protocol.c \
		-o build/tests/test_worker_protocol
	@build/tests/test_worker_protocol
	$(CC) -std=gnu11 -Wall -Wextra -Werror \
		-Iplatform/raspberry-pi \
		-I"$(TREZOR_FIRMWARE_DIR)/legacy" \
		-I"$(TREZOR_FIRMWARE_DIR)/legacy/gen" \
		-I../display-backends/include \
		platform/raspberry-pi/display_linux.c \
		tests/test_display_adapter.c \
		-o build/tests/test_display_adapter
	@build/tests/test_display_adapter
	$(CC) -std=gnu11 -Wall -Wextra -Werror -c \
		$(SAFE3_TEST_FLAGS) \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/rtl/inc" \
		-DFRAMEBUFFER -DDISPLAY_MONO -DDISPLAY_RESX=128 -DDISPLAY_RESY=64 \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/io/display/inc" \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/io/gfx/inc" \
		-Iplatform/raspberry-pi -I../display-backends/include \
		platform/safe3/display_core.c \
		-o build/tests/safe3_display_core.o
	$(CC) -std=c11 -Wall -Wextra -Werror -pedantic \
		-D_POSIX_C_SOURCE=200809L -Iplatform/safe3 \
		platform/safe3/display_resources.c \
		tests/test_safe3_display_resources.c \
		-o build/tests/test_safe3_display_resources
	@build/tests/test_safe3_display_resources
	$(CC) -std=c11 -Wall -Wextra -Werror -pedantic \
		-D_POSIX_C_SOURCE=200809L -Iplatform/safe3 \
		platform/safe3/button_resources.c \
		tests/test_safe3_button_resources.c \
		-o build/tests/test_safe3_button_resources
	@build/tests/test_safe3_button_resources
	$(CC) -std=gnu11 -Wall -Wextra -Werror -c \
		$(SAFE3_TEST_FLAGS) \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/rtl/inc" \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/io/button" \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/io/button/inc" \
		-Iplatform/safe3 -Iplatform/raspberry-pi \
		platform/safe3/button_gpio.c \
		-o build/tests/safe3_button_gpio.o
	$(CC) -std=c11 -Wall -Wextra -Werror -pedantic -DEMULATOR=1 \
		-I"$(TREZOR_FIRMWARE_DIR)/legacy" \
		-Iplatform/raspberry-pi \
		-c platform/raspberry-pi/timer_linux.c \
		-o build/tests/timer_linux.o

upstream-baseline: check-upstream
	./scripts/build-upstream-baseline.sh

safe3-baseline: check-upstream
	$(MAKE) -f mk/safe3-worker.mk baseline

safe3-display: check-upstream
	$(MAKE) -f mk/safe3-worker.mk display

safe3-input: check-upstream
	$(MAKE) -f mk/safe3-worker.mk input

safe3-usb: check-upstream
	$(MAKE) -f mk/safe3-worker.mk usb

worker: check
	./scripts/build-pi-worker.sh

# The actual virtual controller depends on Linux GPIO/eventfd APIs.
check-legacy-usb:
ifeq ($(shell uname -s),Linux)
	@mkdir -p build/tests
	$(CC) -std=gnu11 -Wall -Wextra -Werror -DEMULATOR=1 -pthread \
		-Iplatform/raspberry-pi -I"$(TREZOR_FIRMWARE_DIR)/legacy" \
		-I"$(TREZOR_FIRMWARE_DIR)/legacy/firmware" \
		-I"$(TREZOR_FIRMWARE_DIR)/legacy/vendor/libopencm3/include" \
		-I$(USB_GADGET_SUPERVISOR_DIR)/worker \
		tests/test_legacy_usb_eject.c -o build/tests/test_legacy_usb_eject
	@build/tests/test_legacy_usb_eject
else
	@echo "Legacy USB controller lifecycle test requires Linux."
endif

# Use libc assertions in the controller test instead of Core panic services.
check-safe3-usb:
ifeq ($(shell uname -s),Linux)
	@mkdir -p build/tests
	$(CC) -std=gnu11 -Wall -Wextra -Werror \
		$(SAFE3_TEST_FLAGS) \
		-idirafter "$(TREZOR_FIRMWARE_DIR)/core/embed/rtl/inc" \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/sys/task/inc" \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/sys/time/inc" \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/sys/mpu/inc" \
		-I"$(TREZOR_FIRMWARE_DIR)/core/embed/io/usb/inc" \
		-Iplatform/raspberry-pi -I$(USB_GADGET_SUPERVISOR_DIR)/worker \
		-pthread -ffunction-sections -fdata-sections -Wl,--gc-sections \
		tests/test_safe3_usb_eject.c -o build/tests/test_safe3_usb_eject
	@build/tests/test_safe3_usb_eject startup
	@build/tests/test_safe3_usb_eject eject
else
	@echo "Safe 3 USB controller lifecycle tests require Linux."
endif
