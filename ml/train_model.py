"""Train a small demo anomaly model on synthetic sensor data.

This reproduces the model interface used by the Flutter app. Synthetic accuracy
is not evidence of real-world appliance fault-detection performance.
"""
import json
from pathlib import Path
import numpy as np
import tensorflow as tf

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
ASSETS.mkdir(exist_ok=True)
RNG = np.random.default_rng(42)
N = 12000
# Features: temperature_c, vibration_g, voltage_v, current_a
normal = np.column_stack([
    RNG.normal(38, 5, N), RNG.normal(0.07, 0.025, N),
    RNG.normal(5.0, 0.12, N), RNG.normal(0.35, 0.10, N),
])
normal[:, 0] = np.clip(normal[:, 0], 20, 60)
normal[:, 1] = np.clip(normal[:, 1], 0.005, 0.18)
normal[:, 2] = np.clip(normal[:, 2], 4.6, 5.4)
normal[:, 3] = np.clip(normal[:, 3], 0.05, 0.75)

abnormal = np.column_stack([
    RNG.uniform(58, 90, N), RNG.uniform(0.20, 0.65, N),
    RNG.choice([RNG.uniform(3.2, 4.4, N), RNG.uniform(5.6, 6.5, N)], axis=0),
    RNG.uniform(0.8, 1.8, N),
])
X = np.vstack([normal, abnormal]).astype(np.float32)
y = np.concatenate([np.zeros(N), np.ones(N)]).astype(np.float32)
indices = RNG.permutation(len(X))
X, y = X[indices], y[indices]
mean = X.mean(axis=0)
std = X.std(axis=0)
std[std == 0] = 1
Xn = (X - mean) / std

model = tf.keras.Sequential([
    tf.keras.layers.Input(shape=(4,)),
    tf.keras.layers.Dense(16, activation="relu"),
    tf.keras.layers.Dense(8, activation="relu"),
    tf.keras.layers.Dense(1, activation="sigmoid"),
])
model.compile(optimizer="adam", loss="binary_crossentropy", metrics=["accuracy"])
model.fit(Xn, y, epochs=12, batch_size=64, validation_split=0.2, verbose=1)
converter = tf.lite.TFLiteConverter.from_keras_model(model)
(ASSETS / "appliance_anomaly.tflite").write_bytes(converter.convert())
normalization = {
    "feature_order": ["temperature_c", "vibration_g", "voltage_v", "current_a"],
    "mean": mean.tolist(), "std": std.tolist(), "demo_threshold": 0.5,
    "training_data": "synthetic demonstration data",
}
(ASSETS / "normalization.json").write_text(json.dumps(normalization, indent=2), encoding="utf-8")
print("Saved model and normalization metadata to assets/.")
