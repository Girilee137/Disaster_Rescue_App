# Runs on the Raspberry Pi. pip install paho-mqtt requests pyserial
# 1) publishes to the LOCAL broker -> worker apps get data directly from the Pi (works with no internet)
# 2) uploads to the CLOUD backend -> rescuer app reads it from MongoDB Atlas (buffered if internet is down)
# 3) reads HLK-LD2410C 24GHz mmWave radar sensor via UART (/dev/ttyS0 or /dev/ttyUSB0) for human presence & target distance detection
import json, time, random, collections, requests
import paho.mqtt.client as mqtt

try:
    import serial
except ImportError:
    serial = None

CLOUD_URL = "http://YOUR_SERVER_IP:4000/api/telemetry"
API_KEY = "change-this-secret-used-by-the-raspberry-pi"   # same as backend .env

c = mqtt.Client()      # paho-mqtt 2.x: mqtt.Client(mqtt.CallbackAPIVersion.VERSION1)
c.connect("localhost", 1883)
c.loop_start()
backlog = collections.deque(maxlen=500)

class HLK_LD2410C:
    """HLK-LD2410C 24GHz mmWave Human Presence Radar Sensor Reader via UART (256000 baud)."""
    def __init__(self, port="/dev/ttyS0", baudrate=256000):
        self.port = port
        self.baudrate = baudrate
        self.ser = None
        if serial:
            try:
                self.ser = serial.Serial(self.port, self.baudrate, timeout=0.2)
                print(f"[HLK-LD2410C] Connected on {port}")
            except Exception as e:
                print(f"[HLK-LD2410C] Could not open {port}: {e}. Falling back to simulation.")

    def read(self):
        """Reads frame from HLK-LD2410C sensor or returns simulated detection if hardware is absent."""
        if self.ser and self.ser.is_open and self.ser.in_waiting >= 23:
            try:
                data = self.ser.read(self.ser.in_waiting)
                # LD2410C data packet header: F4 F3 F2 F1, tail: F8 F7 F6 F5
                idx = data.find(b'\xf4\xf3\xf2\xf1')
                if idx != -1 and len(data) >= idx + 23:
                    frame = data[idx:idx+23]
                    target_state = frame[8] # 0x00: No target, 0x01: Moving, 0x02: Static, 0x03: Both
                    moving_dist = frame[9] | (frame[10] << 8) # distance in cm
                    static_dist = frame[12] | (frame[13] << 8) # distance in cm

                    presence = target_state != 0
                    dist = moving_dist if (target_state in [1, 3]) else (static_dist if target_state == 2 else 0)
                    people_count = 1 if presence else 0

                    return {
                        "presence_detected": presence,
                        "target_state": target_state,
                        "people_count": people_count,
                        "moving_target_distance_cm": moving_dist,
                        "static_target_distance_cm": static_dist,
                        "target_distance_cm": dist
                    }
            except Exception as e:
                print(f"[HLK-LD2410C] Read error: {e}")

        # Simulated HLK-LD2410C fallback data if no physical UART radar connected
        presence = random.choice([True, True, False])
        dist_cm = random.randint(80, 350) if presence else 0
        return {
            "presence_detected": presence,
            "target_state": 3 if presence else 0,
            "people_count": random.randint(1, 2) if presence else 0,
            "moving_target_distance_cm": dist_cm,
            "static_target_distance_cm": dist_cm + 20 if presence else 0,
            "target_distance_cm": dist_cm
        }

ld2410c_sensor = HLK_LD2410C()

def read_sensors():
    # TODO: replace with real GPIO / ADC reads of your smoke + flame sensors
    smoke = random.randint(30, 60)
    flame = False
    ld_data = ld2410c_sensor.read()
    return smoke, flame, ld_data

def upload(payload):
    backlog.append(payload)
    try:
        r = requests.post(CLOUD_URL, json=list(backlog), headers={"x-api-key": API_KEY}, timeout=4)
        if r.ok:
            backlog.clear()
    except requests.RequestException:
        pass  # keep the backlog, retry next loop

while True:
    smoke, flame, ld_data = read_sensors()
    payload = {
        "node_id": "ESP32_FLOOR_2_ZONE_B", "floor": 2, "zone": "Room_204",
        "timestamp": int(time.time() * 1000),
        "sensors": {
            "smoke_ppm": smoke,
            "flame_detected": flame,
            "water_leak": False,
            "human_presence": ld_data["presence_detected"],
            "people_count": ld_data["people_count"],
            "target_distance_cm": ld_data["target_distance_cm"],
            "ld2410c": ld_data
        },
        "hazard_level": "CRITICAL" if flame else ("WARNING" if smoke > 100 else "NORMAL"),
    }
    c.publish("building/sensors/telemetry", json.dumps(payload))
    upload(payload)
    time.sleep(2)

