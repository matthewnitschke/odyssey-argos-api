# Metadata Write

Used to update metadata fields on the machine

* UUID: `6A521C64-55B5-4384-85C0-6534E63FB09E`
* Methods: `WRITE`, `NOTIFY`
* Data Format
  * Type: `UTF8`

## Example Data

JSON is UTF8 Encoded. The full metadata object must be sent — writing a partial object will not apply changes. The key/value format matches the metadata characteristic.

```jsonc
{
  "hw_major": 1,
  "fw_major": 1,
  "fw_minor": 7,
  "fw_hotfix": 5,
  "auto_refill": false,
  "setpoint_offset": -2,
  "boiler_offset": 3,
  "classic_mode": false,
  "nickname": "Argos xxxx",
  "debug_led": false
}
```