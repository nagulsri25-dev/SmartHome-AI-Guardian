# Low-voltage prototype wiring notes

This is a starting point only. Check the exact breakout-board documentation before wiring; board pin labels and voltage tolerance vary. Disconnect power before changing wiring. Do not connect this prototype to household AC/mains.

## Shared I2C bus

- ESP32 GPIO 21 (SDA) -> MPU6050 SDA and INA219 SDA
- ESP32 GPIO 22 (SCL) -> MPU6050 SCL and INA219 SCL
- ESP32 GND -> sensor grounds
- Supply sensor boards only with a voltage supported by their specific breakout boards.

## DS18B20

- DS18B20 data -> ESP32 GPIO 4 (matches the firmware constant)
- DS18B20 VDD -> supported sensor supply
- DS18B20 GND -> common ground
- Use the required pull-up resistor between data and VDD as specified by the DS18B20 wiring guide (commonly 4.7 kOhm).

## INA219 measurement path

The INA219 must be wired in series with the low-voltage DC load using its VIN+ and VIN- terminals, following the module manufacturer's polarity and current limits. Never place it in a household AC circuit. Confirm the supply and load are within the breakout's rated limits.

## Before powering up

1. Confirm the ESP32, sensor and load voltage ratings.
2. Check SDA/SCL and common ground connections.
3. Confirm the INA219 current path and polarity.
4. Keep the first test to a current-limited, isolated low-voltage DC source.
5. Verify sensor readings in Arduino Serial Monitor before connecting to the app.

The supplied firmware is an example and has not been tested on physical hardware in this package.
