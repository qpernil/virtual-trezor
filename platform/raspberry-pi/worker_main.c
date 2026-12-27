/* SPDX-License-Identifier: GPL-3.0-or-later */

#include <stdio.h>
#include <stdlib.h>

#include "display_linux.h"
#include "usb_functionfs.h"
#include "worker_config.h"

int trezorFirmwareMain(int argc, char **argv);

int main(int argc, char **argv) {
  char error[160];
  if (!worker_config_parse(argc, argv, error, sizeof(error))) {
    fprintf(stderr, "virtual-trezor: %s\n", error);
    fprintf(stderr,
            "usage: virtual-trezor-worker "
            "[--display=ssd1306-i2c|sh1106-i2c|sh1106-spi|st7789-spi]\n");
    return 2;
  }
  if (atexit(worker_display_shutdown) != 0) {
    fputs("virtual-trezor: cannot register display shutdown\n", stderr);
    return 1;
  }
  workerReceiveSupervisorResources();
  // The display options belong to the worker. Pass only the program name.
  char *firmware_argv[] = {argv[0], NULL};
  return trezorFirmwareMain(1, firmware_argv);
}
