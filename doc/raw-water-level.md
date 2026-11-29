# Raw Water Level

A raw, uncalibrated conductivity measurement used as a water level indication.

The value is the raw reading from an ADC GPIO pin connected to the machine's [fluid level probe](https://www.odysseyespresso.com/products/fluid-level-probe), with the tank acting as ground. It has no meaningful physical units and should not be interpreted as a calibrated conductivity, temperature, or pressure measurement. Values vary considerably; readings from approximately 100 to 1300 have been observed.

The reported interpretation is:

* A high value means the tank is empty.
* A medium value indicates that the machine needs to be descaled.

This is distinct from the [`Fluid Level`](/doc/fluid-level.md) characteristic, which reports a simple needs-water flag.

* UUID: `6A521C67-55B5-4384-85C0-6534E63FB09E`
* Methods: `READ`, `NOTIFY`
* Data Format
  * Size: `8 Bytes`
  * Type: Raw integer ADC reading

Source: [Issue #1](https://github.com/matthewnitschke/odyssey-argos-api/issues/1)
