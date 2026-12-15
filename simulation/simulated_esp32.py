"""Laptop-side ESP32 simulator. Run: python simulation/simulated_esp32.py"""
import json
import random
import time
import argparse
import paho.mqtt.client as mqtt

parser = argparse.ArgumentParser()
parser.add_argument('--host', default='localhost', help='MQTT broker host')
parser.add_argument('--port', type=int, default=1883)
parser.add_argument('--interval', type=float, default=3.0)
args = parser.parse_args()
TOPIC = 'smarthome/sensors'
client = mqtt.Client(callback_api_version=mqtt.CallbackAPIVersion.VERSION2, client_id='simulated_esp32')

def on_connect(client, userdata, flags, reason_code, properties):
    print('Simulator connected to MQTT broker' if reason_code == 0 else f'MQTT connection failed: {reason_code}')

client.on_connect = on_connect
print(f'Connecting to {args.host}:{args.port}...')
client.connect(args.host, args.port, 60)
client.loop_start()
try:
    while True:
        # Synthetic demo readings only; these are not measurements from real hardware.
        data = {
            'temperature_c': round(random.uniform(25, 45), 2),
            'vibration_g': round(random.uniform(0.02, 0.15), 3),
            'voltage_v': round(random.uniform(4.8, 5.2), 2),
            'current_a': round(random.uniform(0.1, 0.8), 2),
        }
        info = client.publish(TOPIC, json.dumps(data), qos=1)
        info.wait_for_publish()
        print('Published:', data)
        time.sleep(max(0.5, args.interval))
except KeyboardInterrupt:
    print('\nSimulator stopped.')
finally:
    client.loop_stop()
    client.disconnect()
