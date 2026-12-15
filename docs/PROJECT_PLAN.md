# Project Plan and Validation Status

## Included in this package
- Flutter dashboard and LiteRT model inference
- MQTT sensor subscription with retry
- Simulator, trend charts, in-memory alert history, in-app status-change alerts
- ESP32 firmware example
- README and demo script

## Still requires local validation
- Run `flutter pub get`, `flutter analyze`, and `flutter build apk --release` on the developer's Windows machine.
- Test MQTT disconnect/reconnect behavior on the target PC and phone.
- Verify sensor wiring and calibrate the sensor readings on physical hardware.
- Validate any predictive-maintenance model against representative, labelled real-world data before making reliability claims.

The ESP32 firmware and model training script are provided as source examples; they have not been hardware-tested or independently trained in this package creation environment.
