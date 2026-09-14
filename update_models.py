with open('data/models.py', 'r') as f:
    content = f.read()

start_marker = "    # ── BNO055 Euler Angles ───────────────────────────────────────────"
end_marker = "    # ── Sync Metadata ─────────────────────────────────────────────────"

if start_marker in content and end_marker in content:
    start_idx = content.find(start_marker)
    end_idx = content.find(end_marker)
    
    new_fields = """    # ── LSM6DSOX Accelerometer (m/s²) ─────────────────────────────────
    lsm6dsox_accel_x = models.FloatField(blank=True, null=True, help_text="Acceleration X")
    lsm6dsox_accel_y = models.FloatField(blank=True, null=True, help_text="Acceleration Y")
    lsm6dsox_accel_z = models.FloatField(blank=True, null=True, help_text="Acceleration Z")

    # ── LSM6DSOX Gyroscope (degrees/second) ───────────────────────────
    lsm6dsox_gyro_x = models.FloatField(blank=True, null=True, help_text="Angular velocity X")
    lsm6dsox_gyro_y = models.FloatField(blank=True, null=True, help_text="Angular velocity Y")
    lsm6dsox_gyro_z = models.FloatField(blank=True, null=True, help_text="Angular velocity Z")

    # ── LSM6DSOX Temperature ──────────────────────────────────────────
    lsm6dsox_temp = models.FloatField(blank=True, null=True, help_text="IMU temperature in Celsius")

"""
    
    new_content = content[:start_idx] + new_fields + content[end_idx:]
    with open('data/models.py', 'w') as f:
        f.write(new_content)
    print("Models updated successfully")
else:
    print("Markers not found")
