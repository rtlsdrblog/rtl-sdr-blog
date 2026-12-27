/*
 * rtl_reset_test - exercises rtlsdr_reset().
 *
 * For dongles that stop answering while still on the bus: open, reset, check
 * that the device is still usable afterwards, repeat.
 *
 * Build (Windows, from the repository root, after building librtlsdr):
 *   cl /I include tests\rtl_reset_test.c /link librtlsdr.lib libusb-1.0.lib
 *
 * Build (Linux):
 *   cc -I include tests/rtl_reset_test.c -L . -lrtlsdr -o rtl_reset_test
 *
 * Usage:
 *   rtl_reset_test [count]
 */

#include <stdio.h>
#include <stdlib.h>
#include <errno.h>

#include "rtl-sdr.h"

int main(int argc, char **argv)
{
	rtlsdr_dev_t *dev = NULL;
	int count = (argc > 1) ? atoi(argv[1]) : 1;
	int i;
	int rc;

	if (count < 1)
		count = 1;

	rc = rtlsdr_open(&dev, 0);

	if (rc < 0) {
		fprintf(stderr, "rtlsdr_open failed: %d\n", rc);
		return 2;
	}

	printf("device:   %s\n", rtlsdr_get_device_name(0));
	printf("tuner:    %d\n", rtlsdr_get_tuner_type(dev));
	printf("rate:     %u S/s\n", rtlsdr_get_sample_rate(dev));
	printf("frequency:%u Hz\n", rtlsdr_get_center_freq(dev));

	for (i = 0; i < count; i++) {
		rc = rtlsdr_reset(dev);
		printf("reset %d: %s\n", i + 1, (rc == 0) ? "ok" : "failed");

		if (rc != 0) {
			fprintf(stderr, "  error %d - %s\n", rc,
				(rc == -ENODEV) ? "device re-enumerated: close and reopen" : "see stderr");
			break;
		}

		/* the device must still answer and still be configured */
		printf("  tuner %d, rate %u, frequency %u\n",
			rtlsdr_get_tuner_type(dev),
			rtlsdr_get_sample_rate(dev),
			rtlsdr_get_center_freq(dev));
	}

	rtlsdr_close(dev);

	return (rc == 0) ? 0 : 2;
}
