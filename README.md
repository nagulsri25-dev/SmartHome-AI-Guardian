# SmartHome AI Guardian

A Flutter Android demonstration for smart-home sensor monitoring using MQTT and an on-device TensorFlow Lite model.

## What is included

- Flutter dashboard with temperature, vibration, voltage, current and calculated power.
- MQTT sensor subscription (`smarthome/sensors`) with retry after disconnect.
- TensorFlow Lite / LiteRT inference using the supplied model and normalization file.
- Demo NORMAL / WARNING status based on the model's `demo_threshold`.
- In-app SnackBar alert when the status changes.
- Recent in-memory prediction history (up to 50 records).
- Recent temperature and vibration trend charts.
- Python laptop simulator.
- ESP32 Arduino firmware example for MPU6050, INA219 and DS18B20.
- Optional Python training script for regenerating a synthetic demonstration model.

## Important limitations and safety

The supplied model is a demonstration model trained on synthetic data. Its score is **not** a calibrated fault probability, appliance diagnosis, or evidence of real-world predictive-maintenance performance. Sensor values from the Python simulator are synthetic. History is held in memory and is cleared when the app restarts. Alerts are in-app foreground SnackBars; this project does not implement background push notifications.

Use only an isolated, low-voltage DC prototype. Do not connect the prototype to household AC/mains wiring. Any mains installation must be designed and installed by a qualified professional.

## Requirements

- Flutter SDK (the uploaded project was created with Flutter 3.50.3 / Dart 3.14.3).
- Android Studio / Android SDK and an Android emulator or device.
- Mosquitto MQTT broker on the development PC.
- Python 3.10+ for the simulator.

## 1. Open the Flutter project

Open this folder in VS Code:

`SmartHome-AI-Guardian-Final`

In the VS Code terminal:

```powershell
flutter pub get
flutter analyze
```

## 2. Start Mosquitto on Windows

Install Mosquitto and edit `mosquitto.conf` if needed. The included development configuration listens on port 1883 on all interfaces and allows anonymous clients. This is suitable only for a trusted local demo network. Do not expose it to the public internet.

Start the broker (adjust the executable path if Mosquitto is installed elsewhere):

```powershell
& "C:\Program Files\mosquitto\mosquitto.exe" -c "$PWD\mosquitto.conf" -v
```

Keep this terminal open.

## 3. Start the simulator

Open a second terminal:

```powershell
python -m pip install -r simulation\requirements.txt
python simulation\simulated_esp32.py
```

Keep this terminal open. It publishes synthetic sensor readings every three seconds.

## 4. Run the Android app

For the Android emulator, `10.0.2.2` is the special address that reaches the host PC. Run:

```powershell
flutter run -d emulator-5554
```

The app subscribes to `smarthome/sensors`. If you use a physical Android phone, change `brokerHost` in `lib/main.dart` to the PC's LAN IP address and ensure both devices are on the same trusted network. Do not use `10.0.2.2` on a physical phone.

## 5. Build an APK

```powershell
flutter build apk --release
```

APK output: `build\app\outputs\flutter-apk\app-release.apk`.

## 6. ESP32 hardware setup (when hardware is available)

Open `firmware/esp32_smart_home.ino` in Arduino IDE. Install these libraries:

- PubSubClient
- ArduinoJson
- Adafruit MPU6050
- Adafruit INA219
- Adafruit Unified Sensor
- OneWire
- DallasTemperature

Set your Wi-Fi credentials and broker PC LAN IP in the sketch. The sketch expects the DS18B20 data line on GPIO 4. Check each sensor breakout's voltage requirements and pinout before wiring. The ESP32 and sensor firmware has not been physically tested as part of this software package.

## 7. Retrain the demo model (optional)

The supplied `assets/appliance_anomaly.tflite` and `assets/normalization.json` are already included. To regenerate them, use a Python environment with TensorFlow and NumPy:

```powershell
python -m pip install -r ml\requirements.txt
python ml\train_model.py
```

This script uses synthetic data and overwrites the two files in `assets/`. Retraining does not make the model validated for real appliances.

## Data contract

The MQTT JSON message must contain numeric fields in this order/meaning:

```json
{
  "temperature_c": 38.2,
  "vibration_g": 0.08,
  "voltage_v": 5.0,
  "current_a": 0.35
}
```

## GitHub checklist

- Do not commit Wi-Fi passwords, private broker credentials, or personal data.
- Change the development broker configuration to authenticated TLS for any non-local deployment.
- Keep generated folders such as `build/`, `.dart_tool/`, and `.gradle/` out of Git.
- State clearly that model training data and simulator readings are synthetic.
