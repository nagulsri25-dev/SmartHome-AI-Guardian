# SmartHome AI Guardian

A Flutter Android demonstration for smart-home sensor monitoring using MQTT and an on-device TensorFlow Lite model.

## Features

- Flutter dashboard for temperature, vibration, voltage and current.
- MQTT sensor communication.
- TensorFlow Lite / LiteRT anomaly detection.
- NORMAL / WARNING status.
- In-app alerts and alert history.
- Temperature and vibration trend charts.
- Python sensor simulator.
- ESP32 firmware example.

## Technologies Used

- Flutter and Dart
- Python
- TensorFlow Lite
- MQTT and Mosquitto
- ESP32
- Arduino IDE

## Requirements

- Flutter SDK
- Android SDK
- Python 3.10+
- Mosquitto MQTT broker

## Run the Project

Install Flutter dependencies:

```powershell
flutter pub get
flutter analyze
```

Start Mosquitto:

```powershell
& "C:\Program Files\mosquitto\mosquitto.exe" -c "$PWD\mosquitto.conf" -v
```

Start the Python simulator:

```powershell
python -m pip install -r simulation\requirements.txt
python simulation\simulated_esp32.py
```

Run the Android app:

```powershell
flutter run -d emulator-5554
```

## Build APK

```powershell
flutter build apk --release
```

APK location:

`build\app\outputs\flutter-apk\app-release.apk`

## Important Limitations

The AI model uses synthetic training data. Its output is a demonstration anomaly score, not a validated fault probability or appliance diagnosis. Simulator readings are synthetic. ESP32 firmware has not been physically tested.

Use only an isolated, low-voltage DC prototype. Do not connect it to household AC mains wiring.

## Repository

GitHub: https://github.com/nagulsri25-dev/SmartHome-AI-Guardian