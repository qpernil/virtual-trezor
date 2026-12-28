/* SPDX-License-Identifier: GPL-3.0-or-later */

/* Socketpair supervisor and GPIO edges for the controller lifecycle tests. */
static bool gpio_pressed;
static int gpio_reader;
static int gpio_writer;
static int peer_fd;

static int read_gpio(int fd, unsigned long request, void *values) {
  assert(fd == gpio_reader && request == GPIO_V2_LINE_GET_VALUES_IOCTL);
  struct gpio_v2_line_values *lines = values;
  assert(lines->mask == 1);
  lines->bits = gpio_pressed;
  return 0;
}

static uint32_t peer_receive(uint8_t kind, uint32_t expected_generation,
                             bool empty) {
  uint8_t packet[64];
  ssize_t length = recv(peer_fd, packet, sizeof(packet), 0);
  assert(length >= PROTOCOL_HEADER_LENGTH);
  assert(memcmp(packet, "UGSP", 4) == 0 && packet[4] == 1);
  assert(packet[5] == kind && be16(packet + 6) == 0);
  assert(be32(packet + 8) == expected_generation);
  assert(be32(packet + 16) == (size_t)length - PROTOCOL_HEADER_LENGTH);
  assert((length == PROTOCOL_HEADER_LENGTH) == empty);
  return be32(packet + 12);
}

static void peer_send(uint8_t kind, uint32_t record_generation,
                      uint32_t request, const uint8_t *body, size_t length) {
  uint8_t packet[64] = {'U', 'G', 'S', 'P', 1};
  assert(PROTOCOL_HEADER_LENGTH + length <= sizeof(packet));
  packet[5] = kind;
  put_be32(packet + 8, record_generation);
  put_be32(packet + 12, request);
  put_be32(packet + 16, length);
  if (length) memcpy(packet + PROTOCOL_HEADER_LENGTH, body, length);
  assert(send(peer_fd, packet, PROTOCOL_HEADER_LENGTH + length, 0) ==
         (ssize_t)(PROTOCOL_HEADER_LENGTH + length));
}

static void press(bool pressed) {
  gpio_pressed = pressed;
  struct gpio_v2_line_event edge = {
      .id = pressed ? GPIO_V2_LINE_EVENT_RISING_EDGE
                    : GPIO_V2_LINE_EVENT_FALLING_EDGE};
  assert(write(gpio_writer, &edge, sizeof(edge)) == sizeof(edge));
}
static void assert_no_request(void) {
  struct pollfd fd = {.fd = peer_fd, .events = POLLIN};
  assert(poll(&fd, 1, 0) == 0);
}
