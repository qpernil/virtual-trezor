/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Test-only adapter for unprivileged workers in the isolated Pi OS check.
 * Display bytes go to a regular file. No GPIO line is ever pressed. */
#include <errno.h>
#include <linux/gpio.h>
#include <linux/i2c-dev.h>
#include <stdarg.h>
#include <sys/ioctl.h>

int ioctl(int fd, unsigned long request, ...) {
  (void)fd;
  if (request == GPIO_V2_LINE_GET_VALUES_IOCTL) {
    va_list args;
    va_start(args, request);
    struct gpio_v2_line_values *values = va_arg(args, struct gpio_v2_line_values *);
    va_end(args);
    values->bits = 0;
    return 0;
  }
  if (request == GPIO_V2_LINE_SET_VALUES_IOCTL || request == I2C_SLAVE) {
    return 0;
  }
  errno = ENOTTY;
  return -1;
}
