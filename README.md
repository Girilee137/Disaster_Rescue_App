# Smart Multi-Disaster Rescue System - Flutter app

## 1. Install (one time)
- Flutter SDK (flutter.dev/install) + Android Studio (Android SDK + an emulator, or a phone with USB debugging)
- Run `flutter doctor` until Android toolchain shows a tick

## 2. Create the project shell, then copy these files in
    flutter create disaster_rescue_app
Copy this zip's `lib/`, `assets/`, `pubspec.yaml` into `disaster_rescue_app/` (replace existing).

## 3. Allow internet (release builds)
In `android/app/src/main/AndroidManifest.xml` add inside <manifest>, above <application>:
    <uses-permission android:name="android.permission.INTERNET"/>

## 4. Run
    flutter pub get
    flutter run
The 3D view loads three.js from a CDN, so the phone/emulator needs internet the first time.

## Test with fake data
Default is the Mock simulator (fire in Room_204, spreads to Hall_1, clears; repeats every 36 s).
Switch role in the top bar (Admin / Worker / Rescuer).

## Real data from Raspberry Pi
1. Pi: install Mosquitto, `mosquitto -c pi/mosquitto.conf`
2. Pi: `pip install paho-mqtt` then `python3 pi/publisher.py` (replace read_sensors with real GPIO)
3. App: turn on "Live", enter the Pi IP (phone and Pi on the same Wi-Fi), tap Connect.
Topic `building/sensors/telemetry`; payload `zone` must match a node `zone` in the building JSON.

## Data paths (who reads from where)
- Workers (and Admin): Raspberry Pi -> local MQTT -> app ("Live: Raspberry Pi"). Works with no internet.
- Rescuers: Raspberry Pi -> backend -> MongoDB Atlas -> app ("Cloud (MongoDB)"). Rescuers are outside the building, so they use the cloud.
- Admin can use all sources. Mock data is available to every role for testing.

## Cloud setup (for the rescuer)
1. Create a free MongoDB Atlas cluster; add a database user; under Network Access allow your server's IP.
2. `cd backend`, copy `.env.example` to `.env`, fill MONGODB_URI and API_KEY.
3. `npm install` then `npm start` (port 4000).
4. On the Pi, set CLOUD_URL and API_KEY in `pi/publisher.py`.
5. In the app: role Rescuer -> source "Cloud (MongoDB)" -> enter server URL
   (Android emulator: http://10.0.2.2:4000, real phone: http://<PC_IP>:4000).
6. Development only: for plain http:// add `android:usesCleartextTraffic="true"` to the <application> tag in AndroidManifest.xml.

## 3D building model
The 3D scene is generated from `assets/building.json` (rooms with x/z/w/d, `doors`, `windows`, room `type`:
office / lab / lobby / exit / hall). Walls get real door and window openings, desks, server racks, stairs, shadows,
animated fire + smoke. Use the Cutaway button to lower the walls. Admin can upload a different JSON in the same format.
