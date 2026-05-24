import AppKit
import CoreBluetooth

let serviceUUID = CBUUID(string: "6a521c59-55b5-4384-85c0-6534e63fb09e")
let writeMetadataUUID = CBUUID(string: "6a521c64-55b5-4384-85c0-6534e63fb09e")
let metadataUUID = CBUUID(string: "6a521c65-55b5-4384-85c0-6534e63fb09e")

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

let writableFields: Set<String> = ["debug_led", "auto_refill", "boiler_offset", "classic_mode", "nickname", "setpoint_offset"]

class AppDelegate: NSObject, NSApplicationDelegate {
    var centralManager: CBCentralManager!
    var connectedPeripheral: CBPeripheral?
    var metadataCharacteristic: CBCharacteristic?
    var writeCharacteristic: CBCharacteristic?
    var metadata: [String: Any] = [:]
    var debugLedOn = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        centralManager = CBCentralManager(delegate: self, queue: .main)
        startStdinMonitor()
    }

    func startStdinMonitor() {
        let fd = FileHandle.standardInput
        fd.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return }
            DispatchQueue.main.async { self?.handleInput(raw) }
        }
    }

    func handleInput(_ raw: String) {
        if raw == "h" || raw == "help" {
            print("""
                Update a field:  <key>=<value>
                Toggle debug_led:  (just press enter)
                Fields: debug_led, auto_refill, boiler_offset, classic_mode, nickname, setpoint_offset
                Examples:
                  debug_led=true
                  auto_refill=false
                  nickname=My Machine
                  boiler_offset=5
                  setpoint_offset=-2
                  classic_mode=true
                """)
            return
        }

        if !raw.contains("=") {
            toggleDebugLed()
            return
        }

        writeField(raw)
    }

    func writeField(_ raw: String) {
        guard let characteristic = writeCharacteristic else {
            print("Not connected yet")
            return
        }

        let parts = raw.split(separator: "=", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { print("Bad format, use key=value"); return }
        let key = parts[0].trimmingCharacters(in: .whitespaces)
        let value = parts[1].trimmingCharacters(in: .whitespaces)
        guard writableFields.contains(key) else { print("Unknown field: \(key)"); return }

        var payload = metadata
        switch key {
        case "debug_led", "auto_refill", "classic_mode":
            let lower = value.lowercased()
            if lower == "true" || lower == "1" {
                payload[key] = "true"
            } else if lower == "false" || lower == "0" {
                payload[key] = "false"
            } else {
                print("Expected true/false for \(key)"); return
            }
        case "boiler_offset", "setpoint_offset":
            guard let num = Int(value) else { print("Expected integer for \(key)"); return }
            payload[key] = num
        case "nickname":
            payload[key] = value
        default:
            break
        }

        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        connectedPeripheral?.writeValue(data, for: characteristic, type: .withResponse)
        print("Wrote: \(key)=\(value)")
    }

    func toggleDebugLed() {
        guard let characteristic = writeCharacteristic else {
            print("Not connected yet")
            return
        }
        debugLedOn.toggle()
        var payload = metadata
        payload["debug_led"] = debugLedOn ? "true" : "false"
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        connectedPeripheral?.writeValue(data, for: characteristic, type: .withResponse)
        print("Toggled debug_led: \(debugLedOn)")
    }

    func updateOutput() {
        var lines = [
            "Type <key>=<value> (or just enter to toggle debug_led, h for help)",
            "  Raw metadata:"
        ]
        for (key, value) in metadata.sorted(by: { $0.key < $1.key }) {
            let marker = writableFields.contains(key) ? " *" : "  "
            lines.append("  \(marker) \(key): \(value)")
        }
        updateMultilineOutput(lines: lines)
    }

    var isFirstOutput = true
    func updateMultilineOutput(lines: [String]) {
        if isFirstOutput {
            isFirstOutput = false
            for line in lines { print(line) }
            return
        }
        print("\u{001B}[\(lines.count)A", terminator: "")
        for line in lines {
            print("\u{001B}[K" + line)
        }
        fflush(stdout)
    }
}

extension AppDelegate: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            print("Searching for \"argos\"", terminator: "")
            central.scanForPeripherals(withServices: [serviceUUID], options: nil)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        if peripheral.name?.lowercased().starts(with: "argos") == true {
            central.stopScan()
            connectedPeripheral = peripheral
            peripheral.delegate = self
            central.connect(peripheral, options: nil)
            print("\rConnected to \"argos\"")
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        central.scanForPeripherals(withServices: [serviceUUID], options: nil)
    }
}

extension AppDelegate: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics([writeMetadataUUID, metadataUUID], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            peripheral.setNotifyValue(true, for: characteristic)
            if characteristic.uuid == metadataUUID {
                metadataCharacteristic = characteristic
                peripheral.readValue(for: characteristic)
            }
            if characteristic.uuid == writeMetadataUUID {
                writeCharacteristic = characteristic
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }

        if characteristic.uuid == metadataUUID {
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                metadata = json
                if let led = json["debug_led"] as? Bool {
                    debugLedOn = led
                }
            }
            updateOutput()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error = error {
            print("Write failed: \(error.localizedDescription)")
        } else {
            print("Write succeeded")
        }
    }
}

app.run()
