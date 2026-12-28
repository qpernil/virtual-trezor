/* SPDX-License-Identifier: GPL-3.0-or-later */

/* Exercise Core's actual USB controller without starting firmware or claiming
 * GPIOs. The test installs its own control socket and reconnect descriptor. */
#define _GNU_SOURCE
#include <assert.h>
#include <sys/ioctl.h>

static int read_gpio(int fd, unsigned long request, void *values);
#define ioctl read_gpio
#define constructor unused
#include "../platform/safe3/usb_supervisor.c"
#undef constructor
#undef ioctl

#include "usb_eject_peer.h"

bool syshandle_register(syshandle_t handle, const syshandle_vmt_t *vmt,
                        void *context) {
  (void)handle;
  (void)vmt;
  (void)context;
  return true;
}
void syshandle_unregister(syshandle_t handle) { (void)handle; }
void syshandle_signal_read_ready(syshandle_t handle, void *param) {
  (void)handle;
  (void)param;
}
void syshandle_signal_write_ready(syshandle_t handle, void *param) {
  (void)handle;
  (void)param;
}

/* A nonempty personality is enough to distinguish insertion from ejection. */
struct ugsp_personality_builder {
  uint8_t byte;
};
static struct ugsp_personality_builder builder = {0xa0};
struct ugsp_personality_builder *ugsp_personality_builder_new(
    uint8_t speed, const struct ugsp_usb_device *device) {
  (void)speed;
  (void)device;
  return &builder;
}
void ugsp_personality_builder_free(struct ugsp_personality_builder *b) {
  assert(b == &builder);
}
bool ugsp_personality_builder_set_serial_number(
    struct ugsp_personality_builder *b, const char *serial) {
  (void)serial;
  return b == &builder;
}
bool ugsp_personality_builder_set_webusb(struct ugsp_personality_builder *b,
                                         uint8_t enabled, uint16_t version,
                                         uint8_t code, const char *url) {
  (void)enabled;
  (void)version;
  (void)code;
  (void)url;
  return b == &builder;
}
bool ugsp_personality_builder_finish(const struct ugsp_personality_builder *b,
                                     uint8_t **output, size_t *length) {
  *output = &builder.byte;
  *length = 1;
  return b == &builder;
}
void ugsp_personality_cbor_free(uint8_t *bytes, size_t length) {
  assert(bytes == &builder.byte && length == 1);
}

static void *attach(void *arg) {
  uint32_t generation = *(uint32_t *)arg;
  uint32_t request = peer_receive(KIND_CONFIGURE, generation, false);
  const uint8_t empty_map[2] = {0};
  peer_send(KIND_USB_ENDPOINTS, generation + 1, request, empty_map, 2);
  assert(peer_receive(KIND_SERVING, generation + 1, true) == request);
  return NULL;
}

static void *eject(void *arg) {
  (void)arg;
  uint32_t request = peer_receive(KIND_CONFIGURE, 1, true);
  /* The host enabled and suspended the old generation before Quiesce. */
  const uint8_t enable[UGSP_USB_BUS_EVENT_BODY_LENGTH] = {2, [8] = 1};
  const uint8_t suspend[UGSP_USB_BUS_EVENT_BODY_LENGTH] = {5, [8] = 1};
  const uint8_t setup[8] = {0x80, USB_REQ_GET_CONFIGURATION, 0, 0, 0, 0, 1, 0};
  peer_send(KIND_USB_BUS_EVENT, 1, 0, enable, sizeof(enable));
  peer_send(KIND_USB_BUS_EVENT, 1, 0, suspend, sizeof(suspend));
  peer_send(KIND_USB_CONTROL_REQUEST, 1, 42, setup, sizeof(setup));
  peer_send(KIND_QUIESCE, 1, request, NULL, 0);
  uint8_t response[PROTOCOL_HEADER_LENGTH + 2];
  assert(recv(peer_fd, response, sizeof(response), MSG_PEEK) ==
         sizeof(response));
  assert(response[PROTOCOL_HEADER_LENGTH] == RESPONSE_DATA);
  assert(response[PROTOCOL_HEADER_LENGTH + 1] == 1);
  assert(peer_receive(KIND_USB_CONTROL_RESPONSE, 1, false) == 42);
  assert(peer_receive(KIND_QUIESCED, 1, true) == request);
  return NULL;
}

int main(int argc, char **argv) {
  alarm(10);
  assert(argc == 2);
  bool held = strcmp(argv[1], "startup") == 0;
  assert(held || strcmp(argv[1], "eject") == 0);
  int pair[2], gpio[2];
  assert(socketpair(AF_UNIX, SOCK_SEQPACKET, 0, pair) == 0);
  assert(dup2(pair[0], CONTROL_FD) == CONTROL_FD);
  peer_fd = pair[1];
  assert(pipe2(gpio, O_NONBLOCK | O_CLOEXEC) == 0);
  g_reconnect_button_fd = gpio_reader = gpio[0];
  gpio_writer = gpio[1];
  gpio_pressed = held;
  assert(usb_init(&(usb_dev_info_t){0}) == sectrue);
  assert(peer_receive(KIND_CONFIGURE, 0, true) != 0);

  pthread_t peer;
  uint32_t generation = 0;
  assert(pthread_create(&peer, NULL, attach, &generation) == 0);
  assert(usb_start(NULL) == sectrue);
  if (held) {
    assert(g_usb.started && g_usb.ejected && g_usb.generation == 0);
    press(false);
    service_controller();
  }
  assert(pthread_join(peer, NULL) == 0);
  assert(g_usb.generation == 1 && !g_usb.ejected);

  if (!held) {
    assert(pthread_create(&peer, NULL, eject, NULL) == 0);
    press(true);
    service_controller();
    assert(pthread_join(peer, NULL) == 0);
    assert(g_usb.ejected && !g_usb.enabled && g_usb.activation == 1);
    generation = 1;
    assert(pthread_create(&peer, NULL, attach, &generation) == 0);
    press(false);
    service_controller();
    assert(pthread_join(peer, NULL) == 0);
    assert(g_usb.generation == 2 && !g_usb.ejected);
  }
  assert_no_request();
  usb_deinit();
  printf("Safe 3 KEY3 %s passed\n", argv[1]);
  return 0;
}
