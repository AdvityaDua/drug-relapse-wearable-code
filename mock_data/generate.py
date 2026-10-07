import csv
import random
import matplotlib.pyplot as plt
import os

num_points = 600

def generate_walk(start, min_val, max_val, step):
    val = start
    data = []
    for _ in range(num_points):
        val += random.uniform(-step, step)
        val = max(min_val, min(max_val, val))
        data.append(val)
    return data

def generate_noise(mean, spread):
    return [mean + random.uniform(-spread, spread) for _ in range(num_points)]

timestamps = list(range(num_points))

# 1. Body Temp (37.2 - 37.5)
temp_data = generate_walk(37.35, 37.2, 37.5, 0.015)

# 2. GSR (150 - 200)
gsr_data = generate_walk(175, 150, 200, 3)

# 3. IMU Accelerometer
accel_x = generate_walk(9.05, 8.9, 9.2, 0.04)
accel_y = generate_walk(2.55, 2.3, 2.8, 0.04)
accel_z = generate_walk(-2.55, -2.8, -2.3, 0.04)

# 4. IMU Gyroscope
gyro_x = generate_noise(0, 1.2)
gyro_y = generate_noise(0, 1.2)
gyro_z = generate_noise(0, 1.2)

# Save to CSV
csv_path = 'mock_sensor_data.csv'
with open(csv_path, 'w', newline='') as f:
    writer = csv.writer(f)
    writer.writerow(['timestamp_sec', 'temp_c', 'gsr_value', 'accel_x', 'accel_y', 'accel_z', 'gyro_x', 'gyro_y', 'gyro_z'])
    for i in range(num_points):
        writer.writerow([i, temp_data[i], gsr_data[i], accel_x[i], accel_y[i], accel_z[i], gyro_x[i], gyro_y[i], gyro_z[i]])

print(f"Data successfully saved to {csv_path}")

# Plotting
def plot_and_save(filename, title, ylabel, data_lists, labels, colors):
    plt.figure(figsize=(10, 4))
    for data, label, color in zip(data_lists, labels, colors):
        plt.plot(timestamps, data, label=label, color=color, linewidth=1.5)
    
    plt.title(title)
    plt.xlabel('Time (seconds)')
    plt.ylabel(ylabel)
    if len(labels) > 1:
        plt.legend(loc='upper right')
    plt.grid(True, linestyle='--', alpha=0.7)
    plt.tight_layout()
    plt.savefig(filename, dpi=150)
    plt.close()
    print(f"Generated graph: {filename}")

# Generate the PNG files
plot_and_save('body_temp.png', 'MAX30205 Body Temperature', 'Temp (°C)', [temp_data], ['Body Temp'], ['#ff6384'])
plot_and_save('gsr.png', 'TLA2022 Galvanic Skin Response', 'GSR Value', [gsr_data], ['GSR'], ['#36a2eb'])
plot_and_save('accel.png', 'LSM6DSOX Accelerometer', 'm/s²', [accel_x, accel_y, accel_z], ['X Axis', 'Y Axis', 'Z Axis'], ['#ff6384', '#36a2eb', '#4bc0c0'])
plot_and_save('gyro.png', 'LSM6DSOX Gyroscope', 'dps', [gyro_x, gyro_y, gyro_z], ['X Axis', 'Y Axis', 'Z Axis'], ['#ff6384', '#36a2eb', '#4bc0c0'])

print("All tasks completed successfully!")
